extends Node2D
## LT-219 (docs/design/LT-219-map-editor.md §2.2-§2.5, §4.8): the map editor's window. Shows a
## saved map on the game's 3D board (MapLayer tiles, terraces, lighthouse, town, painted tops, sea)
## at the play tilt with the game's camera, outlines the cell a stroke would start on (the visible
## top under the cursor, BoardView.cell_at_screen, the game's own pick) and toggles a steep view
## with T so low cells hidden behind islands can be reached. Left-drag paints terrain or heights
## through the model (MapEdit); during the drag the painted cells show as a flat preview
## (EditMarks), on release the board is rebuilt once and the map checked again (MapCheck): the
## failing cells are marked on the board and the rule list (RulePanel) tags checks that passed at
## load as NEW. Cmd/Ctrl+S saves only while the check passes. Not part of the game: excluded from
## exports, no class_name (nothing may name it).
## Launch: scripts/map-editor.sh <name or folder> [--mute]
## Keys: 1-5 terrain . # ^ ~ S, H terrain/height tool, 0-9 level, B brush 1/7, Alt+click pick,
## Cmd/Ctrl+Z undo, Cmd/Ctrl+Shift+Z redo, F next failure, T steep view, Cmd/Ctrl+S save, Esc quit.
## Probe (agents): --shot <out.png> [--at x,y] [--steep] [--brush 7] [--stroke c:x,y[;x,y...]
## [--hold]] [--save] renders, saves a screenshot and quits. --at fixes the pointer at screen point
## x,y (base units); --stroke paints terrain or level `c` on text cells x,y (as map.json's rows) as
## one stroke (--hold leaves it open, showing the preview); --save then tries to save.

const MapEdit := preload("res://tools/editor/map_edit.gd")
const MapSheet := preload("res://tools/proto/map_sheet.gd")
const EditMarks := preload("res://tools/editor/edit_marks.gd")
const RulePanel := preload("res://tools/editor/rule_panel.gd")
const STEEP_TILT := 10.0  ## §2.3: degrees from vertical; walls hide almost nothing
const PANEL_W := 300.0  ## the rule panel's width at the right edge (base units)
const USAGE := "usage: scripts/map-editor.sh <name or folder> [--mute]"
const SHOT_FRAMES := 30  ## frames rendered before a --shot is taken
const SHOT_RETRY_FRAMES := 120  ## more frames a --shot waits while the window is still blank
const EDITOR_NEAR := 1.0  ## cells; nothing is nearer the camera than this at any zoom
const FIT_MARGIN := 1.0  ## cells of sea round the map and town in the zoom-1 fit (both tilts)
const KIND_KEYS := {KEY_1: ".", KEY_2: "#", KEY_3: "^", KEY_4: "~", KEY_5: "S"}
const KIND_NAMES := {".": "island", "#": "channel", "^": "rock", "~": "sea", "S": "entry",
	"L": "lighthouse"}
const PARSE_CODE := "parse"  ## MapCheck's check of MapDef.parse_root
const BANNER_TEXT := "town and routes hidden: the map does not parse (see list; undo restores)"
const STROKE_STEP := 6.0  ## base px between the samples of one drag segment (no skipped cells)

var view := BoardView.new()
var camera := BoardCamera.new(view)
var ground_root: Node2D
var map_layer: Board.MapLayer
var marks: EditMarks  ## failing cells, stroke preview, hover (on the ground texture)
var hover_label: HoverLabel
var board_3d: Board3D
var panel_layer: CanvasLayer
var panel: RulePanel
var banner: Label  ## over the board while the map does not parse (town and routes not drawn)
var edit: RefCounted  ## MapEdit
var sheet: MapSheet  ## the check of the shown edit (single-use, rebuilt per refresh)
var load_fail_codes: Array[String] = []  ## checks failing at load (§2.4 NEW is relative to them)
var new_codes: Array[String] = []  ## checks failing now that passed at load
var hover := BoardView.OFF_BOARD  ## the picked visible top under the pointer
var probe_at := Vector2.INF  ## --at: a fixed pointer (base units); INF = the mouse
var height_tool := false  ## H: paints levels instead of terrain
var kind := "."  ## the terrain a stroke paints (MapEdit.KINDS)
var level := 1  ## the level a height stroke paints
var brush := 1  ## 1 or 7 cells
var stroking := false  ## a stroke is open (left button held)
var fail_cursor := -1  ## F: index into failures()
var message := ""  ## the panel's message line
var message_bad := false  ## shown in red (a refusal)
var load_error := ""  ## why the last load_map returned false
var _shown_def: MapDef
var _mouse_in_window := true
var _mouse_stroke := false  ## the open stroke follows the left button (ends when it is up)
var _last_stroke_pos := Vector2.INF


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
		printerr("cannot open %s: %s" % [dir, load_error])
		get_tree().quit(2)
		return
	_probe(args)


