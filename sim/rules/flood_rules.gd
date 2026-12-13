class_name FloodRules
extends RefCounted
## LT-179 (LT-18 §6.1-6.3, §7, §13 Q5-Q7): where a wave's flood goes, pure static (no RNG,
## no state). The water spreads from the sea cells (`~`) beside the channels along the
## passable channel cells in water-cost order (one cell step plus a barricade's water
## weight), until its volume of cell capacity is used up. Islands, rocks and L never flood;
## the floor near L (the barricade floor) and channels not connected to L are walls.
## FloodSystem calls these once per terrain (passable, capacities, sources) and per plan
## (compute); the peak splits its Deep Ones over the bands (split).

const BAND_CELLS := 2  ## water bands are 2 cells of water cost deep
const POCKET_CAPACITY := 2  ## a dead-end (pocket) cell holds 2 cells of volume
const DEFAULT_FLOOR_CELLS := 6  ## the floor without barricades.json (LT-176 Q5 (a))
## LT-233 (LT-210 §4.1, owner D5): a barricade is a dam one step high. LT-245: the default;
## the game reads BarricadeConfig.dam_levels (barricades.json `dam_levels`).
const DAM_LEVELS := BarricadeConfig.DEFAULT_DAM_LEVELS
## LT-233: compute's volume for a level flood: never used up, every reachable low cell floods.
const UNBOUNDED_VOLUME := 1 << 40
const ENEMY := WavesConfig.Flood.ENEMY
const ROUTE_ID := "flood"  ## SimEnemy.route_id of a flood Deep One
const FALLOFFS := WavesConfig.Flood.FALLOFFS


## compute's answer: the taken cells in take order, the water cost of each (sim units) and
## its band (0 = nearest the sea).
class Result:
	extends RefCounted

	var cells: Array[Vector2i] = []
	var cost := PackedInt64Array()
	var bands := PackedInt64Array()


## 1 per grid.index for a cell water may enter: a PATH cell (channel or entry), not L, reached
## by `base` (the barricade base field: a channel not connected to L is a wall) and not in the
## floor (base cost below floor_cells cells: a wall, the water goes on elsewhere).
static func passable(map: MapDef, base: WalkField, floor_cells: int) -> PackedByteArray:
	var cells := map.grid.cells()
	var out := PackedByteArray()
	out.resize(cells.size())
	out.fill(0)
	var floor_units := floor_cells * SimTime.UNITS_PER_CELL
	var lights := map.lighthouse_cells()  # LT-234: every lighthouse cell is out
	for i in cells.size():
		var c := cells[i]
		if map.kind_at(c) != MapDef.Kind.PATH or lights.has(c):
			continue
		var cost := base.cost_at(c)
		if cost != WalkField.UNREACHED and cost >= floor_units:
			out[i] = 1
	return out


## LT-233 (LT-210 §4.1): the sea-level mask, 1 per grid.index for a cell of `mask` whose
## ground level (MapDef.height_at) is below `level`. A cell in `barricades` (barricade cell ->
## id, the standing ones) counts `dam_levels` higher: at that height or more it is a wall the
## water stops at; still below, the water passes it (compute never takes a barricade cell).
## Reachability from the sea is compute's search (with UNBOUNDED_VOLUME), not this mask's.
static func level_mask(map: MapDef, mask: PackedByteArray, level: int, barricades: Dictionary,
		dam_levels: int) -> PackedByteArray:
	var cells := map.grid.cells()
	var out := PackedByteArray()
	out.resize(cells.size())
	out.fill(0)
	for i in cells.size():
		if mask[i] == 0:
			continue
		var h := map.height_at(cells[i])
		if barricades.has(cells[i]):
			h += dam_levels
		if h < level:
			out[i] = 1
	return out


## The water sources: every WATER cell of the grid with a passable neighbour, ascending
## grid.index. Cells off the grid are never sources. LT-190: on a two-front map only water east
## of the spine (the sea side; the generator writes the west coast as SEA too).
static func sources(map: MapDef, mask: PackedByteArray) -> Array[Vector2i]:
	var grid := map.grid
	var out: Array[Vector2i] = []
	for c in grid.cells():
		if map.kind_at(c) != MapDef.Kind.WATER:
			continue
		if map.two_front and map.side_of(c) <= 0:
			continue
		for nb in grid.neighbours(c):
			if mask[grid.index(nb)] == 1:
				out.append(c)
				break
	return out


## Capacity per grid.index: POCKET_CAPACITY for a pocket cell, else 1. Pockets are peeled
## leaves: a passable cell, not an entry / the spawn, with <= 1 walkable (PATH) neighbour
## left, peeled round by round (ascending index per round) until none is left. Every PATH
## neighbour counts, the floor and L too, so a channel that runs into the floor is no dead end.
static func capacities(map: MapDef, mask: PackedByteArray) -> PackedByteArray:
	var grid := map.grid
	var cells := grid.cells()
	var n := cells.size()
	var walk := map.walk_mask()
	var cap := PackedByteArray()
	cap.resize(n)
	cap.fill(1)
	var gone := PackedByteArray()
	gone.resize(n)
	gone.fill(0)
	while true:
		var leaves: Array[int] = []
		for i in n:
			if mask[i] == 0 or gone[i] == 1:
				continue
			var c := cells[i]
			if c == map.spawn or map.entries.has(c):
				continue
			var degree := 0
			for nb in grid.neighbours(c):
				var j := grid.index(nb)
				if walk[j] == 1 and gone[j] == 0:
					degree += 1
			if degree <= 1:
				leaves.append(i)
		if leaves.is_empty():
			break
		for i in leaves:
			gone[i] = 1
			cap[i] = POCKET_CAPACITY
	return cap


