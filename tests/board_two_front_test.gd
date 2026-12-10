class_name BoardTwoFrontTest
extends FloodTestBase
## LT-195 (docs/design/LT-194-two-front-view.md §1-§5, §10; owner Q1-Q6): the view of a
## two-front map. Written from the note: expected rects, sides, texts and colours come from
## the note's rules and the fixtures' own map data, never from reading the code's results back.
##
## Fixtures: TwoFrontWavesTest.TWO (9 x 5, v2, two_front, spine x = 4: land_1, land_2 west,
## sea_1, sea_2 east, L (4, 1)) for the game, the looks and the rift layer; GEN, the
## generator's two_front preset (MapGenerator.attempt(attempt_seed(2, 0)), 57 x 18) for the
## camera maths; TwoFrontWavesTest.ONE (v2, one front) for "one-front unchanged".
##
## Behaviour (§10) -> tests:
##   B1  test_fit_rect_holds_its_side_and_the_spine_and_no_cell_of_the_other_side,
##       test_fit_rect_is_empty_for_side_zero_and_on_a_one_front_map
##   B2  test_active_side_is_the_next_waves_by_day_and_the_running_ones_at_night
##   B3  test_zoom_one_fits_the_active_side_and_leaves_the_other_sides_edge_outside_v
##   B4  test_zoom_min_is_the_side_fit_over_the_whole_fit,
##       test_one_front_zoom_min_is_one_and_a_notch_out_is_a_no_op
##   B5  test_a_notch_out_snaps_to_the_overview_and_a_notch_in_snaps_back,
##       test_a_pinch_zooms_out_continuously_down_to_zoom_min
##   B6  test_dawn_with_a_side_change_eases_to_the_new_side_over_dawn_ease_seconds
##   B7  test_dawn_on_the_same_side_keeps_the_players_zoom_and_pan
##   B8  test_a_panel_on_a_fitted_camera_recentres_the_side_in_the_new_v,
##       test_a_panel_after_a_user_pan_keeps_the_pan
##   B8b test_the_overview_stays_the_overview_across_a_v_change
##   B9  test_front_text_per_side, test_front_button_is_hidden_on_a_one_front_map,
##       test_front_button_follows_the_active_side_and_flips_at_dawn,
##       test_front_button_press_eases_back_to_the_side_at_zoom_one
##   B10 test_two_front_tiles_take_their_sides_look, test_one_front_v2_tiles_are_unchanged
##   B11 test_the_spine_and_l_keep_todays_colours
##   B12 test_q6_sea_islands_look_and_stand_alike_whatever_their_distance_to_the_edge
##   B13 test_badge_is_the_sum_of_the_row_counts_as_the_snapshot_gives_them,
##       test_site_rows_anchor_on_their_cell_and_draw_a_crack_lit_ones_half_long
##   B14 test_zero_site_row_sits_on_its_routes_entry_with_no_crack_and_a_grey_frame,
##       test_a_row_of_an_unknown_route_is_skipped
##   B15 test_a_cut_close_fades_the_held_rows_and_a_plain_close_drops_them,
##       test_rift_planned_clears_a_running_fade
##   B16 test_crack_width_by_phase_and_progress, test_rift_opened_starts_the_pulse
##   B17 architecture_guard_test (G6b, run, not edited); B18 the one-front camera suites (run).
##
## FRAMES / TIMERS: the game tests step the Game by advance(DT) (no wall clock); the rift draw
## tests await process frames for real _draw calls. Verify runs this suite 5x.
## Controls: LT-195-controls.md (scratchpad of the LT-194 run; the verify slice builds them).

const EPS := 1e-4
const DT := 0.05
const MAX_STEPS := 400
const SETTLE := 40  ## frames of DT: past every ease (0.8 s = 16 frames)

var _vp: SubViewport
var _game: Game
var _board: Board
var _layer: RiftLayer
var _ground: GroundSpy
var _spy: SpyView


func after_test() -> void:
	if is_instance_valid(_ground):
		_ground.free()
	if is_instance_valid(_layer):
		_layer.free()
	if is_instance_valid(_board) and not _board.is_inside_tree():
		_board.free()
	if is_instance_valid(_vp):
		_vp.queue_free()
	elif is_instance_valid(_game):
		_game.free()
	_ground = null
	_layer = null
	_board = null
	_game = null
	_vp = null
	_spy = null


# --- maps ----------------------------------------------------------------------------------

func _parse(root: Dictionary) -> MapDef:
	var r := ConfigReader.new(MAP)
	var m := MapDef.parse(r, root)
	assert_array(r.errors).override_failure_message("map rejected: %s" % str(r.errors)) \
		.is_empty()
	return m


func _rows_root(rows: Array, two_front: bool) -> Dictionary:
	return {"version": 2, "two_front": two_front, "width": String(rows[0]).length(),
		"height": rows.size(), "rows": rows}


func _two_map() -> MapDef:
	return _parse(_rows_root(TwoFrontWavesTest.TWO, true))


func _one_map() -> MapDef:
	return _parse(_rows_root(TwoFrontWavesTest.ONE, false))


## The generator's two-front map (57 x 18), as TwoFrontWavesTest loads it.
func _gen_map() -> MapDef:
	var g := MapGenerator.attempt(MapRng.attempt_seed(2, 0), MapGenParams.two_front())
	assert_str(g.layout_error).is_equal("")
	var m := _parse(g.to_map_dict())
	assert_bool(m.two_front).is_true()
	return m


## The x-range of `c`'s polygon.
func _x_range(m: MapDef, c: Vector2i) -> Vector2:
	var lo := INF
	var hi := -INF
	for p in m.grid.polygon(c):
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	return Vector2(lo, hi)


# --- camera (no Game) ----------------------------------------------------------------------

static func _day_v() -> Rect2:  ## V with the side panel (by day)
	var v := BoardView.play_rect()
	v.end.x = SidePanel.panel_rect().position.x
	return v


static func _night_v() -> Rect2:  ## V without the panel
	return BoardView.play_rect()


func _view(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.proj = BoardProjection.new()
	v.proj.viewport_size = BoardProjection.base_size()
	return v


## A b2 camera over `m` at V `v`, fitted (zoom 1) on `side`'s rect (0: the whole map).
func _cam(m: MapDef, side: int, v := _day_v()) -> BoardCamera:
	var cam := BoardCamera.new(_view(m))
	cam.visible_rect = v
	cam.fit_rect = FrontView.fit_rect(m, side)
	cam.fit()
	return cam


## Runs `cam`'s ease out (no keys, no edge pan).
func _settle(cam: BoardCamera) -> void:
	for i in SETTLE:
		cam.tick(DT, cam.visible_rect.get_center(), false)
	assert_bool(cam.easing()).is_false()


func _bbox(cam: BoardCamera, r: Rect2) -> Rect2:
	return cam.view.proj.screen_bbox(r, cam.view.top_h())


func _assert_inside(cam: BoardCamera, r: Rect2, what: String) -> void:
	var bb := _bbox(cam, r)
	assert_bool(cam.visible_rect.grow(0.5).encloses(bb)).override_failure_message(
		"%s: bbox %s not inside V %s" % [what, bb, cam.visible_rect]).is_true()


func _assert_vec(got: Vector2, want: Vector2, what: String, tol := EPS) -> void:
	assert_float(got.distance_to(want)).override_failure_message(
		"%s: %s, want %s" % [what, got, want]).is_less(tol)


# --- game (SubViewport) ----------------------------------------------------------------------

## res://data with TWO as the map (two_front) and one hybrid wave per entry of `sides`; a
## long build phase (30 s) so no dusk falls inside an ease.
func _cfg(sides: Array) -> GameConfig:
	var waves := []
	for s: String in sides:
		waves.append(wave(one_hybrid(), {}, {"side": s}))
	return fcfg(TwoFrontWavesTest.TWO, waves, BARR_OFF_FLOOR_2, func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void: root["two_front"] = true), 30.0)


func _start(config: GameConfig, args: Array = []) -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, config, GameFixture.DEFAULT_SEED, PackedStringArray(args))
	await get_tree().process_frame


func _gcam() -> BoardCamera:
	return _game.board.camera


func _gmap() -> MapDef:
	return _game.snapshot.map


## Lights the lamp and steps into the night.
func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.advance(DT)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.WAVE)


## Ends the night (debug) and advances until the frame that brings the dawn (inclusive).
func _to_dawn() -> void:
	assert_int(_game.sim.debug_end_night()).is_equal(SimCommand.CommandResult.OK)
	for i in MAX_STEPS:
		_game.advance(DT)
		if _game.snapshot.phase != SimEnums.Phase.WAVE:
			break
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.BUILD)


func _frames(n: int) -> void:
	for i in n:
		_game.advance(DT)


## The zoom-1 target and distance of `side`'s fit at the game camera's current V, from a
## camera of its own over the same map and projection settings.
func _want_fit(side: int) -> Array:
	var cam := BoardCamera.new(_view(_gmap()))
	var p := _gcam().view.proj
	cam.view.proj.tilt_deg = p.tilt_deg
	cam.view.proj.fov_deg = p.fov_deg
	cam.visible_rect = _gcam().visible_rect
	cam.fit_rect = FrontView.fit_rect(_gmap(), side)
	cam.fit()
	return [cam.view.proj.target, cam.view.proj.distance]


# --- B1: fit rect per side ---------------------------------------------------------------------

func test_fit_rect_holds_its_side_and_the_spine_and_no_cell_of_the_other_side() -> void:
	for m: MapDef in [_two_map(), _gen_map()]:
		var b := m.grid.bounds()
		for side in [-1, 1]:
			var r := FrontView.fit_rect(m, side)
			var what := "%dx%d side %d rect %s" % [m.width, m.height, side, r]
			assert_bool(r.has_area()).override_failure_message(what).is_true()
			# y: the full map depth
			assert_float(r.position.y).override_failure_message(what) \
				.is_equal_approx(b.position.y, EPS)
			assert_float(r.size.y).override_failure_message(what).is_equal_approx(b.size.y, EPS)
			# x: the union of this side's and the spine's polygons, tight
			var lo := INF
			var hi := -INF
			for c in m.grid.cells():
				var s := m.side_of(c)
				if s != side and s != 0:
					continue
				var xr := _x_range(m, c)
				lo = minf(lo, xr.x)
				hi = maxf(hi, xr.y)
				assert_bool(xr.x >= r.position.x - EPS and xr.y <= r.end.x + EPS) \
					.override_failure_message("%s: cell %s (side %d) x %s outside" % [what, c,
					s, xr]).is_true()
			# LT-240: the land side also takes in the town west of column 0 (0 on a map without it)
			var town := InnsmouthStrip.view_extent(m) if side == -1 else 0.0
			assert_float(r.position.x).override_failure_message(what) \
				.is_equal_approx(lo - town, EPS)
			assert_float(r.end.x).override_failure_message(what).is_equal_approx(hi, EPS)
			# L (on the spine) is in the fit
			var lx := _x_range(m, m.lighthouse)
			assert_bool(lx.x >= r.position.x - EPS and lx.y <= r.end.x + EPS) \
				.override_failure_message("%s: L %s x %s outside" % [what, m.lighthouse, lx]) \
				.is_true()
			# no cell centre of the other side strictly inside
			for c in m.grid.cells():
				if m.side_of(c) != -side:
					continue
				var cx := m.grid.centre(c).x
				assert_bool(cx > r.position.x + EPS and cx < r.end.x - EPS) \
					.override_failure_message("%s: other-side cell %s centre x %s inside" % [
					what, c, cx]).is_false()


func test_fit_rect_is_empty_for_side_zero_and_on_a_one_front_map() -> void:
	var two := _two_map()
	assert_that(FrontView.fit_rect(two, 0)).is_equal(Rect2())
	var one := _one_map()
	for side in [-1, 0, 1]:
		assert_that(FrontView.fit_rect(one, side)).is_equal(Rect2())


# --- B2: active side -------------------------------------------------------------------------

func _snap(m: MapDef, phase: SimEnums.Phase, wave_index: int, total: int) -> SimSnapshot:
	var s := SimSnapshot.new()
	s.map = m
	s.phase = phase
	s.wave_index = wave_index
	s.waves_total = total
	return s


func test_active_side_is_the_next_waves_by_day_and_the_running_ones_at_night() -> void:
	var cfg := _cfg(["land", "sea", "sea", "land"])
	var m := cfg.map
	var w := cfg.waves
	const BUILD := SimEnums.Phase.BUILD
	const WAVE := SimEnums.Phase.WAVE
	# [phase, wave_index, side]: day = wave wave_index + 1, night = wave wave_index
	for row: Array in [[BUILD, 0, -1], [WAVE, 1, -1], [BUILD, 1, 1], [WAVE, 2, 1],
			[BUILD, 2, 1], [WAVE, 3, 1], [BUILD, 3, -1], [WAVE, 4, -1],
			[SimEnums.Phase.DONE, 4, -1]]:
		var s := _snap(m, row[0], row[1], 4)
		assert_int(FrontView.active_side(s, w)).override_failure_message(
			"phase %d wave_index %d" % [row[0], row[1]]).is_equal(row[2])
	# one-front map: 0 whatever the phase
	for row: Array in [[BUILD, 0], [WAVE, 1], [BUILD, 1]]:
		assert_int(FrontView.active_side(_snap(_one_map(), row[0], row[1], 4), w)).is_equal(0)


# --- B3, B4, B5: zoom 1 on a side and the overview ----------------------------------------------

func test_zoom_one_fits_the_active_side_and_leaves_the_other_sides_edge_outside_v() -> void:
	var m := _gen_map()
	var b := m.grid.bounds()
	for side in [-1, 1]:
		var cam := _cam(m, side)
		assert_float(cam.zoom).is_equal(1.0)
		_assert_inside(cam, FrontView.fit_rect(m, side), "side %d fit rect" % side)
		var far_x := b.end.x if side == -1 else b.position.x
		var far := cam.view.cell_to_screen(Vector2(far_x, b.get_center().y))
		assert_bool(cam.visible_rect.has_point(far)).override_failure_message(
			"side %d: the other side's far edge at %s is inside V %s" % [side, far,
			cam.visible_rect]).is_false()


func test_zoom_min_is_the_side_fit_over_the_whole_fit() -> void:
	var m := _gen_map()
	var d_whole := _cam(m, 0).d_fit
	for side in [-1, 1]:
		var cam := _cam(m, side)
		assert_float(cam.zoom_min).override_failure_message("side %d" % side) \
			.is_equal_approx(cam.d_fit / d_whole, EPS)
		assert_float(cam.zoom_min).is_less(1.0)


