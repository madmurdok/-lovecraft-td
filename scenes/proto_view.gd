class_name ProtoView
extends Node
## LT-64/S2 THROWAWAY prototype (branch proto/LT-64-views, never merged): angled views.
## `-- --view=a|b2|c [--tilt=<deg>] [--fov=<deg>] [--zoom=<f>] [--ss=<n>]`.
##   a  : oblique 2.5D, Board transform scaled in y by cos(tilt), figures upright, y-sorted.
##   b2 : the 2D board in a SubViewport on a 3D plane, perspective Camera3D at `tilt` from
##        vertical; figures drawn 2D at the projected ground point (scaled by depth).
##   c  : flat logic, CELL_Y = 0.75 CELL_X, procedural angled art (tile front strips, box
##        towers, tall-ellipse enemies on a foot shadow), y-sorted.
## Zoom: + / - keys (also keypad) or Ctrl + mouse wheel. No view arg: baseline unchanged.

const ZOOM_STEP := 1.1
const ZOOM_MIN := 0.4
const ZOOM_MAX := 4.0
const B2_MARGIN := 40.0  ## px of sea around the map in the SubViewport

static var mode := ""  ## "", "a", "b2", "c"
static var tilt_deg := 45.0
static var fov_deg := 50.0
static var zoom := 1.0
static var ss := 1  ## b2 SubViewport oversampling
static var sy := 1.0  ## a / c: on-screen y scale of the ground
static var inst: ProtoView
static var _parsed := false

var game: Game
var sub: SubViewport
var cam: Camera3D
var plane: MeshInstance3D
var figures: Node2D  ## b2: root-canvas holder of the EntityLayer
var plane_size := Vector2.ONE  ## b2: plane size in world units (1 unit = 1 cell)
var sub_logical := Vector2.ONE  ## b2: SubViewport size in board px (before ss)


static func parse() -> void:
	if _parsed:
		return
	_parsed = true
	var args: Array = Array(OS.get_cmdline_user_args())
	if OS.has_feature("web"):  ## throwaway: ?view=b2&tilt=45 -> --view=b2 --tilt=45
		var q := str(JavaScriptBridge.eval("window.location.search")).trim_prefix("?")
		for kv in q.split("&", false):
			args.append("--" + kv)
	for a in args:
		if a.begins_with("--view="):
			mode = a.trim_prefix("--view=")
		elif a.begins_with("--tilt="):
			tilt_deg = a.trim_prefix("--tilt=").to_float()
		elif a.begins_with("--fov="):
			fov_deg = a.trim_prefix("--fov=").to_float()
		elif a.begins_with("--zoom="):
			zoom = a.trim_prefix("--zoom=").to_float()
		elif a.begins_with("--ss="):
			ss = maxi(1, a.trim_prefix("--ss=").to_int())
	if mode not in ["a", "b2", "c"]:
		mode = ""
	sy = cos(deg_to_rad(tilt_deg)) if mode == "a" else (0.75 if mode == "c" else 1.0)


static func active() -> bool:
	parse()
	return mode != ""


## a / c: the Board's transform (zoom about the play rect's centre, ground squashed in y).
## b2: the map's top-left at B2_MARGIN in the SubViewport. Baseline: origin + pan.
static func board_xform(view: BoardView) -> Transform2D:
	parse()
	if mode == "b2":
		var b := view.grid.bounds() if view.grid != null else Rect2()
		return Transform2D(0, Vector2(B2_MARGIN, B2_MARGIN) - b.position * BoardView.CELL)
	if mode == "":
		return Transform2D(0, view.origin())
	var p := BoardView.play_rect().get_center()
	var s := Vector2(zoom, zoom * sy)
	return Transform2D(Vector2(s.x, 0), Vector2(0, s.y), p + view.pan + s * (BoardView.ORIGIN - p))


## The transform that draws a figure (authored in board px, standing on foot `f`) upright.
func figure_matrix(f: Vector2) -> Transform2D:
	if mode != "b2":
		return Transform2D(Vector2(1, 0), Vector2(0, 1.0 / sy), Vector2(0, f.y - f.y / sy))
	var w := board_to_world(f)
	var sp := cam.unproject_position(w)
	var k := (cam.unproject_position(w + Vector3(0.5, 0, 0)) \
		- cam.unproject_position(w - Vector3(0.5, 0, 0))).length() / BoardView.CELL
	return Transform2D(Vector2(k, 0), Vector2(0, k), sp - k * f)


## b2: board-local px -> the point on the 3D plane.
func board_to_world(f: Vector2) -> Vector3:
	var uv := (game.board.transform * f) / sub_logical
	return Vector3((uv.x - 0.5) * plane_size.x, 0, (uv.y - 0.5) * plane_size.y)


