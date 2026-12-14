class_name BotExposureTest
extends BarricadeTestBase
## LT-182 §1 (docs/design/LT-182-bot-v2.md, LT-18 §8): the bot's exposure score. A cell's
## score is the sum over the next wave's planned routes of exposure(b, route) (cells of the
## route in min_range <= distance <= range_cells); a trunk shared by k routes counts k times.
## On a one-route (v1) map the score equals the old union count, so best_cell is unchanged.
## The score cache is keyed by the planned routes and empties on a re-plan.
##
## TWO (v2, 12x6): two entries, S (0,0) and S (0,4), each with its own branch along row 0 /
## row 4 and down / up column 4, joining a trunk (4,2)..L (11,2). Next-wave groups alternate
## entry_1 / entry_2, so both routes are planned.
##
##   S####.......    row 0  entry_1 branch
##   ....#.......    row 1
##   ....#######L    row 2  trunk
##   ....#.......    row 3
##   S####.......    row 4  entry_2 branch
##   ~~~~~~~~~~~~    row 5  sea

const Placement := preload("res://tools/bot/bot_placement.gd")
const TWO := [
	"S####.......",
	"....#.......",
	"....#######L",
	"....#.......",
	"S####.......",
	"~~~~~~~~~~~~",
]
const RIFLE := "rifleman"


## data/waves.json with every group's route alternating entry_1 / entry_2 within its wave,
## without the shipped `side` and `rift` (LT-198: TWO is a one-front map).
func _two_route_waves() -> Dictionary:
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/waves.json"))
	w["waves"] = w["waves"].slice(10)  # LT-218: the old wave set (shipped waves 11-20)
	for wave: Dictionary in w["waves"]:
		wave.erase("side")
		wave.erase("rift")
		wave.erase("flood")  # LT-236: shipped floods are sea levels; TWO has no heights
		var groups: Array = wave["groups"]
		for gi in groups.size():
			groups[gi]["route"] = "entry_%d" % (gi % 2 + 1)
	return w


## One-route sim with a WaveDirector, in its first BUILD: the one-front lab map with route-less
## waves (one_front_in; load_edited strips the shipped `route` keys), so every group walks the
## default route and the next wave plans exactly one (LT-198: the shipped two-front map plans
## one route per front).
func _one_route_sim() -> Simulation:
	var r := load_edited(func(dir: String) -> void: one_front_in(dir))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return directed(Simulation.new(r.config, 1000))


## Spec oracle: cells of `cells` with lo <= grid.distance(c, p) <= hi.
func _count(grid: GridTopology, c: Vector2i, cells: Array, lo: float, hi: float) -> int:
	var n := 0
	for p: Vector2i in cells:
		if grid.within(grid.centre(c), hi, grid.centre(p)) \
				and not (lo > 0.0 and grid.strictly_within(grid.centre(c), lo, grid.centre(p))):
			n += 1
	return n


## Spec oracle of best_cell scoring with per-cell `score_of(c) -> int`: the highest
## score + CAST_WEIGHT * cast_term over free buildable cells with score > 0, ties to the
## first in the cached (score desc, row-major) order.
func _best_by(cfg: GameConfig, drv: SimDriver, id: String, score_of: Callable) -> Vector2i:
	var list: Array = []
	for c in cfg.map.grid.cells():
		if not cfg.map.is_buildable(c):
			continue
		var s: int = score_of.call(c)
		if s > 0:
			list.append([s, c])
	list.sort_custom(func(a, b): return a[0] > b[0])
	var best := Vector2i(-1, -1)
	var best_score := -1000000
	var snap := drv.board_snapshot()
	for e in list:
		if snap.tower_at(e[1]) != null:
			continue
		var sc: int = e[0] + Placement.CAST_WEIGHT * Placement.cast_term(cfg, drv, id, e[1])
		if sc > best_score:
			best_score = sc
			best = e[1]
	return best


