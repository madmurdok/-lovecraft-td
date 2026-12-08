class_name RiftRules
extends RefCounted
## LT-192 (LT-168 §3, LT-201): where a wave's rifts may open and how many creatures each sends,
## pure static (no RNG, no state). RiftSystem draws the sites from `spaced(band(...))` on the
## RIFT stream, splits each spawns entry over them and halves a lit site's share at the wave
## start.

const GAP := 2  ## min grid steps between two candidate sites (= MapGenParams.rift_gap, Q2)
const ROUTE_ID := "rift"  ## SimEnemy.route_id of a rift creature


## The band's cells in grid.cells() order: PATH cells (pockets in; L and the entries out), on
## a two-front map only west of the spine (land), whose cost in `base` (the barricade base
## field: no barricade weight, Q1) is reached and in [near', near' + spread] cells inclusive,
## near' = max(floor_cells, near) (the floor clamp: no site nearer L than the floor).
static func band(map: MapDef, base: WalkField, floor_cells: int, near: int,
		spread: int) -> Array[Vector2i]:
	var lo_cells := maxi(floor_cells, near)
	var lo := lo_cells * SimTime.UNITS_PER_CELL
	var hi := (lo_cells + spread) * SimTime.UNITS_PER_CELL
	var out: Array[Vector2i] = []
	var lights := map.lighthouse_cells()  # LT-234: every lighthouse cell is out
	for c in map.grid.cells():
		if map.kind_at(c) != MapDef.Kind.PATH or lights.has(c) or map.entries.has(c):
			continue
		if map.two_front and map.side_of(c) >= 0:
			continue
		var cost := base.cost_at(c)
		if cost == WalkField.UNREACHED or cost < lo or cost > hi:
			continue
		out.append(c)
	return out


## `cells` thinned greedily in their order: a cell is kept when it is at least `gap` grid
## steps from every cell kept before it (ChokepointMetric.c9_rift_sites' loop).
static func spaced(grid: GridTopology, cells: Array[Vector2i], gap: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in cells:
		var free := true
		for q in out:
			if grid.steps(c, q) < gap:
				free = false
				break
		if free:
			out.append(c)
	return out


## `n` creatures over `k` sites of equal weight, largest remainder with ties to the lower site
## index: n / k each, plus 1 for sites 0 .. n % k - 1 (8 over 3 = 3, 3, 2). Empty for k <= 0.
@warning_ignore("integer_division")
static func split(n: int, k: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	if k <= 0:
		return out
	out.resize(k)
	for i in k:
		out[i] = n / k + (1 if i < n % k else 0)
	return out


## A site's count of one type at the wave start: halved rounding up when the site is lit
## (1 -> 1, 5 -> 3, 6 -> 3, 0 -> 0), else unchanged.
@warning_ignore("integer_division")
static func halve(n: int, lit: bool) -> int:
	return (n + 1) / 2 if lit else n
