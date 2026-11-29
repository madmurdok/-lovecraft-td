class_name Board3D
extends Node3D
## LT-128 §1, §7 (b2): the ground in 3D. BoardViewport (a 2D-only SubViewport) holds the
## board's GroundRoot (map, phantom, ground layers, Lighting) in board px exactly as in flat
## mode; its texture lies on BoardPlane, seen by a Camera3D that copies view.proj each frame.
## SeaPlane, a large flat-colour plane just under the board, covers the screen past the
## board's edge. The upright layer (Board) draws on the root canvas over this 3D view.
## Placement is absolute: a Node3D does not inherit its Node2D parent's transform.

const SUB_MARGIN := 1.0  ## cells of ground drawn round the map (light spill, fog at the edge)
const WEB_SCALE := 0.5  ## LT-128 Q2 (owner): the web build's SubViewport scale cap
const SEA_SIZE := 4000.0  ## cells; past every camera the fit or a zoom can reach
const SEA_DROP := 0.01  ## cells below the board plane

var view: BoardView
var ground_root: Node2D  ## the board's GroundRoot, moved into the SubViewport in _ready
## SubViewport px per board px; <= 0 picks scale_policy (§7), > 0 overrides it
## (`--board-scale`, the measure slice).
var scale_override := -1.0
var web := OS.has_feature("web")
var viewport: SubViewport  ## BoardViewport
var board_plane: MeshInstance3D
var sea_plane: MeshInstance3D
var sea_material: StandardMaterial3D  ## Lighting sets its colour (COLOR_WATER * ambient)
var camera: Camera3D
var _bounds := Rect2()  ## the map bounds (cells) the planes and the viewport were sized for
var _stretch := -1.0  ## the root stretch the viewport was sized for


## The §7 SubViewport scale: pixel parity with the flat board at the root stretch `stretch`
## (s = stretch * sqrt(map area / logical area), logical = map + SUB_MARGIN round it), so
## the SubViewport never shades more pixels than the flat board; capped at `web_cap` on web.
## `override` > 0 wins (debug).
static func scale_policy(stretch: float, map_cells: Vector2, is_web: bool,
		override := -1.0, web_cap := WEB_SCALE) -> float:
	if override > 0.0:
		return override
	var logical := map_cells + Vector2.ONE * 2.0 * SUB_MARGIN
	var s := stretch * sqrt((map_cells.x * map_cells.y) / (logical.x * logical.y))
	return minf(s, web_cap) if is_web else s


## The SubViewport's logical size (board px, size_2d_override) for map bounds `b` (cells).
func logical_px(b: Rect2) -> Vector2i:
	var l := b.size + Vector2.ONE * 2.0 * SUB_MARGIN
	return Vector2i(ceili(view.cells_to_px(l.x)), ceili(view.cells_to_px(l.y)))


## LT-151: takes the board's view and GroundRoot, not the Board (G17: scenes/board names no
## scenes class).
func _init(p_view: BoardView, p_ground_root: Node2D) -> void:
	view = p_view
	ground_root = p_ground_root
	name = "Board3D"


func _ready() -> void:
	viewport = SubViewport.new()
	viewport.name = "BoardViewport"
	viewport.disable_3d = true
	viewport.transparent_bg = false
	viewport.msaa_2d = Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.size_2d_override_stretch = true
	add_child(viewport)
	var gr := ground_root
	gr.get_parent().remove_child(gr)
	gr.show_behind_parent = false
	viewport.add_child(gr)

	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	bm.albedo_texture = viewport.get_texture()
	board_plane = MeshInstance3D.new()
	board_plane.name = "BoardPlane"
	board_plane.mesh = PlaneMesh.new()
	board_plane.material_override = bm
	add_child(board_plane)

	sea_material = StandardMaterial3D.new()
	sea_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sea_material.albedo_color = BoardPalette.COLOR_WATER
	var sea_mesh := PlaneMesh.new()
	sea_mesh.size = Vector2(SEA_SIZE, SEA_SIZE)
	sea_plane = MeshInstance3D.new()
	sea_plane.name = "SeaPlane"
	sea_plane.mesh = sea_mesh
	sea_plane.material_override = sea_material
	add_child(sea_plane)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = BoardProjection.NEAR
	camera.far = BoardProjection.FAR
	add_child(camera)
	camera.current = true
	get_viewport().size_changed.connect(_resize)
	view.panned.connect(_sync_camera)  # LT-128 §4: a camera move shows in the same frame
	_resize()
	_sync_camera()


func _process(_delta: float) -> void:
	if view.grid != null and view.grid.bounds() != _bounds:
		_resize()
	_sync_camera()


## Copies the projection into the Camera3D (§2: the camera follows the math, not the reverse).
func _sync_camera() -> void:
	camera.transform = view.proj.camera_transform()
	camera.fov = view.proj.fov_deg


## Root stretch (screen px per base px), SanityFx.screen_scale's formula.
func root_stretch() -> float:
	return get_viewport().get_final_transform().get_scale().x


## Sizes the SubViewport (§7) and places the planes and GroundRoot for the current map and
## window. Runs on resize and map change only, never per zoom step (a reallocation hitches).
func _resize() -> void:
	if view.grid == null:
		return
	var b := view.grid.bounds()
	var st := root_stretch()
	if b == _bounds and is_equal_approx(st, _stretch):
		return
	_bounds = b
	_stretch = st
	var logical := logical_px(b)
	var s := scale_policy(st, b.size, web, scale_override)
	viewport.size_2d_override = logical
	viewport.size = Vector2i(maxi(1, roundi(logical.x * s)), maxi(1, roundi(logical.y * s)))
	var plane_cells := Vector2(view.px_to_cells(logical.x), view.px_to_cells(logical.y))
	var top_left := b.position - Vector2.ONE * SUB_MARGIN
	var c := top_left + plane_cells * 0.5
	(board_plane.mesh as PlaneMesh).size = plane_cells
	board_plane.position = Vector3(c.x, 0, c.y)
	sea_plane.position = Vector3(c.x, -SEA_DROP, c.y)
	ground_root.position = view.ground(-top_left)  # map top-left at SUB_MARGIN
