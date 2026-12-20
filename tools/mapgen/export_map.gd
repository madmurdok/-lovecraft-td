extends SceneTree
## LT-182 §3: exports one generated map as lab data files (tools/balance/maps/, a variant's
## "files" key). Run headless:
##   Godot --headless --path . -s res://tools/mapgen/export_map.gd -- \
##     --preset small|large|two_front|spit --seed N --out <dir> [--waves <file>] [--name <stem>]
##     [--params <json object>] [--sides auto|land|sea|<csv>] [--rift <json object>]
##     [--rift-per <d>]
## MapGenerator.generate on the preset (with --params' keys applied, MapGenParams.from_dict;
## LT-196) at seed N writes (<name> = --name, default <preset>_s<N>)
##   <out>/<name>.map.json   GenMap.to_map_dict() (v2: version, width, height, grid, rows,
##                           plus "two_front": true on a two-front map; v3 with heights and
##                           footprint on the spit, LT-229)
##   <out>/<name>.islands.svg  LT-238: on a map with heights (spit), IslandArt.svg (LT-210 §9.1)
##   <out>/<name>.waves.json the waves file (default res://data/waves.json). One-front map:
##                           every group's "route" set to MapDef's route id of entry
##                           (gi mod entries), gi the group's index in its wave, so the
##                           groups of a wave cycle through the entries; each wave's
##                           "side" and "rift" are dropped (LT-198 P2).
##                           Two-front map (LT-196 §2.1): no group "route" (the sim's round
##                           robin over the side's routes), a "side" per wave (--sides: auto,
##                           default = "sea" when a group is a deep_one, else "land"; land or sea
##                           = every wave; a csv = one land/sea per wave) and a "rift" block on
##                           every land wave: DEFAULT_RIFT with --rift's keys over it, spawns
##                           = rift_hybrids(n, --rift-per) hybrids (n = the wave's group
##                           creatures, d default RIFT_PER) unless --rift gives "spawns", which
##                           are then written verbatim. A group whose enemy has no front
##                           for its wave's side becomes hybrids of about the same HP
##                           (fit_fronts, LT-198), one printed line each.
## --sides, --rift and --rift-per on a one-front preset, an unknown --rift key, --rift-per
## together with --rift "spawns", a --rift-per below 1 or a csv of the wrong length: exit 2.
## A waves file with a flood "level" on a map without heights (every preset but spit): exit 2,
## nothing written (LT-236; use --waves tests/fixtures/lab_waves_lt198.json for the old presets).
## Prints one line (after any fit_fronts lines): the files, the entries and the attempts. Exit 2 on bad arguments, 1 when the
## generator hit its attempt cap, MapDef rejects the generated map (no route ids; nothing is
## written) or a file cannot be read or written.


func _initialize() -> void:
	quit(_main())


