class_name ChokepointMetric
extends RefCounted
## LT-18 §8 chokepoint metric (LT-130 §4), pure static. Inputs: a GenMap, its route field
## with no barricades, MapGenParams thresholds. `routes` = one Array[Vector2i] per entry
## (entry ... L, from RouteField.route); "buildable" = ISLAND. Route positions are indexes
## into a route; lengths are in steps (route cells - 1). The only float is R in the range
## test within(): centre distance <= R, computed from integer cell deltas.
## LT-141 §2: the chokepoint unit is a channel segment (SegmentGraph): a chokepoint segment of a
## route holds at least one chokepoint cell; its representative is that cell nearest the entry.

## detour_deltas value of a chokepoint whose barricade leaves no way around (a cut cell).
const CUT := -1
## detour_deltas value of a chokepoint segment C5 did not measure (it stopped at a qualifying one).
const SKIPPED := -2


## Per map: what the report tool prints (LT-18 §8 "report per map"). Per-route arrays are in
## entry order (GenMap.entries).
class MetricReport extends RefCounted:
	var passed := false
	var reasons := PackedStringArray()  ## failed rule codes, "C1" .. "C7" (S1/S2 from the generator)
	var details := PackedStringArray()  ## one "<code>: ..." line per finding
	var routes: Array = []  ## Array[Vector2i] per entry
	var lengths: Array[int] = []  ## steps per route
	var segments: Array = []  ## Array[int] per route: the segment ids it passes, in route order
	var chokepoints: Array = []  ## Array[Vector2i] per route: chokepoint segment representatives
	var choke_cells: Array[int] = []  ## chokepoint cells per route (the LT-130 cell-level count)
	var spaced: Array[int] = []  ## C1: representatives spaced >= S apart, greedy from the entry
	var max_blind: Array[int] = []  ## C2
	var detour_deltas: Array = []  ## C5: Array[int] per route, aligned with chokepoints; CUT, SKIPPED
	var cut_share_pct: Array[int] = []  ## per route: cut (bridge) segments among those outside the trunk and entry stub, -1 = none
	var shared_share_pct := -1  ## C3: -1 = n/a (one entry)
	var last_shared := GenMap.NO_CELL  ## C3: route 0's chokepoint cell in the common last segment
	var c5_builds := 0  ## C5 route fields built for this map (one per measured segment)

	func fail(code: String, detail: String) -> void:
		if not reasons.has(code):
			reasons.append(code)
		details.append("%s: %s" % [code, detail])


