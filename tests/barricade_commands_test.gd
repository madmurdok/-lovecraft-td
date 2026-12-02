class_name BarricadeCommandsTest
extends BarricadeTestBase
## LT-178: the three barricade commands, cap, floor ban, refunds, dawn and the snapshot
## (docs/design/LT-176-barricades.md §2, §6, §7; LT-18 §6, §13 Q2/Q4; behaviours LT-176/S2
## 7-10, 18-21, 24). Expected values come from the spec, not from the code. Sims run without
## a WaveDirector (phase NONE = day) unless a test needs the night.
##
## Behaviour -> tests:
##   7  build OK                 test_build_takes_the_next_id_full_hp_and_the_cost,
##                               test_build_emits_built_then_gold_and_logs_and_replays
##   8  build refusal order      test_not_a_channel_*, test_build_refusals_*_order
##   9  cap                      test_cap_is_three_at_l1_and_four_after_an_upgrade
##   10 floor                    test_floor_*
##   18 repair                   test_repair_*
##   19 remove                   test_remove_*
##   20 dawn                     test_dawn_clears_built_today_and_emits_nothing
##   21 snapshot                 test_snapshot_lists_barricades_in_id_order_with_the_cap
##   24 facade                   test_facade_queries_answer_zero_for_an_unknown_id
##   can_* = action             test_every_can_matches_its_command_*

const NOWHERE := 999999


# --- 7: build -------------------------------------------------------------------------------------

func test_build_takes_the_next_id_full_hp_and_the_cost() -> void:
	var sim := line_sim()
	sim.state.gold = 100
	var id := sim.state.next_id
	var b := put_barricade(sim, Vector2i(5, 0))
	assert_int(b.id).is_equal(id)
	assert_int(sim.state.next_id).is_equal(id + 1)
	assert_float(b.hp).is_equal(100.0)
	assert_float(b.max_hp).is_equal(100.0)
	assert_bool(b.built_today).is_true()
	assert_int(sim.state.gold).is_equal(60)
	assert_int(sim.state.barricade_at[Vector2i(5, 0)]).is_equal(id)


func test_build_emits_built_then_gold_and_logs_and_replays() -> void:
	var sim := line_sim()
	sim.state.gold = 100
	run(sim, 3)
	var b := put_barricade(sim, Vector2i(4, 0))
	var ev := sim.drain_events()
	assert_array(ev.map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.BARRICADE_BUILT, T.GOLD_CHANGED])  # v1: no ROUTE_PLANNED
	assert_int(ev[0].id).is_equal(b.id)
	assert_dict(ev[0].data).is_equal({"cell": Vector2i(4, 0), "cost": 40, "hp": 100.0})
	assert_int(ev[1].id).is_equal(b.id)
	assert_int(ev[1].data["delta"]).is_equal(-40)
	assert_str(ev[1].data["reason"]).is_equal("barricade")
	assert_int(sim.state.command_log.size()).is_equal(1)
	assert_array(sim.state.command_log[0]).is_equal([3, "build_barricade", Vector2i(4, 0)])
	# the log replays into the same state
	var twin := line_sim()
	twin.state.gold = 100
	run(twin, 3)
	assert_int(twin.replay_command(sim.state.command_log[0])).is_equal(R.OK)
	var tb := barricade_on(twin, Vector2i(4, 0))
	assert_object(tb).is_not_null()
	assert_int(tb.id).is_equal(b.id)
	assert_int(twin.state.gold).is_equal(sim.state.gold)


# --- 8: refusals -----------------------------------------------------------------------------------

func test_not_a_channel_island_sea_rock_entry_lighthouse_unreached() -> void:
	var sim := fork_sim(fix({"floor_cells": 0}))  # no floor: L would otherwise be IN_FLOOR too
	for c: Vector2i in [Vector2i(0, 2), Vector2i(2, 2), Vector2i(4, 0), Vector2i(9, 4),
			Vector2i(0, 3), Vector2i(15, 3), Vector2i(10, 5)]:
		assert_int(sim.can_build_barricade(c)).override_failure_message("cell %s" % c) \
			.is_equal(R.NOT_A_CHANNEL)
	assert_int(sim.config.map.kind_at(Vector2i(10, 5))).is_equal(MapDef.Kind.PATH)
	assert_int(sim.config.map.kind_at(Vector2i(9, 4))).is_equal(MapDef.Kind.ROCK)
	# the channel cells next to them are fine
	for c: Vector2i in [Vector2i(1, 3), SHORT_MID, LONG_MID, Vector2i(14, 3)]:
		assert_int(sim.can_build_barricade(c)).override_failure_message("cell %s" % c) \
			.is_equal(R.OK)


