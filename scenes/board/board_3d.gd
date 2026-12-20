class_name Board3D
extends Node3D
## LT-128 §1, §7 (b2): the ground in 3D. BoardViewport (a 2D-only SubViewport) holds the
## board's GroundRoot (map, phantom, ground layers, Lighting) in board px at CELL scale; its
## texture lies on BoardPlane, seen by a Camera3D that copies view.proj each frame.
## SeaPlane, a large flat-colour plane just under the board, covers the screen past the
## board's edge. The upright layer (Board) draws on the root canvas over this 3D view.
## Placement is absolute: a Node3D does not inherit its Node2D parent's transform.
## LT-162 (LT-149 §3 D5, H3): on a map with raised cells (hex or square), BoardTerrace
## (TerraceBuilder's mesh, the same texture) is drawn instead of BoardPlane, never both, so the
## draw calls stay the plane's. A map with nothing raised keeps BoardPlane.
## LT-237 (LT-210 §4.4): WaterSurface, the level flood's sea sheet (FloodLayer drives it);
## hidden unless a level flood shows, then one more draw call.
## LT-244 (docs/design/LT-244-innsmouth-town.md §6): on a map with a town (TownRules.fits) the
## ground (SubViewport, planes, terrace) covers the town too (view.ground_bounds(): the map grown
## west by DEPTH + HEATH columns), the town cells are extra raised cells of the terrace, and
## TownHouses (one more draw call) stands on the lots.
## LT-257 (docs/design/LT-257-annexes-on-board.md §2): BandAnnexes, the built annexes on their
## band cells (rooms_source, the snapshot's rooms), so the lighthouse hides the ones behind it.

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
var board_terrace: MeshInstance3D  ## LT-162: shown instead of board_plane when a cell is raised
## LT-162: returns the current MapDef (Game sets it); unset or null keeps BoardPlane.
var map_source := Callable()
var terrace_tris := 0  ## triangles in board_terrace's mesh (0 while BoardPlane is shown)
var sea_plane: MeshInstance3D
var lighthouse: Lighthouse3D  ## LT-217: the lighthouse building; built per map (hex grids only)
var water: WaterSurface  ## LT-237: the level flood's sea sheet (tide line by day, water by night)
var town_houses: TownHouses  ## LT-244: Innsmouth's houses; built per map (hidden without a town)
var annexes: BandAnnexes  ## LT-257: the built annexes on the band (hidden while none is built)
## LT-257: returns the snapshot's rooms (room id -> floor index or annex cell; Game sets it);
## unset shows no annex.
var rooms_source := Callable()
var sea_material: StandardMaterial3D  ## Lighting sets its colour (COLOR_WATER * ambient)
var camera: Camera3D
var _bounds := Rect2()  ## the ground bounds (cells) the planes and the viewport were sized for
var _stretch := -1.0  ## the root stretch the viewport was sized for
var _plane_rect := Rect2()  ## cells covered by BoardPlane (and BoardTerrace's floor)
var _map: MapDef  ## the map and look the terrace was last built for
var _look: CellLook


## The §7 SubViewport scale: pixel parity with the CELL-scale board at the root stretch
## `stretch` (s = stretch * sqrt(map area / logical area), logical = map + SUB_MARGIN round
## it), so the SubViewport never shades more pixels than the CELL-scale board; capped at
## `web_cap` on web.
## `override` > 0 wins (debug).
static func scale_policy(stretch: float, map_cells: Vector2, is_web: bool,
		override := -1.0, web_cap := WEB_SCALE) -> float:
	if override > 0.0:
		return override
	var logical := map_cells + Vector2.ONE * 2.0 * SUB_MARGIN
	var s := stretch * sqrt((map_cells.x * map_cells.y) / (logical.x * logical.y))
	return minf(s, web_cap) if is_web else s


