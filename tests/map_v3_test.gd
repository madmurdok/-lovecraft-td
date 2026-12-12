class_name MapV3Test
extends GdUnitTestSuite
## LT-228 (LT-210 §2.1-§2.3, §2.5, §5.1-§5.2, §6 C10-C12): map format v3 (heights, footprint,
## rift_cells), the lighthouse diamond, the C10-C12 metric and the check_map logic (MapCheck).
## Written from the spec on tests/fixtures/maps/v3_min: 27 x 9 hex, two_front, TOP 3, diamond
## anchor (13, 4), L cells (13,3) (13,4) (14,4) (13,5); paths (11,4) (12,4) (15,4) (16,4);
## 22 band cells. Flood table worked out by hand from the heights: level 1 floods the 3 sea-side
## cells at level 0 reachable from the sea that are >= floor away; the nearest is (24,4).
##
## Controls (code revert -> failing test), described for the verify slice in
## scratchpad/lt228-controls.md:
##  M1 MapDef.parse: MAX_VERSION back to 2 -> test_version_3_is_accepted_and_4_rejected.
##  M2 MapDef._read_heights drops the "sea cell ... level 0" error
##      -> test_check_rejects_each_broken_copy (bad height) fails.
##  M3 MapDef._read_footprint drops the band-is-rock check -> test_check_rejects_each_broken_copy
##      (band cell made path) and test_parse_rejects_footprint_cell_kinds fail.
##  M4 LighthouseFootprint.anchor accepts any 4 cells -> test_parse_rejects_a_lighthouse_that_is_
##      not_the_diamond and test_check_rejects_each_broken_copy (lighthouse moved) fail.
##  M5 ChokepointMetric.c11_slope: walkable step test `> 1` -> `> 2`
##      -> test_check_rejects_each_broken_copy (cliff) and test_c11_cliff fail.
##  M6 ChokepointMetric.c12_footprint: drop the "band cell not rock" finding -> test_c12_*.
##  M7 ChokepointMetric.c10_flood_table: dist from the anchor only -> test_flood_table fails.
##  M8 promote_map.gd: refusal block removed -> Python test_refuses_a_map_that_fails_check_map.
##  M9 GenMap.canonical: always append "|H:" -> test_canonical_unchanged_without_levels fails.

const MapCheck := preload("res://tools/mapgen/map_check.gd")
const FIXTURE := "res://tests/fixtures/maps/v3_min"
const W := 27
const SPINE := 13


func _root() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % FIXTURE))


func _parse(root: Dictionary) -> Array:
	var errors: Array[String] = []
	var def := MapDef.parse_root(root, errors)
	return [def, errors]


func _errors(root: Dictionary) -> String:
	return "\n".join(_parse(root)[1])


func _def() -> MapDef:
	return _parse(_root())[0]


func _gen(root := {}) -> GenMap:
	if root.is_empty():
		root = _root()
	var m := GenMap.from_rows("hex", root["rows"], root["heights"])
	if m != null:
		m.two_front = true
	return m


func _set_char(root: Dictionary, key: String, x: int, y: int, ch: String) -> void:
	var row: String = root[key][y]
	root[key][y] = row.substr(0, x) + ch + row.substr(x + 1)


func _c(m: GenMap, x: int, y: int) -> Vector2i:
	return m.grid.cell_of_text(x, y)


## Writes `root` (and the fixture's meta.json) to a fresh folder under the test user dir and
## returns MapCheck.check of it.
func _check_root(root: Dictionary, name: String, with_meta := true) -> Dictionary:
	var dir := TestUserDir.path("map_v3_%s" % name)
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open("%s/map.json" % dir, FileAccess.WRITE)
	f.store_string(JSON.stringify(root, " "))
	f.close()
	if with_meta:
		DirAccess.copy_absolute("%s/meta.json" % FIXTURE, "%s/meta.json" % dir)
	var res := MapCheck.check(dir)
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute("%s/%s" % [dir, n])
	DirAccess.remove_absolute(dir)
	return res