func test_one_front_zoom_min_is_one_and_a_notch_out_is_a_no_op() -> void:
	var cam := _cam(_one_map(), 0)
	assert_float(cam.zoom_min).is_equal(1.0)
	var t := cam.view.proj.target
	var d := cam.view.proj.distance
	for ease in [true, false]:
		cam.zoom_by(0.8, cam.visible_rect.get_center(), ease)
		assert_float(cam.zoom).is_equal(1.0)
		assert_bool(cam.easing()).is_false()
		assert_that(cam.view.proj.target).is_equal(t)
		assert_float(cam.view.proj.distance).is_equal(d)


func test_a_notch_out_snaps_to_the_overview_and_a_notch_in_snaps_back() -> void:
	var m := _gen_map()
	var cam := _cam(m, -1)
	var at := cam.visible_rect.get_center()
	cam.zoom_by(0.9, at)
	assert_float(cam.zoom).is_equal(cam.zoom_min)
	_settle(cam)
	_assert_inside(cam, m.grid.bounds(), "overview: the whole map")
	cam.zoom_by(1.1, at)
	assert_float(cam.zoom).is_equal(1.0)
	_settle(cam)
	assert_float(cam.view.proj.distance).is_equal_approx(cam.d_fit, EPS)


func test_a_pinch_zooms_out_continuously_down_to_zoom_min() -> void:
	var cam := _cam(_gen_map(), -1)
	var at := cam.visible_rect.get_center()
	assert_float(cam.zoom_min).is_less(0.9)
	cam.zoom_by(0.95, at, false)
	assert_float(cam.zoom).is_equal_approx(0.95, EPS)
	cam.zoom_by(0.1, at, false)
	assert_float(cam.zoom).is_equal(cam.zoom_min)


# --- B8, B8b: a V change ------------------------------------------------------------------------

func test_a_panel_on_a_fitted_camera_recentres_the_side_in_the_new_v() -> void:
	var m := _gen_map()
	for side in [-1, 1]:
		var cam := _cam(m, side, _night_v())
		cam.set_visible_rect(_day_v())
		_settle(cam)
		var want := _cam(m, side, _day_v())
		_assert_vec(cam.view.proj.target, want.view.proj.target, "side %d target" % side)
		assert_float(cam.view.proj.distance).is_equal_approx(want.view.proj.distance, EPS)


func test_a_panel_after_a_user_pan_keeps_the_pan() -> void:
	var m := _gen_map()
	var cam := _cam(m, -1, _night_v())
	for i in 3:
		cam.pan_by(Vector2(-150, 0))  # look east, over the spine
	var panned := cam.view.proj.target
	assert_float(panned.x - _cam(m, -1, _night_v()).view.proj.target.x).is_greater(1.0)
	cam.set_visible_rect(_day_v())
	_settle(cam)
	var fit_x := _cam(m, -1, _day_v()).view.proj.target.x
	assert_float(cam.view.proj.target.x - fit_x).override_failure_message(
		"panned %s, now %s, fit x %s" % [panned, cam.view.proj.target, fit_x]).is_greater(1.0)


func test_the_overview_stays_the_overview_across_a_v_change() -> void:
	var m := _gen_map()
	for vs: Array in [[_night_v(), _day_v()], [_day_v(), _night_v()]]:
		var cam := _cam(m, -1, vs[0])
		cam.zoom_by(0.9, cam.visible_rect.get_center())
		_settle(cam)
		var want_min := _cam(m, -1, vs[1]).zoom_min
		cam.set_visible_rect(vs[1])
		assert_float(cam.zoom).override_failure_message("V %s -> %s: zoom_min %s" % [vs[0],
			vs[1], want_min]).is_equal_approx(want_min, EPS)
		_settle(cam)
		_assert_inside(cam, m.grid.bounds(), "V %s -> %s overview" % [vs[0], vs[1]])


# --- B6, B7: the dawn (Game) -------------------------------------------------------------------

func test_dawn_with_a_side_change_eases_to_the_new_side_over_dawn_ease_seconds() -> void:
	await _start(_cfg(["land", "sea"]))
	assert_that(_gcam().fit_rect).is_equal(FrontView.fit_rect(_gmap(), -1))
	assert_bool(_gcam().easing()).is_false()
	_night()
	_frames(SETTLE)
	_to_dawn()  # the dawn frame: follow, then one tick of DT
	assert_that(_gcam().fit_rect).is_equal(FrontView.fit_rect(_gmap(), 1))
	assert_float(_gcam().zoom).is_equal(1.0)
	assert_bool(_gcam().easing()).is_true()
	var want := _want_fit(1)
	_frames(5)  # 0.30 s after the dawn: past a 0.25 s ease, inside 0.8 s
	assert_bool(_gcam().easing()).override_failure_message("0.30 s: the ease is over") \
		.is_true()
	assert_float(_gcam().view.proj.target.distance_to(want[0])).is_greater(0.1)
	_frames(12)  # 0.90 s
	assert_bool(_gcam().easing()).override_failure_message("0.90 s: still easing").is_false()
	_assert_vec(_gcam().view.proj.target, want[0], "sea fit target", 1e-3)
	assert_float(_gcam().view.proj.distance).is_equal_approx(want[1], 1e-3)
	# (the side rect inside V is B3, on the generated map: on TWO the y clamp of the whole
	# 9 x 5 map moves the target, so it is not asserted here)


func test_dawn_on_the_same_side_keeps_the_players_zoom_and_pan() -> void:
	await _start(_cfg(["land", "land"]))
	var land := FrontView.fit_rect(_gmap(), -1)
	_gcam().zoom_by(1.5, _gcam().visible_rect.get_center(), false)
	_gcam().pan_by(Vector2(-40, 0))
	_night()
	_frames(SETTLE)
	_to_dawn()
	_frames(SETTLE)
	assert_that(_gcam().fit_rect).is_equal(land)
	assert_float(_gcam().zoom).override_failure_message("same side: zoom reset").is_equal(1.5)


# --- B9: the HUD front button ------------------------------------------------------------------

func test_front_text_per_side() -> void:
	assert_str(Hud.front_text(-1)).is_equal("Land")
	assert_str(Hud.front_text(1)).is_equal("Sea")
	assert_str(Hud.front_text(0)).is_equal("")


func test_front_button_is_hidden_on_a_one_front_map() -> void:
	var r := load_edited(one_front_in)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	await _start(r.config)
	assert_int(_game.ui_context.front_side()).is_equal(0)
	assert_bool(_game.hud.front_button.visible).is_false()
	_night()
	assert_bool(_game.hud.front_button.visible).is_false()


func test_front_button_follows_the_active_side_and_flips_at_dawn() -> void:
	await _start(_cfg(["land", "sea"]))
	var b := _game.hud.front_button
	assert_int(_game.ui_context.front_side()).is_equal(-1)
	assert_bool(b.visible).is_true()
	assert_str(b.text).is_equal("Land")
	_night()  # wave 1 (land) runs
	assert_str(b.text).is_equal("Land")
	_to_dawn()  # the day before wave 2 (sea)
	assert_int(_game.ui_context.front_side()).is_equal(1)
	assert_bool(b.visible).is_true()
	assert_str(b.text).is_equal("Sea")


func test_front_button_press_eases_back_to_the_side_at_zoom_one() -> void:
	await _start(_cfg(["land", "land"]))
	_gcam().zoom_by(1.5, _gcam().visible_rect.get_center(), false)
	for i in 3:
		_gcam().pan_by(Vector2(-150, 0))
	_frames(2)
	_game.hud.front_button.pressed.emit()
	_frames(SETTLE)
	assert_float(_gcam().zoom).is_equal(1.0)
	var want := _want_fit(-1)
	_assert_vec(_gcam().view.proj.target, want[0], "land fit target after the press", 1e-3)
	assert_float(_gcam().view.proj.distance).is_equal_approx(want[1], 1e-3)


# --- B10, B11, B12: per-side looks ---------------------------------------------------------------

const OFF := Vector2(0.11, 0.07)  ## off the centre, off any shared triangle diagonal


func _layer_of(m: MapDef) -> Board.MapLayer:
	var layer: Board.MapLayer = auto_free(Board.MapLayer.new())
	add_child(layer)
	layer.set_map(m)
	return layer


## The fill colour drawn under `cell` (its first triangle).
func _fill_at(layer: Board.MapLayer, m: MapDef, cell: Vector2i) -> Color:
	var p := layer.view.ground(m.grid.centre(cell) + OFF)
	var t := layer.tris
	for i in range(0, t.verts.size(), 3):
		if Geometry2D.point_is_inside_triangle(p, t.verts[i], t.verts[i + 1], t.verts[i + 2]):
			return t.colors[i]
	return Color(0, 0, 0, 0)


## §4: the base colour of kind `k` on side `side` of a v2 map.
func _spec_colour(k: int, side: int) -> Color:
	match k:
		MapDef.Kind.BUILDABLE:
			return BoardPalette.COLOR_ISLAND_SEA if side == 1 else Board.COLOR_BUILDABLE
		MapDef.Kind.PATH:
			return BoardPalette.COLOR_CHANNEL_LAND if side == -1 else BoardPalette.COLOR_CHANNEL
		MapDef.Kind.ROCK:
			return BoardPalette.COLOR_ROCK
	return BoardPalette.COLOR_WATER


func _want(layer: Board.MapLayer, c: Vector2i, base: Color) -> Color:
	return layer.view.look.tint(c, base) if layer.view.look != null else base


func _assert_fill(layer: Board.MapLayer, m: MapDef, c: Vector2i, base: Color) -> void:
	var got := _fill_at(layer, m, c)
	var want := _want(layer, c, base)
	assert_that(got).override_failure_message("cell %s kind %d side %d: %s, want %s" % [c,
		m.kind_at(c), m.side_of(c), got, want]).is_equal(want)


func test_two_front_tiles_take_their_sides_look() -> void:
	var m := _two_map()
	var layer := _layer_of(m)
	var seen := {}
	for c in m.grid.cells():
		var k := m.kind_at(c)
		var s := m.side_of(c)
		_assert_fill(layer, m, c, _spec_colour(k, s))
		seen[[k, s]] = true
	for key: Array in [[MapDef.Kind.PATH, -1], [MapDef.Kind.PATH, 1],
			[MapDef.Kind.BUILDABLE, -1], [MapDef.Kind.BUILDABLE, 1]]:
		assert_bool(seen.has(key)).override_failure_message("fixture lacks %s" % [key]) \
			.is_true()
	# the four per-side colours differ from each other's counterpart
	assert_that(BoardPalette.COLOR_CHANNEL_LAND).is_not_equal(BoardPalette.COLOR_CHANNEL)
	assert_that(BoardPalette.COLOR_ISLAND_SEA).is_not_equal(Board.COLOR_BUILDABLE)


func test_the_spine_and_l_keep_todays_colours() -> void:
	var m := _two_map()
	var layer := _layer_of(m)
	assert_int(m.side_of(m.lighthouse)).is_equal(0)
	assert_int(m.kind_at(m.lighthouse)).is_equal(MapDef.Kind.PATH)
	_assert_fill(layer, m, m.lighthouse, BoardPalette.COLOR_CHANNEL)
	var spine := 0
	for c in m.grid.cells():
		if m.side_of(c) != 0:
			continue
		spine += 1
		var base := BoardPalette.COLOR_ROCK if m.kind_at(c) == MapDef.Kind.ROCK \
			else BoardPalette.COLOR_CHANNEL
		_assert_fill(layer, m, c, base)
	assert_int(spine).is_equal(m.height)


func test_one_front_v2_tiles_are_unchanged() -> void:
	var m := _one_map()
	var layer := _layer_of(m)
	for c in m.grid.cells():
		assert_int(m.side_of(c)).is_equal(0)
		_assert_fill(layer, m, c, _spec_colour(m.kind_at(c), 0))


func test_q6_sea_islands_look_and_stand_alike_whatever_their_distance_to_the_edge() -> void:
	var m := _gen_map()
	var layer := _layer_of(m)
	var east: Array[Vector2i] = []
	var west := BoardView.OFF_BOARD
	var xs := {}
	for c in m.grid.cells():
		if m.kind_at(c) != MapDef.Kind.BUILDABLE:
			continue
		if m.side_of(c) == 1:
			east.append(c)
			xs[m.grid.text_of(c).x] = true
		elif m.side_of(c) == -1 and west == BoardView.OFF_BOARD:
			west = c
	assert_int(xs.size()).override_failure_message("sea islands at %s" % [xs.keys()]) \
		.is_greater_equal(2)
	assert_that(west).is_not_equal(BoardView.OFF_BOARD)
	var view := _view(m)
	var h := view.cell_h(west)
	for c in east:
		_assert_fill(layer, m, c, BoardPalette.COLOR_ISLAND_SEA)
		assert_float(view.cell_h(c)).override_failure_message("height of %s" % c) \
			.is_equal(h)
	assert_float(h).is_greater(0.0)


# --- B13-B16: the rift layer ---------------------------------------------------------------------

## Records the anchors of the badges (cell_centre) and the crack points (ground) the layer
## asks for; returns plain screen points (no projection).
class SpyView:
	extends BoardView
	var centres: Array[Vector2i] = []
	var grounds: Array[Vector2] = []

	func cell_centre(cell: Vector2i) -> Vector2:
		centres.append(cell)
		return Vector2(cell) * 20.0 + Vector2(40, 40)

	func ground(p_cells: Vector2) -> Vector2:
		grounds.append(p_cells)
		return p_cells * 20.0

	func clear() -> void:
		centres.clear()
		grounds.clear()


## The ground half's canvas: draws `src.draw_ground(self)` in a real draw.
class GroundSpy:
	extends Node2D
	var src: BoardLayer

	func _draw() -> void:
		src.draw_ground(self)


## A RiftLayer of its own (and its ground canvas) in the tree, over an unparented Game on TWO.
func _rift_setup() -> void:
	_game = GameFixture.make_game(null, _cfg(["land", "sea"]), SEED, PackedStringArray())
	_board = Board.new()
	_board.game = _game
	_spy = SpyView.new()
	_spy.grid = _gmap().grid
	_spy.map = _gmap()
	_layer = RiftLayer.new()
	_layer.board = _board
	_layer.view = _spy
	_ground = GroundSpy.new()
	_ground.src = _layer
	add_child(_layer)
	add_child(_ground)


## Pokes the snapshot's rift fields (the sim's are left alone; no refresh follows).
func _rows(rows: Array, phase := SimEnums.RiftPhase.PLANNED, progress := 0.0) -> void:
	var typed: Array[Dictionary] = []
	for r: Dictionary in rows:
		typed.append(r)
	_game.snapshot.rifts = typed
	_game.snapshot.rift_phase = phase
	_game.snapshot.rift_progress = progress


## One real draw of both halves; returns the spy with what they asked for.
func _draw_now() -> SpyView:
	_spy.clear()
	_layer.queue_redraw()
	_ground.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	return _spy


func _ev(type: SimEvent.Type, data := {}) -> SimEvent:
	return SimEvent.new(type, 0, 0, data)


## Two west channel cells of TWO (row 1, text x 1 and 3).
func _sites() -> Array[Vector2i]:
	var m := _gmap()
	return [m.grid.cell_of_text(1, 1), m.grid.cell_of_text(3, 1)]


func test_badge_is_the_sum_of_the_row_counts_as_the_snapshot_gives_them() -> void:
	var c := Vector2i(1, 1)
	assert_str(RiftLayer.badge_text({"cell": c, "counts": {"hybrid": 3, "cultist": 2},
		"lit": false})).is_equal("5")
	# a lit row's counts are already halved by the sim: drawn as given
	assert_str(RiftLayer.badge_text({"cell": c, "counts": {"hybrid": 2, "cultist": 1,
		"shoggoth": 1}, "lit": true})).is_equal("4")
	assert_str(RiftLayer.badge_text({"route": "land_1", "counts": {"hybrid": 7},
		"lit": false})).is_equal("7")
	assert_str(RiftLayer.badge_text({"cell": c, "counts": {}, "lit": false})).is_equal("0")


func test_site_rows_anchor_on_their_cell_and_draw_a_crack_lit_ones_half_long() -> void:
	_rift_setup()
	var sites := _sites()
	_rows([{"cell": sites[0], "counts": {"hybrid": 4}, "lit": false},
		{"cell": sites[1], "counts": {"hybrid": 2}, "lit": true}])
	var d: SpyView = await _draw_now()
	assert_array(d.centres).is_equal(sites)
	assert_int(d.grounds.size()).is_equal(2 * RiftLayer.CRACK_POINTS)
	for i in 2:
		var pts := d.grounds.slice(i * RiftLayer.CRACK_POINTS, (i + 1) * RiftLayer.CRACK_POINTS)
		var centre := _gmap().grid.centre(sites[i])
		for p: Vector2 in pts:
			assert_float(p.distance_to(centre)).override_failure_message(
				"crack %d point %s, cell centre %s" % [i, p, centre]).is_less(0.5)
		var length: float = (pts[0] as Vector2).distance_to(pts[pts.size() - 1])
		var want := RiftLayer.CRACK_CELLS * (0.5 if i == 1 else 1.0)
		assert_float(length).override_failure_message("crack %d length" % i) \
			.is_equal_approx(want, EPS)
	# the crack's shape is hashed from the cell: the same on the next draw
	var first := d.grounds.duplicate()
	d = await _draw_now()
	assert_array(d.grounds).is_equal(first)
	# frames: an unlit site's, a lit site's (one row per draw: the box keeps the last colour)
	_rows([{"cell": sites[0], "counts": {"hybrid": 4}, "lit": false}])
	await _draw_now()
	assert_that(_layer._badge_box.border_color).is_equal(RiftLayer.COLOR_BADGE_FRAME)
	_rows([{"cell": sites[1], "counts": {"hybrid": 2}, "lit": true}])
	await _draw_now()
	assert_that(_layer._badge_box.border_color).is_equal(RiftLayer.COLOR_CRACK_LIT)


func test_zero_site_row_sits_on_its_routes_entry_with_no_crack_and_a_grey_frame() -> void:
	_rift_setup()
	var m := _gmap()
	var i := 2  # not the first route: the entry is found by the route's index
	var route := m.route_ids[i]
	var row := {"route": route, "counts": {"hybrid": 3}, "lit": true}
	assert_that(RiftLayer.anchor_cell(m, row)).is_equal(m.entries[i])
	_rows([row])
	var d: SpyView = await _draw_now()
	assert_array(d.centres).is_equal([m.entries[i]])
	assert_array(d.grounds).is_empty()
	assert_that(_layer._badge_box.border_color).is_equal(RiftLayer.COLOR_BADGE_EDGE)


func test_a_row_of_an_unknown_route_is_skipped() -> void:
	_rift_setup()
	var m := _gmap()
	var bad := {"route": "no_such_route", "counts": {"hybrid": 1}, "lit": false}
	assert_that(RiftLayer.anchor_cell(m, bad)).is_equal(BoardView.OFF_BOARD)
	var site := _sites()[0]
	_rows([bad, {"cell": site, "counts": {"hybrid": 1}, "lit": false}])
	var d: SpyView = await _draw_now()
	assert_array(d.centres).is_equal([site])
	assert_int(d.grounds.size()).is_equal(RiftLayer.CRACK_POINTS)