func _main() -> int:
	var args := OS.get_cmdline_user_args()
	var preset := _opt(args, "--preset", "small")
	var seed_text := _opt(args, "--seed", "")
	var out_dir := _opt(args, "--out", "")
	var waves_file := _opt(args, "--waves", "res://data/waves.json")
	var p: MapGenParams
	var usage := "usage: -- --preset small|large|two_front|spit --seed N --out <dir>" \
		+ " [--waves <file>] [--name <stem>] [--params <json>] [--sides auto|land|sea|<csv>]" \
		+ " [--rift <json>] [--rift-per <d>]"
	match preset:
		"small":
			p = MapGenParams.p1_small()
		"large":
			p = MapGenParams.p1_large()
		"two_front":
			p = MapGenParams.two_front()
		"spit":
			p = MapGenParams.spit()
		_:
			printerr("unknown --preset \"%s\" (small|large|two_front|spit)" % preset)
			return 2
	if not seed_text.is_valid_int() or out_dir == "":
		printerr(usage)
		return 2
	var map_seed := int(seed_text)
	# LT-196: --params overrides the preset's keys.
	if args.has("--params"):
		var pd: Variant = JSON.parse_string(_opt(args, "--params", ""))
		if not pd is Dictionary:
			printerr("export_map: --params: not a JSON object")
			return 2
		var parsed := MapGenParams.from_dict(_ints(pd), p)
		if parsed["params"] == null:
			for e: String in parsed["errors"]:
				printerr("export_map: --params: ", e)
			return 2
		p = parsed["params"]
	var two_front := p.fronts == 2
	var front_flags := ["--sides", "--rift", "--rift-per"]
	if not two_front:
		for flag: String in front_flags:
			if args.has(flag):
				printerr("export_map: %s needs a two-front map (--preset two_front)" % flag)
				return 2
	var rift := DEFAULT_RIFT.duplicate(true)
	var per := RIFT_PER
	if two_front:
		if args.has("--rift"):
			var ro: Variant = JSON.parse_string(_opt(args, "--rift", ""))
			if not ro is Dictionary:
				printerr("export_map: --rift: not a JSON object")
				return 2
			for k: Variant in ro:
				if not DEFAULT_RIFT.has(k) and k != "spawns":
					printerr("export_map: --rift: unknown key \"%s\" (%s, spawns)" % [k,
						", ".join(DEFAULT_RIFT.keys())])
					return 2
				rift[k] = ro[k]
			_ints(rift)
		if args.has("--rift-per"):
			var per_text := _opt(args, "--rift-per", "")
			if not per_text.is_valid_int() or int(per_text) < 1:
				printerr("export_map: --rift-per: an int >= 1, not \"%s\"" % per_text)
				return 2
			if rift.has("spawns"):
				printerr("export_map: --rift-per together with --rift \"spawns\" (verbatim)")
				return 2
			per = int(per_text)
	var res := MapGenerator.generate(map_seed, p)
	if res.map == null:
		printerr("export_map: no map: ", res.error)
		return 1
	var waves = _read_json(waves_file)
	if not waves is Dictionary or not waves.get("waves") is Array:
		printerr("export_map: %s: not a waves file (an object with a \"waves\" array)" % waves_file)
		return 1
	# LT-236: a `level` flood needs a v3 map with heights; the loader rejects the pair, so
	# refuse here instead of writing an unloadable waves file.
	if has_level_flood(waves) and not res.map.to_map_dict().has("heights"):
		printerr("export_map: %s has a \"level\" flood but preset \"%s\" makes a map without"
			% [waves_file, preset] + " heights; pass --waves with volume floods (e.g."
			+ " tests/fixtures/lab_waves_lt198.json) or use a spit preset; nothing written")
		return 2
	var ids := route_ids(res.map)
	if ids.is_empty():
		printerr("export_map: no route ids (MapDef rejected the generated map); nothing written")
		return 1
	if two_front:
		var sides := resolve_sides(_opt(args, "--sides", "auto"), waves)
		if sides.is_empty():
			return 2
		var enemies = _read_json(ENEMIES_FILE)
		if not enemies is Dictionary or not enemies.get("enemies") is Dictionary \
				or not enemies["enemies"].get(FRONT_SUB) is Dictionary:
			printerr("export_map: %s: no \"enemies\" object with \"%s\"" % [ENEMIES_FILE,
				FRONT_SUB])
			return 1
		for line in fit_fronts(waves, sides, enemies["enemies"]):
			print("export_map: ", line)
		set_sides(waves, sides, rift, per)
	else:
		cycle_routes(waves, ids)
	var name := _opt(args, "--name", "%s_s%d" % [preset, map_seed])
	if name == "" or name.get_file() != name:
		printerr("export_map: --name: a file stem, not \"%s\"" % name)
		return 2
	var map_path := out_dir.path_join(name + ".map.json")
	var waves_path := out_dir.path_join(name + ".waves.json")
	var map_dict := res.map.to_map_dict()
	if DirAccess.make_dir_recursive_absolute(out_dir) != OK \
			or not _write_json(map_path, map_dict) \
			or not _write_json(waves_path, waves):
		return 1
	var svg_path := ""
	if map_dict.has("heights"):  # LT-238 (LT-210 §9.1): a spit map's island outlines
		var def := MapDef.parse_root(map_dict, [] as Array[String])
		svg_path = out_dir.path_join(name + ".islands.svg")
		if def == null or not IslandArt.write_svg(def, svg_path):
			printerr("export_map: cannot write ", svg_path)
			return 1
	print("export_map: %s %s%s entries %d (%s) attempts %d" % [map_path, waves_path,
		" " + svg_path if svg_path != "" else "", ids.size(), ", ".join(ids), res.attempts])
	return 0