func _joined(res: Dictionary) -> String:
	return "\n".join(res["lines"])


# --- the valid map ---------------------------------------------------------------------

func test_fixture_parses_as_v3() -> void:
	var p := _parse(_root())
	assert_array(p[1]).is_empty()
	var def: MapDef = p[0]
	assert_int(def.version).is_equal(3)
	assert_bool(def.two_front).is_true()
	assert_int(def.max_height()).is_equal(3)


func test_check_passes_the_valid_v3_map() -> void:
	var res := MapCheck.check(FIXTURE)
	assert_bool(res["ok"]).override_failure_message(_joined(res)).is_true()
	assert_str(_joined(res)).contains("result: PASS")


# --- §2.3 parse -----------------------------------------------------------------------

func test_version_3_is_accepted_and_4_rejected() -> void:
	assert_str(_errors(_root())).is_equal("")
	var root := _root()
	root["version"] = 4
	assert_str(_errors(root)).is_not_equal("")


func test_v3_needs_two_front_and_hex() -> void:
	var root := _root()
	root.erase("two_front")
	assert_str(_errors(root)).contains("two_front")
	root = _root()
	root["grid"] = "square"
	assert_str(_errors(root)).contains("hex")


func test_v3_keys_on_a_v2_map_are_rejected() -> void:
	for key in ["heights", "footprint", "rift_cells"]:
		var root := _root()
		root["version"] = 2
		if key == "rift_cells":
			root.erase("heights")
			root.erase("footprint")
			root["rift_cells"] = [[5, 4]]
		var err := _errors(root)
		assert_str(err).override_failure_message(key + ": " + err).contains("\"version\": 3")


func test_parse_rejects_bad_heights() -> void:
	var root := _root()
	root.erase("heights")
	assert_str(_errors(root)).contains("heights")
	root = _root()
	root["heights"].pop_back()
	assert_str(_errors(root)).contains("expected 9 rows")
	root = _root()
	root["heights"][2] = "333"
	assert_str(_errors(root)).contains("heights[2]").contains("expected 27 characters")
	root = _root()
	_set_char(root, "heights", 5, 6, "x")
	assert_str(_errors(root)).contains("heights[6]").contains("column 5")


func test_parse_rejects_a_sea_cell_above_zero() -> void:
	var root := _root()
	_set_char(root, "heights", 22, 0, "1")
	assert_str(_errors(root)).contains("heights[0]").contains("column 22").contains("level 0")


func test_v3_needs_exactly_4_l_and_v2_keeps_its_message() -> void:
	var root := _root()
	_set_char(root, "rows", 14, 4, "#")
	assert_str(_errors(root)).contains("expected exactly 4 L")
	var v2 := {"version": 2, "width": 5, "height": 1, "grid": "hex", "rows": ["S#LL#"]}
	var errors: Array[String] = []
	MapDef.parse_root(v2, errors)
	assert_str("\n".join(errors)).contains("expected exactly one L")


func test_parse_rejects_a_lighthouse_that_is_not_the_diamond() -> void:
	var root := _root()
	_set_char(root, "rows", 13, 3, "^")
	_set_char(root, "rows", 12, 3, "L")
	assert_str(_errors(root)).contains("lighthouse diamond")


func test_footprint_matches_the_rule() -> void:
	var def := _def()
	var m := _gen()
	var fp := LighthouseFootprint.of(m.grid, _c(m, 13, 4))
	var lights: Array = fp["lighthouse"]
	assert_array(lights).has_size(4)
	assert_array(lights).contains_exactly_in_any_order([_c(m, 13, 3), _c(m, 13, 4), _c(m, 14, 4), _c(m, 13, 5)])
	for i in range(1, 4):
		assert_int(m.grid.index(lights[i])).is_greater(m.grid.index(lights[i - 1]))
	assert_array(fp["paths"]).is_equal([_c(m, 11, 4), _c(m, 12, 4), _c(m, 15, 4), _c(m, 16, 4)])
	var band: Array = fp["band"]
	assert_array(band).has_size(22)
	for c: Vector2i in band:
		var near := false
		for l: Vector2i in lights:
			near = near or m.grid.steps(c, l) <= 2
		assert_bool(near).is_true()
		assert_bool(lights.has(c) or fp["paths"].has(c)).is_false()
	assert_array(def.lighthouse_cells()).contains_exactly_in_any_order(lights)
	assert_array(def.band_paths()).is_equal(fp["paths"])
	assert_array(def.band_cells()).contains_exactly_in_any_order(band)
	assert_that(LighthouseFootprint.anchor(m.grid, lights)).is_equal(_c(m, 13, 4))


func test_parse_rejects_a_wrong_written_footprint() -> void:
	var root := _root()
	root["footprint"]["band"].pop_back()
	assert_str(_errors(root)).contains("footprint.band").contains("missing")
	root = _root()
	root["footprint"]["band"].append([0, 0])
	assert_str(_errors(root)).contains("footprint.band").contains("(0, 0)")
	root = _root()
	root["footprint"]["extra"] = []
	assert_str(_errors(root)).contains("extra")
	root = _root()
	root["footprint"]["paths"][0] = [10, 4]
	assert_str(_errors(root)).contains("footprint.paths")


func test_parse_rejects_footprint_cell_kinds() -> void:
	var root := _root()
	_set_char(root, "rows", 12, 3, "#")  # a band cell that is a path
	assert_str(_errors(root)).contains("rows[3]").contains("band cell").contains("column 12")
	root = _root()
	_set_char(root, "rows", 11, 4, "S")  # a footprint path cell that is a spawn
	assert_str(_errors(root)).contains("footprint path cell").contains("\"#\"")


func test_rift_cells() -> void:
	var root := _root()
	assert_array(_def().rift_cells).is_empty()
	root["rift_cells"] = [[5, 4], [6, 4]]
	var def: MapDef = _parse(root)[0]
	assert_that(def).is_not_null()
	assert_array(def.rift_cells).is_equal([def.grid.cell_of_text(5, 4), def.grid.cell_of_text(6, 4)])
	for bad in [[[20, 4]], [[5, 1]], [[13, 4]], [[12, 4]], [[5, 4], [5, 4]], [[99, 4]], [[5]], ["x"]]:
		root = _root()
		root["rift_cells"] = bad
		assert_str(_errors(root)).override_failure_message(str(bad)).contains("rift_cells")


func test_accessors_on_v3_and_v2() -> void:
	var def := _def()
	assert_int(def.height_at(def.grid.cell_of_text(0, 0))).is_equal(3)
	assert_int(def.height_at(def.grid.cell_of_text(22, 4))).is_equal(1)
	assert_int(def.height_at(Vector2i(-5, -5))).is_equal(0)
	var sum := Vector2.ZERO
	for c in def.lighthouse_cells():
		sum += def.grid.centre(c)
	assert_that(def.lighthouse_centre()).is_equal(sum / 4.0)
	var v2 := real_v2()
	assert_int(v2.height_at(v2.lighthouse)).is_equal(0)
	assert_int(v2.max_height()).is_equal(0)
	assert_array(v2.lighthouse_cells()).is_equal([v2.lighthouse])
	assert_that(v2.lighthouse_centre()).is_equal(v2.grid.centre(v2.lighthouse))
	assert_array(v2.band_cells()).is_empty()
	assert_array(v2.band_paths()).is_empty()


func real_v2() -> MapDef:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://maps/two_front_s1/map.json"))
	var errors: Array[String] = []
	var def := MapDef.parse_root(root, errors)
	assert_array(errors).is_empty()
	return def


# --- GenMap ----------------------------------------------------------------------------

func test_from_rows_with_heights() -> void:
	var m := _gen()
	assert_that(m).is_not_null()
	assert_that(m.lighthouse).is_equal(_c(m, 13, 4))
	assert_int(m.level_at(_c(m, 0, 0))).is_equal(3)
	assert_int(m.level_at(_c(m, 22, 4))).is_equal(1)
	assert_int(m.top_level()).is_equal(3)
	assert_array(Array(m.height_rows())).is_equal(_root()["heights"])
	var root := _root()
	root["heights"][3] = "33"
	assert_that(_gen(root)).is_null()
	root = _root()
	_set_char(root, "heights", 3, 3, "z")
	assert_that(_gen(root)).is_null()


func test_from_rows_without_heights_keeps_the_single_l() -> void:
	var m := GenMap.from_rows("hex", ["S#L#S"])
	assert_that(m).is_not_null()
	assert_int(m.levels.size()).is_equal(0)
	assert_int(m.level_at(_c(m, 1, 0))).is_equal(0)
	assert_int(m.top_level()).is_equal(0)
	assert_that(GenMap.from_rows("hex", ["S#LL#"])).is_null()


func test_v3_round_trip() -> void:
	var m := _gen()
	var d := m.to_map_dict()
	assert_int(d["version"]).is_equal(3)
	var parsed := _parse(JSON.parse_string(JSON.stringify(d)))
	assert_array(parsed[1]).is_empty()
	var def: MapDef = parsed[0]
	for c in m.grid.cells():
		assert_int(def.height_at(c)).is_equal(m.level_at(c))
	assert_array(def.band_cells()).contains_exactly_in_any_order(
		LighthouseFootprint.of(m.grid, m.lighthouse)["band"])
	assert_array(def.band_paths()).is_equal(LighthouseFootprint.of(m.grid, m.lighthouse)["paths"])
	assert_array(def.rift_cells).is_empty()
	assert_bool(d.has("rift_cells")).is_false()
	assert_that(JSON.parse_string(JSON.stringify(d["footprint"]))).is_equal(_root()["footprint"])
	var again := _gen(JSON.parse_string(JSON.stringify(d)))
	assert_str(again.digest()).is_equal(m.digest())


func test_to_map_dict_without_levels_is_the_v2_dict() -> void:
	var m := GenMap.from_rows("hex", ["S#L#S"])
	var d := m.to_map_dict()
	assert_int(d["version"]).is_equal(2)
	for key in ["heights", "footprint", "rift_cells"]:
		assert_bool(d.has(key)).is_false()
	assert_array(d.keys()).contains_exactly_in_any_order(["version", "width", "height", "grid", "rows"])


func test_canonical_unchanged_without_levels() -> void:
	var m := GenMap.from_rows("hex", ["S#L#S"])
	assert_str(m.canonical()).starts_with("mapv2|hex|5x1|").not_contains("|H:")
	var v3 := _gen()
	var bare := _gen()
	bare.levels = PackedByteArray()
	assert_str(v3.canonical()).is_equal(bare.canonical() + "|H:" + "\n".join(v3.height_rows()))
	assert_str(v3.digest()).is_not_equal(bare.digest())
	assert_str(m.digest()).is_equal(m.canonical().sha256_text())


# --- C10-C12 on the metric -------------------------------------------------------------

func _params() -> MapGenParams:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/meta.json" % FIXTURE))
	return MapGenParams.from_dict(meta["params"], MapGenParams.two_front())["params"]


func test_evaluate_runs_level_checks_only_with_levels() -> void:
	var m := _gen()
	var rep := ChokepointMetric.evaluate(m, _params())
	assert_bool(rep.passed).override_failure_message(",".join(rep.details)).is_true()
	assert_array(rep.flood_table).has_size(2)
	var v2 := GenMap.from_rows("hex", ["S#L#S"])
	v2.two_front = false
	var rep2 := ChokepointMetric.evaluate(v2, MapGenParams.p1_small())
	assert_array(rep2.flood_table).is_empty()
	for r in rep2.reasons:
		assert_bool(["C10", "C11", "C12"].has(r)).is_false()


func test_flood_table() -> void:
	var m := _gen()
	var t := ChokepointMetric.c10_flood_table(m, _params())
	assert_array(t).has_size(2)  # levels 1 .. TOP-1
	assert_int(t[0][0]).is_equal(1)
	assert_int(t[0][1]).is_equal(3)
	assert_int(t[0][2]).is_equal(10)
	assert_that(t[0][3]).is_equal(_c(m, 24, 4))
	assert_int(t[1][0]).is_equal(2)
	assert_int(t[1][1]).is_equal(7)
	assert_int(t[1][2]).is_equal(8)
	assert_that(t[1][3]).is_equal(_c(m, 21, 2))
	var res := MapCheck.check(FIXTURE)
	assert_str(_joined(res)).contains("flood level 1: 3 cells, nearest (24,4) at 10 cells from L")
	assert_str(_joined(res)).contains("flood level 2: 7 cells, nearest (21,2) at 8 cells from L")


func test_c10_fails_a_level_with_no_flood_or_too_near() -> void:
	# nothing below level 1 on the sea side: level 1 floods nothing
	var m := _gen()
	for i in m.levels.size():
		if m.levels[i] == 0:
			m.levels[i] = 1
	for c in m.grid.cells():
		if m.kind_at(c) == GenMap.Terrain.SEA:
			m.levels[m.grid.index(c)] = 0
	var rep := ChokepointMetric.evaluate(m, _params())
	assert_array(rep.reasons).contains("C10")
	# a floor so large that the nearest flooded cell is inside it + margin
	var p := _params()
	p.floor_cells = 9
	var rep2 := ChokepointMetric.evaluate(_gen(), p)
	assert_array(rep2.reasons).contains("C10")


func test_c11_cliff() -> void:
	var m := _gen()
	assert_array(Array(ChokepointMetric.c11_slope(m))).is_empty()
	m.levels[m.grid.index(_c(m, 23, 4))] = 3
	var lines := "\n".join(ChokepointMetric.c11_slope(m))
	assert_str(lines).contains("cliff")
	# a step of exactly 2 levels is already a cliff (§6 C11: neighbours differ by at most 1)
	m = _gen()
	m.levels[m.grid.index(_c(m, 23, 4))] = 2
	assert_str("\n".join(ChokepointMetric.c11_slope(m))).contains("cliff")
	# only walkable pairs count: a rock cell at level 0 next to level 2 is no cliff
	m = _gen()
	m.levels[m.grid.index(_c(m, 19, 1))] = 0
	assert_str("\n".join(ChokepointMetric.c11_slope(m))).not_contains("cliff")


func test_c11_sea_and_plateau() -> void:
	var m := _gen()
	m.levels[m.grid.index(_c(m, 22, 0))] = 1
	assert_str("\n".join(ChokepointMetric.c11_slope(m))).contains("sea cell")
	m = _gen()
	m.levels[m.grid.index(_c(m, 3, 3))] = 2  # west of the spine
	assert_str("\n".join(ChokepointMetric.c11_slope(m))).contains("must be TOP 3")
	m = _gen()
	m.levels[m.grid.index(_c(m, 12, 3))] = 2  # footprint band
	assert_str("\n".join(ChokepointMetric.c11_slope(m))).contains("must be TOP 3")


func _c12(m: GenMap) -> String:
	var rep := ChokepointMetric.evaluate(m, _params())
	return "\n".join(ChokepointMetric.c12_footprint(m, rep.routes, rep.sides))


func test_c12_footprint() -> void:
	assert_str(_c12(_gen())).is_equal("")
	var m := _gen()
	m.set_kind(_c(m, 12, 3), GenMap.Terrain.CHANNEL)
	assert_str(_c12(m)).contains("band cell").contains("not rock")
	m = _gen()
	m.set_kind(_c(m, 12, 4), GenMap.Terrain.ROCK)
	assert_str("\n".join(ChokepointMetric.c12_footprint(m, [], []))).contains("path cell").contains("not a channel")
	m = _gen()
	m.set_kind(_c(m, 13, 3), GenMap.Terrain.ROCK)
	m.set_kind(_c(m, 12, 3), GenMap.Terrain.LIGHTHOUSE)
	assert_str(_c12(m)).contains("outside the diamond")
	# a third path into the band: a route no longer ends through its side's pair
	m = _gen()
	for x in [14, 15, 16]:
		m.set_kind(_c(m, x, 2), GenMap.Terrain.CHANNEL)
	assert_str(_c12(m)).is_not_equal("")


