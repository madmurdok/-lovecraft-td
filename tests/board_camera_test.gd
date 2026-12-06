class_name BoardCameraTest
extends GdUnitTestSuite
## LT-66 §6 / §9 (10-15) and review fixes R4, R5, rewritten for b2 (LT-203: the only view): the
## camera's keys, drag, wheel, gesture, zoom input, edge pan, V-change ease and auto-reveal,
## picking under a pan, and the Board's input filter. A pan moves `proj.target` (cells); the
## camera is fitted, then zoomed in so it has travel. Every expected target comes from the
## camera's own rule (a screen pan d at point `at` brings the ground at at - d to at),
## evaluated on the projection before the move, never a typed number. Time is driven by
## explicit `tick(delta, mouse)` calls, never a timer.

const DELTA := 0.05
const T_TOL := 1e-4  ## cells
const ZOOM := 2.0  ## the zoom _cam goes to, so every pan has travel on both axes

var _view: BoardView
var _vp: SubViewport
var _game: Game
var _config: GameConfig


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start_game() -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, _config, 7, PackedStringArray())
	await get_tree().process_frame


## V by day: the play rect without the overlay.
static func _day_v() -> Rect2:
	var v := BoardView.play_rect()
	v.end.x = SidePanel.panel_rect().position.x
	return v


## A b2 camera over a `cols` x `rows` map fitted to V (day V by default), at zoom `zoom`
## towards V's centre (at once), so a pan has travel.
func _cam(cols := 24, rows := 14, v := Rect2(), zoom := ZOOM) -> BoardCamera:
	_view = BoardView.new()
	_view.grid = SquareGrid.new(cols, rows)
	_view.proj.viewport_size = BoardProjection.base_size()
	var cam := BoardCamera.new(_view)
	cam.visible_rect = v if v.size != Vector2.ZERO else _day_v()
	cam.fit()
	if zoom != 1.0:
		cam.zoom_by(zoom, cam.visible_rect.get_center(), false)
		assert_float(cam.zoom).is_equal(zoom)
	assert_bool(cam.easing()).is_false()
	return cam


func _park() -> Vector2:  ## a cursor in no edge strip
	return _day_v().get_center()


## The target a screen pan `d` at `at` (V's centre when INF) gives from the camera's current
## state, unclamped: the ground at at - d comes to at.
func _panned(cam: BoardCamera, d: Vector2, at := Vector2.INF) -> Vector2:
	if at == Vector2.INF:
		at = cam.visible_rect.get_center()
	return _view.proj.target + _view.unproject(at - d) - _view.unproject(at)


## Like _panned, and asserts the move has travel: the clamp leaves it where it is.
func _free_pan(cam: BoardCamera, d: Vector2, at := Vector2.INF) -> Vector2:
	var t := _panned(cam, d, at)
	assert_vector(_view.clamp_target(t, cam.visible_rect)).override_failure_message(
		"no travel for pan %s: %s clamps to %s" % [d, t,
		_view.clamp_target(t, cam.visible_rect)]).is_equal_approx(t, Vector2(T_TOL, T_TOL))
	return t


func _assert_target(want: Vector2, what := "") -> void:
	assert_vector(_view.proj.target).override_failure_message(
		"%s: target %s, want %s" % [what, _view.proj.target, want]) \
		.is_equal_approx(want, Vector2(T_TOL, T_TOL))


func _key(code: Key, pressed := true, ctrl := false) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = pressed
	k.ctrl_pressed = ctrl
	return k


func _wheel(button: MouseButton, shift := false, pressed := true) -> InputEventMouseButton:
	var w := InputEventMouseButton.new()
	w.button_index = button
	w.pressed = pressed
	w.shift_pressed = shift
	w.position = _park()
	return w


func _motion(rel: Vector2, mask: int, at := Vector2.ZERO) -> InputEventMouseMotion:
	var m := InputEventMouseMotion.new()
	m.relative = rel
	m.button_mask = mask
	m.position = at
	return m


# --- 11: play rect and clamp -------------------------------------------------------------------

func test_play_rect_is_the_screen_between_the_hud_and_the_footer() -> void:
	var w := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var h := float(ProjectSettings.get_setting("display/window/size/viewport_height"))
	assert_that(BoardView.play_rect()).is_equal(
		Rect2(0, BoardView.HUD_H, w, h - BoardView.HUD_H - BoardView.FOOTER_H))