## LT-236: true when any wave of `waves` has a flood block with a "level" key (a sea-level
## flood, which only a v3 map with heights can take).
static func has_level_flood(waves: Dictionary) -> bool:
	for w in waves["waves"]:
		if w is Dictionary and w.get("flood") is Dictionary and w["flood"].has("level"):
			return true
	return false


## The route ids of `m`'s entries in entry order, as MapDef v2 names them (entries[i] <->
## route_ids[i]): "entry_<i+1>" on a one-front map; land_1..k then sea_1..m on a two-front one,
## so that case takes them from MapDef itself. Empty, after printing MapDef's errors, when that
## parse fails.
static func route_ids(m: GenMap) -> PackedStringArray:
	var out := PackedStringArray()
	if not m.two_front:
		for i in m.entries.size():
			out.append(MapDef.ENTRY_ROUTE_PREFIX + str(i + 1))
		return out
	var errors: Array[String] = []
	var def := MapDef.parse_root(m.to_map_dict(), errors)
	if def == null:
		for e in errors:
			printerr("export_map: ", e)
		return out
	return def.route_ids


## Sets every group's "route" of `waves` (a parsed waves.json) to ids[gi mod ids.size()], gi
## the group's index in its wave, and drops each wave's "side" and "rift" (LT-198 P2: a
## one-front map rejects a side, and the base data/waves.json is two-front). Whole-number
## floats from the JSON parser go back to ints.
static func cycle_routes(waves: Dictionary, ids: PackedStringArray) -> void:
	for w in waves["waves"]:
		if not w is Dictionary:
			continue
		w.erase("side")
		w.erase("rift")
		if not w.get("groups") is Array:
			continue
		var groups: Array = w["groups"]
		for gi in groups.size():
			if groups[gi] is Dictionary and not ids.is_empty():
				groups[gi]["route"] = ids[gi % ids.size()]
	_ints(waves)


## LT-168 §3.1's rift block (the shipped 0.23.0 waves have none); export_map's base for every
## land wave of a two-front map, --rift's keys over it. Spawns come from rift_block.
const DEFAULT_RIFT := {"count": 3, "near": 12, "spread": 4, "at_s": 10, "open_s": 8}
## LT-196 §2.1 (owner Q1, "Масштаб по волне"): default divisor d, one hybrid per d group
## creatures of the wave (k = 1/4).
const RIFT_PER := 4
const RIFT_TYPE := "hybrid"  ## LT-168 Q4: the land type every land wave already fights


## LT-196 §2.1: one front per wave of `waves` from the --sides argument `arg`: "auto"
## (auto_sides), "land" or "sea" (every wave) or a csv of land/sea with one item per wave.
## Empty, after printing why, on a bad value or a csv of the wrong length.
static func resolve_sides(arg: String, waves: Dictionary) -> PackedStringArray:
	var n: int = waves["waves"].size()
	var out := PackedStringArray()
	if arg == "auto":
		return auto_sides(waves)
	if arg in MapDef.FRONTS:
		for i in n:
			out.append(arg)
		return out
	var items := arg.split(",")
	if items.size() != n:
		printerr("export_map: --sides: %d items for %d waves" % [items.size(), n])
		return PackedStringArray()
	for item in items:
		var side := item.strip_edges()
		if not side in MapDef.FRONTS:
			printerr("export_map: --sides: \"%s\" is not auto, land, sea or a csv of them" % arg)
			return PackedStringArray()
		out.append(side)
	return out


