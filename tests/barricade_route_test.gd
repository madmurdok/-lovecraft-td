class_name BarricadeRouteTest
extends BarricadeTestBase
## LT-178: breach weight and the re-plan (docs/design/LT-176-barricades.md §3 weight, §5;
## LT-18 §3, §3.1 a; behaviours LT-176/S2 11-13, 15, 22). FORK's detour is 2 cells and the tie
## rule takes the short branch, so a barricade on it switches the plan exactly when its weight
## exceeds 2 cells. Expected values come from the spec, not from the code.
##
## Behaviour -> tests:
##   11 weight > detour switches, equal keeps   test_a_weight_above_the_detour_*,
##                                              test_a_weight_equal_to_the_detour_keeps_*
##   12 weight = ceil(cells x U x hp / max)     test_route_extra_cost_*, test_half_hp_*
##   13 re-plan after each OK command           test_each_ok_command_replans_*,
##                                              test_a_refused_command_does_not_replan,
##                                              test_v1_replans_without_route_planned
##   15 SimRoute.distance_of                    test_distance_of_*
##   22 extra-cost arrays empty / grid length   test_route_extra_cost_*, test_water_extra_cost_*


# --- 11: weight switches the route -------------------------------------------------------------

func test_without_barricades_the_plan_takes_the_short_branch() -> void:
	var sim := fork_sim()
	assert_array(next_cells(sim)).is_equal(short_cells())


func test_a_weight_above_the_detour_switches_route_next_to_the_detour() -> void:
	var sim := fork_sim()  # weight 8 cells > detour 2
	put_barricade(sim, SHORT_MID)
	assert_array(next_cells(sim)).is_equal(long_cells())
	# the smallest weight above the detour switches too
	var sim3 := fork_sim(fix({"weight_cells": 3}))
	put_barricade(sim3, SHORT_MID)
	assert_array(next_cells(sim3)).is_equal(long_cells())


func test_a_weight_equal_to_the_detour_keeps_the_tie_route() -> void:
	var sim := fork_sim(fix({"weight_cells": 2}))
	put_barricade(sim, SHORT_MID)
	assert_array(next_cells(sim)).is_equal(short_cells())


func test_a_zero_weight_barricade_changes_no_route() -> void:
	var sim := fork_sim(fix({"weight_cells": 0}))
	put_barricade(sim, SHORT_MID)
	assert_array(next_cells(sim)).is_equal(short_cells())


func test_removing_the_barricade_switches_back() -> void:
	var sim := fork_sim()
	var b := put_barricade(sim, SHORT_MID)
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	assert_array(next_cells(sim)).is_equal(short_cells())


func test_barricades_on_both_branches_add_up() -> void:
	var sim := fork_sim(fix({"weight_cells": 3}))
	put_barricade(sim, SHORT_MID)
	put_barricade(sim, LONG_MID)  # 7 + 3 against 9 + 3: short again
	assert_array(next_cells(sim)).is_equal(short_cells())


# --- 12: the weight follows HP ----------------------------------------------------------------------

func test_route_extra_cost_is_ceil_of_weight_times_the_hp_fraction() -> void:
	var sim := fork_sim()
	var grid := sim.config.map.grid
	var a := put_barricade(sim, SHORT_MID)
	var b := put_barricade(sim, LONG_MID)
	var extra := sim._barricades.route_extra_cost()
	assert_int(extra.size()).is_equal(grid.cell_count())
	assert_int(extra[grid.index(SHORT_MID)]).is_equal(8 * U)
	assert_int(extra[grid.index(LONG_MID)]).is_equal(8 * U)
	var others := 0
	for i in extra.size():
		if i != grid.index(SHORT_MID) and i != grid.index(LONG_MID):
			others += absi(extra[i])
	assert_int(others).is_equal(0)
	a.hp = 50.0
	b.hp = 100.0 / 7.0  # 8 x 30000 / 7 = 34285.71...: ceil 34286
	extra = sim._barricades.route_extra_cost()
	assert_int(extra[grid.index(SHORT_MID)]).is_equal(4 * U)
	assert_int(extra[grid.index(LONG_MID)]).is_equal(34286)


func test_half_hp_halves_the_weight_and_the_next_dawn_plan_reads_it() -> void:
	# weight 3 cells: full HP 7 + 3 > 9 takes the long branch, half HP 7 + 1.5 < 9 the short one
	var sim := directed(fork_sim(fix({"weight_cells": 3})))
	var b := put_barricade(sim, SHORT_MID)
	assert_array(next_cells(sim)).is_equal(long_cells())
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_array(now_cells(sim)).is_equal(long_cells())
	b.hp = 50.0  # damaged at night: the frozen plan stays
	run(sim, 2)
	assert_array(now_cells(sim)).is_equal(long_cells())
	assert_int(sim.debug_end_night()).is_equal(R.OK)
	run(sim, 3)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.state.route_next.wave).is_equal(2)
	assert_array(next_cells(sim)).is_equal(short_cells())


# --- 13: re-plan -------------------------------------------------------------------------------------------

func _types(ev: Array[SimEvent]) -> Array:
	return ev.map(func(e: SimEvent) -> int: return e.type)


