class_name BarricadeBreachTest
extends BarricadeTestBase
## LT-178: walkers stop at a barricade and breach it (docs/design/LT-176-barricades.md §3 stop
## and breach damage; LT-18 §13 Q4 held enemies, Q8 fakes; behaviours LT-176/S2 14, 16, 17).
## LINE map, no WaveDirector (phase NONE). A barricade on (x, 0) stops a walker at
## x cells - half a cell. Expected values come from the spec, not from the code.
##
## Behaviour -> tests:
##   14 stop, never pass, behind ignored, nearest wins   test_a_walker_stops_*, test_a_barricade_behind_*,
##                                                       test_the_nearest_barricade_ahead_*
##   16 breach dps x DT per tick, break, walk on         test_breach_*, test_at_zero_hp_*
##   17 fakes, flyers, held enemies                      test_a_fake_*, test_a_flyer_*, test_a_held_*

const AT := Vector2i(5, 0)
const DT := 1.0 / 30.0


func _stop(x: int) -> int:
	@warning_ignore("integer_division")
	return x * U - U / 2


# --- 14: stop --------------------------------------------------------------------------------------

func test_a_walker_stops_half_a_cell_before_and_never_passes() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	b.hp = 1.0e9  # a long stand
	var e := walker(sim, "cultist", 0)
	assert_int(stop_of(e.route, AT)).is_equal(_stop(5))
	for i in 300:
		sim.step()
		assert_int(e.distance).override_failure_message("tick %d" % sim.state.tick) \
			.is_less_equal(_stop(5))
	assert_int(e.distance).is_equal(_stop(5))
	assert_bool(e.is_live()).is_true()
	# removed: it walks on
	assert_int(sim.remove_barricade(b.id)).is_equal(R.OK)
	run(sim, 1)
	assert_int(e.distance).is_equal(_stop(5) + 1000)


func test_a_fast_walker_is_clamped_to_the_stop() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	b.hp = 1.0e9
	var e := walker(sim, "cultist", _stop(5) - 10, 5000)
	run(sim, 1)
	assert_int(e.distance).is_equal(_stop(5))


func test_a_barricade_behind_the_walker_is_ignored() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var e := walker(sim, "cultist", _stop(5) + 1)
	run(sim, 10)
	assert_int(e.distance).is_equal(_stop(5) + 1 + 10 * 1000)
	assert_float(b.hp).is_equal(100.0)


func test_the_nearest_barricade_ahead_wins() -> void:
	var sim := line_sim()
	var near := put_barricade(sim, Vector2i(7, 0))  # built first: id order is not distance order
	var far := put_barricade(sim, Vector2i(3, 0))
	near.hp = 1.0e9
	far.hp = 1.0e9
	var a := walker(sim, "cultist", 0)
	var b := walker(sim, "cultist", _stop(3) + 1)  # already past (3, 0)
	run(sim, 400)
	assert_int(a.distance).is_equal(_stop(3))
	assert_int(b.distance).is_equal(_stop(7))


# --- 16: breach ---------------------------------------------------------------------------------------

func test_breach_lowers_hp_by_breach_dps_times_dt_per_tick() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	walker(sim, "cultist", _stop(5))  # leak 1 x default 1.0
	run(sim, 30)
	assert_float(b.hp).is_equal_approx(100.0 - 30 * 1.0 * DT, 1e-6)
	walker(sim, "hybrid", _stop(5))  # leak 1 x 2.0
	run(sim, 15)
	assert_float(b.hp).is_equal_approx(99.0 - 15 * (1.0 + 2.0) * DT, 1e-6)


func test_breach_of_a_shoggoth_is_leak_times_its_factor() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	walker(sim, "shoggoth", _stop(5), 500)
	run(sim, 30)
	assert_float(b.hp).is_equal_approx(100.0 - 30 * 20.0 * DT, 1e-6)  # leak 5 x 4


func test_breach_default_applies_to_an_unlisted_enemy() -> void:
	var sim := line_sim(fix({"breach": {"default": 3.0}}))
	var b := put_barricade(sim, AT)
	walker(sim, "shoggoth", _stop(5), 500)
	run(sim, 6)
	assert_float(b.hp).is_equal_approx(100.0 - 6 * 15.0 * DT, 1e-6)  # leak 5 x 3


