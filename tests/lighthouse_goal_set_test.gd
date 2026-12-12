class_name LighthouseGoalSetTest
extends SimTestBase
## LT-234 (docs/design/LT-210-spit-map.md §5.3): the 4-cell lighthouse as a goal SET. Written
## from the spec and the behaviour list, not from the code. Fixture tests/fixtures/maps/v3_diamond:
## L cells (28,7) (28,8) (29,8) (28,9); the land route ends on the west middle cell (28,8), the
## sea route on the east middle cell (29,8); lighthouse_centre() is the corner shared by those
## two cells.
##
## Behaviour -> tests:
##   1  test_over_cells_gives_every_goal_cost_zero, test_over_cells_costs_the_nearest_goal
##   2  test_route_stops_at_the_first_goal_it_reaches
##   3  test_next_hop_of_every_goal_is_itself
##   4  test_goals_off_grid_are_skipped_and_a_repeat_is_seeded_once
##   5  test_one_goal_over_cells_equals_over (square and hex)
##   6  test_route_ends_per_side_on_the_diamond, test_a_sim_run_arrives_per_side
##   12 test_light_is_measured_from_the_lighthouse_centre
##   16 BotRuns._is_centre: test_bot_centre_is_within_r_of_any_l_cell
##   17 golden_replay_test, golden_trace_test (run unchanged)

const FIXTURE := "res://tests/fixtures/maps/v3_diamond"
const U := SimTime.UNITS_PER_CELL
const BOT_PATH := "res://tools/bot_runs.gd"
## The spec's cells are text coordinates (as in the map file); the grid's own cells are axial.
const LAND_END_TEXT := Vector2i(28, 8)
const SEA_END_TEXT := Vector2i(29, 8)

var _bot_script: GDScript
var _bots: Array[Object] = []


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


# --- helpers ---------------------------------------------------------------------------------

func _walk_all(grid: GridTopology) -> PackedByteArray:
	var w := PackedByteArray()
	w.resize(grid.cell_count())
	w.fill(1)
	return w


func _cells(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in list:
		out.append(c)
	return out


## The v3_diamond map parsed straight from its files.
func _diamond() -> MapDef:
	var root: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("%s/map.json" % FIXTURE))
	var errors: Array[String] = []
	var def := MapDef.parse_root(root, errors)
	assert_array(errors).is_empty()
	return def


## A whole config: res://data with the diamond map and a one-wave waves.json, beam lit.
func _diamond_config() -> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		write_file(dir, "map.json", FileAccess.get_file_as_string("%s/map.json" % FIXTURE))
		write_file(dir, "waves.json", JSON.stringify({"build_phase_seconds": 1, "waves": [
			{"side": "land",
				"groups": [{"type": "cultist", "count": 1, "interval": 0.0, "delay": 0.0}]}]}))
		pin_apex(dir, 0.0))  # LT-243: the lit test below is the unsheared cone (apex at the centre)
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


# --- 1-5: WalkField over a goal set ----------------------------------------------------------

func test_over_cells_gives_every_goal_cost_zero() -> void:
	var m := _diamond()
	var f := WalkField.over_cells(m.grid, m.lighthouse_cells(), _walk_all(m.grid), U)
	assert_int(m.lighthouse_cells().size()).is_equal(4)
	for l in m.lighthouse_cells():
		assert_int(f.cost_at(l)).override_failure_message(str(l)).is_equal(0)
	# every non-goal neighbour of any goal costs one step, not the distance to the first goal
	for l in m.lighthouse_cells():
		for nb in m.grid.neighbours(l):
			if not m.lighthouse_cells().has(nb):
				assert_int(f.cost_at(nb)).override_failure_message(str(nb)).is_equal(U)


func test_over_cells_costs_the_nearest_goal() -> void:
	var g := HexGrid.new(9, 1)
	var goals := _cells([Vector2i(0, 0), Vector2i(8, 0)])
	var f := WalkField.over_cells(g, goals, _walk_all(g), U)
	for x in 9:
		assert_int(f.cost_at(Vector2i(x, 0))).override_failure_message(str(x)) \
			.is_equal(mini(x, 8 - x) * U)


