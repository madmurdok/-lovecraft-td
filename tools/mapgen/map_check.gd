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
## changed" for route / flood lines that differ from it.
## 4. (LT-238, LT-210 §9) "WARN island <id>: ..." for every map_art/island_<id>.png that no
##    longer fits its island (IslandArt.warnings); a warning does not fail the check. Writing
##    map_art/islands.svg is check_map.gd's (this check reads only).

const PRESETS := ["small", "large", "two_front", "spit"]


## {"ok": bool, "lines": PackedStringArray (the report, one finding per line)}. `dir` holds
## map.json (and optionally meta.json, report.txt).
static func check(dir: String) -> Dictionary:
	var a := analyse(dir)
	return {"ok": a["ok"], "lines": a["lines"]}


## LT-230 (LT-210 §2.7): check() with the pieces the map viewer draws, same run, same lines:
##   "ok", "lines"  as check()
##   "root"         map.json's object, null when missing or not an object
##   "def"          the MapDef, null when parse failed
##   "map"          the GenMap the metric ran on; when parse failed, the rows (and heights when
##                  they load) as a GenMap for drawing only, null when even that fails
##   "params"       the MapGenParams of the thresholds (null before / on a meta failure)
##   "preset"       their label ("spit", "large + params"; "" before)
##   "meta"         meta.json's object ({} without one or when it is not an object)
##   "report"       the ChokepointMetric.MetricReport, null when the metric did not run
##   "checks"       one {"code", "status": "pass" | "fail" | "skipped", "findings":
##                  PackedStringArray, "cells": Array[Vector2i]} per check, in report order:
##                  parse, meta, then S1/S2 when they failed, C1-C7, C8-C9 on a two-front map,
##                  C10-C12 on a map with heights. A finding's cells (check_cells) are the text
##                  coordinates it names; a route finding naming none ("route 1 ...") takes that
##                  route's cells; C7 takes every cell c7_clickable lists.
## LT-219: with `map_root` (a map.json object) the check runs on it instead of `<dir>/map.json`;
## meta.json, report.txt and map_art/ still come from `dir` (the map editor's live check).
static func analyse(dir: String, map_root: Variant = null) -> Dictionary:
	var out := {"ok": false, "root": null, "def": null, "map": null, "params": null,
		"preset": "", "meta": {}, "report": null, "checks": []}
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/meta.json" % dir)) \
		if FileAccess.file_exists("%s/meta.json" % dir) else {}
	if meta is Dictionary:
		out["meta"] = meta  # the provenance, also when the map itself fails to parse
	var lines := PackedStringArray()
	lines.append("check_map: %s" % dir)
	var ok := _check(dir, lines, out, map_root)
	lines.append("result: %s" % ("PASS" if ok else "FAIL"))
	out["ok"] = ok
	out["lines"] = lines
	return out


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


static func _check(dir: String, lines: PackedStringArray, out: Dictionary,
		map_root: Variant = null) -> bool:
	var checks: Array = out["checks"]
	var root: Variant = map_root
	if not map_root is Dictionary:
		var text := FileAccess.get_file_as_string("%s/map.json" % dir)
		if text == "":
			lines.append("FAIL parse: no %s/map.json" % dir)
			checks.append(_entry("parse", false, ["no map.json"], []))
			return false
		root = JSON.parse_string(text)
		if not root is Dictionary:
			lines.append("FAIL parse: map.json is not a JSON object")
			checks.append(_entry("parse", false, ["map.json is not a JSON object"], []))
			return false
	out["root"] = root
	var errors: Array[String] = []
	var def := MapDef.parse_root(root, errors)
	if def == null:
		for e in errors:
			lines.append("FAIL parse: %s" % e)
		var shown := _drawable(root)
		out["map"] = shown
		var cells: Array[Vector2i] = []
		if shown != null:
			for e in errors:
				cells.append_array(_named_cells(shown.grid, e))
		checks.append(_entry("parse", false, errors, cells))
		return false
	out["def"] = def
	checks.append(_entry("parse", true, [], []))
	lines.append("parse: ok (version %d%s)" % [def.version, ", two_front" if def.two_front else ""])
	var heights: Array = root["heights"] if def.version == 3 else []
	var m := GenMap.from_rows(def.grid.kind(), root["rows"], heights)
	if m == null:
		lines.append("FAIL metric: the rows do not load as a generator map")
		checks.append(_entry("metric", false, ["the rows do not load as a generator map"], []))
		return false
	m.two_front = def.two_front
	out["map"] = m
	var pr := _params(dir, m, lines)
	if pr.is_empty():
		checks.append(_entry("meta", false, [lines[lines.size() - 1].trim_prefix("FAIL meta: ")], []))
		return false
	checks.append(_entry("meta", true, [], []))
	var p: MapGenParams = pr[0]
	out["params"] = p
	out["preset"] = pr[1]
	var rep := ChokepointMetric.evaluate(m, p)
	out["report"] = rep
	_metric_checks(m, p, rep, checks)
	lines.append("metric (%s): %s" % [pr[1], "PASS" if rep.passed else "FAIL " + ",".join(rep.reasons)])
	for d in rep.details:
		lines.append("FAIL %s" % d)
	for ri in rep.routes.size():
		var r: Array = rep.routes[ri]
		lines.append("route %s: %d steps, cells %s" % [route_id(def, m, ri),
			rep.lengths[ri] if ri < rep.lengths.size() else -1, _cells_hash(m, r)])
	for row: Array in rep.flood_table:
		lines.append("flood level %d: %d cells, nearest %s at %d cells from L"
			% [row[0], row[1], _txt(m, row[3]), row[2]])
	_compare(dir, lines)
	lines.append_array(IslandArt.warnings(def, "%s/map_art" % dir))
	return rep.passed


