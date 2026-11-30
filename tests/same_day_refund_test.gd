class_name SameDayRefundTest
extends WaveTestBase
## LT-169: a tower built this day sells for same_day_refund_ratio of everything spent on it
## (build + same-day upgrades); once it has survived a night (the real dawn path: a cleared
## wave -> Simulation.on_dawn -> end_same_day_refunds) everything refunds at
## sell_refund_ratio. Driven through the real commands and the wave director, never by
## setting built_today by hand.

const OTHER := Vector2i(6, 1)


func _sim() -> Simulation:
	var sim := wsim([[group("cultist", 1)], [group("cultist", 1)], [group("cultist", 1)]])
	sim.state.gold = 10000
	return sim


## Steps (killing every real enemy) until the next WAVE_CLEARED, i.e. through one night.
func _through_night(sim: Simulation) -> void:
	var cleared := false
	for i in 6000:
		sim.step()
		if not of_type(sim.drain_events(), SimEvent.Type.WAVE_CLEARED).is_empty():
			cleared = true
			break
		if sim.state.outcome != SimEnums.Outcome.NONE:
			break
		kill_real(sim)
	assert_bool(cleared).override_failure_message("wave never cleared").is_true()
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)


func _upgrade(sim: Simulation, t: SimTower) -> void:
	var before := t.spent
	assert_int(sim.upgrade_tower(t.id, "")).is_equal(R.OK)
	assert_int(t.spent).is_greater(before)


func _sell(sim: Simulation, t: SimTower) -> int:
	var gold := sim.state.gold
	assert_int(sim.sell_tower(t.id)).is_equal(R.OK)
	return sim.state.gold - gold


func test_build_then_sell_same_day_refunds_the_full_cost() -> void:
	var sim := _sim()
	var t := build(sim, "rifleman")
	assert_int(t.spent).is_greater(0)
	assert_int(_sell(sim, t)).is_equal(t.spent)


func test_same_day_upgrade_is_part_of_the_full_refund() -> void:
	var sim := _sim()
	var t := build(sim, "rifleman")
	var cost := t.spent
	_upgrade(sim, t)
	assert_int(t.spent).is_greater(cost)
	assert_int(_sell(sim, t)).is_equal(t.spent)


func test_after_one_night_the_sell_ratio_applies() -> void:
	var sim := _sim()
	var t := build(sim, "rifleman")
	var total := t.spent
	_through_night(sim)
	var expected := roundi(total * sim.config.economy.sell_refund_ratio)
	assert_int(expected).is_less(total)
	assert_int(sim.sell_refund(t)).is_equal(expected)
	assert_int(_sell(sim, t)).is_equal(expected)


func test_upgrade_bought_today_on_a_surviving_tower_refunds_at_the_sell_ratio() -> void:
	var sim := _sim()
	var t := build(sim, "rifleman")
	_through_night(sim)
	_upgrade(sim, t)
	var expected := roundi(t.spent * sim.config.economy.sell_refund_ratio)
	assert_int(expected).is_less(t.spent)
	assert_int(_sell(sim, t)).is_equal(expected)


func test_a_tower_placed_on_a_later_day_refunds_in_full_again() -> void:
	var sim := _sim()
	var old := build(sim, "rifleman")
	_through_night(sim)
	var young := build(sim, "rifleman", OTHER)
	assert_bool(young.built_today).is_true()
	assert_int(sim.sell_refund(old)).is_equal(roundi(old.spent * sim.config.economy.sell_refund_ratio))
	assert_int(sim.sell_refund(young)).is_equal(young.spent)
	assert_int(_sell(sim, young)).is_equal(young.spent)
	assert_int(_sell(sim, old)).is_less(old.spent)


func test_same_day_ratio_is_data_not_a_literal() -> void:
	var sim := _sim()
	sim.config.economy.same_day_refund_ratio = 0.5
	var t := build(sim, "rifleman")
	_upgrade(sim, t)
	assert_int(_sell(sim, t)).is_equal(roundi(t.spent * 0.5))