func test_route_stops_at_the_first_goal_it_reaches() -> void:
	var g := HexGrid.new(9, 1)
	var goals := _cells([Vector2i(0, 0), Vector2i(8, 0)])
	var f := WalkField.over_cells(g, goals, _walk_all(g), U)
	assert_array(f.route(Vector2i(6, 0))).is_equal(_cells(
		[Vector2i(6, 0), Vector2i(7, 0), Vector2i(8, 0)]))
	assert_array(f.route(Vector2i(2, 0))).is_equal(_cells(
		[Vector2i(2, 0), Vector2i(1, 0), Vector2i(0, 0)]))
	# a goal's own route is itself
	assert_array(f.route(Vector2i(8, 0))).is_equal(_cells([Vector2i(8, 0)]))


func test_next_hop_of_every_goal_is_itself() -> void:
	var m := _diamond()
	var f := WalkField.over_cells(m.grid, m.lighthouse_cells(), _walk_all(m.grid), U)
	for l in m.lighthouse_cells():
		assert_that(f.next_hop(l)).override_failure_message(str(l)).is_equal(l)
		assert_array(f.route(l)).is_equal(_cells([l]))


func test_goals_off_grid_are_skipped_and_a_repeat_is_seeded_once() -> void:
	var g := HexGrid.new(5, 1)
	var walk := _walk_all(g)
	var mixed := WalkField.over_cells(g, _cells([Vector2i(-3, 0), Vector2i(4, 0),
		Vector2i(4, 0), Vector2i(99, 99)]), walk, U)
	var plain := WalkField.over(g, Vector2i(4, 0), walk, U)
	assert_array(Array(mixed.cost)).is_equal(Array(plain.cost))
	var none := WalkField.over_cells(g, _cells([Vector2i(-1, -1), Vector2i(5, 0)]), walk, U)
	for c in g.cells():
		assert_bool(none.reaches(c)).override_failure_message(str(c)).is_false()
	var empty := WalkField.over_cells(g, _cells([]), walk, U)
	for c in g.cells():
		assert_bool(empty.reaches(c)).is_false()


func test_one_goal_over_cells_equals_over() -> void:
	for grid: GridTopology in [HexGrid.new(7, 5), SquareGrid.new(6, 4)]:
		var walk := _walk_all(grid)
		walk[grid.index(Vector2i(2, 2))] = 0
		walk[grid.index(Vector2i(3, 1))] = 0
		var extra := PackedInt64Array()
		extra.resize(grid.cell_count())
		for c in grid.cells():  # every path across column 3 enters it, so the extra shows
			if c.x == 3:
				extra[grid.index(c)] = 3 * U
		for goal in [Vector2i(0, 0), Vector2i(4, 3)]:
			var a := WalkField.over(grid, goal, walk, U, extra)
			var plain := WalkField.over(grid, goal, walk, U)
			assert_array(Array(a.cost)).override_failure_message("extra unused %s" % goal) \
				.is_not_equal(Array(plain.cost))
			var b := WalkField.over_cells(grid, _cells([goal]), walk, U, extra)
			assert_array(Array(b.cost)).override_failure_message("%s" % goal) \
				.is_equal(Array(a.cost))
			for c in grid.cells():
				assert_array(b.route(c)).is_equal(a.route(c))


# --- 6: routes end per side on the diamond --------------------------------------------------

func test_route_ends_per_side_on_the_diamond() -> void:
	var m := _diamond()
	var p := m.route_provider()
	var land_end := m.grid.cell_of_text(LAND_END_TEXT.x, LAND_END_TEXT.y)
	var sea_end := m.grid.cell_of_text(SEA_END_TEXT.x, SEA_END_TEXT.y)
	var lands := 0
	var seas := 0
	for id in p.ids():
		var cells := p.cells(id, PackedInt64Array())
		assert_bool(cells.size() > 1).override_failure_message(id).is_true()
		if id.begins_with("land"):
			lands += 1
			assert_that(cells[-1]).override_failure_message(id).is_equal(land_end)
		else:
			seas += 1
			assert_that(cells[-1]).override_failure_message(id).is_equal(sea_end)
		# no walk enters the diamond beyond its one end cell
		for i in cells.size() - 1:
			assert_bool(m.lighthouse_cells().has(cells[i])).override_failure_message(
				"%s step %d" % [id, i]).is_false()
	assert_int(lands).is_greater(0)
	assert_int(seas).is_greater(0)


