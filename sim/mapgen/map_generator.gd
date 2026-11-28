class_name MapGenerator
extends RefCounted
## LT-141 (LT-18 §9 option a, island-first): islands -> 1-cell channel mesh -> required network
## -> share close -> metric -> retry. Pure: one MapRng per attempt, seeded map_seed * 1000 +
## attempt; draws in the pinned order of docs/design/LT-141-island-generator.md §1.2; candidates
## in ascending grid.index or node / segment number; Dictionaries for lookups only, never
## iterated. Everything goes through GridTopology (G10), grids via GridFactory.

const T := GenMap.Terrain
## Reject codes in report order: structural, then the §8 rules.
const REASON_ORDER: PackedStringArray = ["S1", "S2", "S3", "S4", "S5", "S6", "C1", "C2", "C3",
	"C4", "C5", "C6", "C7"]
const NONE := SegmentGraph.NONE


## What generate() hands back. Never a failing map: `map` is null when the cap was hit.
class GenResult extends RefCounted:
	var map: GenMap  ## the accepted map, or null at the attempt cap
	var report: ChokepointMetric.MetricReport  ## of the accepted map (of the last attempt on failure)
	var attempts := 0  ## 1 + rejected attempts (attempt_cap on failure)
	var rejects: Array[PackedStringArray] = []  ## reason codes per rejected attempt, in order
	var error := ""  ## "" or "attempt cap 50 reached (seed 17): C1 x41, C5 x9"


## Attempts 0, 1, ... of `map_seed` until one passes the metric or attempt_cap ran. Params
## failing MapGenParams.check() give map null, attempts 0 and error "params: ...".
static func generate(map_seed: int, params: MapGenParams = null) -> GenResult:
	var p: MapGenParams = params if params != null else MapGenParams.default_preset()
	var res := GenResult.new()
	var bad := p.check()
	if not bad.is_empty():
		res.error = "params: " + "; ".join(bad)
		return res
	for a in p.attempt_cap:
		var m := attempt(MapRng.attempt_seed(map_seed, a), p)
		var rep := check(m, p)
		res.attempts = a + 1
		res.report = rep
		if rep.passed:
			res.map = m
			return res
		res.rejects.append(rep.reasons)
	res.error = cap_error(res, p, map_seed)
	return res


## The error of a run that hit the cap: "attempt cap N reached (seed S): C1 x41, C5 x9".
static func cap_error(res: GenResult, p: MapGenParams, map_seed: int) -> String:
	var hist := PackedStringArray()
	for code in REASON_ORDER:
		var n := 0
		for r in res.rejects:
			if r.has(code):
				n += 1
		if n > 0:
			hist.append("%s x%d" % [code, n])
	return "attempt cap %d reached (seed %d): %s" % [p.attempt_cap, map_seed, ", ".join(hist)]


## The structural checks, then the §8 metric (§1.2 step 12): S4 (no L), S2 (fewer entries placed
## than drawn), S1 / S5 / S6 from the layout (GenMap.layout_error), S3 (not thin), then the field
## and the metric (S1 there: an entry does not reach L). A structural reject skips the metric.
static func check(m: GenMap, p: MapGenParams) -> ChokepointMetric.MetricReport:
	var code := m.layout_error.substr(0, 2)
	if code != "S4" and (m.entries.is_empty() or m.entries.size() < m.entries_drawn):
		var rep := ChokepointMetric.MetricReport.new()
		rep.fail("S2", "%d of %d entries placed" % [m.entries.size(), m.entries_drawn])
		return rep
	if m.layout_error != "":
		var rep := ChokepointMetric.MetricReport.new()
		rep.fail(code, m.layout_error.substr(4))
		return rep
	var thick := SegmentGraph.thin_violations(m)
	if not thick.is_empty():
		var rep := ChokepointMetric.MetricReport.new()
		rep.fail("S3", "%d cells not thin, first %s" % [thick.size(), m.grid.text_of(thick[0])])
		return rep
	return ChokepointMetric.evaluate(m, p, RouteField.build(m))