## The pre-LT-182 rule: path cells of planned_route_cells (the union) in the tower's L1 ring.
func _union_best(cfg: GameConfig, drv: SimDriver, id: String) -> Vector2i:
	var lv: TowerDef.Level = cfg.towers[id].levels[0]
	var union := drv.planned_route_cells()
	return _best_by(cfg, drv, id, func(c: Vector2i) -> int:
		return _count(cfg.map.grid, c, union, lv.min_range, lv.range_cells))


## LT-182 §1: the sum over planned routes of the per-route ring count.
func _sum_best(cfg: GameConfig, drv: SimDriver, id: String) -> Vector2i:
	var lv: TowerDef.Level = cfg.towers[id].levels[0]
	var routes := drv.planned_routes()
	return _best_by(cfg, drv, id, func(c: Vector2i) -> int:
		var s := 0
		for r: Dictionary in routes:
			s += _count(cfg.map.grid, c, r["cells"], lv.min_range, lv.range_cells)
		return s)


# --- exposure -----------------------------------------------------------------------------

## §1: exposure counts the cells with min_range <= distance <= range_cells, both bounds
## inclusive (centre distance on the grid).
func test_exposure_counts_the_ring_with_inclusive_bounds() -> void:
	var grid := SquareGrid.new(20, 3)
	var b := Vector2i(0, 0)
	var cells: Array = []
	for x in range(0, 10):
		cells.append(Vector2i(x, 0))  # distances 0..9
	assert_int(Placement.exposure(grid, b, cells, 5.0, 2.0)).is_equal(4)  # 2, 3, 4, 5
	assert_int(Placement.exposure(grid, b, cells, 3.0, 0.0)).is_equal(4)  # 0..3
	assert_int(Placement.exposure(grid, b, cells, 9.0, 9.0)).is_equal(1)
	assert_int(Placement.exposure(grid, b, cells, 1.5, 2.0)).is_equal(0)  # empty ring
	# Off-axis: (3,1) is sqrt(10) ~ 3.16 away, outside range 3.
	assert_int(Placement.exposure(grid, b, [Vector2i(3, 1), Vector2i(2, 2)], 3.0, 0.0)) \
		.is_equal(1)
	assert_int(Placement.exposure(grid, b, [], 9.0, 0.0)).is_equal(0)


## LT-209: the bot counts the cell the sim would fire at: on hex, distance exactly 2 and the
## (3,4) -> (3,7) edge at range 3 are reachable, and the dead zone is strict.
func test_exposure_on_hex_counts_exact_edge_distances_like_the_sim() -> void:
	var g := HexGrid.new(10, 10)
	assert_int(Placement.exposure(g, Vector2i(4, 2), [Vector2i(4, 4)], 7.0, 2.0)).is_equal(1)
	assert_int(Placement.exposure(g, Vector2i(3, 4), [Vector2i(3, 7)], 3.0, 0.0)).is_equal(1)
	assert_int(Placement.exposure(g, Vector2i(3, 4), [Vector2i(3, 8)], 3.0, 0.0)).is_equal(0)
	assert_int(Placement.exposure(g, Vector2i(4, 2), [Vector2i(4, 3)], 7.0, 2.0)).is_equal(0)  # inside


# --- v1 identity --------------------------------------------------------------------------

## §1 v1 identity: a one-route map plans one route equal to the union, and every buildable
## cell's route sum equals its union count for every tower id's ring.
func test_one_route_map_score_equals_the_union_count_per_cell() -> void:
	var sim := _one_route_sim()
	var drv := SimDriver.for_sim(sim)
	var routes := drv.planned_routes()
	assert_int(routes.size()).is_equal(1)
	assert_array(routes[0]["cells"]).is_equal(drv.planned_route_cells())
	var cfg := sim.config
	for id: String in cfg.towers:
		var lv: TowerDef.Level = cfg.towers[id].levels[0]
		for c in cfg.map.grid.cells():
			if not cfg.map.is_buildable(c):
				continue
			var s := 0
			for r: Dictionary in routes:
				s += Placement.exposure(cfg.map.grid, c, r["cells"], lv.range_cells, lv.min_range)
			assert_int(s).override_failure_message("%s at %s" % [id, c]) \
				.is_equal(_count(cfg.map.grid, c, drv.planned_route_cells(), lv.min_range,
					lv.range_cells))