## The flood of `volume` cells of capacity: a multi-source Dijkstra from `src` (cost 0) over
## the passable cells, entering cell i costs UNITS_PER_CELL + water_extra[i] (empty = 0). Pops
## come in (cost, index) order and that is the take order. A cell in `barricade_at` is passed
## (expanded at its extra cost) but never taken; every other popped cell is taken and uses its
## capacity; the flood stops once the volume is used up (a capacity-2 cell with 1 left is still
## taken) or nothing is left to pop.
@warning_ignore("integer_division")
static func compute(map: MapDef, mask: PackedByteArray, cap: PackedByteArray,
		src: Array[Vector2i], water_extra: PackedInt64Array, volume: int,
		barricade_at: Dictionary) -> Result:
	var grid := map.grid
	var cells := grid.cells()
	var n := cells.size()
	var res := Result.new()
	var dist := PackedInt64Array()
	dist.resize(n)
	dist.fill(WalkField.UNREACHED)
	var heap := _Heap.new()
	for s in src:
		var si := grid.index(s)
		if dist[si] == WalkField.UNREACHED:
			dist[si] = 0
			heap.push(si)
	var left := volume
	while left > 0 and not heap.is_empty():
		var key := heap.pop()
		var i := key % n
		var c := key / n
		if c != dist[i]:
			continue  # stale entry
		if mask[i] == 1 and not barricade_at.has(cells[i]):
			res.cells.append(cells[i])
			res.cost.append(c)
			res.bands.append((c - SimTime.UNITS_PER_CELL) / (BAND_CELLS * SimTime.UNITS_PER_CELL))
			left -= cap[i]
			if left <= 0:
				break
		for nb in grid.neighbours(cells[i]):
			var j := grid.index(nb)
			if mask[j] == 0:
				continue
			var extra := water_extra[j] if not water_extra.is_empty() else 0
			var nc := c + SimTime.UNITS_PER_CELL + extra
			if dist[j] == WalkField.UNREACHED or nc < dist[j]:
				dist[j] = nc
				heap.push(nc * n + j)
	return res


## The gradient: how many of `n` Deep Ones go to each band 0 .. B-1 (B = max(bands) + 1).
## Weight B - k ("linear") or 1 for the last band only ("front"); a band with no cell weighs
## 0. Largest remainder in integers; leftovers one each to the largest remainders, ties to
## the lower band (nearer the sea). Empty with no cell; all zero for n == 0.
@warning_ignore("integer_division")
static func split(n: int, bands: PackedInt64Array, falloff: String) -> PackedInt64Array:
	var out := PackedInt64Array()
	if bands.is_empty():
		return out
	var b_count := 0
	for b in bands:
		b_count = maxi(b_count, b + 1)
	out.resize(b_count)
	out.fill(0)
	if n <= 0:
		return out
	var present := PackedByteArray()
	present.resize(b_count)
	present.fill(0)
	for b in bands:
		present[b] = 1
	var w := PackedInt64Array()
	w.resize(b_count)
	var total := 0
	for k in b_count:
		var wk := 0
		if present[k] == 1:
			if falloff == "front":
				wk = 1 if k == b_count - 1 else 0
			else:
				wk = b_count - k
		w[k] = wk
		total += wk
	var rem := PackedInt64Array()
	rem.resize(b_count)
	var given := 0
	for k in b_count:
		out[k] = n * w[k] / total
		rem[k] = n * w[k] % total
		given += out[k]
	var order: Array[int] = []
	for k in b_count:
		order.append(k)
	order.sort_custom(func(a: int, b: int) -> bool:
		return rem[a] > rem[b] or (rem[a] == rem[b] and a < b))
	for t in n - given:
		out[order[t]] += 1
	return out


## A binary min-heap of int keys (WalkField's, an object so the array is not copied by value).
class _Heap:
	extends RefCounted

	var _a := PackedInt64Array()

	func is_empty() -> bool:
		return _a.is_empty()

	func push(key: int) -> void:
		_a.append(key)
		var i := _a.size() - 1
		while i > 0:
			@warning_ignore("integer_division")
			var parent := (i - 1) / 2
			if _a[parent] <= _a[i]:
				break
			var t := _a[parent]
			_a[parent] = _a[i]
			_a[i] = t
			i = parent

	func pop() -> int:
		var top := _a[0]
		var last := _a[_a.size() - 1]
		_a.resize(_a.size() - 1)
		if _a.is_empty():
			return top
		_a[0] = last
		var i := 0
		var n := _a.size()
		while true:
			var l := 2 * i + 1
			if l >= n:
				break
			var s := l
			if l + 1 < n and _a[l + 1] < _a[l]:
				s = l + 1
			if _a[i] <= _a[s]:
				break
			var t := _a[s]
			_a[s] = _a[i]
			_a[i] = t
			i = s
		return top
