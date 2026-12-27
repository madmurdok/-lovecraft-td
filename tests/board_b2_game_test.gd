class_name BoardB2GameTest
extends GdUnitTestSuite
## LT-128 (docs/design/LT-128-b2-view.md) b2 through a running Game (headless; LT-203: the
## only view, no flag):
## the shipped camera (BoardProjection.DEFAULT_TILT / DEFAULT_FOV) reaches Board3D's Camera3D,
## §7 the live SubViewport px never exceed the flat board's, §5 / I2 the three-step pick
## (enemy body round EntityLayer.body_anchor, tower letter plate, ray-plane ground cell),
## §3.2 FigureLight's beam term is the beam texture's value (one formula), S11 F2 the HP bar
## is a local offset under the figure transform, S11 F3 the shader warm-up also runs on the
## ground layer under b2. No pixels: geometry, picks and draw routing only.

var _vp: SubViewport
var _game: Game
var _config: GameConfig


## LT-236: the v2 board (maps/two_front_s1) the shipped game ran on before spit_01: these
## cases pin v2 b2 geometry (raised tops at TerraceBuilder.H, fixed cells), not the shipped map.
func before_test() -> void:
	var r := GameFixture.v2_board_config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start_game(args: Array = [], size := GameFixture.DEFAULT_SIZE,
		override_2d := Vector2i.ZERO) -> void:
	_vp = GameFixture.make_viewport(self, size, override_2d)
	_game = GameFixture.make_game(_vp, _config, 7, PackedStringArray(args))
	await get_tree().process_frame


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		_vp.push_input(ev)
	await get_tree().process_frame


func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.sim.step()
	_game.advance(0.0)


# --- §2 / §15 / S11 F6: which view runs, with which camera ---------------------------------

func test_the_default_camera_is_the_owner_pick_from_the_lt164_sweep() -> void:
	# LT-164 owner decision "35°/20°": the only pair besides 30° that keeps every far-row cell
	# >= 20 px on the square harbour and the hex map with the terrace (docs/design/LT-164-tilt-sweep.md).
	assert_float(BoardProjection.DEFAULT_TILT).is_equal(35.0)
	assert_float(BoardProjection.DEFAULT_FOV).is_equal(20.0)


func test_a_b2_game_runs_the_default_camera_and_board3d_copies_it() -> void:
	await _start_game()
	var proj := _game.board.view.proj
	assert_object(proj).is_not_null()
	assert_float(proj.tilt_deg).is_equal(BoardProjection.DEFAULT_TILT)
	assert_float(proj.fov_deg).is_equal(BoardProjection.DEFAULT_FOV)
	var cam := _game.board_3d.camera
	assert_float(cam.fov).is_equal_approx(BoardProjection.DEFAULT_FOV, 1e-4)
	assert_int(cam.keep_aspect).is_equal(Camera3D.KEEP_HEIGHT)
	var xf := proj.camera_transform()
	assert_float(cam.transform.origin.distance_to(xf.origin)).is_less(1e-4)
	assert_float((cam.transform.basis.z - xf.basis.z).length()).is_less(1e-4)
	assert_bool(_game.board.ground_root.get_parent() == _game.board_3d.viewport).is_true()


func test_tilt_and_fov_args_override_the_default_camera() -> void:
	# LT-167: --tilt/--fov (debug build) reach the projection and, through Board3D, the Camera3D.
	await _start_game(["--tilt=50", "--fov=40"])
	var proj := _game.board.view.proj
	assert_float(proj.tilt_deg).is_equal(50.0)
	assert_float(proj.fov_deg).is_equal(40.0)
	assert_float(_game.board_3d.camera.fov).is_equal_approx(40.0, 1e-4)
	var xf := proj.camera_transform()
	assert_float(_game.board_3d.camera.transform.origin.distance_to(xf.origin)).is_less(1e-4)


func test_a_desktop_game_is_b2_without_args_and_with_a_stray_view_flag() -> void:
	# LT-203: b2 is the only view; `--view=flat` is ignored like any unknown arg (debug build).
	for args: Array in [[], ["--view=flat"]]:
		await _start_game(args)
		assert_object(_game.board_3d).override_failure_message("args %s" % [args]).is_not_null()
		assert_bool(_game.board.ground_root.get_parent() == _game.board_3d.viewport) \
			.override_failure_message("args %s" % [args]).is_true()
		_vp.queue_free()
		await get_tree().process_frame


# --- §7 the live SubViewport ------------------------------------------------------------------

func test_the_live_board_subviewport_has_no_more_px_than_the_flat_board() -> void:
	for sizes: Array in [[GameFixture.DEFAULT_SIZE, Vector2i.ZERO],
			[Vector2i(1600, 900), GameFixture.DEFAULT_SIZE]]:
		await _start_game([], sizes[0], sizes[1])
		var b3 := _game.board_3d
		var st := b3.root_stretch()
		var view := _game.board.view
		# LT-244 §6: the board's ground is the map plus its town (view.ground_bounds)
		var m := view.ground_bounds().size
		var flat := view.cells_to_px(m.x) * view.cells_to_px(m.y) * st * st
		var size := b3.viewport.size
		# LT-198 P4: logical_px rounds the logical size (map + margin) up to whole px, less
		# than one px per side; the policy's scale is for the unrounded size, so the flat
		# bound grows by that rounding's area ratio (0.01% on the 57x18 map at 1600x900).
		var l := m + Vector2.ONE * 2.0 * Board3D.SUB_MARGIN
		var exact := Vector2(view.cells_to_px(l.x), view.cells_to_px(l.y))
		var logical := Vector2(b3.logical_px(view.ground_bounds()))
		assert_float(logical.x - exact.x).is_between(0.0, 0.999)
		assert_float(logical.y - exact.y).is_between(0.0, 0.999)
		var bound := flat * (logical.x * logical.y) / (exact.x * exact.y)
		print("LT198 P4: window %s stretch %s logical %s exact %s SubViewport %s px %s flat %s bound %s"
			% [sizes[0], st, logical, exact, size, (size.x - 0.5) * (size.y - 0.5), flat, bound])
		# each side is rounded to whole px: at most half a px above the policy's size
		assert_float((size.x - 0.5) * (size.y - 0.5)).override_failure_message(
			"window %s stretch %s: SubViewport %s vs bound %s px (flat %s)" % [sizes[0], st,
			size, bound, flat]).is_less_equal(bound)
		assert_vector(b3.viewport.size_2d_override).is_equal(b3.logical_px(view.ground_bounds()))
		_vp.free()


# --- §5 / I2 picking ------------------------------------------------------------------------

## An EntityLayer whose body anchor is moved by `shift` (board px): the pick must follow it.
class ShiftedBody extends EntityLayer:
	var shift := Vector2.ZERO

	func body_anchor(p: Vector2) -> Vector2:
		return super(p) + shift


func _enemy_at(at: Vector2) -> int:
	var id := _game.sim.spawn_enemy("cultist")
	GameFixture.sync(_game)
	_game.board.last_pos.clear()
	_game.board.last_pos[id] = at
	return id


## The centre of the first buildable (raised, LT-163) cell of the running map, in cells.
func _land_point() -> Vector2:
	var m := _game.sim.state.map
	for y in m.height:
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				return m.grid.centre(Vector2i(x, y))
	return Vector2(-1, -1)


