extends RefCounted
## LT-244/S1 PROTOTYPE (throwaway, not production): Innsmouth as extra hex/Voronoi cells west of
## column 0. Builds one vertex-coloured mesh: town tiles (the board's CellLook 12-gons, so the
## jittered corners shared with column 0 match exactly), walls where the town plateau ends,
## houses on lot cells, a church, and mock walkers in the streets. Used only by
## tools/proto/lt244_probe.gd for the design note's screenshots. The production design (TownPlan,
## tiles drawn into the board texture, TerraceBuilder walls) is in docs/design/LT-244-innsmouth-town.md.

enum Role {STREET, LOT, YARD, CHURCH, HEATH}

const HOUSE_GAP := 0.05  ## every house vertex stays at x <= -HOUSE_GAP (never over a board cell)
const SHADE_TOP := 0.62
const SHADE_FOOT := 0.38
const COLOR_STREET := Color(0.47, 0.40, 0.30)  # BoardPalette.COLOR_CHANNEL_LAND
const COLOR_LOT := Color(0.27, 0.31, 0.25)  # a shade darker than Board.COLOR_BUILDABLE
const COLOR_YARD := Color(0.30, 0.36, 0.28)  # Board.COLOR_BUILDABLE
const COLOR_HEATH := Color(0.26, 0.27, 0.25)
const WALLS: Array[Color] = [Color(0.38, 0.42, 0.43), Color(0.43, 0.39, 0.34),
	Color(0.34, 0.37, 0.42), Color(0.40, 0.43, 0.38)]
const ROOFS: Array[Color] = [Color(0.20, 0.24, 0.29), Color(0.29, 0.23, 0.24),
	Color(0.21, 0.28, 0.26), Color(0.25, 0.25, 0.31)]
const STONE := Color(0.50, 0.51, 0.52)
const WINDOW := Color(0.80, 0.66, 0.30)
const WALKER := Color(0.16, 0.30, 0.27)
const LIGHT_DIR := Vector3(0.35, 0.7, 0.6)


## Town cells: id -> Role, for text columns -depth..-1 (+ `heath` columns of bare ground
## further west) on every row whose column 0 is not water. Streets: each land entry's row, and
## one north-south lane at text column -3 (an odd-r column is a connected zigzag).
static func plan(m: MapDef, depth: int, heath: int) -> Dictionary:
	var g := m.grid
	var out := {}
	var entry_rows := {}
	for e in m.entries:
		var t := g.text_of(e)
		if t.x == 0:
			entry_rows[t.y] = true
	for y in m.height:
		var c0 := g.cell_of_text(0, y)
		if m.kind_at(c0) == MapDef.Kind.WATER:
			continue
		for x in range(-depth - heath, 0):
			var c := g.cell_of_text(x, y)
			var role := Role.LOT
			if x < -depth:
				role = Role.HEATH
			elif entry_rows.has(y) or x == -3:
				role = Role.STREET
			elif x == -2 and y == 6:
				role = Role.CHURCH
			elif _hash(c.x * 31 + c.y * 17) % 7 == 0:
				role = Role.YARD
			out[c] = role
	return out


