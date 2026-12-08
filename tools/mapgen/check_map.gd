extends SceneTree
## LT-228 (LT-210 §2.1 step 2, §2.5): re-validates a saved or candidate map. Run headless:
##   Godot --headless --path . -s res://tools/mapgen/check_map.gd -- --map <dir>
## <dir> holds map.json (optionally meta.json for the thresholds and report.txt to compare
## with). Prints the report (MapCheck: parse errors, C1-C12 findings, routes, flood table).
## Exit 0 valid, 1 on any failure (each listed on its own line), 2 on bad arguments.

const MapCheck := preload("res://tools/mapgen/map_check.gd")


func _initialize() -> void:
	quit(_main())


func _main() -> int:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--map")
	var dir := args[i + 1] if i >= 0 and i + 1 < args.size() else ""
	if dir == "" or dir.begins_with("--"):
		printerr("usage: -- --map <dir with map.json>")
		return 2
	var res := MapCheck.check(dir.trim_suffix("/"))
	for line: String in res["lines"]:
		print(line)
	return 0 if res["ok"] else 1
