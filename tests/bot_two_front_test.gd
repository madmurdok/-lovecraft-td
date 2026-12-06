class_name BotTwoFrontTest
extends FloodTestBase
## LT-204 (docs/design/LT-204-bot-two-fronts.md §1.2, §1.3, §2, §5, §7): the bot's day builds
## on a two-front map look ahead over the wave table. Written from the note: the expected
## cells and scores come from the oracle below (weights 2^(K-1-j) over the plan's route cells
## of waves next .. next+K-1), not from the code.
##
## MAIN (13 x 7, v2, spine x = 6, L (6,3)): land_1 S (0,3) walks row 3 east to L; sea_1
## S (12,1) walks row 1 west to (7,1), then down column 7 to L. The sea side has a longer
## branch (11,1) -> (11,4) -> row 4 -> (7,4) -> (7,3) (+2 cells), taken when a barricade
## weighs on row 1.
##
##   ~~~~~~^~~~~~~    row 0
##   ......^#####S    row 1  sea_1
##   ......^#...#.    row 2
##   S#####L#...#.    row 3  land_1
##   ......^#####.    row 4  sea detour
##   ......^......    row 5
##   ~~~~~~^~~~~~~    row 6
##
## Side table L S S, rifleman (range 3): a land-only cell sees at most 5 land cells (x = 2..4
## next to row 3); CENTRE (5,1) sees 4 land and 5 sea cells, so 4*4 + 2*5 + 1*5 = 31 at K = 3,
## the unique best, while at K = 1 (land only, 4 < 5) it is not among the best.
##
## CAST (13 x 7, two-front): only (1,2), (3,2), (5,2) are buildable (rock elsewhere): A (3,2)
## sees 5 land cells, B (5,2) 4. A shadow caster on C (1,2) (radius 2.5) covers A, not B.
##
## Behaviour (§5) -> tests:
##   1  test_one_front_map_lookahead_3_picks_the_lookahead_1_cell_for_every_tower
##   2  test_cached_scores_are_the_4_2_1_oracle_for_every_tower
##   3  test_lookahead_picks_the_centre_cell_the_next_wave_rule_does_not
##   4  test_waves_past_the_table_are_left_out, test_upcoming_routes_is_empty_outside_the_table
##   5  test_upcoming_routes_0_is_planned_routes_in_build_and_wave,
##      test_upcoming_routes_lists_ids_in_route_ids_order, test_upcoming_routes_is_pure
##   6  test_a_barricade_on_the_other_side_empties_the_cache,
##      test_another_lookahead_empties_the_cache
##   7  test_the_cast_term_is_scaled_by_the_next_waves_weight
##   8  test_night_posts_keep_the_next_wave_rule
##   9  test_front_lookahead_tunable_defaults_to_3_and_must_be_at_least_1
##   10 test_group_routes_is_the_wave_tables_group_routes
##   13 test_a_day_build_uses_the_tables_front_lookahead
## Controls: LT-204-controls.md (verify slice).
##
## LT-205 (per-front builds before spending): the last section. On a two-front map whose
## look-ahead window holds both sides, the bot builds until each coverable side has build_first
## (5) covering towers before it buys barricades, oil, the lighthouse or upgrades. Written from
## the task spec and its behaviour list, not from the code; the maps are MAIN and the _rows
## maps below (a side's buildable cells chosen by the test).

const Placement := preload("res://tools/bot/bot_placement.gd")
const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const R := SimCommand.CommandResult
const RIFLE := "rifleman"
const SIGN := "elder_sign"
const STRAT := "mundane"
const MAIN := [
	"~~~~~~^~~~~~~",
	"......^#####S",
	"......^#...#.",
	"S#####L#...#.",
	"......^#####.",
	"......^......",
	"~~~~~~^~~~~~~",
]
const CAST := [
	"~~~~~~^~~~~~~",
	"^^^^^^^#####S",
	"^.^.^.^#^^^^^",
	"S#####L#^^^^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
	"~~~~~~^~~~~~~",
]
## LT-205: land cells out of reach of the sea route, sea cells (and sea ones) for _rows maps.
const LAND5: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(0, 2),
	Vector2i(1, 2)]  ## MAIN: land-side cells that see no sea route cell
const SEA5: Array[Vector2i] = [Vector2i(8, 2), Vector2i(9, 2), Vector2i(10, 2), Vector2i(8, 5),
	Vector2i(9, 5)]  ## MAIN: five sea-side cells
const LAND6: Array[Vector2i] = [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(0, 4),
	Vector2i(1, 4), Vector2i(2, 4)]  ## _rows land cells: 3 or more from the sea route
const LAND := "land_1"
const SEA := "sea_1"
const LSS := ["land", "sea", "sea"]
const CENTRE := Vector2i(5, 1)
const ROW_1_MID := Vector2i(9, 1)  ## a sea_1 cell off the floor; a barricade there detours
const CAST_A := Vector2i(3, 2)
const CAST_B := Vector2i(5, 2)
const CAST_C := Vector2i(1, 2)

# --- helpers ---------------------------------------------------------------------------------

## A two-front config on `rows` whose wave i has side `sides[i]` and one hybrid; `crew`
## copies res://data/crew.json (crew on; the copied base has none).
func _side_cfg(rows: Array, sides: Array, barricades := {}, crew := false) -> GameConfig:
	var waves := []
	for s: String in sides:
		waves.append(wave(one_hybrid(), {}, {"side": s}))
	return fcfg(rows, waves, barricades, func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void: root["two_front"] = true)
		if crew:
			write_file(dir, "crew.json", FileAccess.get_file_as_string("res://data/crew.json")))


## A one-front v2 config on `rows` whose wave i sends one hybrid on route `ids[i]`.
func _route_cfg(rows: Array, ids: Array) -> GameConfig:
	var waves := []
	for id: String in ids:
		var g: Dictionary = one_hybrid()[0]
		g["route"] = id
		waves.append(wave([g]))
	return fcfg(rows, waves)


## A sim on `cfg` in its first BUILD with wave 1 planned; events drained.
func _sim(cfg: GameConfig) -> Simulation:
	var sim := fsim(cfg)
	if sim.state.route_next.wave != 1:
		run(sim, 1)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.state.route_next.wave).is_equal(1)
	sim.drain_events()
	return sim


