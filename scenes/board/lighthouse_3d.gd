class_name Lighthouse3D
extends Node3D
## LT-217 (design §9.1, §10 row 2): the lighthouse as a 3D building on the b2 board, look A.
## Not wired into the game yet (S8): a caller gives build() the footprint cells and centre.
## The interface the rest of the game uses: build, apply_light, set_beam_angles,
## set_beam_size, screen_box, picks, top_h, lantern_point. The look is made in one function, _make_visual (chosen by `look`, a
## LighthouseLook value), so a painted look can replace it later; the plinth (the footprint's
## hexes) stays procedural either way because it follows the map.
## Unshaded, vertex-coloured materials like the terrace walls (LT-128: no 3D lights); the
## colours are set per frame from the 2D lights' state by apply_light.
## S26: one light beam per beam from the lantern, sloping down to where its ground cone's lit
## patch begins (owner: one light effect, from the lamp, that lands on the ground; the ground
## near the base stays dark, LightLook.BEAM_LAND). It is built by build(), outside the look seam, anchored
## at the look's lantern point, so a painted look keeps it. Render only: an additive
## translucent MultiMesh (one draw call for every beam), no light cast, nothing the sim reads.
## LT-243 (LT-242 (c)): look PAINTED is a painted card (assets/lighthouse/: lighthouse.png, the
## night layer lighthouse-glow.png, sprite.json with the foot `anchor` and the `lantern` pixel)
## facing the camera on a plinth twice as high and palette-dark. It has no lens bars and no 3D
## beams: the beam is the flat 2D ground cone, its apex sheared to the ground point under the
## painted lamp (Lighting._sync_beams, apex_north_cells()).

const GLOW_K := 0.25  ## how much of the beam colour lights the body at night (a dark silhouette)
const DAY_GLASS := Color(0.32, 0.36, 0.38)  ## the lantern's glass by day
const LENS_NIGHT := Color(1.0, 1.0, 0.95)
const LENS_OFFSET := 0.01  ## the lens bar sits this far inside the lantern's side
const DEFAULT_HALF_WIDTH := 0.25  ## the cone's half width / length until set_beam_size
const DEFAULT_REACH := 16.0  ## the cone's length in cells until set_beam_size
const ART_DIR := "res://assets/lighthouse/"
const ART_BODY := ART_DIR + "lighthouse.png"
const ART_GLOW := ART_DIR + "lighthouse-glow.png"
const ART_META := ART_DIR + "sprite.json"
const ART_SCHEMA := 2  ## LT-248: brushwork's sprite.json schema_version the reader parses
## LT-242 §6: the painting contract's scale (art px per cell, one hex flat to flat), the same as
## the building cards'; brushwork's sprite.json carries no cell scale.
const ART_PX_PER_CELL := float(BuildingArt.PX_PER_CELL)
const PAINTED_PLINTH_H := LighthouseBuilder.PLINTH_H * 2.0  ## LT-242 §0: 0.68, stands out of the rocks
const PAINTED_PLINTH := Color(0.16, 0.25, 0.27)  ## the lovecraft-flat teal (LT-242 §1)
const CARD_ALPHA_SCISSOR := 0.5
const PICK_ALPHA := 0.25  ## LT-243/S14: a card pixel with at least this alpha takes a click
const APEX_GROUND_ITERS := 4  ## LT-248: look_apex_north refits s to the ground this many times at most

## sprite.json of the painted look, parsed once (art()).
static var _art: Dictionary = {}
## LT-243/S14: the card's opaque pixels (alpha >= PICK_ALPHA), built once (pick_mask()).
static var _pick_mask: BitMap
static var _pick_mask_tried := false

var look := LighthouseLook.DEFAULT
var tilt_deg := BoardProjection.DEFAULT_TILT  ## the camera's tilt (Board3D copies view.proj.tilt_deg each frame)
var _plinth: MeshInstance3D
var _visual: Node3D
var _lenses: Node3D  ## at lantern_point(), one pivot child per beam
var _body_mat: StandardMaterial3D  ## plinth + tower body
var _lantern_mat: StandardMaterial3D
var _lens_mat: StandardMaterial3D
var _beams: MultiMeshInstance3D  ## at lantern_point(), one instance per beam (S26)
var _beam_mat: StandardMaterial3D
var _half_width := DEFAULT_HALF_WIDTH
var _reach := DEFAULT_REACH
var _night := 0.0
var _card_mat: StandardMaterial3D  ## PAINTED: the card
var _glow_mat: StandardMaterial3D  ## PAINTED: the additive night layer
var _glow: MeshInstance3D
var _plinth_rel: Array[Vector2] = []  ## the footprint's cell centres relative to the axis (cells)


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
	_beams = null
	_glow = null
	position = Vector3(centre.x, 0.0, centre.y)
	_body_mat = _vertex_material()
	var rel: Array[Vector2] = []
	for c in cells:
		rel.append(grid.centre(c) - centre)
	_plinth_rel = rel
	var plinth := LighthouseBuilder.build_plinth(rel) if look == LighthouseLook.PROCEDURAL \
		else LighthouseBuilder.build_plinth(rel, PAINTED_PLINTH_H, PAINTED_PLINTH)
	_plinth = _mesh_node("Plinth", _array_mesh(plinth), _body_mat)
	add_child(_plinth)
	_visual = _make_visual(centre, cells)
	add_child(_visual)
	if has_shaft():
		_beams = _make_beams()
		add_child(_beams)
	apply_light(0.0, Color.WHITE)


## The one look seam (§9.1): the tower, lantern and lens holder as one node. Today the
## procedural building from LighthouseBuilder; a painted look returns another node here and
## sets the colour fields apply_light uses.
func _make_visual(_centre: Vector2, _cells: Array[Vector2i]) -> Node3D:
	if look == LighthouseLook.PAINTED:
		return _make_painted()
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


## LT-243: the painted card on the plinth top, foot pixel (`anchor`) at the axis, facing the
## camera (BILLBOARD_ENABLED: with the fixed camera, a quad leaning back by the tilt), sized
## px / px_per_cell; a second quad with the night layer, additive, drawn over the card.
func _make_painted() -> Node3D:
	var a := art()
	var ppc: float = a.px_per_cell
	var canvas: Vector2 = a.canvas
	var anchor: Vector2 = a.anchor
	var quad := QuadMesh.new()
	quad.size = canvas / ppc
	quad.center_offset = Vector3((canvas.x * 0.5 - anchor.x) / ppc,
		(anchor.y - canvas.y * 0.5) / ppc, 0.0)
	var root := Node3D.new()
	root.name = "Visual"
	root.position = Vector3(0.0, plinth_top(), 0.0)
	_card_mat = _card_material(load(ART_BODY) as Texture2D)
	_card_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_card_mat.alpha_scissor_threshold = CARD_ALPHA_SCISSOR
	root.add_child(_mesh_node("Card", quad, _card_mat))
	_glow_mat = _card_material(load(ART_GLOW) as Texture2D)
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	# Depth-tested (LT-259): the glow shares the card's quad, so it passes the card's own depth
	# (LEQUAL) but is hidden by anything nearer, such as an annex in front of the tower.
	_glow_mat.render_priority = 1
	_glow = _mesh_node("Glow", quad, _glow_mat)
	_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(_glow)
	return root


func _card_material(tex: Texture2D) -> StandardMaterial3D:
	var m := _unshaded_material()
	m.albedo_texture = tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


## S26: the beams' node: a MultiMesh of beam_arrays at the look's lantern point, no
## instances until set_beam_angles. Additive, unshaded, no depth write (transparent), both sides.
func _make_beams() -> MultiMeshInstance3D:
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _beam_mesh()
	var node := MultiMeshInstance3D.new()
	node.name = "Beams"
	node.multimesh = mm
	node.material_override = _beam_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = LighthouseBuilder.lantern_point(look)
	return node


func _beam_mesh() -> ArrayMesh:
	return _array_mesh(LighthouseBuilder.beam_arrays(_half_width, _reach,
		LighthouseBuilder.lantern_point(look).y))


