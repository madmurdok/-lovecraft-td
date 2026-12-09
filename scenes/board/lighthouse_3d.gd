class_name Lighthouse3D
extends Node3D
## LT-217 (design §9.1, §10 row 2): the lighthouse as a 3D building on the b2 board, look A.
## Not wired into the game yet (S8): a caller gives build() the footprint cells and centre.
## The interface the rest of the game uses: build, apply_light, set_beam_angles,
## set_beam_width, screen_box, top_h, lantern_point. The look is made in one function, _make_visual (chosen by `look`, a
## LighthouseLook value), so a painted look can replace it later; the plinth (the footprint's
## hexes) stays procedural either way because it follows the map.
## Unshaded, vertex-coloured materials like the terrace walls (LT-128: no 3D lights); the
## colours are set per frame from the 2D lights' state by apply_light.
## S22: one light shaft per beam from the lantern down to the ground cone (owner: the beam must
## come from the lamp, not from under the tower). It is built by build(), outside the look seam,
## anchored at the look's lantern point, so a painted look keeps it. Render only: an additive
## translucent MultiMesh (one draw call for every shaft), no light cast, nothing the sim reads.

const GLOW_K := 0.25  ## how much of the beam colour lights the body at night (a dark silhouette)
const DAY_GLASS := Color(0.32, 0.36, 0.38)  ## the lantern's glass by day
const LENS_NIGHT := Color(1.0, 1.0, 0.95)
const LENS_OFFSET := 0.01  ## the lens bar sits this far inside the lantern's side
const DEFAULT_HALF_WIDTH := 0.25  ## the cone's half width / length until set_beam_width

var look := LighthouseLook.DEFAULT
var _plinth: MeshInstance3D
var _visual: Node3D
var _lenses: Node3D  ## at lantern_point(), one pivot child per beam
var _body_mat: StandardMaterial3D  ## plinth + tower body
var _lantern_mat: StandardMaterial3D
var _lens_mat: StandardMaterial3D
var _shafts: MultiMeshInstance3D  ## at lantern_point(), one instance per beam (S22)
var _shaft_mat: StandardMaterial3D
var _half_width := DEFAULT_HALF_WIDTH
var _night := 0.0


## Builds the building for the footprint `cells` of `grid`, the tower standing on `centre`
## (board cells, x/y of the 2D plane; the hex diamond's centre for the 4-cell lighthouse).
## Replaces any earlier build. The light state resets to day (apply_light again after it).
func build(grid: GridTopology, cells: Array[Vector2i], centre: Vector2) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_plinth = null
	_visual = null
	_lenses = null
	_shafts = null
	position = Vector3(centre.x, 0.0, centre.y)
	_body_mat = _vertex_material()
	var rel: Array[Vector2] = []
	for c in cells:
		rel.append(grid.centre(c) - centre)
	_plinth = _mesh_node("Plinth", _array_mesh(LighthouseBuilder.build_plinth(rel)), _body_mat)
	add_child(_plinth)
	_visual = _make_visual(centre, cells)
	add_child(_visual)
	_shafts = _make_shafts()
	add_child(_shafts)
	apply_light(0.0, Color.WHITE)


## The one look seam (§9.1): the tower, lantern and lens holder as one node. Today the
## procedural building from LighthouseBuilder; a painted look returns another node here and
## sets the colour fields apply_light uses.
func _make_visual(_centre: Vector2, _cells: Array[Vector2i]) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	root.add_child(_mesh_node("Tower", _array_mesh(LighthouseBuilder.build_tower(look)),
		_body_mat))
	_lantern_mat = _unshaded_material()
	var lantern := _mesh_node("Lantern", LighthouseBuilder.lantern_mesh(look), _lantern_mat)
	lantern.position = LighthouseBuilder.lantern_point(look)
	root.add_child(lantern)
	_lens_mat = _unshaded_material()
	_lenses = Node3D.new()
	_lenses.name = "Lenses"
	_lenses.position = LighthouseBuilder.lantern_point(look)
	root.add_child(_lenses)
	return root


## S22: the shafts' node: a MultiMesh of shaft_arrays at the look's lantern point, no
## instances until set_beam_angles. Additive, unshaded, no depth write (transparent), both sides.
func _make_shafts() -> MultiMeshInstance3D:
	_shaft_mat = StandardMaterial3D.new()
	_shaft_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shaft_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shaft_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_shaft_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_shaft_mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _shaft_mesh()
	var node := MultiMeshInstance3D.new()
	node.name = "Shafts"
	node.multimesh = mm
	node.material_override = _shaft_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = LighthouseBuilder.lantern_point(look)
	return node


