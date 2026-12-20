extends Node2D
## LT-219 (docs/design/LT-219-map-editor.md §2.2, §2.3, §4.8): the map editor's window. Shows a
## saved map on the game's 3D board (MapLayer tiles, terraces, lighthouse, town, painted tops, sea)
## at the play tilt with the game's camera, outlines the cell a stroke would start on (the visible
## top under the cursor, BoardView.cell_at_screen, the game's own pick) and toggles a steep view
## with T so low cells hidden behind islands can be reached. Not part of the game: excluded from
## exports, no class_name (nothing may name it).
## Launch: godot --path . res://tools/editor/map_editor.tscn -- --mute --map <dir with map.json>
## Probe (agents): --shot <out.png> [--at x,y] [--steep] renders, saves a screenshot and quits;
## --at fixes the pointer at screen point x,y (base units) instead of the mouse.

const MapEdit := preload("res://tools/editor/map_edit.gd")
const MapSheet := preload("res://tools/proto/map_sheet.gd")
const STEEP_TILT := 10.0  ## §2.3: degrees from vertical; walls hide almost nothing
const PANEL_W := 300.0  ## the rule panel's width at the right edge (base units)
const HOVER_COLOR := Color.WHITE
const HOVER_WIDTH := 4.0  ## px on the ground texture
const HOVER_FILL := Color(1, 1, 1, 0.3)
const USAGE := "usage: godot --path . res://tools/editor/map_editor.tscn -- --map <dir> [--mute]"
const SHOT_FRAMES := 30  ## frames rendered before a --shot is taken
const SHOT_RETRY_FRAMES := 120  ## more frames a --shot waits while the window is still blank
const EDITOR_NEAR := 1.0  ## cells; nothing is nearer the camera than this at any zoom
const FIT_MARGIN := 1.0  ## cells of sea round the map and town in the zoom-1 fit (both tilts)

var view := BoardView.new()
var camera := BoardCamera.new(view)
var ground_root: Node2D
var map_layer: Board.MapLayer
var hover_mark: HoverMark
var hover_label: HoverLabel
var board_3d: Board3D
var panel_layer: CanvasLayer
var info: Label  ## the panel's head: map, view mode, hovered cell (S8 grows the rule panel)
var edit: RefCounted  ## MapEdit
var sheet: MapSheet  ## the check of the shown edit (single-use, rebuilt per refresh)
var load_fail_codes: Array[String] = []  ## checks failing at load (§2.4 NEW is relative to them)
var hover := BoardView.OFF_BOARD  ## the picked visible top under the pointer
var probe_at := Vector2.INF  ## --at: a fixed pointer (base units); INF = the mouse
var _shown_def: MapDef
var _mouse_in_window := true


## A test builds the editor itself (`_build()` + `load_map(dir)` before add_child): then the
## launch args are not read and the tree's quit settings are left alone.
func _ready() -> void:
	if edit != null:
		_attach_board_3d()
		_update_title()
		return
	var args := OS.get_cmdline_user_args()
	DebugArgs.apply_mute(args)
	get_tree().auto_accept_quit = false
	var dir := DebugArgs.arg_value(args, "--map")
	if dir == "":
		printerr(USAGE)
		get_tree().quit(2)
		return
	_build()
	if not load_map(dir):
		printerr("cannot open %s: %s" % [dir, MapEdit.open_error])
		get_tree().quit(2)
		return
	var at := DebugArgs.arg_value(args, "--at")
	if at != "":
		var xy := at.split_floats(",")
		if xy.size() == 2:
			probe_at = Vector2(xy[0], xy[1])
	if args.has("--steep"):
		toggle_steep()
	var shot := DebugArgs.arg_value(args, "--shot")
	if shot != "":
		_shot_and_quit(shot)


## §2.2 steps 1-6 (Game._add_board_3d, Board._ready): view, ground root with the map layer and
## the hover mark, camera, Board3D, the upright hover label, the panel layer. Board3D moves
## ground_root into its SubViewport when it enters the tree.
func _build() -> void:
	view.proj.viewport_size = BoardProjection.base_size()
	ground_root = Node2D.new()
	ground_root.name = "GroundRoot"
	add_child(ground_root)
	map_layer = Board.MapLayer.new()
	map_layer.name = "MapLayer"
	map_layer.view = view
	ground_root.add_child(map_layer)
	hover_mark = HoverMark.new()
	hover_mark.name = "HoverMark"
	hover_mark.view = view
	ground_root.add_child(hover_mark)
	var v := BoardView.play_rect()
	v.end.x -= PANEL_W
	camera.visible_rect = v
	board_3d = Board3D.new(view, ground_root)
	board_3d.map_source = func() -> MapDef: return _shown_def
	if is_inside_tree():
		_attach_board_3d()
	hover_label = HoverLabel.new()
	hover_label.name = "HoverLabel"
	hover_label.view = view
	hover_label.position = view.origin()
	add_child(hover_label)
	view.panned.connect(hover_label.queue_redraw)  # the label follows the cell's top on screen
	panel_layer = CanvasLayer.new()
	panel_layer.name = "PanelLayer"
	add_child(panel_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.10, 0.92)
	bg.position = Vector2(BoardProjection.base_size().x - PANEL_W, 0)
	bg.size = Vector2(PANEL_W, BoardProjection.base_size().y)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP  # the board's input stops at the panel
	panel_layer.add_child(bg)
	info = Label.new()
	info.position = Vector2(10, 10)
	info.size = Vector2(PANEL_W - 20, 120)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 14)
	bg.add_child(info)