## Day/night: the body is its albedo x the ambient `amb` plus a little of the lighthouse's own
## glow and the flare's light `flare` (rgb, already scaled); the lantern goes from dark glass to
## the beam colour with `night`; the lens bars and the beams show only while night > 0, the
## beams' strength (alpha) scaled by `night`.
## PAINTED: the card and the plinth take the body's colour, the night layer's alpha is `night`.
func apply_light(night: float, amb: Color, flare := Color.BLACK) -> void:
	_night = night
	var g := LightLook.BEAM_COLOR * (GLOW_K * night)
	_body_mat.albedo_color = Color(amb.r + g.r + flare.r, amb.g + g.g + flare.g,
		amb.b + g.b + flare.b)
	if look == LighthouseLook.PAINTED:
		_card_mat.albedo_color = _body_mat.albedo_color
		_glow_mat.albedo_color = Color(1.0, 1.0, 1.0, night)
		_glow.visible = night > 0.0
		return
	var glass := DAY_GLASS * amb
	_lantern_mat.albedo_color = glass.lerp(LightLook.BEAM_COLOR, night)
	_lens_mat.albedo_color = glass.lerp(LENS_NIGHT, night)
	_lenses.visible = night > 0.0
	_beam_mat.albedo_color = Color(LightLook.BEAM_COLOR, night)
	_beams.visible = night > 0.0


## One lens bar per beam, each turned to its beam: the 2D rotation `a` (board px, y down)
## becomes a turn of -a about +Y (the ground is (x, 0, y)). Pivots are added or freed to match.
## S26: the light beams follow the same yaws, one MultiMesh instance per beam.
## PAINTED: no lens bars, no 3D beams; nothing to turn.
func set_beam_angles(angles: PackedFloat32Array) -> void:
	if not has_shaft():
		return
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
	var mm := _beams.multimesh
	if mm.instance_count != angles.size():
		mm.instance_count = angles.size()
	for i in angles.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -angles[i]), Vector3.ZERO))


## S26: the ground cone's size: its half width over its length (economy
## beam.half_width_ratio) and its length in cells (beam.reach_cells). The light beam lands at
## LightLook.BEAM_LAND of that length, as wide as the cone is there. Rebuilds the beam mesh
## only on a change. PAINTED: no 3D beams; nothing to size.
func set_beam_size(half_width_ratio: float, reach_cells: float) -> void:
	if not has_shaft():
		return
	if is_equal_approx(half_width_ratio, _half_width) and is_equal_approx(reach_cells, _reach):
		return
	_half_width = half_width_ratio
	_reach = reach_cells
	_beams.multimesh.mesh = _beam_mesh()


## True once build() has made the building (apply_light and set_beam_angles need it).
func is_built() -> bool:
	return _visual != null


## LT-243: true for the look with the S26 3D light beams and lens bars (PROCEDURAL); the
## painted look's beam is the flat 2D cone from the lamp (no landing fade, LightLook.beam_value).
func has_shaft() -> bool:
	return look == LighthouseLook.PROCEDURAL


## The plinth's top (cells): where the tower stands.
func plinth_top() -> float:
	return look_plinth_top(look)


## The roof tip's height (cells), for the camera fit. PAINTED: the height of the vertical
## point that projects onto the card's top edge (look_top_h).
func top_h() -> float:
	return look_top_h(look, tilt_deg)


## The lantern's world point (board x, height, board y), where the lens pivots turn.
## PAINTED: the vertical point above the centre that projects onto the painted lamp.
func lantern_point() -> Vector3:
	return position + look_lantern_point(look, tilt_deg)


## LT-243: how far north of the centre (cells) the flat 2D beam's apex must sit to lie under
## the lamp on screen (look_apex_north). economy lighthouse.beam.apex_north_cells holds the
## value the game uses (the sim's lit test reads it too); this is what the art asks for.
## LT-248: with `ground_h` (BoardView.surface_h) the apex lands on the terrain under it.
func apex_north_cells(ground_h := Callable()) -> float:
	return look_apex_north(look, tilt_deg, ground_h, Vector2(position.x, position.z))


static func look_plinth_top(p_look := LighthouseLook.DEFAULT) -> float:
	return PAINTED_PLINTH_H if p_look == LighthouseLook.PAINTED else LighthouseBuilder.PLINTH_H


## LT-242 §2: a painted point `h` cells above the foot on the camera-facing card lies on the
## screen over the vertical point plinth_top + h / sin(tilt) above the foot (orthographic
## approximation; the camera's fov is 20°).
static func look_lantern_point(p_look := LighthouseLook.DEFAULT,
		tilt_deg := BoardProjection.DEFAULT_TILT) -> Vector3:
	if p_look != LighthouseLook.PAINTED:
		return LighthouseBuilder.lantern_point(p_look)
	var a := art()
	var lamp_h: float = (a.anchor.y - a.lantern.y) / a.px_per_cell
	return Vector3(0.0, PAINTED_PLINTH_H + lamp_h / sin(deg_to_rad(tilt_deg)), 0.0)