## The SubViewport's logical size (board px, size_2d_override) for ground bounds `b` (cells:
## the map bounds, LT-244: plus the town, view.ground_bounds()).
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

	var tm := bm.duplicate() as StandardMaterial3D
	tm.vertex_color_use_as_albedo = true  # wall shade (TerraceBuilder.SHADE_*); tops are white
	tm.vertex_color_is_srgb = true  # the shade numbers are display-space (LT-149 §3), not linear
	tm.cull_mode = BaseMaterial3D.CULL_DISABLED
	board_terrace = MeshInstance3D.new()
	board_terrace.name = "BoardTerrace"
	board_terrace.material_override = tm
	board_terrace.visible = false
	add_child(board_terrace)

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

	lighthouse = Lighthouse3D.new()
	lighthouse.name = "Lighthouse"
	lighthouse.visible = false
	add_child(lighthouse)

	water = WaterSurface.new()
	add_child(water)

	town_houses = TownHouses.new()
	add_child(town_houses)

	annexes = BandAnnexes.new()
	add_child(annexes)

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
	if view.grid != null and view.ground_bounds() != _bounds:
		_resize()
	_sync_terrace()
	_sync_annexes()
	_sync_camera()


## Rebuilds the terrace when the map or its look changed (O(1) otherwise). The look follows
## the map one draw later (MapLayer.set_map), so a stale look builds nothing until it does.
func _sync_terrace() -> void:
	var m: MapDef = map_source.call() if map_source.is_valid() else null
	if m == _map and view.look == _look:
		return
	_map = m
	_look = view.look
	_build_terrace()
	_build_lighthouse()
	town_houses.show_for(_map if _map != null and _look_fits() else null, _look)


## LT-257: the annexes follow the snapshot's rooms (one dictionary compare when unchanged).
func _sync_annexes() -> void:
	var rooms: Dictionary = rooms_source.call() if rooms_source.is_valid() else {}
	annexes.show_rooms(rooms, view)


## Shows BoardTerrace with a fresh mesh when the current map has a raised cell, else BoardPlane.
func _build_terrace() -> void:
	var arrays := []
	if _map != null and _plane_rect.has_area() and _look_fits():
		arrays = TerraceBuilder.build(_map, _look, _plane_rect,
			TownPlan.heights(_map, TownPlan.of(_map)))  # LT-244: the town's cells too
	terrace_tris = TerraceBuilder.triangle_count(arrays)
	var raised := terrace_tris > 0
	if raised:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		board_terrace.mesh = mesh
	else:
		board_terrace.mesh = null
	board_terrace.visible = raised
	board_plane.visible = not raised


## LT-217: places the lighthouse building on the map's lighthouse centre (hex grids only: the
## plinth is a union of hexes; a square map keeps no building).
func _build_lighthouse() -> void:
	var ok := _map != null and _map.grid.kind() == "hex"
	lighthouse.visible = ok
	if ok:
		lighthouse.build(_map.grid, _map.lighthouse_cells(), _map.lighthouse_centre())


## Whether `_look` is the look of `_map`: its own on hex, none on square (CellLook.for_map).
func _look_fits() -> bool:
	if _look != null:
		return _look.grid == _map.grid
	return _map.grid.kind() != "hex"


## Copies the projection into the Camera3D (§2: the camera follows the math, not the reverse).
func _sync_camera() -> void:
	camera.transform = view.proj.camera_transform()
	camera.fov = view.proj.fov_deg
	lighthouse.tilt_deg = view.proj.tilt_deg  # the painted lamp / top / apex follow the camera


## Root stretch (screen px per base px), SanityFx.screen_scale's formula.
func root_stretch() -> float:
	return get_viewport().get_final_transform().get_scale().x


## Sizes the SubViewport (§7) and places the planes and GroundRoot for the current map and
## window. Runs on resize and map change only, never per zoom step (a reallocation hitches).
func _resize() -> void:
	if view.grid == null:
		return
	var b := view.ground_bounds()  # LT-244: the map plus its town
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
	ground_root.position = view.ground(-top_left)  # ground top-left at SUB_MARGIN
	_plane_rect = Rect2(top_left, plane_cells)
	_build_terrace()  # its UVs follow the plane rect
