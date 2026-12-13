class_name FloodLevelTest
extends FloodTestBase
## LT-233 (docs/design/LT-210-spit-map.md §4.1-§4.3, §3.1): the flood as a sea level. Written
## from the spec on two fixtures (27 x 9 hex, two_front, TOP 3, so valid levels are 1..2);
## the expected cell lists are hand-derived from their heights and map rows, never read back:
##   v3_min   row 4 text x 22..26 sits at levels 1,1,0,0,0; level 1 floods grid (22..24, 4);
##            level 2 also floods (20..21, 4) and the level-1 notch above: (20, 2), (20, 3).
##   v3_flood (v3_min with an inland level-1 east lane): level 2 floods exactly the lane
##            grid (18..24, 4); the lane cells 18..21 touch no sea but the shoal 22..24 joins them.
##            The floor (6 cells) is measured from the nearest of the 4 lighthouse cells (LT-210
##            §4.1, §5.3; grid (12,3) (11,4) (12,4) (11,5)): the route runs along row 4 from
##            (12,4), so cell (x, 4) is x - 12 cells away and x = 18 is the first one out.
## Grid coords are MapDef's (hex: grid.x = text.x - (y - (y & 1)) / 2, so text x 23 on row 4 is 21).
##
## Behaviours (LT-233 list, numbered) -> tests:
##   1, 3, 5  test_level_1_and_2_floods_exactly_the_hand_listed_cells,
##            test_a_low_passage_behind_a_sill_stays_dry
##   2        test_barricade_dams_a_level_1_lane_at_level_2 (and the level-3 overtop test)
##   4        test_level_3_water_overtops_a_barricade_but_never_floods_its_cell
##   6        test_bands_follow_the_water_cost_from_the_sea
##   7        test_preview_equals_the_frozen_wave_set_and_follows_barricades
##   8        test_volume_flood_on_a_v2_map_is_unchanged (+ tests/golden_*)
##   9-13     test_level_config_errors
##   14       test_snapshot_flood_level

const V3_MIN := "res://tests/fixtures/maps/v3_min"
const V3_FLOOD := "res://tests/fixtures/maps/v3_flood"

