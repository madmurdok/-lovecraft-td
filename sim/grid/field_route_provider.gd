class_name FieldRouteProvider
extends RouteProvider
## LT-172 (LT-18 §3, LT-168 I3): the routes of a v2 map, walked on a WalkField toward the
## lighthouse. Route ids()[i] starts at starts[i]; its cells are the field's next hops from
## there (the first cheaper neighbour in neighbours() order breaks ties). extra_cost re-weights
## the cells (LT-18 barricade breach weights); empty = plain steps. Pure: no RNG, no state.

var _grid: GridTopology
var _goals: Array[Vector2i]  ## LT-234: the lighthouse cells (the field's cost-0 set)
var _walk: PackedByteArray
var _starts: Array[Vector2i]
var _ids: PackedStringArray
var _step: int


## `goals` the lighthouse cells (MapDef.lighthouse_cells(), LT-234); `walk[i]` = 1 for a
## walkable cell index; `starts[i]` is the first cell of `route_ids[i]`;
## `step` the entry cost of a cell in sim units (SimTime.UNITS_PER_CELL).
func _init(grid: GridTopology, goals: Array[Vector2i], walk: PackedByteArray,
		starts: Array[Vector2i], route_ids: PackedStringArray, step: int) -> void:
	_grid = grid
	_goals = goals
	_walk = walk
	_starts = starts
	_ids = route_ids
	_step = step


func ids() -> PackedStringArray:
	return _ids


## start ... L of route `id` on a field built for this call; empty for an unknown id.
func cells(id: String, extra_cost: PackedInt64Array) -> Array[Vector2i]:
	var i := _ids.find(id)
	if i < 0 or i >= _starts.size():
		var none: Array[Vector2i] = []
		return none
	return _field(extra_cost).route(_starts[i])


## One field for every id (LT-18 §3: one field per plan).
func all_cells(extra_cost: PackedInt64Array) -> Dictionary[String, Array]:
	var f := _field(extra_cost)
	var out: Dictionary[String, Array] = {}
	for i in _ids.size():
		var cells_i: Array[Vector2i] = []
		if i < _starts.size():
			cells_i = f.route(_starts[i])
		out[_ids[i]] = cells_i
	return out


func _field(extra_cost: PackedInt64Array) -> WalkField:
	return WalkField.over_cells(_grid, _goals, _walk, _step, extra_cost)
