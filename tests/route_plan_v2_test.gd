class_name RoutePlanV2Test
extends SimTestBase
## LT-173 (docs/design/LT-172-field-routes.md §6, behaviours 8-14): field routes inside a run.
## Written from the note, not from the code. Fixture: a v2 square map with two entries whose
## routes share the last three cells; entry_2 has two equal branches (tie).
##
##   S###L     entry_1 = text (0,0) (grid index 0), entry_2 = text (0,2) (index 10), L (4,0).
##   #.#..     entry_1: the top row, 4 steps.
##   S##..     entry_2: 6 steps either way; SquareGrid lists RIGHT before UP, so the tie rule
##             takes (1,2) -> (2,2) -> (2,1) -> (2,0) -> (3,0) -> L (checked in a test below).
## waves.json: wave 1 group 0 walks entry_2, group 1 has no route (default entry_1); every group
## of wave 2 walks entry_2.
##
## Behaviour -> tests:
##   8  test_v2_plan_holds_field_cells_after_build_start,
##      test_v2_route_now_changes_only_at_wave_start, test_v2_walkers_follow_their_planned_cells
##   9  test_v2_one_route_planned_per_build_start_before_build_started
##   10 test_golden_config_run_emits_no_route_planned
##   11 test_planned_routes_are_used_ids_in_route_ids_order_as_copies,
##      test_planned_routes_name_only_the_ids_the_wave_uses,
##      test_planned_route_cells_are_the_flattened_planned_routes
##   12 test_v2_run_leaves_the_route_stream_undrawn
##   13 test_bare_spawn_system_on_v2_walks_the_field_route
##   14 golden_replay_test, golden_trace_test (run, not edited)
## Controls: scratchpad LT-173/controls.md (C5, C6, C7, C9 fail here).

const T := SimEvent.Type
const U := SimTime.UNITS_PER_CELL
const SEED := 11
const E1 := "entry_1"
const E2 := "entry_2"
const ROWS := [
	"S###L",
	"#.#..",
	"S##..",
]
const E1_CELLS: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0),
	Vector2i(3, 0), Vector2i(4, 0)]
const E2_CELLS: Array[Vector2i] = [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2),
	Vector2i(2, 1), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]
## The other equal branch of entry_2 (UP first), which the tie rule must not take.
const E2_OTHER: Array[Vector2i] = [Vector2i(0, 2), Vector2i(0, 1), Vector2i(0, 0),
	Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(4, 0)]


func _cfg() -> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void:
			root.merge({"version": 2, "width": String(ROWS[0]).length(), "height": ROWS.size(),
				"rows": ROWS}, true))
		edit(dir, ECON, func(root: Dictionary) -> void: root["lighthouse"]["hp"] = 100000)
		dark_beam(dir)
		edit(dir, ENEMIES, func(root: Dictionary) -> void:
			for id: String in ["cultist", "deep_one"]:
				root["enemies"][id]["speed"] = 0.05)
		edit(dir, "waves.json", func(d: Dictionary) -> void:
			d["waves"][0]["groups"][0]["route"] = E2
			for g: Dictionary in d["waves"][1]["groups"]:
				g["route"] = E2))
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


func _sim(cfg: GameConfig) -> Simulation:
	var sim := Simulation.new(cfg, SEED)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	return sim


## Clears wave 1 with the debug command and steps into the next build phase.
func _to_second_build(sim: Simulation) -> Array[SimEvent]:
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	sim.drain_events()
	assert_int(sim.debug_end_night()).is_equal(SimCommand.CommandResult.OK)
	var ev := run(sim, 3)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	return ev


## `route` walks `cells`: each cell centre at k whole steps, the length (n - 1) steps.
func _assert_walks(grid: GridTopology, route: SimRoute, cells: Array[Vector2i]) -> void:
	assert_int(route.length).is_equal((cells.size() - 1) * U)
	for k in cells.size():
		assert_that(route.position_at(k * U)).override_failure_message("step %d" % k) \
			.is_equal(grid.centre(cells[k]))


# --- the fixture -----------------------------------------------------------------------------

func test_fixture_routes_are_the_tie_rule_walks() -> void:
	var m := _cfg().map
	assert_int(m.version).is_equal(2)
	assert_array(Array(m.route_ids)).is_equal([E1, E2])
	assert_array(m.entries).is_equal([E1_CELLS[0], E2_CELLS[0]])
	var order := m.grid.neighbours(E2_CELLS[0])
	assert_bool(order.find(E2_CELLS[1]) < order.find(E2_OTHER[1])).is_true()
	assert_int(E2_CELLS.size()).is_equal(E2_OTHER.size())
	var p := m.route_provider()
	assert_array(p.cells(E1, PackedInt64Array())).is_equal(E1_CELLS)
	assert_array(p.cells(E2, PackedInt64Array())).is_equal(E2_CELLS)
	# the generator's field on the same rows walks the same cells
	var g := GenMap.from_rows("square", ROWS)
	var f := RouteField.build(g)
	assert_array(f.route(g.entries[0])).is_equal(E1_CELLS)
	assert_array(f.route(g.entries[1])).is_equal(E2_CELLS)