## One attempt, no metric (§1.2 steps 1-11). A layout that cannot go on stops early with
## GenMap.layout_error set (or with too few entries placed: S2).
static func attempt(attempt_seed_value: int, p: MapGenParams) -> GenMap:
	var rng := MapRng.new(attempt_seed_value)
	var m := GenMap.blank(p.grid_kind, p.width, p.height)  # 1. all ISLAND
	var g := m.grid
	var adj := SegmentGraph.neighbour_table(g)
	# 2. sea band: per text row (cells() is row-major), depth cells from the east edge
	var depth := PackedInt64Array()
	depth.resize(p.height)
	for c in g.cells():
		var t := g.text_of(c)
		if t.x == 0:
			depth[t.y] = rng.randi_range(p.sea_min, p.sea_max)
		if t.x >= p.width - depth[t.y]:
			m.set_kind(c, T.SEA)
	var seeds := _island_seeds(m, rng, p, adj)  # 3.
	var region := _regions(m, adj, seeds)  # 4.
	var touch := _touch_table(adj)
	_mesh(m, touch, region)  # 5a.
	_fit_island_sizes(m, p, adj, touch)  # 5b.
	_keep_main_channel(m, adj)  # 5c.
	var all_channel := PackedInt64Array()
	for i in g.cell_count():
		if m.terrain[i] == T.CHANNEL:
			all_channel.append(i)
	_thin(m, adj, all_channel)  # 6.
	if not _terminals(m, rng, p, adj):  # 7.
		return m
	var sg := SegmentGraph.build(m)  # 8.
	var weights := PackedInt64Array()
	for s in sg.segments:
		weights.append(s.cells.size() * (100 + rng.randi_range(0, p.route_jitter_pct)))
	var req := _required(m, rng, p, sg, weights)  # 9.
	if m.layout_error != "":
		return m
	_close(m, rng, p, sg, req)  # 10.
	for c in g.cells():  # 11. the C7 zone (P1 proxy) becomes ROCK
		if m.kind_at(c) == T.ISLAND and (g.text_of(c).y < p.c7_hud_rows
				or g.steps(c, m.lighthouse) <= p.c7_l_cover):
			m.set_kind(c, T.ROCK)
	return m


## Step 3, dart throwing: the pool is the land cells in ascending index; draw one, append it,
## drop the pool cells within island_spacing - 1 steps of it; until the pool is empty. Returns
## the seed cells (grid indexes) in draw order.
static func _island_seeds(m: GenMap, rng: MapRng, p: MapGenParams,
		adj: Array[PackedInt64Array]) -> PackedInt64Array:
	var pool := PackedInt64Array()
	for i in m.grid.cell_count():
		if m.terrain[i] == T.ISLAND:
			pool.append(i)
	var seeds := PackedInt64Array()
	while not pool.is_empty():
		var s := pool[rng.pick(pool.size())]
		seeds.append(s)
		for c in _ball(adj, s, p.island_spacing - 1):
			var at := pool.bsearch(c)
			if at < pool.size() and pool[at] == c:
				pool.remove_at(at)
	return seeds


## The cells within `radius` steps of `start` (BFS over neighbours), as grid indexes.
static func _ball(adj: Array[PackedInt64Array], start: int, radius: int) -> PackedInt64Array:
	var out := PackedInt64Array([start])
	var dist := {start: 0}  # lookup only
	var head := 0
	while head < out.size():
		var cur := out[head]
		head += 1
		var d: int = dist[cur]
		if d >= radius:
			continue
		for j in adj[cur]:
			if not dist.has(j):
				dist[j] = d + 1
				out.append(j)
	return out


## Step 4: multi-source BFS over land from the seeds in draw order (FIFO, neighbours() order);
## region id = the seed's draw index, -1 on SEA.
static func _regions(m: GenMap, adj: Array[PackedInt64Array], seeds: PackedInt64Array) \
		-> PackedInt64Array:
	var region := PackedInt64Array()
	region.resize(m.grid.cell_count())
	region.fill(-1)
	var queue := PackedInt64Array()
	for r in seeds.size():
		region[seeds[r]] = r
		queue.append(seeds[r])
	_flood(m, adj, region, queue)
	return region


## BFS from `queue` (cells already labelled) into unlabelled (-1) land cells, FIFO.
static func _flood(m: GenMap, adj: Array[PackedInt64Array], region: PackedInt64Array,
		queue: PackedInt64Array) -> void:
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for j in adj[cur]:
			if region[j] < 0 and m.terrain[j] != T.SEA:
				region[j] = region[cur]
				queue.append(j)


## The cells each cell touches for the mesh rule: its neighbours, then (in neighbours() order of
## the pair) every cell that meets it at a corner only, i.e. shares with it two neighbours that
## are not adjacent to each other. Square: the 4 diagonals; hex: none (two neighbours of a hex
## cell sharing another cell are adjacent). Without the corner cells a square boundary has
## diagonal-only steps and the mesh is not 4-connected.
static func _touch_table(adj: Array[PackedInt64Array]) -> Array[PackedInt64Array]:
	var out: Array[PackedInt64Array] = []
	for i in adj.size():
		var row := adj[i].duplicate()
		for a in adj[i]:
			for b in adj[i]:
				if b <= a or adj[a].has(b):
					continue
				for x in adj[a]:
					if x != i and adj[b].has(x) and not row.has(x):
						row.append(x)
		out.append(row)
	return out


## Step 5a, the mesh rule (the LT-130 boundary rule, now walkable): a land cell touching (see
## _touch_table) a lower-numbered region is CHANNEL, every other land cell ISLAND.
static func _mesh(m: GenMap, touch: Array[PackedInt64Array], region: PackedInt64Array) -> void:
	for i in m.grid.cell_count():
		if m.terrain[i] == T.SEA:
			continue
		var k := T.ISLAND
		for j in touch[i]:
			if region[j] >= 0 and region[j] < region[i]:
				k = T.CHANNEL
				break
		m.terrain[i] = k


