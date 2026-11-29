class_name SimDriverTest
extends TowerTestBase
## LT-147 §2, §4 (docs/design/LT-147-tools-via-view-api.md): SimDriver's snapshot cache
## (stale after step(), an OK issue() and simulation_for_tests(); kept after a refused one),
## board_snapshot() (towers and scalars only) against snapshot() (full), debug_fake_ids(),
## start() equal to a hand-built Simulation + WaveDirector, and Simulation.light_covers
## forwarding LightRules.covers. The G16/G17 guard cases live in architecture_guard_test.gd.

const R := SimCommand.CommandResult
const RIFLE := "rifleman"


func _driver() -> SimDriver:
	var sim := tsim()
	sim.state.gold = 100000
	return SimDriver.for_sim(sim)


# --- snapshot cache ----------------------------------------------------------------------

func test_snapshot_is_the_same_object_until_something_changes() -> void:
	var d := _driver()
	var a := d.snapshot()
	assert_object(d.snapshot()).is_same(a)


func test_step_makes_the_snapshot_stale() -> void:
	var d := _driver()
	var a := d.snapshot()
	d.step()
	var b := d.snapshot()
	assert_object(b).is_not_same(a)
	assert_int(b.tick).is_equal(a.tick + 1)


func test_an_ok_command_makes_the_snapshot_stale() -> void:
	var d := _driver()
	var a := d.snapshot()
	assert_int(d.issue("build", [RIFLE, TOWER])).is_equal(R.OK)
	var b := d.snapshot()
	assert_object(b).is_not_same(a)
	assert_int(a.towers.size()).is_equal(0)
	assert_int(b.towers.size()).is_equal(1)


func test_a_refused_command_keeps_the_same_snapshot() -> void:
	var d := _driver()
	var a := d.snapshot()
	# (0, 0) is the spawn cell: not buildable.
	var r := d.issue("build", [RIFLE, Vector2i(0, 0)])
	assert_int(r).is_not_equal(R.OK)
	assert_object(d.snapshot()).is_same(a)


func test_simulation_for_tests_drops_the_cached_snapshot() -> void:
	var d := _driver()
	var a := d.snapshot()
	var sim := d.simulation_for_tests()
	assert_object(sim).is_not_null()
	assert_object(d.snapshot()).is_not_same(a)


# --- board_snapshot / snapshot -----------------------------------------------------------

func test_board_snapshot_has_no_enemies_and_a_following_snapshot_is_full() -> void:
	var d := _driver()
	var sim := d.simulation_for_tests()
	put(sim, "cultist", 3.0)
	put(sim, "cultist", 4.0)
	build(sim, RIFLE)
	var board := d.board_snapshot()
	assert_array(board.enemies).is_empty()
	assert_int(board.towers.size()).is_equal(1)
	var full := d.snapshot()
	assert_int(full.enemies.size()).is_equal(2)
	assert_int(full.towers.size()).is_equal(1)
	assert_int(full.tick).is_equal(board.tick)


# --- debug_fake_ids ----------------------------------------------------------------------

func test_debug_fake_ids_is_empty_without_reveal() -> void:
	var d := _driver()
	var sim := d.simulation_for_tests()
	put(sim, "cultist", 3.0, HUGE_HP, true)
	assert_bool(d.reveals_fakes()).is_false()
	assert_int(d.debug_fake_ids().size()).is_equal(0)


func test_debug_fake_ids_lists_fakes_including_one_that_died_this_tick() -> void:
	var sim := tsim()
	sim.debug_reveal_fakes = true
	var d := SimDriver.for_sim(sim)
	var real := put(sim, "cultist", 2.0)
	var live_fake := put(sim, "cultist", 3.0, HUGE_HP, true)
	var dead_fake := put(sim, "cultist", 4.0, HUGE_HP, true)
	sim.apply_damage(dead_fake.id, HUGE_HP * 2.0, "test")
	assert_bool(dead_fake.is_live()).is_false()
	assert_bool(d.reveals_fakes()).is_true()
	var ids := Array(d.debug_fake_ids())
	assert_array(ids).contains_exactly([live_fake.id, dead_fake.id])
	assert_array(ids).not_contains([real.id])
	# The snapshot lists live enemies only: the dead fake is in debug_fake_ids alone.
	var snap_ids := d.snapshot().enemies.map(func(r: EnemyRecord) -> int: return r.id)
	assert_array(snap_ids).not_contains([dead_fake.id])


# --- start ---------------------------------------------------------------------------------

func _digest(sim: Simulation) -> String:
	var parts: Array[String] = [SimNoTreeLoop.digest(sim)]
	for e in sim.state.enemies:
		parts.append("e%d:%s:%s:%d" % [e.id, e.def.id, e.hp, e.distance])
	for t in sim.state.towers:
		parts.append("t%d:%s:%d:%s" % [t.id, t.def.id, t.level, t.cell])
	return "\n".join(parts)


func test_start_equals_a_hand_built_simulation_with_a_wave_director() -> void:
	var cfg := real_config()
	var seed_value := 4242
	var by_hand := Simulation.new(cfg, seed_value)
	by_hand.set_spawner(WaveDirector.new(cfg.waves))
	var d := SimDriver.start(cfg, seed_value)
	assert_int(by_hand.issue("call_wave", [])).is_equal(R.OK)
	assert_int(d.issue("call_wave", [])).is_equal(R.OK)
	for i in 900:
		by_hand.step()
		d.step()
	var driven := d.simulation_for_tests()
	# The director really ran: enemies entered the sim, so a missing one would show here.
	assert_int(by_hand.state.next_id).is_greater(1)
	assert_str(_digest(driven)).is_equal(_digest(by_hand))


func test_start_sets_reveal_fakes_from_its_argument() -> void:
	var cfg := real_config()
	assert_bool(SimDriver.start(cfg, 1).reveals_fakes()).is_false()
	assert_bool(SimDriver.start(cfg, 1, true).reveals_fakes()).is_true()


# --- light_covers --------------------------------------------------------------------------

func test_simulation_light_covers_equals_light_rules_covers_on_the_config_grid() -> void:
	var sim := tsim()
	var grid := sim.config.map.grid
	var cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(7, 1), Vector2i(14, 1), Vector2i(3, 2)]
	var points: Array[Vector2] = [Vector2(0.5, 0.5), Vector2(7.5, 1.5), Vector2(10.5, 1.5),
		Vector2(10.51, 1.5), Vector2(4.5, 0.5), Vector2(14.5, 2.5), Vector2(-3.0, 9.0)]
	var covered := 0
	var d := SimDriver.for_sim(sim)
	for c in cells:
		for r: float in [0.0, 1.0, 3.0, 5.5]:
			for p in points:
				var want := LightRules.covers(grid, c, r, p)
				covered += int(want)
				assert_bool(sim.light_covers(c, r, p)).override_failure_message(
					"cell %s range %s point %s" % [c, r, p]).is_equal(want)
				assert_bool(d.light_covers(c, r, p)).is_equal(want)
	# Both outcomes occur, so a constant answer cannot pass.
	assert_int(covered).is_greater(0)
	assert_int(covered).is_less(cells.size() * 4 * points.size())