## A real sim run: a land and a sea enemy walk to the lighthouse and leak; the cell each stands
## on when it leaks (the end of its route, the leak is raised at distance == route.length)
## is the west middle cell for land and the east middle cell for sea.
func test_a_sim_run_arrives_per_side() -> void:
	var cfg := _diamond_config()
	var sim := Simulation.new(cfg, 11)
	var ids := cfg.map.route_ids
	var land := ""
	var sea := ""
	for id in ids:
		if land == "" and id.begins_with("land"):
			land = id
		if sea == "" and id.begins_with("sea"):
			sea = id
	assert_str(land).is_not_empty()
	assert_str(sea).is_not_empty()
	var arrived := {}
	var le := sim.enemy_by_id(sim.spawn_enemy("cultist", false, land))
	var se := sim.enemy_by_id(sim.spawn_enemy("cultist", false, sea))
	le.hp = 1.0e9
	se.hp = 1.0e9
	var guard := 0
	while not (le.leaked and se.leaked) and guard < 6000:
		sim.step()
		guard += 1
		for e: SimEnemy in [le, se]:
			if e.leaked and not arrived.has(e.id):
				arrived[e.id] = e.route.position_at(e.distance)
	assert_bool(le.leaked and se.leaked).override_failure_message(
		"both enemies leak (%d ticks)" % guard).is_true()
	assert_that(arrived[le.id]).is_equal(cfg.map.grid.centre(
		cfg.map.grid.cell_of_text(LAND_END_TEXT.x, LAND_END_TEXT.y)))
	assert_that(arrived[se.id]).is_equal(cfg.map.grid.centre(
		cfg.map.grid.cell_of_text(SEA_END_TEXT.x, SEA_END_TEXT.y)))


# --- 12: the sim's lit test measures from lighthouse_centre() -------------------------------

func test_light_is_measured_from_the_lighthouse_centre() -> void:
	lit_beam = true
	var sim := Simulation.new(_diamond_config(), 11)
	sim.config.economy.beam.turn_t = 0.0
	var lh := sim.config.map.lighthouse_centre()
	var anchor := sim.config.map.grid.centre(sim.config.map.lighthouse)
	# the diamond's centre is not the anchor cell's centre, else this test pins nothing
	assert_float(absf(lh.x - anchor.x) + absf(lh.y - anchor.y)).is_greater(0.2)
	var reach := sim.config.economy.beam.reach_cells
	for aim in [Vector2(1.0, 0.0), Vector2(-1.0, 0.0)]:
		sim.state.beam_dx = aim.x
		sim.state.beam_dy = aim.y
		sim.state.prev_beam_dx = aim.x
		sim.state.prev_beam_dy = aim.y
		# on the beam axis, just ahead of / just behind the centre, and at the reach edge
		assert_bool(sim._is_lit(lh.x + aim.x * 0.2, lh.y)).is_true()
		assert_bool(sim._is_lit(lh.x - aim.x * 0.2, lh.y)).is_false()
		assert_bool(sim._is_lit(lh.x + aim.x * (reach - 0.2), lh.y)).is_true()
		assert_bool(sim._is_lit(lh.x + aim.x * (reach + 0.2), lh.y)).is_false()


# --- 16: the bot's centre ---------------------------------------------------------------------

func _bot(cfg: GameConfig) -> Object:
	if _bot_script == null:
		var src := FileAccess.get_file_as_string(BOT_PATH)
		assert_bool(src.contains("func _init() -> void:")).is_true()
		_bot_script = GDScript.new()
		_bot_script.source_code = src.replace("func _init() -> void:", "func _unused_init() -> void:")
		assert_int(_bot_script.reload()).is_equal(OK)
	var b: Object = _bot_script.new()
	_bots.append(b)
	b.set("_cfg", cfg)
	return b


## A cell is centre when it lies within R of ANY of the 4 L cells (ChokepointMetric.within,
## R = MapGenParams.two_front().tower_range).
func test_bot_centre_is_within_r_of_any_l_cell() -> void:
	var cfg := _diamond_config()
	var b := _bot(cfg)
	var r := MapGenParams.two_front().tower_range
	var m := cfg.map
	var only_other := 0  # centre cells that are out of R of the anchor (28,8)
	for c in m.grid.cells():
		var want := false
		for l in m.lighthouse_cells():
			if ChokepointMetric.within(m.grid, c, l, r):
				want = true
		if want and not ChokepointMetric.within(m.grid, c, m.lighthouse, r):
			only_other += 1
		assert_bool(b.call("_is_centre", c)).override_failure_message(str(c)).is_equal(want)
	assert_int(only_other).is_greater(0)
	assert_bool(b.call("_is_centre", Vector2i(0, 0))).is_false()
