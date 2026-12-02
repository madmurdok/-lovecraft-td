class_name SimRoute
extends RefCounted
## A polyline of cell centres with integer cumulative lengths (design note LT-4 §3.2).
## An enemy's position along it is one integer distance in SimTime.UNITS_PER_CELL units.

var length: int = 0  ## total length in units
var _points: PackedVector2Array = []  ## cell centres in cell units
var _cumulative: PackedInt64Array = []  ## distance of each point from the start, in units
## LT-176: cell -> its index in the route (routes are simple paths: each cell once).
var _index: Dictionary[Vector2i, int] = {}


## Route through `cells` in order; each step's length is the grid distance between the
## centres, rounded.
static func from_cells(grid: GridTopology, cells: Array[Vector2i]) -> SimRoute:
	var route := SimRoute.new()
	route._points.resize(cells.size())
	for i in cells.size():
		route._points[i] = grid.centre(cells[i])
	route._cumulative.resize(cells.size())
	var total := 0
	for i in cells.size():
		route._index[cells[i]] = i
		if i > 0:
			total += roundi(grid.distance(cells[i - 1], cells[i]) * SimTime.UNITS_PER_CELL)
		route._cumulative[i] = total
	route.length = total
	return route


## LT-176: the distance of `cell`'s centre from the start, in units; -1 when `cell` is not on
## the route.
func distance_of(cell: Vector2i) -> int:
	var i: int = _index.get(cell, -1)
	return -1 if i < 0 else _cumulative[i]


## Straight two-point route (flyers): length is the rounded euclidean distance.
static func straight(grid: GridTopology, a: Vector2i, b: Vector2i) -> SimRoute:
	var cells: Array[Vector2i] = [a, b]
	return from_cells(grid, cells)


## Position in cell units (the grid's cell centres); distance is clamped to the route.
func position_at(distance: int) -> Vector2:
	var n := _points.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return _points[0]
	var d := clampi(distance, 0, length)
	# The segment start: the last point at or before d, at most n - 2. bsearch(d, false) is
	# the first index past every cumulative <= d (cumulative[0] = 0 <= d, so i >= 0); native,
	# where the old linear walk was the snapshot's hottest loop (LT-85/S15).
	var i := mini(_cumulative.bsearch(d, false) - 1, n - 2)
	var a := _points[i]
	var seg := _cumulative[i + 1] - _cumulative[i]
	if seg == 0:
		return a
	return a.lerp(_points[i + 1], float(d - _cumulative[i]) / float(seg))