const MIN_L1: Array[Vector2i] = [Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const MIN_L2: Array[Vector2i] = [Vector2i(20, 2), Vector2i(20, 3), Vector2i(20, 4),
	Vector2i(21, 4), Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const FLOOD_L1: Array[Vector2i] = [Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const FLOOD_L2: Array[Vector2i] = [Vector2i(18, 4), Vector2i(19, 4),
	Vector2i(20, 4), Vector2i(21, 4), Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const DAM := Vector2i(21, 4)  ## a level-1 lane cell of v3_flood
const BEHIND_DAM: Array[Vector2i] = [Vector2i(18, 4), Vector2i(19, 4), Vector2i(20, 4)]
const AT_DAM: Array[Vector2i] = [Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]


func _map(dir: String) -> MapDef:
	var errors: Array[String] = []
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join(MAP)))
	var m := MapDef.parse_root(root, errors)
	assert_array(errors).override_failure_message("fixture rejected: %s" % str(errors)).is_empty()
	return m


## FloodRules over `map` at sea `level` with `barricades` (cell -> id), floor 6, the same
## steps a level flood takes: level mask, sources beside it, an unbounded multi-source search.
func _level_flood(map: MapDef, level: int, barricades := {}) -> FloodRules.Result:
	var mask := mask_of(map, FloodRules.DEFAULT_FLOOR_CELLS)
	var low := FloodRules.level_mask(map, mask, level, barricades, FloodRules.DAM_LEVELS)
	return FloodRules.compute(map, low, FloodRules.capacities(map, low),
		FloodRules.sources(map, low), PackedInt64Array(), FloodRules.UNBOUNDED_VOLUME,
		barricades)


func _assert_set(got: Array[Vector2i], want: Array[Vector2i], what: String) -> void:
	assert_array(got).override_failure_message("%s: got %s" % [what, str(got)]) \
		.contains_exactly_in_any_order(want)


# --- 1, 3, 5: exact cell sets -----------------------------------------------------------------

func test_level_1_and_2_floods_exactly_the_hand_listed_cells() -> void:
	var mn := _map(V3_MIN)
	_assert_set(_level_flood(mn, 1).cells, MIN_L1, "v3_min level 1")
	_assert_set(_level_flood(mn, 2).cells, MIN_L2, "v3_min level 2")
	var mf := _map(V3_FLOOD)
	_assert_set(_level_flood(mf, 1).cells, FLOOD_L1, "v3_flood level 1")
	_assert_set(_level_flood(mf, 2).cells, FLOOD_L2, "v3_flood level 2")


func test_a_low_passage_behind_a_sill_stays_dry() -> void:
	# LT-210 §4.1: a passage at level 1 behind a level-2 sill stays dry at level 2. v3_flood
	# with the lane cell (21,4) raised to 2 (text x 23 of heights row 4; grid.x = text.x - 2):
	# the lane (18..20, 4) at level 1 is below the sea level 2 but is cut off from the shoal
	# by the sill, so only the sea-adjacent shoal (22..24, 4) floods.
	var mf := _map(V3_FLOOD)
	assert_int(mf.height_at(DAM)).is_equal(1)
	var root: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(V3_FLOOD.path_join(MAP)))
	var row: String = root["heights"][4]
	assert_str(row[23]).is_equal("1")
	root["heights"][4] = row.substr(0, 23) + "2" + row.substr(24)
	var errors: Array[String] = []
	var sill := MapDef.parse_root(root, errors)
	assert_array(errors).override_failure_message("sill map rejected: %s" % str(errors)).is_empty()
	assert_int(sill.height_at(DAM)).is_equal(2)
	var l2 := _level_flood(sill, 2).cells
	_assert_set(l2, AT_DAM, "level 2 behind a level-2 sill")
	for c in BEHIND_DAM:
		assert_bool(l2.has(c)).override_failure_message("%s flooded behind the sill" % c) \
			.is_false()
	# without the sill the same lane does flood at level 2 (it is low enough)
	_assert_set(_level_flood(mf, 2).cells, FLOOD_L2, "level 2, no sill")


# --- 2, 4: barricades as one-step dams --------------------------------------------------------

func test_barricade_dams_a_level_1_lane_at_level_2() -> void:
	var mf := _map(V3_FLOOD)
	# 1 (ground) + 1 (dam) = 2, not below 2: a wall; the cells behind it stay dry
	_assert_set(_level_flood(mf, 2, {DAM: 1}).cells, AT_DAM, "dam at level 2")


func test_level_3_water_overtops_a_barricade_but_never_floods_its_cell() -> void:
	# the config rejects level 3 on this TOP-3 map, so this pins the rules alone
	var mf := _map(V3_FLOOD)
	var cells := _level_flood(mf, 3, {DAM: 1}).cells
	assert_bool(cells.has(DAM)).override_failure_message("dam cell flooded").is_false()
	for c in BEHIND_DAM + AT_DAM:
		assert_bool(cells.has(c)).override_failure_message("%s dry at level 3" % c).is_true()


func test_dam_levels_0_lets_water_pass_a_barricade_that_dam_levels_1_holds() -> void:  # LT-245
	for dam_levels: int in [1, 0]:
		var r := _wave_cfg(_block(2), func(dir: String) -> void:
			write_file(dir, "barricades.json", JSON.stringify(
				{"enabled": true, "floor_cells": 6, "dam_levels": dam_levels})))
		assert_bool(r.ok).override_failure_message("rejected: %s" % str(r.errors)).is_true()
		var sim := fsim(r.config)
		assert_int(sim.build_barricade(DAM)).is_equal(SimCommand.CommandResult.OK)
		# a barricade cell itself is never flooded; dam 0 only lets the water on past it
		var open: Array[Vector2i] = AT_DAM + [Vector2i(20, 4), Vector2i(19, 4), Vector2i(18, 4)]
		_assert_set(sim.flood_preview(), AT_DAM if dam_levels == 1 else open,
			"forecast, dam_levels %d" % dam_levels)


# --- 6: bands ---------------------------------------------------------------------------------

func test_bands_follow_the_water_cost_from_the_sea() -> void:
	# v3_flood level 2: the shoal (22..24, 4) touches the sea (cost 1 cell, pop order by grid
	# index), then (21,4) 2, (20,4) 3, ... (18,4) 5; band = (cost - 1 cell) / 2 cells
	var res := _level_flood(_map(V3_FLOOD), 2)
	var want: Array[Vector2i] = [Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
	for x in range(21, 17, -1):
		want.append(Vector2i(x, 4))
	assert_array(res.cells).is_equal(want)
	assert_array(res.bands).is_equal([0, 0, 0, 0, 1, 1, 2])


# --- 7, 14, 4: the sim ------------------------------------------------------------------------

func _wave_cfg(level_block: Dictionary, fn := Callable()) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		write_file(dir, MAP, FileAccess.get_file_as_string(V3_FLOOD.path_join(MAP)))
		edit(dir, ECON, func(root: Dictionary) -> void: root["lighthouse"]["hp"] = 100000)
		dark_beam(dir)
		write_file(dir, "barricades.json", JSON.stringify({"enabled": true, "floor_cells": 6}))
		var w1 := {"groups": one_hybrid(), "side": "sea", "flood": level_block}
		write_file(dir, "waves.json", JSON.stringify({"build_phase_seconds": 1.0,
			"waves": [w1, {"groups": one_hybrid(), "side": "sea"}]}, "  "))
		if fn.is_valid():
			fn.call(dir))


func _block(level: int, deep_ones := 0) -> Dictionary:
	return {"level": level, "deep_ones": deep_ones, "at_s": 0.0, "rise_s": 1.0, "fall_s": 1.0}


func _sim(level: int) -> Simulation:
	var r := _wave_cfg(_block(level))
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return fsim(r.config)


func test_preview_equals_the_frozen_wave_set_and_follows_barricades() -> void:
	var sim := _sim(2)
	_assert_set(sim.flood_preview(), FLOOD_L2, "forecast, no barricade")
	assert_int(sim.build_barricade(DAM)).is_equal(SimCommand.CommandResult.OK)
	_assert_set(sim.flood_preview(), AT_DAM, "forecast, dam at (21,4)")
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	var fl := flood_events(run(sim, 1))
	_assert_set(cells_of(fl[0].data["cells"]), AT_DAM, "rising event")
	_assert_set(sim.flood_preview(), AT_DAM, "frozen set")
	_assert_set(sim.state.flood_cells, AT_DAM, "state.flood_cells")


func test_snapshot_flood_level() -> void:
	var sim := _sim(2)
	assert_int(sim.snapshot().flood_level).is_equal(2)  # BUILD: the next wave's forecast
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	run(sim, 2)
	assert_int(sim.snapshot().flood_level).is_equal(2)  # WAVE: the current wave's
	# the flood peaks, falls, the wave is cleared; the next BUILD forecasts wave 2 (no flood)
	run_to(sim, 150)
	for _i in 40:
		if sim.state.phase == SimEnums.Phase.BUILD:
			break
		kill_real(sim)
		run(sim, 30)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.snapshot().flood_level).is_equal(0)