## The probe args (header): pointer, tilt, brush, a scripted stroke, a save, a screenshot.
func _probe(args: PackedStringArray) -> void:
	var at := DebugArgs.arg_value(args, "--at")
	if at != "":
		var xy := at.split_floats(",")
		if xy.size() == 2:
			probe_at = Vector2(xy[0], xy[1])
	if args.has("--steep"):
		toggle_steep()
	if DebugArgs.arg_value(args, "--brush") == "7":
		brush = 7
	var stroke := DebugArgs.arg_value(args, "--stroke")
	if stroke.contains(":"):
		var c := stroke.get_slice(":", 0)
		if c.is_valid_int():
			height_tool = true
			level = int(c)
		else:
			kind = c
		begin_stroke()
		for xy_text in stroke.get_slice(":", 1).split(";", false):
			var xy := xy_text.split_floats(",")
			if xy.size() == 2:
				stroke_at(edit.grid.cell_of_text(int(xy[0]), int(xy[1])))
		if not args.has("--hold"):
			end_stroke()
	if args.has("--save"):
		save()
	var shot := DebugArgs.arg_value(args, "--shot")
	if shot != "":
		_shot_and_quit(shot)


## §2.2 steps 1-6 (Game._add_board_3d, Board._ready): view, ground root with the map layer and
## the marks, camera, Board3D, the upright hover label, the rule panel. Board3D moves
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
	marks = EditMarks.new()
	marks.name = "EditMarks"
	marks.view = view
	ground_root.add_child(marks)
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
	panel = RulePanel.new()
	panel.name = "RulePanel"
	panel.position = Vector2(BoardProjection.base_size().x - PANEL_W, 0)
	panel.size = Vector2(PANEL_W, BoardProjection.base_size().y)
	panel_layer.add_child(panel)
	banner = Label.new()
	banner.name = "ParseBanner"
	banner.text = BANNER_TEXT
	banner.position = Vector2(12, 8)
	banner.add_theme_font_size_override("font_size", 18)
	banner.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
	banner.add_theme_color_override("font_outline_color", Color.BLACK)
	banner.add_theme_constant_override("outline_size", 6)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.visible = false
	panel_layer.add_child(banner)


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
## the camera fitted at zoom 1. False (reason in load_error) when the model refuses the file
## (MapEdit.open_error) or its rows do not draw at all.
func load_map(dir: String) -> bool:
	var e: RefCounted = MapEdit.open(dir)
	if e == null:
		load_error = MapEdit.open_error
		return false
	if MapDef.parse_for_view((e as MapEdit).root) == null:
		# nothing to draw (e.g. an unknown character in rows): the board and the pick need a def
		load_error = "the rows do not read as a map (MapDef.parse_for_view); fix map.json by hand"
		return false
	edit = e
	map_layer.art_dir = "%s/map_art" % edit.dir
	_shown_def = null
	stroking = false
	marks.preview.clear()
	load_fail_codes.clear()
	refresh()
	for f: Dictionary in sheet.fails:
		load_fail_codes.append(str(f["code"]))
	_show_check()
	# zoom 1 frames the whole map and town (both fronts) with FIT_MARGIN of sea, in both tilts;
	# the game's own fit is tight to the town's edge, which the 3D walls overhang at 10 deg
	camera.fit_rect = view.pan_bounds().grow(FIT_MARGIN)
	camera.fit()
	return true