## Step 5b (no draws), on the islands themselves (ISLAND components), never on whole regions: at
## most size_rounds rounds; a round first fits every island under island_min (ascending first
## cell; _merge_small, uncapped), then splits every island over island_max (ascending first cell,
## on the islands after the merges; _split_big); it stops early when a round changes nothing.
## A final pass fits the islands still under island_min with merges capped at island_max (else
## they dissolve), so a split piece never merges back into an island over the cap. A change that
## would split the channel network (more CHANNEL components than before) is undone.
static func _fit_island_sizes(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array]) -> void:
	for rnd in p.size_rounds:
		var changed := _fit_small(m, p, adj, touch, 0)
		var parts := _channel_parts(m, adj)
		for comp in _land_components(m, adj):
			if comp.size() > p.island_max:
				var r := _split_big(m, adj, touch, comp, parts)
				if r >= 0:
					parts = r
					changed = true
		if not changed:
			break
	_fit_small(m, p, adj, touch, p.island_max)


## One pass of _merge_small over every island under island_min, ascending first cell, with merges
## capped at `cap` cells (0: no cap). True when anything changed.
static func _fit_small(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array], cap: int) -> bool:
	var changed := false
	var comps := _land_components(m, adj)
	var label := PackedInt64Array()
	label.resize(m.grid.cell_count())
	label.fill(-1)
	for k in comps.size():
		for i in comps[k]:
			label[i] = k
	var alive := _bytes(comps.size(), 1)
	var parts := _channel_parts(m, adj)
	for k in comps.size():
		if alive[k] == 1 and comps[k].size() < p.island_min:
			var r := _merge_small(m, adj, touch, comps, label, alive, k, parts, cap)
			if r >= 0:
				parts = r
				changed = true
	return changed


## Fits the small island `k`: merges it into a neighbouring island `d`, smallest first (ties by
## the lowest first cell), by turning ISLAND every bridge cell: a CHANNEL cell adjacent to both
## islands whose touching ISLAND cells all belong to `k` or `d` (so no third island joins). A
## merge that splits the channel network, or (cap > 0) gives more than `cap` cells, is skipped and
## the next `d` is tried. With no merge left,
## the island dissolves into CHANNEL when it is adjacent to the channel network (step 6 thins the
## blob to ROCK; no ring is left around it). Returns the new CHANNEL component count, or -1 when
## nothing changed.
static func _merge_small(m: GenMap, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array], comps: Array[PackedInt64Array], label: PackedInt64Array,
		alive: PackedByteArray, k: int, parts: int, cap: int) -> int:
	# bridges per neighbouring island, cells in ascending index
	var targets := PackedInt64Array()
	var bridges: Array[PackedInt64Array] = []
	var near_channel := false
	var cand := PackedInt64Array()
	for i in comps[k]:
		for x in adj[i]:
			if m.terrain[x] == T.CHANNEL and not cand.has(x):
				cand.append(x)
	cand.sort()
	near_channel = not cand.is_empty()
	for x in cand:
		var d := -1
		var ok := true
		for y in touch[x]:
			if m.terrain[y] != T.ISLAND or label[y] == k:
				continue
			if d < 0:
				d = label[y]
			elif label[y] != d:
				ok = false
				break
		if not ok or d < 0:
			continue
		var adj_d := false
		for y in adj[x]:
			if m.terrain[y] == T.ISLAND and label[y] == d:
				adj_d = true
				break
		if not adj_d:
			continue
		var at := targets.find(d)
		if at < 0:
			targets.append(d)
			bridges.append(PackedInt64Array([x]))
		else:
			bridges[at].append(x)
	# try targets smallest first, ties by the lowest first cell (comps are in that order)
	var order := range(targets.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa := comps[targets[a]].size()
		var sb := comps[targets[b]].size()
		return sa < sb or (sa == sb and targets[a] < targets[b]))
	for o: int in order:
		var d := targets[o]
		if cap > 0 and comps[d].size() + comps[k].size() + bridges[o].size() > cap:
			continue
		for x in bridges[o]:
			m.terrain[x] = T.ISLAND
		var after := _channel_parts(m, adj)
		if after > parts:
			for x in bridges[o]:
				m.terrain[x] = T.CHANNEL
			continue
		var merged := comps[d]
		merged.append_array(comps[k])
		merged.append_array(bridges[o])
		comps[d] = merged
		for i in merged:
			label[i] = d
		alive[k] = 0
		return after
	if not near_channel:
		return -1
	for i in comps[k]:
		m.terrain[i] = T.CHANNEL
		label[i] = -1
	alive[k] = 0
	return _channel_parts(m, adj)


## Splits the big island `comp`: `a` = its cell farthest (steps inside the island, ties by lowest
## index) from its lowest cell, `b` = the one farthest from `a`; a two-source BFS inside the
## island from a then b (FIFO) gives two sides; the larger side's cells touching the smaller side
## become CHANNEL (the cut); when that cut touches no CHANNEL cell or splits the channel network
## it is undone and the smaller side's cut is tried (ties: side b's first). A piece under
## island_min is fitted by the next round or the final pass. Returns the new CHANNEL component
## count, or -1 when nothing changed.
static func _split_big(m: GenMap, adj: Array[PackedInt64Array], touch: Array[PackedInt64Array],
		comp: PackedInt64Array, parts: int) -> int:
	var a := _farthest(m, adj, comp[0])
	var b := _farthest(m, adj, a)
	var side := {a: 0, b: 1}  # lookup only
	var queue := PackedInt64Array([a, b])
	var count := PackedInt64Array([1, 1])
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for j in adj[cur]:
			if m.terrain[j] == T.ISLAND and not side.has(j):
				side[j] = side[cur]
				count[side[cur]] += 1
				queue.append(j)
	var big := 1 if count[1] >= count[0] else 0
	for cut_side in [big, 1 - big]:
		var cut := PackedInt64Array()
		for i in comp:
			if side[i] != cut_side:
				continue
			for j in touch[i]:
				if side.get(j, cut_side) != cut_side:
					cut.append(i)
					break
		var joins := false
		for i in cut:
			for j in adj[i]:
				if m.terrain[j] == T.CHANNEL:
					joins = true
		if cut.is_empty() or not joins:
			continue
		for i in cut:
			m.terrain[i] = T.CHANNEL
		var after := _channel_parts(m, adj)
		if after <= parts:
			return after
		for i in cut:
			m.terrain[i] = T.ISLAND
	return -1


## The ISLAND cell of `start`'s island farthest from it in steps inside the island (BFS), ties
## by the lowest index.
static func _farthest(m: GenMap, adj: Array[PackedInt64Array], start: int) -> int:
	var dist := {start: 0}  # lookup only
	var queue := PackedInt64Array([start])
	var best := start
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var d: int = dist[cur]
		if d > dist[best] or (d == dist[best] and cur < best):
			best = cur
		for j in adj[cur]:
			if m.terrain[j] == T.ISLAND and not dist.has(j):
				dist[j] = d + 1
				queue.append(j)
	return best


## Step 5c: every CHANNEL component but the largest (ties: the one with the lowest first cell)
## becomes ROCK, so the mesh is one connected network. The initial mesh leaves such bits (1-5
## cells) in map corners on about 1 map in 10; step 5b never adds one.
static func _keep_main_channel(m: GenMap, adj: Array[PackedInt64Array]) -> void:
	var n := m.grid.cell_count()
	var comp := PackedInt64Array()
	comp.resize(n)
	comp.fill(-1)
	var sizes := PackedInt64Array()
	var stack := PackedInt64Array()
	for i in n:
		if comp[i] >= 0 or m.terrain[i] != T.CHANNEL:
			continue
		var k := sizes.size()
		sizes.append(0)
		comp[i] = k
		stack.append(i)
		while not stack.is_empty():
			var cur := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			sizes[k] += 1
			for j in adj[cur]:
				if comp[j] < 0 and m.terrain[j] == T.CHANNEL:
					comp[j] = k
					stack.append(j)
	if sizes.size() < 2:
		return
	var main := 0
	for k in sizes.size():
		if sizes[k] > sizes[main]:
			main = k
	for i in n:
		if comp[i] >= 0 and comp[i] != main:
			m.terrain[i] = T.ROCK


## The number of CHANNEL components (BFS over neighbours).
static func _channel_parts(m: GenMap, adj: Array[PackedInt64Array]) -> int:
	var n := m.grid.cell_count()
	var seen := _bytes(n)
	var parts := 0
	var stack := PackedInt64Array()
	for i in n:
		if seen[i] == 1 or m.terrain[i] != T.CHANNEL:
			continue
		parts += 1
		seen[i] = 1
		stack.append(i)
		while not stack.is_empty():
			var cur := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			for j in adj[cur]:
				if seen[j] == 0 and m.terrain[j] == T.CHANNEL:
					seen[j] = 1
					stack.append(j)
	return parts


## Step 6 (and after steps 7 and 10): worklist thinning. A CHANNEL cell with >= 2 walkable
## neighbours becomes ROCK when its walkable neighbours stay linked without it (adjacent, or
## sharing a walkable neighbour other than it). The worklist pops the lowest index (binary
## heap); a removal pushes the removed cell's CHANNEL neighbours. ENTRY and L are never removed.
static func _thin(m: GenMap, adj: Array[PackedInt64Array], start: PackedInt64Array) -> void:
	var walk := _walk_flags(m)
	var heap := PackedInt64Array()
	for i in start:
		SegmentGraph.heap_push(heap, i)
	var last := -1
	while not heap.is_empty():
		var i := SegmentGraph.heap_pop(heap)
		if i == last or m.terrain[i] != T.CHANNEL:
			continue
		last = i
		var w := PackedInt64Array()
		for j in adj[i]:
			if walk[j] == 1:
				w.append(j)
		if w.size() < 2 or not _stays_linked(adj, walk, i, w):
			continue
		m.terrain[i] = T.ROCK
		walk[i] = 0
		last = -1
		for j in w:
			if m.terrain[j] == T.CHANNEL:
				SegmentGraph.heap_push(heap, j)