func test_every_pan_is_clamped_and_a_pan_past_the_end_moves_nothing() -> void:
	var cam := _cam()
	var v := cam.visible_rect
	for d: Vector2 in [Vector2(-1.0e5, 0), Vector2(1.0e5, 0), Vector2(0, -1.0e5),
			Vector2(0, 1.0e5)]:
		var before := _view.proj.target
		cam.input(_motion(d, MOUSE_BUTTON_MASK_RIGHT, v.get_center()))
		var t := _view.proj.target
		assert_bool(t.is_equal_approx(before)).override_failure_message("drag %s" % d).is_false()
		assert_vector(_view.clamp_target(t, v)).override_failure_message("drag %s" % d) \
			.is_equal(t)
		# on past the end: no travel along that axis (the other axis may shift, since the
		# perspective clamp is a trapezoid, not a box)
		var axis := 0 if d.x != 0.0 else 1
		cam.input(_motion(d.normalized() * 50.0, MOUSE_BUTTON_MASK_RIGHT, v.get_center()))
		assert_float(_view.proj.target[axis]).override_failure_message(
			"drag on past the end %s" % d).is_equal_approx(t[axis], T_TOL)


# --- 10: picking under a pan -----------------------------------------------------------------

func test_every_cell_is_picked_at_its_screen_centre_across_the_pan_range() -> void:
	var cam := _cam()
	var misses: Array[String] = []
	for d: Vector2 in [Vector2.ZERO, Vector2(-1.0e5, -1.0e5), Vector2(2.0e5, 0),
			Vector2(0, 2.0e5), Vector2(-1.0e5, -1.0e5)]:
		cam.pan_by(d)
		for y in 14:
			for x in 24:
				var c := Vector2i(x, y)
				var at := _view.cell_to_screen(_view.grid.centre(c))
				if _view.cell_at_screen(at) != c:
					misses.append("target %s cell %s" % [_view.proj.target, c])
		var p := Vector2(3.25, 4.75)
		assert_vector(_view.unproject(_view.cell_to_screen(p))).is_equal_approx(p,
			Vector2(T_TOL, T_TOL))
	assert_array(misses).is_empty()


func test_the_board_node_stays_at_the_origin_and_a_click_after_a_pan_opens_that_cell() -> void:
	await _start_game()
	var board := _game.board
	var view := board.view
	var cam := board.camera
	var v := cam.visible_rect
	cam.zoom_by(ZOOM, v.get_center(), false)
	var m := _game.sim.state.map
	for d: Vector2 in [Vector2(-1.0e5, 0), Vector2(1.0e5, 0)]:
		var before := view.proj.target
		cam.pan_by(d)
		assert_bool(view.proj.target.is_equal_approx(before)).override_failure_message(
			"pan %s did not move the camera" % d).is_false()
		assert_vector(board.position).is_equal(view.origin())
		var cell := Vector2i(-1, -1)
		var at := Vector2.ZERO
		for y in m.height:  # a free buildable cell inside V after this pan
			for x in m.width:
				var c := Vector2i(x, y)
				at = view.cell_to_screen(m.grid.centre(c))
				if m.is_buildable(c) and v.grow(-20.0).has_point(at) \
						and board.tower_at_screen(at) == BoardView.OFF_BOARD:
					cell = c
					break
			if cell.x >= 0:
				break
		assert_int(cell.x).override_failure_message("no cell in V after pan %s" % d) \
			.is_greater(-1)
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = pressed
			ev.position = at
			ev.global_position = at
			_vp.push_input(ev)
		await get_tree().process_frame
		assert_bool(_game.picker.visible).override_failure_message("pan %s" % d).is_true()
		assert_vector(Vector2(_game.picker.cell)).is_equal(Vector2(cell))
		_game.close_panels()


# --- 12: keys, drag, wheel, gesture, zoom input -------------------------------------------------

