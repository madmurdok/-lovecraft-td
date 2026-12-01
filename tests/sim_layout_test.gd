class_name SimLayoutTest
extends GdUnitTestSuite
## LT-134/S3: pins the sim/ bottom layout (docs/design/LT-134-sim-folders.md §6).
##  1. each kernel/api/grid class lives in its folder, next to its .uid;
##  2. kernel/, api/ and grid/ name no class whose file lies outside those three folders;
##  3. sim/defs/ names no sim/core/ class except sim/core/traits/ (the allowed defs -> traits edge);
##  4. SimState declares no enum (the vocabulary is SimEnums).

const KERNEL := "res://sim/kernel/"
const API := "res://sim/api/"
const GRID := "res://sim/grid/"
const BOTTOM := [KERNEL, API, GRID]
const DEFS_DIR := "res://sim/defs"
const CORE := "res://sim/core/"
const TRAITS := "res://sim/core/traits/"
const SIM_STATE := "res://sim/core/sim_state.gd"

const HOMES := {
	"SimTime": KERNEL, "SimRng": KERNEL, "ConfigReader": KERNEL,
	"SimEvent": API, "SimCommand": API, "SimEnums": API,
	"GridTopology": GRID, "GridFactory": GRID, "SquareGrid": GRID, "HexGrid": GRID,
	"RouteProvider": GRID, "FixedRouteProvider": GRID,
	"WalkField": GRID, "FieldRouteProvider": GRID,
}


## class name -> script path, from the project's global class list.
func _class_paths() -> Dictionary:
	var out := {}
	for c: Dictionary in ProjectSettings.get_global_class_list():
		out[str(c["class"])] = str(c["path"])
	return out


func _under_bottom(path: String) -> bool:
	for d: String in BOTTOM:
		if path.begins_with(d):
			return true
	return false


## `file:line: Name` for every code line (comments and strings blanked) naming one of `names`.
func _naming_hits(scan: SimBoundaryTest, file: String, text: String, names: Array) -> Array[String]:
	if names.is_empty():
		return []
	return scan._find(file, scan._code_lines(text), "\\b(?:" + "|".join(names) + ")\\b")


func _scan_files(scan: SimBoundaryTest, dirs: Array, names: Array) -> Dictionary:
	var hits: Array[String] = []
	var walked := 0
	for dir: String in dirs:
		for f in scan._gd_files(dir):
			walked += 1
			hits.append_array(_naming_hits(scan, f, FileAccess.get_file_as_string(f), names))
	return {"hits": hits, "walked": walked}


func test_1_classes_live_in_their_folders_with_their_uid() -> void:
	var paths := _class_paths()
	var wrong: Array[String] = []
	var no_uid: Array[String] = []
	for cls: String in HOMES:
		var p: String = paths.get(cls, "")
		if p.get_base_dir() + "/" != HOMES[cls]:
			wrong.append("%s is at '%s', want %s" % [cls, p, HOMES[cls]])
		elif not FileAccess.file_exists(p + ".uid"):
			no_uid.append(cls)
	assert_int(HOMES.size()).is_equal(14)
	assert_array(wrong).override_failure_message(
		"class not in its folder: " + "; ".join(wrong)).is_empty()
	assert_array(no_uid).override_failure_message(
		".uid missing next to: " + ", ".join(no_uid)).is_empty()


func test_2_bottom_blocks_name_nothing_above_them() -> void:
	var outside: Array = []
	for cls: String in _class_paths():
		if not _under_bottom(_class_paths()[cls]):
			outside.append(cls)
	var scan := SimBoundaryTest.new()
	var r := _scan_files(scan, BOTTOM, outside)
	var probe := _naming_hits(scan, "kernel/probe.gd", "var g := GameConfig.new()", ["GameConfig"])
	var near := _naming_hits(scan, "kernel/probe.gd",
		"# GameConfig\nvar s := \"GameConfig\"\nvar t := SimTime.new()", ["GameConfig"])
	scan.free()
	assert_int(r["walked"]).is_greater(10)  # kernel (3), api (3), grid (6) at least
	assert_bool(outside.has("GameConfig")).is_true()
	assert_bool(outside.has("SimTime")).is_false()
	assert_int(probe.size()).is_equal(1)
	assert_array(near).is_empty()
	assert_array(r["hits"]).override_failure_message(
		"kernel/api/grid names a class above it: " + ", ".join(r["hits"])).is_empty()


func test_3_defs_do_not_name_core_runtime() -> void:
	var core_classes: Array = []
	var paths := _class_paths()
	for cls: String in paths:
		var p: String = paths[cls]
		if p.begins_with(CORE) and not p.begins_with(TRAITS):
			core_classes.append(cls)
	var scan := SimBoundaryTest.new()
	var r := _scan_files(scan, [DEFS_DIR], core_classes)
	var probe := _naming_hits(scan, "defs/probe.gd", "return AllySystem.ALLY_CONTACT", core_classes)
	scan.free()
	assert_int(r["walked"]).is_greater(5)
	assert_bool(core_classes.has("AllySystem")).is_true()
	assert_bool(core_classes.has("TraitCatalog")).is_false()  # traits/ is the allowed edge
	assert_int(probe.size()).is_equal(1)
	assert_array(r["hits"]).override_failure_message(
		"sim/defs names sim/core runtime: " + ", ".join(r["hits"])).is_empty()


func test_4_sim_state_declares_no_enum() -> void:
	var scan := SimBoundaryTest.new()
	var re := "^\\s*enum\\b"
	var hits := scan._find(SIM_STATE, scan._code_lines(FileAccess.get_file_as_string(SIM_STATE)), re)
	var probe := scan._find("p.gd", scan._code_lines("enum Phase { BUILD }"), re)
	var near := scan._find("p.gd", scan._code_lines("# enum Phase\nvar x := SimEnums.Phase.BUILD"), re)
	scan.free()
	assert_bool(FileAccess.file_exists(SIM_STATE)).is_true()
	assert_int(probe.size()).is_equal(1)
	assert_array(near).is_empty()
	assert_array(hits).override_failure_message(
		"SimState declares an enum (use SimEnums): " + ", ".join(hits)).is_empty()
