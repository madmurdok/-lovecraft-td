class_name LighthouseGameTest
extends GdUnitTestSuite
## LT-217 S9 (docs/design/LT-217-lighthouse-3d.md §5, §6, §10): the lighthouse building inside a
## running Game on the shipped hex map (one L): the pick box (Board.tower_at_screen), the overlay
## without its "L", and the lens bars following the beams and night. Frame-driven (one awaited
## frame at start): run 5x.

var _vp: SubViewport
var _game: Game


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7, PackedStringArray())
	await get_tree().process_frame
	# LT-243: this suite pins look A's lens bars, 3D beams and pick box in the game; the
	# default look is PAINTED, so the game's building is rebuilt as look A.
	var m := _game.snapshot.map
	_game.board_3d.lighthouse.look = LighthouseLook.PROCEDURAL
	_game.board_3d.lighthouse.build(m.grid, m.lighthouse_cells(), m.lighthouse_centre())
	_game.advance(0.0)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _lh() -> Lighthouse3D:
	return _game.board_3d.lighthouse


## The screen point the Board is asked about for the world point (x, h, z): proj.to_screen
## is already in screen coordinates (BoardView.project subtracts origin() for local ones).
func _screen(world: Vector3) -> Vector2:
	return _game.board.view.proj.to_screen(world)


func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.sim.step()
	_game.advance(0.0)
	_game.lighting.ease_night(10.0)
	assert_float(_game.lighting.night).is_equal(1.0)


func _pivots() -> Array[Node]:
	return _lh().get_node("Visual/Lenses").get_children()


# --- §5: the pick box --------------------------------------------------------------------------

func test_the_building_is_built_on_the_games_lighthouse() -> void:
	var m := _game.snapshot.map
	assert_bool(_lh().visible).is_true()
	assert_bool(_lh().is_built()).is_true()
	assert_float(_lh().position.x).is_equal_approx(m.lighthouse_centre().x, 1e-4)
	assert_float(_lh().position.z).is_equal_approx(m.lighthouse_centre().y, 1e-4)


func test_a_point_on_the_tower_body_picks_the_lighthouse_cell() -> void:
	var c := _game.snapshot.map.lighthouse_centre()
	var board := _game.board
	for h: float in [1.0, 2.0, 2.8]:
		assert_that(board.tower_at_screen(_screen(Vector3(c.x, h, c.y)))) \
			.override_failure_message("body at height %s" % h) \
			.is_equal(_game.snapshot.map.lighthouse)


func test_a_point_on_the_roof_picks_the_lighthouse_cell() -> void:
	var c := _game.snapshot.map.lighthouse_centre()
	var roof := _lh().top_h() - 0.1
	assert_that(_game.board.tower_at_screen(_screen(Vector3(c.x, roof, c.y)))) \
		.is_equal(_game.snapshot.map.lighthouse)


func test_a_point_beside_the_tower_does_not_pick_it() -> void:
	var c := _game.snapshot.map.lighthouse_centre()
	for dx: float in [-2.0, 2.0]:
		var p := _screen(Vector3(c.x + dx, 2.0, c.y))
		assert_that(_game.board.tower_at_screen(p)) \
			.override_failure_message("2 cells aside, dx %s" % dx).is_equal(BoardView.OFF_BOARD)


func test_a_tower_plate_in_front_wins_over_the_lighthouse_box() -> void:
	# No buildable cell of the shipped map stands beside the lighthouse, so the snapshot gets a
	# synthetic record (tower_at_screen reads only cell, centre and post) on the nearest row in
	# front of the lighthouse that is not one of its cells (the spit's diamond spans 3 rows).
	var board := _game.board
	var view := board.view
	var m := _game.snapshot.map
	var lc := m.lighthouse_centre()
	view.proj.tilt_deg = 70.0  # steep: the upright plate reaches up over the box
	board.camera.fit()
	var cell := BoardView.OFF_BOARD
	for dy: float in [1.0, 2.0, 3.0]:
		cell = view.cell_at_ground(lc + Vector2(0.0, dy))
		if not m.lighthouse_cells().has(cell):
			break
	assert_bool(cell != BoardView.OFF_BOARD).is_true()
	assert_bool(m.lighthouse_cells().has(cell)).is_false()
	var centre := m.grid.centre(cell)
	assert_float(view.depth(centre)).is_greater(view.depth(lc))
	var k := view.figure_scale(centre)
	var a := board.entity_layer.tower_anchor(cell)
	var plate := Rect2(a + EntityLayer.LETTER_PLATE.position * k + view.origin(),
		EntityLayer.LETTER_PLATE.size * k)
	var both := plate.intersection(_lh().screen_box(view.proj))
	assert_bool(both.has_area()).override_failure_message(
		"plate %s and box %s do not overlap" % [plate, _lh().screen_box(view.proj)]).is_true()
	var at := both.get_center()
	assert_that(board.tower_at_screen(at)).is_equal(m.lighthouse)  # no tower: the box wins
	var rec := TowerRecord.new()
	rec.cell = cell
	rec.centre = centre
	_game.snapshot.towers.append(rec)
	assert_that(board.tower_at_screen(at)).is_equal(cell)
	_game.snapshot.towers.erase(rec)  # no def: the next frame's draw must not see it


