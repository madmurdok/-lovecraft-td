class_name TownWalkTest
extends SimTestBase
## LT-244 (docs/design/LT-244-innsmouth-town.md §4.1, §8 behaviour 6): a land enemy spawned by a
## spawn event on a town map walks `walk_cells` street cells before it enters the board. Runs on
## the shipped map (res://data: a two-front hex map whose land entries are in text column 0).
## Expected tick counts come from SimTime (UNITS_PER_CELL, units_per_tick) and the shipped enemy
## speeds, never from the sim's own queue. No frames or timers: the sim is stepped by hand.
##
## Behaviours -> tests:
##   W1  test_a_spawn_event_enters_ceil_walk_units_over_units_per_tick_ticks_later
##   W2  test_a_walker_is_in_the_snapshot_only_and_blocks_the_end_of_the_wave
##   W3  test_walk_zero_enters_on_the_spawn_tick
##   W4  test_a_direct_spawn_enters_at_once_and_returns_an_id
##   W5  test_sea_flyers_flood_and_rift_spawns_do_not_walk
##   W6  test_the_same_seed_gives_the_same_events,
##       test_a_town_walk_changes_the_event_ticks_against_walk_zero
##   W7  test_fake_walkers_enter_late_and_dawn_drops_them_without_an_event,
##       test_debug_end_night_empties_the_town_queue
##   W8  test_the_walk_cap_is_the_town_width_and_longer_walks_are_config_errors
##   W9  test_pack_roll_happens_at_entry
## Controls: LT-244-S13-controls.md (scratchpad; the verify slice builds them).

const T := SimEvent.Type
const SEED := 11
const LAND := "land_1"
const SEA := "sea_1"


## res://data loaded fresh (a test may edit it), `walk` = waves.json town_walk_cells (-1 keeps
## the shipped default: absent).
func _cfg(walk := -1) -> GameConfig:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	r.config.waves.town_walk_cells = walk
	return r.config


func _walk_ticks(cfg: GameConfig, def_id: String, cells: int) -> int:
	var units := SimTime.units_per_tick(cfg.enemies[def_id].speed)
	var walk := cells * SimTime.UNITS_PER_CELL
	return ceili(float(walk) / float(units))


func _spawned(events: Array[SimEvent]) -> Array[SimEvent]:
	return of_type(events, T.SPAWNED)


## The tick `id` enters with the walk off (the spawn event's own tick).
func _first_entry(id: String) -> int:
	var sim := _sim(_cfg(0), [[10, id]])
	for i in 20:
		sim.step()
		var ev := _spawned(sim.drain_events())
		if not ev.is_empty():
			return ev[0].tick
	fail("never entered with walk 0")
	return -1


func _sim(cfg: GameConfig, entries: Array, run_seed := SEED) -> Simulation:
	var sim := Simulation.new(cfg, run_seed)
	sim.set_spawner(ScriptedSpawner.new(entries))
	return sim


func test_the_shipped_map_has_a_town_and_land_1_is_a_town_route() -> void:
	var cfg := _cfg()
	assert_bool(TownRules.fits(cfg.map)).is_true()
	assert_bool(TownRules.is_town_route(cfg.map, LAND)).is_true()
	assert_bool(TownRules.is_town_route(cfg.map, SEA)).is_false()
	assert_int(TownRules.walk_cells(cfg)).is_equal(TownRules.DEPTH)


# --- W1: the walk delays the entry by exactly ceil(walk_units / units_per_tick) ----------------

func test_a_spawn_event_enters_ceil_walk_units_over_units_per_tick_ticks_later() -> void:
	var cfg := _cfg()
	# cultist 1.0, deep_one 1.6 (a pack leader), bad rounding cases need two different speeds
	for id: String in ["cultist", "deep_one", "shoggoth"]:
		for cells: int in [1, 3]:
			var c := _cfg(cells)
			var sim := _sim(c, [[10, id]])
			var want := _first_entry(id) + _walk_ticks(c, id, cells)
			var first_tick := -1
			for i in want + 3:
				sim.step()
				var ev := _spawned(sim.drain_events())
				if first_tick < 0 and not ev.is_empty():
					first_tick = ev[0].tick
					assert_str(String(ev[0].data["def"])).is_equal(id)
					assert_int(sim.state.enemies.size()).is_greater_equal(1)
					assert_str(sim.state.enemies[0].route_id).is_equal(LAND)
					assert_int(sim.state.enemies[0].spawn_tick).is_equal(first_tick)
			assert_int(first_tick).override_failure_message(
				"%s walk %d: entered at %d, want %d" % [id, cells, first_tick, want]).is_equal(want)
	assert_int(_walk_ticks(cfg, "cultist", 3)).is_equal(90)  # 1 cell/s = 1000 units/tick


# --- W2: queued walker state ---------------------------------------------------------------------