func test_not_a_channel_on_v1_islands_sea_spawn_and_lighthouse() -> void:
	var sim := line_sim()
	for c: Vector2i in [Vector2i(5, 1), Vector2i(5, 2), Vector2i(0, 0), Vector2i(14, 0)]:
		assert_int(sim.can_build_barricade(c)).override_failure_message("cell %s" % c) \
			.is_equal(R.NOT_A_CHANNEL)


func test_build_refusals_in_floor_before_occupied_cap_gold_and_night() -> void:
	var sim := directed(fork_sim(fix({"max_count": 1, "per_lighthouse_level": 0})))
	put_barricade(sim, TRUNK_EDGE)  # cap 1 reached
	sim.state.gold = 0
	assert_int(sim.call_wave()).is_equal(R.OK)
	# every later check would fail too: the first in the spec's order wins
	assert_int(sim.can_build_barricade(FLOOR_EDGE)).is_equal(R.IN_FLOOR)
	assert_int(sim.can_build_barricade(TRUNK_EDGE)).is_equal(R.OCCUPIED)
	assert_int(sim.can_build_barricade(SHORT_MID)).is_equal(R.BARRICADE_CAP)


func test_build_refusals_gold_before_night_and_night_last() -> void:
	var sim := directed(fork_sim())
	assert_int(sim.call_wave()).is_equal(R.OK)
	sim.state.gold = 39
	assert_int(sim.can_build_barricade(SHORT_MID)).is_equal(R.NOT_ENOUGH_GOLD)
	sim.state.gold = 40
	assert_int(sim.can_build_barricade(SHORT_MID)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.build_barricade(SHORT_MID)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.state.barricades.size()).is_equal(0)


func test_build_refusals_outcome_first_and_off_before_not_a_channel() -> void:
	var sim := line_sim()
	sim.state.outcome = SimEnums.Outcome.WON
	assert_int(sim.can_build_barricade(Vector2i(5, 1))).is_equal(R.OUTCOME_REACHED)
	var off := line_sim(fix({"enabled": false}))
	assert_int(off.can_build_barricade(Vector2i(5, 1))).is_equal(R.NO_BARRICADES)
	# L: not a channel, though also in the floor
	assert_int(line_sim().can_build_barricade(Vector2i(14, 0))).is_equal(R.NOT_A_CHANNEL)


func test_occupied_by_a_live_ground_enemy_but_not_by_a_flyer() -> void:
	var sim := line_sim()
	var e := walker(sim, "cultist", 5 * U, 0)
	assert_int(sim.can_build_barricade(Vector2i(5, 0))).is_equal(R.OCCUPIED)
	assert_int(sim.can_build_barricade(Vector2i(6, 0))).is_equal(R.OK)
	sim.apply_damage(e.id, 1.0e12, "test")
	run(sim, 1)  # the dead enemy is removed
	assert_int(sim.can_build_barricade(Vector2i(5, 0))).is_equal(R.OK)
	# a flyer over the cell does not occupy it (its straight S -> L line runs along row 0)
	var f := walker(sim, "night_gaunt", 5 * U, 0)
	assert_object(f.def).is_not_null()
	assert_bool(f.def.flying).is_true()
	assert_that(sim.config.map.grid.cell_at(f.route.position_at(f.distance))) \
		.is_equal(Vector2i(5, 0))
	assert_int(sim.can_build_barricade(Vector2i(5, 0))).is_equal(R.OK)


func test_a_refused_build_changes_nothing() -> void:
	var sim := line_sim()
	sim.state.gold = 10
	sim.drain_events()
	var id := sim.state.next_id
	assert_int(sim.build_barricade(Vector2i(5, 0))).is_equal(R.NOT_ENOUGH_GOLD)
	assert_int(sim.state.gold).is_equal(10)
	assert_int(sim.state.next_id).is_equal(id)
	assert_array(sim.drain_events()).is_empty()
	assert_array(sim.state.command_log).is_empty()


# --- 9: cap -----------------------------------------------------------------------------------------