## The whole §8 check of `m`. `field` is the barricade-free route field (built when null).
## An entry the field does not reach is reported "S1" and the rules are skipped.
static func evaluate(m: GenMap, p: MapGenParams, field: RouteField = null) -> MetricReport:
	var rep := MetricReport.new()
	if field == null:
		field = RouteField.build(m)
	for e in m.entries:
		var r := field.route(e)
		if r.is_empty():
			rep.fail("S1", "entry %s does not reach L" % _txt(m, e))
		rep.routes.append(r)
	if not rep.reasons.is_empty() or m.entries.is_empty():
		if m.entries.is_empty():
			rep.fail("S2", "no entry")
		return rep
	var graph := SegmentGraph.build(m)
	var discs := disc_table(m, rep.routes, p.tower_range, graph.adj)
	var all_open := PackedByteArray()
	all_open.resize(graph.segments.size())
	all_open.fill(1)
	var cut := graph.bridges(all_open)
	var chokes_pos: Array = []
	var c5_cache := {}
	for ri in rep.routes.size():
		var r: Array[Vector2i] = rep.routes[ri]
		rep.lengths.append(r.size() - 1)
		var pos := chokepoints(m, r, discs, exposures(m, r, discs), p)
		chokes_pos.append(pos)
		rep.choke_cells.append(pos.size())
		var segs := route_segments(graph, r)
		var ids: Array[int] = []
		for k in segs:
			ids.append(graph.segments[k].id)
		rep.segments.append(ids)
		rep.cut_share_pct.append(cut_share(m, graph, segs, cut))
		var reps := choke_segments(graph, r, pos)
		var cells: Array[Vector2i] = []
		for i in reps:
			cells.append(r[i])
		rep.chokepoints.append(cells)
		rep.spaced.append(c1_spaced(reps, p.c1_s))
		rep.max_blind.append(c2_max_blind(m, r, discs))
		rep.detour_deltas.append(c5_detours(m, field, r, reps, c5_cache, p.c5_d, graph))
	rep.c5_builds = c5_cache.size()
	# C1 .. C7 in code order, so reasons come out sorted
	for ri in rep.routes.size():
		if rep.spaced[ri] < p.c1_m:
			rep.fail("C1", "route %d has %d chokepoint segments spaced >= %d (need %d)"
				% [ri, rep.spaced[ri], p.c1_s, p.c1_m])
	for ri in rep.routes.size():
		if rep.max_blind[ri] > p.c2_g:
			rep.fail("C2", "route %d blind for %d cells (max %d)" % [ri, rep.max_blind[ri], p.c2_g])
	var c3 := c3_convergence(m, rep.routes, chokes_pos, field, p, graph)
	rep.shared_share_pct = c3["share_pct"]
	rep.last_shared = c3["last_shared"]
	if not c3["ok"]:
		rep.fail("C3", c3["detail"])
	if not c4_lengths(rep.lengths, p):
		rep.fail("C4", "lengths %s outside [%d, %d] or ratio over %d %%"
			% [rep.lengths, p.c4_lmin, p.lmax(), p.c4_ratio_pct])
	for ri in rep.routes.size():
		if not c5_passes(rep.detour_deltas[ri], p.c5_d):
			rep.fail("C5", "route %d detours %s (need one finite >= %d)"
				% [ri, rep.detour_deltas[ri], p.c5_d])
	for ri in rep.routes.size():
		if not c6_floor_room(rep.routes[ri], field, p):
			rep.fail("C6", "route %d has no cell at cost >= %d cells"
				% [ri, p.floor_cells + p.c6_extra])
	var hidden := c7_clickable(m, p)
	if not hidden.is_empty():
		rep.fail("C7", "%d buildable cells under the HUD or L, first %s"
			% [hidden.size(), _txt(m, hidden[0])])
	rep.passed = rep.reasons.is_empty()
	return rep


## exposure(b, r): route cells of `route` whose centre lies within `r` of b's centre.
static func exposure(grid: GridTopology, b: Vector2i, route: Array[Vector2i], r: float) -> int:
	var n := 0
	var hex := grid.kind() == "hex"
	for c in route:
		if _within(hex, c - b, r):
			n += 1
	return n


## The buildable cells within `r` of `cell`, as grid indexes ascending. LT-141 §2.4: ball
## enumeration, a BFS from `cell` over neighbours() up to floor(1.5 r) steps (a hex disc needs
## <= 1.16 r, a square one <= 1.42 r), each cell kept when ISLAND and within(). `adj` is
## SegmentGraph.neighbour_table(m.grid) when the caller has it (built when empty).
static func disc(m: GenMap, cell: Vector2i, r: float,
		adj: Array[PackedInt64Array] = []) -> PackedInt64Array:
	var g := m.grid
	var hex := g.kind() == "hex"
	var cells := g.cells()
	var depth := floori(1.5 * r)
	var start := g.index(cell)
	var ring := PackedInt64Array([start])
	var seen := {start: true}  # lookup only
	var out := PackedInt64Array()
	for step in depth + 1:
		var next := PackedInt64Array()
		for i in ring:
			var b := cells[i]
			if m.is_buildable(b) and _within(hex, cell - b, r):
				out.append(i)
			if step == depth:
				continue
			if adj.is_empty():
				for nb in g.neighbours(b):
					var j := g.index(nb)
					if not seen.has(j):
						seen[j] = true
						next.append(j)
			else:
				for j in adj[i]:
					if not seen.has(j):
						seen[j] = true
						next.append(j)
		ring = next
	out.sort()
	return out


