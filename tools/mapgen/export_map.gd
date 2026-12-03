extends SceneTree
## LT-182 §3: exports one generated map as lab data files (tools/balance/maps/, a variant's
## "files" key). Run headless:
##   Godot --headless --path . -s res://tools/mapgen/export_map.gd -- \
##     --preset small|large|two_front --seed N --out <dir> [--waves <file>]
## MapGenerator.generate on the preset at seed N writes
##   <out>/<preset>_s<N>.map.json   GenMap.to_map_dict() (v2: version, width, height, grid, rows,
##                                  plus "two_front": true on a two-front map)
##   <out>/<preset>_s<N>.waves.json the waves file (default res://data/waves.json) with every
##                                  group's "route" set to MapDef's route id of entry
##                                  (gi mod entries), gi the group's index in its wave, so the
##                                  groups of a wave cycle through the entries.
## Prints one line: the files, the entries and the attempts. Exit 2 on bad arguments, 1 when the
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
	match preset:
		"small":
			p = MapGenParams.p1_small()
		"large":
			p = MapGenParams.p1_large()
		"two_front":
			p = MapGenParams.two_front()
		_:
			printerr("unknown --preset \"%s\" (small|large|two_front)" % preset)
			return 2
	if not seed_text.is_valid_int() or out_dir == "":
		printerr("usage: -- --preset small|large|two_front --seed N --out <dir> [--waves <file>]")
		return 2
	var map_seed := int(seed_text)
	var res := MapGenerator.generate(map_seed, p)
	if res.map == null:
		printerr("export_map: no map: ", res.error)
		return 1
	var waves = _read_json(waves_file)
	if not waves is Dictionary or not waves.get("waves") is Array:
		printerr("export_map: %s: not a waves file (an object with a \"waves\" array)" % waves_file)
		return 1
	var ids := route_ids(res.map)
	if ids.is_empty():
		printerr("export_map: no route ids (MapDef rejected the generated map); nothing written")
		return 1
	cycle_routes(waves, ids)
	var name := "%s_s%d" % [preset, map_seed]
	var map_path := out_dir.path_join(name + ".map.json")
	var waves_path := out_dir.path_join(name + ".waves.json")
	if DirAccess.make_dir_recursive_absolute(out_dir) != OK \
			or not _write_json(map_path, res.map.to_map_dict()) \
			or not _write_json(waves_path, waves):
		return 1
	print("export_map: %s %s entries %d (%s) attempts %d" % [map_path, waves_path, ids.size(),
		", ".join(ids), res.attempts])
	return 0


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
	var r := ConfigReader.new("map.json")
	var def := MapDef.parse(r, m.to_map_dict())
	if def == null or not r.errors.is_empty():
		for e in r.errors:
			printerr("export_map: ", e)
		return out
	return def.route_ids


## Sets every group's "route" of `waves` (a parsed waves.json) to ids[gi mod ids.size()], gi
## the group's index in its wave. Whole-number floats from the JSON parser go back to ints.
static func cycle_routes(waves: Dictionary, ids: PackedStringArray) -> void:
	for w in waves["waves"]:
		if not w is Dictionary or not w.get("groups") is Array:
			continue
		var groups: Array = w["groups"]
		for gi in groups.size():
			if groups[gi] is Dictionary and not ids.is_empty():
				groups[gi]["route"] = ids[gi % ids.size()]
	_ints(waves)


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
	f.store_string(JSON.stringify(data, " ", false) + "\n")
	f.close()
	return true


static func _opt(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback
