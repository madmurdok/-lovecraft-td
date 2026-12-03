class_name TwoFrontWavesTest
extends FloodTestBase
## LT-191: two-front maps, wave `side`, enemy `fronts` (docs/design/LT-190-wave-side.md §1-§6,
## behaviours §8; owner answers Q1-Q4). Written from the note, not from the code: expected ids,
## cells and messages are read off the note and the fixtures below.
##
## TWO (9 x 5, v2, two_front, spine x = 4):
##   ~~~~^~~~~     land_1 (0,1), land_2 (0,3) west of the spine; sea_1 (8,1), sea_2 (8,3)
##   S###L###S     east of it. Ascending grid index would order them (0,1), (8,1), (0,3),
##   ...#^#...     (8,3); the note orders west first. Coast water rows 0 and 4 touch the
##   S###^###S     channels on both sides.
##   ~~~~^~~~~
## ONE (5 x 3, v2, one front): entry_1 (0,0), entry_2 (0,2), L (4,0).
## EAST_FIRST (4 x 2, v2, one front): the entry of lower grid index, (3,0), is east of the
## would-be spine, so "ascending" and "west first" give different orders.
##
## Behaviour (§8 / S2 list) -> tests:
##   1 (S2 1)   test_two_front_map_orders_land_then_sea_with_side_ids
##   2 (S2 2)   test_side_queries_on_a_two_front_map, test_one_front_v2_keeps_entry_ids_in_index_order
##   3 (S2 3-7) test_m1_*, test_m2_*, test_m3_*, test_m4_*, test_m5_*, test_m6_*
##   4 (S2 9)   test_side_parses_*, test_w1_*
##   5 (S2 10)  test_fronts_*, test_e1_*, test_e2_*, test_e3_*
##   6 (S2 11)  test_x1_route_of_the_other_side
##   7 (S2 12)  test_x2_*
##   8 (S2 13)  test_x3_*
##   9 (S2 14)  test_x4_*, test_x6_*
##   10 (S2 15) test_x5_*
##   11 (S2 16) test_side_errors_come_after_route_and_flood_errors
##   12 (S2 17) test_round_robin_*
##   13 (S2 18) test_sea_wave_plans_only_sea_routes
##   14 (S2 19) test_no_side_wave_on_the_v1_map_plans_main, test_no_side_wave_on_a_one_front_v2_map_plans_ids_0
##   15 (S2 20) test_flyers_in_a_sea_wave_start_at_their_sea_entries
##   16 (S2 21) test_fake_in_a_sea_wave_enters_on_the_frozen_first_group_route,
##              test_fake_on_a_one_front_map_enters_on_ids_0
##   17 (S2 22) test_flood_sources_on_a_two_front_map_are_all_east_of_the_spine
##   18 (S2 8)  test_one_front_v2_keeps_entry_ids_in_index_order
##   S2 23      test_generated_two_front_map_loads_as_a_map_def
##   19 (S2 24) golden_replay_test, golden_trace_test (run, not edited)
## Controls: LT-191-controls.md (verify slice).

const W := "waves.json"
const TWO := [
	"~~~~^~~~~",
	"S###L###S",
	"...#^#...",
	"S###^###S",
	"~~~~^~~~~",
]
const ONE := [
	"S###L",
	"#.#..",
	"S##..",
]
const EAST_FIRST := [
	"..#S",
	"S#L.",
]
const LAND_1 := Vector2i(0, 1)
const LAND_2 := Vector2i(0, 3)
const SEA_1 := Vector2i(8, 1)
const SEA_2 := Vector2i(8, 3)
const X2_MSG := "missing \"side\" (the map is two-front: \"land\" or \"sea\")"
const X3_MSG := "the map has one front; remove \"side\""


# --- helpers ---------------------------------------------------------------------------------

func _root(rows: Array, two_front: Variant = true, version := 2) -> Dictionary:
	var root := {"width": String(rows[0]).length(), "height": rows.size(), "rows": rows}
	if version != 0:
		root["version"] = version
	if two_front != null:
		root["two_front"] = two_front
	return root


## MapDef.parse of `root`; returns [map, errors].
func _parse(root: Dictionary) -> Array:
	var r := ConfigReader.new(MAP)
	var m := MapDef.parse(r, root)
	return [m, r.errors]


func _two_map() -> MapDef:
	var got := _parse(_root(TWO))
	assert_array(got[1]).override_failure_message("map rejected: %s" % str(got[1])).is_empty()
	return got[0]


## TWO with row `y` replaced.
func _two_with(y: int, row: String) -> Array:
	var rows := TWO.duplicate()
	rows[y] = row
	return rows


func _group(type: String, route := "") -> Dictionary:
	var g := {"type": type, "count": 1, "interval": 0.0, "delay": 0.0}
	if not route.is_empty():
		g["route"] = route
	return g


func _hybrids(n: int) -> Array:
	var out := []
	for i in n:
		out.append(_group("hybrid"))
	return out


func _side_wave(side: Variant, groups: Array, flood_block := {}) -> Dictionary:
	return wave(groups, flood_block, {"side": side})


func _set_fronts(dir: String, id: String, fronts: Variant) -> void:
	edit(dir, ENEMIES, func(root: Dictionary) -> void: root["enemies"][id]["fronts"] = fronts)


## Loads res://data with TWO as a two-front map and `waves`; `fn(dir)` may edit more.
func _tload(waves: Array, fn := Callable()) -> ConfigLoadResult:
	return fload(TWO, waves, BARR_OFF_FLOOR_2, func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void: root["two_front"] = true)
		if fn.is_valid():
			fn.call(dir))


func _tcfg(waves: Array, fn := Callable()) -> GameConfig:
	var r := _tload(waves, fn)
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


## The errors of `r` that start with `prefix`.
func _errors_at(r: ConfigLoadResult, prefix: String) -> Array[String]:
	var out: Array[String] = []
	for e in r.errors:
		if e.begins_with(prefix):
			out.append(e)
	return out


func _index_of(r: ConfigLoadResult, prefix: String) -> int:
	for i in r.errors.size():
		if r.errors[i].begins_with(prefix):
			return i
	return -1


func _enemy(sim: Simulation, id: int) -> SimEnemy:
	for e in sim.state.enemies:
		if e.id == id:
			return e
	return null


## Calls wave 1 and steps once: route_now is wave 1's frozen plan.
func _start_wave(sim: Simulation) -> void:
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	run(sim, 1)
	assert_object(sim.state.route_now).is_not_null()
	assert_int(sim.state.route_now.wave).is_equal(1)


# --- 1, 2, 18: map flag, entry order, side queries --------------------------------------------

func test_two_front_map_orders_land_then_sea_with_side_ids() -> void:
	var m := _two_map()
	assert_bool(m.two_front).is_true()
	assert_array(Array(m.route_ids)).is_equal(["land_1", "land_2", "sea_1", "sea_2"])
	assert_array(m.entries).is_equal([LAND_1, LAND_2, SEA_1, SEA_2])
	assert_that(m.spawn).is_equal(LAND_1)


func test_side_queries_on_a_two_front_map() -> void:
	var m := _two_map()
	assert_int(m.spine_x()).is_equal(4)
	assert_int(m.side_of(LAND_1)).is_equal(-1)
	assert_int(m.side_of(Vector2i(3, 2))).is_equal(-1)
	assert_int(m.side_of(Vector2i(4, 1))).is_equal(0)
	assert_int(m.side_of(SEA_2)).is_equal(1)
	assert_int(m.side_of(Vector2i(5, 0))).is_equal(1)
	assert_array(Array(m.side_route_ids("land"))).is_equal(["land_1", "land_2"])
	assert_array(Array(m.side_route_ids("sea"))).is_equal(["sea_1", "sea_2"])
	assert_str(m.route_side("land_2")).is_equal("land")
	assert_str(m.route_side("sea_1")).is_equal("sea")


func test_one_front_v2_keeps_entry_ids_in_index_order() -> void:
	var got := _parse(_root(EAST_FIRST, null))
	assert_array(got[1]).is_empty()
	var m: MapDef = got[0]
	assert_bool(m.two_front).is_false()
	assert_array(Array(m.route_ids)).is_equal(["entry_1", "entry_2"])
	assert_array(m.entries).is_equal([Vector2i(3, 0), Vector2i(0, 1)])
	assert_int(m.spine_x()).is_equal(-1)
	assert_int(m.side_of(Vector2i(0, 1))).is_equal(0)
	assert_int(m.side_of(Vector2i(3, 0))).is_equal(0)
	assert_array(Array(m.side_route_ids("land"))).is_equal(["entry_1", "entry_2"])
	assert_array(Array(m.side_route_ids("sea"))).is_equal(["entry_1", "entry_2"])
	assert_str(m.route_side("entry_1")).is_equal("")


