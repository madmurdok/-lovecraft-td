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


## §1.2: act's day build lands on best_cell with the table's front_lookahead: CENTRE with
## 3 (shipped), the next-wave cell with 1.
func test_a_day_build_uses_the_tables_front_lookahead() -> void:
	var cfg := _side_cfg(MAIN, LSS)
	var got := {}
	for k in [3, 1]:
		var sim := _sim(cfg)
		var drv := SimDriver.for_sim(sim)
		var want := Placement.best_cell(cfg, drv, RIFLE, {}, k)
		got[k] = want
		sim.state.gold = sim.build_price(RIFLE)
		sim.drain_events()
		_strat(cfg, _table({"front_lookahead": k})).act(drv, STRAT, 0, {})
		assert_int(sim.state.towers.size()).override_failure_message("K %d" % k).is_equal(1)
		assert_that(sim.state.towers[0].cell).override_failure_message("K %d" % k) \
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
