extends RefCounted
## Placement scoring of the bot (LT-15, LT-70 §6; split out of tools/bot_runs.gd by LT-86):
## which free buildable cell a build of tower `id` goes to. Stateless: the config, the sim
## (a SimDriver, LT-147) and the score cache (def id -> Array of [score, cell], best first)
## come from the caller.

## LT-70 §6: path cells one lit/shadowed tower is worth in `best_cell` (tunable).
const CAST_WEIGHT := 3
## LT-109: the score cache entry holding the routes its scores were made for; LT-182: the
## next wave's routes as [[id, cells], ...] (Simulation.planned_routes, compared by value). A
## re-plan with other routes (a new wave, a barricade build, repair or removal) empties the
## cache (def ids are never this key). LT-204: on a two-front map with lookahead K > 1 it holds
## [K, lookahead_terms(sim, K)] instead, so a re-plan of a later wave's routes or another K
## empties it too.
const ROUTE_CELLS_KEY := "@route_cells"
## The "no cell" answer of best_cell, best_cell_on and barricade_cell. LT-208: test `== NO_CELL`,
## never `.x < 0`: hex axial cells are real cells with a negative x.
const NO_CELL := Vector2i(-1, -1)


## The free buildable cell with the highest exposure score, plus CAST_WEIGHT * cast_term;
## ties go to the lowest row-major cell. (-1, -1) when none is free. LT-182 §1 (LT-18 §8): the
## score of cell b is the sum over the next wave's planned routes (Simulation.planned_routes;
## map.path on a v1 map) of exposure(b, route), so a trunk shared by k routes counts k times.
## On a one-route map it equals the LT-109 count over planned_route_cells.
## LT-204 §1.2: `lookahead` K (the caller's front_lookahead; 1 = the rule above). On a
## two-front map with K > 1 the score of b is sum of weight * exposure(b, route) over
## lookahead_terms(sim, K) (waves next .. next+K-1, weights 2^(K-1) .. 1), and the cast term is
## scaled by 2^(K-1) so it keeps its worth relative to the next wave's exposure.
static func best_cell(cfg: GameConfig, sim: SimDriver, id: String, score_cache: Dictionary,
		lookahead := 1) -> Vector2i:
	if cfg.map.two_front and lookahead > 1:
		return _best_cell_ahead(cfg, sim, id, score_cache, lookahead)
	var routes := route_key(sim)
	if not score_cache.has(ROUTE_CELLS_KEY) or score_cache[ROUTE_CELLS_KEY] != routes:
		score_cache.clear()
		score_cache[ROUTE_CELLS_KEY] = routes
	if not score_cache.has(id):
		var rng_cells: float = cfg.towers[id].levels[0].range_cells
		var min_cells: float = cfg.towers[id].levels[0].min_range
		var m := cfg.map
		var list: Array = []
		for c in m.grid.cells():
			if not m.is_buildable(c):
				continue
			var score := 0
			for r: Array in routes:
				score += exposure(m.grid, c, r[1], rng_cells, min_cells)
			if score > 0:
				list.append([score, c])
		list.sort_custom(func(a, b): return a[0] > b[0])  # stable enough: row-major kept
		score_cache[id] = list
	var best := NO_CELL
	var best_score := -1000000
	var snap := sim.board_snapshot()
	for e in score_cache[id]:
		if snap.tower_at(e[1]) != null:
			continue
		var sc: int = e[0] + CAST_WEIGHT * cast_term(cfg, sim, id, e[1])
		if sc > best_score:  # strict: ties keep the cached order (path score, row-major)
			best_score = sc
			best = e[1]
	return best


## LT-204 §1.2: best_cell's two-front path with lookahead `k` > 1 (cache key [k, terms],
## weighted exposure, cast term scaled by the next wave's weight 2^(k-1)). Integers only.
static func _best_cell_ahead(cfg: GameConfig, sim: SimDriver, id: String,
		score_cache: Dictionary, k: int) -> Vector2i:
	var terms := lookahead_terms(sim, k)
	return _best_cell_terms(cfg, sim, id, score_cache, [k, terms], terms, (1 << (k - 1)) * CAST_WEIGHT)


