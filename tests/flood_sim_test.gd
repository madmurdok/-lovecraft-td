class_name FloodSimTest
extends FloodTestBase
## LT-181 (docs/design/LT-179-flood.md §3-§7): the flood inside a run. Fixtures in
## FloodTestBase; build phase 1 s (30 ticks), so with the timer wave 1 starts on tick 30
## (wave tick 0); after call_wave on tick t, wave tick 0 is tick t + 1.
##
## Behaviour (LT-179/S2 list) -> tests:
##   1  test_run_without_a_flood_block_draws_and_emits_nothing,
##      test_real_data_first_flood_wave_floods_as_configured (LT-184: the shipped data floods)
##   10 test_floor_comes_from_barricades_json_even_disabled_else_six
##   14 test_peak_spawns_single_deep_ones_on_drawn_band_cells,
##      test_band_pool_refills_when_the_deep_ones_outnumber_its_cells,
##      test_a_pool_of_one_draws_nothing
##   15 test_peak_spawns_single_deep_ones_on_drawn_band_cells (route, route id, mults),
##      test_flood_deep_one_walks_the_frozen_route_weights
##   16 test_preview_follows_barricades_and_equals_the_rising_cells,
##      test_night_breach_before_the_rise_keeps_the_frozen_set,
##      test_preview_is_empty_without_a_flood_wave_and_after_the_run
##   17 test_timing_with_the_build_timer, test_timing_with_call_wave,
##      test_zero_rise_and_fall_run_in_order_on_one_tick
##   18 test_wave_does_not_clear_before_the_peak_and_the_dawn_cuts_the_fall
##   19 test_debug_end_night_before_the_peak_spawns_nothing_and_cuts
##   20 test_empty_flood_set_enters_at_the_default_route_start
##   21 test_snapshot_flood_fields_through_a_flood, test_zero_length_phase_progress_is_one
##   22 test_same_seed_twice_gives_the_same_flood_and_spawn_cells
##   23 tests/route_source_test.gd test_rng_stream_enum_and_seeds (FLOOD == 9, not repeated)

const OK := SimCommand.CommandResult.OK


func _straight(deep_ones := 5, volume := 6) -> GameConfig:
	return straight_cfg(deep_ones, volume)


# --- 17: timing ---------------------------------------------------------------------------------

func test_timing_with_the_build_timer() -> void:
	var sim := fsim(_straight())
	var ev := run_to(sim, 130)
	var fl := flood_events(ev)
	assert_array(ticks_of(fl)).is_equal([60, 90, 120])
	assert_array(fl.map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.FLOOD_RISING, T.FLOOD_PEAK, T.FLOOD_RECEDED])
	assert_array(ids_of(fl)).is_equal([0, 0, 0])
	assert_int(fl[0].data["wave"]).is_equal(1)
	assert_array(fl[0].data["cells"]).is_equal(SIX)
	assert_int(fl[0].data["rise_ticks"]).is_equal(30)
	assert_int(fl[1].data["wave"]).is_equal(1)
	assert_int(fl[1].data["deep_ones"]).is_equal(5)
	assert_dict(fl[2].data).is_equal({"wave": 1, "cut": false})
	# the Deep Ones' SPAWNEDs come on the peak tick, after FLOOD_PEAK
	var deep := spawned_of(ev, "deep_one")
	assert_int(deep.size()).is_equal(5)
	var peak_at := ev.find(fl[1])
	for e in deep:
		assert_int(e.tick).is_equal(90)
		assert_int(ev.find(e)).is_greater(peak_at)


func test_timing_with_call_wave() -> void:
	var sim := fsim(_straight())
	run_to(sim, 5)
	assert_int(sim.call_wave()).is_equal(OK)
	var fl := flood_events(run_to(sim, 100))
	assert_array(ticks_of(fl)).is_equal([36, 66, 96])  # wave tick 0 = tick 6