func test_two_front_false_is_a_one_front_map() -> void:
	var got := _parse(_root(EAST_FIRST, false))
	assert_array(got[1]).is_empty()
	assert_bool((got[0] as MapDef).two_front).is_false()
	assert_array(Array((got[0] as MapDef).route_ids)).is_equal(["entry_1", "entry_2"])


func test_generated_two_front_map_loads_as_a_map_def() -> void:
	var g := MapGenerator.attempt(MapRng.attempt_seed(2, 0), MapGenParams.two_front())
	assert_str(g.layout_error).is_equal("")
	var d := g.to_map_dict()
	assert_int(int(d["version"])).is_equal(2)
	assert_bool(d["two_front"]).is_true()
	var got := _parse(d)
	assert_array(got[1]).override_failure_message("generated map rejected: %s" % str(got[1])) \
		.is_empty()
	var m: MapDef = got[0]
	assert_bool(m.two_front).is_true()
	var land := m.side_route_ids("land")
	var sea := m.side_route_ids("sea")
	assert_int(land.size()).is_greater(0)
	assert_int(sea.size()).is_greater(0)
	assert_int(land.size() + sea.size()).is_equal(m.route_ids.size())
	for i in m.route_ids.size():
		var want := -1 if i < land.size() else 1
		assert_int(m.side_of(m.entries[i])).override_failure_message("entry %d" % i) \
			.is_equal(want)


# --- 3: map load errors M1-M6 ------------------------------------------------------------------

func test_m1_two_front_must_be_boolean() -> void:
	var got := _parse(_root(TWO, "yes"))
	assert_array(got[1]).contains(["map.json: two_front: expected boolean, got string"])


func test_m2_two_front_needs_version_2() -> void:
	for version: int in [1, 0]:  # 0 = no "version" key
		var got := _parse(_root(TWO, true, version))
		assert_array(got[1]).override_failure_message("version %d: %s" % [version, str(got[1])]) \
			.contains(["map.json: two_front: needs \"version\": 2"])


func test_m3_l_off_the_spine() -> void:
	var got := _parse(_root(_two_with(1, "S##L^###S")))
	assert_array(got[1]).is_equal(
		["map.json: rows[1]: L must be on the spine column 4 (two_front), got column 3"])


func test_m4_one_error_per_spine_row_that_is_not_rock() -> void:
	var rows := TWO.duplicate()
	rows[0] = "~~~~~~~~~"
	rows[2] = "...#.#..."
	rows[3] = "S###S###S"
	var got := _parse(_root(rows))
	assert_array(got[1]).contains([
		"map.json: rows[0]: spine column 4 must be \"^\" or L (two_front), got \"~\"",
		"map.json: rows[2]: spine column 4 must be \"^\" or L (two_front), got \".\"",
		"map.json: rows[3]: spine column 4 must be \"^\" or L (two_front), got \"S\"",
	])
	for y in [1, 4]:
		for e: String in got[1]:
			assert_bool(e.begins_with("map.json: rows[%d]: spine column" % y)) \
				.override_failure_message(e).is_false()


func test_m4_path_on_the_spine_is_the_only_error() -> void:
	var got := _parse(_root(_two_with(2, "...###...")))
	assert_array(got[1]).is_equal(
		["map.json: rows[2]: spine column 4 must be \"^\" or L (two_front), got \"#\""])


func test_m5_no_land_entry() -> void:
	var rows := _two_with(1, "####L###S")
	rows[3] = "####^###S"
	assert_array(_parse(_root(rows))[1]).is_equal(
		["map.json: rows: two_front needs at least one land entry (S west of column 4)"])


func test_m6_no_sea_entry() -> void:
	var rows := _two_with(1, "S###L####")
	rows[3] = "S###^####"
	assert_array(_parse(_root(rows))[1]).is_equal(
		["map.json: rows: two_front needs at least one sea entry (S east of column 4)"])


# --- 4: wave side, W1 ---------------------------------------------------------------------------