func test_cap_is_three_at_l1_and_four_after_an_upgrade() -> void:
	var sim := line_sim()
	assert_int(sim.barricade_cap()).is_equal(3)
	for x in [2, 4, 6]:
		put_barricade(sim, Vector2i(x, 0))
	assert_int(sim.can_build_barricade(Vector2i(8, 0))).is_equal(R.BARRICADE_CAP)
	assert_int(sim.build_barricade(Vector2i(8, 0))).is_equal(R.BARRICADE_CAP)
	assert_int(sim.upgrade_lighthouse()).is_equal(R.OK)
	assert_int(sim.barricade_cap()).is_equal(4)
	put_barricade(sim, Vector2i(8, 0))
	assert_int(sim.can_build_barricade(Vector2i(7, 0))).is_equal(R.BARRICADE_CAP)
	# a removed one frees a place
	assert_int(sim.remove_barricade(sim.state.barricades[0].id)).is_equal(R.OK)
	assert_int(sim.can_build_barricade(Vector2i(7, 0))).is_equal(R.OK)


func test_cap_follows_max_count_and_per_level() -> void:
	var sim := line_sim(fix({"max_count": 1, "per_lighthouse_level": 2}))
	assert_int(sim.barricade_cap()).is_equal(1)
	assert_int(sim.upgrade_lighthouse()).is_equal(R.OK)
	assert_int(sim.barricade_cap()).is_equal(3)


# --- 10: floor ---------------------------------------------------------------------------------------

func test_floor_refuses_below_floor_cells_and_allows_at_it() -> void:
	var sim := line_sim()  # base cost of (x, 0) is 14 - x cells
	assert_int(sim.can_build_barricade(Vector2i(8, 0))).is_equal(R.OK)  # 6 cells
	for x in range(9, 14):  # 5 .. 1 cells
		assert_int(sim.can_build_barricade(Vector2i(x, 0))) \
			.override_failure_message("x %d" % x).is_equal(R.IN_FLOOR)
	var fork := fork_sim()
	assert_int(fork.can_build_barricade(TRUNK_EDGE)).is_equal(R.OK)
	assert_int(fork.can_build_barricade(FLOOR_EDGE)).is_equal(R.IN_FLOOR)


func test_floor_follows_floor_cells() -> void:
	var sim := line_sim(fix({"floor_cells": 3}))
	assert_int(sim.can_build_barricade(Vector2i(11, 0))).is_equal(R.OK)  # 3 cells
	assert_int(sim.can_build_barricade(Vector2i(12, 0))).is_equal(R.IN_FLOOR)  # 2 cells


func test_floor_does_not_move_under_legal_barricades() -> void:
	var sim := fork_sim(fix({"max_count": 6}))
	var m := sim.config.map
	var base := WalkField.over(m.grid, m.lighthouse, m.walk_mask(), U)
	var floor_cells: Array[Vector2i] = []
	for c in m.grid.cells():
		if base.reaches(c) and base.cost_at(c) < 6 * U:
			floor_cells.append(c)
	assert_int(floor_cells.size()).is_equal(6)  # L and (10..14, 3)
	for c: Vector2i in [TRUNK_EDGE, Vector2i(6, 3), SHORT_MID, LONG_MID, Vector2i(1, 3)]:
		put_barricade(sim, c)
	# the floor refuses the same cells after the builds
	for c in floor_cells:
		if c != m.lighthouse:
			assert_int(sim.can_build_barricade(c)).is_equal(R.IN_FLOOR)
	var now := WalkField.over(m.grid, m.lighthouse, m.walk_mask(), U,
		sim._barricades.route_extra_cost())
	for c in floor_cells:
		assert_int(now.cost_at(c)).override_failure_message("cell %s" % c) \
			.is_equal(base.cost_at(c))


# --- 18: repair ----------------------------------------------------------------------------------------

func test_repair_costs_ceil_of_the_missing_fraction_and_restores_max_hp() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, Vector2i(5, 0))
	b.hp = 37.0  # 63% missing: ceil(40 x 0.63) = ceil(25.2) = 26
	assert_int(sim.repair_cost_of(b.id)).is_equal(26)
	sim.state.gold = 1000
	sim.drain_events()
	run(sim, 2)
	assert_int(sim.repair_barricade(b.id)).is_equal(R.OK)
	assert_float(b.hp).is_equal(100.0)
	assert_int(sim.state.gold).is_equal(974)
	var ev := sim.drain_events()
	assert_array(ev.map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.BARRICADE_REPAIRED, T.GOLD_CHANGED])
	assert_dict(ev[0].data).is_equal({"cell": Vector2i(5, 0), "cost": 26, "hp": 100.0})
	assert_str(ev[1].data["reason"]).is_equal("barricade_repair")
	assert_array(sim.state.command_log.back()).is_equal([sim.state.tick, "repair_barricade", b.id])


func test_repair_of_a_scratch_costs_one() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, Vector2i(5, 0))
	b.hp = 99.9
	assert_int(sim.repair_cost_of(b.id)).is_equal(1)  # ceil(0.04)