func test_zero_rise_and_fall_run_in_order_on_one_tick() -> void:
	var sim := fsim(fcfg(STRAIGHT, [wave(one_hybrid(), flood(6, 2, 0.0, 0.0, 0.0))],
		BARR_OFF_FLOOR_2))
	assert_int(sim.call_wave()).is_equal(OK)
	var ev := run(sim, 2)
	var fl := flood_events(ev)
	assert_array(ticks_of(fl)).is_equal([1, 1, 1])
	assert_array(fl.map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.FLOOD_RISING, T.FLOOD_PEAK, T.FLOOD_RECEDED])
	assert_int(fl[0].data["rise_ticks"]).is_equal(0)
	assert_bool(fl[2].data["cut"]).is_false()
	var deep := spawned_of(ev, "deep_one")
	assert_int(deep.size()).is_equal(2)
	for e in deep:
		assert_int(ev.find(e)).is_between(ev.find(fl[1]) + 1, ev.find(fl[2]) - 1)
	# the groups' spawns of the wave tick come before the flood step
	var hybrid := spawned_of(ev, "hybrid")
	assert_int(ev.find(hybrid[0])).is_less(ev.find(fl[0]))


# --- 14, 15: the peak -----------------------------------------------------------------------------

func test_peak_spawns_single_deep_ones_on_drawn_band_cells() -> void:
	var sim := fsim(_straight(5))
	run_to(sim, 89)
	var spawn_state := sim.rng(SimRng.Stream.SPAWN).state
	assert_int(sim.state.enemies.size()).is_equal(1)  # the hybrid
	run(sim, 1)
	# 5 over bands 0,0,1,1,2,2 linear: 2 / 2 / 1; one Deep One per count, no pack roll
	assert_int(sim.state.enemies.size()).is_equal(6)
	assert_int(sim.rng(SimRng.Stream.SPAWN).state).is_equal(spawn_state)
	var want: Array = replay_draws(SEED, [2, 2, 1], SIX_BANDS)
	var deep := deep_ones_of(sim)
	var starts: Array[Vector2i] = []
	for e in deep:
		starts.append(start_cell(sim, e))
	assert_array(starts).is_equal(want[0])
	assert_int(sim.rng(SimRng.Stream.FLOOD).state).is_equal((want[1] as RandomNumberGenerator).state)
	var walk_speed := SimTime.units_per_tick(1.6 * 0.5)
	for e in deep:
		var x := start_cell(sim, e).x
		assert_str(e.route_id).is_equal("flood")
		assert_int(e.distance).is_equal(0)
		assert_array(route_cells(sim, e)).is_equal(row_cells(range(x, 10), 1))
		assert_float(e.max_hp).is_equal(270.0)  # 135 x wave hp_mult 2
		assert_int(e.base_units_per_tick).is_equal(walk_speed)
		assert_int(e.pack_of).is_equal(0)


func test_band_pool_refills_when_the_deep_ones_outnumber_its_cells() -> void:
	var sim := fsim(_straight(12))
	run_to(sim, 90)
	# 12 linear over 3 bands: 6 / 4 / 2 on bands of 2 cells each
	var want: Array = replay_draws(SEED, [6, 4, 2], SIX_BANDS)
	var starts: Array[Vector2i] = []
	for e in deep_ones_of(sim):
		starts.append(start_cell(sim, e))
	assert_array(starts).is_equal(want[0])
	assert_int(sim.rng(SimRng.Stream.FLOOD).state).is_equal((want[1] as RandomNumberGenerator).state)
	# each band's two cells are used before either is used again
	for b in 3:
		var first: Array = (want[0] as Array).slice([0, 6, 10][b], [0, 6, 10][b] + 2)
		assert_bool(first[0] != first[1]).is_true()


func test_a_pool_of_one_draws_nothing() -> void:
	var sim := fsim(_straight(3, 1))  # one flooded cell, (1, 1)
	run_to(sim, 90)
	var deep := deep_ones_of(sim)
	assert_int(deep.size()).is_equal(3)
	for e in deep:
		assert_object(start_cell(sim, e)).is_equal(Vector2i(1, 1))
	assert_bool(undrawn(sim, SimRng.Stream.FLOOD)).is_true()