func test_side_parses_and_absent_side_is_empty() -> void:
	var cfg := _tcfg([_side_wave("land", _hybrids(1)), _side_wave("sea", _hybrids(1))])
	assert_str(cfg.waves.waves[0].side).is_equal("land")
	assert_str(cfg.waves.waves[1].side).is_equal("sea")
	var plain := load_edited(func(_dir: String) -> void: pass)
	assert_bool(plain.ok).is_true()
	assert_str(plain.config.waves.waves[0].side).is_equal("")


func test_w1_bad_side_value_is_the_only_error_of_its_wave() -> void:
	var r := _tload([_side_wave("land", _hybrids(1)), _side_wave("air", _hybrids(1))])
	assert_bool(r.ok).is_false()
	assert_array(_errors_at(r, "waves.json: waves[1]")).is_equal(
		["waves.json: waves[1].side: must be one of [land, sea], got \"air\""])


func test_w1_non_string_side_is_the_only_error_of_its_wave() -> void:
	var r := _tload([_side_wave(3, _hybrids(1))])
	assert_bool(r.ok).is_false()
	assert_array(_errors_at(r, "waves.json: waves[0]")).is_equal(
		["waves.json: waves[0].side: expected string, got number"])


# --- 5: enemy fronts, E1-E3 ---------------------------------------------------------------------

func test_fronts_default_to_both_and_parse_in_fronts_order() -> void:
	var r := load_edited(func(dir: String) -> void:
		_set_fronts(dir, "hybrid", ["sea", "land"])
		_set_fronts(dir, "deep_one", ["sea"]))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var e: Dictionary = r.config.enemies
	assert_array(Array(e["cultist"].fronts)).is_equal(["land", "sea"])
	assert_array(Array(e["hybrid"].fronts)).is_equal(["land", "sea"])
	assert_array(Array(e["deep_one"].fronts)).is_equal(["sea"])
	assert_bool(e["deep_one"].has_front("sea")).is_true()
	assert_bool(e["deep_one"].has_front("land")).is_false()
	assert_bool(e["cultist"].has_front("land")).is_true()
	assert_bool(e["cultist"].has_front("sea")).is_true()


func test_e1_fronts_not_an_array() -> void:
	assert_rejected(load_edited(func(dir: String) -> void: _set_fronts(dir, "hybrid", "sea")),
		ENEMIES, "enemies.hybrid.fronts", "expected array, got string")


func test_e1_fronts_empty() -> void:
	assert_rejected(load_edited(func(dir: String) -> void: _set_fronts(dir, "hybrid", [])),
		ENEMIES, "enemies.hybrid.fronts", "must not be empty")


func test_e2_fronts_bad_value() -> void:
	assert_rejected(load_edited(func(dir: String) -> void:
		_set_fronts(dir, "hybrid", ["land", "air"])),
		ENEMIES, "enemies.hybrid.fronts[1]", "must be one of [land, sea], got \"air\"")


func test_e3_fronts_duplicate() -> void:
	assert_rejected(load_edited(func(dir: String) -> void:
		_set_fronts(dir, "hybrid", ["sea", "land", "sea"])),
		ENEMIES, "enemies.hybrid.fronts[2]", "duplicate front \"sea\"")


# --- 6-11: cross-checks X1-X6 and their order -------------------------------------------------

func test_valid_two_front_waves_load() -> void:
	var r := _tload([
		_side_wave("land", [_group("hybrid", "land_2"), _group("cultist")]),
		_side_wave("sea", [_group("hybrid", "sea_1")], flood(2, 1)),
	])
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()


func test_x1_route_of_the_other_side() -> void:
	var r := _tload([_side_wave("land", [_group("hybrid"), _group("hybrid", "sea_1")])])
	assert_array(r.errors).contains(["waves.json: waves[0].groups[1].route: route \"sea_1\" is "
		+ "on side \"sea\", not the wave's side \"land\""])
	assert_array(_errors_at(r, "waves.json: waves[0]")).has_size(1)


func test_x2_missing_side_is_the_only_error_of_its_wave() -> void:
	var r := _tload([
		_side_wave("sea", _hybrids(1)),
		wave([_group("hybrid", "land_1")], flood(2, 1)),
	], func(dir: String) -> void: _set_fronts(dir, "hybrid", ["sea"]))
	assert_bool(r.ok).is_false()
	assert_array(_errors_at(r, "waves.json: waves[1]")).is_equal(
		["waves.json: waves[1]: " + X2_MSG])
	assert_array(_errors_at(r, "waves.json: waves[0]")).is_empty()


