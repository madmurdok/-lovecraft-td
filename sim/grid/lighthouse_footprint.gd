class_name LighthouseFootprint
extends RefCounted
## LT-228 (LT-210 §5.1, §5.2 R1-R3): the fixed lighthouse footprint of a map v3, pure static
## grid geometry shared by MapDef (the loader checks the written footprint against it), GenMap
## (writes it) and ChokepointMetric (C11, C12). Lives in sim/grid so sim/defs and sim/mapgen
## both may name it (architecture guard G17).

## The band is every cell within this many steps of a lighthouse cell (§5.2 R2).
const BAND_STEPS := 2
## The footprint keys, in the file's order.
const KEYS: PackedStringArray = ["lighthouse", "paths", "band"]
const NO_CELL := Vector2i(-1048576, -1048576)  ## "no cell", as GenMap.NO_CELL


## The footprint around `anchor` on a hex grid: "lighthouse" = the anchor A, its east neighbour
## E and their two shared neighbours (north, south), ascending grid.index; "paths" = the 2 cells
## west of A (outer, inner) and the 2 east of E (inner, outer) in that order; "band" = every
## other cell within BAND_STEPS steps of a lighthouse cell, ascending index. Cells off the grid
## are left out (a loader then reports them missing). On the spit map A = (28, 8).
static func of(g: GridTopology, anchor: Vector2i) -> Dictionary:
	var t := g.text_of(anchor)
	var east := g.cell_of_text(t.x + 1, t.y)
	var lights: Array[Vector2i] = [anchor, east]
	for nb in g.neighbours(anchor):
		if g.steps(nb, east) == 1 and nb != east:
			lights.append(nb)
	var paths: Array[Vector2i] = []
	for dx: int in [-2, -1, 2, 3]:
		var c := g.cell_of_text(t.x + dx, t.y)
		if g.contains(c):
			paths.append(c)
	var band: Array[Vector2i] = []
	for c in g.cells():
		if lights.has(c) or paths.has(c):
			continue
		for l in lights:
			if g.steps(c, l) <= BAND_STEPS:
				band.append(c)
				break
	var lit: Array[Vector2i] = []
	for c in lights:
		if g.contains(c):
			lit.append(c)
	lit.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return g.index(a) < g.index(b))
	return {"lighthouse": lit, "paths": paths, "band": band}


## The anchor of the 4 `cells` when they are exactly of(anchor)'s lighthouse, else NO_CELL.
static func anchor(g: GridTopology, cells: Array[Vector2i]) -> Vector2i:
	if cells.size() != 4:
		return NO_CELL
	for a in cells:
		var lit: Array = of(g, a)["lighthouse"]
		if lit.size() != 4:
			continue
		var same := true
		for c in cells:
			if not lit.has(c):
				same = false
				break
		if same:
			return a
	return NO_CELL
