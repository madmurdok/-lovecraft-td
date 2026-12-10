class_name InnsmouthStrip
extends MeshInstance3D
## LT-240 (LT-210 §1.3, §14 X): the town of Innsmouth as a non-playable backdrop strip west of
## column 0 of a two-front hex map (the land side is on the left, LT-235). Presentation only:
## no sim cell, no pick, no camera change. A flat shore, lanes where the land entries leave the
## board, and a few rows of dark gabled and gambrel houses with a church spire, one mesh with
## one surface (one draw call) in the board's world frame (1 unit = 1 cell, +Z the near row).
## Everything stands at x <= -GAP, so it never lies over a cell (the leftmost cell edge is x = 0,
## the camera never yaws and a vertical face is seen from the east or the south only).
## Lighting feeds `set_light`: the vertex colours (display space) are multiplied by the ambient
## like the 2D board is by its CanvasModulate; the few lit windows (vertex alpha < 0.9) fade
## towards full colour with `night`. The geometry is a pure function of the map (no random
## draw, no clock), so a map draws the same town every time.
## Shown when `fits(map)`: a two-front hex map whose column 0 holds at least MIN_LAND_ROWS cells
## that are not water; any other map (one-front, square, a west coast of water) shows nothing.

const GAP := 0.3  ## cells between column 0's west edge (x = 0) and the nearest wall or lot
const DEPTH := 2.6  ## cells of shore (and houses) west of the gap: two columns of lots
const VIEW_DEPTH := 3.0  ## cells west of x = 0 the camera shows at zoom 1 / may pan to (>= GAP + DEPTH)
const MIN_LAND_ROWS := 4
const SHORE_Y := 0.02  ## cells above the board plane (it spills 1 cell west of the map)
const LANE_Y := 0.035
const LANE_W := 0.5  ## cells, a lane's width (along z)
const LOT := Vector2(1.15, 0.95)  ## cells, a house's lot (x, z)
const WINDOW_ALPHA := 0.5  ## vertex alpha that marks a lit window for the shader

const SHORE_COLOR := Color(0.24, 0.26, 0.23)
const LANE_COLOR := Color(0.42, 0.36, 0.27)
const WALLS: Array[Color] = [Color(0.38, 0.42, 0.43), Color(0.43, 0.39, 0.34),
	Color(0.34, 0.37, 0.42), Color(0.40, 0.43, 0.38)]
const ROOFS: Array[Color] = [Color(0.20, 0.24, 0.29), Color(0.29, 0.23, 0.24),
	Color(0.21, 0.28, 0.26), Color(0.25, 0.25, 0.31)]
const STONE := Color(0.50, 0.51, 0.52)  ## the church
const WINDOW_COLOR := Color(0.80, 0.66, 0.30, WINDOW_ALPHA)
const GABLE: Array[Vector2] = [Vector2(0, 0), Vector2(0.5, 1), Vector2(1, 0)]
const GAMBREL: Array[Vector2] = [Vector2(0, 0), Vector2(0.17, 0.62), Vector2(0.5, 1),
	Vector2(0.83, 0.62), Vector2(1, 0)]
const LIGHT_DIR := Vector3(0.35, 0.7, 0.6)  ## towards the sun, for the flat face shade