func test_the_enemy_pick_follows_the_drawn_body_anchor() -> void:
	await _start_game()
	_night()
	var board := _game.board
	var view := board.view
	var at := _land_point()
	assert_float(view.surface_h(at)).is_equal(TerraceBuilder.H)  # a raised top: the lift is real
	var id := _enemy_at(at)
	var o := view.origin()
	var reach := maxf(view.cells_to_px(Board.PICK_RADIUS) * view.figure_scale(at),
		Board.PICK_FLOOR_PX)
	var lifted := board.entity_layer.body_anchor(at)
	assert_float(lifted.distance_to(view.project(at))).is_greater(1.0)  # off the y = 0 point
	assert_vector(lifted).is_equal(view.on_surface(at))
	# Near the far edge of the reach round the lifted anchor: inside it, but beyond the reach
	# of the y = 0 point (a flat anchor would miss).
	var up := Vector2(0, -0.9 * reach)
	assert_int(board.enemy_at_screen(o + lifted)).is_equal(id)
	assert_int(board.enemy_at_screen(o + lifted + up)).is_equal(id)
	assert_int(board.enemy_at_screen(o + view.project(at) - up)).is_equal(0)
	var real := board.entity_layer
	var spy := ShiftedBody.new()
	spy.board = board
	spy.view = view
	var shift := Vector2(0, -view.cells_to_px(2.0))  # well past any pick reach
	spy.shift = shift
	board.entity_layer = spy
	var on_spy := board.enemy_at_screen(o + lifted + shift)
	var on_old := board.enemy_at_screen(o + lifted)
	var shot_end := board.fx_layer._body_end(at)
	board.entity_layer = real
	spy.free()
	assert_int(on_spy).is_equal(id)
	assert_int(on_old).is_equal(0)
	assert_vector(shot_end).is_equal(lifted + shift)


func test_the_b2_enemy_reach_scales_with_the_figure_and_is_floored_on_far_rows() -> void:
	await _start_game()
	# LT-287: no enemy cards, so the cultist keeps the plain pick circle round its figure anchor
	# (the carded pick, LT-154, is pinned in enemy_card_test)
	_game.board.entity_layer.enemy_art = BuildingArt.new("res://tests/fixtures/no_enemy_art")
	_night()
	var board := _game.board
	var view := board.view
	for at: Vector2 in [Vector2(9.5, 0.5), Vector2(9.5, 13.5)]:
		var id := _enemy_at(at)
		var reach := maxf(view.cells_to_px(Board.PICK_RADIUS) * view.figure_scale(at),
			Board.PICK_FLOOR_PX)
		var c := view.cell_to_screen(at)
		assert_int(board.enemy_at_screen(c + Vector2(reach - 0.5, 0))).override_failure_message(
			"inside reach %s at %s" % [reach, at]).is_equal(id)
		assert_int(board.enemy_at_screen(c + Vector2(reach + 0.5, 0))).override_failure_message(
			"outside reach %s at %s" % [reach, at]).is_equal(0)


func _buildable_with_cell_behind() -> Vector2i:
	var m := _game.sim.state.map
	for y in range(1, m.height):
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_a_click_on_a_tower_letter_over_the_cell_behind_opens_the_tower_cell() -> void:
	await _start_game()
	var board := _game.board
	var view := board.view
	# a steep camera: the upright letter plate reaches over the next row's cell
	view.proj.tilt_deg = 70.0
	board.camera.fit()
	var c := _buildable_with_cell_behind()
	assert_vector(c).is_not_equal(Vector2i(-1, -1))
	assert_int(_game.commands.build("rifleman", c)).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	var centre := view.grid.centre(c)
	var k := view.figure_scale(centre)
	var a := board.entity_layer.tower_anchor(c) + view.origin()
	assert_vector(a).is_equal(view.cell_centre(c) + view.origin())
	var plate := Rect2(a + EntityLayer.LETTER_PLATE.position * k, EntityLayer.LETTER_PLATE.size * k)
	var behind := Vector2i(-1, -1)
	var hit := Vector2.ZERO
	for i in 9:  # the plate's top edge, just inside
		var p := Vector2(plate.position.x + plate.size.x * (i + 0.5) / 9.0, plate.position.y + 0.5)
		var under := view.cell_at_screen(p)
		if under != c and under != BoardView.OFF_BOARD:
			behind = under
			hit = p
			break
	assert_vector(behind).override_failure_message(
		"no plate point over another cell at tilt %s (k %s, plate %s)" % [view.proj.tilt_deg, k,
		plate]).is_not_equal(Vector2i(-1, -1))
	var picks: Array = []
	board.cell_clicked.connect(func(cell: Vector2i) -> void: picks.append(cell))
	await _click(hit)
	assert_array(picks).is_equal([c])
	assert_vector(board.tower_at_screen(hit)).is_equal(c)