## §4.8 _refresh: the board shows edit.root (a def that does not parse at all keeps the last one
## drawn), and the check is rerun on it; marks, list and title follow.
func refresh() -> void:
	var def := MapDef.parse_for_view(edit.root)
	if def != null:
		_shown_def = def
		view.grid = def.grid
		view.map = def
		map_layer.set_map(def)  # sets view.look; Board3D rebuilds on the new instance
	sheet = MapSheet.new()
	sheet.load_root(edit.dir, edit.root)
	_show_check()
	hover_label.text = _cell_text(hover)  # the hovered cell may have changed under the cursor
	hover_label.queue_redraw()


## The NEW checks (failing now, passing at load) and the check on the marks, the list, the title.
func _show_check() -> void:
	new_codes.clear()
	for f: Dictionary in sheet.fails:
		var code := str(f["code"])
		if not load_fail_codes.has(code):
			new_codes.append(code)
	marks.set_check(sheet.bad, sheet.fails, new_codes)
	# the board draws a map that does not parse without the town and the routes (parse_for_view):
	# say so, so the owner does not think the stroke erased them
	banner.visible = failing_codes().has(PARSE_CODE)
	panel.sheet = sheet
	panel.new_fails = new_codes
	fail_cursor = -1
	_update_title()
	_update_panel()


## Opens a stroke (left press): one undo step until end_stroke(). Clears the message (a save
## refusal shows until the next stroke).
func begin_stroke() -> void:
	if stroking:
		return
	edit.error = ""
	edit.begin_stroke()
	stroking = true
	marks.preview.clear()
	_say("")


## Paints the current tool with the brush round `cell` (§2.3): each accepted cell joins the
## preview; the board is not rebuilt, so the pick stays where it was. A refusal (the lighthouse,
## heights on a version 2 map) shows in the message.
func stroke_at(cell: Vector2i) -> void:
	if not stroking or cell == BoardView.OFF_BOARD:
		return
	for c in edit.brush_cells(cell, brush):
		var ok: bool = edit.paint_level(c, level) if height_tool else edit.paint_kind(c, kind)
		if ok and height_tool:
			marks.preview[c] = level
		elif ok:
			marks.preview[c] = _kind_colour(c, kind)
	marks.queue_redraw()
	if edit.error != "":
		_say(edit.error, true)


## Closes the stroke (left release): when it changed a cell, rebuilds the board and checks the
## map once (§2.3). True when it changed a cell.
func end_stroke() -> bool:
	if not stroking:
		return false
	stroking = false
	_mouse_stroke = false
	var changed: bool = edit.end_stroke()
	marks.preview.clear()
	if changed:
		refresh()
	else:
		marks.queue_redraw()
		_update_panel()
	return changed


## Alt+click (§2.3): takes the cell's terrain (terrain tool) or level (height tool).
func pick_tool(cell: Vector2i) -> void:
	if cell == BoardView.OFF_BOARD:
		return
	if height_tool:
		level = edit.level(cell)
	elif edit.kind_char(cell) == "L":
		_say("the lighthouse is locked", true)
	elif not MapEdit.KINDS.contains(edit.kind_char(cell)):
		_say("cannot pick \"%s\"" % edit.kind_char(cell), true)  # a hand-edited character
	else:
		kind = edit.kind_char(cell)
	_update_panel()


func undo() -> void:
	end_stroke()
	if edit.undo():
		refresh()
		_say("undone")
	else:
		_say("nothing to undo")


func redo() -> void:
	end_stroke()
	if edit.redo():
		refresh()
		_say("redone")
	else:
		_say("nothing to redo")