func test_x3_side_on_the_v1_map() -> void:
	assert_rejected(load_json_edit(W, func(d: Dictionary) -> void:
		d["waves"][0]["side"] = "land"), W, "waves[0].side", X3_MSG)


func test_x3_side_on_a_one_front_v2_map_is_the_only_error() -> void:
	# A land wave with a flood (X4) and an enemy without the land front (X5) on a two-front
	# map; on a one-front map only X3 is reported.
	var r := fload(STRAIGHT, [_side_wave("land", [_group("hybrid")], flood(2, 1))],
		BARR_OFF_FLOOR_2, func(dir: String) -> void: _set_fronts(dir, "hybrid", ["sea"]))
	assert_array(r.errors).is_equal(["waves.json: waves[0].side: " + X3_MSG])


func test_x4_flood_on_a_land_wave() -> void:
	var r := _tload([_side_wave("land", _hybrids(1), flood(2, 1))])
	assert_array(_errors_at(r, "waves.json: waves[0]")).is_equal(
		["waves.json: waves[0].flood: a flood needs side \"sea\", the wave's side is \"land\""])


func test_x6_deep_one_without_sea_on_a_sea_flood() -> void:
	var r := _tload([_side_wave("sea", _hybrids(1), flood(2, 1))],
		func(dir: String) -> void: _set_fronts(dir, "deep_one", ["land"]))
	var got := _errors_at(r, "waves.json: waves[0]")
	assert_array(got).has_size(1)
	assert_str(got[0]).starts_with(
		"waves.json: waves[0].flood: enemy \"deep_one\" has no front \"sea\" (fronts: ")
	assert_str(got[0]).contains("land")


func test_x4_and_x6_both_fire_on_one_wave() -> void:
	var r := _tload([_side_wave("land", _hybrids(1), flood(2, 1))],
		func(dir: String) -> void: _set_fronts(dir, "deep_one", ["land"]))
	var got := _errors_at(r, "waves.json: waves[0].flood: ")
	assert_int(got.size()).is_equal(2)
	assert_bool(got.has(
		"waves.json: waves[0].flood: a flood needs side \"sea\", the wave's side is \"land\"")) \
		.override_failure_message(str(got)).is_true()
	assert_bool(has_error(r, W, "waves[0].flood", "enemy \"deep_one\" has no front \"sea\"")) \
		.override_failure_message(str(got)).is_true()


func test_x5_group_type_without_the_waves_front() -> void:
	var r := _tload([_side_wave("sea", [_group("hybrid"), _group("cultist")])],
		func(dir: String) -> void: _set_fronts(dir, "cultist", ["land"]))
	var got := _errors_at(r, "waves.json: waves[0]")
	assert_array(got).has_size(1)
	assert_str(got[0]).starts_with(
		"waves.json: waves[0].groups[1].type: enemy \"cultist\" has no front \"sea\" (fronts: ")


func test_side_errors_come_after_route_and_flood_errors() -> void:
	# X2 sits on wave 0, the route error on wave 1, the flood error on wave 2: the order of
	# the lines follows the cross-check order (routes, flood, sides), not the wave order.
	var r := _tload([
		wave(_hybrids(1)),
		_side_wave("land", [_group("hybrid", "nowhere")]),
		_side_wave("sea", _hybrids(1), flood(2, 1)),
	], func(dir: String) -> void:
		edit(dir, ENEMIES, func(root: Dictionary) -> void:
			root["enemies"]["deep_one"]["flying"] = true))
	var at_route := _index_of(r, "waves.json: waves[1].groups[0].route: ")
	var at_flood := _index_of(r, "waves.json: waves[2].flood: enemy \"deep_one\" must not be")
	var at_side := _index_of(r, "waves.json: waves[0]: " + X2_MSG)
	var msg := "\n".join(r.errors)
	assert_int(at_route).override_failure_message(msg).is_greater_equal(0)
	assert_int(at_flood).override_failure_message(msg).is_greater(at_route)
	assert_int(at_side).override_failure_message(msg).is_greater(at_flood)


# --- 12-14: route planning ---------------------------------------------------------------------