## Whether the cells `w` (walkable neighbours of `c`) form one group under SegmentGraph.linked.
static func _stays_linked(adj: Array[PackedInt64Array], walk: PackedByteArray, c: int,
		w: PackedInt64Array) -> bool:
	var group := PackedInt64Array()
	group.resize(w.size())
	for a in w.size():
		group[a] = a
	for a in w.size():
		for b in range(a + 1, w.size()):
			if group[a] != group[b] and SegmentGraph.linked(adj, walk, c, w[a], w[b]):
				var from := group[b]
				var to := group[a]
				for x in w.size():
					if group[x] == from:
						group[x] = to
	for a in w.size():
		if group[a] != group[0]:
			return false
	return true


static func _walk_flags(m: GenMap) -> PackedByteArray:
	var walk := PackedByteArray()
	walk.resize(m.grid.cell_count())
	for i in walk.size():
		var k := m.terrain[i]
		walk[i] = 1 if k == T.CHANNEL or k == T.ENTRY or k == T.LIGHTHOUSE else 0
	return walk


## Step 7: L = a drawn mesh cell with text x in [1, l_zone_x], y in the middle half (none: S4);
## k = randi_range(entries_min, entries_max) row bands, per band one drawn mesh cell next to SEA
## (none, or next to a placed entry: nothing placed, S2); then thinning around the terminals.
## False when the attempt cannot go on.
@warning_ignore("integer_division")
static func _terminals(m: GenMap, rng: MapRng, p: MapGenParams,
		adj: Array[PackedInt64Array]) -> bool:
	var g := m.grid
	var cells := g.cells()
	var h := p.height
	var lc := PackedInt64Array()
	for i in g.cell_count():
		var t := g.text_of(cells[i])
		if m.terrain[i] == T.CHANNEL and t.x >= 1 and t.x <= p.l_zone_x and t.y >= h / 4 \
				and t.y <= h - 1 - h / 4:
			lc.append(i)
	if lc.is_empty():
		m.layout_error = "S4: no mesh cell in the L zone"
		return false
	var li := lc[rng.pick(lc.size())]
	m.lighthouse = cells[li]
	m.terrain[li] = T.LIGHTHOUSE
	var k := rng.randi_range(p.entries_min, p.entries_max)
	m.entries_drawn = k
	for band in k:
		var lo := band * h / k
		var hi := (band + 1) * h / k - 1
		var ec := PackedInt64Array()
		for i in g.cell_count():
			var y := g.text_of(cells[i]).y
			if m.terrain[i] != T.CHANNEL or y < lo or y > hi:
				continue
			for j in adj[i]:
				if m.terrain[j] == T.SEA:
					ec.append(i)
					break
		if ec.is_empty():
			continue
		var e := ec[rng.pick(ec.size())]
		var free := true
		for j in adj[e]:
			free = free and m.terrain[j] != T.ENTRY
		if free:
			m.terrain[e] = T.ENTRY
			m.entries.append(cells[e])
	if m.entries.size() < k:
		return false  # S2
	var around := PackedInt64Array()
	for j in adj[li]:
		if m.terrain[j] == T.CHANNEL:
			around.append(j)
	for e in m.entries:
		for j in adj[g.index(e)]:
			if m.terrain[j] == T.CHANNEL:
				around.append(j)
	_thin(m, adj, around)
	return true


