class_name RouteField
extends WalkField
## LT-18 §3 route field of a generated map: one reverse Dijkstra from the lighthouse cells
## (LT-229: all 4 at cost 0 on a v3 map) over the walkable cells
## (CHANNEL, ENTRY, LIGHTHOUSE), integer costs in sim units (SimTime.UNITS_PER_CELL per step).
## LT-172: the search, the tie rule and next_hop / route live in WalkField (sim/grid), shared
## with the game's FieldRouteProvider, so the generator's metric and the game walk the same
## routes. This class only builds the walk mask from a GenMap (P1 blocks cells outright: the
## C5 detour test) and reads costs in whole cells.


## The field of `m` toward its lighthouse, with `blocked` cells treated as walls.
static func build(m: GenMap, blocked: Array[Vector2i] = []) -> RouteField:
	var n := m.grid.cell_count()
	var walk := PackedByteArray()
	walk.resize(n)
	var cells := m.grid.cells()
	for i in n:
		walk[i] = 1 if m.is_walkable(cells[i]) else 0
	var goals := m.lighthouse_cells()
	for b in blocked:
		if m.grid.contains(b) and not goals.has(b):
			walk[m.grid.index(b)] = 0
	var f := RouteField.new()
	f._fill_cells(m.grid, goals, walk, SimTime.UNITS_PER_CELL, PackedInt64Array())
	return f


## The cost in whole cells (steps), UNREACHED when it has none.
@warning_ignore("integer_division")
func cells_at(cell: Vector2i) -> int:
	var c := cost_at(cell)
	return UNREACHED if c == UNREACHED else c / SimTime.UNITS_PER_CELL