## §2.5 Cmd/Ctrl+S: MapEdit.save writes only when the check passes; a refusal names the failing
## checks in red until the next stroke. Saving the played map adds the promote reminder.
func save() -> void:
	end_stroke()
	var r: Dictionary = edit.save()
	if not r["ok"] and r["fails"].is_empty():
		_say(edit.error, true)  # a write failure (map.json may already be saved)
	elif not r["ok"]:
		_say("%s (see list)" % edit.error, true)
	else:
		var s := "saved" if r["written"] else "saved (no change to map.json)"
		if edit.is_played_map() and (r["written"] or r["svg_written"]):
			s += "; played map changed: run promote_map"
		_say(s)
	_update_title()


## Every [cell, check code] a failing check names, in check order (F cycles through them): a
## cell two checks name comes once per check, each with its own code.
func failures() -> Array:
	var out: Array = []
	for f: Dictionary in sheet.fails:
		for c: Vector2i in f["cells"]:
			var pair := [c, str(f["code"])]
			if not out.has(pair):
				out.append(pair)
	return out


## §2.3 F: brings the next failing cell into view (camera.reveal) and names it and its check.
func next_failure() -> void:
	var pairs := failures()
	if pairs.is_empty():
		_say("no failing cells" if sheet.fails.is_empty() else "the failing checks name no cell")
		return
	fail_cursor = (fail_cursor + 1) % pairs.size()
	var c: Vector2i = pairs[fail_cursor][0]
	camera.reveal(view.grid.centre(c))
	var t: Vector2i = edit.grid.text_of(c)
	_say("failure %d/%d: %s at (%d,%d)" % [fail_cursor + 1, pairs.size(), pairs[fail_cursor][1],
		t.x, t.y], true)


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
	_update_panel()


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
	marks.hover = cell
	marks.queue_redraw()
	hover_label.cell = cell
	hover_label.text = _cell_text(cell)
	hover_label.queue_redraw()
	_update_panel()


func _process(delta: float) -> void:
	# a release the panel or another window took ends the stroke too
	if _mouse_stroke and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		end_stroke()
	var p := pointer()
	var edge_ok := probe_at == Vector2.INF and _mouse_in_window and get_window().has_focus() \
		and get_viewport().gui_get_hovered_control() == null \
		and Input.get_mouse_button_mask() == 0
	camera.tick(delta, p, edge_ok)
	# every frame, so a pan, zoom or tilt under a still cursor moves the hover too
	set_hover(pick(p) if probe_at != Vector2.INF or _mouse_in_window else BoardView.OFF_BOARD)


## Left button: the paint stroke (Alt: the eyedropper). Right/middle drag, wheel and gestures go
## to the camera (as Board._unhandled_input), in base units.
func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	var mm := event as InputEventMouseMotion
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		var p := (make_input_local(mb) as InputEventMouseButton).position
		if not mb.pressed:
			end_stroke()
		elif mb.alt_pressed:
			pick_tool(pick(p))
		else:
			begin_stroke()
			_mouse_stroke = true
			_last_stroke_pos = p
			stroke_at(pick(p))
		get_viewport().set_input_as_handled()
		return
	if mm != null and stroking and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
		_stroke_to((make_input_local(mm) as InputEventMouseMotion).position)
		get_viewport().set_input_as_handled()
		return
	if mm != null and not (mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)):
		return
	if mb == null and mm == null and not (event is InputEventPanGesture) \
			and not (event is InputEventMagnifyGesture):
		return
	if camera.input(make_input_local(event)):
		get_viewport().set_input_as_handled()


## Paints along the drag from the last stroke point to `p` every STROKE_STEP px, so a fast drag
## skips no cell.
func _stroke_to(p: Vector2) -> void:
	var from := _last_stroke_pos if _last_stroke_pos != Vector2.INF else p
	var n := maxi(1, ceili(from.distance_to(p) / STROKE_STEP))
	var last := BoardView.OFF_BOARD
	for i in range(1, n + 1):
		var cell := pick(from.lerp(p, float(i) / n))
		if cell != last:
			stroke_at(cell)
			last = cell
	_last_stroke_pos = p


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and _key_command(k):
		get_viewport().set_input_as_handled()
		return
	if camera.key_input(event):
		get_viewport().set_input_as_handled()