## Spec oracle (§1.2): per buildable cell, the sum over j < min(k, ids_by_wave.size()) of
## 2^(k-1-j) * exposure(cell, route) for every route id of ids_by_wave[j] (the routes of wave
## next + j), route cells read off the plan (state.route_next.cells). Cells scoring 0 left out.
func _oracle(sim: Simulation, id: String, ids_by_wave: Array, k: int) -> Dictionary:
	var cfg := sim.config
	var lv: TowerDef.Level = cfg.towers[id].levels[0]
	var out := {}
	for c in cfg.map.grid.cells():
		if not cfg.map.is_buildable(c):
			continue
		var s := 0
		for j in mini(k, ids_by_wave.size()):
			for rid: String in ids_by_wave[j]:
				s += (1 << (k - 1 - j)) * Placement.exposure(cfg.map.grid, c,
					sim.state.route_next.cells[rid], lv.range_cells, lv.min_range)
		if s > 0:
			out[c] = s
	return out


## The cells of `scores` (cell -> score) with the highest score.
func _argmax(scores: Dictionary) -> Array:
	var best := -1
	for c: Vector2i in scores:
		best = maxi(best, scores[c])
	var out := []
	for c: Vector2i in scores:
		if scores[c] == best:
			out.append(c)
	return out


## A cached [[score, cell], ...] list as cell -> score; asserts it is sorted best first.
func _as_scores(list: Array) -> Dictionary:
	var out := {}
	for i in list.size():
		if i > 0:
			assert_int(list[i][0]).is_less_equal(list[i - 1][0])
		out[list[i][1]] = list[i][0]
	return out


func _exposure(sim: Simulation, id: String, c: Vector2i, rid: String) -> int:
	var lv: TowerDef.Level = sim.config.towers[id].levels[0]
	return Placement.exposure(sim.config.map.grid, c, sim.state.route_next.cells[rid],
		lv.range_cells, lv.min_range)


func _ids(routes: Array) -> Array:
	var out := []
	for r: Dictionary in routes:
		out.append(r["id"])
	return out


## The shipped strategy table with tunables patched by `tunables`.
func _table(tunables := {}) -> Table:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	for k: String in tunables:
		raw["tunables"][k] = tunables[k]
	var t := Table.parse_text(JSON.stringify(raw))
	assert_array(t.errors).is_empty()
	return t


func _strat(cfg: GameConfig, table: Table) -> Strategies:
	var st := Strategies.new()
	st.cfg = cfg
	st.table = table
	st.upgrades = true
	st.lighthouse = true
	st.flare = true
	return st


## Table text with the two required tunables plus `extra`.
func _table_text(extra: Dictionary) -> String:
	var tun := {"build_first": 5, "flare_min_live": 4}
	tun.merge(extra, true)
	return JSON.stringify({"tunables": tun, "strategies": [{"name": "a", "cycle": [RIFLE]}]})


# --- 10: RouteSystem.group_routes ---------------------------------------------------------------

## §1.3: group_routes is the wave table's group -> route ids (side ids on a two-front map,
## explicit routes on a one-front one), empty outside the table, and wave 1's equals the plan.
func test_group_routes_is_the_wave_tables_group_routes() -> void:
	var cfg := _side_cfg(MAIN, LSS)
	assert_array(Array(RouteSystem.group_routes(cfg, 1))).is_equal([LAND])
	assert_array(Array(RouteSystem.group_routes(cfg, 2))).is_equal([SEA])
	assert_array(Array(RouteSystem.group_routes(cfg, 3))).is_equal([SEA])
	assert_array(Array(RouteSystem.group_routes(cfg, 0))).is_empty()
	assert_array(Array(RouteSystem.group_routes(cfg, 4))).is_empty()
	var sim := _sim(cfg)
	assert_array(Array(sim.state.route_next.group_routes)) \
		.is_equal(Array(RouteSystem.group_routes(cfg, 1)))
	var one := _route_cfg(MAIN, ["entry_2", "entry_1"])
	assert_array(Array(RouteSystem.group_routes(one, 1))).is_equal(["entry_2"])
	assert_array(Array(RouteSystem.group_routes(one, 2))).is_equal(["entry_1"])


# --- 5, 4: Simulation.upcoming_routes -----------------------------------------------------------

## §1.3: upcoming_routes(0) == planned_routes() by day and by night; upcoming_routes(1) is the
## next-but-one wave's side routes with the plan's cells. In WAVE route_next is still the wave
## being fought, so the look-ahead counts from it, not from wave_index + 1.
func test_upcoming_routes_0_is_planned_routes_in_build_and_wave() -> void:
	var sim := _sim(_side_cfg(MAIN, LSS))
	for phase in [SimEnums.Phase.BUILD, SimEnums.Phase.WAVE]:
		if phase == SimEnums.Phase.WAVE:
			assert_int(sim.call_wave()).is_equal(R.OK)
			run(sim, 1)
			assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)
			assert_int(sim.state.route_next.wave).is_equal(1)
		var at := "phase %d" % phase
		assert_array(sim.upcoming_routes(0)).override_failure_message(at) \
			.is_equal(sim.planned_routes())
		assert_array(_ids(sim.upcoming_routes(0))).override_failure_message(at).is_equal([LAND])
		var next1 := sim.upcoming_routes(1)
		assert_array(_ids(next1)).override_failure_message(at).is_equal([SEA])
		assert_array(next1[0]["cells"]).override_failure_message(at) \
			.is_equal(sim.state.route_next.cells[SEA])
		assert_array(_ids(sim.upcoming_routes(2))).override_failure_message(at).is_equal([SEA])


## §1.3: the ids come in route_ids order, not in group order.
func test_upcoming_routes_lists_ids_in_route_ids_order() -> void:
	var cfg := fcfg(MAIN, [wave(one_hybrid()), wave([
		{"type": "hybrid", "count": 1, "interval": 0.0, "delay": 0.0, "route": "entry_2"},
		{"type": "hybrid", "count": 1, "interval": 0.0, "delay": 0.0, "route": "entry_1"},
	])])
	var sim := _sim(cfg)
	assert_array(Array(cfg.map.route_ids)).is_equal(["entry_1", "entry_2"])
	assert_array(_ids(sim.upcoming_routes(1))).is_equal(["entry_1", "entry_2"])


## §1.3: empty below wave 1 and past waves.json (not the ids[0] default plan_next uses).
func test_upcoming_routes_is_empty_outside_the_table() -> void:
	var sim := _sim(_side_cfg(MAIN, ["land", "sea"]))
	assert_array(sim.upcoming_routes(-1)).is_empty()
	assert_array(_ids(sim.upcoming_routes(1))).is_equal([SEA])
	assert_array(sim.upcoming_routes(2)).is_empty()
	assert_array(sim.upcoming_routes(5)).is_empty()
	var last := _sim(_side_cfg(MAIN, ["land"]))
	assert_array(_ids(last.upcoming_routes(0))).is_equal([LAND])
	assert_array(last.upcoming_routes(1)).is_empty()


## §1.3: no draw on any stream, no event, no write to the plan or the wave counters; the
## returned cells are copies.
func test_upcoming_routes_is_pure() -> void:
	var sim := _sim(_side_cfg(MAIN, LSS))
	var states := {}
	for s: int in SimRng.Stream.values():
		states[s] = sim.rng(s).state
	var plan := sim.state.route_next
	var groups := Array(plan.group_routes)
	var cells: Dictionary = plan.cells.duplicate(true)
	var wave_index := sim.state.wave_index
	for j in [-1, 0, 1, 2, 3]:
		for r: Dictionary in sim.upcoming_routes(j):
			r["cells"].clear()
	assert_array(sim.drain_events()).is_empty()
	for s: int in states:
		assert_int(sim.rng(s).state).override_failure_message("stream %d" % s).is_equal(states[s])
	assert_object(sim.state.route_next).is_same(plan)
	assert_int(plan.wave).is_equal(1)
	assert_array(Array(plan.group_routes)).is_equal(groups)
	assert_dict(plan.cells).is_equal(cells)
	assert_int(sim.state.wave_index).is_equal(wave_index)


# --- 1: gate on one-front maps -----------------------------------------------------------------

## §2.1: a one-front map never takes the look-ahead path: with K = 3 every tower id gets the
## K = 1 cell, although the 4/2/1 rule over its alternating waves would pick elsewhere.
func test_one_front_map_lookahead_3_picks_the_lookahead_1_cell_for_every_tower() -> void:
	# MAIN as a one-front map: entry_1 is S (12,1) (lower grid index), entry_2 S (0,3).
	var cfg := _route_cfg(MAIN, ["entry_2", "entry_1", "entry_1", "entry_2"])
	assert_bool(cfg.map.two_front).is_false()
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	var k1 := Placement.best_cell(cfg, drv, RIFLE, {}, 1)
	# Precondition: the look-ahead rule would not pick k1 here.
	var ahead := _oracle(sim, RIFLE, [["entry_2"], ["entry_1"], ["entry_1"]], 3)
	assert_array(_argmax(ahead)).not_contains([k1])
	for id: String in cfg.towers:
		assert_that(Placement.best_cell(cfg, drv, id, {}, 3)).override_failure_message(id) \
			.is_equal(Placement.best_cell(cfg, drv, id, {}, 1))


# --- 2, 3, 4: the rule ---------------------------------------------------------------------------

## §1.2: K = 3 on L S S: every cached score is 4*e(land) + 2*e(sea) + 1*e(sea), for every
## tower id, and the cache key is [3, lookahead_terms].
func test_cached_scores_are_the_4_2_1_oracle_for_every_tower() -> void:
	var sim := _sim(_side_cfg(MAIN, LSS))
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	var terms := Placement.lookahead_terms(drv, 3)
	assert_int(terms.size()).is_equal(3)
	var weights := []
	for t: Array in terms:
		weights.append(t[0])
	assert_array(weights).is_equal([4, 2, 1])
	var cache := {}
	for id: String in cfg.towers:
		Placement.best_cell(cfg, drv, id, cache, 3)
		assert_dict(_as_scores(cache[id])).override_failure_message(id) \
			.is_equal(_oracle(sim, id, [[LAND], [SEA], [SEA]], 3))
	assert_array(cache[Placement.ROUTE_CELLS_KEY]).is_equal([3, terms])


## §1.2 / §3: on L S S the K = 3 pick is CENTRE, seeing both sides, while the K = 1 pick
## (today's rule, also the default) is a land-only best cell.
func test_lookahead_picks_the_centre_cell_the_next_wave_rule_does_not() -> void:
	var sim := _sim(_side_cfg(MAIN, LSS))
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	var ahead := _oracle(sim, RIFLE, [[LAND], [SEA], [SEA]], 3)
	var next := _oracle(sim, RIFLE, [[LAND]], 1)
	assert_array(_argmax(ahead)).is_equal([CENTRE])
	assert_int(ahead[CENTRE]).is_equal(31)
	assert_array(_argmax(next)).not_contains([CENTRE])  # precondition
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {}, 3)).is_equal(CENTRE)
	var k1 := Placement.best_cell(cfg, drv, RIFLE, {}, 1)
	assert_array(_argmax(next)).contains([k1])
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {})).is_equal(k1)
	assert_int(_exposure(sim, RIFLE, CENTRE, SEA)).is_greater(0)
	assert_int(_exposure(sim, RIFLE, CENTRE, LAND)).is_greater(0)


## §1.2: a j whose wave is past the table is left out: on L S at wave 1 the terms are
## [4, land], [2, sea] and the scores 4*e(land) + 2*e(sea); on L alone [4, land].
func test_waves_past_the_table_are_left_out() -> void:
	var sim := _sim(_side_cfg(MAIN, ["land", "sea"]))
	var drv := SimDriver.for_sim(sim)
	var terms := Placement.lookahead_terms(drv, 3)
	assert_int(terms.size()).is_equal(2)
	assert_array([terms[0][0], terms[1][0]]).is_equal([4, 2])
	assert_array(_ids_of_term(terms[0])).is_equal([LAND])
	assert_array(_ids_of_term(terms[1])).is_equal([SEA])
	var cache := {}
	Placement.best_cell(sim.config, drv, RIFLE, cache, 3)
	assert_dict(_as_scores(cache[RIFLE])).is_equal(_oracle(sim, RIFLE, [[LAND], [SEA]], 3))
	var last := _sim(_side_cfg(MAIN, ["land"]))
	var one := Placement.lookahead_terms(SimDriver.for_sim(last), 3)
	assert_int(one.size()).is_equal(1)
	assert_int(one[0][0]).is_equal(4)
	assert_array(_ids_of_term(one[0])).is_equal([LAND])


func _ids_of_term(term: Array) -> Array:
	var out := []
	for r: Array in term[1]:
		out.append(r[0])
	return out


# --- 6: score cache --------------------------------------------------------------------------

## §1.2 cache: a barricade on sea_1 (row 1) re-plans: the next wave's (land) routes stay the
## same, the later waves' sea route detours. The cache empties and the next K = 3 call scores
## the new sea cells (equal to a fresh cache's scores and the oracle).
func test_a_barricade_on_the_other_side_empties_the_cache() -> void:
	var sim := _sim(_side_cfg(MAIN, LSS, BARR_ON_FLOOR_2))
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	var cache := {}
	Placement.best_cell(cfg, drv, RIFLE, cache, 3)
	var before: Array = cache[RIFLE].duplicate(true)
	var next_before := sim.planned_routes()
	var sea_before: Array = sim.upcoming_routes(1)[0]["cells"]
	sim.state.gold = 100000
	assert_int(sim.build_barricade(ROW_1_MID)).is_equal(R.OK)
	# Preconditions: next wave unchanged, the sea route detoured.
	assert_array(sim.planned_routes()).is_equal(next_before)
	assert_array(sim.upcoming_routes(1)[0]["cells"]).is_not_equal(sea_before)
	Placement.best_cell(cfg, drv, RIFLE, cache, 3)
	var fresh := {}
	Placement.best_cell(cfg, drv, RIFLE, fresh, 3)
	assert_array(cache[RIFLE]).is_equal(fresh[RIFLE])
	assert_dict(_as_scores(cache[RIFLE])).is_equal(_oracle(sim, RIFLE, [[LAND], [SEA], [SEA]], 3))
	assert_dict(_as_scores(fresh[RIFLE])).is_not_equal(_as_scores(before))  # precondition
	assert_array(cache[Placement.ROUTE_CELLS_KEY]).is_equal([3, Placement.lookahead_terms(drv, 3)])


## §1.2 cache: another K, or the K = 1 path, empties the cache: each call's list equals a
## fresh cache's.
func test_another_lookahead_empties_the_cache() -> void:
	var sim := _sim(_side_cfg(MAIN, LSS))
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	var cache := {}
	for k in [3, 2, 3, 1, 3]:
		Placement.best_cell(cfg, drv, RIFLE, cache, k)
		var fresh := {}
		Placement.best_cell(cfg, drv, RIFLE, fresh, k)
		assert_array(cache[RIFLE]).override_failure_message("K %d" % k).is_equal(fresh[RIFLE])
	var two := {}
	Placement.best_cell(cfg, drv, RIFLE, two, 2)
	assert_dict(_as_scores(two[RIFLE])).is_equal(_oracle(sim, RIFLE, [[LAND], [SEA]], 2))


# --- 7: cast term ----------------------------------------------------------------------------

## §1.2 pick: the cast term is scaled by 2^(K-1). CAST, side table L L L (K = 3 scores are
## 7x the K = 1 ones): A (3,2) beats B (5,2) by one land cell; a shadow caster covering A
## moves a rifleman to B at K = 1 (5 - 3 < 4) and at K = 3 (35 - 12 < 28).
func test_the_cast_term_is_scaled_by_the_next_waves_weight() -> void:
	var sim := _sim(_side_cfg(CAST, ["land", "land", "land"]))
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	assert_int(_exposure(sim, RIFLE, CAST_A, LAND)).is_equal(5)
	assert_int(_exposure(sim, RIFLE, CAST_B, LAND)).is_equal(4)
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {}, 1)).is_equal(CAST_A)
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {}, 3)).is_equal(CAST_A)
	sim.state.gold = 100000
	assert_int(sim.build_tower(SIGN, CAST_C)).is_equal(R.OK)
	sim.drain_events()
	assert_bool(Placement.in_shadow_radius(drv, CAST_A)).is_true()
	assert_bool(Placement.in_shadow_radius(drv, CAST_B)).is_false()
	assert_int(Placement.cast_term(cfg, drv, RIFLE, CAST_A)).is_equal(-1)
	assert_int(Placement.cast_term(cfg, drv, RIFLE, CAST_B)).is_equal(0)
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {}, 1)).is_equal(CAST_B)
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {}, 3)).is_equal(CAST_B)


# --- 8, 13: callers --------------------------------------------------------------------------

## §1.2 / §1.4: a night post (two-front, crew reserve) takes the next-wave rule's cell, not
## the look-ahead one, with the shipped front_lookahead 3.
func test_night_posts_keep_the_next_wave_rule() -> void:
	var cfg := _side_cfg(MAIN, LSS, {}, true)
	assert_bool(cfg.crew_on()).is_true()
	var men := cfg.crew.post.crew
	var table := _table({"crew_reserve": men, "post_min_live": 1})
	assert_int(table.front_lookahead).is_equal(3)
	var sim := _sim(cfg)
	sim.state.crew[RIFLE] = men
	assert_int(sim.call_wave()).is_equal(R.OK)
	for e in sim.state.enemies:
		e.dead = true
	sim.spawn_enemy("hybrid", false)
	sim.drain_events()
	var drv := SimDriver.for_sim(sim)
	var want := Placement.best_cell(cfg, drv, RIFLE, {}, 1)
	assert_that(Placement.best_cell(cfg, drv, RIFLE, {}, 3)).is_not_equal(want)  # precondition
	_strat(cfg, table).act(drv, STRAT, 0, {})
	var posts := sim.state.towers.filter(func(t: SimTower) -> bool: return t.post)
	assert_int(posts.size()).is_equal(1)
	assert_that(posts[0].cell).is_equal(want)


## §1.2 (LT-205: once no side is short): act's day build lands on best_cell with the table's
## front_lookahead: CENTRE with 3 (shipped), the next-wave cell with 1. build_first towers
## already stand on each side (LT-205 sends the first builds to the short side, scored on that
## side only, see the last section), so the build is the table's look-ahead one.
func test_a_day_build_uses_the_tables_front_lookahead() -> void:
	var cfg := _side_cfg(MAIN, LSS)
	var got := {}
	for k in [3, 1]:
		var sim := _sim(cfg)
		var drv := SimDriver.for_sim(sim)
		for c in LAND5:
			_put(sim, RIFLE, c)
		for c in SEA5:
			_put(sim, RIFLE, c)
		var before := sim.state.towers.size()
		var want := Placement.best_cell(cfg, drv, RIFLE, {}, k)
		got[k] = want
		sim.state.gold = sim.build_price(RIFLE)
		sim.drain_events()
		var st := _strat(cfg, _table({"front_lookahead": k}))
		st.upgrades = false
		st.flare = false
		assert_str(st.short_side(drv, STRAT, 5)).override_failure_message("K %d" % k).is_equal("")
		st.act(drv, STRAT, 0, {})
		assert_int(sim.state.towers.size()).override_failure_message("K %d" % k) \
			.is_equal(before + 1)
		assert_that(sim.state.towers[before].cell).override_failure_message("K %d" % k) \
			.is_equal(want)
	assert_that(got[3]).is_equal(CENTRE)
	assert_that(got[1]).is_not_equal(CENTRE)