## The roof tip's height (cells). PAINTED: the card's top edge (the canvas top) as a
## vertical point, as look_lantern_point.
static func look_top_h(p_look := LighthouseLook.DEFAULT,
		tilt_deg := BoardProjection.DEFAULT_TILT) -> float:
	if p_look != LighthouseLook.PAINTED:
		return LighthouseBuilder.top_h(p_look)
	var a := art()
	return PAINTED_PLINTH_H + (a.anchor.y / a.px_per_cell) / sin(deg_to_rad(tilt_deg))


## LT-242 §4.2: the ground point under the lamp on screen is s = lamp height x tan(tilt) cells
## north of the centre (the camera looks north and down at the tilt from vertical). 0 for the
## procedural look: its 3D beams link the lamp and the ground (S26).
## LT-248: the ground there is not at y 0 on a terraced map. With `ground_h` (cells -> surface
## height, BoardView.surface_h) and the lighthouse `centre` (cells), s = (lamp height - h) x
## tan(tilt), h the surface at centre - (0, s); repeated while the landing height changes (it
## moves s, which may move the point onto another terrace), at most APEX_GROUND_ITERS times.
## Without `ground_h` the ground is y 0.
static func look_apex_north(p_look := LighthouseLook.DEFAULT,
		tilt_deg := BoardProjection.DEFAULT_TILT, ground_h := Callable(),
		centre := Vector2.ZERO) -> float:
	if p_look != LighthouseLook.PAINTED:
		return 0.0
	var lamp_y := look_lantern_point(p_look, tilt_deg).y
	var t := tan(deg_to_rad(tilt_deg))
	var s := lamp_y * t
	if not ground_h.is_valid():
		return s
	var h := 0.0
	for i in APEX_GROUND_ITERS:
		var nh: float = ground_h.call(centre + Vector2(0.0, -s))
		if is_equal_approx(nh, h):
			break
		h = nh
		s = (lamp_y - h) * t
	return s


## The painted look's sprite.json (LT-242 §6), parsed once: canvas, anchor and lantern as
## Vector2 (image px, y down), px_per_cell as float. LT-248: the file is brushwork's own export,
## shipped unchanged (schema 2, sprite mode): the shipped PNG is its png[0] entry, so canvas =
## png[0].px, anchor = png[0].anchor_px, lantern = png[0].points_px.lantern. Brushwork knows no
## cells; the scale is the painting contract's ART_PX_PER_CELL.
static func art() -> Dictionary:
	if _art.is_empty():
		_art = parse_art(JSON.parse_string(FileAccess.get_file_as_string(ART_META)))
	return _art


## LT-248: the art dictionary (as art()) of a parsed brushwork schema-2 sprite.json `d`.
static func parse_art(d: Dictionary) -> Dictionary:
	if int(d.get("schema_version", 0)) != ART_SCHEMA:
		push_error("Lighthouse3D: %s is schema %s, the reader wants %d" % [ART_META,
			d.get("schema_version"), ART_SCHEMA])
	var png: Dictionary = d.png[0]
	return {"canvas": _vec(png.px), "anchor": _vec(png.anchor_px),
		"lantern": _vec(png.points_px.lantern), "px_per_cell": ART_PX_PER_CELL}


static func _vec(a: Array) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))


## LT-243/S14: whether screen point `p` (base units) picks the building under `proj`. PAINTED:
## only on the card's opaque pixels (pick_mask) or on the plinth, so a click on a neighbouring
## cell's ground seen beside the painted tower picks that cell. `plinth_ok`: whether the plinth
## is in front of the ground seen at `p` (the caller knows the terrain: a raised cell in front
## hides the plinth's foot). PROCEDURAL: the pick box (§5).
func picks(proj: BoardProjection, p: Vector2, plinth_ok := true) -> bool:
	if look != LighthouseLook.PAINTED:
		return screen_box(proj).has_point(p)
	return card_opaque_at(proj, p) or (plinth_ok and plinth_at(proj, p))