## Adds Board3D, which moves ground_root into its SubViewport in its _ready. Only from _ready or
## later: while this node is still entering the tree, that reparent is refused.
func _attach_board_3d() -> void:
	add_child(board_3d)
	move_child(board_3d, 0)
	# the editor's fit (whole map + margin) puts the camera ~130 cells away; with the game's near
	# plane (0.05) the depth buffer cannot separate the sea plane from the level-0 floor 0.01
	# below it there, and the steep view shows the sea through the shore (z-fighting)
	board_3d.camera.near = EDITOR_NEAR


## Opens `dir` (§4.8 _load): the model, the board and the check, the load-time failing checks,
## the camera fitted at zoom 1. False when the model refuses the file (MapEdit.open_error).
func load_map(dir: String) -> bool:
	var e: RefCounted = MapEdit.open(dir)
	if e == null:
		return false
	edit = e
	map_layer.art_dir = "%s/map_art" % edit.dir
	_shown_def = null
	refresh()
	load_fail_codes.clear()
	for f: Dictionary in sheet.fails:
		load_fail_codes.append(str(f["code"]))
	# zoom 1 frames the whole map and town (both fronts) with FIT_MARGIN of sea, in both tilts;
	# the game's own fit is tight to the town's edge, which the 3D walls overhang at 10 deg
	camera.fit_rect = view.pan_bounds().grow(FIT_MARGIN)
	camera.fit()
	return true


## §4.8 _refresh: the board shows edit.root (a def that does not parse at all keeps the last one
## drawn), and the check is rerun on it.
func refresh() -> void:
	var def := MapDef.parse_for_view(edit.root)
	if def != null:
		_shown_def = def
		view.grid = def.grid
		view.map = def
		map_layer.set_map(def)  # sets view.look; Board3D rebuilds on the new instance
	sheet = MapSheet.new()
	sheet.load_root(edit.dir, edit.root)
	_update_title()
	_update_info()


## True in the steep view.
func steep() -> bool:
	return view.proj.tilt_deg == STEEP_TILT


## §2.3 T: the play tilt (BoardProjection.DEFAULT_TILT) <-> STEEP_TILT. The camera refits for
## the new tilt (the fit distance and the pan clamp depend on it) and keeps its zoom around the
## same target; the pick follows the projection, so the same cell_at_screen reaches low cells.
func toggle_steep() -> void:
	var p := view.proj
	var z := camera.zoom
	var t := p.target
	p.tilt_deg = BoardProjection.DEFAULT_TILT if steep() else STEEP_TILT
	camera.fit()
	if z > 1.0:
		camera.zoom_by(z, view.project(t) + view.origin(), false)
	view.panned.emit()  # Board3D re-syncs its camera now even when fit kept the target
	_update_info()


## The pointer in base units: --at when set, else the mouse.
func pointer() -> Vector2:
	return probe_at if probe_at != Vector2.INF else get_local_mouse_position()


## The visible top under screen point `p` (base units), OFF_BOARD over the panel or off the map.
func pick(p: Vector2) -> Vector2i:
	if p.x >= camera.visible_rect.end.x:
		return BoardView.OFF_BOARD
	return view.cell_at_screen(p)


func set_hover(cell: Vector2i) -> void:
	if cell == hover:
		return
	hover = cell
	hover_mark.cell = cell
	hover_mark.queue_redraw()
	hover_label.cell = cell
	hover_label.text = _cell_text(cell)
	hover_label.queue_redraw()
	_update_info()


func _process(delta: float) -> void:
	var p := pointer()
	var edge_ok := probe_at == Vector2.INF and _mouse_in_window and get_window().has_focus() \
		and get_viewport().gui_get_hovered_control() == null \
		and Input.get_mouse_button_mask() == 0
	camera.tick(delta, p, edge_ok)
	# every frame, so a pan, zoom or tilt under a still cursor moves the hover too
	set_hover(pick(p) if probe_at != Vector2.INF or _mouse_in_window else BoardView.OFF_BOARD)