# --- §10 overlay -------------------------------------------------------------------------------

func test_the_overlay_draws_no_letter_for_the_lighthouse() -> void:
	# draw_string cannot be intercepted headless: read the drawing function's source. The only
	# string it may draw is the selection's ghost glyph (sel.glyph).
	var src: String = (OverlayLayer as Script).source_code
	var start := src.find("func _draw()")
	var end := src.find("\nfunc ", start + 1)
	assert_int(start).is_greater(-1)
	var body := src.substr(start, end - start)
	assert_int(body.count("draw_string(")).is_equal(1)
	assert_bool(body.contains("\"L\"")).is_false()
	assert_bool(body.contains("lighthouse")).is_false()
	assert_bool(body.contains("sel.glyph")).is_true()


# --- §6: the lens bars --------------------------------------------------------------------------

func test_one_lens_pivot_per_beam_turned_by_minus_the_beam_angle() -> void:
	await _night_and_sync()
	var l := _game.lighting
	assert_int(l.beams.size()).is_equal(_game.reader.beam_count())
	assert_int(_pivots().size()).is_equal(l.beams.size())
	for i in l.beams.size():
		assert_float((_pivots()[i] as Node3D).rotation.y) \
			.is_equal_approx(-l.beam_angles[i], 1e-4)  # LT-243: the axis, not the sheared rotation


func _night_and_sync() -> void:
	_night()
	_game.lighting._sync_beams()


## S26: the light beams' width and reach come from the config's beam cone, fed by _sync_beams.
func test_sync_beams_feeds_the_configured_beam_size_to_the_light_beams() -> void:
	var beam_cfg = _game.reader.config.economy.beam
	var ratio: float = beam_cfg.half_width_ratio
	var reach: float = beam_cfg.reach_cells
	_lh().set_beam_size(ratio * 3.0, reach * 0.5)  # a different size first, so the sync must change it
	_night_and_sync()
	var node := _lh().get_node("Beams") as MultiMeshInstance3D
	var got: PackedVector3Array = node.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var want: PackedVector3Array = LighthouseBuilder.beam_arrays(ratio, reach,
		LighthouseBuilder.lantern_point(_lh().look).y)[Mesh.ARRAY_VERTEX]
	assert_int(got.size()).is_equal(want.size())
	for i in want.size():
		assert_bool(got[i].is_equal_approx(want[i])).is_true()


func test_a_lighthouse_upgrade_adds_a_lens_pivot_per_new_beam() -> void:
	_game.lighting._sync_beams()
	var before := _pivots().size()
	assert_int(before).is_equal(_game.reader.beam_count())
	_game.sim.state.gold = 1000000
	var guard := 0
	while _game.reader.beam_count() == before and guard < 6:
		assert_int(_game.sim.upgrade_lighthouse()).is_equal(SimCommand.CommandResult.OK)
		guard += 1
	assert_int(_game.reader.beam_count()).is_greater(before)
	GameFixture.sync(_game)
	_game.lighting._sync_beams()
	assert_int(_pivots().size()).is_equal(_game.reader.beam_count())
	assert_int(_pivots().size()).is_equal(_game.lighting.beams.size())


func test_the_lenses_show_at_night_and_hide_by_day() -> void:
	_game.lighting.night = 0.0
	_game.lighting._apply_night()
	assert_bool((_lh().get_node("Visual/Lenses") as Node3D).visible).is_false()
	_night()
	assert_bool((_lh().get_node("Visual/Lenses") as Node3D).visible).is_true()
	_game.lighting.night = 0.0
	_game.lighting._apply_night()
	assert_bool((_lh().get_node("Visual/Lenses") as Node3D).visible).is_false()