## LT-168 §2.3's mechanical side table: "sea" for a wave with a deep_one group or a
## `flood` block (the loader needs side "sea" for a flood), else "land".
static func auto_sides(waves: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for w: Variant in waves["waves"]:
		var sea: bool = w is Dictionary and w.has("flood")
		if w is Dictionary and w.get("groups") is Array:
			for g: Variant in w["groups"]:
				if g is Dictionary and g.get("type") == "deep_one":
					sea = true
		out.append(MapDef.FRONTS[1] if sea else MapDef.FRONTS[0])
	return out


## LT-198 (owner Q1): the enemies file fit_fronts reads ("fronts" and "hp" per type).
const ENEMIES_FILE := "res://data/enemies.json"
## LT-198: the type a group off its enemy's fronts becomes (no "fronts": both sides).
const FRONT_SUB := "hybrid"


## LT-198 (owner Q1 "Пересобрать все"): every group of wave i whose enemy has "fronts" without
## sides[i] (a shoggoth at sea, a Deep One on land) becomes a FRONT_SUB group of about the same
## total HP: count = round(count * hp / FRONT_SUB's hp), at least 1; its other keys stay (so
## the export loads). `enemies` is enemies.json's "enemies" object; a type not in it is left
## alone. Returns one line per replaced group.
static func fit_fronts(waves: Dictionary, sides: PackedStringArray,
		enemies: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	var sub_hp := float(enemies[FRONT_SUB]["hp"])
	var list: Array = waves["waves"]
	for i in list.size():
		var groups: Array = list[i].get("groups", []) if list[i] is Dictionary else []
		for gi in groups.size():
			var g: Variant = groups[gi]
			if not g is Dictionary:
				continue
			var e: Variant = enemies.get(g.get("type"))
			if not e is Dictionary or not e.get("fronts") is Array or sides[i] in e["fronts"]:
				continue
			var n := maxi(1, roundi(float(g.get("count", 0)) * float(e["hp"]) / sub_hp))
			out.append("waves[%d].groups[%d]: %s x%d -> %s x%d (no front %s)" % [i, gi,
				g["type"], int(g.get("count", 0)), FRONT_SUB, n, sides[i]])
			g["type"] = FRONT_SUB
			g["count"] = n
	return out


## LT-196 §2.1: writes a two-front waves file in place. Wave i gets "side" = sides[i] and, on a
## land wave, "rift" = rift_block(wave, rift, d); a sea wave keeps no rift. Every group's
## "route" is dropped (the sim round-robins over the side's routes). Whole-number floats go
## back to ints.
static func set_sides(waves: Dictionary, sides: PackedStringArray, rift: Dictionary,
		d: int = RIFT_PER) -> void:
	var list: Array = waves["waves"]
	for i in list.size():
		var w: Dictionary = list[i]
		for g: Variant in w.get("groups", []):
			if g is Dictionary:
				g.erase("route")
		w["side"] = sides[i]
		w.erase("rift")
		if sides[i] == MapDef.FRONTS[0]:
			w["rift"] = rift_block(w, rift, d)
	_ints(waves)


## LT-196 §2.1 (owner Q1): rift hybrids for a wave of `n` group creatures at divisor `d`:
## round(n / d), halves up, at least 1.
@warning_ignore("integer_division")
static func rift_hybrids(n: int, d: int) -> int:
	return maxi(1, (n + d / 2) / d)


## LT-196 §2.1: the rift block of land wave `wave`: a copy of `base` (DEFAULT_RIFT with --rift's
## keys); when `base` has no "spawns", spawns = [rift_hybrids(n, d) hybrids], n the sum of the
## wave's group counts; else `base`'s spawns verbatim.
static func rift_block(wave: Dictionary, base: Dictionary, d: int) -> Dictionary:
	var out := base.duplicate(true)
	if out.has("spawns"):
		return out
	var n := 0
	for g: Variant in wave.get("groups", []):
		if g is Dictionary:
			n += int(g.get("count", 0))
	out["spawns"] = [{"type": RIFT_TYPE, "count": rift_hybrids(n, d)}]
	return out


## LT-219: the text every library map.json is written as (also the map editor's save): ints
## restored (in place), tab-free one-space indent, keys in insertion order, a final newline.
static func json_text(data: Variant) -> String:
	return JSON.stringify(_ints(data), " ", false) + "\n"


## JSON.parse gives floats only; turns whole-number floats back into ints, in place.
static func _ints(v: Variant) -> Variant:
	if v is float and v == floorf(v) and absf(v) < 1e15:
		return int(v)
	if v is Dictionary:
		for k in v:
			v[k] = _ints(v[k])
	elif v is Array:
		for i in v.size():
			v[i] = _ints(v[i])
	return v


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


static func _write_json(path: String, data: Variant) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("export_map: cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(json_text(data))
	f.close()
	return true


static func _opt(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback
