class_name WalkField
extends RefCounted
## LT-172 (LT-18 §3): the route field core, moved down from RouteField (sim/mapgen) so the
## game's FieldRouteProvider (sim/grid) can use it. One reverse Dijkstra from `goal` over the
## cells whose `walk` byte is 1, integer costs in sim units (`step` per entered cell plus
## `extra_cost` of that cell). The heap orders by (cost, grid.index); a cell's next hop is its
## first neighbour in neighbours() order whose cost plus its entry cost is the cell's own.
## No floats, no RNG. `step` is a parameter because sim/grid may not name SimTime.

const UNREACHED := -1

var grid: GridTopology
var goal: Vector2i
var cost := PackedInt64Array()  ## per grid.index; UNREACHED when no walk reaches the goal
var _walk := PackedByteArray()  ## 1 = walkable and not blocked
var _step := 0  ## sim units per entered cell
var _extra := PackedInt64Array()  ## extra entry cost per grid.index; empty = none
var _heap := PackedInt64Array()  ## build only: keys cost * cell_count + index


## The field over `grid` toward `goal`: `walk[i]` = 1 for a walkable cell index, `step` the
## entry cost of a cell, `extra_cost[i]` added to it (empty = none). A goal outside the grid
## leaves every cell UNREACHED.
static func over(p_grid: GridTopology, p_goal: Vector2i, walk: PackedByteArray, step: int,
		extra_cost := PackedInt64Array()) -> WalkField:
	var f := WalkField.new()
	f._fill(p_grid, p_goal, walk, step, extra_cost)
	return f


## Runs the search into this (fresh) field; RouteField.build calls it on its own instance.
@warning_ignore("integer_division")
func _fill(p_grid: GridTopology, p_goal: Vector2i, walk: PackedByteArray, step: int,
		extra_cost: PackedInt64Array) -> void:
	grid = p_grid
	goal = p_goal
	_walk = walk
	_step = step
	_extra = extra_cost
	var n := grid.cell_count()
	cost.resize(n)
	cost.fill(UNREACHED)
	if not grid.contains(goal):
		return
	var cells := grid.cells()
	var gi := grid.index(goal)
	cost[gi] = 0
	_push(gi)
	while not _heap.is_empty():
		var key := _pop()
		var i := key % n
		var c := key / n
		if c != cost[i]:
			continue  # stale entry
		for nb in grid.neighbours(cells[i]):
			var j := grid.index(nb)
			if _walk[j] == 0:
				continue
			# reverse search: walking nb -> cells[i] enters cells[i]
			var nc := c + _enter_cost(i)
			if cost[j] == UNREACHED or nc < cost[j]:
				cost[j] = nc
				_push(nc * n + j)


## The cost from `cell` to L in sim units, UNREACHED when it has none.
func cost_at(cell: Vector2i) -> int:
	if not grid.contains(cell):
		return UNREACHED
	return cost[grid.index(cell)]


func reaches(cell: Vector2i) -> bool:
	return cost_at(cell) != UNREACHED


## The first neighbour of `cell` (neighbours() order) one step closer to L; `cell` itself for
## L or an unreached cell.
func next_hop(cell: Vector2i) -> Vector2i:
	var c := cost_at(cell)
	if c <= 0:
		return cell
	for nb in grid.neighbours(cell):
		var j := grid.index(nb)
		if _walk[j] == 1 and cost[j] != UNREACHED and cost[j] + _enter_cost(j) == c:
			return nb
	return cell


## `from` ... L along the next hops (SimRoute.from_cells input); empty when unreached.
func route(from: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not reaches(from):
		return out
	var cur := from
	out.append(cur)
	while cur != goal:
		var nxt := next_hop(cur)
		if nxt == cur:
			out.clear()
			return out
		cur = nxt
		out.append(cur)
	return out


## The cost of stepping into cell index `i`: the step plus its extra cost (LT-18 breach weight).
func _enter_cost(i: int) -> int:
	return _step + (_extra[i] if not _extra.is_empty() else 0)


# --- binary min-heap of int keys -------------------------------------------------------------

func _push(key: int) -> void:
	_heap.append(key)
	var i := _heap.size() - 1
	while i > 0:
		@warning_ignore("integer_division")
		var parent := (i - 1) / 2
		if _heap[parent] <= _heap[i]:
			break
		var t := _heap[parent]
		_heap[parent] = _heap[i]
		_heap[i] = t
		i = parent


func _pop() -> int:
	var top := _heap[0]
	var last := _heap[_heap.size() - 1]
	_heap.resize(_heap.size() - 1)
	if _heap.is_empty():
		return top
	_heap[0] = last
	var i := 0
	var n := _heap.size()
	while true:
		var l := 2 * i + 1
		if l >= n:
			break
		var s := l
		if l + 1 < n and _heap[l + 1] < _heap[l]:
			s = l + 1
		if _heap[i] <= _heap[s]:
			break
		var t := _heap[s]
		_heap[s] = _heap[i]
		_heap[i] = t
		i = s
	return top
