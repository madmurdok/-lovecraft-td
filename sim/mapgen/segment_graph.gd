class_name SegmentGraph
extends RefCounted
## LT-141 §1.1: the walkable network of a GenMap as a graph of nodes and channel segments.
## Pure, built once from the terrain (no RNG). Through GridTopology only (G10).
##
## - A chain cell is a CHANNEL cell with at most 2 walkable neighbours; a degree-1 (or 0) CHANNEL
##   cell ends its run as a dead end, so a stub segment holds its tip.
## - A node is a maximal group of adjacent non-chain walkable cells (ENTRY, LIGHTHOUSE, CHANNEL
##   with 3 or more walkable neighbours). Node number k = rank of its id (lowest grid.index of its
##   cells), so numbers ascend with ids.
## - A segment is a maximal run of adjacent chain cells; segment number k = rank of its id (lowest
##   grid.index of its cells). Ends `a`, `b` are node numbers, -1 for a dead end. A stub has a
##   dead end: its node end is `a` and its cells run from that node out (mouth first).
##
## Per-segment arrays passed in (weights, allowed, open) are indexed by segment number.

const NONE := -1


class Segment extends RefCounted:
	var id := 0  ## lowest grid.index of its cells
	var cells: Array[Vector2i] = []  ## from end `a` to end `b`
	var a := NONE  ## node number at cells[0], NONE for a dead end
	var b := NONE  ## node number at cells.back(), NONE for a dead end
	var stub := false  ## a or b is NONE (also an isolated run or ring)


var grid: GridTopology
var segments: Array[Segment] = []
var node_ids := PackedInt64Array()  ## per node number: its id
var node_cells: Array = []  ## per node number: Array[Vector2i], ascending grid.index
var node_segs: Array[PackedInt64Array] = []  ## per node number: incident segment numbers, ascending
var adj: Array[PackedInt64Array] = []  ## neighbour_table(grid), reused by callers
var _seg_of := PackedInt64Array()  ## per grid.index: segment number or NONE
var _node_of := PackedInt64Array()  ## per grid.index: node number or NONE


## The graph of `m`'s walkable cells.
static func build(m: GenMap) -> SegmentGraph:
	var sg := SegmentGraph.new()
	var g := m.grid
	sg.grid = g
	var cells := g.cells()
	var n := g.cell_count()
	var adj := neighbour_table(g)
	sg.adj = adj
	var walk := PackedByteArray()
	walk.resize(n)
	for i in n:
		walk[i] = 1 if m.is_walkable(cells[i]) else 0
	# chain flag: CHANNEL with <= 2 walkable neighbours
	var chain := PackedByteArray()
	chain.resize(n)
	for i in n:
		if walk[i] == 0 or m.terrain[i] != GenMap.Terrain.CHANNEL:
			continue
		var d := 0
		for j in adj[i]:
			d += walk[j]
		chain[i] = 1 if d <= 2 else 0
	sg._seg_of.resize(n)
	sg._seg_of.fill(NONE)
	sg._node_of.resize(n)
	sg._node_of.fill(NONE)
	# nodes: components of non-chain walkable cells, numbered by their lowest index
	for i in n:
		if walk[i] == 0 or chain[i] == 1 or sg._node_of[i] != NONE:
			continue
		var k := sg.node_ids.size()
		sg.node_ids.append(i)
		var comp := PackedInt64Array([i])
		sg._node_of[i] = k
		var head := 0
		while head < comp.size():
			var cur := comp[head]
			head += 1
			for j in adj[cur]:
				if walk[j] == 1 and chain[j] == 0 and sg._node_of[j] == NONE:
					sg._node_of[j] = k
					comp.append(j)
		comp.sort()
		var out: Array[Vector2i] = []
		for c in comp:
			out.append(cells[c])
		sg.node_cells.append(out)
		sg.node_segs.append(PackedInt64Array())
	# segments: runs of chain cells, numbered by their lowest index (ascending scan finds it first)
	for i in n:
		if chain[i] == 0 or sg._seg_of[i] != NONE:
			continue
		var s := Segment.new()
		s.id = i
		var run := _run(adj, chain, i)
		var k := sg.segments.size()
		for c in run:
			sg._seg_of[c] = k
			s.cells.append(cells[c])
		s.a = _end_node(sg, adj, walk, chain, run, true)
		s.b = _end_node(sg, adj, walk, chain, run, false)
		if s.a == NONE and s.b != NONE:  # stub: node end first
			s.cells.reverse()
			s.a = s.b
			s.b = NONE
		s.stub = s.a == NONE or s.b == NONE
		sg.segments.append(s)
		if s.a != NONE:
			sg.node_segs[s.a].append(k)
		if s.b != NONE and s.b != s.a:
			sg.node_segs[s.b].append(k)
	return sg