func test_a_held_key_pans_at_the_key_speed_the_other_way_and_release_stops_it() -> void:
	var cam := _cam()
	var step := BoardCamera.KEY_SPEED * DELTA
	var start := _view.proj.target
	# D looks right: the screen moves left by step (the ground right of centre comes to it)
	var want := _free_pan(cam, Vector2(-step, 0))
	assert_float(want.x).is_greater(start.x)
	assert_bool(cam.key_input(_key(KEY_D))).is_true()
	cam.tick(DELTA, _park(), false)
	_assert_target(want, "D held")
	assert_bool(cam.key_input(_key(KEY_D, false))).is_true()
	cam.tick(DELTA, _park(), false)
	_assert_target(want, "D released")
	var cases := {KEY_A: Vector2(step, 0), KEY_LEFT: Vector2(step, 0),
		KEY_RIGHT: Vector2(-step, 0), KEY_W: Vector2(0, step), KEY_UP: Vector2(0, step),
		KEY_S: Vector2(0, -step), KEY_DOWN: Vector2(0, -step)}
	for code: Key in cases:
		_view.set_target(start, _view.proj.distance)
		var w := _free_pan(cam, cases[code])
		cam.key_input(_key(code))
		cam.tick(DELTA, _park(), false)
		cam.key_input(_key(code, false))
		_assert_target(w, "key %d" % code)


func test_right_and_middle_drag_grab_the_ground_and_other_motion_does_not() -> void:
	var cam := _cam()
	var at := _park() + Vector2(30, -20)
	var g := _view.unproject(at - Vector2(-10, 4))
	var want := _free_pan(cam, Vector2(-10, 4), at)
	assert_bool(cam.input(_motion(Vector2(-10, 4), MOUSE_BUTTON_MASK_RIGHT, at))).is_true()
	_assert_target(want, "right drag")
	assert_vector(_view.cell_to_screen(g)).is_equal_approx(at, Vector2(1e-3, 1e-3))
	var at2 := _park() + Vector2(-60, 25)
	want = _free_pan(cam, Vector2(15, -6), at2)
	assert_bool(cam.input(_motion(Vector2(15, -6), MOUSE_BUTTON_MASK_MIDDLE, at2))).is_true()
	_assert_target(want, "middle drag")
	assert_bool(cam.input(_motion(Vector2(15, 0), MOUSE_BUTTON_MASK_LEFT, at2))).is_false()
	assert_bool(cam.input(_motion(Vector2(15, 0), 0, at2))).is_false()
	_assert_target(want, "left / no button")


func test_the_wheel_pans_a_cell_per_notch_and_shift_turns_it_horizontal() -> void:
	var cam := _cam()
	var step := _view.cells_to_px(BoardCamera.WHEEL_CELLS)
	var start := _view.proj.target
	# button, shift, the screen pan one notch gives (its look direction times -step)
	var cases := [[MOUSE_BUTTON_WHEEL_UP, false, Vector2(0, step)],
		[MOUSE_BUTTON_WHEEL_DOWN, false, Vector2(0, -step)],
		[MOUSE_BUTTON_WHEEL_UP, true, Vector2(step, 0)],
		[MOUSE_BUTTON_WHEEL_DOWN, true, Vector2(-step, 0)],
		[MOUSE_BUTTON_WHEEL_LEFT, false, Vector2(step, 0)],
		[MOUSE_BUTTON_WHEEL_RIGHT, false, Vector2(-step, 0)]]
	for c: Array in cases:
		_view.set_target(start, _view.proj.distance)
		var want := _free_pan(cam, c[2])
		assert_bool(cam.input(_wheel(c[0], c[1]))).is_true()
		_assert_target(want, "wheel %d shift %s" % [c[0], c[1]])
		assert_float(cam.zoom).is_equal(ZOOM)
	# a release is not a notch
	_view.set_target(start, _view.proj.distance)
	cam.input(_wheel(MOUSE_BUTTON_WHEEL_UP, false, false))
	_assert_target(start, "release")


func test_a_pan_gesture_moves_a_cell_per_unit_and_a_left_click_never_pans() -> void:
	var cam := _cam()
	var g := InputEventPanGesture.new()
	g.delta = Vector2(1, 0)
	var want := _free_pan(cam, Vector2(-_view.cells_to_px(1.0), 0))
	assert_bool(cam.input(g)).is_true()
	_assert_target(want, "gesture")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = _park()
	assert_bool(cam.input(click)).is_false()
	_assert_target(want, "left click")