## Whether b's centre lies within `r` of a's centre, from integer cell deltas (LT-130/S20):
## absolute float32 centres rounded differently per row and dropped ring-3 hex corners on some
## rows. Hex centres are (q + r/2, r * sqrt(3)/2) with neighbours 1 apart, so
## 4 * d^2 = (2 dq + dr)^2 + 3 dr^2, an exact integer; square centres are (x, y), d^2 = dx^2 + dy^2.
static func within(grid: GridTopology, a: Vector2i, b: Vector2i, r: float) -> bool:
	return _within(grid.kind() == "hex", b - a, r)


static func _within(hex: bool, d: Vector2i, r: float) -> bool:
	if hex:
		var u := 2 * d.x + d.y
		return u * u + 3 * d.y * d.y <= 4.0 * r * r
	return d.x * d.x + d.y * d.y <= r * r


## disc() of every route cell, by grid index (null for cells on no route); once per map.
static func disc_table(m: GenMap, routes: Array, r: float,
		adj: Array[PackedInt64Array] = []) -> Array:
	var nb := adj if not adj.is_empty() else SegmentGraph.neighbour_table(m.grid)
	var table := []
	table.resize(m.grid.cell_count())
	for route: Array[Vector2i] in routes:
		for c in route:
			var i := m.grid.index(c)
			if table[i] == null:
				table[i] = disc(m, c, r, nb)
	return table