## Step 9: trunk, corridors, required loops, pockets on the mesh graph. Sets GenMap.funnel,
## trunk, links, pockets, required; S1 / S5 / S6 go to layout_error. Returns what step 10
## needs: "rq", "funnel", "pocket" (PackedByteArray by segment number), "close_node",
## "terminal" (PackedByteArray by node number).
@warning_ignore("integer_division")
static func _required(m: GenMap, rng: MapRng, p: MapGenParams, sg: SegmentGraph,
		weights: PackedInt64Array) -> Dictionary:
	var g := m.grid
	var ns := sg.segments.size()
	var nn := sg.node_ids.size()
	var rq := _bytes(ns)
	var funnel := _bytes(ns)
	var pocket := _bytes(ns)
	var rq_node := _bytes(nn)
	var close_node := _bytes(nn)
	var terminal := _bytes(nn)
	var out := {"rq": rq, "funnel": funnel, "pocket": pocket, "close_node": close_node,
		"terminal": terminal}
	var cellw := PackedInt64Array()  # a segment walked = its cells + the step into the next node
	for s in sg.segments:
		cellw.append(s.cells.size() + 1)
	var ln := sg.node_of(m.lighthouse)
	terminal[ln] = 1
	var entry_nodes := PackedInt64Array()
	var sum_y := 0
	for e in m.entries:
		entry_nodes.append(sg.node_of(e))
		terminal[sg.node_of(e)] = 1
		sum_y += g.text_of(e).y
	# trunk: F = the node nearest the target at >= floor_cells + 1 cells from L, then L -> F
	var allowed := _bytes(ns, 1)
	for k in ns:
		var s := sg.segments[k]
		if (s.a != NONE and s.a != ln and terminal[s.a] == 1) \
				or (s.b != NONE and s.b != ln and terminal[s.b] == 1):
			allowed[k] = 0
	var lt := g.text_of(m.lighthouse)
	var target := g.cell_of_text(mini(lt.x + p.funnel_steps, p.width - 1),
		sum_y / m.entries.size())
	var dl: PackedInt64Array = sg.dijkstra(ln, cellw, allowed)["dist"]
	var f := NONE
	var f_d := -1
	for v in nn:
		if terminal[v] == 1 or dl[v] < p.floor_cells + 1:
			continue
		var d := g.steps(sg.node_cells[v][0], target)
		if f == NONE or d < f_d:
			f = v
			f_d = d
	if f == NONE:
		m.layout_error = "S1: no funnel node at %d cells from L" % (p.floor_cells + 1)
		return out
	var trunk := sg.shortest(ln, f, weights, allowed)
	rq_node[ln] = 1
	var at := ln
	for k in trunk:
		rq[k] = 1
		var s := sg.segments[k]
		var seg_cells: Array[Vector2i] = s.cells.duplicate()
		if s.a != at:
			seg_cells.reverse()
		m.trunk.append_array(seg_cells)
		at = sg.other_end(k, at)
		rq_node[at] = 1
	# GenMap.funnel: the cell of F the trunk leaves from (a node can be a cluster of several
	# cells; its lowest cell may lie away from every route), ties by the lowest index
	var g_end: Vector2i = m.trunk[m.trunk.size() - 1]
	for c: Vector2i in sg.node_cells[f]:
		if g.steps(c, g_end) == 1:
			m.funnel = c
			break
	var trunk_node := rq_node.duplicate()
	# funnel zone: non-trunk segments with a cell within funnel_steps - 1 steps of L, or with an
	# end at a trunk node other than F (else a route could join the trunk below F, LT-141 S12)
	for k in ns:
		if rq[k] == 1:
			continue
		var s := sg.segments[k]
		if (s.a != NONE and s.a != f and trunk_node[s.a] == 1) \
				or (s.b != NONE and s.b != f and trunk_node[s.b] == 1):
			funnel[k] = 1
			continue
		for c in s.cells:
			if g.steps(c, m.lighthouse) <= p.funnel_steps - 1:
				funnel[k] = 1
				break
	# corridors: entry -> F avoiding the funnel zone and trunk nodes other than F
	var c_allowed := _bytes(ns, 1)
	for k in ns:
		var s := sg.segments[k]
		if funnel[k] == 1 or rq[k] == 1 or (s.a != NONE and s.a != f and trunk_node[s.a] == 1) \
				or (s.b != NONE and s.b != f and trunk_node[s.b] == 1):
			c_allowed[k] = 0
	var corridors: Array[PackedInt64Array] = []
	var corridor_nodes: Array[PackedInt64Array] = []
	for ei in entry_nodes.size():
		var path := sg.shortest(entry_nodes[ei], f, weights, c_allowed)
		if path.is_empty():
			m.layout_error = "S1: entry %d has no corridor to F" % ei
			return out
		var nodes := PackedInt64Array([entry_nodes[ei]])
		for k in path:
			rq[k] = 1
			nodes.append(sg.other_end(k, nodes[nodes.size() - 1]))
		for v in nodes:
			rq_node[v] = 1
		corridors.append(path)
		corridor_nodes.append(nodes)
	# required loops: one per corridor in entry order, then extra up to the drawn total
	var in_zone := _bytes(nn)
	for v in nn:
		for c: Vector2i in sg.node_cells[v]:
			if g.steps(c, m.lighthouse) <= p.funnel_steps - 1:
				in_zone[v] = 1
	var total := maxi(rng.randi_range(p.loops_min, p.loops_max), corridors.size())
	for li in total:
		var ci := li % corridors.size()
		var loops := _loop_candidates(sg, corridors[ci], corridor_nodes[ci], rq, rq_node, funnel,
			in_zone, cellw, p)
		if loops.is_empty():
			if li < corridors.size():
				m.layout_error = "S5: corridor %d has no loop candidate" % ci
				return out
			continue
		var chosen: Array = loops[rng.pick(loops.size())]
		for k: int in chosen[2]:
			rq[k] = 1
			rq_node[sg.segments[k].a] = 1
			rq_node[sg.segments[k].b] = 1
		m.links.append_array([sg.node_cells[chosen[0]][0], sg.node_cells[chosen[1]][0]])
	# pockets: stubs and one-end-on-Rq segments, length in range, mouth near the sea
	var count := rng.randi_range(p.pockets_min, p.pockets_max)
	var sea := _sea_distance(m, sg.adj)
	var cands: Array = []  # of [segment number, far node or NONE, cells mouth first]
	for k in ns:
		var s := sg.segments[k]
		if rq[k] == 1 or funnel[k] == 1 or s.cells.size() < p.pocket_len_min \
				or s.cells.size() > p.pocket_len_max or s.a == s.b:
			continue
		var seg_cells: Array[Vector2i] = s.cells.duplicate()
		var far := NONE
		if s.stub:
			if s.a == NONE or rq_node[s.a] == 0:
				continue
		elif rq_node[s.a] == 1 and rq_node[s.b] == 0:
			far = s.b
		elif rq_node[s.b] == 1 and rq_node[s.a] == 0:
			far = s.a
			seg_cells.reverse()
		else:
			continue
		var d := sea[g.index(seg_cells[0])]
		if d >= 0 and d <= p.pocket_sea_steps:
			cands.append([k, far, seg_cells])
	if cands.size() < p.pockets_min:
		m.layout_error = "S6: %d pocket candidates (need %d)" % [cands.size(), p.pockets_min]
		return out
	for q in count:
		if cands.is_empty():
			break
		var i := rng.pick(cands.size())
		var drawn: Array = cands[i]
		cands.remove_at(i)
		rq[drawn[0]] = 1
		pocket[drawn[0]] = 1
		if drawn[1] != NONE:
			close_node[drawn[1]] = 1
		m.pockets.append(drawn[2])
	# the viewer's Rq shade
	m.required = _bytes(g.cell_count())
	for k in ns:
		if rq[k] == 1:
			for c in sg.segments[k].cells:
				m.required[g.index(c)] = 1
	for v in nn:
		if rq_node[v] == 1:
			for c: Vector2i in sg.node_cells[v]:
				m.required[g.index(c)] = 1
	return out


