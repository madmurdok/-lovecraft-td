class_name TerraceBuilder
extends RefCounted
## LT-162 (LT-149 §3 D5, H3): the raised b2 board as pure geometry, no nodes. Board3D drapes
## the BoardViewport texture over it, as over BoardPlane. One floor quad covers the plane rect
## at y = 0; every raised cell adds its tile (the CellLook 12-gon on hex, the plain
## GridTopology polygon when there is no look: square maps) as a fan at its height (height_at:
## LT-235's ground level plus the kind's terrace), and a wall
## quad per polygon segment where it is higher than the cell across that edge (or the map
## edge). Only the higher side builds a wall, so each edge gets at most one. Cells at h 0 add
## nothing: the floor already shows them, with the same UV.
## UV: a vertex's UV is the flat plane's UV at its xz (uv_at), so every ground draw in the
## SubViewport (lights, fog, rings, plates, fx) lands on the tops unchanged. A wall samples
## the top WALL_INSET inside its edge, times a vertex shade from SHADE_TOP to SHADE_FOOT
## (display-space values: Board3D's material reads vertex colours as sRGB).
## Points are in cells (x, z = board x, y), the same space as BoardPlane.

const H := 0.2  ## owner Q2 (LT-149): "Terrace, h 0.2, скалы 0.3 (Recommended)"; land tops
const ROCK_H := 0.3  ## 1.5 H: MapDef v2's ROCK (LT-174); a v1 map has no rock kind
## LT-235 (LT-210 §3.3): a map v3 ground level raises a cell's surface STEP cells per level,
## under its terrace (height_of). v1/v2 maps have level 0 everywhere: terrace only.
const STEP := 0.08
const WALL_INSET := 0.05  ## cells: a wall samples the top this far inside its edge
const SHADE_TOP := 0.62  ## wall vertex shade at the lip
const SHADE_FOOT := 0.38  ## wall vertex shade at the foot


## The surface height (cells) of a MapDef kind: land (BUILDABLE) at H, ROCK (map v2 only,
## LT-174) at ROCK_H; PATH (channels, entries, the lighthouse) and WATER at 0. -1 (off the map)
## is 0 too. A v1 map has no ROCK, so its heights are unchanged.
static func height_of(kind: int) -> float:
	match kind:
		MapDef.Kind.BUILDABLE:
			return H
		MapDef.Kind.ROCK:
			return ROCK_H
	return 0.0


## LT-235 (LT-210 §3.3): the surface height (cells) of `cell` on map `m`: its ground level
## (MapDef.height_at) times STEP plus the terrace of its kind (height_of). Off the map: 0.
static func height_at(m: MapDef, cell: Vector2i) -> float:
	if not m.grid.contains(cell):
		return 0.0
	return m.height_at(cell) * STEP + height_of(m.kind_at(cell))


## LT-235 (LT-210 §3.3; was LT-163's LEVELS): the distinct surface heights of map `m`, top
## down, always ending at 0 (the floor, and every point off the map). BoardView.cell_at_screen
## tries a plane per level. At most (TOP + 1) x 3 entries.
static func levels(m: MapDef) -> Array[float]:
	var seen := {0.0: true}
	for c in m.grid.cells():
		seen[height_at(m, c)] = true
	var out: Array[float] = []
	for h: float in seen.keys():
		out.append(h)
	out.sort()
	out.reverse()
	return out


## The flat plane's UV at board point `p` (cells) for a plane covering `rect`: (0, 0) at its
## top-left, (1, 1) at its bottom-right, as PlaneMesh maps the SubViewport texture.
static func uv_at(p: Vector2, rect: Rect2) -> Vector2:
	return (p - rect.position) / rect.size