## Every cell's in-bounds neighbours by grid.index, in neighbours() order (once per map).
static func neighbour_table(g: GridTopology) -> Array[PackedInt64Array]:
	var out: Array[PackedInt64Array] = []
	for c in g.cells():
		var row := PackedInt64Array()
		for nb in g.neighbours(c):
			row.append(g.index(nb))
		out.append(row)
	return out


## The run of chain cells through `start`, as grid indexes in walk order. The walk starts at the
## run's end with the lower index (a ring starts at `start`, its lowest cell, toward its first
## chain neighbour in neighbours() order).
static func _run(adj: Array[PackedInt64Array], chain: PackedByteArray, start: int) -> PackedInt64Array:
	# collect the run (each chain cell has at most 2 chain neighbours)
	var members := PackedInt64Array([start])
	var seen := {start: true}  # lookup only
	var head := 0
	while head < members.size():
		var cur := members[head]
		head += 1
		for j in adj[cur]:
			if chain[j] == 1 and not seen.has(j):
				seen[j] = true
				members.append(j)
	var first := -1
	for c in members:
		var d := 0
		for j in adj[c]:
			d += chain[j]
		if d < 2 and (first < 0 or c < first):
			first = c
	if first < 0:
		first = start  # a ring: every member has 2 chain neighbours
	var out := PackedInt64Array([first])
	var prev := -1
	var cur := first
	while true:
		var nxt := -1
		for j in adj[cur]:
			if chain[j] == 1 and j != prev and j != first:
				nxt = j
				break
		if nxt < 0 or out.size() >= members.size():
			break
		out.append(nxt)
		prev = cur
		cur = nxt
	return out


## The node number at the start (or end) of `run`: the node cell next to that end cell that is
## not the run's own next cell; NONE for a dead end. A one-cell run takes its first node
## neighbour (neighbours() order) as the start and the next different one as the end.
static func _end_node(sg: SegmentGraph, adj: Array[PackedInt64Array], walk: PackedByteArray,
		chain: PackedByteArray, run: PackedInt64Array, at_start: bool) -> int:
	var c := run[0] if at_start else run[run.size() - 1]
	var found: Array[int] = []
	for j in adj[c]:
		if walk[j] == 1 and chain[j] == 0:
			found.append(sg._node_of[j])
	if found.is_empty():
		return NONE
	if run.size() == 1 and not at_start:
		return found[1] if found.size() > 1 else NONE
	return found[0]


## Segment number of `cell`, NONE on nodes and non-walkable cells.
func seg_of(cell: Vector2i) -> int:
	return _seg_of[grid.index(cell)] if grid.contains(cell) else NONE


## Node number of `cell`, NONE on segment and non-walkable cells.
func node_of(cell: Vector2i) -> int:
	return _node_of[grid.index(cell)] if grid.contains(cell) else NONE


## The other end of segment `k` seen from node `from` (NONE for a dead end).
func other_end(k: int, from: int) -> int:
	var s := segments[k]
	return s.b if s.a == from else s.a


## Dijkstra over nodes from `from_node` through segments with allowed[k] == 1, weight weights[k];
## ties by (cost, node number). Returns {"dist": PackedInt64Array (-1 unreached), "via":
## PackedInt64Array (segment number into each node, -1 at the source)}. Nodes listed in `stop`
## (1 = stop) are reached but not expanded (except the source).
func dijkstra(from_node: int, weights: PackedInt64Array, allowed: PackedByteArray,
		stop: PackedByteArray = PackedByteArray()) -> Dictionary:
	var nn := node_ids.size()
	var dist := PackedInt64Array()
	dist.resize(nn)
	dist.fill(-1)
	var via := PackedInt64Array()
	via.resize(nn)
	via.fill(-1)
	var heap := PackedInt64Array()
	dist[from_node] = 0
	heap_push(heap, from_node)
	while not heap.is_empty():
		var key := heap_pop(heap)
		var u := key % nn
		@warning_ignore("integer_division")
		var c := key / nn
		if c != dist[u]:
			continue
		if u != from_node and not stop.is_empty() and stop[u] == 1:
			continue
		for k in node_segs[u]:
			if allowed[k] == 0:
				continue
			var v := other_end(k, u)
			if v == NONE or v == u:
				continue
			var nc := c + weights[k]
			if dist[v] < 0 or nc < dist[v]:
				dist[v] = nc
				via[v] = k
				heap_push(heap, nc * nn + v)
	return {"dist": dist, "via": via}


## The shortest path `from_node` -> `to_node` (see dijkstra) as segment numbers in walk order;
## empty when unreached or the same node.
func shortest(from_node: int, to_node: int, weights: PackedInt64Array,
		allowed: PackedByteArray) -> PackedInt64Array:
	var r := dijkstra(from_node, weights, allowed)
	return path_to(from_node, to_node, r["via"])


## The path into `to_node` read back from a dijkstra `via` array.
func path_to(from_node: int, to_node: int, via: PackedInt64Array) -> PackedInt64Array:
	var out := PackedInt64Array()
	if from_node == to_node or via[to_node] < 0:
		return out
	var cur := to_node
	while cur != from_node:
		var k := via[cur]
		out.append(k)
		cur = other_end(k, cur)
	out.reverse()
	return out


## Bridges of the network of open segments (open[k] == 1): 1 where removing segment k would
## disconnect its ends (a dead-end segment always). Iterative Tarjan, edges by segment number,
## so two segments between the same nodes are not bridges.
func bridges(open: PackedByteArray) -> PackedByteArray:
	var ns := segments.size()
	var nn := node_ids.size()
	var out := PackedByteArray()
	out.resize(ns)
	for k in ns:
		if open[k] == 1 and segments[k].stub:
			out[k] = 1
	var disc := PackedInt64Array()
	disc.resize(nn)
	disc.fill(-1)
	var low := PackedInt64Array()
	low.resize(nn)
	var t := 0
	for root in nn:
		if disc[root] >= 0:
			continue
		# stack frames: node, segment entered by, next incident position
		var st_node := PackedInt64Array([root])
		var st_edge := PackedInt64Array([-1])
		var st_pos := PackedInt64Array([0])
		disc[root] = t
		low[root] = t
		t += 1
		while not st_node.is_empty():
			var top := st_node.size() - 1
			var u := st_node[top]
			var pos := st_pos[top]
			var inc: PackedInt64Array = node_segs[u]
			if pos < inc.size():
				st_pos[top] = pos + 1
				var k := inc[pos]
				if open[k] == 0 or k == st_edge[top]:
					continue
				var v := other_end(k, u)
				if v == NONE or v == u:
					continue
				if disc[v] < 0:
					disc[v] = t
					low[v] = t
					t += 1
					st_node.append(v)
					st_edge.append(k)
					st_pos.append(0)
				else:
					low[u] = mini(low[u], disc[v])
			else:
				var k_in := st_edge[top]
				st_node.resize(top)
				st_edge.resize(top)
				st_pos.resize(top)
				if top > 0:
					var p := st_node[top - 1]
					low[p] = mini(low[p], low[u])
					if low[u] > disc[p]:
						out[k_in] = 1
	return out


## §1.1 thin test: every chain cell (a CHANNEL cell with exactly 2 walkable neighbours; ENTRY and
## L are always nodes) whose two neighbours are adjacent or share a walkable neighbour other
## than it, ascending grid.index. Empty = thin.
static func thin_violations(m: GenMap) -> Array[Vector2i]:
	var g := m.grid
	var cells := g.cells()
	var adj := neighbour_table(g)
	var walk := PackedByteArray()
	walk.resize(cells.size())
	for i in cells.size():
		walk[i] = 1 if m.is_walkable(cells[i]) else 0
	var out: Array[Vector2i] = []
	for i in cells.size():
		if m.terrain[i] != GenMap.Terrain.CHANNEL:
			continue
		var w := PackedInt64Array()
		for j in adj[i]:
			if walk[j] == 1:
				w.append(j)
		if w.size() == 2 and linked(adj, walk, i, w[0], w[1]):
			out.append(cells[i])
	return out


## Whether walkable cells `a` and `b` (indexes) stay linked without `c`: adjacent, or sharing
## a walkable neighbour other than `c`.
static func linked(adj: Array[PackedInt64Array], walk: PackedByteArray, c: int, a: int,
		b: int) -> bool:
	var nb: PackedInt64Array = adj[b]
	for x in adj[a]:
		if x == b:
			return true
		if x != c and walk[x] == 1 and nb.has(x):
			return true
	return false


## Binary min-heap of int keys in a PackedInt64Array (as RouteField's).
static func heap_push(heap: PackedInt64Array, key: int) -> void:
	heap.append(key)
	var i := heap.size() - 1
	while i > 0:
		@warning_ignore("integer_division")
		var parent := (i - 1) / 2
		if heap[parent] <= heap[i]:
			break
		var t := heap[parent]
		heap[parent] = heap[i]
		heap[i] = t
		i = parent


static func heap_pop(heap: PackedInt64Array) -> int:
	var top := heap[0]
	var last := heap[heap.size() - 1]
	heap.resize(heap.size() - 1)
	if heap.is_empty():
		return top
	heap[0] = last
	var i := 0
	var n := heap.size()
	while true:
		var l := 2 * i + 1
		if l >= n:
			break
		var s := l
		if l + 1 < n and heap[l + 1] < heap[l]:
			s = l + 1
		if heap[i] <= heap[s]:
			break
		var t := heap[s]
		heap[s] = heap[i]
		heap[i] = t
		i = s
	return top
