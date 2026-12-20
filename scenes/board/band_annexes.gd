class_name BandAnnexes
extends Node3D
## LT-257 (docs/design/LT-257-annexes-on-board.md §2): the built annexes on their band cells,
## in the board's 3D world (1 unit = 1 cell, +Y up), so the lighthouse hides the parts of an
## annex standing behind it (owner Q1: "Настоящая глубина"). The cell of an annex is exactly
## its snapshot.rooms entry (a Vector2i; floor rooms, ints, are skipped): the sim picks it, the
## board never recomputes it. An annex with a card (BuildingArt.rooms(), key = room id) is a
## camera-facing quad with its anchor on the cell's surface, as the painted lighthouse; one
## without is a small stone hut (owner Q2: "Одинаковые домики"), all huts in one mesh lit by
## TownHouses' shader. Not pickable (owner Q3: a click acts as on the rock cell). Rebuilt only
## when the rooms or the map change; Lighting feeds set_light. No sanity tint of its own.

const HUT_W := 0.5  ## hut width (x), cells
const HUT_D := 0.42  ## hut depth (z), cells
const HUT_WALL := 0.30  ## wall height, cells
const HUT_ROOF := 0.22  ## gable rise, cells (ridge along x)
const HUT_WALLS := Color(0.55, 0.53, 0.50)
const HUT_ROOF_COLOR := Color(0.42, 0.20, 0.14)  ## red-brown: never read as a town house
const CARD_ALPHA_SCISSOR := 0.5  ## as the lighthouse card: opaque pixels write depth

var art := BuildingArt.rooms()  ## the room cards (tests swap it before the first show_rooms)
var rebuilds := 0  ## rebuilds so far (test hook, cost check)
var huts: MeshInstance3D  ## every placeholder hut, one surface; no mesh while none is shown
var hut_material: ShaderMaterial
var feet: Dictionary[String, Vector3] = {}  ## room id -> the annex's foot point, as built
var _rooms: Dictionary = {}  ## the rooms the annexes were last built for (a duplicate)
var _map: MapDef  ## the view's map they were built on (cell_h follows it)
var _grid: GridTopology  ## the view's grid they were built on (cell centres follow it)
var _view: BoardView
var _cards: Dictionary[String, Node3D] = {}  ## room id -> its card node
var _card_mats: Array[StandardMaterial3D] = []
var _glow_mats: Array[StandardMaterial3D] = []
var _glows: Array[MeshInstance3D] = []
var _amb := Color.WHITE
var _night := 0.0


func _init() -> void:
	name = "BandAnnexes"
	var sh := Shader.new()
	sh.code = TownHouses.SHADER_CODE
	hut_material = ShaderMaterial.new()
	hut_material.shader = sh
	huts = MeshInstance3D.new()
	huts.name = "Huts"
	huts.material_override = hut_material
	huts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(huts)
	visible = false


## Shows one annex per Vector2i entry of `rooms` (room id -> floor index or annex cell) on
## `view`'s cells. The same rooms on the same map again rebuild nothing (one compare); empty
## rooms (a new run, rooms off) clear and hide the node.
func show_rooms(rooms: Dictionary, view: BoardView) -> void:
	var m: MapDef = view.map if view != null else null
	var g: GridTopology = view.grid if view != null else null
	if rooms == _rooms and m == _map and g == _grid and view == _view:
		return
	_rooms = rooms.duplicate()
	_map = m
	_grid = g
	_view = view
	_build()


## Lighting's ambient colour and night factor (0 day, 1 night): the cards take the ambient,
## the huts the TownHouses shader's `ambient` / `night`, a glow layer's alpha is `night`.
func set_light(amb: Color, night: float) -> void:
	_amb = amb
	_night = night
	hut_material.set_shader_parameter("ambient", Vector3(amb.r, amb.g, amb.b))
	hut_material.set_shader_parameter("night", night)
	for mat in _card_mats:
		mat.albedo_color = Color(amb.r, amb.g, amb.b)
	for mat in _glow_mats:
		mat.albedo_color = Color(1.0, 1.0, 1.0, night)
	for g in _glows:
		g.visible = night > 0.0


func _build() -> void:
	rebuilds += 1
	for id: String in _cards:
		_cards[id].free()
	_cards.clear()
	_card_mats.clear()
	_glow_mats.clear()
	_glows.clear()
	feet.clear()
	var hut_feet: Array[Vector3] = []
	if _view != null and _view.grid != null:
		for id: String in _rooms:
			var v: Variant = _rooms[id]
			if not v is Vector2i:
				continue  # a floor room (or the built-in one): inside the lighthouse
			var cell: Vector2i = v
			var c := _view.grid.centre(cell)
			var foot := Vector3(c.x, _view.cell_h(cell), c.y)
			feet[id] = foot
			var card := art.card(id) if art != null else null
			if card == null:
				hut_feet.append(foot)
				continue
			var node := _card_node(id, card, foot)
			_cards[id] = node
			add_child(node)
	huts.mesh = _huts_mesh(hut_feet)
	huts.visible = huts.mesh != null
	visible = not feet.is_empty()
	set_light(_amb, _night)


## The card of room `id` as a camera-facing quad of canvas / px_per_cell cells, its anchor on
## `foot`; a glow layer, when the card has one, is a second quad, additive and depth-tested
## (an annex window must not shine through the tower).
func _card_node(id: String, card: BuildingArt.Card, foot: Vector3) -> Node3D:
	var ppc := card.px_per_cell
	var quad := QuadMesh.new()
	quad.size = card.size / ppc
	quad.center_offset = Vector3((card.size.x * 0.5 - card.foot.x) / ppc,
		(card.foot.y - card.size.y * 0.5) / ppc, 0.0)
	var root := Node3D.new()
	root.name = "Annex_" + id
	root.position = foot
	var mat := _card_material(card.texture)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = CARD_ALPHA_SCISSOR
	_card_mats.append(mat)
	root.add_child(_mesh_node("Card", quad, mat))
	if card.glow != null:
		var gm := _card_material(card.glow)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		gm.render_priority = 1
		_glow_mats.append(gm)
		var g := _mesh_node("Glow", quad, gm)
		_glows.append(g)
		root.add_child(g)
	return root


## One placeholder hut per foot point, in one mesh (null when there is none): a stone box with
## a red-brown gable roof, built with TownHouses' helpers.
func _huts_mesh(at: Array[Vector3]) -> ArrayMesh:
	if at.is_empty():
		return null
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for p in at:
		var x0 := p.x - HUT_W / 2.0
		var x1 := p.x + HUT_W / 2.0
		var z0 := p.z - HUT_D / 2.0
		var z1 := p.z + HUT_D / 2.0
		var top := p.y + HUT_WALL
		TownHouses._box(v, c, x0, x1, z0, z1, p.y, top, HUT_WALLS)
		TownHouses._roof(v, c, x0, x1, z0, z1, top, HUT_ROOF, true, TownHouses.GABLE,
			HUT_ROOF_COLOR, HUT_WALLS)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am


func _card_material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m


func _mesh_node(node_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