## §1 v1 identity: best_cell returns the union rule's cell for every tower id, on an empty
## board and with towers standing (cast term and taken cells in play).
func test_one_route_map_best_cell_is_the_union_rules_cell_for_every_tower() -> void:
	var sim := _one_route_sim()
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	var cache := {}
	for round in 2:
		for id: String in cfg.towers:
			assert_that(Placement.best_cell(cfg, drv, id, cache)) \
				.override_failure_message("round %d %s" % [round, id]) \
				.is_equal(_union_best(cfg, drv, id))
		sim.state.gold = 100000
		for id: String in ["rifleman", "searchlight", "harpooner"]:
			assert_int(drv.issue("build", [id, _union_best(cfg, drv, id)])).is_equal(R.OK)
		sim.drain_events()


# --- two routes sharing a trunk -------------------------------------------------------------

func _two_sim() -> Simulation:
	var sim := directed(Simulation.new(bconfig(TWO, null, true, _two_route_waves()), SEED))
	assert_int(sim.planned_routes().size()).is_equal(2)
	return sim


## §1: a trunk cell scores once per route (here twice) while a branch cell scores once, so
## the sum picks the trunk-side cell where the union rule picks another.
func test_two_routes_count_a_shared_trunk_once_per_route() -> void:
	var sim := _two_sim()
	var drv := SimDriver.for_sim(sim)
	var cfg := sim.config
	var lv: TowerDef.Level = cfg.towers[RIFLE].levels[0]
	var routes := drv.planned_routes()
	# A cell that sees only trunk cells: its sum is 2x its union count.
	var trunk_side := Vector2i(9, 1)
	var u := _count(cfg.map.grid, trunk_side, drv.planned_route_cells(), lv.min_range, lv.range_cells)
	assert_int(u).is_greater(0)
	var s := 0
	for r: Dictionary in routes:
		s += Placement.exposure(cfg.map.grid, trunk_side, r["cells"], lv.range_cells, lv.min_range)
	assert_int(s).is_equal(2 * u)
	var got := Placement.best_cell(cfg, drv, RIFLE, {})
	assert_that(got).is_equal(_sum_best(cfg, drv, RIFLE))
	# Precondition: the union rule picks a different cell, so the old scorer fails here.
	assert_that(_union_best(cfg, drv, RIFLE)).is_not_equal(got)


# --- score cache --------------------------------------------------------------------------

## §1 cache: a barricade build that re-plans the route (FORK: short branch blocked, the
## next wave detours over the long one) empties the cache; best_cell then scores the new
## routes, equal to a fresh cache's answer, and the key holds the new routes.
func test_a_replan_empties_the_score_cache() -> void:
	var sim := directed(fork_sim())
	var drv := SimDriver.for_sim(sim)
	var cache := {}
	Placement.best_cell(sim.config, drv, RIFLE, cache)
	var before: Array = cache[RIFLE].duplicate(true)
	assert_array(next_cells(sim)).is_equal(short_cells())
	put_barricade(sim, SHORT_MID)
	assert_array(next_cells(sim)).is_equal(long_cells())
	var after := Placement.best_cell(sim.config, drv, RIFLE, cache)
	var fresh := {}
	assert_that(after).is_equal(Placement.best_cell(sim.config, drv, RIFLE, fresh))
	assert_that(after).is_equal(_sum_best(sim.config, drv, RIFLE))
	# The cached scores are the new routes' (a fresh cache's), not the old ones.
	assert_array(cache[RIFLE]).is_equal(fresh[RIFLE])
	assert_array(fresh[RIFLE]).is_not_equal(before)  # precondition: the scores changed
	assert_array(cache[Placement.ROUTE_CELLS_KEY]).is_equal(Placement.route_key(drv))