## Loop candidates of one corridor: for each pair of corridor nodes a < b outside the funnel
## zone (ascending), the shortest path in cells between them through segments not in Rq and
## outside the funnel zone, not passing other Rq nodes; kept when it is >= c5_d cells longer
## than the corridor between a and b and at most loop_len_max cells. [a, b, segment path] each.
static func _loop_candidates(sg: SegmentGraph, corridor: PackedInt64Array,
		nodes: PackedInt64Array, rq: PackedByteArray, rq_node: PackedByteArray,
		funnel: PackedByteArray, in_zone: PackedByteArray, cellw: PackedInt64Array,
		p: MapGenParams) -> Array:
	var cum := {}  # lookup only: node -> cells from the corridor's entry
	var run := 0
	cum[nodes[0]] = 0
	for i in corridor.size():
		run += cellw[corridor[i]]
		cum[nodes[i + 1]] = run
	var ends := PackedInt64Array()
	for v in nodes:
		if in_zone[v] == 0:
			ends.append(v)
	ends.sort()
	var allowed := _bytes(rq.size(), 1)
	for k in rq.size():
		if rq[k] == 1 or funnel[k] == 1:
			allowed[k] = 0
	var out: Array = []
	for ai in ends.size():
		var a := ends[ai]
		var r := sg.dijkstra(a, cellw, allowed, rq_node)
		var dist: PackedInt64Array = r["dist"]
		for bi in range(ai + 1, ends.size()):
			var b := ends[bi]
			var d := dist[b]
			if d < 0:
				continue
			var along := absi(int(cum[a]) - int(cum[b]))
			if d - along >= p.c5_d and d <= p.loop_len_max:
				out.append([a, b, sg.path_to(a, b, r["via"])])
	return out


