class_name BoardProjectionTest
extends GdUnitTestSuite
## LT-128 (docs/design/LT-128-b2-view.md) b2 maths without a running Game: §2 the projection
## against a real Camera3D and BoardView's b2 roles (project, unproject, figure_scale, depth)
## on square and hex maps, §4 the pan clamp (zoom 1 has no pan, every corner reachable at
## ZOOM_MAX, the view never leaves the map), §7 / §14 Q2 the SubViewport scale (pixel parity
## cap, web min(parity, WEB_SCALE)), §8 I1 the arc as a real height, and S11 F6 the default
## view (web b2, desktop flat). The camera is the spec's default (BoardProjection.DEFAULT_TILT
## / DEFAULT_FOV) plus one other setting, so no case passes on one lucky angle. The oracle for
## screen positions is Camera3D.unproject_position, never BoardProjection itself.

const PX_TOL := 0.01  ## §2: to_screen vs Camera3D, base px
const CELL_TOL := 1e-4  ## round trips, cells
const OTHER_TILT := 55.0  ## a second camera setting (the S17 sweep's steepest)
const OTHER_FOV := 35.0

var _vp: SubViewport
var _cam3d: Camera3D


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_cam3d = null


## A b2 view over `g` at the camera `tilt`/`fov`, fitted (§4) to the day V.
func _b2_view(g: GridTopology, tilt := BoardProjection.DEFAULT_TILT,
		fov := BoardProjection.DEFAULT_FOV) -> BoardView:
	var v := BoardView.new()
	v.grid = g
	v.proj = BoardProjection.new()
	v.proj.viewport_size = BoardProjection.base_size()
	v.proj.tilt_deg = tilt
	v.proj.fov_deg = fov
	v.proj.fit(g.bounds(), _day_v())
	return v


static func _day_v() -> Rect2:
	var v := BoardView.play_rect()
	v.end.x = SidePanel.panel_rect().position.x
	return v


## A real Camera3D in a SubViewport of the base size, copying `proj` the way Board3D does.
func _camera_for(proj: BoardProjection) -> Camera3D:
	if _vp == null:
		_vp = SubViewport.new()
		_vp.size = Vector2i(proj.viewport_size)
		_vp.own_world_3d = true
		add_child(_vp)
		_cam3d = Camera3D.new()
		_cam3d.keep_aspect = Camera3D.KEEP_HEIGHT
		_cam3d.near = BoardProjection.NEAR
		_cam3d.far = BoardProjection.FAR
		_vp.add_child(_cam3d)
		_cam3d.current = true
	_cam3d.transform = proj.camera_transform()
	_cam3d.fov = proj.fov_deg
	return _cam3d


func _cam_screen(cam: Camera3D, p: Vector2, h := 0.0) -> Vector2:
	return cam.unproject_position(Vector3(p.x, h, p.y))


## Ground sample points over the map, its edges included.
static func _samples(b: Rect2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in 7:
		for j in 5:
			out.append(b.position + b.size * Vector2(i / 6.0, j / 4.0))
	return out


# --- §2 projection vs Camera3D -------------------------------------------------------------

func test_to_screen_matches_a_camera3d_over_the_map_at_two_settings() -> void:
	for setting: Array in [[BoardProjection.DEFAULT_TILT, BoardProjection.DEFAULT_FOV],
			[OTHER_TILT, OTHER_FOV]]:
		var view := _b2_view(SquareGrid.new(24, 14), setting[0], setting[1])
		var cam := _camera_for(view.proj)
		for p in _samples(view.grid.bounds()):
			for h: float in [0.0, 0.6]:
				var want := _cam_screen(cam, p, h)
				var got := view.proj.to_screen(Vector3(p.x, h, p.y))
				assert_float(got.distance_to(want)).override_failure_message(
					"tilt %s fov %s p %s h %s: %s vs camera %s" % [setting[0], setting[1], p, h,
					got, want]).is_less_equal(PX_TOL)


func test_cell_to_screen_and_project_reach_the_camera_image_through_one_origin() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var cam := _camera_for(view.proj)
	for p in _samples(view.grid.bounds()):
		assert_float(view.cell_to_screen(p).distance_to(_cam_screen(cam, p))) \
			.override_failure_message("cell_to_screen %s" % p).is_less_equal(PX_TOL)
		# project's frame is screen minus origin(); a height is a real 3D lift
		var lifted := view.project(p, 0.6) + view.origin()
		assert_float(lifted.distance_to(_cam_screen(cam, p, 0.6))) \
			.override_failure_message("project(p, 0.6) %s" % p).is_less_equal(PX_TOL)


func test_the_camera_sits_behind_the_near_row_and_the_far_row_is_up_the_screen() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var p := view.proj
	var pos := p.camera_position()
	var t := deg_to_rad(p.tilt_deg)
	var want := Vector3(p.target.x, 0, p.target.y) + p.distance * Vector3(0, cos(t), sin(t))
	assert_float(pos.distance_to(want)).is_less(1e-4)
	var x := p.target.x  # the column under the screen centre: no yaw keeps it vertical
	var far := view.cell_to_screen(Vector2(x, 0))
	var near := view.cell_to_screen(Vector2(x, 14))
	assert_float(far.y).is_less(near.y)
	assert_float(absf(far.x - near.x)).is_less(PX_TOL)


# --- §2 unproject: the ray-plane hit, square and hex (§10) ----------------------------------

func _assert_round_trip(view: BoardView) -> void:
	var a := view.cells_to_px(0.5)
	var inset := 2.0
	var checked := 0
	for c: Vector2i in view.grid.cells():
		var centre := view.grid.centre(c)
		var pts: Array[Vector2] = [centre]
		for q in view.grid.polygon(c):
			pts.append(centre + (q - centre) * (a - inset) / a)
		for p in pts:
			var s := view.cell_to_screen(p)
			assert_float(view.unproject(s).distance_to(p)).override_failure_message(
				"%s cell %s point %s" % [view.grid.kind(), c, p]).is_less(CELL_TOL)
			assert_vector(view.cell_at_screen(s)).override_failure_message(
				"%s cell %s point %s" % [view.grid.kind(), c, p]).is_equal(c)
			checked += 1
	assert_int(checked).is_greater_equal(24 * 14 * 5)  # a centre and >= 4 corners per cell


func test_unproject_inverts_cell_to_screen_on_a_square_map_centres_and_inset_corners() -> void:
	_assert_round_trip(_b2_view(SquareGrid.new(24, 14)))
	_assert_round_trip(_b2_view(SquareGrid.new(24, 14), OTHER_TILT, OTHER_FOV))


func test_unproject_inverts_cell_to_screen_on_a_hex_map_centres_and_inset_corners() -> void:
	_assert_round_trip(_b2_view(HexGrid.new(24, 14)))


func test_unproject_is_the_ground_point_the_camera_ray_hits() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var cam := _camera_for(view.proj)
	for s: Vector2 in [Vector2(300, 200), Vector2(600, 400), Vector2(850, 560)]:
		var o := cam.project_ray_origin(s)
		var d := cam.project_ray_normal(s)
		var hit := o + d * (-o.y / d.y)
		assert_float(view.unproject(s).distance_to(Vector2(hit.x, hit.z))) \
			.override_failure_message("screen %s" % s).is_less(1e-3)


func test_a_point_above_the_board_is_off_board() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var top := view.cell_to_screen(Vector2(12, 0))
	assert_vector(view.cell_at_screen(top - Vector2(0, 3))).is_equal(BoardView.OFF_BOARD)
	assert_vector(view.cell_at_screen(Vector2(600, 5))).is_equal(BoardView.OFF_BOARD)


# --- §2 / §3.1 figure_scale and depth --------------------------------------------------------

func test_figure_scale_is_the_camera_length_of_one_cell_across_and_one_when_flat() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var cam := _camera_for(view.proj)
	var cell := view.cells_to_px(1.0)
	for p in _samples(view.grid.bounds()):
		var want := _cam_screen(cam, p - Vector2(0.5, 0)).distance_to(
			_cam_screen(cam, p + Vector2(0.5, 0))) / cell
		assert_float(view.figure_scale(p)).is_equal_approx(want, 1e-4)
	assert_float(view.figure_scale(Vector2(12, 0))).is_less(view.figure_scale(Vector2(12, 14)))
	var flat := BoardView.new()
	flat.grid = view.grid
	assert_float(flat.figure_scale(Vector2(12, 0))).is_equal(1.0)


func test_depth_is_minus_the_camera_distance_so_the_near_row_is_drawn_last() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var cam := _camera_for(view.proj)
	var inv := cam.transform.affine_inverse()
	for p in _samples(view.grid.bounds()):
		assert_float(view.depth(p)).is_equal_approx((inv * Vector3(p.x, 0, p.y)).z, 1e-4)
	assert_float(view.depth(Vector2(12, 13))).is_greater(view.depth(Vector2(12, 1)))


# --- §6 / §15: the far-row tap target at the shipped camera ---------------------------------

func test_the_far_row_cell_is_at_least_twenty_base_px_on_its_smaller_side_at_fit() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var cx := 12.5
	var h := view.cell_to_screen(Vector2(cx, 1)).y - view.cell_to_screen(Vector2(cx, 0)).y
	var w := view.cell_to_screen(Vector2(13, 0.5)).x - view.cell_to_screen(Vector2(12, 0.5)).x
	assert_float(minf(h, w)).override_failure_message(
		"far row %s x %s base px at tilt %s fov %s" % [w, h, view.proj.tilt_deg,
		view.proj.fov_deg]).is_greater_equal(20.0)


# --- §4 pan clamp ---------------------------------------------------------------------------

func _fit_cam(cols: int, rows: int) -> BoardCamera:
	var view := BoardView.new()
	view.grid = SquareGrid.new(cols, rows)
	view.proj = BoardProjection.new()
	view.proj.viewport_size = BoardProjection.base_size()
	var cam := BoardCamera.new(view)
	cam.visible_rect = _day_v()
	cam.fit()
	return cam


const PAN_STEPS: Array[Vector2] = [Vector2(200, 0), Vector2(-200, 0), Vector2(0, 150),
	Vector2(0, -150), Vector2(170, 120), Vector2(-170, -120)]


func test_at_zoom_one_no_pan_moves_the_target() -> void:
	for size: Vector2i in [Vector2i(24, 14), Vector2i(32, 18)]:
		var cam := _fit_cam(size.x, size.y)
		var fit_t := cam.view.proj.target
		var fit_d := cam.view.proj.distance
		for d in PAN_STEPS:
			for i in 5:
				cam.pan_by(d)
			assert_float(cam.view.proj.target.distance_to(fit_t)).override_failure_message(
				"map %s pan %s: target %s, fit %s" % [size, d, cam.view.proj.target, fit_t]) \
				.is_less(CELL_TOL)
			assert_float(cam.view.proj.distance).is_equal(fit_d)


func test_the_fitted_map_lies_inside_v() -> void:
	for size: Vector2i in [Vector2i(24, 14), Vector2i(32, 18)]:
		var cam := _fit_cam(size.x, size.y)
		var bb := cam.view.proj.screen_bbox(cam.view.grid.bounds())
		assert_bool(cam.visible_rect.grow(0.5).encloses(bb)).override_failure_message(
			"map %s bbox %s V %s" % [size, bb, cam.visible_rect]).is_true()


func _zoomed_cam(cols: int, rows: int) -> BoardCamera:
	var cam := _fit_cam(cols, rows)
	cam.zoom_by(BoardCamera.ZOOM_MAX, cam.visible_rect.get_center(), false)
	assert_float(cam.zoom).is_equal(BoardCamera.ZOOM_MAX)
	return cam


func test_at_max_zoom_every_map_corner_can_be_panned_into_v() -> void:
	var b := Rect2(0, 0, 24, 14)
	for corner: Array in [[Vector2(b.position.x, b.position.y), Vector2(200, 150)],
			[Vector2(b.end.x, b.position.y), Vector2(-200, 150)],
			[Vector2(b.position.x, b.end.y), Vector2(200, -150)],
			[b.end, Vector2(-200, -150)]]:
		var cam := _zoomed_cam(24, 14)
		var p: Vector2 = corner[0]
		var inward := (b.get_center() - p).normalized() * 0.3  # just inside the corner cell
		for i in 60:
			cam.pan_by(corner[1])
		var s := cam.view.cell_to_screen(p + inward)
		assert_bool(cam.visible_rect.has_point(s)).override_failure_message(
			"corner %s at %s, V %s" % [p, s, cam.visible_rect]).is_true()


func test_at_max_zoom_a_long_pan_never_shows_more_than_the_margin_of_sea() -> void:
	var b := Rect2(0, 0, 24, 14)
	var cam := _zoomed_cam(24, 14)
	var slack := cam.view.px_to_cells(BoardView.PAN_MARGIN) + 1e-3
	var grown := b.grow(slack)
	var v := cam.visible_rect
	for d in PAN_STEPS:
		for i in 60:
			cam.pan_by(d)
		for s: Vector2 in [v.get_center(), Vector2(v.get_center().x, v.position.y),
				Vector2(v.get_center().x, v.end.y)]:
			var g := cam.view.unproject(s)
			assert_bool(grown.has_point(g)).override_failure_message(
				"pan %s: screen %s sees ground %s outside %s" % [d, s, g, grown]).is_true()


# --- §7 / §14 Q2 SubViewport resolution ------------------------------------------------------

const MAPS: Array[Vector2] = [Vector2(24, 14), Vector2(32, 18), Vector2(12, 8)]
const STRETCHES: Array[float] = [0.5, 1.0, 1.3333, 2.0]


## SubViewport px for map `m` (cells) at scale `s`: the logical board (map + SUB_MARGIN round
## it) times s squared.
func _sub_px(m: Vector2, s: float) -> float:
	var view := BoardView.new()
	var l := m + Vector2.ONE * 2.0 * Board3D.SUB_MARGIN
	return view.cells_to_px(l.x) * view.cells_to_px(l.y) * s * s


## The flat board's px for map `m` at root stretch `st`.
func _flat_px(m: Vector2, st: float) -> float:
	var view := BoardView.new()
	return view.cells_to_px(m.x) * view.cells_to_px(m.y) * st * st


func test_the_board_subviewport_never_shades_more_px_than_the_flat_board() -> void:
	for m in MAPS:
		for st in STRETCHES:
			var s := Board3D.scale_policy(st, m, false)
			var sub := _sub_px(m, s)
			var flat := _flat_px(m, st)
			assert_float(sub).override_failure_message(
				"map %s stretch %s: %s px vs flat %s" % [m, st, sub, flat]) \
				.is_less_equal(flat * (1.0 + 1e-6))
			assert_float(sub).is_greater_equal(flat * (1.0 - 1e-6))  # parity, not below it


func test_the_web_scale_is_the_parity_scale_capped_at_the_owner_web_scale() -> void:
	assert_float(Board3D.WEB_SCALE).is_equal(0.5)  # owner Q2: "b2 в вебе на масштабе 0,5"
	for m in MAPS:
		for st in STRETCHES:
			var parity := Board3D.scale_policy(st, m, false)
			var web := Board3D.scale_policy(st, m, true)
			assert_float(web).is_equal_approx(minf(parity, Board3D.WEB_SCALE), 1e-9)
			assert_float(web).is_less_equal(Board3D.WEB_SCALE)


func test_a_board_scale_override_wins_over_the_policy_on_desktop_and_web() -> void:
	assert_float(Board3D.scale_policy(2.0, MAPS[0], false, 0.75)).is_equal(0.75)
	assert_float(Board3D.scale_policy(2.0, MAPS[0], true, 0.75)).is_equal(0.75)


# --- §8 I1 arc as a real height ---------------------------------------------------------------

func _fx(view: BoardView) -> FxLayer:
	var fx := FxLayer.new()
	fx.view = view
	return auto_free(fx)


func test_the_arc_peak_is_a_height_in_cells_foreshortened_at_its_depth() -> void:
	var view := _b2_view(SquareGrid.new(24, 14))
	var cam := _camera_for(view.proj)
	var fx := _fx(view)
	var h := 1.4
	for row: float in [1.0, 12.5]:
		var from := Vector2(6, row)
		var to := Vector2(14, row)
		var mid := from.lerp(to, 0.5)
		var peak := fx.arc_point(from, to, h, 0.5) + view.origin()
		assert_float(peak.distance_to(_cam_screen(cam, mid, h))).override_failure_message(
			"row %s: peak %s vs camera %s" % [row, peak, _cam_screen(cam, mid, h)]) \
			.is_less_equal(PX_TOL)
		var quarter := fx.arc_point(from, to, h, 0.25) + view.origin()
		assert_float(quarter.distance_to(_cam_screen(cam, from.lerp(to, 0.25), h * 0.75))) \
			.is_less_equal(PX_TOL)
		# the ends lie on the ground
		assert_float((fx.arc_point(from, to, h, 0.0) + view.origin()).distance_to(
			_cam_screen(cam, from))).is_less_equal(PX_TOL)
		assert_float((fx.arc_point(from, to, h, 1.0) + view.origin()).distance_to(
			_cam_screen(cam, to))).is_less_equal(PX_TOL)
		# a screen-px lift of h cells is not what the camera shows at this depth
		var flat_lift := _cam_screen(cam, mid) - Vector2(0, view.cells_to_px(h))
		assert_float(peak.distance_to(flat_lift)).is_greater(1.0)


func test_at_identity_the_arc_is_a_pure_screen_up_bulge_of_its_height() -> void:
	var view := BoardView.new()
	view.grid = SquareGrid.new(24, 14)
	var fx := _fx(view)
	var from := Vector2(5, 10)
	var to := Vector2(5, 3)  # a vertical throw: no sideways bend
	for k: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var p := fx.arc_point(from, to, 1.0, k)
		var g := view.project(from.lerp(to, k))
		assert_float(p.x).is_equal_approx(g.x, 1e-4)
		assert_float(g.y - p.y).is_equal_approx(view.cells_to_px(4.0 * k * (1.0 - k)), 1e-4)


# --- S11 F6 / owner Q2: the default view ----------------------------------------------------

func test_without_a_view_flag_the_web_runs_b2_and_the_desktop_runs_flat() -> void:
	var none := PackedStringArray()
	for debug_build: bool in [true, false]:
		assert_str(DebugArgs.parse(none, debug_build, true).view).is_equal(DebugArgs.VIEW_B2)
		assert_str(DebugArgs.parse(none, debug_build, false).view).is_equal(DebugArgs.VIEW_FLAT)


func test_a_debug_view_flag_overrides_the_default_and_a_release_build_ignores_it() -> void:
	var to_flat := PackedStringArray(["--view=flat"])
	var to_b2 := PackedStringArray(["--view", "b2"])
	assert_str(DebugArgs.parse(to_flat, true, true).view).is_equal(DebugArgs.VIEW_FLAT)
	assert_str(DebugArgs.parse(to_b2, true, false).view).is_equal(DebugArgs.VIEW_B2)
	assert_str(DebugArgs.parse(to_flat, false, true).view).is_equal(DebugArgs.VIEW_B2)
	assert_str(DebugArgs.parse(to_b2, false, false).view).is_equal(DebugArgs.VIEW_FLAT)
	var bogus := PackedStringArray(["--view=iso"])
	assert_str(DebugArgs.parse(bogus, true, true).view).is_equal(DebugArgs.VIEW_B2)
	assert_str(DebugArgs.parse(bogus, true, false).view).is_equal(DebugArgs.VIEW_FLAT)
