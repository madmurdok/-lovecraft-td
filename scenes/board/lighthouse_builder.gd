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
## LT-217 S22: the light shaft (shaft_arrays). The foot is where the ground cone shows clear
## of the plinth; the alphas are tuned so the cells under the shaft stay readable.
const SHAFT_FOOT := 2.0
const SHAFT_TOP_W := LANTERN_R * 0.8
const SHAFT_TOP_A := 0.8
const SHAFT_FOOT_A := 0.3
const TOP_LIMIT := 4.5  ## §4: a roof tip above this hides ground beyond the rock band

const STONE := Color(0.74, 0.72, 0.66)
const BAND := Color(0.55, 0.18, 0.16)
const TRIM := Color(0.30, 0.28, 0.30)  ## gallery and roof
const PLINTH := Color(0.46, 0.44, 0.42)
const LIGHT_DIR := Vector3(-0.5, 0.8, 0.6)  ## the baked shade's fake sun (near-left)
const SHADE_MIN := 0.45


## The plinth: each centre's hex (pointy-top, as HexGrid.polygon) from y 0 to PLINTH_H. Walls
## are built only on edges no other listed hex shares, so it is the union's outline.
## `centres` are cell centres in cells relative to the tower axis.
static func build_plinth(centres: Array[Vector2]) -> Array:
	var st := _Soup.new()
	for c in centres:
		var corners: Array[Vector2] = []
		for i in 6:  # screen-clockwise from the top, as HexGrid.polygon
			var a := deg_to_rad(60.0 * i)
			corners.append(c + Vector2(sin(a), -cos(a)) * HEX_R)
		var top: Array[Vector3] = []
		for p in corners:
			top.append(Vector3(p.x, PLINTH_H, p.y))
		st.fan(top, PLINTH)
		for i in 6:
			var p0 := corners[i]
			var p1 := corners[(i + 1) % 6]
			var mid := (p0 + p1) * 0.5
			if _shared(centres, c, mid):
				continue
			var n := Vector3(mid.x - c.x, 0.0, mid.y - c.y).normalized()
			st.quad(Vector3(p0.x, 0.0, p0.y), Vector3(p1.x, 0.0, p1.y),
				Vector3(p1.x, PLINTH_H, p1.y), Vector3(p0.x, PLINTH_H, p0.y), n, PLINTH)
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


## LT-217 S22: the light shaft from the lantern down to the ground, in a lens pivot's frame
## (origin at lantern_point(), +x the beam's axis, the ground `drop` cells below): two crossed
## sheets, each a tapered strip from the lantern's side (half width SHAFT_TOP_W) to the ground
## point SHAFT_FOOT cells out (half width the cone's, `half_width_ratio` x SHAFT_FOOT). Vertex
## alpha is the brightness: SHAFT_TOP_A on the axis at the lantern, SHAFT_FOOT_A at the
## foot, 0 on the sheets' long edges (soft sides). 8 triangles. The sheet across the axis lies
## along the ground's horizontal; the other stands in the beam's vertical plane, so the
## shaft reads from any yaw under the board camera.
static func shaft_arrays(drop: float, half_width_ratio: float) -> Array:
	var top := Vector3(LANTERN_R, 0.0, 0.0)
	var foot := Vector3(SHAFT_FOOT, -drop, 0.0)
	var w1 := half_width_ratio * SHAFT_FOOT
	var across := Vector3(0.0, 0.0, 1.0)
	var up := Vector3(drop, SHAFT_FOOT - LANTERN_R, 0.0).normalized()  # ⊥ axis, in its plane
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for side: Vector3 in [across, up]:
		var b := verts.size()
		for p: Vector3 in [top - side * SHAFT_TOP_W, top, top + side * SHAFT_TOP_W,
				foot - side * w1, foot, foot + side * w1]:
			verts.append(p)
		for a: float in [0.0, SHAFT_TOP_A, 0.0, 0.0, SHAFT_FOOT_A, 0.0]:
			cols.append(Color(1.0, 1.0, 1.0, a))
		for t: int in [0, 1, 4, 0, 4, 3, 1, 2, 5, 1, 5, 4]:
			idx.append(b + t)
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