## Step 10, the share draw and close: one draw per optional segment (not Rq, not funnel zone)
## in ascending number, whatever the share, closing it when <= rock_share_pct; the funnel zone
## and the pockets' far nodes close; then, to a fixpoint, an open non-Rq segment with a dead
## end (no node, a closed node, or a non-terminal node where it is the only open segment)
## closes and a non-terminal node with no open segment closes; open pieces cut off from L close.
## Closed cells become ROCK; then the open node cells are trimmed (_trim_corners).
static func _close(m: GenMap, rng: MapRng, p: MapGenParams, sg: SegmentGraph,
		req: Dictionary) -> void:
	var g := m.grid
	var ns := sg.segments.size()
	var nn := sg.node_ids.size()
	var rq: PackedByteArray = req["rq"]
	var funnel: PackedByteArray = req["funnel"]
	var terminal: PackedByteArray = req["terminal"]
	var close_node: PackedByteArray = req["close_node"]
	var open := _bytes(ns, 1)
	for k in ns:
		if rq[k] == 1 or funnel[k] == 1:
			continue
		if rng.randi_range(1, 100) <= p.rock_share_pct:
			open[k] = 0
	for k in ns:
		if funnel[k] == 1:
			open[k] = 0
	var node_open := _bytes(nn, 1)
	for v in nn:
		if close_node[v] == 1:
			node_open[v] = 0
	var changed := true
	while changed:
		changed = false
		var deg := PackedInt64Array()
		deg.resize(nn)
		for k in ns:
			if open[k] == 1:
				var s := sg.segments[k]
				if s.a != NONE:
					deg[s.a] += 1
				if s.b != NONE:
					deg[s.b] += 1
		for k in ns:
			if open[k] == 0 or rq[k] == 1:
				continue
			var s := sg.segments[k]
			if _dead_end(s.a, node_open, deg, terminal) or _dead_end(s.b, node_open, deg, terminal):
				open[k] = 0
				changed = true
		for v in nn:
			if node_open[v] == 1 and terminal[v] == 0 and deg[v] == 0:
				node_open[v] = 0
				changed = true
	# open pieces cut off from L (rings left by the share draw) close too
	var reach := _bytes(nn)
	var ln := sg.node_of(m.lighthouse)
	reach[ln] = 1
	var queue := PackedInt64Array([ln])
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for k in sg.node_segs[u]:
			var v := sg.other_end(k, u)
			if open[k] == 1 and v != NONE and node_open[v] == 1 and reach[v] == 0:
				reach[v] = 1
				queue.append(v)
	for v in nn:
		if reach[v] == 0:
			node_open[v] = 0
	for k in ns:
		var s := sg.segments[k]
		if open[k] == 1 and rq[k] == 0 and not ((s.a != NONE and reach[s.a] == 1)
				or (s.b != NONE and reach[s.b] == 1)):
			open[k] = 0
	for k in ns:
		if open[k] == 0:
			for c in sg.segments[k].cells:
				m.set_kind(c, T.ROCK)
	var corners := PackedInt64Array()
	for v in nn:
		for c: Vector2i in sg.node_cells[v]:
			if node_open[v] == 1:
				corners.append(g.index(c))
			elif m.kind_at(c) == T.CHANNEL:
				m.set_kind(c, T.ROCK)
	_trim_corners(m, sg.adj, corners)


## The open node clusters after closing: a cluster cell whose branches all closed is a dead end
## of the cluster (stub pruning at cell level: a CHANNEL node cell with at most 1 walkable
## neighbour becomes ROCK) or a corner (thinning); repeated until neither changes anything.
## Segment cells (pocket tips among them) are never trimmed here.
static func _trim_corners(m: GenMap, adj: Array[PackedInt64Array], corners: PackedInt64Array) -> void:
	var changed := true
	while changed:
		changed = false
		var walk := _walk_flags(m)
		for i in corners:
			if m.terrain[i] != T.CHANNEL:
				continue
			var d := 0
			for j in adj[i]:
				d += walk[j]
			if d <= 1:
				m.terrain[i] = T.ROCK
				walk[i] = 0
				changed = true
		var before := m.terrain.duplicate()
		_thin(m, adj, corners)
		changed = changed or before != m.terrain


## Whether a segment end at node `v` is a dead end of the open network.
static func _dead_end(v: int, node_open: PackedByteArray, deg: PackedInt64Array,
		terminal: PackedByteArray) -> bool:
	if v == NONE or node_open[v] == 0:
		return true
	return terminal[v] == 0 and deg[v] <= 1


static func _bytes(n: int, value := 0) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n)
	out.fill(value)
	return out


## Steps from every cell to the nearest SEA cell (BFS over all cells, sources in ascending
## index); -1 when the map has no sea.
static func _sea_distance(m: GenMap, adj: Array[PackedInt64Array] = []) -> PackedInt64Array:
	var g := m.grid
	var nb := adj if not adj.is_empty() else SegmentGraph.neighbour_table(g)
	var dist := PackedInt64Array()
	dist.resize(g.cell_count())
	dist.fill(-1)
	var queue := PackedInt64Array()
	for i in g.cell_count():
		if m.terrain[i] == T.SEA:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for j in nb[i]:
			if dist[j] < 0:
				dist[j] = dist[i] + 1
				queue.append(j)
	return dist


## ISLAND components (BFS over neighbours), each a PackedInt64Array of grid indexes in BFS
## order; components in ascending index of their first cell.
static func _land_components(m: GenMap, adj: Array[PackedInt64Array] = []) \
		-> Array[PackedInt64Array]:
	var g := m.grid
	var nb := adj if not adj.is_empty() else SegmentGraph.neighbour_table(g)
	var n := g.cell_count()
	var seen := PackedByteArray()
	seen.resize(n)
	var out: Array[PackedInt64Array] = []
	for i in n:
		if seen[i] == 1 or m.terrain[i] != T.ISLAND:
			continue
		var comp := PackedInt64Array([i])
		seen[i] = 1
		var head := 0
		while head < comp.size():
			var cur := comp[head]
			head += 1
			for j in nb[cur]:
				if seen[j] == 0 and m.terrain[j] == T.ISLAND:
					seen[j] = 1
					comp.append(j)
		out.append(comp)
	return out
