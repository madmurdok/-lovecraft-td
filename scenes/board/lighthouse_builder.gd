class_name LighthouseBuilder
extends RefCounted
## LT-217 (design §10 row 1): the lighthouse building as pure geometry, no nodes, like
## TerraceBuilder. Look A (§3): a plinth (the union of the lighthouse's hexes, extruded to
## PLINTH_H), then an eight-sided tapering tower with two red bands, a gallery, a cone roof and
## an eight-sided lantern drum standing on the gallery. Plinth, tower and roof are mesh arrays
## (vertices, vertex colours, indices) of one vertex-shaded, unshaded material: a vertex colour
## is albedo x a baked face shade, in display space (Board3D reads vertex colours as sRGB, as
## TerraceBuilder's walls do). The lantern is its own mesh (it changes colour by night).
## Points are in cells (x, z = board x, y); the tower stands on the origin, so a caller places
## the node at the footprint's centre and passes the cells' centres RELATIVE to it.

const HEX_R := 1.0 / 1.7320508075688772  ## the hex circumradius (HexGrid: flat-to-flat 1)
const PLINTH_H := TerraceBuilder.ROCK_H + 0.04  ## 0.34: just above the rock tops
const TOWER_H := 3.0
const TOWER_R_FOOT := 0.54
const TOWER_R_TOP := 0.36
const BAND_FRACTIONS: Array[float] = [0.3, 0.65]  ## the red bands' heights along the tower
const BAND_H := 0.32
const GALLERY_H := 0.10
const GALLERY_R := TOWER_R_TOP + 0.14
const LANTERN_R := TOWER_R_TOP * 0.72
const LANTERN_H := 0.52
const ROOF_H := 0.44
const ROOF_R := LANTERN_R + 0.08
const SIDES := 8
## LT-217 S26: the light beam (beam_arrays). It leaves the lantern and slopes down to meet
## the ground where the ground cone's lit patch begins (LightLook.BEAM_LAND of the reach), so
## the beam and the lit ground read as one light. Its rows (fractions of the run from the
## lantern's side to the landing point) and their alphas on the axis.
const BEAM_ROWS: Array[float] = [0.0, 0.3, 0.7, 1.0]
const BEAM_ROW_A: Array[float] = [0.9, 0.6, 0.4, 0.25]
const BEAM_TOP_W := LANTERN_R * 0.8  ## half width (and half height) at the lantern's side
## The vertical sheet's half height at the landing point: a lighthouse lens flattens the beam,
## so it stays thin in height while it widens across like the ground cone.
const BEAM_END_H := 0.3
const TOP_LIMIT := 4.5  ## §4: a roof tip above this hides ground beyond the rock band

const STONE := Color(0.74, 0.72, 0.66)
const BAND := Color(0.55, 0.18, 0.16)
const TRIM := Color(0.30, 0.28, 0.30)  ## gallery and roof
const PLINTH := Color(0.46, 0.44, 0.42)
const LIGHT_DIR := Vector3(-0.5, 0.8, 0.6)  ## the baked shade's fake sun (near-left)
const SHADE_MIN := 0.45


## The plinth: each centre's hex (pointy-top, as HexGrid.polygon) from y 0 to `h` (PLINTH_H;
## LT-243: the painted look's is taller), coloured `col`. Walls are built only on edges no
## other listed hex shares, so it is the union's outline.
## `centres` are cell centres in cells relative to the tower axis.
static func build_plinth(centres: Array[Vector2], h := PLINTH_H, col := PLINTH) -> Array:
	var st := _Soup.new()
	for c in centres:
		var corners: Array[Vector2] = []
		for i in 6:  # screen-clockwise from the top, as HexGrid.polygon
			var a := deg_to_rad(60.0 * i)
			corners.append(c + Vector2(sin(a), -cos(a)) * HEX_R)
		var top: Array[Vector3] = []
		for p in corners:
			top.append(Vector3(p.x, h, p.y))
		st.fan(top, col)
		for i in 6:
			var p0 := corners[i]
			var p1 := corners[(i + 1) % 6]
			var mid := (p0 + p1) * 0.5
			if _shared(centres, c, mid):
				continue
			var n := Vector3(mid.x - c.x, 0.0, mid.y - c.y).normalized()
			st.quad(Vector3(p0.x, 0.0, p0.y), Vector3(p1.x, 0.0, p1.y),
				Vector3(p1.x, h, p1.y), Vector3(p0.x, h, p0.y), n, col)
	return st.arrays()


## The tower body, red bands, gallery and roof as one array set, standing on y = PLINTH_H.
static func build_tower(look := LighthouseLook.PROCEDURAL) -> Array:
	assert(look == LighthouseLook.PROCEDURAL)
	var st := _Soup.new()
	var y := PLINTH_H
	st.frustum(TOWER_R_FOOT, TOWER_R_TOP, y, TOWER_H, STONE)
	for f in BAND_FRACTIONS:
		var r := lerpf(TOWER_R_FOOT, TOWER_R_TOP, f) + 0.012
		st.frustum(r, r, y + TOWER_H * f - BAND_H * 0.5, BAND_H, BAND)
	y += TOWER_H
	st.frustum(GALLERY_R, GALLERY_R, y, GALLERY_H, TRIM)
	y += GALLERY_H + LANTERN_H  # the lantern is its own mesh
	st.frustum(ROOF_R, 0.0, y, ROOF_H, TRIM)
	return st.arrays()


## The lantern drum (8 sides), centred on `lantern_point()`.
static func lantern_mesh(_look := LighthouseLook.PROCEDURAL) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = LANTERN_R
	m.bottom_radius = LANTERN_R
	m.height = LANTERN_H
	m.radial_segments = SIDES
	m.rings = 1
	return m