## The MapDef route id of the metric's route `ri`. rep.routes follows GenMap.entries (grid order),
## route_ids follows MapDef.entries (land entries first on a two-front map), so label by the entry.
static func route_id(def: MapDef, m: GenMap, ri: int) -> String:
	var i := def.entries.find(m.entries[ri]) if ri < m.entries.size() else -1
	return def.route_ids[i] if i >= 0 and i < def.route_ids.size() else str(ri)


## LT-230: the per-check entries of a metric run (analyse's "checks" after parse and meta).
static func _metric_checks(m: GenMap, p: MapGenParams, rep: ChokepointMetric.MetricReport,
		checks: Array) -> void:
	var codes: Array[String] = []
	for code in ["S1", "S2"]:
		if rep.reasons.has(code):
			codes.append(code)
	for k in range(1, 8):
		codes.append("C%d" % k)
	if m.two_front:
		codes.append_array(["C8", "C9"])
	if not m.levels.is_empty():
		codes.append_array(["C10", "C11", "C12"])
	var stopped := rep.reasons.has("S1") or rep.reasons.has("S2")
	for code in codes:
		var findings := PackedStringArray()
		for d in rep.details:
			if d.begins_with(code + ": "):
				findings.append(d.trim_prefix(code + ": "))
		var cells: Array[Vector2i] = []
		if code == "C7" and not findings.is_empty():
			cells = ChokepointMetric.c7_clickable(m, p)
		else:
			for f in findings:
				cells.append_array(_finding_cells(m, rep, f))
		var e := _entry(code, not rep.reasons.has(code), findings, cells)
		if stopped and not code.begins_with("S"):
			e["status"] = "skipped"
		checks.append(e)


static func _entry(code: String, passed: bool, findings: Variant, cells: Array) -> Dictionary:
	var c: Array[Vector2i] = []
	for x: Vector2i in cells:
		if not c.has(x):
			c.append(x)
	return {"code": code, "status": "pass" if passed else "fail",
		"findings": PackedStringArray(findings), "cells": c}


## The cells a metric finding names; a finding naming none but "route <i>" gives that route.
static func _finding_cells(m: GenMap, rep: ChokepointMetric.MetricReport, f: String) -> Array[Vector2i]:
	var out := _named_cells(m.grid, f)
	if out.is_empty():
		var rx := RegEx.create_from_string("route (\\d+)")
		for hit in rx.search_all(f):
			var ri := hit.get_string(1).to_int()
			if ri < rep.routes.size():
				out.append_array(rep.routes[ri])
	return out


## LT-230: the cells a finding line names on `grid`: "(x,y)" / "(x, y)" text coordinates, and
## the "rows[y] / heights[y]: ... column x" form of MapDef's row errors. Off-grid ones are dropped.
static func _named_cells(grid: GridTopology, f: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var pair := RegEx.create_from_string("\\((\\d+), ?(\\d+)\\)")
	for hit in pair.search_all(f):
		out.append(grid.cell_of_text(hit.get_string(1).to_int(), hit.get_string(2).to_int()))
	var row := RegEx.create_from_string("(?:rows|heights)\\[(\\d+)\\][^\\n]*?column (\\d+)")
	for hit in row.search_all(f):
		out.append(grid.cell_of_text(hit.get_string(2).to_int(), hit.get_string(1).to_int()))
	var on: Array[Vector2i] = []
	for c in out:
		if grid.contains(c):
			on.append(c)
	return on


## A map.json that MapDef rejects, as a GenMap to draw (rows, plus heights when they load);
## null when the rows do not load.
static func _drawable(root: Dictionary) -> GenMap:
	var rows: Variant = root.get("rows")
	if not rows is Array:
		return null
	var kind := str(root.get("grid", "square"))
	var heights: Variant = root.get("heights", [])
	var m: GenMap = null
	if heights is Array and not heights.is_empty():
		m = GenMap.from_rows(kind, rows, heights)
	if m == null:
		m = GenMap.from_rows(kind, rows)
	if m != null:
		m.two_front = root.get("two_front", false) == true
	return m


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