## Right/middle drag, wheel and gestures go to the camera (as Board._unhandled_input), in base
## units. The left button is the paint stroke (S8).
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	var mm := event as InputEventMouseMotion
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		return
	if mm != null and not (mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)):
		return
	if mb == null and mm == null and not (event is InputEventPanGesture) \
			and not (event is InputEventMagnifyGesture):
		return
	if camera.input(make_input_local(event)):
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo:
		match k.keycode:
			KEY_T:
				toggle_steep()
				get_viewport().set_input_as_handled()
				return
			KEY_ESCAPE:
				_try_quit()
				get_viewport().set_input_as_handled()
				return
	if camera.key_input(event):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_try_quit()
		NOTIFICATION_WM_MOUSE_EXIT:
			_mouse_in_window = false
		NOTIFICATION_WM_MOUSE_ENTER:
			_mouse_in_window = true
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			camera.release_all()


## §2.3 Quit: MapEdit.request_quit refuses the first close with unsaved changes (S8 shows why).
func _try_quit() -> void:
	if edit == null or edit.request_quit():
		get_tree().quit()


## "(x,y) kind level" of `cell`, x,y as in map.json's rows; "" off the map.
func _cell_text(cell: Vector2i) -> String:
	if edit == null or cell == BoardView.OFF_BOARD:
		return ""
	var t: Vector2i = edit.grid.text_of(cell)
	var s := "(%d,%d) %s" % [t.x, t.y, edit.kind_char(cell)]
	if edit.has_heights():
		s += " %d" % edit.level(cell)
	return s


func _update_title() -> void:
	if not is_inside_tree():
		return
	get_window().title = "Map editor - %s%s" % [edit.dir.get_file(), " *" if edit.dirty else ""]


func _update_info() -> void:
	if info == null or edit == null:
		return
	var lines := PackedStringArray()
	lines.append(edit.dir.get_file())
	lines.append("check: %s" % ("PASS" if sheet != null and sheet.fails.is_empty() else "FAIL"))
	lines.append("view: %s (T)" % ("steep 10" if steep() else "play 35"))
	lines.append("cell: %s" % (_cell_text(hover) if hover != BoardView.OFF_BOARD else "-"))
	info.text = "\n".join(lines)


func _shot_and_quit(path: String) -> void:
	for i in SHOT_FRAMES:
		await get_tree().process_frame
	# a new window can still be blank (one colour) after SHOT_FRAMES: wait for a drawn frame
	var img := get_viewport().get_texture().get_image()
	for i in SHOT_RETRY_FRAMES:
		if not _blank(img):
			break
		await RenderingServer.frame_post_draw
		img = get_viewport().get_texture().get_image()
	if _blank(img):
		printerr("screenshot still blank after %d frames" % (SHOT_FRAMES + SHOT_RETRY_FRAMES))
		get_tree().quit(1)
		return
	var err := img.save_png(path)
	print("shot %s hover %s tilt %.0f" % [path, hover, view.proj.tilt_deg])
	if err != OK:
		printerr("cannot save screenshot ", path, ": ", err)
	get_tree().quit(0 if err == OK else 1)


## True when every pixel of a 9 x 9 sample of `img` has one colour (nothing drawn yet).
static func _blank(img: Image) -> bool:
	var w := img.get_width()
	var h := img.get_height()
	var first := img.get_pixel(0, 0)
	for i in 9:
		for j in 9:
			if img.get_pixel(i * (w - 1) / 8, j * (h - 1) / 8) != first:
				return false
	return true


## The hovered cell's outline on the ground texture, so it shows on the cell's own top (the
## terrace top samples the texture). S8 folds it into EditMarks.
class HoverMark extends Node2D:
	var view: BoardView
	var cell := BoardView.OFF_BOARD

	func _draw() -> void:
		if cell != BoardView.OFF_BOARD and view.grid != null and view.grid.contains(cell):
			view.fill_cell(self, cell, HOVER_FILL)
			view.outline_cell(self, cell, HOVER_COLOR, HOVER_WIDTH)


## §2.2 step 5: the hovered cell's "(x,y) kind level", upright over the 3D view at the cell's
## top (view.cell_centre).
class HoverLabel extends Node2D:
	var view: BoardView
	var cell := BoardView.OFF_BOARD
	var text := ""

	func _draw() -> void:
		if cell == BoardView.OFF_BOARD or text == "" or view.grid == null:
			return
		var f := ThemeDB.fallback_font
		var at := view.cell_centre(cell) + Vector2(10, -10)
		draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
		draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