func test_round_robin_land_wave_routeless_groups() -> void:
	var sim := fsim(_tcfg([_side_wave("land", _hybrids(3))]))
	assert_array(Array(sim.state.route_next.group_routes)).is_equal(["land_1", "land_2", "land_1"])


func test_round_robin_explicit_route_keeps_its_slot_index() -> void:
	var sim := fsim(_tcfg([_side_wave("land",
		[_group("hybrid", "land_2"), _group("hybrid"), _group("hybrid")])]))
	assert_array(Array(sim.state.route_next.group_routes)).is_equal(["land_2", "land_2", "land_1"])


func test_round_robin_sea_wave() -> void:
	var sim := fsim(_tcfg([_side_wave("sea", _hybrids(3))]))
	assert_array(Array(sim.state.route_next.group_routes)).is_equal(["sea_1", "sea_2", "sea_1"])


func test_sea_wave_plans_only_sea_routes() -> void:
	var sim := fsim(_tcfg([_side_wave("sea", _hybrids(3))]))
	var ids: Array = []
	for p in sim.planned_routes():
		ids.append(p["id"])
	assert_array(ids).is_equal(["sea_1", "sea_2"])
	for c: Vector2i in sim.planned_route_cells():
		assert_int(c.x).override_failure_message(str(c)).is_greater_equal(4)


func test_no_side_wave_on_the_v1_map_plans_main() -> void:
	var r := load_edited(func(_dir: String) -> void: pass)
	assert_bool(r.ok).is_true()
	var sim := fsim(r.config)
	var routes := Array(sim.state.route_next.group_routes)
	assert_int(routes.size()).is_equal(r.config.waves.waves[0].groups.size())
	for id: String in routes:
		assert_str(id).is_equal("main")


func test_no_side_wave_on_a_one_front_v2_map_plans_ids_0() -> void:
	var r := fload(ONE, [wave(_hybrids(3))], BARR_OFF_FLOOR_2)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var sim := fsim(r.config)
	assert_array(Array(sim.state.route_next.group_routes)).is_equal(
		["entry_1", "entry_1", "entry_1"])


# --- 15-16: spawns -----------------------------------------------------------------------------

func test_flyers_in_a_sea_wave_start_at_their_sea_entries() -> void:
	var sim := fsim(_tcfg([_side_wave("sea", [_group("night_gaunt"), _group("night_gaunt")])]))
	_start_wave(sim)
	run(sim, 3)
	var starts: Array = []
	for e in sim.state.enemies:
		assert_bool(e.def.flying).is_true()
		starts.append(start_cell(sim, e))
	assert_array(starts).contains_exactly_in_any_order([SEA_1, SEA_2])


func test_fake_in_a_sea_wave_enters_on_the_frozen_first_group_route() -> void:
	var sim := fsim(_tcfg([_side_wave("sea", [_group("hybrid", "sea_2"), _group("hybrid")])]))
	_start_wave(sim)
	# group 1 takes slot 1 of the sea ids: sea_2 (§4)
	assert_array(Array(sim.state.route_now.group_routes)).is_equal(["sea_2", "sea_2"])
	var e := _enemy(sim, sim.spawn_enemy("hybrid", true))
	assert_object(e).is_not_null()
	assert_bool(e.is_fake).is_true()
	assert_that(start_cell(sim, e)).is_equal(SEA_2)


func test_fake_on_a_one_front_map_enters_on_ids_0() -> void:
	var r := fload(ONE, [wave([_group("hybrid", "entry_2"), _group("hybrid")])], BARR_OFF_FLOOR_2)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var sim := fsim(r.config)
	_start_wave(sim)
	assert_str(sim.state.route_now.group_routes[0]).is_equal("entry_2")
	var e := _enemy(sim, sim.spawn_enemy("hybrid", true))
	assert_object(e).is_not_null()
	assert_that(start_cell(sim, e)).is_equal(Vector2i(0, 0))


# --- 17: flood sources --------------------------------------------------------------------------

func test_flood_sources_on_a_two_front_map_are_all_east_of_the_spine() -> void:
	var m := _two_map()
	var mask := m.walk_mask()
	mask[m.grid.index(m.lighthouse)] = 0
	var want: Array[Vector2i] = row_cells([5, 6, 7, 8], 0)
	want.append_array(row_cells([5, 6, 7, 8], 4))
	assert_array(FloodRules.sources(m, mask)).contains_exactly_in_any_order(want)
