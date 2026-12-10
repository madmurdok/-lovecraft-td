class_name WaterSurface
extends MeshInstance3D
## LT-237 (LT-210 §4.3, §4.4): the sea level of a level flood on the b2 3D board, one
## translucent sheet (one MeshInstance3D, one surface, so one draw call; it never shows the
## tide line and the wave's water at once). FloodLayer drives it each frame (show_sheet /
## hide_sheet); it reads no sim itself.
## The sheet is a flat fan per cell (the plain grid polygon, so neighbours join without gaps)
## at local y 0; the node's y is the water height (+ LIFT against z-fighting with the floor).
## A cell is in the sheet while its ground (TerraceBuilder.height_at) is below the water
## height, so lower passages get water first while the sea rises and lose it last while it
## falls. With `with_sea` every WATER cell of the map joins the sheet at SEA_COLOR, so the
## open sea and the flooded passages rise together. The mesh is rebuilt only when the source
## cells or the number of ground heights under the water change (at most level + 1 times per
## rise); the height, the tint and the opacity are a transform and a material colour.
## The sheet is unshaded, so Lighting darkens it by night through `ambient`, as it darkens the
## SeaPlane; the open sea's sheet is the SeaPlane's own colour, so its edge at the map's border
## does not show, only the coast walls and drowned islands going under.

const LIFT := 0.004  ## cells above the water height, so a sheet at height 0+ never z-fights the floor
const SEA_COLOR := Color(BoardPalette.COLOR_WATER, 0.9)  ## the open sea's sheet (SeaPlane's colour)

var material: StandardMaterial3D
var cells_shown: Array[Vector2i] = []  ## the cells in the current mesh (flood cells, then sea)
var rebuilds := 0  ## mesh rebuilds so far (cost check)
## Lighting's ambient (night darkness), multiplied into the sheet's colour as into SeaPlane's.
var ambient := Color.WHITE:
	set(v):
		ambient = v
		_apply_tint()
var _tint := Color.WHITE
var _map: MapDef
var _cells: Array[Vector2i] = []
var _colors := PackedColorArray()
var _with_sea := false
var _src: Array[Vector2i] = []  ## source cells (+ sea), aligned with _src_colors and _ground
var _src_colors := PackedColorArray()
var _ground := PackedFloat32Array()
var _steps := PackedFloat32Array()  ## the distinct grounds of _src, ascending
var _k := -1  ## how many of _steps are under the water in the current mesh


func _init() -> void:
	name = "WaterSurface"
	material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


## The WATER cells of map `m` (grid order).
static func sea_cells(m: MapDef) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in m.grid.cells():
		if m.kind_at(c) == MapDef.Kind.WATER:
			out.append(c)
	return out


## The cells of `cells` whose ground on `m` (TerraceBuilder.height_at) is below `h` (cells),
## in their order: the cells a water surface at height `h` covers.
static func wet_cells(m: MapDef, cells: Array[Vector2i], h: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in cells:
		if TerraceBuilder.height_at(m, c) < h:
			out.append(c)
	return out


## Shows the sheet at height `h` (cells) over the cells of `cells` (colour `colors[i]`, the
## last colour for any cell past its end) whose ground is below `h`, plus every WATER cell of
## `m` below `h` when `with_sea`. `tint` multiplies every vertex colour (the peak pulse > 1,
## a fade's alpha < 1). Hidden when no cell is under the water.
func show_sheet(m: MapDef, cells: Array[Vector2i], colors: PackedColorArray, h: float,
		with_sea: bool, tint := Color.WHITE) -> void:
	var same_cells := is_same(cells, _cells) or cells == _cells
	if m != _map or with_sea != _with_sea or not same_cells or colors != _colors:
		_set_source(m, cells, colors, with_sea)
	var k := 0
	for g in _steps:
		if g < h:
			k += 1
	if k != _k:
		_k = k
		_rebuild(h)
	position.y = h + LIFT
	_tint = tint
	_apply_tint()
	visible = not cells_shown.is_empty()


## Hides the sheet (keeps its source, so showing it again at the same height rebuilds nothing).
func hide_sheet() -> void:
	visible = false


func _apply_tint() -> void:
	material.albedo_color = Color(_tint.r * ambient.r, _tint.g * ambient.g, _tint.b * ambient.b,
		_tint.a)


func _set_source(m: MapDef, cells: Array[Vector2i], colors: PackedColorArray,
		with_sea: bool) -> void:
	_map = m
	_cells = cells
	_colors = colors
	_with_sea = with_sea
	_src = cells.duplicate()
	_src_colors = PackedColorArray()
	var last := colors[colors.size() - 1] if not colors.is_empty() else SEA_COLOR
	for i in cells.size():
		_src_colors.append(colors[i] if i < colors.size() else last)
	if with_sea and m != null:
		for c in sea_cells(m):
			_src.append(c)
			_src_colors.append(SEA_COLOR)
	_ground = PackedFloat32Array()
	var seen := {}
	for c in _src:
		var g := TerraceBuilder.height_at(m, c) if m != null else 0.0
		_ground.append(g)
		seen[g] = true
	_steps = PackedFloat32Array(seen.keys())
	_steps.sort()
	_k = -1


## Builds the mesh of the source cells whose ground is below `h`.
func _rebuild(h: float) -> void:
	rebuilds += 1
	cells_shown = []
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	for i in _src.size():
		if _ground[i] >= h:
			continue
		var c := _src[i]
		cells_shown.append(c)
		var poly := _map.grid.polygon(c)
		var ctr := _map.grid.centre(c)
		var col := _src_colors[i]
		var n := poly.size()
		for j in n:
			var a := poly[j]
			var b := poly[(j + 1) % n]
			for p: Vector2 in [ctr, a, b]:
				verts.append(Vector3(p.x, 0.0, p.y))
				cols.append(col)
	if verts.is_empty():
		mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = am