## Mesh arrays for the plan on map `m` drawn with `look`. Tile heights: the plateau of column
## 0 on that row (MapDef level * STEP) plus the terrace of the role (lots raised like land).
static func build(m: MapDef, look: CellLook, cells: Dictionary, walkers: Array) -> Array:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var g := m.grid
	for cell: Vector2i in cells:
		var role: int = cells[cell]
		var h := top_h(m, cell, role)
		var col: Color = look.tint(cell, _ground_color(role))
		var poly := look.polygon(cell)
		var ctr := g.centre(cell)
		var n := poly.size()
		for i in n:
			_tri(v, c, Vector3(ctr.x, h, ctr.y), _at(poly[i], h), _at(poly[(i + 1) % n], h), col,
				false)
		for e in 6:  # walls where the neighbour is lower (another town cell, water, off-plateau)
			var nb := look.edge_neighbour(cell, e)
			var hn := 0.0
			if cells.has(nb):
				hn = top_h(m, nb, cells[nb])
			elif g.contains(nb):
				hn = TerraceBuilder.height_at(m, nb)
			if hn >= h:
				continue
			for k in 2:
				var i := 2 * e + k
				_wall(v, c, poly[i], poly[(i + 1) % n], h, hn, col)
		match role:
			Role.LOT:
				_house(v, c, ctr, h, _hash(cell.x * 7 + cell.y * 13 + 3))
			Role.CHURCH:
				_church(v, c, ctr, h)
	for w: Vector2 in walkers:
		var cell := g.cell_at(w)
		var h := top_h(m, cell, cells.get(cell, Role.STREET))
		_walker(v, c, w, h)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	return arrays


static func top_h(m: MapDef, cell: Vector2i, role: int) -> float:
	var t := m.grid.text_of(cell)
	var level := m.height_at(m.grid.cell_of_text(0, t.y))
	var base := level * TerraceBuilder.STEP
	if role == Role.STREET or role == Role.HEATH:
		return base
	return base + TerraceBuilder.H


static func _ground_color(role: int) -> Color:
	match role:
		Role.STREET:
			return COLOR_STREET
		Role.YARD:
			return COLOR_YARD
		Role.HEATH:
			return COLOR_HEATH
	return COLOR_LOT


static func _hash(n: int) -> int:
	var x := (n * 73856093) ^ (n * 19349663 + 83492791)
	return absi(x ^ (x >> 7))


static func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


static func _wall(v: PackedVector3Array, c: PackedColorArray, a: Vector2, b: Vector2, h: float,
		hn: float, col: Color) -> void:
	var top := Color(col.r * SHADE_TOP, col.g * SHADE_TOP, col.b * SHADE_TOP)
	var foot := Color(col.r * SHADE_FOOT, col.g * SHADE_FOOT, col.b * SHADE_FOOT)
	v.append_array([_at(a, h), _at(b, h), _at(b, hn), _at(a, h), _at(b, hn), _at(a, hn)])
	c.append_array([top, top, foot, top, foot, foot])


## A house centred near `p` (cells) on a lot at height `y`, clipped west of x = -HOUSE_GAP.
static func _house(v: PackedVector3Array, c: PackedColorArray, p: Vector2, y: float,
		h: int) -> void:
	var w := 0.50 + 0.04 * (h % 5)
	var d := 0.40 + 0.05 * ((h >> 3) % 4)
	var x1 := minf(p.x + w * 0.5, -HOUSE_GAP)
	var x0 := x1 - w if p.x + w * 0.5 > -HOUSE_GAP else p.x - w * 0.5
	if x1 - x0 < 0.3:
		return
	var wall_h := 0.28 + 0.05 * ((h >> 5) % 5)
	var roof_h := 0.20 + 0.04 * ((h >> 7) % 4)
	var wall := WALLS[(h >> 2) % WALLS.size()]
	var roof := ROOFS[(h >> 4) % ROOFS.size()]
	var z0 := p.y - d * 0.5
	var z1 := p.y + d * 0.5
	_box(v, c, x0, x1, z0, z1, y, y + wall_h, wall)
	_gable(v, c, x0, x1, z0, z1, y + wall_h, roof_h, (h >> 11) % 2 == 0, roof, wall)
	if (h >> 13) % 2 == 0:
		_quad(v, c, Vector3(x0 + 0.12, y + wall_h * 0.4, z1 + 0.004),
			Vector3(x0 + 0.2, y + wall_h * 0.4, z1 + 0.004),
			Vector3(x0 + 0.2, y + wall_h * 0.75, z1 + 0.004),
			Vector3(x0 + 0.12, y + wall_h * 0.75, z1 + 0.004), WINDOW, false)