func test_a_walker_is_in_the_snapshot_only_and_blocks_the_end_of_the_wave() -> void:
	var cfg := _cfg()
	var sim := _sim(cfg, [[5, "cultist"]])
	for i in 6:
		sim.step()
	sim.drain_events()
	assert_int(sim.state.tick).is_greater_equal(5)
	assert_int(sim.state.enemies.size()).override_failure_message("a walker is not an enemy") \
		.is_equal(0)
	assert_bool(sim.has_queued_real_members()).is_true()
	var snap := sim.snapshot()
	assert_int(snap.enemies.size()).is_equal(0)
	assert_int(snap.town_walkers.size()).is_equal(1)
	var w := snap.town_walkers[0]
	assert_str(w.def.id).is_equal("cultist")
	assert_str(w.route_id).is_equal(LAND)
	assert_int(w.due_tick - w.start_tick).is_equal(_walk_ticks(cfg, "cultist", 3))
	assert_int(w.points.size()).is_equal(TownRules.DEPTH + 1)
	# the street ends on the entry's centre
	var entry := cfg.map.entries[cfg.map.route_ids.find(LAND)]
	assert_vector(w.points[w.points.size() - 1]).is_equal(cfg.map.grid.centre(entry))
	assert_vector(w.position(w.due_tick, 0.0)).is_equal(w.points[w.points.size() - 1])
	# no damage: an applied hit finds no enemy; nothing is hurt and the queue is untouched
	assert_int(sim.state.enemies.size()).is_equal(0)
	# it enters, and the snapshot hands over
	run_to(sim, w.due_tick)
	var after := sim.snapshot()
	assert_int(after.town_walkers.size()).is_equal(0)
	assert_int(after.enemies.size()).is_equal(1)
	assert_bool(sim.has_queued_real_members()).is_false()


# --- W3: walk 0 restores today's tick ----------------------------------------------------------------

func test_walk_zero_enters_on_the_spawn_tick() -> void:
	var cfg := _cfg(0)
	assert_int(TownRules.walk_cells(cfg)).is_equal(0)
	var sim := _sim(cfg, [[10, "cultist"], [20, "deep_one"]])
	var seen: Array[int] = []
	for i in 25:
		sim.step()
		for e in _spawned(sim.drain_events()):
			seen.append(e.tick)
	# the cultist on tick 10 and the deep_one (and its pack, spaced later) from tick 20
	assert_int(seen[0]).is_equal(10)
	assert_int(seen[1]).is_equal(20)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)


# --- W4: a direct spawn_enemy never walks -------------------------------------------------------------

func test_a_direct_spawn_enters_at_once_and_returns_an_id() -> void:
	var sim := Simulation.new(_cfg(), SEED)
	var id := sim.spawn_enemy("cultist")
	assert_int(id).is_greater(0)
	assert_int(sim.state.enemies.size()).is_equal(1)
	assert_int(sim.state.enemies[0].id).is_equal(id)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)
	var fake := sim.spawn_enemy("cultist", true)
	assert_int(fake).is_greater(id)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)
	# an explicit town route does not walk either
	var routed := sim.spawn_enemy("cultist", false, LAND)
	assert_int(routed).is_greater(0)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)
	# the spawn event path (walk = true) queues and returns 0
	assert_int(sim.spawn_enemy("cultist", false, LAND, true)).is_equal(0)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(1)


# --- W5: what does not walk -----------------------------------------------------------------------------

func test_sea_flyers_flood_and_rift_spawns_do_not_walk() -> void:
	var cfg := _cfg()
	var sim := Simulation.new(cfg, SEED)
	# a sea route (an event spawn, walk = true)
	assert_int(sim.spawn_enemy("cultist", false, SEA, true)).is_greater(0)
	# a flyer on the default (land) route
	assert_int(sim.spawn_enemy("night_gaunt", false, "", true)).is_greater(0)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)
	assert_int(sim.state.enemies.size()).is_equal(2)
	# flood and rift spawns enter through spawn_on_cells, never the town queue
	var spawn: SpawnSystem = sim._spawn
	assert_int(spawn.spawn_on_cells("deep_one", [])).is_greater(0)
	assert_int(spawn.spawn_on_cells("deep_one", [], RiftRules.ROUTE_ID)).is_greater(0)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)
	assert_int(sim.state.enemies.size()).is_equal(4)
	# a one-front map (no town): the walk is 0 whatever waves.json says
	var one := make_config(line_map(6))
	one.waves.town_walk_cells = 3
	assert_int(TownRules.walk_cells(one)).is_equal(0)
	var sim1 := Simulation.new(one, SEED)
	assert_int(sim1.spawn_enemy("cultist", false, "", true)).is_greater(0)
	assert_int(sim1.snapshot().town_walkers.size()).is_equal(0)


# --- W6: determinism ---------------------------------------------------------------------------------------

