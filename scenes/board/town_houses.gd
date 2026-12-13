class_name TownHouses
extends MeshInstance3D
## LT-244 (docs/design/LT-244-innsmouth-town.md §2.2, §2.3): the houses of Innsmouth on the town
## lots (TownPlan), one mesh with one surface (one draw call) in the board's world frame (1 unit
## = 1 cell, +Y up, +Z the near row). Lifted from LT-240's InnsmouthStrip: dark gabled and
## gambrel houses and a stone church with a spire, scaled into a hex lot and standing on the
## lot's top (TownPlan.top_h). Every vertex has x <= TownPlan.x_limit - HOUSE_GAP, so no house
## lies over a board cell (the camera never yaws: a tall object covers ground north of it, at
## about its own x, which is town).
## Lighting feeds `set_light`: the vertex colours (display space) are multiplied by the ambient
## like the board is by its CanvasModulate; the lit windows (vertex alpha < 0.9) fade towards
## full colour with `night`. Pure function of the map: the same map, the same mesh.

const WINDOW_ALPHA := 0.5  ## vertex alpha that marks a lit window for the shader
const W_RANGE := Vector2(0.50, 0.66)  ## house width (x), cells
const D_RANGE := Vector2(0.40, 0.55)  ## house depth (z), cells
const WALL_RANGE := Vector2(0.28, 0.48)  ## wall height, cells
const WINDOW_OUT := 0.004  ## a window stands this far out of its face
const CHURCH_SCALE := 0.8  ## LT-240's church scaled into one hex lot

const WALLS: Array[Color] = [Color(0.38, 0.42, 0.43), Color(0.43, 0.39, 0.34),
	Color(0.34, 0.37, 0.42), Color(0.40, 0.43, 0.38)]
const ROOFS: Array[Color] = [Color(0.20, 0.24, 0.29), Color(0.29, 0.23, 0.24),
	Color(0.21, 0.28, 0.26), Color(0.25, 0.25, 0.31)]
const STONE := Color(0.50, 0.51, 0.52)  ## the church
const SPIRE := Color(0.30, 0.34, 0.38)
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
	name = "TownHouses"
	var sh := Shader.new()
	sh.code = SHADER_CODE
	material = ShaderMaterial.new()
	material.shader = sh
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## Shows the houses of map `m` drawn with its CellLook `look`; hidden when the map has no town
## (TownRules.fits false) or no look (square grid).
func show_for(m: MapDef, look: CellLook) -> void:
	var arrays := []
	if m != null and look != null and look.grid == m.grid:
		arrays = build(m, look)
	if arrays.is_empty():
		mesh = null
		triangles = 0
		visible = false
		return
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am
	triangles = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	visible = true


## Lighting's ambient colour and night factor (0 day, 1 night).
func set_light(amb: Color, night: float) -> void:
	material.set_shader_parameter("ambient", Vector3(amb.r, amb.g, amb.b))
	material.set_shader_parameter("night", night)


## Mesh arrays (vertices, vertex colours; unindexed triangles) of the houses of `m` with
## `look`, or [] when the map has no house. One house per LOT, the church on the CHURCH lot,
## each standing on its lot's top. A house is moved west (never widened) until its east face,
## windows included, is at x_limit - HOUSE_GAP or less.
static func build(m: MapDef, look: CellLook) -> Array:
	var plan := TownPlan.of(m)
	if plan.is_empty():
		return []
	var lim := TownPlan.x_limit(m, look) - TownPlan.HOUSE_GAP
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var cells: Array[Vector2i] = []
	cells.assign(plan.keys())
	cells.sort()  # a fixed order: the same map, the same vertex stream
	for cell in cells:
		var role: TownPlan.Role = plan[cell]
		if role != TownPlan.Role.LOT and role != TownPlan.Role.CHURCH:
			continue
		var y := TownPlan.top_h(m, cell, role)
		var p := m.grid.centre(cell)
		if role == TownPlan.Role.CHURCH:
			_church(v, c, p, y, lim)
		else:
			_house(v, c, p, y, absi(hash([cell, m.width, m.height])), lim)
	if v.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	return arrays


## `h`'s bits `shift`.. as a fraction 0..1 in `steps` steps, mapped into `r`.
static func _pick(h: int, shift: int, steps: int, r: Vector2) -> float:
	return lerpf(r.x, r.y, float((h >> shift) % steps) / float(steps - 1))