# --- check_map (MapCheck) --------------------------------------------------------------

func _broken(kind: String) -> Dictionary:
	var root := _root()
	match kind:
		"height": _set_char(root, "heights", 22, 0, "1")
		"cliff": _set_char(root, "heights", 23, 4, "3")
		"band_path": _set_char(root, "rows", 12, 3, "#")
		"third_path":
			for x in [14, 15, 16]:
				_set_char(root, "rows", x, 2, "#")
		"lighthouse_moved":
			_set_char(root, "rows", 13, 3, "^")
			_set_char(root, "rows", 12, 3, "L")
	return root


func test_check_rejects_each_broken_copy() -> void:
	var want := {"height": "level 0", "cliff": "C11", "band_path": "band cell",
		"third_path": "band cell", "lighthouse_moved": "lighthouse diamond"}
	for kind: String in want:
		var res := _check_root(_broken(kind), kind)
		var text := _joined(res)
		assert_bool(res["ok"]).override_failure_message(kind + ": " + text).is_false()
		assert_str(text).override_failure_message(kind + ": " + text).contains("FAIL")
		assert_str(text).override_failure_message(kind + ": " + text).contains(want[kind])
		assert_str(text).contains("result: FAIL")


func test_check_of_a_reserialized_valid_map_passes() -> void:
	var res := _check_root(_root(), "ok")
	assert_bool(res["ok"]).override_failure_message(_joined(res)).is_true()


func test_check_reports_parse_failures_and_missing_map() -> void:
	var res := MapCheck.check("user://no_such_map_dir")
	assert_bool(res["ok"]).is_false()
	assert_str(_joined(res)).contains("FAIL parse")


func test_check_thresholds_follow_meta_json() -> void:
	# a stricter c1_m than the fixture's loosened one changes the verdict
	var dir := TestUserDir.path("map_v3_meta")
	DirAccess.make_dir_recursive_absolute(dir)
	DirAccess.copy_absolute("%s/map.json" % FIXTURE, "%s/map.json" % dir)
	var f := FileAccess.open("%s/meta.json" % dir, FileAccess.WRITE)
	f.store_string('{"preset": "two_front", "params": {"c1_m": 1, "c4_lmin": 10, "c5_d": 1, "floor_cells": 9}}')
	f.close()
	var res := MapCheck.check(dir)
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute("%s/%s" % [dir, n])
	DirAccess.remove_absolute(dir)
	assert_bool(res["ok"]).is_false()
	assert_str(_joined(res)).contains("metric (two_front + params)").contains("C10")


func test_check_compares_with_report_txt() -> void:
	var dir := TestUserDir.path("map_v3_report")
	DirAccess.make_dir_recursive_absolute(dir)
	for n in ["map.json", "meta.json"]:
		DirAccess.copy_absolute("%s/%s" % [FIXTURE, n], "%s/%s" % [dir, n])
	var first := MapCheck.check(dir)
	var report := FileAccess.open("%s/report.txt" % dir, FileAccess.WRITE)
	report.store_string(_joined(first))
	report.close()
	assert_str(_joined(MapCheck.check(dir))).not_contains("changed")
	report = FileAccess.open("%s/report.txt" % dir, FileAccess.WRITE)
	report.store_string(_joined(first).replace("flood level 1: 3 cells", "flood level 1: 4 cells")
		.replace("route land_1: 13 steps", "route land_1: 14 steps"))
	report.close()
	var text := _joined(MapCheck.check(dir))
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute("%s/%s" % [dir, n])
	DirAccess.remove_absolute(dir)
	assert_str(text).contains("flood changed").contains("routes changed")


func test_every_library_map_passes() -> void:
	var lib := MapCheck.library()
	assert_array(lib.keys()).contains(["small_s1", "two_front_s1", "spit_01"])  # LT-236: shipped
	for n: String in lib:
		assert_bool(lib[n]["ok"]).override_failure_message(n + ": " + _joined(lib[n])).is_true()