func test_repair_refusals_in_order() -> void:
	var sim := directed(line_sim())
	var b := put_barricade(sim, Vector2i(5, 0))
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.FULL_HP)
	assert_int(sim.can_repair_barricade(NOWHERE)).is_equal(R.NO_SUCH_BARRICADE)
	b.hp = 50.0  # price 20
	sim.state.gold = 19
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.NOT_ENOUGH_GOLD)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.NOT_ENOUGH_GOLD)  # gold before night
	sim.state.gold = 20
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.repair_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_float(b.hp).is_equal(50.0)
	b.hp = 100.0
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.FULL_HP)  # full before night
	assert_int(sim.can_repair_barricade(NOWHERE)).is_equal(R.NO_SUCH_BARRICADE)
	sim.state.outcome = SimEnums.Outcome.LOST
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.OUTCOME_REACHED)
	var off := line_sim(fix({"enabled": false}))
	assert_int(off.can_repair_barricade(NOWHERE)).is_equal(R.NO_BARRICADES)


# --- 19: remove -------------------------------------------------------------------------------------------

func test_remove_on_the_day_built_refunds_the_same_day_ratio_times_hp() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, Vector2i(5, 0))
	var same := sim.config.economy.same_day_refund_ratio
	assert_int(sim.remove_refund_of(b.id)).is_equal(roundi(40 * same))
	b.hp = 50.0
	assert_int(sim.remove_refund_of(b.id)).is_equal(roundi(40 * same * 0.5))
	var gold := sim.state.gold
	sim.drain_events()
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(gold + roundi(40 * same * 0.5))
	assert_int(sim.state.barricades.size()).is_equal(0)
	assert_bool(sim.state.barricade_at.has(Vector2i(5, 0))).is_false()
	var ev := sim.drain_events()
	assert_array(ev.map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.BARRICADE_REMOVED, T.GOLD_CHANGED])
	assert_int(ev[0].id).is_equal(b.id)
	assert_dict(ev[0].data).is_equal({"cell": Vector2i(5, 0), "refund": roundi(20 * same)})
	assert_str(ev[1].data["reason"]).is_equal("barricade_remove")
	assert_array(sim.state.command_log.back()).is_equal([sim.state.tick, "remove_barricade", b.id])


func test_remove_after_a_dawn_refunds_the_sell_ratio_times_hp() -> void:
	var sim := directed(line_sim())
	var b := put_barricade(sim, Vector2i(5, 0))
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_int(sim.can_remove_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.debug_end_night()).is_equal(R.OK)
	run(sim, 3)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_bool(b.built_today).is_false()
	var sell := sim.config.economy.sell_refund_ratio
	b.hp = 75.0
	assert_int(sim.remove_refund_of(b.id)).is_equal(roundi(40 * sell * 0.75))
	var gold := sim.state.gold
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(gold + roundi(40 * sell * 0.75))


func test_remove_with_a_zero_refund_emits_no_gold_changed() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, Vector2i(5, 0))
	b.hp = 0.001  # refund rounds to 0
	sim.drain_events()
	var gold := sim.state.gold
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(gold)
	assert_array(sim.drain_events().map(func(e: SimEvent) -> int: return e.type)) \
		.is_equal([T.BARRICADE_REMOVED])


func test_remove_refusals_in_order() -> void:
	var sim := line_sim()
	assert_int(sim.can_remove_barricade(NOWHERE)).is_equal(R.NO_SUCH_BARRICADE)
	assert_int(sim.remove_barricade(NOWHERE)).is_equal(R.NO_SUCH_BARRICADE)
	sim.state.outcome = SimEnums.Outcome.LOST
	assert_int(sim.can_remove_barricade(NOWHERE)).is_equal(R.OUTCOME_REACHED)
	var off := line_sim(fix({"enabled": false}))
	assert_int(off.can_remove_barricade(NOWHERE)).is_equal(R.NO_BARRICADES)


# --- 20: dawn ---------------------------------------------------------------------------------------------

func test_dawn_clears_built_today_and_emits_nothing() -> void:
	var with_b := directed(line_sim())
	var without := directed(line_sim())
	var b := put_barricade(with_b, Vector2i(5, 0))
	with_b.drain_events()
	for s: Simulation in [with_b, without]:
		assert_int(s.call_wave()).is_equal(R.OK)
		assert_int(s.debug_end_night()).is_equal(R.OK)
	var ev_with := run(with_b, 3)
	var ev_without := run(without, 3)
	assert_bool(b.built_today).is_false()
	assert_int(with_b.state.phase).is_equal(SimEnums.Phase.BUILD)
	var kinds := func(evs: Array[SimEvent]) -> Array:
		return evs.map(func(e: SimEvent) -> int: return e.type)
	assert_array(kinds.call(ev_with)).is_equal(kinds.call(ev_without))
	for e in ev_with:
		assert_bool(String(T.keys()[e.type]).begins_with("BARRICADE")).is_false()