func test_a_cut_close_fades_the_held_rows_and_a_plain_close_drops_them() -> void:
	_rift_setup()
	var site := _sites()[0]
	var rows := [{"cell": site, "counts": {"hybrid": 2}, "lit": false}]
	# cut: the dawn cleared the snapshot before the event reached the view
	_rows(rows, SimEnums.RiftPhase.OPEN, 0.5)
	_layer.tick(0.016)
	_rows([], SimEnums.RiftPhase.NONE)
	_layer.on_event(_ev(SimEvent.Type.RIFT_CLOSED, {"cut": true}))
	assert_int(_layer.rows_shown().size()).is_equal(1)
	assert_that(_layer.rows_shown()[0]["cell"]).is_equal(site)
	var d: SpyView = await _draw_now()
	assert_array(d.centres).is_equal([site])
	assert_float(_layer._badge_box.bg_color.a).is_equal_approx(RiftLayer.COLOR_BADGE_BG.a, EPS)
	_layer.tick(RiftLayer.CUT_FADE_S * 0.5)
	assert_int(_layer.rows_shown().size()).is_equal(1)
	await _draw_now()
	assert_float(_layer._badge_box.bg_color.a).is_equal_approx(
		RiftLayer.COLOR_BADGE_BG.a * 0.5, EPS)
	_layer.tick(RiftLayer.CUT_FADE_S)
	assert_array(_layer.rows_shown()).is_empty()
	d = await _draw_now()
	assert_array(d.centres).is_empty()
	# not cut: gone at once
	_rows(rows, SimEnums.RiftPhase.OPEN, 1.0)
	_layer.tick(0.016)
	_rows([], SimEnums.RiftPhase.NONE)
	_layer.on_event(_ev(SimEvent.Type.RIFT_CLOSED, {"cut": false}))
	assert_array(_layer.rows_shown()).is_empty()


func test_rift_planned_clears_a_running_fade() -> void:
	_rift_setup()
	_rows([{"cell": _sites()[0], "counts": {"hybrid": 2}, "lit": false}],
		SimEnums.RiftPhase.OPEN, 0.5)
	_layer.tick(0.016)
	_rows([], SimEnums.RiftPhase.NONE)
	_layer.on_event(_ev(SimEvent.Type.RIFT_CLOSED, {"cut": true}))
	assert_int(_layer.rows_shown().size()).is_equal(1)
	_layer.on_event(_ev(SimEvent.Type.RIFT_PLANNED, {}))
	assert_array(_layer.rows_shown()).is_empty()


func test_crack_width_by_phase_and_progress() -> void:
	const P := SimEnums.RiftPhase
	for ph in [P.PLANNED, P.FROZEN]:
		for prog in [0.0, 0.5, 1.0]:
			assert_float(RiftLayer.crack_width(false, ph, prog)).is_equal(RiftLayer.CRACK_W)
			assert_float(RiftLayer.crack_width(true, ph, prog)).is_equal(RiftLayer.CRACK_W_LIT)
	assert_float(RiftLayer.CRACK_W).is_equal(3.0)
	assert_float(RiftLayer.CRACK_W_LIT).is_equal(2.0)
	# OPEN: rises with progress to full at OPEN_FULL_AT (0.25), then holds
	assert_float(RiftLayer.OPEN_FULL_AT).is_equal(0.25)
	var prev := -1.0
	for prog in [0.0, 0.05, 0.1, 0.15, 0.2, 0.25]:
		var w := RiftLayer.crack_width(false, P.OPEN, prog)
		assert_float(w).override_failure_message("progress %s" % prog).is_greater(prev)
		prev = w
	assert_float(prev).is_equal(RiftLayer.SLIVER_W)
	for prog in [0.4, 0.7, 1.0]:
		assert_float(RiftLayer.crack_width(false, P.OPEN, prog)).is_equal(RiftLayer.SLIVER_W)
	# lit: half the unlit width, never under the lit line
	for prog in [0.0, 0.1, 0.25, 1.0]:
		var unlit := RiftLayer.crack_width(false, P.OPEN, prog)
		assert_float(RiftLayer.crack_width(true, P.OPEN, prog)).override_failure_message(
			"lit at %s" % prog).is_equal_approx(maxf(RiftLayer.CRACK_W_LIT, unlit * 0.5), EPS)
	# no rift: nothing
	assert_float(RiftLayer.crack_width(false, P.NONE, 0.5)).is_equal(0.0)


func test_rift_opened_starts_the_pulse() -> void:
	_rift_setup()
	_rows([{"cell": _sites()[0], "counts": {"hybrid": 2}, "lit": false}],
		SimEnums.RiftPhase.OPEN, 0.0)
	await _draw_now()
	var plain := _layer._badge_box.bg_color
	assert_float(plain.r).is_equal_approx(RiftLayer.COLOR_BADGE_BG.r, EPS)
	_layer.on_event(_ev(SimEvent.Type.RIFT_OPENED, {}))
	await _draw_now()
	assert_float(_layer._badge_box.bg_color.r).is_greater(plain.r + 0.05)
	_layer.tick(RiftLayer.OPEN_PULSE_S)
	await _draw_now()
	assert_float(_layer._badge_box.bg_color.r).is_equal_approx(plain.r, EPS)
