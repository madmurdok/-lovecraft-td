class_name CellLook
extends RefCounted
## LT-160 (LT-149 §1 D1 a, D2, D3): the drawn shape of a hex cell, a 12-gon. Every hex corner
## moves by an offset hashed from its unjittered position and the map seed, and every edge gets
## one midpoint pushed along the edge normal, so all cells sharing a corner or an edge agree
## and the tiles stay seam-free. Presentation only (G17): nothing in sim/ reads these polygons;
## ids, neighbours, centres, ranges and routes stay hex (LT-149 §2). Square maps get no look
## (for_map returns null), so their tiles stay GridTopology.polygon (LT-108 identity).
## Points are in cells, like GridTopology.polygon; BoardView.cell_polygon maps them to px.

enum Seam {NONE, FAINT, COAST}

const CORNER_AMP := 0.15  ## D2: max corner offset per axis (cells)
const MID_AMP := 0.08  ## D2: max midpoint push along the edge normal (cells)
const TINT := 0.05  ## D3: a cell's fill is its kind colour x (1 +- TINT), hashed
const KEY_SCALE := 64.0  ## corners are keyed (and placed) on a 1/64-cell lattice
const SEAM_FAINT := Color(0, 0, 0, 0.16)  ## D3: between two land cells
const SEAM_COAST := Color(0, 0, 0, 0.40)  ## D3: land against channel, sea or the map edge
const SEAM_FAINT_PX := 1.0
const SEAM_COAST_PX := 1.5
const _SALT_CORNER := 1
const _SALT_MID := 2
const _SALT_TINT := 3

var grid: GridTopology
var map_seed: int
var _polys: Dictionary[Vector2i, PackedVector2Array] = {}


func _init(p_grid: GridTopology, p_seed: int) -> void:
	grid = p_grid
	map_seed = p_seed


## The look of `m`, or null when its grid is not hex. The seed is hashed from the map's size
## and kinds: MapDef v1 carries no generator seed (LT-109 may add one), so two different maps
## get different jitter and one map always the same.
static func for_map(m: MapDef) -> CellLook:
	if m == null or m.grid == null or m.grid.kind() != "hex":
		return null
	var kinds := PackedByteArray()
	for c in m.grid.cells():
		kinds.append(m.kind_at(c))
	return CellLook.new(m.grid, hash([m.width, m.height, kinds]))


## The 12-gon of `cell` in cells: corner i, then the midpoint of edge i (corner i -> i + 1),
## in GridTopology.polygon's order. A copy: callers may move its points.
func polygon(cell: Vector2i) -> PackedVector2Array:
	if not _polys.has(cell):
		_polys[cell] = _build(cell)
	return _polys[cell].duplicate()


## `color` shaded by this cell's hashed factor in [1 - TINT, 1 + TINT]; alpha kept.
func tint(cell: Vector2i, color: Color) -> Color:
	var v := 1.0 + _hash2(cell, _SALT_TINT).x * TINT
	return Color(color.r * v, color.g * v, color.b * v, color.a)


## The cell across hex edge `i` of `cell` (polygon points 2i, 2i + 1, 2i + 2); it may be off
## the map (check grid.contains). Its centre mirrors `cell`'s through the edge midpoint.
func edge_neighbour(cell: Vector2i, i: int) -> Vector2i:
	var base := grid.polygon(cell)
	var c := grid.centre(cell)
	var mid := (base[i] + base[(i + 1) % base.size()]) * 0.5
	return grid.cell_at(c + (mid - c) * 2.0)


## D3: the seam between a cell of kind `a` and one of kind `b` (-1: off the map). Raised
## cells are land (BUILDABLE) and, on map v2, ROCK (LT-174); PATH (channels) and WATER lie at
## sea level. Faint between raised cells of one kind, none inside one stretch of water, a firm
## coast where a raised cell meets anything else (rock against land too: they differ in height).
static func seam_of(a: int, b: int) -> Seam:
	if b < 0:
		return Seam.COAST if _raised(a) else Seam.NONE
	if a == b:
		return Seam.FAINT if _raised(a) else Seam.NONE
	if _raised(a) or _raised(b):
		return Seam.COAST
	return Seam.FAINT  # channel against open water


## LT-174: whether kind `k` stands above sea level (TerraceBuilder.height_of > 0).
static func _raised(k: int) -> bool:
	return k == MapDef.Kind.BUILDABLE or k == MapDef.Kind.ROCK


func _build(cell: Vector2i) -> PackedVector2Array:
	var base := grid.polygon(cell)
	var n := base.size()
	var out := PackedVector2Array()
	for i in n:
		var ka := _key(base[i])
		var kb := _key(base[(i + 1) % n])
		var ja := _corner(ka)
		var jb := _corner(kb)
		out.append(ja)
		# The edge's ends in lexicographic key order, so both cells push the same way.
		var lo := ka
		var hi := kb
		if kb.x < ka.x or (kb.x == ka.x and kb.y < ka.y):
			lo = kb
			hi = ka
		var nrm := Vector2(hi - lo).orthogonal().normalized()
		var t := _hash2(lo + hi, _SALT_MID).x  # lo + hi: the unjittered midpoint's key x 2
		out.append((ja + jb) * 0.5 + nrm * t * MID_AMP)
	return out


## A corner's lattice key: integer, so the cells sharing the corner agree exactly.
func _key(p: Vector2) -> Vector2i:
	return Vector2i((p * KEY_SCALE).round())


## The jittered corner of lattice key `k`, the same for every cell sharing it.
func _corner(k: Vector2i) -> Vector2:
	return Vector2(k) / KEY_SCALE + _hash2(k, _SALT_CORNER) * CORNER_AMP


## Two values in [-1, 1] hashed from `k`, the map seed and `salt`.
func _hash2(k: Vector2i, salt: int) -> Vector2:
	var h := hash([k, map_seed, salt])
	return Vector2(float(h & 0xFFFF) / 65535.0 - 0.5, float((h >> 16) & 0xFFFF) / 65535.0 - 0.5) \
		* 2.0