func _stream(cfg: GameConfig, run_seed: int) -> Array:
	var sim := _sim(cfg, [[3, "deep_one"], [4, "cultist"], [30, "deep_one"], [60, "shoggoth"]],
		run_seed)
	var out: Array = []
	for i in 400:
		sim.step()
		for e in sim.drain_events():
			out.append([e.tick, int(e.type), e.id, str(e.data)])
	return out


func test_the_same_seed_gives_the_same_events() -> void:
	var a := _stream(_cfg(), 9)
	var b := _stream(_cfg(), 9)
	assert_int(a.size()).is_greater(4)
	assert_array(b).is_equal(a)


func test_a_town_walk_changes_the_event_ticks_against_walk_zero() -> void:
	var walk := _stream(_cfg(), 9)
	var plain := _stream(_cfg(0), 9)
	assert_bool(walk != plain).override_failure_message("the walk changed nothing").is_true()


# --- W7: fakes and the end of the night --------------------------------------------------------------------

func test_fake_walkers_enter_late_and_dawn_drops_them_without_an_event() -> void:
	var cfg := _cfg()
	var sim := Simulation.new(cfg, SEED)
	assert_int(sim.spawn_enemy("cultist", true, LAND, true)).is_equal(0)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(1)
	assert_bool(sim.has_queued_real_members()).override_failure_message(
		"a fake never blocks the wave").is_false()
	sim.drain_events()
	run(sim, _walk_ticks(cfg, "cultist", 3) + 2)
	assert_int(sim.state.enemies.size()).is_equal(1)
	assert_bool(sim.state.enemies[0].is_fake).is_true()
	# a second fake dropped by dissolve_fakes before it enters: no SPAWNED, no queue left
	var sim2 := Simulation.new(cfg, SEED)
	sim2.spawn_enemy("cultist", true, LAND, true)
	sim2._spawn.dissolve_fakes("dawn")
	assert_int(sim2.snapshot().town_walkers.size()).is_equal(0)
	assert_int(_spawned(run(sim2, 120)).size()).is_equal(0)


func test_debug_end_night_empties_the_town_queue() -> void:
	var cfg := _cfg()
	var sim := Simulation.new(cfg, SEED)
	sim.spawn_enemy("cultist", false, LAND, true)
	sim.spawn_enemy("cultist", true, LAND, true)
	assert_int(sim.snapshot().town_walkers.size()).is_equal(2)
	sim._spawn.clear_pack_queue()
	assert_int(sim.snapshot().town_walkers.size()).is_equal(0)
	assert_bool(sim.has_queued_real_members()).is_false()


# --- W8: the cap ---------------------------------------------------------------------------------------------

func test_the_walk_cap_is_the_town_width_and_longer_walks_are_config_errors() -> void:
	assert_int(WavesConfig.TOWN_WALK_MAX).is_equal(TownRules.DEPTH + TownRules.HEATH)
	for n in range(0, WavesConfig.TOWN_WALK_MAX + 1):
		var r := load_edited(func(dir: String) -> void:
			edit(dir, "waves.json", func(root: Dictionary) -> void: root["town_walk_cells"] = n))
		assert_bool(r.ok).override_failure_message("walk %d: %s" % [n, "\n".join(r.errors)]) \
			.is_true()
		assert_int(r.config.waves.town_walk_cells).is_equal(n)
	for bad: Variant in [WavesConfig.TOWN_WALK_MAX + 1, -1, 1.5, "3"]:
		var r := load_edited(func(dir: String) -> void:
			edit(dir, "waves.json", func(root: Dictionary) -> void:
				root["town_walk_cells"] = bad))
		assert_bool(r.ok).override_failure_message("town_walk_cells %s accepted" % str(bad)) \
			.is_false()
		assert_bool("\n".join(r.errors).contains("town_walk_cells")).is_true()
	var plain := load_edited(func(_dir: String) -> void: pass)
	assert_int(plain.config.waves.town_walk_cells).override_failure_message("absent = -1") \
		.is_equal(-1)


# --- W9: the pack roll happens at entry ---------------------------------------------------------------------------

func test_pack_roll_happens_at_entry() -> void:
	var cfg := _cfg()
	var sim := _sim(cfg, [[2, "deep_one"]])
	var pack: Dictionary = cfg.enemies["deep_one"].traits["pack"]
	var enter := 2 + _walk_ticks(cfg, "deep_one", 3)
	run_to(sim, enter - 1)
	assert_int(sim.state.enemies.size()).is_equal(0)
	assert_bool(sim.has_queued_real_members()).is_true()
	run_to(sim, enter + 1)
	assert_int(sim.state.enemies.size()).is_equal(1)  # the leader; members come spacing later
	assert_bool(sim.has_queued_real_members()).is_true()  # the rest of the pack is queued
	run(sim, pack_span_ticks(cfg, "deep_one") + 2)
	var n := 0
	for e in sim.state.enemies:
		if e.pack_of == sim.state.enemies[0].id:
			n += 1
	assert_int(n).is_between(int(pack["min"]), int(pack["max"]))