## exposure(b, route) for every buildable b, by grid index (0 elsewhere), from the discs:
## the range test is symmetric, so b sees route cell c iff b is in disc(c).
static func exposures(m: GenMap, route: Array[Vector2i], discs: Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	out.resize(m.grid.cell_count())
	for c in route:
		for b: int in discs[m.grid.index(c)]:
			out[b] += 1
	return out


## Route positions that are chokepoints: a CHANNEL cell (a barricade may stand there; ENTRY
## and L are not candidates) with at least K buildable cells in its disc whose exposure to
## this route is >= E.
static func chokepoints(m: GenMap, route: Array[Vector2i], discs: Array,
		expo: PackedInt64Array, p: MapGenParams) -> PackedInt64Array:
	var out := PackedInt64Array()
	for i in route.size():
		var c := route[i]
		if m.kind_at(c) != GenMap.Terrain.CHANNEL:
			continue
		var k := 0
		for b: int in discs[m.grid.index(c)]:
			if expo[b] >= p.choke_e:
				k += 1
		if k >= p.choke_k:
			out.append(i)
	return out


## Segment numbers `route` passes, in route order (node cells skipped; a thin network passes
## each segment in one run).
static func route_segments(graph: SegmentGraph, route: Array[Vector2i]) -> PackedInt64Array:
	var out := PackedInt64Array()
	for c in route:
		var k := graph.seg_of(c)
		if k != SegmentGraph.NONE and (out.is_empty() or out[out.size() - 1] != k):
			out.append(k)
	return out


## One representative per chokepoint segment: of the chokepoint `positions` (ascending, from
## the entry), the first in each segment; positions on node cells are skipped (junction cells
## belong to their node, never a chokepoint).
static func choke_segments(graph: SegmentGraph, route: Array[Vector2i],
		positions: PackedInt64Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	var seen := {}  # lookup only: segment numbers taken
	for i in positions:
		var k := graph.seg_of(route[i])
		if k == SegmentGraph.NONE or seen.has(k):
			continue
		seen[k] = true
		out.append(i)
	return out


## §1.4 cut share of one route: bridge segments of the network (`cut`, by segment number) among
## the route's segments outside the trunk (GenMap.trunk cells; the last segment when the map has
## no trunk, a fixture) and the entry stub (its first segment), in percent; -1 when none remain.
@warning_ignore("integer_division")
static func cut_share(m: GenMap, graph: SegmentGraph, segs: PackedInt64Array,
		cut: PackedByteArray) -> int:
	var trunk := {}  # lookup only: segment numbers on the trunk
	for c in m.trunk:
		var k := graph.seg_of(c)
		if k != SegmentGraph.NONE:
			trunk[k] = true
	if m.trunk.is_empty() and not segs.is_empty():
		trunk[segs[segs.size() - 1]] = true
	var n := 0
	var cuts := 0
	for i in range(1, segs.size()):
		if trunk.has(segs[i]):
			continue
		n += 1
		cuts += cut[segs[i]]
	return -1 if n == 0 else cuts * 100 / n


## C1: how many chokepoints are spaced >= `s` route cells apart, taken greedily from the
## entry end (positions ascending). Passes when >= M.
static func c1_spaced(positions: PackedInt64Array, s: int) -> int:
	var n := 0
	var last := -1
	for i in positions:
		if n == 0 or i - last >= s:
			n += 1
			last = i
	return n


## C2: the longest run of consecutive route cells with no buildable cell within R.
static func c2_max_blind(m: GenMap, route: Array[Vector2i], discs: Array) -> int:
	var best := 0
	var run := 0
	for c in route:
		var d: PackedInt64Array = discs[m.grid.index(c)]
		if d.is_empty():
			run += 1
			best = maxi(best, run)
		else:
			run = 0
	return best


## C3 (LT-141 §2.1): per route, the chokepoint segment nearest L that holds a chokepoint cell at
## field cost >= floor_cells (`chokes`: chokepoint cell positions per route; node cells do not
## count); every route must name the same segment, and the cells common to every route must be
## at most c3_share_pct of the shortest route's cells. One route: n/a, passes, share_pct -1.
## `graph` is SegmentGraph.build(m) (built when null). Returns {ok: bool, last_shared: Vector2i
## (route 0's cell of that segment), share_pct: int, detail: String}.
@warning_ignore("integer_division")
static func c3_convergence(m: GenMap, routes: Array, chokes: Array, field: RouteField,
		p: MapGenParams, graph: SegmentGraph = null) -> Dictionary:
	var out := {"ok": true, "last_shared": GenMap.NO_CELL, "share_pct": -1, "detail": "n/a"}
	if routes.size() < 2:
		return out
	if graph == null:
		graph = SegmentGraph.build(m)
	var floor_cost := p.floor_cells * SimTime.UNITS_PER_CELL
	var lasts: Array[Vector2i] = []
	var last_segs := PackedInt64Array()
	for ri in routes.size():
		var r: Array[Vector2i] = routes[ri]
		var best := GenMap.NO_CELL
		var best_cost := -1
		for i: int in chokes[ri]:
			var c := field.cost_at(r[i])
			if graph.seg_of(r[i]) != SegmentGraph.NONE and c >= floor_cost \
					and (best_cost < 0 or c < best_cost):
				best = r[i]
				best_cost = c
		lasts.append(best)
		last_segs.append(SegmentGraph.NONE if best == GenMap.NO_CELL else graph.seg_of(best))
	var count := PackedInt64Array()
	count.resize(m.grid.cell_count())
	var shortest := -1
	for r: Array[Vector2i] in routes:
		for c in r:
			count[m.grid.index(c)] += 1
		if shortest < 0 or r.size() < shortest:
			shortest = r.size()
	var common := 0
	for v in count:
		if v == routes.size():
			common += 1
	out["share_pct"] = common * 100 / shortest
	var same := last_segs[0] != SegmentGraph.NONE
	for k in last_segs:
		same = same and k == last_segs[0]
	if same:
		out["last_shared"] = lasts[0]
	var share_ok := common * 100 <= shortest * p.c3_share_pct
	out["ok"] = same and share_ok
	var names := PackedStringArray()
	for c in lasts:
		names.append("none" if c == GenMap.NO_CELL else _txt(m, c))
	out["detail"] = "last chokepoint segments before the floor at [%s], shared %d of %d cells" \
		% [", ".join(names), common, shortest]
	return out


## C4: every length in [c4_lmin, lmax()] (c4_lmax_square on square), and longest * 100 <= shortest * c4_ratio_pct.
static func c4_lengths(lengths: Array[int], p: MapGenParams) -> bool:
	if lengths.is_empty():
		return false
	var lo: int = lengths.min()
	var hi: int = lengths.max()
	return lo >= p.c4_lmin and hi <= p.lmax() and hi * 100 <= lo * p.c4_ratio_pct


## C5: per chokepoint (segment representative) of `route`, the extra cells the route's entry
## walks when a barricade (a wall in P1) stands there: (cost with it blocked - cost) in cells,
## CUT when the entry no longer reaches L. Aligned with `positions`. With `stop_at_d` >= 0 it
## stops at the first qualifying one (a finite detour >= stop_at_d; LT-141 Q2: a cut does not
## qualify), walking from the L end, and leaves the others SKIPPED; with -1 it measures all.
## `cache` maps a key to its blocked field (lookup only), shared by the routes of one map: the
## segment id when `graph` is given and the cell is on a segment (in a thin network every cell of
## a segment gives the same field), else the cell's grid index.
@warning_ignore("integer_division")
static func c5_detours(m: GenMap, field: RouteField, route: Array[Vector2i],
		positions: PackedInt64Array, cache: Dictionary, stop_at_d := -1,
		graph: SegmentGraph = null) -> Array[int]:
	var out: Array[int] = []
	out.resize(positions.size())
	out.fill(SKIPPED)
	var entry := route[0]
	var base := field.cost_at(entry)
	for k in range(positions.size() - 1, -1, -1):
		var cell := route[positions[k]]
		var key := m.grid.index(cell)
		if graph != null and graph.seg_of(cell) != SegmentGraph.NONE:
			key = graph.segments[graph.seg_of(cell)].id
		if not cache.has(key):
			var wall: Array[Vector2i] = [cell]
			cache[key] = RouteField.build(m, wall)
		var blocked: RouteField = cache[key]
		var c := blocked.cost_at(entry)
		out[k] = CUT if c == RouteField.UNREACHED else (c - base) / SimTime.UNITS_PER_CELL
		if stop_at_d >= 0 and out[k] != CUT and out[k] >= stop_at_d:
			break
	return out


## C5, owner decision on LT-141 Q2 ("Нужен конечный обход >= D"): the route has at least one
## chokepoint segment where a barricade forces a finite detour >= D; cuts are allowed but do not
## count. The other segments are unconstrained.
static func c5_passes(deltas: Array[int], d: int) -> bool:
	for v in deltas:
		if v != CUT and v != SKIPPED and v >= d:
			return true
	return false


## C6: some cell of `route` is at field cost >= floor_cells + c6_extra cells.
static func c6_floor_room(route: Array[Vector2i], field: RouteField, p: MapGenParams) -> bool:
	var need := (p.floor_cells + p.c6_extra) * SimTime.UNITS_PER_CELL
	for c in route:
		if field.cost_at(c) >= need:
			return true
	return false


## C7 (P1 proxy until LT-64): the ISLAND cells hidden from a click, those in the top
## c7_hud_rows text rows or within c7_l_cover steps of L, ascending index. Empty passes.
static func c7_clickable(m: GenMap, p: MapGenParams) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in m.grid.cells():
		if not m.is_buildable(c):
			continue
		if m.grid.text_of(c).y < p.c7_hud_rows or m.grid.steps(c, m.lighthouse) <= p.c7_l_cover:
			out.append(c)
	return out


static func _txt(m: GenMap, c: Vector2i) -> String:
	var t := m.grid.text_of(c)
	return "(%d,%d)" % [t.x, t.y]