func test_flood_deep_one_walks_the_frozen_route_weights() -> void:
	var sim := fsim(fcfg(FORK, [wave(one_hybrid(), flood(3, 3, 0.0, 0.0, 1.0))],
		BARR_ON_FLOOR_2))
	assert_int(sim.build_barricade(Vector2i(2, 0))).is_equal(OK)
	assert_array(sim.flood_preview()).is_equal(cells_of([Vector2i(1, 1), Vector2i(1, 0),
		Vector2i(1, 2)]))
	assert_int(sim.call_wave()).is_equal(OK)
	run(sim, 1)
	var deep := deep_ones_of(sim)
	assert_int(deep.size()).is_equal(3)
	var by_start := {}
	for e in deep:
		by_start[start_cell(sim, e)] = e
	assert_array(by_start.keys()).contains_exactly_in_any_order(
		[Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2)])
	# from (1,0) the barricade's route weight 8 sends it back through S and the bottom branch
	assert_array(route_cells(sim, by_start[Vector2i(1, 0)])).is_equal(cells_of([
		Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2),
		Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2), Vector2i(7, 2), Vector2i(7, 1),
		Vector2i(8, 1)]))


func test_empty_flood_set_enters_at_the_default_route_start() -> void:
	var sim := fsim(fcfg([
		"..........",
		".S#######L",  # no sea: no source
		"..........",
	], [wave(one_hybrid(), flood(6, 3, 0.0, 0.0, 1.0))], BARR_OFF_FLOOR_2))
	assert_array(sim.flood_preview()).is_empty()
	assert_int(sim.call_wave()).is_equal(OK)
	var ev := run(sim, 1)
	var fl := flood_events(ev)
	assert_array(fl[0].data["cells"]).is_empty()
	assert_int(fl[1].data["deep_ones"]).is_equal(3)
	var deep := deep_ones_of(sim)
	assert_int(deep.size()).is_equal(3)
	for e in deep:
		assert_object(start_cell(sim, e)).is_equal(Vector2i(1, 1))
		assert_str(e.route_id).is_equal(sim.config.map.route_ids[0])
	assert_bool(undrawn(sim, SimRng.Stream.FLOOD)).is_true()


# --- 16: preview ----------------------------------------------------------------------------------

func test_preview_follows_barricades_and_equals_the_rising_cells() -> void:
	var sim := fsim(fcfg(FORK, [wave(one_hybrid(), flood(8, 0, 0.0, 1.0, 1.0)),
		wave(one_hybrid())], BARR_ON_FLOOR_2))
	assert_array(sim.flood_preview()).is_equal(FORK_8_FREE)
	assert_int(sim.build_barricade(Vector2i(2, 0))).is_equal(OK)
	assert_array(sim.flood_preview()).is_equal(FORK_8_FULL)
	var id := sim.state.barricades[0].id
	assert_int(sim.remove_barricade(id)).is_equal(OK)
	assert_array(sim.flood_preview()).is_equal(FORK_8_FREE)
	assert_int(sim.build_barricade(Vector2i(2, 0))).is_equal(OK)
	var b := sim.state.barricades[0]
	# half HP halves the water weight (4 -> 2 cells); the build start re-plans
	b.hp = b.max_hp / 2.0
	sim.on_build_start(1)
	assert_array(sim.flood_preview()).is_equal(FORK_8_HALF)
	assert_int(sim.repair_barricade(b.id)).is_equal(OK)
	assert_array(sim.flood_preview()).is_equal(FORK_8_FULL)
	assert_array(sim.flood_preview()).is_equal(FORK_8_FULL)  # pure: asking twice
	assert_bool(undrawn(sim, SimRng.Stream.FLOOD)).is_true()
	assert_array(flood_events(sim.drain_events())).is_empty()
	assert_int(sim.call_wave()).is_equal(OK)
	var fl := flood_events(run(sim, 1))
	assert_array(fl[0].data["cells"]).is_equal(FORK_8_FULL)
	assert_array(sim.flood_preview()).is_equal(FORK_8_FULL)  # WAVE: the frozen set
	assert_array(sim.state.flood_cells).is_equal(FORK_8_FULL)


func test_night_breach_before_the_rise_keeps_the_frozen_set() -> void:
	var sim := fsim(fcfg(FORK, [wave(one_hybrid(), flood(4, 0, 10.0, 1.0, 1.0))],
		{"enabled": true, "floor_cells": 2, "hp": 1}))
	assert_int(sim.build_barricade(Vector2i(2, 0))).is_equal(OK)
	assert_int(sim.build_barricade(Vector2i(2, 2))).is_equal(OK)
	# both branches cost 4 more past column 2: S, (1,0), (1,2), then (3,0) at cost 8
	var day: Array[Vector2i] = cells_of([Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2),
		Vector2i(3, 0)])
	assert_array(sim.flood_preview()).is_equal(day)
	assert_int(sim.call_wave()).is_equal(OK)
	var ev := run_to(sim, 301)  # rise at wave tick 300
	var broken := index_of_type(ev, T.BARRICADE_BROKEN)
	var rising := index_of_type(ev, T.FLOOD_RISING)
	assert_int(broken).override_failure_message("no barricade broke before the rise") \
		.is_between(0, rising - 1)
	assert_int(sim.state.barricades.size()).is_equal(1)
	assert_array(ev[rising].data["cells"]).is_equal(day)
	assert_array(sim.state.flood_cells).is_equal(day)


func test_preview_is_empty_without_a_flood_wave_and_after_the_run() -> void:
	var sim := fsim(_straight())
	assert_array(sim.flood_preview()).is_equal(SIX)
	assert_int(sim.call_wave()).is_equal(OK)
	run(sim, 2)
	assert_int(sim.debug_end_night()).is_equal(OK)
	run(sim, 3)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_array(sim.flood_preview()).is_empty()  # wave 2 has no flood
	assert_int(sim.call_wave()).is_equal(OK)
	run(sim, 2)
	assert_array(sim.flood_preview()).is_empty()
	assert_int(sim.debug_end_night()).is_equal(OK)
	run(sim, 3)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.DONE)
	assert_array(sim.flood_preview()).is_empty()


# --- 18, 19: clearing and the dawn ----------------------------------------------------------------

func test_wave_does_not_clear_before_the_peak_and_the_dawn_cuts_the_fall() -> void:
	var sim := fsim(fcfg(STRAIGHT, [wave(one_hybrid(), flood(6, 0, 2.0, 1.0, 5.0)),
		wave(one_hybrid())], BARR_OFF_FLOOR_2))
	assert_int(sim.call_wave()).is_equal(OK)
	run(sim, 1)
	kill_real(sim)  # every group fired and dead from tick 1 on
	var ev := run_to(sim, 120)
	# peak on wave tick 60 + 30 = tick 91; the wave clears that tick, inside the 5 s fall
	assert_array(ticks_of_type(ev, T.WAVE_CLEARED)).is_equal([91])
	var fl := flood_events(ev)
	assert_array(ticks_of(fl)).is_equal([61, 91, 91])
	assert_int(fl[2].type).is_equal(T.FLOOD_RECEDED)
	assert_dict(fl[2].data).is_equal({"wave": 1, "cut": true})
	assert_int(ev.find(fl[2])).is_less(index_of_type(ev, T.WAVE_CLEARED))
	assert_int(sim.state.flood_phase).is_equal(SimEnums.FloodPhase.NONE)
	assert_array(sim.state.flood_cells).is_empty()
	assert_int(sim.state.flood_bands.size()).is_equal(0)


func test_debug_end_night_before_the_peak_spawns_nothing_and_cuts() -> void:
	var sim := fsim(fcfg(STRAIGHT, [wave(one_hybrid(), flood(6, 4, 2.0, 1.0, 1.0)),
		wave(one_hybrid())], BARR_OFF_FLOOR_2))
	assert_int(sim.call_wave()).is_equal(OK)
	run(sim, 5)
	assert_int(sim.debug_end_night()).is_equal(OK)
	var ev := run(sim, 3)
	assert_int(of_type(ev, T.WAVE_CLEARED).size()).is_equal(1)
	var fl := flood_events(ev)
	assert_int(fl.size()).is_equal(1)
	assert_int(fl[0].type).is_equal(T.FLOOD_RECEDED)
	assert_bool(fl[0].data["cut"]).is_true()
	ev = run(sim, 200)  # through wave 2 (no flood)
	assert_array(flood_events(ev)).is_empty()
	assert_array(spawned_of(ev, "deep_one")).is_empty()
	assert_bool(undrawn(sim, SimRng.Stream.FLOOD)).is_true()


# --- 21: snapshot ---------------------------------------------------------------------------------