# --- 9: tunable ------------------------------------------------------------------------------

## §1.4 / §7 Q3: front_lookahead is optional (default 3), an integer >= 1; the shipped
## table holds 3.
func test_front_lookahead_tunable_defaults_to_3_and_must_be_at_least_1() -> void:
	var absent := Table.parse_text(_table_text({}))
	assert_array(absent.errors).is_empty()
	assert_int(absent.front_lookahead).is_equal(3)
	for ok: int in [1, 2, 5]:
		var t := Table.parse_text(_table_text({"front_lookahead": ok}))
		assert_array(t.errors).override_failure_message(str(ok)).is_empty()
		assert_int(t.front_lookahead).is_equal(ok)
	for bad: Variant in [0, -1, 1.5, "3"]:
		var t := Table.parse_text(_table_text({"front_lookahead": bad}))
		assert_bool(t.errors.any(func(e: String) -> bool:
			return e.begins_with("tunables.front_lookahead:"))) \
			.override_failure_message("%s accepted: %s" % [bad, t.errors]).is_true()
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	assert_int(int(raw["tunables"]["front_lookahead"])).is_equal(3)
	assert_int(Table.load_file().front_lookahead).is_equal(3)


# --- LT-205: per-front builds before spending -------------------------------------------------

## A 13 x 10 two-front map: the sea route along row 1 and down column 7, the land route along
## row 3, spine x = 6, and only the cells of `open` buildable (rock elsewhere).
func _rows(open: Array) -> Array:
	var rows := ["~~~~~~^~~~~~~", "^^^^^^^#####S", "^^^^^^^#^^^^^", "S#####L#^^^^^"]
	for i in 5:
		rows.append("^^^^^^^^^^^^^")
	rows.append("~~~~~~^~~~~~~")
	for c: Vector2i in open:
		rows[c.y] = String(rows[c.y]).substr(0, c.x) + "." + String(rows[c.y]).substr(c.x + 1)
	return rows


## Builds `id` on `cell` from a temporary gold top-up; the gold is put back.
func _put(sim: Simulation, id: String, cell: Vector2i) -> void:
	var gold := sim.state.gold
	sim.state.gold = 100000
	assert_int(sim.build_tower(id, cell)).override_failure_message("%s at %s" % [id, cell]) \
		.is_equal(R.OK)
	sim.state.gold = gold


## MAIN on `sides` with barricades (the shipped data) on and the lighthouse's next level at 10
## gold, so every purchase of the gate is affordable and cheaper than any tower upgrade.
func _spend_cfg(sides: Array) -> GameConfig:
	var waves := []
	for sd: String in sides:
		waves.append(wave(one_hybrid(), {}, {"side": sd}))
	var barricades: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/barricades.json"))
	barricades["floor_cells"] = 2  # the shipped floor of 6 leaves no land route cell to barricade
	return fcfg(MAIN, waves, barricades, func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void: root["two_front"] = true)
		edit(dir, ECON, func(root: Dictionary) -> void:
			root["lighthouse"]["beam"]["levels"][1]["upgrade_cost"] = 10))


## A strategy over `cfg` with barricades on (1, any one covering tower) and the table's other
## tunables as shipped (build_first 5, front_lookahead 3).
func _spender(cfg: GameConfig) -> Strategies:
	return _strat(cfg, _table({"barricade_max": 1, "barricade_min_cover": 1}))


func _levels(sim: Simulation) -> int:
	var n := 0
	for t in sim.state.towers:
		n += t.level
	return n


## LT-205 (1): five towers on the land side only and a sea wave in the window: the gold goes to
## sea-side builds, none to a barricade, oil, the lighthouse or an upgrade. The gold is exactly
## four builds (rifleman, rifleman, harpooner, rifleman), so any earlier purchase would cost
## one of them.
func test_both_sides_get_towers_before_any_purchase() -> void:
	var cfg := _spend_cfg(LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for c in LAND5:
		_put(sim, RIFLE, c)
	assert_bool(sim.barricades_on()).is_true()
	assert_int(sim.lighthouse_upgrade_cost()).is_equal(10)
	assert_int(Placement.barricade_cell(drv, 1).x).is_greater_equal(0)  # a barricade is possible
	sim.state.gold = 50 + 50 + 70 + 50
	var st := _spender(cfg)
	assert_int(Strategies.tower_count(drv)).is_equal(5)  # build_first towers, all on land
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(9)
	assert_int(_levels(sim)).is_equal(0)
	assert_int(sim.state.oil).is_equal(0)
	assert_int(sim.state.lighthouse_level).is_equal(0)
	assert_int(sim.state.barricades.size()).is_equal(0)
	assert_int(st.barricades_built).is_equal(0)
	assert_int(st.side_cover(drv, "sea")).is_equal(4)  # all four builds went to the sea side


## LT-205 (1), the other arm: with five covering towers on each side the same purchases open
## (guards the test above against a gate that never opens).
func test_a_board_covered_on_both_sides_buys_upgrades_oil_the_lighthouse_and_barricades() -> void:
	var cfg := _spend_cfg(LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for c in LAND5:
		_put(sim, RIFLE, c)
	for c in SEA5:
		_put(sim, RIFLE, c)
	sim.state.gold = 100000
	var st := _spender(cfg)
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("")
	st.act(drv, STRAT, 0, {})
	assert_int(_levels(sim)).is_greater(0)
	assert_int(sim.state.oil).is_greater(0)
	assert_int(sim.state.lighthouse_level).is_greater(0)
	assert_int(st.barricades_built).is_greater(0)


## LT-205 (2): five land towers, a sea wave next but one in the window: the next build stands
## on the cell with the most exposure to the sea wave's route, not on the cell the K = 3 rule
## (land weighted 4, sea 2 + 1) picks.
func test_a_short_side_gets_the_next_build_scored_on_that_side_only() -> void:
	var cfg := _side_cfg(MAIN, LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for c in LAND5:
		_put(sim, RIFLE, c)
	var want := _argmax(_oracle(sim, RIFLE, [[SEA]], 1))
	var rule := Placement.best_cell(cfg, drv, RIFLE, {}, 3)
	assert_array(want).not_contains([rule])  # precondition: the two rules differ
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	var st := _strat(cfg, _table())
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(6)
	assert_array(want).contains([sim.state.towers[5].cell])


## LT-205 (3): with both sides short the first one in the window is built for first: L S S
## land, S L L sea; the first build stands on that side.
func test_the_short_sides_are_served_in_window_order() -> void:
	for case: Array in [[LSS, ["land", "sea"], "land", -1], [["sea", "land", "land"],
			["sea", "land"], "sea", 1]]:
		var cfg := _side_cfg(MAIN, case[0])
		var sim := _sim(cfg)
		var drv := SimDriver.for_sim(sim)
		var st := _strat(cfg, _table())
		assert_array(st.window_sides(drv)).is_equal(case[1])
		assert_str(st.short_side(drv, STRAT, 5)).override_failure_message(str(case[0])) \
			.is_equal(case[2])
		sim.state.gold = sim.build_price(RIFLE)
		sim.drain_events()
		st.act(drv, STRAT, 0, {})
		assert_int(sim.state.towers.size()).is_equal(1)
		assert_int(cfg.map.side_of(sim.state.towers[0].cell)).override_failure_message(
			str(case[0])).is_equal(case[3])


## LT-205 (4): a tower counts for a side by standing on it, or by reaching at least half of
## the best buildable cell's exposure to the side's routes. On MAIN the best sea cell sees 8 sea
## route cells; land cells next to the spine see 5 (counts), 4 (exactly half: counts), 3 and 2
## (do not), a far land cell none; a sea cell counts for the sea, and not for land (1 of 5).
func test_a_tower_covers_a_side_by_standing_on_it_or_by_half_the_best_exposure() -> void:
	var cfg := _side_cfg(MAIN, LSS)
	var probe := _sim(cfg)
	var lv: TowerDef.Level = cfg.towers[RIFLE].levels[0]
	var best := 0
	for c in cfg.map.grid.cells():
		if cfg.map.is_buildable(c):
			best = maxi(best, _exposure(probe, RIFLE, c, SEA))
	assert_int(best).is_equal(8)
	# [cell, its sea exposure, counts for the sea, counts for the land]
	for case: Array in [[Vector2i(5, 1), 5, 1, 1], [Vector2i(5, 2), 4, 1, 1],
			[Vector2i(5, 4), 3, 0, 1], [Vector2i(4, 1), 2, 0, 1], [Vector2i(0, 1), 0, 0, 1],
			[Vector2i(9, 3), 8, 1, 0]]:
		var sim := _sim(cfg)
		var drv := SimDriver.for_sim(sim)
		var c: Vector2i = case[0]
		assert_int(_exposure(sim, RIFLE, c, SEA)).override_failure_message(str(c)).is_equal(case[1])
		_put(sim, RIFLE, c)
		var st := _strat(cfg, _table())
		assert_int(st.side_cover(drv, "sea")).override_failure_message("sea %s" % c) \
			.is_equal(case[2])
		assert_int(st.side_cover(drv, "land")).override_failure_message("land %s" % c) \
			.is_equal(case[3])
	assert_float(lv.range_cells).is_equal(3.0)


## LT-205 (5): a reserve post is not a tower: a deployed post covers neither side and
## tower_count stays 0.
func test_a_post_covers_no_side() -> void:
	var cfg := _side_cfg(MAIN, LSS, {}, true)
	var men := cfg.crew.post.crew
	var table := _table({"crew_reserve": men, "post_min_live": 1})
	var sim := _sim(cfg)
	sim.state.crew[RIFLE] = men
	assert_int(sim.call_wave()).is_equal(R.OK)
	for e in sim.state.enemies:
		e.dead = true
	sim.spawn_enemy("hybrid", false)
	sim.drain_events()
	var drv := SimDriver.for_sim(sim)
	var st := _strat(cfg, table)
	st.act(drv, STRAT, 0, {})
	var posts := sim.state.towers.filter(func(t: SimTower) -> bool: return t.post)
	assert_int(posts.size()).is_equal(1)
	assert_int(cfg.map.side_of(posts[0].cell)).is_not_equal(0)  # stands on a side
	assert_int(Strategies.tower_count(drv)).is_equal(0)
	assert_int(st.side_cover(drv, "land")).is_equal(0)
	assert_int(st.side_cover(drv, "sea")).is_equal(0)


## LT-205 (6): a tower that does not act (an elder sign) counts for the side it stands on, as
## tower_count counts it.
func test_a_non_acting_tower_covers_the_side_it_stands_on() -> void:
	var cfg := _side_cfg(MAIN, LSS)
	for case: Array in [[Vector2i(0, 1), 1, 0], [Vector2i(9, 3), 0, 1]]:
		var sim := _sim(cfg)
		var drv := SimDriver.for_sim(sim)
		_put(sim, SIGN, case[0])
		assert_bool(sim.state.towers[0].stats().acts()).is_false()  # precondition
		assert_int(Strategies.tower_count(drv)).is_equal(1)
		var st := _strat(cfg, _table())
		assert_int(st.side_cover(drv, "land")).override_failure_message(str(case[0])) \
			.is_equal(case[1])
		assert_int(st.side_cover(drv, "sea")).override_failure_message(str(case[0])) \
			.is_equal(case[2])


## LT-205 (7): a window with one side in it keeps the old gate (tower_count >= build_first) and
## the old placement: all-sea waves, and L S S with front_lookahead 1 and a sea wave next.
func test_a_one_side_window_keeps_the_old_gate_and_placement() -> void:
	for case: Array in [[["sea", "sea", "sea"], 3], [["sea", "land", "land"], 1]]:
		var cfg := _side_cfg(MAIN, case[0])
		var sim := _sim(cfg)
		var drv := SimDriver.for_sim(sim)
		for c in LAND5:
			_put(sim, RIFLE, c)  # five towers, none on the sea side
		var st := _strat(cfg, _table({"front_lookahead": case[1]}))
		assert_int(st.window_sides(drv).size()).override_failure_message(str(case)).is_equal(1)
		assert_str(st.short_side(drv, STRAT, 5)).override_failure_message(str(case)).is_equal("")
		assert_bool(st.fronts_ready(drv, STRAT, 5)).override_failure_message(str(case)).is_true()
		var want := Placement.best_cell(cfg, drv, RIFLE, {}, case[1])
		sim.state.gold = sim.build_price(RIFLE)
		sim.drain_events()
		st.upgrades = false
		st.flare = false
		st.act(drv, STRAT, 0, {})
		assert_int(sim.state.towers.size()).is_equal(6)
		assert_that(sim.state.towers[5].cell).override_failure_message(str(case)).is_equal(want)
		# the same board with upgrades on spends on an upgrade before the next build
		var sim2 := _sim(cfg)
		for c in LAND5:
			_put(sim2, RIFLE, c)
		sim2.state.gold = 40
		var st2 := _strat(cfg, _table({"front_lookahead": case[1]}))
		st2.flare = false
		st2.act(SimDriver.for_sim(sim2), STRAT, 0, {})
		assert_int(_levels(sim2)).override_failure_message(str(case)).is_equal(1)


## LT-205 (7): a one-front map has no sides: the gate is tower_count >= build_first and builds
## take best_cell with the look-ahead the table names (which a one-front map ignores).
func test_a_one_front_map_keeps_the_old_gate_and_placement() -> void:
	var cfg := _route_cfg(MAIN, ["entry_2", "entry_1", "entry_1", "entry_2"])
	assert_bool(cfg.map.two_front).is_false()
	var sim := _sim(cfg)
	var st := _strat(cfg, _table())
	assert_array(st.window_sides(SimDriver.for_sim(sim))).is_empty()
	assert_str(st.short_side(SimDriver.for_sim(sim), STRAT, 5)).is_equal("")
	for i in 5:
		assert_bool(st.fronts_ready(SimDriver.for_sim(sim), STRAT, 5)) \
			.override_failure_message(str(i)).is_false()
		_put(sim, RIFLE, LAND5[i])
	var drv := SimDriver.for_sim(sim)
	assert_bool(st.fronts_ready(drv, STRAT, 5)).is_true()
	var want := Placement.best_cell(cfg, drv, RIFLE, {}, 1)
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	st.upgrades = false
	st.flare = false
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(6)
	assert_that(sim.state.towers[5].cell).is_equal(want)


## LT-205 (8): a side with fewer than build_first cells that could cover it does not block
## spending. The sea side has two buildable cells: after both are built (and land holds five)
## the bot upgrades.
func test_an_uncoverable_side_does_not_block_upgrades() -> void:
	var cfg := _side_cfg(_rows(LAND6 + [Vector2i(8, 2), Vector2i(9, 2)]), LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for i in 5:
		_put(sim, RIFLE, LAND6[i])
	var st := _strat(cfg, _table())
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("sea")  # two free sea cells: still short
	sim.state.gold = 1000
	st.act(drv, STRAT, 0, {})
	assert_bool(sim.state.tower_at.has(Vector2i(8, 2))).is_true()
	assert_bool(sim.state.tower_at.has(Vector2i(9, 2))).is_true()
	assert_int(_levels(sim)).is_greater(0)


## LT-205 (8): an uncoverable first side (land: three cells, all taken, fewer than five) does
## not hide the second: the next build goes to the sea cell with the most exposure to the sea
## route, not to the cell the K = 3 rule picks.
func test_an_uncoverable_first_side_does_not_starve_the_second() -> void:
	var sea := [Vector2i(9, 2), Vector2i(8, 5)]  # (9,2) sees 7 sea cells, (8,5) 2 and a land one
	var cfg := _side_cfg(_rows(LAND6.slice(0, 3) + sea), ["land", "sea"])
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for i in 3:
		_put(sim, RIFLE, LAND6[i])
	var want := _argmax(_oracle(sim, RIFLE, [[SEA]], 1))
	var st := _strat(cfg, _table())
	# precondition: building for the land side (the first in the window) would take (8,5)
	assert_array(want).not_contains([Placement.best_cell_on(cfg, drv, RIFLE, {},
		st.side_routes(drv, "land"))])
	assert_array(st.cover_cells(drv, "land", STRAT).filter(func(c: Vector2i) -> bool:
		return not sim.state.tower_at.has(c))).is_empty()  # land is out of cover cells
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("sea")
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(4)
	assert_array(want).contains([sim.state.towers[3].cell])


## LT-205 (9): the cells that keep a side short are those a tower of the strategy's own build
## order could cover from. A sea cell only the coast battery (range 7) reaches is not one for
## mundane (rifleman, harpooner): the bot upgrades with five land towers.
func test_cover_cells_are_found_for_the_strategys_towers_only() -> void:
	var cfg := _side_cfg(_rows(LAND6 + [Vector2i(10, 7)]), LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for i in 5:
		_put(sim, RIFLE, LAND6[i])
	var st := _strat(cfg, _table())
	assert_array(st.cover_cells(drv, "sea", STRAT)).is_empty()
	assert_array(st.cover_cells(drv, "sea", "battery")).is_not_empty()  # precondition
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("")
	sim.state.gold = 40
	st.flare = false  # the oil reserve comes before the first upgrade
	st.act(drv, STRAT, 0, {})
	assert_int(_levels(sim)).is_equal(1)


## LT-205 (10): the short side has a free cover cell but none the built tower reaches (a sea
## cell only the harpooner, range 4, sees; the build is a rifleman, range 3): the bot builds
## by the old rule instead of saving.
func test_no_cell_reaching_the_short_side_falls_back_to_the_old_rule() -> void:
	var cfg := _side_cfg(_rows(LAND6 + [Vector2i(10, 5)]), LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	for i in 5:
		_put(sim, RIFLE, LAND6[i])
	var st := _strat(cfg, _table())
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("sea")  # (10,5) covers for the harpooner
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, st.side_routes(drv, "sea"))) \
		.is_equal(Vector2i(-1, -1))
	var want := Placement.best_cell(cfg, drv, RIFLE, {}, 3)
	assert_int(want.x).is_greater_equal(0)
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(6)
	assert_that(sim.state.towers[5].cell).is_equal(want)


## LT-205 (11): best_cell_on keeps its own cache, keyed by the routes: the bot's shared
## score_cache stays empty through a short-side build, a different side's routes empty the
## cache, and on a tie the first cell in row-major order wins, as best_cell's.
func test_best_cell_on_has_its_own_cache_and_breaks_ties_row_major() -> void:
	var cfg := _side_cfg(_rows(LAND6 + [Vector2i(8, 2), Vector2i(9, 2)]), LSS)
	var sim := _sim(cfg)
	var drv := SimDriver.for_sim(sim)
	var st := _strat(cfg, _table())
	var sea := st.side_routes(drv, "sea")
	var land := st.side_routes(drv, "land")
	var cache := {}
	# (8,2) and (9,2) both see 7 sea route cells: the first in row-major order wins
	assert_int(_exposure(sim, RIFLE, Vector2i(8, 2), SEA)).is_equal(7)
	assert_int(_exposure(sim, RIFLE, Vector2i(9, 2), SEA)).is_equal(7)
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, cache, sea)).is_equal(Vector2i(8, 2))
	assert_bool(cache.has(RIFLE)).is_true()
	var cached: Array = cache[RIFLE]
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, cache, land)).is_not_equal(Vector2i(8, 2))
	assert_bool(cache[RIFLE] == cached).is_false()  # the land routes emptied and refilled it
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	st.act(drv, STRAT, 0, {})
	assert_bool(st.score_cache.is_empty()).is_true()
	assert_bool(st.side_cache.has(RIFLE)).is_true()


