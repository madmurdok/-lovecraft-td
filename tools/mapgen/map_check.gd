extends RefCounted
## LT-228 (LT-210 §2.5): the check of one saved or candidate map folder, shared by
## check_map.gd (the CLI), promote_map.gd (refuses a failing map, §2.1 step 5) and the
## library pin (every maps/* map passes, §2.6). Headless, no RNG. Preload it; no class_name.
##
## 1. MapDef.parse errors (format, v3 footprint and heights, connectivity, spine).
## 2. ChokepointMetric.evaluate on GenMap.from_rows (+ heights on v3): C1-C9 and, on a map with
##    heights, C10 flood room, C11 slope, C12 footprint. Thresholds: meta.json's "preset"
##    (small | large | two_front | spit) with its "params" applied (MapGenParams.from_dict); without
##    meta.json (or without "preset") two_front for a two-front map, small for a 24 x 16 map,
##    else the default preset.
## 3. The flood table (cells per sea level, no barricades) from step 2.
## Then, when the folder holds report.txt (the approved check), "routes changed" / "flood
## changed" for route / flood lines that differ from it. Island outlines (step 4) are LT-235/V3.

const PRESETS := ["small", "large", "two_front", "spit"]


## {"ok": bool, "lines": PackedStringArray (the report, one finding per line)}. `dir` holds
## map.json (and optionally meta.json, report.txt).
static func check(dir: String) -> Dictionary:
	var lines := PackedStringArray()
	lines.append("check_map: %s" % dir)
	var ok := _check(dir, lines)
	lines.append("result: %s" % ("PASS" if ok else "FAIL"))
	return {"ok": ok, "lines": lines}


## LT-210 §2.6 hook: check() of every map folder under `maps_dir` (names starting with "_",
## the candidates, are skipped), name -> result, names ascending.
static func library(maps_dir: String = "res://maps") -> Dictionary:
	var out := {}
	var names := Array(DirAccess.get_directories_at(maps_dir))
	names.sort()
	for n: String in names:
		if not n.begins_with("_"):
			out[n] = check("%s/%s" % [maps_dir, n])
	return out


static func _check(dir: String, lines: PackedStringArray) -> bool:
	var text := FileAccess.get_file_as_string("%s/map.json" % dir)
	if text == "":
		lines.append("FAIL parse: no %s/map.json" % dir)
		return false
	var root: Variant = JSON.parse_string(text)
	if not root is Dictionary:
		lines.append("FAIL parse: map.json is not a JSON object")
		return false
	var errors: Array[String] = []
	var def := MapDef.parse_root(root, errors)
	if def == null:
		for e in errors:
			lines.append("FAIL parse: %s" % e)
		return false
	lines.append("parse: ok (version %d%s)" % [def.version, ", two_front" if def.two_front else ""])
	var heights: Array = root["heights"] if def.version == 3 else []
	var m := GenMap.from_rows(def.grid.kind(), root["rows"], heights)
	if m == null:
		lines.append("FAIL metric: the rows do not load as a generator map")
		return false
	m.two_front = def.two_front
	var pr := _params(dir, m, lines)
	if pr.is_empty():
		return false
	var p: MapGenParams = pr[0]
	var rep := ChokepointMetric.evaluate(m, p)
	lines.append("metric (%s): %s" % [pr[1], "PASS" if rep.passed else "FAIL " + ",".join(rep.reasons)])
	for d in rep.details:
		lines.append("FAIL %s" % d)
	var ids := def.route_ids
	for ri in rep.routes.size():
		var r: Array = rep.routes[ri]
		lines.append("route %s: %d steps, cells %s" % [ids[ri] if ri < ids.size() else str(ri),
			rep.lengths[ri] if ri < rep.lengths.size() else -1, _cells_hash(m, r)])
	for row: Array in rep.flood_table:
		lines.append("flood level %d: %d cells, nearest %s at %d cells from L"
			% [row[0], row[1], _txt(m, row[3]), row[2]])
	_compare(dir, lines)
	return rep.passed


## [MapGenParams, label] for `dir`'s map, or [] (with a FAIL line) when meta.json is bad.
static func _params(dir: String, m: GenMap, lines: PackedStringArray) -> Array:
	var preset := ""
	var overrides := {}
	var meta_path := "%s/meta.json" % dir
	if FileAccess.file_exists(meta_path):
		var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
		if not meta is Dictionary:
			lines.append("FAIL meta: meta.json is not a JSON object")
			return []
		preset = str(meta.get("preset", ""))
		var po: Variant = meta.get("params", {})
		if not po is Dictionary:
			lines.append("FAIL meta: \"params\" is not an object")
			return []
		overrides = po
	if preset != "" and not PRESETS.has(preset):
		lines.append("note: preset \"%s\" has no thresholds yet, using the map's default" % preset)
		preset = ""
	if preset == "":
		var small := MapGenParams.p1_small()
		if m.two_front:
			preset = "two_front"
		elif m.width == small.width and m.height == small.height:
			preset = "small"
		else:
			preset = "large"
	var base: MapGenParams
	match preset:
		"small":
			base = MapGenParams.p1_small()
		"two_front":
			base = MapGenParams.two_front()
		"spit":
			base = MapGenParams.spit()
		_:
			base = MapGenParams.default_preset()
	var r := MapGenParams.from_dict(overrides, base)
	if r["params"] == null:
		lines.append("FAIL meta: params: %s" % "; ".join(r["errors"]))
		return []
	return [r["params"], preset + (" + params" if not overrides.is_empty() else "")]


## Appends "routes changed" / "flood changed" when report.txt exists and its route / flood
## lines differ from this run's.
static func _compare(dir: String, lines: PackedStringArray) -> void:
	var path := "%s/report.txt" % dir
	if not FileAccess.file_exists(path):
		return
	var old := FileAccess.get_file_as_string(path).split("\n")
	for pair: Array in [["route ", "routes"], ["flood ", "flood"]]:
		if _lines_with(old, pair[0]) != _lines_with(lines, pair[0]):
			lines.append("%s changed (against report.txt)" % pair[1])


static func _lines_with(lines: PackedStringArray, prefix: String) -> PackedStringArray:
	var out := PackedStringArray()
	for l in lines:
		if l.begins_with(prefix):
			out.append(l.strip_edges())
	return out


## A short digest of `cells` (text coords in order), so a changed route shows in the report.
static func _cells_hash(m: GenMap, cells: Array) -> String:
	var parts := PackedStringArray()
	for c: Vector2i in cells:
		parts.append(_txt(m, c))
	return ";".join(parts).sha256_text().substr(0, 12)


static func _txt(m: GenMap, c: Vector2i) -> String:
	if c == GenMap.NO_CELL:
		return "-"
	var t := m.grid.text_of(c)
	return "(%d,%d)" % [t.x, t.y]