func test_snapshot_flood_fields_through_a_flood() -> void:
	var sim := fsim(_straight())
	var s := sim.snapshot()
	assert_array(s.flood_forecast).is_equal(SIX)
	assert_int(s.flood_phase).is_equal(SimEnums.FloodPhase.NONE)
	assert_array(s.flood_cells).is_empty()
	assert_float(s.flood_progress).is_equal(0.0)
	run_to(sim, 30)  # wave 1 started
	s = sim.snapshot()
	assert_array(s.flood_forecast).is_empty()
	assert_int(s.flood_phase).is_equal(SimEnums.FloodPhase.PENDING)
	assert_array(s.flood_cells).is_equal(SIX)
	assert_array(Array(s.flood_bands)).is_equal([0, 0, 1, 1, 2, 2])
	assert_float(s.flood_progress).is_equal(0.0)
	var want := {60: [SimEnums.FloodPhase.RISING, 0.0], 75: [SimEnums.FloodPhase.RISING, 0.5],
		90: [SimEnums.FloodPhase.FALLING, 1.0], 105: [SimEnums.FloodPhase.FALLING, 0.5],
		120: [SimEnums.FloodPhase.NONE, 0.0]}
	for tick: int in want:
		run_to(sim, tick)
		s = sim.snapshot()
		assert_int(s.flood_phase).override_failure_message("phase at %d" % tick) \
			.is_equal(want[tick][0])
		assert_float(s.flood_progress).override_failure_message("progress at %d" % tick) \
			.is_equal_approx(want[tick][1], 1e-9)
		assert_array(s.flood_forecast).is_empty()


func test_zero_length_phase_progress_is_one() -> void:
	var sim := fsim(_straight())
	run_to(sim, 30)
	for phase in [SimEnums.FloodPhase.RISING, SimEnums.FloodPhase.FALLING]:
		sim.state.flood_phase = phase
		sim.state.flood_phase_tick = sim.state.tick
		sim.state.flood_phase_ticks = 0
		assert_float(sim.snapshot().flood_progress).is_equal(1.0)


# --- 10: floor source -----------------------------------------------------------------------------

func test_floor_comes_from_barricades_json_even_disabled_else_six() -> void:
	var waves := [wave(one_hybrid(), flood(100, 0))]
	# enabled: false, floor 2: x 1..7
	assert_array(fsim(fcfg(STRAIGHT, waves, BARR_OFF_FLOOR_2)).flood_preview()) \
		.is_equal(row_cells([1, 2, 3, 4, 5, 6, 7], 1))
	# no barricades.json: floor 6, passable while 9 - x >= 6
	assert_array(fsim(fcfg(STRAIGHT, waves)).flood_preview()) \
		.is_equal(row_cells([1, 2, 3], 1))


# --- 22: determinism ------------------------------------------------------------------------------

func test_same_seed_twice_gives_the_same_flood_and_spawn_cells() -> void:
	var cfg := _straight(12)
	var runs: Array = []
	for i in 2:
		var sim := fsim(cfg)
		var ev := run_to(sim, 90)
		var starts: Array[Vector2i] = []
		for e in deep_ones_of(sim):
			starts.append(start_cell(sim, e))
		runs.append([flood_events(ev)[0].data["cells"], starts])
	assert_int((runs[0][1] as Array).size()).is_equal(12)
	assert_array(runs[1][0]).is_equal(runs[0][0])
	assert_array(runs[1][1]).is_equal(runs[0][1])


# --- 1: no flood block ----------------------------------------------------------------------------

func _assert_flood_clear(sim: Simulation) -> void:
	assert_int(sim.state.flood_phase).is_equal(SimEnums.FloodPhase.NONE)
	assert_array(sim.state.flood_cells).is_empty()
	assert_int(sim.state.flood_bands.size()).is_equal(0)
	assert_array(sim.flood_preview()).is_empty()


func _two_waves(sim: Simulation) -> Array[SimEvent]:
	var ev: Array[SimEvent] = []
	_assert_flood_clear(sim)
	assert_int(sim.call_wave()).is_equal(OK)
	ev.append_array(run(sim, 60))
	_assert_flood_clear(sim)
	assert_int(sim.debug_end_night()).is_equal(OK)
	ev.append_array(run(sim, 3))
	_assert_flood_clear(sim)
	assert_int(sim.call_wave()).is_equal(OK)
	ev.append_array(run(sim, 60))
	_assert_flood_clear(sim)
	return ev


func test_run_without_a_flood_block_draws_and_emits_nothing() -> void:
	var sim := fsim(fcfg(STRAIGHT, [wave(one_hybrid()), wave(one_hybrid())], BARR_OFF_FLOOR_2))
	var ev := _two_waves(sim)
	assert_array(flood_events(ev)).is_empty()
	assert_bool(undrawn(sim, SimRng.Stream.FLOOD)).is_true()
	assert_float(sim.snapshot().flood_progress).is_equal(0.0)