func test_off_every_figure_the_click_is_the_ray_plane_ground_cell() -> void:
	await _start_game()
	var board := _game.board
	var view := board.view
	var picks: Array = []
	board.cell_clicked.connect(func(cell: Vector2i) -> void: picks.append(cell))
	board.outside_clicked.connect(func() -> void: picks.append("outside"))
	var cell := Vector2i(3, 2)
	await _click(view.cell_to_screen(view.grid.centre(cell)))
	await _click(view.cell_to_screen(Vector2(12, -2)))  # sea above the far row
	assert_array(picks).contains_exactly([cell, "outside"])


# --- §3.2 FigureLight: one beam formula -----------------------------------------------------

## The beam texture's value at texel (x, y) and the ground point (cells) it lights: the texel's
## light-local point (centred texture, texture_scale) through the light's drawn transform
## (LT-243: sheared when apex_north_cells > 0), board px -> cells.
func _texel(beam: PointLight2D, x: int, y: int) -> Array:
	var img := beam.texture.get_image()
	var half := img.get_width() * 0.5
	var local := Vector2(x + 0.5 - half, y + 0.5 - half) * beam.texture_scale
	return [img.get_pixel(x, y).a, beam.transform * local * _game.board.view.px_to_cells(1.0)]


## Points the sim's base beam at `angle` (this and the previous tick) and redraws the beams.
func _aim_beam(angle: float) -> void:
	var d := Vector2.from_angle(angle)
	var st := _game.sim.state
	st.beam_dx = d.x
	st.beam_dy = d.y
	st.prev_beam_dx = d.x
	st.prev_beam_dy = d.y
	_game.lighting._sync_beams()


## §3.2 + LT-243 (behaviour 7): FigureLight's gain at a ground point is the drawn texture's
## value there, squared, for the unsheared beam (s = 0, as before LT-243) and the shipped
## sheared one (the painted lamp's apex_north_cells).
func test_a_figure_in_the_beam_gains_the_beam_textures_value_squared() -> void:
	await _start_game()
	var l := _game.lighting
	var fl := FigureLight.new()
	assert_bool(fl.prepare(l)).is_false()  # by day: no light, gain 1, no work
	_night()
	l.ease_night(10.0)
	assert_float(l.night).is_equal(1.0)
	var beam_cfg := _game.sim.config.economy.beam
	var shipped := beam_cfg.apex_north_cells
	assert_float(shipped).is_greater(0.5)  # else the sheared case below pins nothing
	var n := LightLook.BEAM_TEX_SIZE
	var half_angle := atan(beam_cfg.half_width_ratio)
	var probes: Array[Vector2i] = [Vector2i(roundi(n * 0.65), n / 2),
		Vector2i(roundi(n * 0.85), n / 2)]
	var u := 0.4
	probes.append(Vector2i(roundi(n * (0.5 + u * 0.5)),
		roundi(n * 0.5 + tan(half_angle * 0.85) * u * n * 0.5)))  # in the soft edge
	var amb := l.modulate_node.color
	for apex: float in [0.0, shipped]:
		beam_cfg.apex_north_cells = apex
		_aim_beam(0.7)
		assert_float(l.beam_angles[0]).is_equal_approx(0.7, 1e-5)
		var beam: PointLight2D = l.beams[0]
		for b: PointLight2D in l.beams:
			b.visible = b == beam
		for t in probes:
			var s := _texel(beam, t.x, t.y)
			var want: float = s[0]
			var p: Vector2 = s[1]
			beam.visible = true
			assert_bool(fl.prepare(l)).is_true()
			var lit := fl.gain(p)
			beam.visible = false
			fl.prepare(l)
			var dark := fl.gain(p)
			var e := beam.color.r * beam.energy
			var v2 := (lit.r - dark.r) * amb.r / e
			var msg := "s %s texel %s at %s" % [apex, t, p]
			assert_float(want).override_failure_message(msg + " is dark").is_greater(0.05)
			assert_float(sqrt(maxf(v2, 0.0))).override_failure_message(
				"%s: gain says %s, texture %s" % [msg, sqrt(maxf(v2, 0.0)), want]) \
				.is_equal_approx(want, 0.01)
			assert_float(lit.a).is_equal(1.0)


