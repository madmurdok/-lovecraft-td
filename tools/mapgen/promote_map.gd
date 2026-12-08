extends SceneTree
## LT-227 (LT-210 §2.1 step 5): picks the played map. Run headless:
##   Godot --headless --path . -s res://tools/mapgen/promote_map.gd -- --name <map>
## Parses maps/<name>/map.json (MapDef.parse_root; check_map replaces this check later), copies
## it byte for byte to data/map.json, replaces data/map_art/ with maps/<name>/map_art/ (removed
## when the map has none) and writes maps/current.txt. Exit 2 on bad arguments, 1 when the map
## is missing or invalid or a file cannot be written (nothing is changed before the check passes).

const MAPS := "res://maps"
const DATA := "res://data"


func _initialize() -> void:
	quit(_main())


func _main() -> int:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--name")
	var map_name := args[i + 1] if i >= 0 and i + 1 < args.size() else ""
	if map_name == "" or map_name.begins_with("_") or map_name.contains("/") \
			or map_name.contains("\\") or map_name.contains(".."):
		printerr("usage: -- --name <map under maps/>")
		return 2
	var src := "%s/%s" % [MAPS, map_name]
	var bytes := FileAccess.get_file_as_bytes("%s/map.json" % src)
	if bytes.is_empty():
		printerr("promote_map: no %s/map.json" % src)
		return 1
	var root: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not root is Dictionary:
		printerr("promote_map: %s/map.json: not a JSON object" % src)
		return 1
	var errors: Array[String] = []
	MapDef.parse_root(root, errors)
	if not errors.is_empty():
		for e: String in errors:
			printerr("promote_map: ", e)
		return 1
	var f := FileAccess.open("%s/map.json" % DATA, FileAccess.WRITE)
	if f == null:
		printerr("promote_map: cannot write data/map.json")
		return 1
	f.store_buffer(bytes)
	f.close()
	if not _replace_dir("%s/map_art" % src, "%s/map_art" % DATA):
		return 1
	var cur := FileAccess.open("%s/current.txt" % MAPS, FileAccess.WRITE)
	if cur == null:
		printerr("promote_map: cannot write maps/current.txt")
		return 1
	cur.store_string(map_name + "\n")
	cur.close()
	print("promote_map: %s -> data/map.json" % map_name)
	return 0


## Makes dst a copy of src (files only, flat); dst is removed when src is absent.
func _replace_dir(src: String, dst: String) -> bool:
	if DirAccess.dir_exists_absolute(dst):
		for n in DirAccess.get_files_at(dst):
			DirAccess.remove_absolute("%s/%s" % [dst, n])
		DirAccess.remove_absolute(dst)
	if not DirAccess.dir_exists_absolute(src):
		return true
	if DirAccess.make_dir_recursive_absolute(dst) != OK:
		printerr("promote_map: cannot create ", dst)
		return false
	for n in DirAccess.get_files_at(src):
		if DirAccess.copy_absolute("%s/%s" % [src, n], "%s/%s" % [dst, n]) != OK:
			printerr("promote_map: cannot copy ", n)
			return false
	return true