## LT-205: the free buildable cell for a build of `id` scored on `routes` only ([[id, cells],
## ...], e.g. one side's routes of its first wave in the look-ahead window): sum of exposure
## over `routes` plus CAST_WEIGHT * cast_term, ties to the cached order, as best_cell's
## one-wave rule. `cache` is the caller's own (keyed ["side", routes]), not the shared
## score_cache, so the two do not empty each other.
## LT-206: a non-empty `only` (cell -> true) restricts the candidates to those cells (the
## short side's cover cells for `id`, BotStrategies.cover_set), so the build counts as cover;
## (-1, -1) when none of them is free. Empty: every cell, as before.
static func best_cell_on(cfg: GameConfig, sim: SimDriver, id: String, cache: Dictionary,
		routes: Array, only := {}) -> Vector2i:
	return _best_cell_terms(cfg, sim, id, cache, ["side", routes], [[1, routes]], CAST_WEIGHT, only)


## The scoring shared by _best_cell_ahead and best_cell_on: `terms` [[weight, routes], ...];
## `cache` is emptied when its ROUTE_CELLS_KEY entry differs from `key`. Integers only.
## A non-empty `only` skips every cell not in it (the cache keeps all cells).
static func _best_cell_terms(cfg: GameConfig, sim: SimDriver, id: String,
		score_cache: Dictionary, key: Array, terms: Array, cast_weight: int,
		only := {}) -> Vector2i:
	if not score_cache.has(ROUTE_CELLS_KEY) or score_cache[ROUTE_CELLS_KEY] != key:
		score_cache.clear()
		score_cache[ROUTE_CELLS_KEY] = key
	if not score_cache.has(id):
		var rng_cells: float = cfg.towers[id].levels[0].range_cells
		var min_cells: float = cfg.towers[id].levels[0].min_range
		var m := cfg.map
		var list: Array = []
		for c in m.grid.cells():
			if not m.is_buildable(c):
				continue
			var score := 0
			for t: Array in terms:
				var w: int = t[0]
				for r: Array in t[1]:
					score += w * exposure(m.grid, c, r[1], rng_cells, min_cells)
			if score > 0:
				list.append([score, c])
		list.sort_custom(func(a, b): return a[0] > b[0])  # stable enough: row-major kept
		score_cache[id] = list
	var best := NO_CELL
	var best_score := -1000000
	var snap := sim.board_snapshot()
	for e in score_cache[id]:
		if snap.tower_at(e[1]) != null or (not only.is_empty() and not only.has(e[1])):
			continue
		var sc: int = e[0] + cast_weight * cast_term(cfg, sim, id, e[1])
		if sc > best_score:  # strict: ties keep the cached order (path score, row-major)
			best_score = sc
			best = e[1]
	return best


## LT-204 §1.2: [[weight, routes], ...] for j = 0 .. k-1 with weight 1 << (k-1-j) and routes
## sim.upcoming_routes(j) as [[id, cells], ...] (the route_key shape); a j whose wave is past
## the wave table (no routes) is left out.
static func lookahead_terms(sim: SimDriver, k: int) -> Array:
	var out: Array = []
	for j in k:
		var routes: Array = []
		for r: Dictionary in sim.upcoming_routes(j):
			routes.append([r["id"], r["cells"]])
		if not routes.is_empty():
			out.append([1 << (k - 1 - j), routes])
	return out


## LT-182: the next wave's routes as [[id, cells], ...] in route_ids order (the score cache
## key and the routes best_cell and route_fire sum over).
static func route_key(sim: SimDriver) -> Array:
	var out: Array = []
	for r: Dictionary in sim.planned_routes():
		out.append([r["id"], r["cells"]])
	return out


## LT-182 §1 (LT-18 §8): the cells of `cells` a tower on `b` with L1 range `rng` and L1
## min_range `min_rng` reaches: the sim's rule, grid.within(rng) and not strictly inside
## min_rng (LT-209; centre distance in the world frame, the ball of ChokepointMetric._within).
static func exposure(grid: GridTopology, b: Vector2i, cells: Array, rng: float, min_rng: float) -> int:
	var n := 0
	for p: Vector2i in cells:
		if _reaches(grid, b, p, rng, min_rng):
			n += 1
	return n


## LT-209: whether a tower on `b` (range `rng`, dead zone `min_rng`) reaches the centre of `p`;
## the same test as the sim's targeting (grid.within, TowerRules.in_dead_zone).
static func _reaches(grid: GridTopology, b: Vector2i, p: Vector2i, rng: float,
		min_rng: float) -> bool:
	var cp := grid.centre(p)
	var cb := grid.centre(b)
	return grid.within(cb, rng, cp) and not (min_rng > 0.0 and grid.strictly_within(cb, min_rng, cp))


## LT-182 §2: acting real towers (not posts) whose current-level range covers `cell`
## (min_range <= distance <= range_cells): the guns that fire on enemies stalled there.
static func cover(sim: SimDriver, cell: Vector2i) -> int:
	var grid := sim.config.map.grid
	var n := 0
	for t in sim.board_snapshot().towers:
		if t.post or not t.stats.acts():
			continue
		if _reaches(grid, t.cell, cell, t.stats.range_cells, t.stats.min_range):
			n += 1
	return n