const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec3 ambient = vec3(1.0);
uniform float night = 0.0;
varying vec4 vc;
void vertex() { vc = COLOR; }
void fragment() {
	float lit = step(vc.a, 0.9);
	vec3 c = vc.rgb * mix(ambient, vec3(1.0), lit * night);
	ALBEDO = c;
}
"""

var material: ShaderMaterial
var triangles := 0  ## triangles in the current mesh (0 while hidden)


func _init() -> void:
	name = "InnsmouthStrip"
	var sh := Shader.new()
	sh.code = SHADER_CODE
	material = ShaderMaterial.new()
	material.shader = sh
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## The rule: a two-front hex map with land on its west edge (see the class note).
static func fits(m: MapDef) -> bool:
	return m != null and m.two_front and m.grid != null and m.grid.kind() == "hex" \
		and not west_rows(m).is_empty()


## Cells the camera's land-side fit and pan bounds grow west of column 0 so the town is in
## view: VIEW_DEPTH when the strip shows on `m`, else 0 (every other map is unchanged).
static func view_extent(m: MapDef) -> float:
	return VIEW_DEPTH if fits(m) else 0.0


## The z (cells) of the centres of the non-water cells of column 0, ascending.
static func west_rows(m: MapDef) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for c in m.grid.cells():
		if m.grid.text_of(c).x == 0 and m.kind_at(c) != MapDef.Kind.WATER:
			out.append(m.grid.centre(c).y)
	out.sort()
	return out if out.size() >= MIN_LAND_ROWS else PackedFloat32Array()


## The z (cells) of the land entries on the west edge (a lane leaves the town there).
static func lane_rows(m: MapDef) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for e in m.entries:
		if m.grid.text_of(e).x <= 1 and m.kind_at(e) != MapDef.Kind.WATER:
			out.append(m.grid.centre(e).y)
	out.sort()
	return out


## Shows the town for map `m` (hidden when it does not fit).
func show_for(m: MapDef) -> void:
	if not fits(m):
		mesh = null
		triangles = 0
		visible = false
		return
	var rows := west_rows(m)
	var arrays := build(rows[0] - 0.5, rows[rows.size() - 1] + 0.5, lane_rows(m))
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am
	triangles = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	visible = true


## Lighting's ambient colour and night factor (0 day, 1 night).
func set_light(amb: Color, night: float) -> void:
	material.set_shader_parameter("ambient", Vector3(amb.r, amb.g, amb.b))
	material.set_shader_parameter("night", night)


## Mesh arrays (vertices, vertex colours; unindexed triangles) of the town for the rows
## `z0`..`z1` (cells) with lanes at `lanes` (z of each). Pure: the same input, the same mesh.
## Every vertex has x <= -GAP.
static func build(z0: float, z1: float, lanes: PackedFloat32Array) -> Array:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var x_east := -GAP
	var x_west := -GAP - DEPTH
	_quad(v, c, Vector3(x_west, SHORE_Y, z0), Vector3(x_east, SHORE_Y, z0),
		Vector3(x_east, SHORE_Y, z1), Vector3(x_west, SHORE_Y, z1), SHORE_COLOR, false)
	for z in lanes:
		_quad(v, c, Vector3(x_west, LANE_Y, z - LANE_W * 0.5),
			Vector3(x_east, LANE_Y, z - LANE_W * 0.5), Vector3(x_east, LANE_Y, z + LANE_W * 0.5),
			Vector3(x_west, LANE_Y, z + LANE_W * 0.5), LANE_COLOR, false)
	var cols := int(DEPTH / LOT.x)
	var rows := int((z1 - z0) / LOT.y)
	var church_row := rows / 2
	for r in rows:
		var zc := z0 + (r + 0.5) * LOT.y + ((z1 - z0) - rows * LOT.y) * 0.5
		var on_lane := false
		for z in lanes:
			on_lane = on_lane or absf(z - zc) < (LANE_W + LOT.y * 0.7) * 0.5
		if on_lane:
			continue
		for k in cols:
			var h := _hash(r * 7 + k * 13 + 3)
			if r == church_row and k == 1:
				_church(v, c, Vector2(x_east - (k + 0.5) * LOT.x, zc))
				continue
			if h % 9 == 0:  # a gap between lots
				continue
			_house(v, c, Vector2(x_east - (k + 0.5) * LOT.x, zc), h)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	return arrays


static func _hash(n: int) -> int:
	var x := (n * 73856093) ^ (n * 19349663 + 83492791)
	return absi(x ^ (x >> 7))


## A house on lot centre `p` (x, z): walls, then a gable or gambrel roof along x or z, and a
## few windows on the faces seen from the south and the east.
static func _house(v: PackedVector3Array, c: PackedColorArray, p: Vector2, h: int) -> void:
	var w := 0.62 + 0.05 * (h % 5)  # x
	var d := 0.50 + 0.06 * ((h >> 3) % 4)  # z
	var wall_h := 0.32 + 0.05 * ((h >> 5) % 5)
	var roof_h := 0.22 + 0.04 * ((h >> 7) % 4)
	var wall := WALLS[(h >> 2) % WALLS.size()]
	var roof := ROOFS[(h >> 4) % ROOFS.size()]
	var x0 := p.x - w * 0.5
	var x1 := p.x + w * 0.5
	var z0 := p.y - d * 0.5
	var z1 := p.y + d * 0.5
	_box(v, c, x0, x1, z0, z1, 0.0, wall_h, wall)
	var profile := GAMBREL if (h >> 9) % 3 == 0 else GABLE
	_roof(v, c, x0, x1, z0, z1, wall_h, roof_h, (h >> 11) % 2 == 0, profile, roof, wall)
	for i in 2:  # windows: south face
		if (h >> (13 + i)) % 3 != 0:
			var wx := x0 + w * (0.3 + 0.4 * i)
			_window(v, c, Vector3(wx, wall_h * 0.5, z1 + 0.004), true)
	if (h >> 16) % 2 == 0:  # one on the east face
		_window(v, c, Vector3(x1 + 0.004, wall_h * 0.5, p.y), false)


## The church: a stone nave, a tower and a pyramid spire (the tallest thing of the strip).
static func _church(v: PackedVector3Array, c: PackedColorArray, p: Vector2) -> void:
	_box(v, c, p.x - 0.4, p.x + 0.4, p.y - 0.28, p.y + 0.28, 0.0, 0.45, STONE)
	_roof(v, c, p.x - 0.4, p.x + 0.4, p.y - 0.28, p.y + 0.28, 0.45, 0.3, true, GABLE,
		ROOFS[0], STONE)
	var tx := p.x - 0.5
	_box(v, c, tx - 0.22, tx + 0.22, p.y - 0.22, p.y + 0.22, 0.0, 1.05, STONE)
	var base := 1.05
	var s := Color(0.30, 0.34, 0.38)
	var apex := Vector3(tx, base + 0.95, p.y)
	var q := [Vector3(tx - 0.26, base, p.y - 0.26), Vector3(tx + 0.26, base, p.y - 0.26),
		Vector3(tx + 0.26, base, p.y + 0.26), Vector3(tx - 0.26, base, p.y + 0.26)]
	for i in 4:
		_tri(v, c, q[i], q[(i + 1) % 4], apex, s)
	_window(v, c, Vector3(tx, 0.7, p.y + 0.224), true)
	_window(v, c, Vector3(p.x + 0.1, 0.25, p.y + 0.284), true)


## A box (walls and a flat lid, no floor) in `col` shaded per face.
static func _box(v: PackedVector3Array, c: PackedColorArray, x0: float, x1: float, z0: float,
		z1: float, y0: float, y1: float, col: Color) -> void:
	_quad(v, c, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1),
		Vector3(x0, y1, z1), col)  # south
	_quad(v, c, Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0),
		Vector3(x1, y1, z1), col)  # east
	_quad(v, c, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1),
		Vector3(x0, y1, z0), col)  # west
	_quad(v, c, Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0),
		Vector3(x1, y1, z0), col)  # north
	_quad(v, c, Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0),
		Vector3(x0, y1, z0), col)  # lid


## A roof over the rectangle at height `y`: `profile` (u 0..1 across the ridge, height 0..1 of
## `rise`) extruded along x (`ridge_x`, the ridge parallel to x) or along z; the two ends are
## filled with `end_col`.
static func _roof(v: PackedVector3Array, c: PackedColorArray, x0: float, x1: float, z0: float,
		z1: float, y: float, rise: float, ridge_x: bool, profile: Array[Vector2], col: Color,
		end_col: Color) -> void:
	for i in profile.size() - 1:
		var a := profile[i]
		var b := profile[i + 1]
		var pa := _lift(x0, x1, z0, z1, y, rise, ridge_x, a)
		var pb := _lift(x0, x1, z0, z1, y, rise, ridge_x, b)
		# the same profile point at the far end of the extrusion
		var pa2 := _lift_far(x0, x1, z0, z1, y, rise, ridge_x, a)
		var pb2 := _lift_far(x0, x1, z0, z1, y, rise, ridge_x, b)
		_quad(v, c, pa, pb, pb2, pa2, col)
	for end in 2:  # the gable ends: a fan from the first profile point
		var pts: Array[Vector3] = []
		for pr in profile:
			pts.append(_lift_far(x0, x1, z0, z1, y, rise, ridge_x, pr) if end == 1
				else _lift(x0, x1, z0, z1, y, rise, ridge_x, pr))
		for i in range(1, pts.size() - 1):
			_tri(v, c, pts[0], pts[i], pts[i + 1], end_col)


static func _lift(x0: float, x1: float, z0: float, z1: float, y: float, rise: float,
		ridge_x: bool, pr: Vector2) -> Vector3:
	if ridge_x:  # u across z, extruded along x from x0
		return Vector3(x0, y + pr.y * rise, lerpf(z0, z1, pr.x))
	return Vector3(lerpf(x0, x1, pr.x), y + pr.y * rise, z0)


static func _lift_far(x0: float, x1: float, z0: float, z1: float, y: float, rise: float,
		ridge_x: bool, pr: Vector2) -> Vector3:
	if ridge_x:
		return Vector3(x1, y + pr.y * rise, lerpf(z0, z1, pr.x))
	return Vector3(lerpf(x0, x1, pr.x), y + pr.y * rise, z1)


## A small lit window quad centred on `p`, on a south face (`south`) or an east one.
static func _window(v: PackedVector3Array, c: PackedColorArray, p: Vector3, south: bool) -> void:
	var hw := 0.045
	var hh := 0.06
	if south:
		_quad(v, c, p + Vector3(-hw, -hh, 0), p + Vector3(hw, -hh, 0), p + Vector3(hw, hh, 0),
			p + Vector3(-hw, hh, 0), WINDOW_COLOR, false)
	else:
		_quad(v, c, p + Vector3(0, -hh, hw), p + Vector3(0, -hh, -hw), p + Vector3(0, hh, -hw),
			p + Vector3(0, hh, hw), WINDOW_COLOR, false)


## A quad (a, b, c, d in order) as two triangles; `shade` darkens it by its facing.
static func _quad(v: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3,
		cc: Vector3, d: Vector3, col: Color, shade := true) -> void:
	_tri(v, cols, a, b, cc, col, shade)
	_tri(v, cols, a, cc, d, col, shade)


static func _tri(v: PackedVector3Array, cols: PackedColorArray, a: Vector3, b: Vector3,
		cc: Vector3, col: Color, shade := true) -> void:
	var out := col
	if shade:
		var n := (b - a).cross(cc - a).normalized()
		var k := 0.5 + 0.5 * absf(n.dot(LIGHT_DIR.normalized()))
		out = Color(col.r * k, col.g * k, col.b * k, col.a)
	v.append_array([a, b, cc])
	cols.append_array([out, out, out])