func test_snapshot_flood_level_is_zero_for_a_volume_flood() -> void:
	var sim := fsim(straight_cfg())
	assert_int(sim.snapshot().flood_level).is_equal(0)
	run_to(sim, 40)
	assert_int(sim.snapshot().flood_level).is_equal(0)


func test_volume_flood_on_a_v2_map_is_unchanged() -> void:
	# the same hand-computed v2 case as flood_sim_test: volume 6 on STRAIGHT floods SIX
	var sim := fsim(straight_cfg())
	assert_array(sim.flood_preview()).is_equal(SIX)
	assert_array(Array(sim.snapshot().flood_forecast)).is_equal(SIX)


# --- 9-13: config -----------------------------------------------------------------------------

func _errors_of(block: Variant, v2 := false) -> String:
	var r: ConfigLoadResult
	if v2:
		r = fload(STRAIGHT, [wave(one_hybrid()), {"groups": one_hybrid(), "flood": block}])
	else:
		r = _wave_cfg(block)
	assert_bool(r.ok).override_failure_message("loaded, expected an error").is_false()
	return "\n".join(r.errors)


func test_level_config_errors() -> void:
	# the v3 fixtures put the flood block on wave index 0, the v2 ones on index 1
	var both := _errors_of({"level": 1, "volume": 3, "deep_ones": 1})
	assert_bool(both.contains("waves.json: waves[0].flood")).override_failure_message(both).is_true()
	var neither := _errors_of({"deep_ones": 1})
	assert_bool(neither.contains("waves.json: waves[0].flood") and neither.contains("volume")) \
		.override_failure_message(neither).is_true()
	for bad in [0, -1]:
		var e := _errors_of(_block(bad))
		assert_bool(e.contains("waves.json: waves[0].flood.level")) \
			.override_failure_message(e).is_true()
	# TOP 3: levels 1..2 load, 3 is out of range
	var high := _errors_of(_block(3))
	assert_bool(high.contains("waves.json: waves[0].flood.level")) \
		.override_failure_message(high).is_true()
	for ok in [1, 2]:
		assert_bool(_wave_cfg(_block(ok)).ok).is_true()
	# a level on a v2 map
	var v2 := _errors_of({"level": 1, "deep_ones": 1}, true)
	assert_bool(v2.contains("waves.json: waves[1].flood.level")).override_failure_message(v2) \
		.is_true()
	# the version-specific message, not the range check that also fires on a v2 map
	assert_bool(v2.contains("needs a v3 map")).override_failure_message(v2).is_true()