# --- LT-206: a short side's build lands on a cell that counts as cover ------------------------

const OFF := Vector2i(5, 5)  ## land side, sea exposure 2 (best 7): not a sea cover cell
const COVER := Vector2i(8, 2)  ## sea side, sea exposure 7 (the best): the one sea cover cell
const SIGNS_ON_SEA: Array[Vector2i] = [Vector2i(9, 2), Vector2i(10, 2)]

## Sea is short (five land riflemen, two elder signs on the sea side count 2 of 5). The two
## elder signs shadow COVER (cast term -2, weight 3: 7 - 6 = 1) but not OFF (2 + 0), so the
## unrestricted best cell on the sea routes is OFF, which is no sea cover; COVER is the only
## sea cover cell. Returns the sim; the strategy is made by the caller.
func _short_sea_board(extra_open := []) -> Simulation:
	var open: Array = LAND6.slice(0, 5) + SIGNS_ON_SEA + [OFF, COVER] + extra_open
	var sim := _sim(_side_cfg(_rows(open), LSS))
	for i in 5:
		_put(sim, RIFLE, LAND6[i])
	for c in SIGNS_ON_SEA:
		_put(sim, SIGN, c)
	return sim


## LT-206 (1): the short side's build stands on a cover cell even when an off-side cell below
## the cover share scores higher (the unrestricted pick, asserted as the precondition).
func test_a_short_side_build_lands_on_a_cover_cell_not_a_higher_scoring_off_side_cell() -> void:
	var sim := _short_sea_board()
	var cfg := sim.config
	var drv := SimDriver.for_sim(sim)
	var st := _strat(cfg, _table())
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("sea")
	var sea := st.side_routes(drv, "sea")
	var cover := st.cover_set(drv, "sea", RIFLE)
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, sea)).is_equal(OFF)  # blind otherwise
	assert_bool(cover.has(OFF)).is_false()
	assert_bool(cover.has(COVER)).is_true()
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(8)
	assert_that(sim.state.towers[7].cell).is_equal(COVER)
	assert_int(st.side_cover(drv, "sea")).is_equal(3)  # two signs and the new rifleman