# --- 8: plan at dawn, freeze at wave start ---------------------------------------------------

func test_v2_plan_holds_field_cells_after_build_start() -> void:
	var sim := _sim(_cfg())
	var next := sim.state.route_next
	assert_int(next.wave).is_equal(1)
	assert_array(next.cells[E1]).is_equal(E1_CELLS)
	assert_array(next.cells[E2]).is_equal(E2_CELLS)
	assert_array(Array(next.group_routes).slice(0, 2)).is_equal([E2, E1])
	# the default plan (wave 0) is field cells too
	assert_array(sim.state.route_now.cells[E1]).is_equal(E1_CELLS)


func test_v2_route_now_changes_only_at_wave_start() -> void:
	var sim := _sim(_cfg())
	var before := sim.state.route_now
	assert_int(before.wave).is_equal(0)
	assert_bool(before == sim.state.route_next).is_false()
	run(sim, 10)
	assert_bool(sim.state.route_now == before).is_true()  # building: not yet
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	assert_bool(sim.state.route_now == sim.state.route_next).is_true()
	assert_int(sim.state.route_now.wave).is_equal(1)
	var frozen := sim.state.route_now
	run(sim, 2 * SimTime.TICK_RATE)
	assert_bool(sim.state.route_now == frozen).is_true()
	assert_int(sim.debug_end_night()).is_equal(SimCommand.CommandResult.OK)
	run(sim, 3)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.state.route_next.wave).is_equal(2)
	assert_bool(sim.state.route_now == frozen).is_true()  # the next plan waits for wave 2


func test_v2_walkers_follow_their_planned_cells() -> void:
	var sim := _sim(_cfg())
	var grid := sim.config.map.grid
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	run(sim, 14 * SimTime.TICK_RATE)  # group 1 starts after its 12 s delay
	var seen := {}
	for e in sim.state.enemies:
		seen[e.route_id] = true
		var want: Array[Vector2i] = []
		want.assign(sim.state.route_now.cells[e.route_id])
		_assert_walks(grid, e.route, want)
	assert_array(seen.keys()).contains_exactly_in_any_order([E1, E2])
	_assert_walks(grid, sim.enemy_by_id(sim.spawn_enemy("cultist", false, E2)).route, E2_CELLS)
	_assert_walks(grid, sim.enemy_by_id(sim.spawn_enemy("cultist")).route, E1_CELLS)


# --- 9: ROUTE_PLANNED on v2 ------------------------------------------------------------------

func _assert_planned_before_build(ev: Array[SimEvent], wave: int, routes: Array) -> void:
	var planned := of_type(ev, T.ROUTE_PLANNED)
	var built := of_type(ev, T.BUILD_STARTED)
	assert_int(planned.size()).is_equal(1)
	assert_int(built.size()).is_equal(1)
	var p := planned[0]
	assert_int(p.id).is_equal(0)
	assert_int(p.tick).is_equal(built[0].tick)
	assert_int(ev.find(p)).is_less(ev.find(built[0]))
	assert_array(p.data.keys()).contains_exactly_in_any_order(["wave", "routes"])
	assert_int(int(p.data["wave"])).is_equal(wave)
	assert_int(int(built[0].data["next_wave"])).is_equal(wave)
	assert_array(Array(p.data["routes"])).is_equal(routes)


func test_v2_one_route_planned_per_build_start_before_build_started() -> void:
	var sim := _sim(_cfg())
	var ev := sim.drain_events()
	_assert_planned_before_build(ev, 1, [E1, E2])
	assert_int(of_type(ev, T.ROUTE_PLANNED)[0].tick).is_equal(0)
	var ids: Array = []
	for r in sim.planned_routes():
		ids.append(r["id"])
	assert_array(ids).is_equal([E1, E2])
	var second := _to_second_build(sim)
	_assert_planned_before_build(second, 2, [E2])
	assert_int(of_type(second, T.ROUTE_PLANNED)[0].tick).is_greater(0)
	run(sim, 10)
	assert_array(of_type(sim.drain_events(), T.ROUTE_PLANNED)).is_empty()