## LT-184: the shipped data floods; the waves before the first flood have no flood block, and
## the first flooding wave rises, peaks and recedes on the ticks of its own block (read from
## the loaded config), with its Deep Ones. LT-236: the shipped flood is a sea-level flood on
## spit_01; the cells it floods are the dawn forecast (preview equals actual), never a
## lighthouse or ROCK cell.
func test_real_data_first_flood_wave_floods_as_configured() -> void:
	var cfg := real_config()
	var first := -1
	for i in cfg.waves.waves.size():
		if cfg.waves.waves[i].flood != null:
			first = i
			break
	assert_int(first).is_greater(0)
	for i in first:
		assert_object(cfg.waves.waves[i].flood).is_null()
	var fd: WavesConfig.Flood = cfg.waves.waves[first].flood
	var sim := fsim(cfg)
	var ev1: Array[SimEvent] = []
	for i in first:
		assert_int(sim.call_wave()).is_equal(OK)
		ev1.append_array(run(sim, 60))
		assert_int(sim.debug_end_night()).is_equal(OK)
		ev1.append_array(run(sim, 3))
	assert_array(flood_events(ev1)).is_empty()
	assert_int(fd.level).is_greater(0)
	var forecast := sim.flood_preview()
	assert_int(sim.call_wave()).is_equal(OK)
	var w0 := sim.state.tick + 1  # a called wave's tick 0 is the next tick
	var a := w0 + SimTime.ticks(fd.at_s)
	var p := a + SimTime.ticks(fd.rise_s)
	var f := p + SimTime.ticks(fd.fall_s)
	var ev := run_to(sim, f + 5)
	var fl := flood_events(ev)
	assert_array(fl.map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.FLOOD_RISING, T.FLOOD_PEAK, T.FLOOD_RECEDED])
	assert_array(ticks_of(fl)).is_equal([a, p, f])
	for e in fl:
		assert_int(e.data["wave"]).is_equal(first + 1)
	var risen := cells_of(fl[0].data["cells"])
	assert_int(risen.size()).is_greater(0)
	assert_array(risen).contains_exactly_in_any_order(forecast)
	var m := cfg.map
	for c in risen:
		assert_bool(m.lighthouse_cells().has(c)).override_failure_message(str(c)).is_false()
		assert_int(m.kind_at(c)).override_failure_message(str(c)).is_not_equal(MapDef.Kind.ROCK)
	assert_int(fl[1].data["deep_ones"]).is_equal(fd.deep_ones)
	assert_bool(fl[2].data["cut"]).is_false()
	var deep := spawned_of(ev, "deep_one")
	assert_int(deep.size()).is_equal(fd.deep_ones)
	for e in deep:
		assert_int(e.tick).is_equal(p)


## LT-236 (LT-210 §4.1): on the shipped map the shipped levels flood a nonempty set, and the
## level-1 set lies inside the level-2 set (water only rises with the level); neither holds a
## lighthouse cell. Same steps as a level flood with no barricades. The sizes 15 and 30 are
## spit_01's own (maps/spit_01/report.txt, check_map; recomputed headless with FloodRules).
func test_real_map_level_1_floods_a_subset_of_level_2() -> void:
	var m := real_config().map
	var mask := mask_of(m, FloodRules.DEFAULT_FLOOR_CELLS)
	var sets := {}
	for level in [1, 2]:
		var low := FloodRules.level_mask(m, mask, level, {}, FloodRules.DAM_LEVELS)
		var r := FloodRules.compute(m, low, FloodRules.capacities(m, low),
			FloodRules.sources(m, low), PackedInt64Array(), FloodRules.UNBOUNDED_VOLUME, {})
		sets[level] = cells_of(r.cells)
		assert_int((sets[level] as Array).size()).override_failure_message("level %d" % level) \
			.is_greater(0)
		for c: Vector2i in sets[level]:
			assert_bool(m.lighthouse_cells().has(c)).override_failure_message(str(c)).is_false()
	assert_array(sets[2]).contains(sets[1])
	assert_int((sets[1] as Array).size()).is_equal(15)
	assert_int((sets[2] as Array).size()).is_equal(30)
