class_name BotNegativeCellTest
extends SimTestBase
## LT-208 (docs/design/LT-208-occult-one-route.md §6): "no cell" is Placement.NO_CELL, never
## `cell.x < 0`. Hex axial cells are real cells with a negative x, so a bot whose best cell
## sits left of x = 0 must still build / deploy / barricade there, and only a real NO_CELL
## stops it. Fixture: the lab map small_s1 (hex 24x16) with the LT-184 waves, route-less
## (tools/balance/variants/lt208_one_route.json): every group walks entry_1, whose last
## cells (-1, 8), (-2, 8) have negative x. With one rifleman on (3, 8) the elder sign's best
## cell is (-1, 9) (design note §2).

const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Placement := preload("res://tools/bot/bot_placement.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const MAPS := "res://tools/balance/maps/"
const R := SimCommand.CommandResult
const RIFLE := "rifleman"
const SIGN := "elder_sign"
const RIFLE_CELL := Vector2i(3, 8)
const SIGN_CELL := Vector2i(-1, 9)  ## the elder sign's best cell once RIFLE_CELL is taken
const ROUTE_NEG := Vector2i(-1, 8)  ## a route cell with a negative x

var _cfg: GameConfig


## small_s1 + route-less waves, with crew.json and barricades.json (make_dir copies neither);
## loaded once per suite, tests do not edit it.
func _hex() -> GameConfig:
	if _cfg == null:
		var r := load_edited(func(dir: String) -> void:
			write_file(dir, "map.json", FileAccess.get_file_as_string(MAPS + "small_s1.map.json"))
			write_file(dir, "waves.json", FileAccess.get_file_as_string(
				MAPS + "small_s1.flood_w2pick_noroute.waves.json"))
			write_file(dir, "barricades.json", FileAccess.get_file_as_string("res://data/barricades.json"))
			write_file(dir, "crew.json", FileAccess.get_file_as_string("res://data/crew.json"))
			# floor_cells 0: the floor near L (IN_FLOOR) would refuse ROUTE_NEG, one cell from L.
			edit(dir, "barricades.json", func(root: Dictionary) -> void: root["floor_cells"] = 0))
		assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
		_cfg = r.config
	return _cfg


func _table(tunables := {}) -> Table:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	for k: String in tunables:
		raw["tunables"][k] = tunables[k]
	var t := Table.parse_text(JSON.stringify(raw))
	assert_array(t.errors).is_empty()
	return t


func _strat(tunables := {}) -> Strategies:
	var st := Strategies.new()
	st.cfg = _hex()
	st.table = _table(tunables)
	st.upgrades = false
	st.lighthouse = false
	st.flare = false
	return st


## The hex sim in its first BUILD with `gold`, events drained.
func _day(gold: int) -> Simulation:
	var sim := Simulation.new(_hex(), 1000)
	sim.set_spawner(WaveDirector.new(_hex().waves))
	sim.step()
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	sim.state.gold = gold
	sim.drain_events()
	return sim


## `_day` with one rifleman on RIFLE_CELL, so the elder sign's best cell is SIGN_CELL (x < 0);
## the sanity assert fails loudly if the fixture ever stops forcing a negative x.
func _sign_day(gold: int, st: Strategies) -> Simulation:
	var sim := _day(gold)
	assert_int(sim.build_tower(RIFLE, RIFLE_CELL)).is_equal(R.OK)
	sim.drain_events()
	var best := Placement.best_cell(_hex(), SimDriver.for_sim(sim), SIGN, st.score_cache)
	assert_that(best).override_failure_message("fixture: the sign's best cell").is_equal(SIGN_CELL)
	assert_int(best.x).is_less(0)
	return sim


func _logged(sim: Simulation, cmd: String) -> int:
	return sim.state.command_log.filter(func(c: Array) -> bool: return c[1] == cmd).size()


func _tower_at(sim: Simulation, cell: Vector2i) -> SimTower:
	for t in sim.state.towers:
		if t.cell == cell:
			return t
	return null


## Behaviour 1 (act, "no cell" test at the build): the best free cell has x < 0 -> built there,
## paid. Control: restore `cell.x < 0` at bot_strategies.gd act (lines 133 / 136); the bot
## stops after the first tower (the LT-208 stall).
func test_act_builds_on_a_cell_with_negative_x() -> void:
	var st := _strat()
	var sim := _sign_day(10000, st)
	var gold := sim.state.gold
	var idx := st.act(SimDriver.for_sim(sim), "occult", 1, {RIFLE: 1})
	var t := _tower_at(sim, SIGN_CELL)
	assert_object(t).override_failure_message("no tower on %s" % SIGN_CELL).is_not_null()
	assert_str(t.def.id).is_equal(SIGN)
	assert_int(idx).is_greater(1)
	assert_int(sim.state.gold).is_less_equal(gold - _hex().towers[SIGN].cost)


## Behaviour 2 (act, the sentinel path): a map with no buildable cell -> best_cell answers
## NO_CELL, nothing is built and the wave is called. Not a control (passes with either test);
## it pins that the NO_CELL stop still works once the `x < 0` test is gone.
func test_act_with_no_free_cell_builds_nothing_and_calls_the_wave() -> void:
	var cfg := make_config(line_map(4))  # "S###L": path cells only
	var st := _strat()
	st.cfg = cfg
	var sim := Simulation.new(cfg, 1000)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	sim.state.gold = 10000
	sim.drain_events()
	var d := SimDriver.for_sim(sim)
	assert_that(Placement.best_cell(cfg, d, RIFLE, {})).is_equal(Placement.NO_CELL)
	st.act(d, "mundane", 0, {})
	assert_int(sim.state.towers.size()).is_equal(0)
	assert_int(_logged(sim, "build")).is_equal(0)
	assert_int(sim.state.gold).is_equal(10000)
	assert_int(_logged(sim, "call_wave")).is_equal(1)


## Behaviour 3 (night_posts): the post goes on the best cell of post_tower even when x < 0.
## Control: restore `cell.x < 0` at bot_strategies.gd night_posts (line 357); no post.
func test_night_posts_deploys_on_a_cell_with_negative_x() -> void:
	var st := _strat({"post_tower": SIGN, "post_min_live": 0})
	var sim := _sign_day(10000, st)
	sim.state.crew[RIFLE] = _hex().crew.post.crew
	assert_int(sim.call_wave()).is_equal(R.OK)
	st.night_posts(SimDriver.for_sim(sim))
	var t := _tower_at(sim, SIGN_CELL)
	assert_object(t).override_failure_message("no post on %s" % SIGN_CELL).is_not_null()
	assert_bool(t.post).is_true()
	assert_int(sim.crew_reserve()[RIFLE]).is_equal(0)


## Behaviour 4 (day_barricades): a barricade on a route cell with x < 0. `barricades_skip`
## holds every other route cell, so the only candidate is ROUTE_NEG (covered by the towers
## beside it). Control: restore `cell.x < 0` at bot_strategies.gd day_barricades (line 399);
## no barricade_built.
func test_day_barricades_builds_on_a_cell_with_negative_x() -> void:
	var st := _strat({"barricade_max": 1, "barricade_min_cover": 1})
	var sim := _day(10000)
	var d := SimDriver.for_sim(sim)
	assert_bool(d.barricades_on()).is_true()
	var grid := _hex().map.grid
	var placed := 0
	for c: Vector2i in grid.cells():
		if placed < 2 and grid.distance(c, ROUTE_NEG) <= 2 and sim.build_tower(RIFLE, c) == R.OK:
			placed += 1
	assert_int(placed).override_failure_message("fixture: towers beside the route cell").is_equal(2)
	sim.drain_events()
	for c: Vector2i in d.planned_route_cells():
		if c != ROUTE_NEG:
			st.barricades_skip[c] = true
	assert_that(Placement.barricade_cell(d, 1, st.barricades_skip)).is_equal(ROUTE_NEG)
	assert_int(d.can_build_barricade(ROUTE_NEG)).is_equal(R.OK)
	st.day_barricades(d)
	assert_int(st.barricades_built).is_equal(1)
	assert_int(_logged(sim, "build_barricade")).is_equal(1)