## §2.3 keys. True when `k` was an editor command (not a camera key).
func _key_command(k: InputEventKey) -> bool:
	if k.is_command_or_control_pressed():
		match k.keycode:
			KEY_Z:
				if k.shift_pressed:
					redo()
				else:
					undo()
				return true
			KEY_S:
				save()
				return true
		return false
	match k.keycode:
		KEY_T:
			toggle_steep()
		KEY_ESCAPE:
			_try_quit()
		KEY_H:
			if not edit.has_heights():
				_say("no heights (version 2 map)", true)
			else:
				height_tool = not height_tool
				_update_panel()
		KEY_B:
			brush = 7 if brush == 1 else 1
			_update_panel()
		KEY_F:
			next_failure()
		_:
			if height_tool and k.keycode >= KEY_0 and k.keycode <= KEY_9:
				level = k.keycode - KEY_0
			elif not height_tool and KIND_KEYS.has(k.keycode):
				kind = KIND_KEYS[k.keycode]
			else:
				return false
			_update_panel()
	return true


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


## §2.3 Quit: MapEdit.request_quit refuses the first close with unsaved changes; the panel says
## why (a failing map cannot be saved, so closing again discards the edit).
func _try_quit() -> void:
	if edit == null or edit.request_quit():
		get_tree().quit()
		return
	_say("unsaved changes: close again to discard%s" % (
		"" if sheet.fails.is_empty() else " (a failing map cannot be saved)"), true)


func _say(text: String, bad := false) -> void:
	message = text
	message_bad = bad
	_update_panel()


## The tile colour terrain `ch` gets on the board (Board.MapLayer.fill_color), for the preview.
func _kind_colour(cell: Vector2i, ch: String) -> Color:
	if _shown_def == null:
		return Color.GRAY
	return Board.MapLayer.fill_color(_shown_def, MapDef.KIND_OF_V2[ch], _shown_def.side_of(cell))


## "(x,y) kind level" of `cell`, x,y as in map.json's rows; "" off the map.
func _cell_text(cell: Vector2i) -> String:
	if edit == null or cell == BoardView.OFF_BOARD:
		return ""
	var t: Vector2i = edit.grid.text_of(cell)
	var s := "(%d,%d) %s" % [t.x, t.y, edit.kind_char(cell)]
	if edit.has_heights():
		s += " %d" % edit.level(cell)
	return s


## §2.4: "Map editor - <name> PASS|FAIL [*]".
func _update_title() -> void:
	if not is_inside_tree() or edit == null or sheet == null:
		return
	get_window().title = "Map editor - %s %s%s" % [edit.dir.get_file(),
		"PASS" if sheet.fails.is_empty() else "FAIL", " *" if edit.dirty else ""]


## The panel's tool lines (tool, brush, view, hovered cell, keys) and message.
func _update_panel() -> void:
	if panel == null or edit == null:
		return
	var lines := PackedStringArray()
	if height_tool:
		lines.append("tool: height, level %d (0-9; H terrain)" % level)
	else:
		lines.append("tool: terrain %s %s (1-5; H height)" % [KIND_NAMES[kind], kind])
	lines.append("brush %d (B)  view %s (T)  F next failure" % [brush,
		"steep 10" if steep() else "play 35"])
	lines.append("cell: %s%s" % [_cell_text(hover) if hover != BoardView.OFF_BOARD else "-",
		"   unsaved" if edit.dirty else ""])
	lines.append("Alt+click pick  Cmd+Z/Shift+Z  Cmd+S save")
	panel.tool_lines = lines
	panel.message = message
	panel.message_bad = message_bad
	panel.queue_redraw()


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
	print("shot %s hover %s tilt %.0f fails %s new %s message \"%s\"" % [path, hover,
		view.proj.tilt_deg, failing_codes(), new_codes, message])
	if err != OK:
		printerr("cannot save screenshot ", path, ": ", err)
	get_tree().quit(0 if err == OK else 1)


## The codes of the failing checks of the shown edit.
func failing_codes() -> Array[String]:
	var out: Array[String] = []
	for f: Dictionary in sheet.fails:
		out.append(str(f["code"]))
	return out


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