func test_the_first_tick_at_the_stop_already_hits() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var e := walker(sim, "cultist", _stop(5) - 500)
	run(sim, 1)
	assert_int(e.distance).is_equal(_stop(5))
	assert_float(b.hp).is_equal_approx(100.0 - DT, 1e-6)


func test_at_zero_hp_the_barricade_breaks_and_later_enemies_walk_on_in_the_same_tick() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var first := walker(sim, "cultist", _stop(5))
	var second := walker(sim, "cultist", _stop(5))
	assert_bool(first.id < second.id).is_true()
	b.hp = 0.01  # less than one tick of one cultist
	sim.drain_events()
	var ev := run(sim, 1)
	var broken := of_type(ev, T.BARRICADE_BROKEN)
	assert_int(broken.size()).is_equal(1)
	assert_int(broken[0].id).is_equal(b.id)
	assert_dict(broken[0].data).is_equal({"cell": AT, "by": first.id})
	assert_int(sim.state.barricades.size()).is_equal(0)
	assert_bool(sim.state.barricade_at.has(AT)).is_false()
	assert_int(first.distance).is_equal(_stop(5))  # hit this tick, walks next tick
	assert_int(second.distance).is_equal(_stop(5) + 1000)  # no longer saw it
	run(sim, 1)
	assert_int(first.distance).is_equal(_stop(5) + 1000)
	assert_array(of_type(sim.drain_events(), T.BARRICADE_BROKEN)).is_empty()


func test_a_broken_barricade_frees_its_cell_and_place() -> void:
	var sim := line_sim(fix({"max_count": 1}))
	var b := put_barricade(sim, AT)
	walker(sim, "cultist", _stop(5))
	b.hp = 0.01
	run(sim, 1)
	assert_int(sim.barricade_cap()).is_equal(1)
	assert_int(sim.can_build_barricade(Vector2i(2, 0))).is_equal(R.OK)


# --- 17: fakes, flyers, held enemies -----------------------------------------------------------------

func test_a_fake_stops_but_deals_no_damage() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var f := walker(sim, "cultist", 0, 1000, true)
	assert_bool(f.is_fake).is_true()
	run(sim, 300)
	assert_int(f.distance).is_equal(_stop(5))
	assert_float(b.hp).is_equal(100.0)


func test_a_flyer_ignores_barricades() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var f := walker(sim, "night_gaunt", 0)
	run(sim, 200)
	assert_int(f.distance).is_equal(200 * 1000)
	assert_float(b.hp).is_equal(100.0)


func test_a_flyer_is_not_stopped_even_on_a_route_through_the_barricade() -> void:
	# §3: the stop is for ground walkers only (not e.def.flying), whatever the route
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var ground := walker(sim, "cultist", 0, 0)
	var f := walker(sim, "night_gaunt", _stop(5) - 100)
	f.route = ground.route
	assert_int(f.route.distance_of(AT)).is_equal(5 * U)
	run(sim, 10)
	assert_int(f.distance).is_equal(_stop(5) - 100 + 10 * 1000)
	assert_float(b.hp).is_equal(100.0)


func test_a_held_enemy_at_the_stop_deals_no_damage() -> void:
	var sim := line_sim()
	var b := put_barricade(sim, AT)
	var e := walker(sim, "cultist", _stop(5))
	var at := e.route.position_at(e.distance)
	var aid := sim.spawn_ally(0, "summoning_circle", at, 1.0e9, 0.0, 0.0, false, 0, 3.0, 0.4)
	assert_int(aid).is_greater(0)
	var a := sim.ally_by_id(aid)
	for i in 30:
		if a.held_id == e.id:
			break
		sim.step()
	assert_int(a.held_id).is_equal(e.id)
	var hp := b.hp
	run(sim, 60)
	assert_int(a.held_id).is_equal(e.id)
	assert_int(e.distance).is_equal(_stop(5))
	assert_float(b.hp).is_equal(hp)