func test_the_beam_texture_is_built_from_the_shared_beam_formula() -> void:
	var half := atan(0.35)
	var img := Lighting._beam_texture(half).get_image()
	var n := img.get_width()
	assert_int(n).is_equal(LightLook.BEAM_TEX_SIZE)
	for y in range(0, n, 7):
		for x in range(0, n, 7):
			var uv := (Vector2(x, y) + Vector2(0.5, 0.5) - Vector2(n, n) * 0.5) / (n * 0.5)
			assert_float(img.get_pixel(x, y).a).is_equal_approx(
				LightLook.beam_value(uv.x, uv.y, half), 1.0 / 255.0 + 1e-6)


# --- S11 F2: the HP bar is a local offset under the figure transform -------------------------

func _func_body(path: String, fname: String) -> String:
	var src := FileAccess.get_file_as_string(path)
	var at := src.find("\nfunc " + fname + "(")
	assert_int(at).is_greater(-1)
	var end := src.find("\nfunc ", at + 1)
	return src.substr(at, end - at)


func test_the_hp_bar_is_placed_from_the_body_anchor_by_a_local_cell_offset() -> void:
	# owner (S17): "Принять смещение (Recommended)": cells_to_px(0.4 + dr) above the anchor,
	# scaled once by the figure transform; never a 3D lift (project(p, h)), which _draw_figures'
	# transform would scale a second time
	var body := _func_body("res://scenes/board/entity_layer.gd", "_draw_enemy")
	# LT-163: figure_anchor (body_anchor, raised for a flyer)
	assert_bool(RegEx.create_from_string("var px := figure_anchor\\(p, e\\.def\\.flying\\)")
		.search(body) != null).is_true()
	var bar := RegEx.create_from_string(
		"var bar := Rect2\\(px \\+ Vector2\\([^\\n]*-view\\.cells_to_px\\(0\\.4 \\+ dr\\)")
	assert_bool(bar.search(body) != null).override_failure_message(
		"the bar is not px + a local cells_to_px(0.4 + dr) offset").is_true()
	assert_bool(RegEx.create_from_string("view\\.project\\(").search(body) == null) \
		.override_failure_message("_draw_enemy lifts through view.project").is_true()
	var figs := _func_body("res://scenes/board/entity_layer.gd", "_draw_figures")
	assert_bool(figs.contains("figure_anchor(p, _flies(f))")).is_true()  # anchor is px


# --- S11 F3: the warm-up on the ground layer under b2 ----------------------------------------

## An FxLayer that records which canvas each warm-up would draw on, without drawing.
class WarmSpy extends FxLayer:
	var warmed: Array = []

	func _draw_warmup() -> void:
		warmed.append(_warm_ci)


## The spy is added under the Board (the Game's canvas, like the real FxLayer), so its own
## viewport is the Game's and the ground canvas lies in Board3D's SubViewport: the real
## condition FxLayer.draw_ground warms up on.
func _warm_spy() -> WarmSpy:
	var spy := WarmSpy.new()
	spy.board = _game.board
	spy.view = _game.board.view
	_game.board.add_child(spy)
	return spy


func test_under_b2_the_ground_pass_warms_up_on_the_ground_canvas_until_the_draws_ran() -> void:
	await _start_game()
	var spy := _warm_spy()
	var ground := _game.board.ground_fx_layer
	assert_bool(spy.get_viewport() == _vp).is_true()
	assert_bool(ground.get_viewport() == _game.board_3d.viewport).is_true()
	# a canvas in the spy's own viewport is warmed by the upright pass: no ground warm-up
	spy.draw_ground(_game.board.fx_layer)
	assert_array(spy.warmed).is_empty()
	spy.draw_ground(ground)
	assert_array(spy.warmed).is_equal([ground])
	spy._draw()
	assert_array(spy.warmed).is_equal([ground, null])  # the upright one still runs too
	spy._line_drawn = true
	spy._polyline_drawn = true
	spy._polygon_drawn = true
	spy.draw_ground(ground)
	spy._draw()
	assert_int(spy.warmed.size()).is_equal(2)  # all three draws ran: no more warm-up