## LT-243/S14: whether the ray through `p` meets the painted card on an opaque pixel: the hit
## on the card's plane (through the foot, spanned by the camera's right and up axes, as the
## billboard draws it) mapped to art pixels. Without a mask, the whole card rect counts.
func card_opaque_at(proj: BoardProjection, p: Vector2) -> bool:
	if not screen_box(proj).has_point(p):
		return false
	var a := art()
	var ppc: float = a.px_per_cell
	var anchor: Vector2 = a.anchor
	var b := proj.camera_transform().basis
	var foot := position + Vector3(0.0, plinth_top(), 0.0)
	var r := proj.ray(p)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	var n := b.z
	var den := d.dot(n)
	if absf(den) < 1e-6:
		return false
	var rel := o + d * ((foot - o).dot(n) / den) - foot
	var q := Vector2(anchor.x + rel.dot(b.x) * ppc, anchor.y - rel.dot(b.y) * ppc)
	var mask := pick_mask()
	if mask == null:
		return true
	var x := floori(q.x)
	var y := floori(q.y)
	var size := mask.get_size()
	if x < 0 or y < 0 or x >= size.x or y >= size.y:
		return false
	return mask.get_bit(x, y)


## LT-243/S14: whether `p` lies on the plinth's screen image: each footprint hex as a prism
## from y 0 to plinth_top (convex), so their union is the plinth.
func plinth_at(proj: BoardProjection, p: Vector2) -> bool:
	var top := plinth_top()
	for c in _plinth_rel:
		var pts := PackedVector2Array()
		for i in 6:  # as LighthouseBuilder.build_plinth
			var ang := deg_to_rad(60.0 * i)
			var g := c + Vector2(sin(ang), -cos(ang)) * LighthouseBuilder.HEX_R
			for h: float in [0.0, top]:
				pts.append(proj.to_screen(Vector3(position.x + g.x, h, position.z + g.y)))
		if Geometry2D.is_point_in_polygon(p, Geometry2D.convex_hull(pts)):
			return true
	return false


## LT-243/S14: the painted card's opaque pixels (alpha >= PICK_ALPHA) as a BitMap the size of
## the canvas, built once from the imported texture through ResourceLoader (an export has only
## the .ctex, not the PNG; the import is lossless). null when the image cannot be read or its
## size is not sprite.json's canvas (then the card rect picks, as before).
static func pick_mask() -> BitMap:
	if _pick_mask_tried:
		return _pick_mask
	_pick_mask_tried = true
	var tex := ResourceLoader.load(ART_BODY, "Texture2D") as Texture2D
	var img: Image = tex.get_image() if tex != null else null
	if img == null or img.is_empty():
		push_error("Lighthouse3D: no readable %s for the pick mask" % ART_BODY)
		return null
	img = img.duplicate() as Image
	if img.is_compressed() and img.decompress() != OK:
		push_error("Lighthouse3D: cannot decompress %s" % ART_BODY)
		return null
	if Vector2(img.get_size()) != (art().canvas as Vector2):
		push_error("Lighthouse3D: %s is %s, sprite.json canvas %s" % [ART_BODY, img.get_size(),
			art().canvas])
		return null
	_pick_mask = BitMap.new()
	_pick_mask.create_from_image_alpha(img, PICK_ALPHA)
	return _pick_mask


## The screen bbox of the tower (plinth top to roof tip, the gallery's radius) under `proj`:
## the pick box of §5. PAINTED: the card's screen rect (its four corners along the camera's
## right and up axes, as the billboard draws them).
func screen_box(proj: BoardProjection) -> Rect2:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	if look == LighthouseLook.PAINTED:
		var a := art()
		var ppc: float = a.px_per_cell
		var canvas: Vector2 = a.canvas
		var anchor: Vector2 = a.anchor
		var b := proj.camera_transform().basis
		var foot := position + Vector3(0.0, plinth_top(), 0.0)
		for x: float in [-anchor.x / ppc, (canvas.x - anchor.x) / ppc]:
			for y: float in [(anchor.y - canvas.y) / ppc, anchor.y / ppc]:
				var s := proj.to_screen(foot + b.x * x + b.y * y)
				lo = lo.min(s)
				hi = hi.max(s)
		return Rect2(lo, hi - lo)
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