func _shaft_mesh() -> ArrayMesh:
	return _array_mesh(LighthouseBuilder.shaft_arrays(LighthouseBuilder.lantern_point(look).y,
		_half_width))


## Day/night: the body is its albedo x the ambient `amb` plus a little of the lighthouse's own
## glow and the flare's light `flare` (rgb, already scaled); the lantern goes from dark glass to
## the beam colour with `night`; the lens bars and the shafts show only while night > 0, the
## shafts' strength (alpha) scaled by `night`.
func apply_light(night: float, amb: Color, flare := Color.BLACK) -> void:
	_night = night
	var g := LightLook.BEAM_COLOR * (GLOW_K * night)
	_body_mat.albedo_color = Color(amb.r + g.r + flare.r, amb.g + g.g + flare.g,
		amb.b + g.b + flare.b)
	var glass := DAY_GLASS * amb
	_lantern_mat.albedo_color = glass.lerp(LightLook.BEAM_COLOR, night)
	_lens_mat.albedo_color = glass.lerp(LENS_NIGHT, night)
	_lenses.visible = night > 0.0
	_shaft_mat.albedo_color = Color(LightLook.BEAM_COLOR, night)
	_shafts.visible = night > 0.0


## One lens bar per beam, each turned to its beam: the 2D rotation `a` (board px, y down)
## becomes a turn of -a about +Y (the ground is (x, 0, y)). Pivots are added or freed to match.
## S22: the shafts follow the same yaws, one MultiMesh instance per beam.
func set_beam_angles(angles: PackedFloat32Array) -> void:
	while _lenses.get_child_count() > angles.size():
		var last := _lenses.get_child(_lenses.get_child_count() - 1)
		_lenses.remove_child(last)
		last.queue_free()
	while _lenses.get_child_count() < angles.size():
		var pivot := Node3D.new()
		pivot.name = "LensPivot%d" % _lenses.get_child_count()
		var lens := _mesh_node("Lens", LighthouseBuilder.lens_mesh(), _lens_mat)
		lens.position = Vector3(LighthouseBuilder.LANTERN_R - LENS_OFFSET, 0.0, 0.0)
		pivot.add_child(lens)
		_lenses.add_child(pivot)
	for i in angles.size():
		(_lenses.get_child(i) as Node3D).rotation = Vector3(0.0, -angles[i], 0.0)
	var mm := _shafts.multimesh
	if mm.instance_count != angles.size():
		mm.instance_count = angles.size()
	for i in angles.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -angles[i]), Vector3.ZERO))


## S22: the beam cone's half width over its length (economy beam.half_width_ratio): the shaft's
## foot is as wide as the ground cone there. Rebuilds the shaft mesh only on a change.
func set_beam_width(half_width_ratio: float) -> void:
	if is_equal_approx(half_width_ratio, _half_width):
		return
	_half_width = half_width_ratio
	_shafts.multimesh.mesh = _shaft_mesh()


## True once build() has made the building (apply_light and set_beam_angles need it).
func is_built() -> bool:
	return _lenses != null


## The roof tip's height (cells), for the camera fit.
func top_h() -> float:
	return LighthouseBuilder.top_h(look)


## The lantern's world point (board x, height, board y), where the lens pivots turn.
func lantern_point() -> Vector3:
	return position + LighthouseBuilder.lantern_point(look)


## The screen bbox of the tower (plinth top to roof tip, the gallery's radius) under `proj`:
## the pick box of §5.
func screen_box(proj: BoardProjection) -> Rect2:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for y: float in [LighthouseBuilder.PLINTH_H, top_h()]:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var s := proj.to_screen(Vector3(position.x + corner.x * LighthouseBuilder.GALLERY_R,
				y, position.z + corner.y * LighthouseBuilder.GALLERY_R))
			lo = lo.min(s)
			hi = hi.max(s)
	return Rect2(lo, hi - lo)


func _vertex_material() -> StandardMaterial3D:
	var m := _unshaded_material()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	return m


func _unshaded_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _mesh_node(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	return mi


func _array_mesh(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