# --- 21: snapshot -----------------------------------------------------------------------------------------

func test_snapshot_lists_barricades_in_id_order_with_the_cap() -> void:
	var sim := line_sim()
	var a := put_barricade(sim, Vector2i(7, 0))
	var b := put_barricade(sim, Vector2i(2, 0))
	b.hp = 12.5
	var snap := sim.snapshot()
	assert_int(snap.barricade_cap).is_equal(3)
	assert_int(snap.barricades.size()).is_equal(2)
	var r0 := snap.barricades[0]
	var r1 := snap.barricades[1]
	assert_int(r0.id).is_equal(a.id)
	assert_int(r1.id).is_equal(b.id)
	assert_bool(a.id < b.id).is_true()
	assert_that(r0.cell).is_equal(Vector2i(7, 0))
	assert_that(r0.centre).is_equal(sim.config.map.grid.centre(Vector2i(7, 0)))
	assert_float(r1.hp).is_equal(12.5)
	assert_float(r1.max_hp).is_equal(100.0)
	assert_bool(r1.built_today).is_true()
	# a record is a copy: a later change does not reach it
	b.hp = 1.0
	assert_float(r1.hp).is_equal(12.5)
	assert_int(sim.upgrade_lighthouse()).is_equal(R.OK)
	assert_int(sim.snapshot().barricade_cap).is_equal(4)


# --- 24: facade ---------------------------------------------------------------------------------------------

func test_facade_queries_answer_zero_for_an_unknown_id() -> void:
	var sim := line_sim()
	assert_bool(sim.barricades_on()).is_true()
	assert_int(sim.barricade_cost()).is_equal(40)
	assert_int(sim.barricade_cap()).is_equal(3)
	assert_int(sim.repair_cost_of(NOWHERE)).is_equal(0)
	assert_int(sim.remove_refund_of(NOWHERE)).is_equal(0)


# --- can_* = the action -----------------------------------------------------------------------------------

func test_every_can_matches_its_command_over_the_whole_map() -> void:
	var sim := fork_sim()
	sim.state.gold = 100  # two builds, then NOT_ENOUGH_GOLD; the cap is not reached
	var m := sim.config.map
	var seen := {}
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			var want := sim.can_build_barricade(c)
			assert_int(sim.build_barricade(c)).override_failure_message("cell %s" % c) \
				.is_equal(want)
			seen[want] = true
	for r: int in [R.OK, R.NOT_A_CHANNEL, R.IN_FLOOR, R.NOT_ENOUGH_GOLD]:
		assert_bool(seen.has(r)).override_failure_message("never saw %d" % r).is_true()
	var ids: Array = sim.state.barricades.map(func(b: SimBarricade) -> int: return b.id)
	sim.state.barricades[0].hp = 10.0
	sim.state.gold = 10
	for id: int in ids + [NOWHERE]:  # NOT_ENOUGH_GOLD, FULL_HP, NO_SUCH_BARRICADE
		var want := sim.can_repair_barricade(id)
		assert_int(sim.repair_barricade(id)).is_equal(want)
	sim.state.gold = 1000
	for id: int in ids + [NOWHERE]:
		var want := sim.can_repair_barricade(id)
		assert_int(sim.repair_barricade(id)).is_equal(want)
	for id: int in ids + [NOWHERE, ids[0]]:
		var want := sim.can_remove_barricade(id)
		assert_int(sim.remove_barricade(id)).is_equal(want)
	assert_int(sim.state.barricades.size()).is_equal(0)


func test_every_can_matches_its_command_at_night() -> void:
	var sim := directed(fork_sim())
	var b := put_barricade(sim, SHORT_MID)
	b.hp = 50.0
	assert_int(sim.call_wave()).is_equal(R.OK)
	for c: Vector2i in [LONG_MID, FLOOR_EDGE, SHORT_MID, Vector2i(2, 2)]:
		var want := sim.can_build_barricade(c)
		assert_int(sim.build_barricade(c)).is_equal(want)
	assert_int(sim.can_repair_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.repair_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.can_remove_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.remove_barricade(b.id)).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.state.barricades.size()).is_equal(1)