func test_ctrl_or_cmd_wheel_plus_minus_and_pinch_zoom() -> void:
	var cam := _cam(24, 14, Rect2(), 1.0)
	var ctrl := _wheel(MOUSE_BUTTON_WHEEL_UP)
	ctrl.ctrl_pressed = true
	assert_bool(cam.input(ctrl)).is_true()
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_STEP, 1e-6)
	var meta := _wheel(MOUSE_BUTTON_WHEEL_DOWN)
	meta.meta_pressed = true
	assert_bool(cam.input(meta)).is_true()
	assert_float(cam.zoom).is_equal_approx(1.0, 1e-6)
	assert_bool(cam.key_input(_key(KEY_EQUAL))).is_true()
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_STEP, 1e-6)
	assert_bool(cam.key_input(_key(KEY_KP_ADD))).is_true()
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_STEP * BoardCamera.ZOOM_STEP, 1e-6)
	assert_bool(cam.key_input(_key(KEY_MINUS))).is_true()
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_STEP, 1e-6)
	assert_bool(cam.key_input(_key(KEY_MINUS, true, true))).is_false()  # Ctrl+- is a shortcut
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_STEP, 1e-6)
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 1.1
	pinch.position = _park()
	assert_bool(cam.input(pinch)).is_true()
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_STEP * 1.1, 1e-6)
	assert_bool(cam.easing()).is_false()  # a pinch zooms at once
	assert_float(_view.proj.distance).is_equal_approx(cam.d_fit / cam.zoom, 1e-6)


# --- R5: a shortcut is not a pan ----------------------------------------------------------------

func test_a_pan_key_with_a_modifier_is_not_taken_and_a_release_still_clears_the_hold() -> void:
	var cam := _cam()
	var start := _view.proj.target
	assert_bool(cam.key_input(_key(KEY_D, true, true))).is_false()  # Ctrl+D
	cam.tick(DELTA, _park(), false)
	_assert_target(start, "Ctrl+D")
	var meta := _key(KEY_A)
	meta.meta_pressed = true
	assert_bool(cam.key_input(meta)).is_false()
	var alt := _key(KEY_A)
	alt.alt_pressed = true
	assert_bool(cam.key_input(alt)).is_false()
	cam.tick(DELTA, _park(), false)
	_assert_target(start, "Cmd+A / Alt+A")
	# held plain, then released with a modifier down: the key must not stick
	assert_bool(cam.key_input(_key(KEY_D))).is_true()
	assert_bool(cam.key_input(_key(KEY_D, false, true))).is_true()
	cam.tick(DELTA, _park(), false)
	_assert_target(start, "released with Ctrl")


# --- 13: edge pan ------------------------------------------------------------------------------

func test_edge_pan_starts_after_the_dwell_and_not_before() -> void:
	var cam := _cam()
	var v := cam.visible_rect
	var start := _view.proj.target
	var strip := Vector2(v.end.x - BoardCamera.EDGE_PX * 0.5, v.get_center().y)
	assert_bool(v.has_point(strip)).is_true()
	assert_vector(cam.edge_look(strip)).is_equal(Vector2.RIGHT)
	cam.tick(0.2, strip)
	_assert_target(start, "0.2 s in the strip")
	# 0.1 s past the dwell: the right strip looks right, the screen moves left
	var want := _free_pan(cam,
		Vector2(-BoardCamera.EDGE_SPEED * (0.4 - BoardCamera.EDGE_DWELL), 0))
	cam.tick(0.2, strip)
	_assert_target(want, "0.4 s in the strip")
	# exactly the dwell moves nothing
	var cam2 := _cam()
	var start2 := _view.proj.target
	cam2.tick(BoardCamera.EDGE_DWELL, strip)
	_assert_target(start2, "exactly the dwell")


func test_the_left_strip_pans_the_other_way() -> void:
	var cam := _cam()
	var v := cam.visible_rect
	var start := _view.proj.target
	var strip := Vector2(v.position.x + BoardCamera.EDGE_PX * 0.5, v.get_center().y)
	assert_vector(cam.edge_look(strip)).is_equal(Vector2.LEFT)
	var want := _free_pan(cam,
		Vector2(BoardCamera.EDGE_SPEED * (0.4 - BoardCamera.EDGE_DWELL), 0))
	assert_float(want.x).is_less(start.x)
	cam.tick(0.2, strip)
	cam.tick(0.2, strip)
	_assert_target(want, "left strip")


func test_the_overlay_the_hud_and_the_footer_never_edge_pan() -> void:
	var cam := _cam()
	var v := cam.visible_rect
	var play := BoardView.play_rect()
	var start := _view.proj.target
	var spots := {
		"overlay": Vector2(SidePanel.panel_rect().position.x + 4.0, v.get_center().y),
		"overlay far edge": Vector2(play.end.x - 2.0, v.get_center().y),
		"hud": Vector2(v.get_center().x, play.position.y - 4.0),
		"footer": Vector2(v.get_center().x, play.end.y + 4.0),
		"footer corner": Vector2(v.end.x - 2.0, play.end.y + 4.0),
	}
	for label: String in spots:
		cam.release_all()
		cam.tick(0.4, spots[label])
		cam.tick(0.4, spots[label])
		_assert_target(start, label)


func test_leaving_the_strip_resets_the_dwell_and_no_edge_ok_means_no_pan() -> void:
	var cam := _cam()
	var v := cam.visible_rect
	var start := _view.proj.target
	var strip := Vector2(v.end.x - 2.0, v.get_center().y)
	cam.tick(0.2, strip)
	cam.tick(DELTA, _park())
	cam.tick(0.2, strip)  # 0.2 s again, not 0.4
	_assert_target(start, "dwell reset")
	var cam2 := _cam()
	var start2 := _view.proj.target
	cam2.tick(0.4, strip, false)
	cam2.tick(0.4, strip, false)  # Control hovered, unfocused, button held ...
	_assert_target(start2, "edge_ok false")


func test_at_zoom_one_no_edge_strip_moves_the_camera_by_day_or_night() -> void:
	for v: Rect2 in [_day_v(), BoardView.play_rect()]:
		var cam := _cam(24, 14, v, 1.0)
		var start := _view.proj.target
		var c := v.get_center()
		for p: Vector2 in [Vector2(v.end.x - 2.0, c.y), Vector2(v.position.x + 2.0, c.y),
				Vector2(c.x, v.position.y + 2.0), Vector2(c.x, v.end.y - 2.0)]:
			cam.release_all()
			cam.tick(0.4, p)
			cam.tick(0.4, p)
			_assert_target(start, "V %s strip %s" % [v, p])


# --- 14: ease --------------------------------------------------------------------------------

## A zoomed camera panned to the far right end of the day range, then the overlay hides.
func _eased_cam() -> BoardCamera:
	var cam := _cam()
	cam.pan_by(Vector2(-1.0e5, 0))
	cam.set_visible_rect(BoardView.play_rect())
	return cam


func test_a_v_change_eases_target_and_distance_through_the_smoothstep_midpoint() -> void:
	var cam := _eased_cam()
	var t0 := _view.proj.target
	var d0 := _view.proj.distance
	assert_bool(cam.easing()).is_true()
	cam.tick(BoardCamera.EASE_SECONDS / 2.0, _park(), false)
	var t_mid := _view.proj.target
	var d_mid := _view.proj.distance
	assert_bool(cam.easing()).is_true()
	cam.tick(BoardCamera.EASE_SECONDS / 2.0, _park(), false)
	assert_bool(cam.easing()).is_false()
	var t1 := _view.proj.target
	var d1 := _view.proj.distance
	assert_float(absf(d1 - d0)).is_greater(1e-3)  # there was a distance to ease
	assert_float(d1).is_equal_approx(cam.d_fit / cam.zoom, 1e-6)
	assert_vector(_view.clamp_target(t1, cam.visible_rect)).is_equal_approx(t1,
		Vector2(T_TOL, T_TOL))
	# smoothstep(0.5) = 0.5: half way at half the time
	assert_vector(t_mid).is_equal_approx(t0.lerp(t1, 0.5), Vector2(T_TOL, T_TOL))
	assert_float(d_mid).is_equal_approx(lerpf(d0, d1, 0.5), 1e-4)
	# a quarter of the time is less than a quarter of the way (smoothstep(0.25) = 0.15625)
	var cam2 := _eased_cam()
	cam2.tick(BoardCamera.EASE_SECONDS / 4.0, _park(), false)
	assert_float(_view.proj.distance).is_equal_approx(lerpf(d0, d1, 0.15625), 1e-4)


func test_user_input_during_the_ease_cancels_it_and_clamps_at_once() -> void:
	for how: String in ["pan_by", "held key", "wheel"]:
		var cam := _eased_cam()
		cam.tick(0.05, _park(), false)
		assert_bool(cam.easing()).is_true()
		match how:
			"pan_by":
				cam.pan_by(Vector2(-1, 0))
			"held key":
				cam.key_input(_key(KEY_D))
				cam.tick(DELTA, _park(), false)
			"wheel":
				cam.input(_wheel(MOUSE_BUTTON_WHEEL_RIGHT))
		assert_bool(cam.easing()).override_failure_message(how).is_false()
		assert_float(_view.proj.distance).override_failure_message(how) \
			.is_equal_approx(cam.d_fit / cam.zoom, 1e-6)  # the ease's end distance, at once
		var t := _view.proj.target
		assert_vector(_view.clamp_target(t, cam.visible_rect)).override_failure_message(how) \
			.is_equal_approx(t, Vector2(T_TOL, T_TOL))


func test_setting_the_same_v_again_does_not_ease() -> void:
	var cam := _cam()
	var t := _view.proj.target
	cam.set_visible_rect(cam.visible_rect)
	assert_bool(cam.easing()).is_false()
	_assert_target(t, "same V")


# --- 15: auto-reveal ---------------------------------------------------------------------------

## The reveal box half-size round ground point `p` at the current camera.
func _reveal_r(p: Vector2) -> float:
	return _view.cells_to_px(BoardCamera.REVEAL_CELLS) * _view.figure_scale(p)


func test_reveal_pans_by_the_least_amount_that_brings_the_point_inside_at_once() -> void:
	var cam := _cam()
	var v := cam.visible_rect
	# a ground point right of V (under the overlay), on the map
	var p := _view.unproject(Vector2(v.end.x + 60.0, v.get_center().y))
	assert_bool(_view.grid.bounds().has_point(p)).override_failure_message("p %s" % p).is_true()
	assert_float(_view.cell_to_screen(p).x + _reveal_r(p)).is_greater(v.end.x)
	cam.reveal(p)
	assert_bool(cam.easing()).is_false()
	assert_float(_view.cell_to_screen(p).x + _reveal_r(p)).is_equal_approx(v.end.x, 0.5)
	# a point already inside moves nothing
	var before := _view.proj.target
	cam.reveal(_view.unproject(v.get_center()))
	_assert_target(before, "inside")
	# a point past the left edge comes back from the other side
	var q := _view.unproject(Vector2(v.position.x - 60.0, v.get_center().y))
	assert_bool(_view.grid.bounds().has_point(q)).override_failure_message("q %s" % q).is_true()
	cam.reveal(q)
	assert_float(_view.cell_to_screen(q).x - _reveal_r(q)).is_equal_approx(v.position.x, 0.5)


# --- R4: the Board's input filter ----------------------------------------------------------------

class SpyCamera:
	extends BoardCamera
	var inputs := 0

	func input(event: InputEvent) -> bool:
		inputs += 1
		return super.input(event)


func test_the_board_hands_the_camera_only_drag_wheel_and_gesture_events() -> void:
	await _start_game()
	var board := _game.board
	var spy := SpyCamera.new(board.view)
	board.camera = spy
	board._unhandled_input(_motion(Vector2(3, 0), 0))  # a plain mouse move
	board._unhandled_input(_motion(Vector2(3, 0), MOUSE_BUTTON_MASK_LEFT))
	board._unhandled_input(_key(KEY_D))
	board._unhandled_input(_key(KEY_A, false))
	assert_int(spy.inputs).is_equal(0)
	board._unhandled_input(_motion(Vector2(3, 0), MOUSE_BUTTON_MASK_RIGHT))
	board._unhandled_input(_motion(Vector2(3, 0), MOUSE_BUTTON_MASK_MIDDLE))
	board._unhandled_input(_wheel(MOUSE_BUTTON_WHEEL_UP))
	board._unhandled_input(InputEventPanGesture.new())
	board._unhandled_input(InputEventMagnifyGesture.new())
	assert_int(spy.inputs).is_equal(5)