# --- 10: nothing new on v1 -------------------------------------------------------------------

func test_golden_config_run_emits_no_route_planned() -> void:
	var cfg := GoldenRuns.golden_config()
	assert_int(cfg.map.version).is_equal(1)
	var count := {"planned": 0, "built": 0}
	SimNoTreeLoop.play(cfg, GoldenRuns.NO_TREE_SEED, func(_s: Simulation, ev: Array[SimEvent]) -> void:
		count["planned"] += of_type(ev, T.ROUTE_PLANNED).size()
		count["built"] += of_type(ev, T.BUILD_STARTED).size())
	assert_int(count["built"]).is_greater(1)
	assert_int(count["planned"]).is_equal(0)


# --- 11: planned_routes / planned_route_cells ------------------------------------------------

func test_planned_routes_are_used_ids_in_route_ids_order_as_copies() -> void:
	var sim := _sim(_cfg())
	assert_array(Array(sim.state.route_next.group_routes).slice(0, 2)).is_equal([E2, E1])
	var got := sim.planned_routes()
	assert_int(got.size()).is_equal(2)
	assert_str(got[0]["id"]).is_equal(E1)
	assert_array(got[0]["cells"]).is_equal(E1_CELLS)
	assert_str(got[1]["id"]).is_equal(E2)
	assert_array(got[1]["cells"]).is_equal(E2_CELLS)
	for r in got:
		var cells: Array = r["cells"]
		cells.clear()
		cells.append(Vector2i(9, 9))
	got.clear()
	assert_array(sim.state.route_next.cells[E1]).is_equal(E1_CELLS)
	assert_array(sim.state.route_next.cells[E2]).is_equal(E2_CELLS)
	assert_array(sim.planned_routes()[0]["cells"]).is_equal(E1_CELLS)


func test_planned_routes_name_only_the_ids_the_wave_uses() -> void:
	var sim := _sim(_cfg())
	_to_second_build(sim)
	var got := sim.planned_routes()
	assert_int(got.size()).is_equal(1)
	assert_str(got[0]["id"]).is_equal(E2)
	assert_array(got[0]["cells"]).is_equal(E2_CELLS)
	assert_array(sim.planned_route_cells()).is_equal(E2_CELLS)


func test_planned_route_cells_are_the_flattened_planned_routes() -> void:
	var sim := _sim(_cfg())
	var want: Array[Vector2i] = []
	var total := 0
	for r in sim.planned_routes():
		for c: Vector2i in r["cells"]:
			total += 1
			if not want.has(c):
				want.append(c)
	assert_int(want.size()).is_less(total)  # the routes share cells: de-duplication matters
	assert_array(sim.planned_route_cells()).is_equal(want)


# --- 12: no RNG draw -------------------------------------------------------------------------

func test_v2_run_leaves_the_route_stream_undrawn() -> void:
	var sim := _sim(_cfg())
	sim.call_wave()
	run(sim, 14 * SimTime.TICK_RATE)
	sim.debug_end_night()
	run(sim, 3)
	sim.call_wave()
	run(sim, 5 * SimTime.TICK_RATE)
	assert_int(sim.state.wave_index).is_equal(2)
	assert_int(sim.state.enemies.size()).is_greater(0)
	var g := sim.rng(SimRng.Stream.ROUTE)
	var fresh := RandomNumberGenerator.new()
	fresh.seed = g.seed
	assert_int(g.state).is_equal(fresh.state)


# --- 13: SpawnSystem without the facade -------------------------------------------------------

func test_bare_spawn_system_on_v2_walks_the_field_route() -> void:
	var cfg := _cfg()
	var ctx := SimContext.new(cfg, SEED)
	ctx.state.map = cfg.map
	ctx.state.lighthouse_hp = cfg.economy.lighthouse_hp
	var spawn := SpawnSystem.new(ctx)
	spawn.set_trait_host(TraitHost.new(ctx, spawn.queue_pack_member))
	assert_object(ctx.state.route_now).is_null()
	assert_dict(cfg.map.routes).is_empty()
	var by_id := {}
	var default_id := spawn.spawn_enemy("cultist")
	var e2_id := spawn.spawn_enemy("cultist", false, E2)
	for e in ctx.state.enemies:
		by_id[e.id] = e
	var on_default: SimEnemy = by_id[default_id]
	var on_e2: SimEnemy = by_id[e2_id]
	assert_str(on_default.route_id).is_equal(E1)
	_assert_walks(cfg.map.grid, on_default.route, E1_CELLS)
	assert_str(on_e2.route_id).is_equal(E2)
	_assert_walks(cfg.map.grid, on_e2.route, E2_CELLS)