## LT-206 (2): a non-empty `only` limits best_cell_on's candidates to its cells (a lower
## scoring one wins; a taken one is skipped); an empty one means every cell.
func test_best_cell_on_picks_only_among_the_given_cells() -> void:
	var sim := _short_sea_board([Vector2i(4, 4)])
	var cfg := sim.config
	var drv := SimDriver.for_sim(sim)
	var st := _strat(cfg, _table())
	var sea := st.side_routes(drv, "sea")
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, sea, {})).is_equal(OFF)
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, sea, {Vector2i(4, 4): true})) \
		.is_equal(Vector2i(4, 4))
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, sea, {COVER: true, OFF: true})) \
		.is_equal(OFF)
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, sea,
		{Vector2i(9, 2): true, Vector2i(0, 2): true})).is_equal(Vector2i(-1, -1))  # both taken


## LT-206 (3): cover_set follows the tower type's own range: (10,5) is within the harpooner's
## range 4 of the sea route and at least half the best exposure, but out of the rifleman's 3.
func test_cover_set_follows_the_tower_types_own_range() -> void:
	var cfg := _side_cfg(_rows(LAND6 + [Vector2i(10, 5)]), LSS)
	var drv := SimDriver.for_sim(_sim(cfg))
	var st := _strat(cfg, _table())
	assert_bool(st.cover_set(drv, "sea", "harpooner").has(Vector2i(10, 5))).is_true()
	assert_bool(st.cover_set(drv, "sea", RIFLE).has(Vector2i(10, 5))).is_false()
	assert_bool(st.cover_set(drv, "sea", RIFLE).is_empty()).is_true()
	# asked in the other order too: the cache is keyed by the tower type
	var st2 := _strat(cfg, _table())
	assert_bool(st2.cover_set(drv, "sea", RIFLE).has(Vector2i(10, 5))).is_false()
	assert_bool(st2.cover_set(drv, "sea", "harpooner").has(Vector2i(10, 5))).is_true()


## LT-206 (4): the rifleman's only cover cell is taken (the sea stays short through the
## harpooner's free cover cell (10,5)): best_cell_on gives (-1, -1) and the build still happens,
## on the normal best_cell spot (not skipped).
func test_no_free_cover_cell_falls_back_to_the_normal_best_cell() -> void:
	var sim := _short_sea_board([Vector2i(10, 5)])
	var cfg := sim.config
	var drv := SimDriver.for_sim(sim)
	_put(sim, RIFLE, COVER)
	var st := _strat(cfg, _table())
	assert_str(st.short_side(drv, STRAT, 5)).is_equal("sea")  # 2 signs and 1 rifleman
	var cover := st.cover_set(drv, "sea", RIFLE)
	assert_bool(cover.has(COVER)).is_true()  # a cover cell exists, none is free
	assert_that(Placement.best_cell_on(cfg, drv, RIFLE, {}, st.side_routes(drv, "sea"), cover)) \
		.is_equal(Vector2i(-1, -1))
	var want := Placement.best_cell(cfg, drv, RIFLE, {}, 3)
	assert_int(want.x).is_greater_equal(0)
	sim.state.gold = sim.build_price(RIFLE)
	sim.drain_events()
	var before := sim.state.towers.size()
	st.act(drv, STRAT, 0, {})
	assert_int(sim.state.towers.size()).is_equal(before + 1)
	assert_that(sim.state.towers[before].cell).is_equal(want)