func test_each_ok_command_replans_once_on_v2_after_gold_changed() -> void:
	var sim := directed(fork_sim())
	var before_now := sim.state.route_now
	var wave := sim.state.wave_index + 1
	assert_int(sim.build_barricade(SHORT_MID)).is_equal(R.OK)
	var ev := sim.drain_events()
	assert_array(_types(ev)).is_equal([T.BARRICADE_BUILT, T.GOLD_CHANGED, T.ROUTE_PLANNED])
	assert_int(ev[2].data["wave"]).is_equal(wave)
	assert_int(sim.state.route_next.wave).is_equal(wave)
	var b := barricade_on(sim, SHORT_MID)
	b.hp = 40.0
	assert_int(sim.repair_barricade(b.id)).is_equal(R.OK)
	assert_array(_types(sim.drain_events())) \
		.is_equal([T.BARRICADE_REPAIRED, T.GOLD_CHANGED, T.ROUTE_PLANNED])
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	assert_array(_types(sim.drain_events())) \
		.is_equal([T.BARRICADE_REMOVED, T.GOLD_CHANGED, T.ROUTE_PLANNED])
	# route_now is the plan in force until the wave starts
	assert_bool(sim.state.route_now == before_now).is_true()


func test_route_now_takes_the_replanned_route_only_at_wave_start() -> void:
	var sim := directed(fork_sim())
	put_barricade(sim, SHORT_MID)
	assert_array(next_cells(sim)).is_equal(long_cells())
	assert_bool(sim.state.route_now == sim.state.route_next).is_false()
	run(sim, 5)
	assert_bool(sim.state.route_now == sim.state.route_next).is_false()
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_array(now_cells(sim)).is_equal(long_cells())
	# a walker of the wave takes the long branch
	var e := sim.enemy_by_id(sim.spawn_enemy("cultist"))
	assert_int(e.route.distance_of(SHORT_MID)).is_equal(-1)
	assert_int(e.route.distance_of(LONG_MID)).is_greater(0)


func test_a_refused_command_does_not_replan() -> void:
	var sim := directed(fork_sim())
	var plan := sim.state.route_next
	assert_int(sim.build_barricade(Vector2i(2, 2))).is_equal(R.NOT_A_CHANNEL)
	assert_int(sim.repair_barricade(999999)).is_equal(R.NO_SUCH_BARRICADE)
	assert_int(sim.remove_barricade(999999)).is_equal(R.NO_SUCH_BARRICADE)
	assert_array(sim.drain_events()).is_empty()
	assert_bool(sim.state.route_next == plan).is_true()


func test_v1_replans_without_route_planned() -> void:
	var sim := directed(line_sim())
	assert_int(sim.build_barricade(Vector2i(5, 0))).is_equal(R.OK)
	assert_array(_types(sim.drain_events())).is_equal([T.BARRICADE_BUILT, T.GOLD_CHANGED])
	# v1 ignores the weight: the one route still runs through the barricade
	var cells: Array = Array(sim.state.route_next.cells.values()[0])
	assert_bool(cells.has(Vector2i(5, 0))).is_true()


func test_no_replan_at_night_when_a_barricade_breaks() -> void:
	var sim := directed(fork_sim(fix({"weight_cells": 2})))  # the tie keeps the short branch
	var b := put_barricade(sim, SHORT_MID)
	assert_int(sim.call_wave()).is_equal(R.OK)
	var plan := sim.state.route_next
	var e := walker(sim, "cultist", 0)
	e.distance = stop_of(e.route, SHORT_MID)
	b.hp = 0.01
	sim.drain_events()
	var ev := run(sim, 1)
	assert_int(of_type(ev, T.BARRICADE_BROKEN).size()).is_equal(1)
	assert_int(of_type(ev, T.BARRICADE_BROKEN)[0].data["by"]).is_equal(e.id)
	assert_int(of_type(ev, T.ROUTE_PLANNED).size()).is_equal(0)
	assert_bool(sim.state.route_next == plan).is_true()


# --- 15: distance_of -----------------------------------------------------------------------------------------

func test_distance_of_is_the_cumulative_distance_and_minus_one_off_route() -> void:
	var grid := fork_sim().config.map.grid
	var cells := long_cells()
	var route := SimRoute.from_cells(grid, cells)
	for i in cells.size():
		assert_int(route.distance_of(cells[i])).is_equal(i * U)
	assert_int(route.distance_of(SHORT_MID)).is_equal(-1)
	assert_int(route.distance_of(Vector2i(2, 2))).is_equal(-1)


# --- 22: extra-cost arrays ------------------------------------------------------------------------------------

func test_route_extra_cost_is_empty_with_no_barricade() -> void:
	var sim := fork_sim()
	assert_int(sim._barricades.route_extra_cost().size()).is_equal(0)
	var b := put_barricade(sim, SHORT_MID)
	assert_int(sim._barricades.route_extra_cost().size()) \
		.is_equal(sim.config.map.grid.cell_count())
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	assert_int(sim._barricades.route_extra_cost().size()).is_equal(0)


func test_water_extra_cost_uses_water_weight_cells_on_the_same_shape() -> void:
	var sim := fork_sim()
	var grid := sim.config.map.grid
	assert_int(sim._barricades.water_extra_cost().size()).is_equal(0)
	var b := put_barricade(sim, SHORT_MID)
	var w := sim._barricades.water_extra_cost()
	assert_int(w.size()).is_equal(grid.cell_count())
	assert_int(w[grid.index(SHORT_MID)]).is_equal(4 * U)
	b.hp = 25.0
	assert_int(sim._barricades.water_extra_cost()[grid.index(SHORT_MID)]).is_equal(U)