# --- LT-165: cell_to_screen lands on the surface (the raised top), not at y = 0 ---------------

## The first cell of the map whose surface is raised (TerraceBuilder.H), by the map's own data.
func _raised_cell(view: BoardView) -> Vector2i:
	var m := _game.sim.state.map
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			if is_equal_approx(view.cell_h(c), TerraceBuilder.H):
				return c
	return Vector2i(-1, -1)


func _ground_cell(view: BoardView) -> Vector2i:
	var m := _game.sim.state.map
	for y in m.height:
		for x in m.width:
			var c := Vector2i(x, y)
			if view.cell_h(c) == 0.0:
				return c
	return Vector2i(-1, -1)


func test_b2_cell_to_screen_of_a_raised_cell_is_its_top_surface_point() -> void:
	await _start_game()
	var view := _game.board.view
	var c := _raised_cell(view)
	assert_bool(view.grid.contains(c)).is_true()
	var p := view.grid.centre(c)
	assert_vector(view.cell_to_screen(p)) \
		.is_equal_approx(view.origin() + view.project(p, TerraceBuilder.H), Vector2(0.01, 0.01))
	# the lift is real: off the y = 0 point
	assert_float(view.cell_to_screen(p).distance_to(view.origin() + view.project(p))).is_greater(1.0)


func test_b2_cell_to_screen_of_a_ground_cell_is_the_y0_projection() -> void:
	await _start_game()
	var view := _game.board.view
	var c := _ground_cell(view)
	assert_bool(view.grid.contains(c)).is_true()
	var p := view.grid.centre(c)
	assert_vector(view.cell_to_screen(p)) \
		.is_equal_approx(view.origin() + view.project(p), Vector2(0.01, 0.01))


func test_b2_cell_at_screen_of_a_raised_cells_surface_point_is_that_cell() -> void:
	await _start_game()
	var view := _game.board.view
	var c := _raised_cell(view)
	assert_bool(view.grid.contains(c)).is_true()
	assert_vector(Vector2(view.cell_at_screen(view.cell_to_screen(view.grid.centre(c))))) \
		.is_equal(Vector2(c))


func test_b2_relic_token_starts_on_the_raised_cells_top() -> void:
	await _start_game()
	var view := _game.board.view
	var c := _raised_cell(view)
	assert_bool(view.grid.contains(c)).is_true()
	var p := view.grid.centre(c)
	assert_vector(_game.relic_tokens.board_to_layer(p)) \
		.is_equal_approx(view.origin() + view.project(p, TerraceBuilder.H), Vector2(0.01, 0.01))


func test_b2_reveal_of_a_raised_cell_brings_its_surface_point_inside_the_view() -> void:
	await _start_game()
	var view := _game.board.view
	var cam := _game.board.camera
	var c := _raised_cell(view)
	assert_bool(view.grid.contains(c)).is_true()
	var p := view.grid.centre(c)
	# park the camera on the far opposite corner, zoomed in, so p starts outside V
	var far := view.grid.centre(Vector2i(_game.sim.state.map.width - 1 - c.x, _game.sim.state.map.height - 1 - c.y))
	view.set_target(far, view.proj.distance * 0.5)
	var v := cam.visible_rect
	var r := view.cells_to_px(BoardCamera.REVEAL_CELLS) * view.figure_scale(p)
	var before := view.origin() + view.project(p, TerraceBuilder.H)
	assert_bool(v.grow(-r).has_point(before)).override_failure_message("setup: p not outside V").is_false()
	cam.reveal(p)
	var at := view.origin() + view.project(p, TerraceBuilder.H)
	assert_bool(v.grow(-r + 1.0).has_point(at)) \
		.override_failure_message("surface point %s not inside V %s grown by -%s" % [at, v, r]).is_true()