## b2: a screen point -> SubViewport px (board canvas), or null off the plane.
func screen_to_sub(p: Vector2) -> Variant:
	var o := cam.project_ray_origin(p)
	var n := cam.project_ray_normal(p)
	if absf(n.y) < 1e-6:
		return null
	var t := -o.y / n.y
	if t < 0:
		return null
	var w := o + n * t
	return Vector2(w.x / plane_size.x + 0.5, w.z / plane_size.y + 0.5) * sub_logical


func _ready() -> void:
	inst = self
	if mode == "b2":
		_setup_b2()
	print("LT-64 proto view=%s tilt=%.1f sy=%.3f fov=%.1f zoom=%.2f ss=%d" %
		[mode, tilt_deg, sy, fov_deg, zoom, ss])
	_round_trip.call_deferred()


func _setup_b2() -> void:
	var board := game.board
	var b := board.view.grid.bounds()
	sub_logical = b.size * BoardView.CELL + Vector2(2, 2) * B2_MARGIN
	plane_size = sub_logical / BoardView.CELL
	sub = SubViewport.new()
	sub.name = "BoardViewport"
	sub.size = Vector2i(sub_logical * ss)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.disable_3d = true
	game.add_child(sub)
	game.move_child(sub, 0)
	if ss > 1:
		sub.canvas_transform = Transform2D().scaled(Vector2(ss, ss))
	board.reparent(sub, false)
	game.lighting.modulate_node.reparent(sub, false)  # darkness must share the lights' canvas
	board.transform = board_xform(board.view)

	var world := Node3D.new()
	world.name = "World3D"
	game.add_child(world)
	plane = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = plane_size
	plane.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = sub.get_texture()
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	plane.material_override = mat
	world.add_child(plane)
	cam = Camera3D.new()
	cam.fov = fov_deg
	world.add_child(cam)
	cam.current = true
	_place_camera()

	# Figures leave the board canvas and draw on the root canvas at projected points.
	figures = Node2D.new()
	figures.name = "Figures"
	game.add_child(figures)
	board.entity_layer.reparent(figures, false)
	board.entity_layer.transform = Transform2D.IDENTITY


func _place_camera() -> void:
	if cam == null:
		return
	var t := deg_to_rad(tilt_deg)
	# Distance that fits the plane's depth in the vertical fov, then zoomed.
	var fit := maxf(plane_size.y, plane_size.x * 675.0 / 1200.0) * 0.5 \
		/ tan(deg_to_rad(fov_deg) * 0.5)
	var d := fit * 1.05 / zoom
	cam.position = Vector3(0, d * cos(t), d * sin(t))
	cam.look_at(Vector3.ZERO, Vector3(0, 0, -1))


func _set_zoom(z: float) -> void:
	zoom = clampf(z, ZOOM_MIN, ZOOM_MAX)
	if mode == "b2":
		_place_camera()
	else:
		game.board.view.panned.emit()  # Board._on_panned re-applies board_xform
	game.board.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed:
		match k.keycode:
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
				_set_zoom(zoom * ZOOM_STEP)
				get_viewport().set_input_as_handled()
				return
			KEY_MINUS, KEY_KP_SUBTRACT:
				_set_zoom(zoom / ZOOM_STEP)
				get_viewport().set_input_as_handled()
				return
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.ctrl_pressed \
			and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_set_zoom(zoom * (ZOOM_STEP if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP))
		get_viewport().set_input_as_handled()
		return
	if mode != "b2" or not (event is InputEventMouse):
		return
	# b2 picking: ray -> plane -> SubViewport px, then the board handles it there.
	var q: Variant = screen_to_sub((event as InputEventMouse).position)
	if q == null:
		return
	var ev := event.duplicate() as InputEventMouse
	ev.position = q
	ev.global_position = q
	get_viewport().set_input_as_handled()
	sub.push_input(ev, true)


## Picking proof: every cell centre -> screen -> cell must come back to itself.
func _round_trip() -> void:
	var view := game.board.view
	var worst := 0.0
	var bad := 0
	var n := 0
	for c in view.grid.cells():
		var p := view.grid.centre(c)
		var back := Vector2.ZERO
		if mode == "b2":
			var scr := cam.unproject_position(board_to_world(view.cell_to_world(p)))
			var q: Variant = screen_to_sub(scr)
			back = view.screen_to_cells(q) if q != null else Vector2(INF, INF)
		else:
			back = view.screen_to_cells(view.cell_to_screen(p))
		worst = maxf(worst, back.distance_to(p))
		if view.grid.cell_at(back) != c:
			bad += 1
		n += 1
	print("LT-64 proto round-trip: cells=%d mismatched=%d worst=%.5f cells" % [n, bad, worst])