## A house on lot centre `p` (x, z) standing at height `y0`: walls, then a gable or gambrel roof
## along x or z, and a few windows on the faces seen from the south and the east. Its east
## extent (east windows included) is kept at x <= `lim`.
static func _house(v: PackedVector3Array, c: PackedColorArray, p: Vector2, y0: float, h: int,
		lim: float) -> void:
	var w := _pick(h, 0, 5, W_RANGE)
	var d := _pick(h, 3, 4, D_RANGE)
	var wall_h := _pick(h, 5, 5, WALL_RANGE)
	var roof_h := 0.18 + 0.04 * ((h >> 7) % 4)
	var wall := WALLS[(h >> 2) % WALLS.size()]
	var roof := ROOFS[(h >> 4) % ROOFS.size()]
	var east_win := (h >> 16) % 2 == 0
	var x1 := minf(p.x + w * 0.5, lim - (WINDOW_OUT if east_win else 0.0))
	var x0 := x1 - w
	var z0 := p.y - d * 0.5
	var z1 := p.y + d * 0.5
	var top := y0 + wall_h
	_box(v, c, x0, x1, z0, z1, y0, top, wall)
	var profile := GAMBREL if (h >> 9) % 3 == 0 else GABLE
	_roof(v, c, x0, x1, z0, z1, top, roof_h, (h >> 11) % 2 == 0, profile, roof, wall)
	for i in 2:  # windows: south face
		if (h >> (13 + i)) % 3 != 0:
			var wx := x0 + w * (0.3 + 0.4 * i)
			_window(v, c, Vector3(wx, y0 + wall_h * 0.5, z1 + WINDOW_OUT), true)
	if east_win:  # one on the east face
		_window(v, c, Vector3(x1 + WINDOW_OUT, y0 + wall_h * 0.5, p.y), false)


## The church on lot centre `p` at height `y0`: a stone nave, a tower west of it and a pyramid
## spire (the tallest thing of the town), LT-240's scaled by CHURCH_SCALE; kept at x <= `lim`.
static func _church(v: PackedVector3Array, c: PackedColorArray, p: Vector2, y0: float,
		lim: float) -> void:
	var k := CHURCH_SCALE
	var nx := minf(p.x + 0.15 * k, lim - 0.4 * k)  # the nave's centre; the tower stands west
	var hw := 0.4 * k
	var hd := 0.28 * k
	var nave_h := 0.45 * k
	_box(v, c, nx - hw, nx + hw, p.y - hd, p.y + hd, y0, y0 + nave_h, STONE)
	_roof(v, c, nx - hw, nx + hw, p.y - hd, p.y + hd, y0 + nave_h, 0.3 * k, true, GABLE,
		ROOFS[0], STONE)
	var tx := nx - 0.5 * k
	var tw := 0.22 * k
	var base := y0 + 1.05 * k
	_box(v, c, tx - tw, tx + tw, p.y - tw, p.y + tw, y0, base, STONE)
	var sw := 0.26 * k
	var apex := Vector3(tx, base + 0.95 * k, p.y)
	var q := [Vector3(tx - sw, base, p.y - sw), Vector3(tx + sw, base, p.y - sw),
		Vector3(tx + sw, base, p.y + sw), Vector3(tx - sw, base, p.y + sw)]
	for i in 4:
		_tri(v, c, q[i], q[(i + 1) % 4], apex, SPIRE)
	_window(v, c, Vector3(tx, y0 + 0.7 * k, p.y + tw + WINDOW_OUT), true)
	_window(v, c, Vector3(nx + 0.1 * k, y0 + 0.25 * k, p.y + hd + WINDOW_OUT), true)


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
		var pa := _lift(x0, x1, z0, z1, y, rise, ridge_x, a, false)
		var pb := _lift(x0, x1, z0, z1, y, rise, ridge_x, b, false)
		var pa2 := _lift(x0, x1, z0, z1, y, rise, ridge_x, a, true)
		var pb2 := _lift(x0, x1, z0, z1, y, rise, ridge_x, b, true)
		_quad(v, c, pa, pb, pb2, pa2, col)
	for end in 2:  # the gable ends: a fan from the first profile point
		var pts: Array[Vector3] = []
		for pr in profile:
			pts.append(_lift(x0, x1, z0, z1, y, rise, ridge_x, pr, end == 1))
		for i in range(1, pts.size() - 1):
			_tri(v, c, pts[0], pts[i], pts[i + 1], end_col)


## Profile point `pr` of a roof over the rectangle, at the near end of the extrusion or the far
## one (`far`).
static func _lift(x0: float, x1: float, z0: float, z1: float, y: float, rise: float,
		ridge_x: bool, pr: Vector2, far: bool) -> Vector3:
	if ridge_x:  # u across z, extruded along x
		return Vector3(x1 if far else x0, y + pr.y * rise, lerpf(z0, z1, pr.x))
	return Vector3(lerpf(x0, x1, pr.x), y + pr.y * rise, z1 if far else z0)


## A small lit window quad centred on `p`, on a south face (`south`) or an east one.
static func _window(v: PackedVector3Array, c: PackedColorArray, p: Vector3, south: bool) -> void:
	var hw := 0.04
	var hh := 0.055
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
