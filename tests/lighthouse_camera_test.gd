class_name LighthouseCameraTest
extends GdUnitTestSuite
## LT-217 S9 (docs/design/LT-217-lighthouse-3d.md §10, board_camera row): "include top_h() in
## `top` only if the lighthouse is within 3 rows of the far edge; on LT-210's map it is in the
## middle rows, so expected: no change". Pure math, no Game, no frames.
##
## Pinned: (1) on v3_diamond the fit is exactly the fit of the terrain alone (BoardView.top_h())
## and the roof tip lies inside the visible rect; (2) with the lighthouse within 3 rows of the
## far edge the roof tip is still inside the visible rect, as the note says it must be.

const DIAMOND := "res://tests/fixtures/maps/v3_diamond"
const RECT := Rect2(0, 48, 1200, 560)
## A hex map, L on the second row from the far edge (row index 1), sea and a start around it.
const NEAR_FAR_EDGE: Array = [
	"~~~~~~~~~~",
	"~~~L~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"S.........",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
]
const NEAR_NEAR_EDGE: Array = [
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"S.........",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~L~~~~~~",
]


func _diamond() -> MapDef:
	var root: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("%s/map.json" % DIAMOND))
	var errors: Array[String] = []
	var m := MapDef.parse_root(root, errors)
	assert_array(errors).is_empty()
	return m


func _map(rows: Array, kind := "hex") -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


func _camera(m: MapDef) -> BoardCamera:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.look = CellLook.for_map(m)
	v.proj = BoardProjection.new()
	var cam := BoardCamera.new(v)
	cam.set_visible_rect(RECT)
	cam.fit()
	return cam


func _tip_screen(cam: BoardCamera, m: MapDef) -> Vector2:
	var c := m.lighthouse_centre()
	var lh := Lighthouse3D.new()
	var top := lh.top_h()
	lh.free()
	return cam.view.proj.to_screen(Vector3(c.x, top, c.y))


func test_the_roof_is_taller_than_any_terrain() -> void:
	var lh := Lighthouse3D.new()
	var top := lh.top_h()
	lh.free()
	assert_float(top).is_equal_approx(Lighthouse3D.look_top_h(), 1e-3)  # LT-243: the look's
	assert_float(top).is_greater(TerraceBuilder.levels(_diamond()).max())


func test_on_the_diamond_map_the_fit_is_the_terrains_alone() -> void:
	var m := _diamond()
	var cam := _camera(m)
	var ref := BoardProjection.new()
	ref.fit(m.grid.bounds(), RECT, cam.view.top_h())
	assert_float(cam.d_fit).is_equal_approx(ref.distance, 1e-4)
	assert_float(cam.view.top_h()).is_less(1.0)  # the terrain's own top, not the roof


func test_on_the_diamond_map_the_roof_tip_is_inside_the_visible_rect() -> void:
	var m := _diamond()
	var cam := _camera(m)
	var tip := _tip_screen(cam, m)
	assert_bool(RECT.grow(0.5).has_point(tip)).override_failure_message(
		"roof tip %s outside %s" % [tip, RECT]).is_true()


func test_within_three_rows_of_the_far_edge_the_roof_tip_is_inside_the_visible_rect() -> void:
	# The note: the fit includes top_h() when the lighthouse is within 3 rows of the far edge.
	var m := _map(NEAR_FAR_EDGE)
	assert_float(m.lighthouse_centre().y).is_less(3.0)
	var cam := _camera(m)
	var tip := _tip_screen(cam, m)
	assert_bool(RECT.grow(0.5).has_point(tip)).override_failure_message(
		"roof tip %s outside %s (d_fit %s)" % [tip, RECT, cam.d_fit]).is_true()


func test_near_the_near_edge_the_roof_tip_is_inside_the_visible_rect() -> void:
	var m := _map(NEAR_NEAR_EDGE)
	var cam := _camera(m)
	var tip := _tip_screen(cam, m)
	assert_bool(RECT.grow(0.5).has_point(tip)).override_failure_message(
		"roof tip %s outside %s" % [tip, RECT]).is_true()


# --- LT-217 S17: the clamp keeps the roof tip in V ----------------------------------------------

const ROOF_TOL := 0.5  ## px

## A camera on NEAR_FAR_EDGE fitted to RECT, with the fit target noted.
func _far_camera() -> Array:
	var m := _map(NEAR_FAR_EDGE)
	var cam := _camera(m)
	return [m, cam, cam.view.proj.target]


func _assert_tip_in(cam: BoardCamera, m: MapDef, v: Rect2) -> void:
	var tip := _tip_screen(cam, m)
	assert_bool(tip.y >= v.position.y - ROOF_TOL and v.grow(ROOF_TOL).has_point(tip)) \
		.override_failure_message("roof tip %s outside %s" % [tip, v]).is_true()


func _assert_target(cam: BoardCamera, want: Vector2) -> void:
	assert_bool(cam.view.proj.target.is_equal_approx(want)).override_failure_message(
		"target %s, want %s" % [cam.view.proj.target, want]).is_true()


func test_lighthouse_top_is_zero_off_a_hex_map_within_three_far_rows() -> void:
	assert_float(_map(NEAR_FAR_EDGE).lighthouse_centre().y).is_less(3.0)
	assert_float(_camera(_map(NEAR_FAR_EDGE)).view.lighthouse_top()).is_equal_approx(
		Lighthouse3D.look_top_h(), 1e-3)
	assert_float(_camera(_map(NEAR_NEAR_EDGE)).view.lighthouse_top()).is_equal(0.0)
	assert_float(_camera(_diamond()).view.lighthouse_top()).is_equal(0.0)
	var square := _map(["~L~~", "~~~~", "~~~~", "S...", "~~~~"], "square")
	assert_float(_camera(square).view.lighthouse_top()).is_equal(0.0)


func test_a_square_map_fit_has_no_roof_term() -> void:
	var m := _map(["~L~~", "~~~~", "~~~~", "S...", "~~~~"], "square")
	var cam := _camera(m)
	var ref := BoardProjection.new()
	ref.fit(m.grid.bounds(), RECT, cam.view.top_h())
	assert_float(cam.d_fit).is_equal_approx(ref.distance, 1e-4)


func test_a_mid_board_lighthouse_clamp_is_the_terrains_alone() -> void:
	var m := _diamond()
	var cam := _camera(m)
	var t := cam.view.proj.target
	var v := cam.view
	var terrain := v.proj.clamp_target(Vector2(t.x + 0.3, t.y - 0.7), v.grid.bounds(), RECT,
		v.px_to_cells(BoardView.PAN_MARGIN))
	assert_bool(v.clamp_target(Vector2(t.x + 0.3, t.y - 0.7), RECT).is_equal_approx(terrain)) \
		.is_true()


func test_a_pan_at_zoom_one_keeps_the_fit_and_the_roof_tip() -> void:
	var a := _far_camera()
	var m: MapDef = a[0]
	var cam: BoardCamera = a[1]
	var fit_t: Vector2 = a[2]
	for d: Vector2 in [Vector2(0, 1), Vector2(0, -50), Vector2(30, 50)]:
		cam.pan_by(d)
		_assert_target(cam, fit_t)
		_assert_tip_in(cam, m, RECT)


func test_zoom_two_then_back_to_one_returns_to_the_fit_with_the_roof_in_view() -> void:
	var a := _far_camera()
	var m: MapDef = a[0]
	var cam: BoardCamera = a[1]
	var fit_t: Vector2 = a[2]
	cam.zoom_by(2.0, RECT.get_center(), false)
	cam.zoom_by(0.5, RECT.get_center(), false)
	assert_float(cam.zoom).is_equal_approx(1.0, 1e-4)
	_assert_target(cam, fit_t)
	_assert_tip_in(cam, m, RECT)


func test_a_viewport_change_keeps_the_roof_tip_in_the_new_rect_and_back() -> void:
	var a := _far_camera()
	var m: MapDef = a[0]
	var cam: BoardCamera = a[1]
	var fit_t: Vector2 = a[2]
	var narrow := Rect2(150, 48, 900, 560)
	cam.set_visible_rect(narrow)
	var n := 0
	while cam.easing() and n < 200:
		cam.tick(0.05, Vector2(-100, -100))
		n += 1
	assert_bool(cam.easing()).is_false()
	_assert_tip_in(cam, m, narrow)
	cam.set_visible_rect(RECT)
	n = 0
	while cam.easing() and n < 200:
		cam.tick(0.05, Vector2(-100, -100))
		n += 1
	assert_bool(cam.easing()).is_false()
	_assert_target(cam, fit_t)
	_assert_tip_in(cam, m, RECT)


func test_a_held_key_at_zoom_one_does_not_move_the_camera() -> void:
	var a := _far_camera()
	var cam: BoardCamera = a[1]
	var fit_t: Vector2 = a[2]
	var ev := InputEventKey.new()
	ev.keycode = KEY_UP
	ev.pressed = true
	cam.key_input(ev)
	for i in 5:
		cam.tick(0.1, Vector2(-100, -100))
	_assert_target(cam, fit_t)
	cam.release_all()


func test_at_zoom_two_panning_to_the_far_edge_stops_with_the_roof_tip_at_the_top() -> void:
	var a := _far_camera()
	var m: MapDef = a[0]
	var cam: BoardCamera = a[1]
	cam.zoom_by(2.0, RECT.get_center(), false)
	for i in 40:
		cam.pan_by(Vector2(0, 80))  # the ground moves down: the far edge comes into view
	var tip := _tip_screen(cam, m)
	assert_float(tip.y).is_between(RECT.position.y - ROOF_TOL, RECT.position.y + ROOF_TOL)


func test_at_zoom_two_panning_to_the_near_edge_is_not_held_back_by_the_roof() -> void:
	var a := _far_camera()
	var m: MapDef = a[0]
	var cam: BoardCamera = a[1]
	cam.zoom_by(2.0, RECT.get_center(), false)
	for i in 40:
		cam.pan_by(Vector2(0, 80))
	var far_z := cam.view.proj.target.y
	for i in 80:
		cam.pan_by(Vector2(0, -80))
	var near_z := cam.view.proj.target.y
	assert_float(near_z).is_greater(far_z + 1.0)
	var fit_z: float = (a[2] as Vector2).y
	assert_float(near_z).is_greater(fit_z)  # past the fit: the near bound, not a roof lock
	assert_bool(m.grid.bounds().has_point(cam.view.proj.target)).is_true()


func test_the_camera_cannot_pan_off_the_board() -> void:
	var a := _far_camera()
	var m: MapDef = a[0]
	var cam: BoardCamera = a[1]
	cam.zoom_by(2.0, RECT.get_center(), false)
	var b := m.grid.bounds()
	for d: Vector2 in [Vector2(0, 80), Vector2(0, -80), Vector2(80, 0), Vector2(-80, 0)]:
		for i in 80:
			cam.pan_by(d)
		var t := cam.view.proj.target
		assert_bool(b.grow(cam.view.px_to_cells(BoardView.PAN_MARGIN) + 0.01).has_point(t)) \
			.override_failure_message("target %s off %s after %s" % [t, b, d]).is_true()