## LT-182 §2: the cell the bot barricades, or (-1, -1): among the cells of
## planned_route_cells (route_ids order, then walking order) that can_build_barricade
## accepts and `skip` does not hold (cells whose detour was reverted this run), the one with
## the most cover() when that is at least `min_cover`; ties keep the first candidate.
static func barricade_cell(sim: SimDriver, min_cover: int, skip: Dictionary = {}) -> Vector2i:
	var best := NO_CELL
	var best_cover := -1
	for c in sim.planned_route_cells():
		if skip.has(c) or sim.can_build_barricade(c) != SimCommand.CommandResult.OK:
			continue
		var n := cover(sim, c)
		if n >= min_cover and n > best_cover:
			best_cover = n
			best = c
	return best


## LT-247 §2.1: the cell the bot dams on a sea-level flood eve, or NO_CELL: among the cells of
## the day's flood_forecast (take order, sea first) that can_build_barricade accepts, the one
## whose barricade keeps the most cells dry, saved(c) = flood_forecast.size() minus the size of
## SimDriver.flood_preview_if_barricade(c), when that is at least `min_saved`; ties keep the
## first candidate. NO_CELL when the next wave has no sea-level flood (flood_level 0). The flood
## rule stays in the sim (LT-147 B): the what-if is the driver's query. `full`: the board is at
## the sim's barricade cap and the caller frees a slot first, so a BARRICADE_CAP refusal (every
## cell check passed, can_build_barricade's order) counts as accepted too.
static func dam_cell(sim: SimDriver, min_saved: int, full := false) -> Vector2i:
	var snap := sim.board_snapshot()
	if snap.flood_level <= 0:
		return NO_CELL
	var total := snap.flood_forecast.size()
	var best := NO_CELL
	var best_saved := -1
	for c in snap.flood_forecast:
		var r := sim.can_build_barricade(c)
		if r != SimCommand.CommandResult.OK \
				and not (full and r == SimCommand.CommandResult.BARRICADE_CAP):
			continue
		var saved := total - sim.flood_preview_if_barricade(c).size()
		if saved >= min_saved and saved > best_saved:
			best_saved = saved
			best = c
	return best


## LT-182 §2: tower-cells of fire the next wave walks: the sum over acting real towers t and
## planned routes r of exposure(t.cell, r) with t's current-level range. The barricade
## revert check compares it before and after a build.
static func route_fire(sim: SimDriver) -> int:
	var grid := sim.config.map.grid
	var routes := route_key(sim)
	var total := 0
	for t in sim.board_snapshot().towers:
		if t.post or not t.stats.acts():
			continue
		for r: Array in routes:
			total += exposure(grid, t.cell, r[1], t.stats.range_cells, t.stats.min_range)
	return total


## LT-70 §6: how many towers on the board a build of `id` at `cell` would put on the right
## side of the light/shadow. A caster (level 0 flags): +1 per firing tower in its radius that
## it helps (light: mundane, shadow: occult), -1 per one it hurts. A firing tower: +1 per
## caster in range that helps it, -1 per one that hurts it. Read from the config flags, so a
## variant without casts_* gives 0 and today's placement.
static func cast_term(cfg: GameConfig, sim: SimDriver, id: String, cell: Vector2i) -> int:
	var def: TowerDef = cfg.towers[id]
	var s: TowerDef.Level = def.levels[0]
	var term := 0
	if s.casts_light() or s.casts_shadow():
		for o in sim.board_snapshot().towers:
			var o_mundane: bool = o.def.kind == "mundane"
			if o.stats.acts() and sim.light_covers(cell, s.range_cells, o.centre):
				if s.casts_light():
					term += 1 if o_mundane else -1
				if s.casts_shadow():
					term += -1 if o_mundane else 1
	if s.acts():
		# Casters on the board covering the cell (LT-76: Simulation.light_at counts them).
		var light := sim.light_at(sim.config.map.grid.centre(cell))
		var sign_ := 1 if def.kind == "mundane" else -1
		term += sign_ * int(light["light_casters"])
		term -= sign_ * int(light["shadow_casters"])
	return term


## LT-70: true when a shadow caster on the board covers the centre of `cell`.
static func in_shadow_radius(sim: SimDriver, cell: Vector2i) -> bool:
	return int(sim.light_at(sim.config.map.grid.centre(cell))["shadow_casters"]) > 0