## Mesh arrays (Mesh.ARRAY_MAX; vertices, UVs and colours, unindexed triangles) for map `m`
## drawn with `look` (null: plain grid polygons) under a plane covering `rect`, or [] when no
## cell of `m` is raised (the caller keeps BoardPlane).
## LT-244 (§6): `town` (off-map cell id -> surface height, TownPlan.heights) adds those cells as
## extra raised cells after the map's, by the same rule: a top at their height, a wall where
## they are higher than the cell across (map, town or nothing); a map cell next to a town cell
## reads the town height across that edge, so equal heights build no wall.
static func build(m: MapDef, look: CellLook, rect: Rect2,
		town: Dictionary[Vector2i, float] = {}) -> Array:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var g := m.grid
	var cells: Array[Vector2i] = g.cells().duplicate()  # the grid's own array: never append to it
	var extra: Array[Vector2i] = []
	extra.assign(town.keys())
	extra.sort()  # a fixed order: the same town, the same vertex stream
	cells.append_array(extra)
	for c in cells:
		var hc := _height(m, town, c)
		if hc <= 0.0:
			continue
		var poly := look.polygon(c) if look != null else g.polygon(c)
		var n := poly.size()
		var segs := 2 if look != null else 1  # polygon segments per grid edge
		var ctr := g.centre(c)
		for i in n:
			_tri(verts, uvs, cols, rect, [Vector3(ctr.x, hc, ctr.y),
				_at(poly[i], hc), _at(poly[(i + 1) % n], hc)])
		for e in n / segs:  # look: corner, midpoint per grid edge; plain: one corner per edge
			var nb := _across(g, c, e)
			var hn := _height(m, town, nb)
			if hn >= hc:
				continue
			for k in segs:
				var i := segs * e + k
				_wall(verts, uvs, cols, rect, poly[i], poly[(i + 1) % n], ctr, hc, hn)
	if verts.is_empty():
		return []
	var r0 := rect.position
	var r1 := rect.end
	_tri(verts, uvs, cols, rect, [_at(r0, 0.0), _at(Vector2(r1.x, r0.y), 0.0), _at(r1, 0.0)])
	_tri(verts, uvs, cols, rect, [_at(r0, 0.0), _at(r1, 0.0), _at(Vector2(r0.x, r1.y), 0.0)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = cols
	return arrays


## Triangles in `arrays` (a build result; [] has none).
static func triangle_count(arrays: Array) -> int:
	if arrays.is_empty():
		return 0
	return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3


## LT-244: the surface height of `c`: its town height when `town` has it, else height_at.
static func _height(m: MapDef, town: Dictionary[Vector2i, float], c: Vector2i) -> float:
	return town.get(c, height_at(m, c))


## The cell across grid edge `e` of `c` (corner e -> e + 1 of g.polygon), maybe off the map:
## `c`'s centre mirrored through that edge's midpoint (CellLook.edge_neighbour's rule).
static func _across(g: GridTopology, c: Vector2i, e: int) -> Vector2i:
	var base := g.polygon(c)
	var ctr := g.centre(c)
	var mid := (base[e] + base[(e + 1) % base.size()]) * 0.5
	return g.cell_at(ctr + (mid - ctr) * 2.0)


static func _at(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)


## One triangle at its plane UV, shade 1.
static func _tri(verts: PackedVector3Array, uvs: PackedVector2Array, cols: PackedColorArray,
		rect: Rect2, pts: Array) -> void:
	for v: Vector3 in pts:
		verts.append(v)
		uvs.append(uv_at(Vector2(v.x, v.z), rect))
		cols.append(Color.WHITE)


## The wall under segment a -> b of a top at `top` down to `foot`: two triangles whose UV is
## the top's, WALL_INSET towards the cell centre `ctr`, shaded SHADE_TOP at the lip to
## SHADE_FOOT at the foot.
static func _wall(verts: PackedVector3Array, uvs: PackedVector2Array, cols: PackedColorArray,
		rect: Rect2, a: Vector2, b: Vector2, ctr: Vector2, top: float, foot: float) -> void:
	var ua := uv_at(a + (ctr - a).normalized() * WALL_INSET, rect)
	var ub := uv_at(b + (ctr - b).normalized() * WALL_INSET, rect)
	var lip := Color(SHADE_TOP, SHADE_TOP, SHADE_TOP)
	var base := Color(SHADE_FOOT, SHADE_FOOT, SHADE_FOOT)
	for q: Array in [[_at(a, top), ua, lip], [_at(b, top), ub, lip], [_at(b, foot), ub, base],
			[_at(a, top), ua, lip], [_at(b, foot), ub, base], [_at(a, foot), ua, base]]:
		verts.append(q[0])
		uvs.append(q[1])
		cols.append(q[2])