## The lantern's centre relative to the tower axis on the ground: the lens pivots turn about it.
static func lantern_point(_look := LighthouseLook.PROCEDURAL) -> Vector3:
	return Vector3(0.0, PLINTH_H + TOWER_H + GALLERY_H + LANTERN_H * 0.5, 0.0)


## The roof tip's height in cells (4.40).
static func top_h(_look := LighthouseLook.PROCEDURAL) -> float:
	return PLINTH_H + TOWER_H + GALLERY_H + LANTERN_H + ROOF_H


## A lens bar: a thin box on the lantern's side at +x (the beam axis, yaw 0), centred on the
## pivot's origin before the offset; the node places it at LANTERN_R.
static func lens_mesh() -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(0.06, LANTERN_H * 0.8, LANTERN_R * 0.9)
	return m


## LT-217 S26: the beam in a lens pivot's frame (origin at lantern_point(), +x the beam's
## axis, the ground `drop` cells below): two crossed sheets on a straight axis from the
## lantern's side (x = LANTERN_R, y = 0) down to the landing point on the ground
## (x = LightLook.BEAM_LAND x `reach`, y = -drop). The sheet across the axis is level
## across and widens from BEAM_TOP_W to the ground cone's half width there (`half_width_ratio`
## x the landing distance), so it meets the lit patch edge to edge; the other stands in the
## beam's vertical plane and grows only to BEAM_END_H, so the beam reads as a bright line from
## any yaw under the board camera. Vertex alpha is the brightness: BEAM_ROW_A on the axis at
## each of the BEAM_ROWS, 0 on the sheets' long edges (soft sides). 24 triangles.
static func beam_arrays(half_width_ratio: float, reach: float, drop: float) -> Array:
	var x0 := LANTERN_R
	var x1 := LightLook.BEAM_LAND * reach
	var w_end := half_width_ratio * x1
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for sheet in 2:
		var b := verts.size()
		for r in BEAM_ROWS.size():
			var f := BEAM_ROWS[r]
			var c := Vector3(lerpf(x0, x1, f), -drop * f, 0.0)
			var side := Vector3(0.0, 0.0, lerpf(BEAM_TOP_W, w_end, f)) if sheet == 0 \
				else Vector3(0.0, lerpf(BEAM_TOP_W, BEAM_END_H, f), 0.0)
			for p: Vector3 in [c - side, c, c + side]:
				verts.append(p)
			for a: float in [0.0, BEAM_ROW_A[r], 0.0]:
				cols.append(Color(1.0, 1.0, 1.0, a))
		for r in BEAM_ROWS.size() - 1:
			var o := b + r * 3  # this row's left edge; the next row is o + 3
			for t: int in [0, 1, 4, 0, 4, 3, 1, 2, 5, 1, 5, 4]:
				idx.append(o + t)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	return arrays


## Triangles in a build_* result.
static func tris(arrays: Array) -> int:
	return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3


## True when another centre in `centres` has `mid` (an edge midpoint of `c`'s hex) on its own
## outline, i.e. sits exactly one cell across that edge.
static func _shared(centres: Array[Vector2], c: Vector2, mid: Vector2) -> bool:
	var other := c + (mid - c) * 2.0
	for o in centres:
		if o != c and o.distance_to(other) < 0.01:
			return true
	return false


## Accumulates vertices with the baked face shade.
class _Soup:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()

	func shade(n: Vector3, col: Color) -> Color:
		var s := lerpf(SHADE_MIN, 1.0, clampf(n.dot(LIGHT_DIR.normalized()) * 0.5 + 0.5, 0.0, 1.0))
		return Color(col.r * s, col.g * s, col.b * s)

	func fan(poly: Array[Vector3], col: Color) -> void:  ## an upward convex polygon
		var base := v.size()
		var k := shade(Vector3.UP, col)
		for p in poly:
			v.append(p)
			c.append(k)
		for i in range(1, poly.size() - 1):
			ix.append_array([base, base + i + 1, base + i])  # counter-clockwise seen from above

	## a, b along the bottom, then the top edge back: counter-clockwise seen from outside.
	func quad(a: Vector3, b: Vector3, b2: Vector3, a2: Vector3, n: Vector3, col: Color) -> void:
		var base := v.size()
		var k := shade(n, col)
		for p in [a, b, b2, a2]:
			v.append(p)
			c.append(k)
		ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	## An 8-sided frustum from y0 up h, radii r0 (foot) and r1 (top; 0 = a cone), a cap on
	## top when r1 > 0 and a floor is never built (hidden). Corners at 22.5 degrees (a flat
	## face faces +z, the camera).
	func frustum(r0: float, r1: float, y0: float, h: float, col: Color) -> void:
		var y1 := y0 + h
		for i in SIDES:
			var a0 := TAU * (i + 0.5) / SIDES
			var a1 := TAU * (i + 1.5) / SIDES
			var d0 := Vector3(sin(a0), 0.0, cos(a0))
			var d1 := Vector3(sin(a1), 0.0, cos(a1))
			var n := (d0 + d1).normalized()
			quad(d0 * r0 + Vector3(0, y0, 0), d1 * r0 + Vector3(0, y0, 0),
				d1 * r1 + Vector3(0, y1, 0), d0 * r1 + Vector3(0, y1, 0), n, col)
		if r1 > 0.0:
			var cap: Array[Vector3] = []
			for i in SIDES:
				var a := TAU * (i + 0.5) / SIDES
				cap.append(Vector3(sin(a) * r1, y1, cos(a) * r1))
			fan(cap, col)

	func arrays() -> Array:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_INDEX] = ix
		return a