static func _church(v: PackedVector3Array, c: PackedColorArray, p: Vector2, y: float) -> void:
	_box(v, c, p.x - 0.35, p.x + 0.2, p.y - 0.25, p.y + 0.25, y, y + 0.42, STONE)
	_gable(v, c, p.x - 0.35, p.x + 0.2, p.y - 0.25, p.y + 0.25, y + 0.42, 0.26, true, ROOFS[0],
		STONE)
	var tx := p.x - 0.42
	_box(v, c, tx - 0.17, tx + 0.17, p.y - 0.17, p.y + 0.17, y, y + 1.0, STONE)
	var apex := Vector3(tx, y + 1.85, p.y)
	var q := [Vector3(tx - 0.2, y + 1.0, p.y - 0.2), Vector3(tx + 0.2, y + 1.0, p.y - 0.2),
		Vector3(tx + 0.2, y + 1.0, p.y + 0.2), Vector3(tx - 0.2, y + 1.0, p.y + 0.2)]
	for i in 4:
		_tri(v, c, q[i], q[(i + 1) % 4], apex, Color(0.30, 0.34, 0.38))


static func _walker(v: PackedVector3Array, c: PackedColorArray, p: Vector2, y: float) -> void:
	_box(v, c, p.x - 0.09, p.x + 0.09, p.y - 0.07, p.y + 0.07, y, y + 0.34, WALKER)
	_box(v, c, p.x - 0.06, p.x + 0.06, p.y - 0.06, p.y + 0.06, y + 0.34, y + 0.46,
		Color(0.22, 0.38, 0.34))


static func _box(v: PackedVector3Array, c: PackedColorArray, x0: float, x1: float, z0: float,
		z1: float, y0: float, y1: float, col: Color) -> void:
	_quad(v, c, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1),
		col)
	_quad(v, c, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1),
		col)
	_quad(v, c, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0),
		col)
	_quad(v, c, Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0),
		col)
	_quad(v, c, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0),
		col)


## A gable roof over the rectangle at height `y`, ridge along x (`ridge_x`) or z.
static func _gable(v: PackedVector3Array, c: PackedColorArray, x0: float, x1: float, z0: float,
		z1: float, y: float, rise: float, ridge_x: bool, col: Color, end_col: Color) -> void:
	if ridge_x:
		var zm := (z0 + z1) * 0.5
		_quad(v, c, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y + rise, zm),
			Vector3(x0, y + rise, zm), col)
		_quad(v, c, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y + rise, zm),
			Vector3(x0, y + rise, zm), col)
		_tri(v, c, Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(x0, y + rise, zm), end_col)
		_tri(v, c, Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x1, y + rise, zm), end_col)
	else:
		var xm := (x0 + x1) * 0.5
		_quad(v, c, Vector3(x0, y, z0), Vector3(x0, y, z1), Vector3(xm, y + rise, z1),
			Vector3(xm, y + rise, z0), col)
		_quad(v, c, Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(xm, y + rise, z1),
			Vector3(xm, y + rise, z0), col)
		_tri(v, c, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(xm, y + rise, z1), end_col)
		_tri(v, c, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(xm, y + rise, z0), end_col)


static func _quad(v: PackedVector3Array, c: PackedColorArray, a: Vector3, b: Vector3,
		cc: Vector3, d: Vector3, col: Color, shade := true) -> void:
	_tri(v, c, a, b, cc, col, shade)
	_tri(v, c, a, cc, d, col, shade)


static func _tri(v: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3,
		cc: Vector3, col: Color, shade := true) -> void:
	var out := col
	if shade:
		var n := (b - a).cross(cc - a).normalized()
		var k := 0.5 + 0.5 * absf(n.dot(LIGHT_DIR.normalized()))
		out = Color(col.r * k, col.g * k, col.b * k, col.a)
	v.append_array([a, b, cc])
	cols.append_array([out, out, out])
