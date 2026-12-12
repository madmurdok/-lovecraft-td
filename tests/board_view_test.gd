class_name BoardViewTest
extends GdUnitTestSuite
## LT-35 (LT-65 §3.3, G2): BoardView, the screen <-> cell layer, on a 7x5 grid (not square, so
## an x/y swap shows): picking at the board's edges, the cell <-> screen inverse, world_rect,
## cell_polygon, linearity, the board origin, light and relic-token positions, a standalone
## MapLayer, and picking through the running Game. Ground-role numbers (40 px per cell,
## origin (0, 48)) are the spec's, written out on purpose. LT-203: b2 is the only view, so
## screen points come from the camera (cell_to_screen, figure_anchor), never hand-computed.

const W := 7
const H := 5
const TILE := 40.0
const TOP := 48.0
const RIFLE := "rifleman"

var _vp: SubViewport
var _game: Game
var _config: GameConfig
var _view: BoardView


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	# LT-244: an enemy this suite pokes onto the board enters at once (no town walk)
	_config.waves.town_walk_cells = 0
	_view = BoardView.new()
	_view.grid = SquareGrid.new(W, H)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start_game(size := Vector2i(1200, 675)) -> void:
	_vp = GameFixture.make_viewport(self, size)
	_game = GameFixture.make_game(_vp, _config, 7)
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


func _buildable_cell() -> Vector2i:
	var m := _game.sim.state.map
	for c in m.grid.cells():
		if m.is_buildable(c):
			return c
	return Vector2i(-1, -1)


## The screen point of `cell`'s centre in the running game (through the camera).
func _screen_of(cell: Vector2i) -> Vector2:
	var view := _game.board.view
	return view.cell_to_screen(view.grid.centre(cell))


## A screen point inside the camera's V (2 px in) that lies a quarter cell off the map, or
## Vector2.INF when the camera shows no sea.
func _off_board_point(board: Board) -> Vector2:
	var view := board.view
	var v := board.camera.visible_rect.grow(-2.0)
	var b := view.grid.bounds()
	for k: float in [0.5, 0.25, 0.75, 0.1, 0.9]:
		for g: Vector2 in [Vector2(b.position.x - 0.25, lerpf(b.position.y, b.end.y, k)),
				Vector2(b.end.x + 0.25, lerpf(b.position.y, b.end.y, k)),
				Vector2(lerpf(b.position.x, b.end.x, k), b.position.y - 0.25),
				Vector2(lerpf(b.position.x, b.end.x, k), b.end.y + 0.25)]:
			var s := view.cell_to_screen(g)
			if v.has_point(s) and view.cell_at_screen(s) == BoardView.OFF_BOARD:
				return s
	return Vector2.INF


# --- 1. picking: edges, HUD strip, off board ----------------------------------------------

func test_a_point_just_inside_each_outer_edge_is_on_the_board_and_just_outside_is_off() -> void:
	var off := BoardView.OFF_BOARD
	var e := 0.01
	# [ground point just inside, its cell, ground point just outside] for each edge
	var cases := [[Vector2(e, 2.5), Vector2i(0, 2), Vector2(-e, 2.5)],
		[Vector2(W - e, 2.5), Vector2i(W - 1, 2), Vector2(W + e, 2.5)],
		[Vector2(2.5, e), Vector2i(2, 0), Vector2(2.5, -e)],
		[Vector2(2.5, H - e), Vector2i(2, H - 1), Vector2(2.5, H + e)]]
	for c: Array in cases:
		assert_vector(_view.cell_at_screen(_view.cell_to_screen(c[0]))) \
			.override_failure_message("inside %s" % c[0]).is_equal(c[1])
		assert_vector(_view.cell_at_screen(_view.cell_to_screen(c[2]))) \
			.override_failure_message("outside %s" % c[2]).is_equal(off)
	assert_vector(_view.cell_at_screen(_view.cell_to_screen(Vector2(-e, -e)))).is_equal(off)


func test_a_tile_edge_belongs_to_the_next_cell() -> void:
	# floor, not round: ground x just past k is cell k; k - 0.01 is cell k-1; the same on y
	# (x = k exactly is not used: the screen round trip may land a hair either side).
	for k in range(1, W):
		for dx: Array in [[0.001, k], [-0.01, k - 1], [0.49, k], [-0.49, k - 1]]:
			var s := _view.cell_to_screen(Vector2(k + dx[0], 0.25))
			assert_int(_view.cell_at_screen(s).x).override_failure_message(
				"x %s" % (k + dx[0])).is_equal(dx[1])
	for k in range(1, H):
		assert_int(_view.cell_at_screen(_view.cell_to_screen(Vector2(0.25, k + 0.001))).y) \
			.is_equal(k)
		assert_int(_view.cell_at_screen(_view.cell_to_screen(Vector2(0.25, k - 0.01))).y) \
			.is_equal(k - 1)


func test_without_a_grid_every_point_is_off_board() -> void:
	var v := BoardView.new()
	assert_vector(v.cell_at_screen(Vector2(100, 100))).is_equal(BoardView.OFF_BOARD)


# --- 2. the cell <-> screen inverse -----------------------------------------------------------

func test_cell_at_screen_inverts_cell_to_screen_over_every_cell() -> void:
	assert_int(_view.grid.cells().size()).is_equal(W * H)
	for c in _view.grid.cells():
		var p := _view.cell_to_screen(_view.grid.centre(c))
		assert_vector(_view.cell_at_screen(p)).override_failure_message(str(c)).is_equal(c)


## LT-184: the corners are the grid's own polygon (square or hex): the centre and a point 90%
## of the way from the centre to each corner pick the cell.
func test_the_inverse_holds_over_the_configured_map_and_all_tile_corners() -> void:
	var m := _config.map
	var v := BoardView.new()
	v.grid = m.grid
	for c in m.grid.cells():
		var centre := m.grid.centre(c)
		assert_vector(v.cell_at_screen(v.cell_to_screen(centre))).is_equal(c)
		for corner in m.grid.polygon(c):
			var p := centre.lerp(corner, 0.9)
			assert_vector(v.cell_at_screen(v.cell_to_screen(p))).override_failure_message(
				"corner %s of %s" % [corner, c]).is_equal(c)


# --- 3. world_rect --------------------------------------------------------------------------------

func test_world_rect_is_the_screen_bbox_of_the_map_corners_and_the_origin_is_fixed() -> void:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for g: Vector2 in [Vector2.ZERO, Vector2(W, 0), Vector2(0, H), Vector2(W, H)]:
		var sp := _view.cell_to_screen(g)
		lo = lo.min(sp)
		hi = hi.max(sp)
	var r := _view.world_rect()
	assert_vector(r.position).is_equal_approx(lo, Vector2(1e-3, 1e-3))
	assert_vector(r.end).is_equal_approx(hi, Vector2(1e-3, 1e-3))
	assert_vector(_view.origin()).is_equal(Vector2(0, TOP))
	_view.set_target(Vector2(3, 1), 9.0)  # a moved camera moves the map, not the origin
	assert_vector(_view.origin()).is_equal(Vector2(0, TOP))
	assert_bool(_view.world_rect().is_equal_approx(r)).is_false()


func test_the_side_panel_starts_below_the_hud_bar() -> void:
	assert_float(SidePanel.panel_rect().position.y).is_equal(TOP)  # LT-66: below the HUD bar


func test_world_rect_is_the_same_in_a_1200x675_and_a_1920x1080_viewport() -> void:
	var want := Rect2()
	for size: Vector2i in [Vector2i(1200, 675), Vector2i(1920, 1080)]:
		await _start_game(size)
		var r := _game.board.view.world_rect()  # base units: the fitted map's projected bbox
		if want == Rect2():
			want = r
			# Zoom 1 fits the active side on a two-front map (LT-194 FrontView.fit_rect), the
			# whole map on a one-front one: that fitted rect is what V must enclose.
			var cam := _game.board.camera
			var m := _game.snapshot.map
			var fit := FrontView.fit_rect(m, _game.ui_context.front_side())
			if fit == Rect2():
				fit = m.grid.bounds()
			var bb := cam.view.proj.screen_bbox(fit, cam.view.top_h())
			assert_bool(cam.visible_rect.grow(0.5).encloses(bb)).override_failure_message(
				"fit %s bbox %s not inside V %s" % [fit, bb, cam.visible_rect]).is_true()
		assert_bool(r.is_equal_approx(want)).override_failure_message(
			"%s: %s vs %s" % [size, r, want]).is_true()
		# LT-66 §6.1: the HUD lays out on the fixed play frame, not on the (pannable) map
		assert_object(_game.hud.board_rect()).is_equal(BoardView.play_rect())
		var bg: Control = _game.hud.get_node("Background")
		assert_float(bg.size.y).is_equal(TOP)  # the HUD bar is the strip above the board
		assert_float(_game.side_panel.position.x).is_equal(SidePanel.panel_rect().position.x)
		_vp.queue_free()
		_vp = null
		await get_tree().process_frame


# --- 4. cell_polygon = the square tile (LT-108: cell_rect deleted) ---------------------------

## The corners of the square tile rect `r`, screen-clockwise from the top-left.
func _corners(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end,
		Vector2(r.position.x, r.end.y)])


## The area of a simple polygon (shoelace).
func _area(poly: PackedVector2Array) -> float:
	var twice := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		twice += p.x * q.y - q.x * p.y
	return absf(twice) * 0.5


func test_cell_polygon_is_the_square_tile() -> void:
	for c in _view.grid.cells():
		assert_object(_view.cell_polygon(c)).override_failure_message(str(c)).is_equal(
			_corners(Rect2(c.x * TILE, c.y * TILE, TILE, TILE)))  # board-local: no origin


func test_cell_polygons_tile_without_gaps_or_overlap() -> void:
	var area := 0.0
	for c in _view.grid.cells():
		var poly := _view.cell_polygon(c)
		area += _area(poly)
		var right := Vector2i(c.x + 1, c.y)
		if _view.grid.contains(right):  # the shared edge: this tile's right, its left
			var rp := _view.cell_polygon(right)
			assert_object(poly[1]).override_failure_message(str(c)).is_equal(rp[0])
			assert_object(poly[2]).override_failure_message(str(c)).is_equal(rp[3])
	assert_float(area).is_equal(W * H * TILE * TILE)


# --- 4b. inset tiles and outline quads (LT-108 §6 items 3, 4, 6) --------------------------------

const INSETS: Array[float] = [0.0, 2.0, 4.0, 6.0]


## The summed area of Geometry2D's intersection of two polygons (0 when they only touch).
func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var sum := 0.0
	for p in Geometry2D.intersect_polygons(a, b):
		sum += _area(p)
	return sum


func _hex_view() -> BoardView:
	var v := BoardView.new()
	v.grid = HexGrid.new(5, 4)
	return v


func test_an_inset_square_tile_is_the_tile_rect_grown_by_minus_the_inset() -> void:
	for d in INSETS:
		for c in _view.grid.cells():
			assert_object(_view.cell_polygon(c, d)).override_failure_message("%s inset %s" % [c, d]) \
				.is_equal(_corners(Rect2(c.x * TILE, c.y * TILE, TILE, TILE).grow(-d)))


func test_square_outline_quads_are_the_ring_between_the_two_insets() -> void:
	var c := Vector2i(1, 1)  # the tile (40, 40)..(80, 80)
	var quads := _view.outline_quads(c, 2.0, 0.0)
	var outer := _corners(Rect2(39, 39, 42, 42))  # inset - w/2
	var inner := _corners(Rect2(41, 41, 38, 38))  # inset + w/2
	assert_int(quads.size()).is_equal(4)
	for i in 4:
		var j := (i + 1) % 4
		assert_object(quads[i]).override_failure_message("quad %d" % i).is_equal(
			PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]))


func _assert_outline_ring(view: BoardView, sides: int) -> void:
	for c in view.grid.cells():
		for w: float in [1.0, 2.0, 4.0]:
			for d in INSETS:
				var quads := view.outline_quads(c, w, d)
				var outer := view.cell_polygon(c, d - w * 0.5)
				var inner := view.cell_polygon(c, d + w * 0.5)
				var tag := "%s w %s inset %s" % [c, w, d]
				assert_int(quads.size()).override_failure_message(tag).is_equal(sides)
				var area := 0.0
				for i in quads.size():
					area += _area(quads[i])
					# outer corners first, inner last (a swap draws the same band inside out)
					assert_object(quads[i][0]).override_failure_message(tag).is_equal(outer[i])
					assert_object(quads[i][3]).override_failure_message(tag).is_equal(inner[i])
					for k in range(i + 1, quads.size()):
						assert_float(_overlap(quads[i], quads[k])) \
							.override_failure_message("%s quads %d, %d" % [tag, i, k]) \
							.is_less(1e-3)
				assert_float(area).override_failure_message(tag) \
					.is_equal_approx(_area(outer) - _area(inner), 1e-3)


func test_outline_quads_cover_the_ring_without_overlap_on_square() -> void:
	_assert_outline_ring(_view, 4)


func test_outline_quads_cover_the_ring_without_overlap_on_hex() -> void:
	_assert_outline_ring(_hex_view(), 6)


func test_hex_tiles_are_hexagons_that_tile_without_overlap() -> void:
	var hex := _hex_view()
	var area := 0.0
	for c in hex.grid.cells():
		var poly := hex.cell_polygon(c)
		assert_int(poly.size()).override_failure_message(str(c)).is_equal(6)
		area += _area(poly)
		for n in hex.grid.neighbours(c):
			assert_float(_overlap(poly, hex.cell_polygon(n))) \
				.override_failure_message("%s / %s" % [c, n]).is_less(1e-3)
	# each hex is sqrt(3) / 2 cell units^2 (flat-to-flat width 1)
	assert_float(area).is_equal_approx(20 * sqrt(3.0) / 2.0 * TILE * TILE, 1e-2)


func test_an_inset_hex_tile_keeps_its_apothem_minus_the_inset() -> void:
	var hex := _hex_view()
	for c in hex.grid.cells():
		var centre := hex.ground(hex.grid.centre(c))  # board-plane px, like cell_polygon
		for d in INSETS:
			var poly := hex.cell_polygon(c, d)
			for i in poly.size():
				var mid := (poly[i] + poly[(i + 1) % poly.size()]) * 0.5
				assert_float(mid.distance_to(centre)) \
					.override_failure_message("%s inset %s edge %d" % [c, d, i]) \
					.is_equal_approx(TILE * 0.5 - d, 1e-3)


# --- 5. linearity -------------------------------------------------------------------------------

func test_cell_to_world_is_linear_so_offsets_and_directions_scale() -> void:
	var a := Vector2(1.25, -3.5)
	var b := Vector2(0.5, 2.0)
	assert_vector(_view.cell_to_world(Vector2.ZERO)).is_equal(Vector2.ZERO)
	assert_vector(_view.cell_to_world(a + b)).is_equal_approx(
		_view.cell_to_world(a) + _view.cell_to_world(b), Vector2(1e-4, 1e-4))
	assert_vector(_view.cell_to_world(a * 3.0)).is_equal_approx(
		_view.cell_to_world(a) * 3.0, Vector2(1e-4, 1e-4))
	assert_vector(_view.cell_to_world(Vector2(1, 0))).is_equal(Vector2(TILE, 0))
	assert_vector(_view.cell_to_world(Vector2(0, 1))).is_equal(Vector2(0, TILE))


func test_screen_is_the_origin_plus_project_and_lengths_round_trip() -> void:
	var p := Vector2(2.5, 1.5)
	assert_vector(_view.cell_to_screen(p)).is_equal(_view.origin() + _view.project(p))
	assert_float(_view.cells_to_px(1.0)).is_equal(TILE)
	assert_float(_view.cells_to_px(2.5)).is_equal(100.0)
	assert_float(_view.px_to_cells(100.0)).is_equal(2.5)
	for len in [0.0, 0.3, 1.0, 7.75]:
		assert_float(_view.px_to_cells(_view.cells_to_px(len))).is_equal_approx(len, 1e-5)


# --- 6. board origin, light and relic positions, standalone MapLayer ------------------------

func test_board_sits_at_the_view_origin_and_shares_one_grid_with_its_layer() -> void:
	await _start_game()
	assert_vector(_game.board.position).is_equal(Vector2(0, TOP))
	assert_vector(_game.board.position).is_equal(_game.board.view.origin())
	assert_object(_game.board.view.grid).is_same(_game.sim.state.map.grid)
	assert_object(_game.board.map_layer.view).is_same(_game.board.view)


func test_tower_lights_and_the_lighthouse_glow_sit_at_cell_centres_in_world() -> void:
	await _start_game()
	_game.sim.state.gold = 100000
	var c := _buildable_cell()
	assert_int(_game.commands.build(RIFLE, c)).is_equal(SimCommand.CommandResult.OK)
	await get_tree().process_frame
	var t := _game.sim.tower_by_id(_game.sim.state.tower_at[c])
	var grid := _game.sim.state.map.grid
	assert_vector(_game.lighting._tower_lights[t.id].position).is_equal(
		grid.centre(c) * TILE)  # world: no origin, 40 px per cell
	# LT-228: the glow sits on the middle of the lighthouse cells (the L cell's centre on a
	# v1/v2 map; the shipped spit_01's 4-cell diamond since LT-236).
	assert_vector(_game.lighting.glow.position).is_equal(
		_game.sim.state.map.lighthouse_centre() * TILE)


func test_relic_tokens_start_on_screen_coordinates() -> void:
	await _start_game()
	var view := _game.board.view
	for p: Vector2 in [Vector2(3.5, 2.5), Vector2.ZERO]:
		var at := _game.relic_tokens.board_to_layer(p)
		assert_vector(at).is_equal(view.cell_to_screen(p))  # on the surface (the map's heights)


func test_a_standalone_map_layer_draws_with_its_own_view() -> void:
	_vp = GameFixture.make_viewport(self)
	var layer := Board.MapLayer.new()
	_vp.add_child(layer)
	await get_tree().process_frame
	var draws: Array[int] = [0]
	layer.draw.connect(func() -> void: draws[0] += 1)
	layer.set_map(_config.map)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(draws[0]).is_equal(1)
	assert_object(layer.view.grid).is_same(_config.map.grid)
	# LT-184: the shipped map is hex, its tile a jittered 12-gon (CellLook), so no literal
	# polygon: the lighthouse tile sits on its cell centre at the 40 px plain cell scale.
	var m := _config.map
	var poly := layer.view.cell_polygon(m.lighthouse)
	assert_int(poly.size()).is_greater_equal(6)
	var at := m.grid.centre(m.lighthouse) * TILE
	var mean := Vector2.ZERO
	for p in poly:
		mean += p / poly.size()
		assert_float(p.distance_to(at)).override_failure_message(str(p)).is_between(
			0.3 * TILE, 0.75 * TILE)
	# The jittered corners' mean is off the centre by a few px (measured 2.4), still inside L.
	assert_vector(Vector2(m.grid.cell_at(mean / TILE))).override_failure_message(
		"mean %s, centre %s" % [mean, at]).is_equal(Vector2(m.lighthouse))


# --- 7. picking through the view in the game ----------------------------------------------------

func test_a_click_at_a_buildable_cells_screen_centre_opens_the_picker_and_builds_there() -> void:
	await _start_game()
	var c := _buildable_cell()
	var gold := _game.sim.state.gold
	await _click(_screen_of(c))
	assert_bool(_game.picker.visible).is_true()
	assert_vector(_game.picker.cell).is_equal(c)
	await _click(_game.picker.buttons[RIFLE].get_global_rect().get_center())
	assert_bool(_game.sim.state.tower_at.has(c)).is_true()
	assert_int(_game.sim.state.gold).is_equal(gold - _config.towers[RIFLE].cost)


func test_clicks_on_a_tower_and_on_the_lighthouse_open_their_panels() -> void:
	await _start_game()
	_game.sim.state.gold = 100000
	var c := _buildable_cell()
	assert_int(_game.commands.build(RIFLE, c)).is_equal(SimCommand.CommandResult.OK)
	await get_tree().process_frame
	await _click(_screen_of(c))
	assert_bool(_game.tower_panel.visible).is_true()
	assert_bool(_game.picker.visible).is_false()
	await _click(_screen_of(_game.sim.state.map.lighthouse))
	assert_bool(_game.lighthouse_panel.visible).is_true()
	assert_bool(_game.tower_panel.visible).is_false()


func test_board_signals_follow_the_view_cell_and_off_board() -> void:
	await _start_game()
	var cells: Array[Vector2i] = []
	var outside: Array[int] = [0]
	_game.board.cell_clicked.connect(func(c: Vector2i) -> void: cells.append(c))
	_game.board.outside_clicked.connect(func() -> void: outside[0] += 1)
	var m := _game.sim.state.map
	var v := _game.board.camera.visible_rect
	# two cells inside V (LT-66 §1: the day overlay is not V): the first and the last in V
	var in_v: Array[Vector2i] = []
	for c in m.grid.cells():
		if v.grow(-4.0).has_point(_screen_of(c)) \
				and _game.board.tower_at_screen(_screen_of(c)) == BoardView.OFF_BOARD:
			in_v.append(c)
	assert_int(in_v.size()).is_greater(1)
	var first: Vector2i = in_v[0]
	var last: Vector2i = in_v[-1]
	await _click(_screen_of(first))
	await _click(_screen_of(last))
	assert_array(cells).is_equal([first, last])
	assert_int(outside[0]).is_equal(0)
	# a quarter cell off the map's edge, inside V: off board
	var off := _off_board_point(_game.board)
	assert_bool(off != Vector2.INF).override_failure_message("no sea in V").is_true()
	await _click(off)
	assert_int(outside[0]).is_equal(1)
	assert_array(cells).has_size(2)
	# the far row, just inside the map's far edge
	var row0 := _game.board.view.cell_to_screen(Vector2(first.x + 0.5, 0.05))
	if v.has_point(row0):
		await _click(row0)
		assert_array(cells).has_size(3)
		assert_vector(cells[2]).is_equal(Vector2i(first.x, 0))


# --- 7. LT-126 (LT-64 §1.3): the named roles -----------------------------------------------------
# Spy views subclass BoardView: GDScript dispatches the view's own calls (ring -> ground,
# cell_to_screen -> project) to the override, so a spy shows which role a function goes
# through. Numbers are written out from the spec (40 px per cell, origin (0, 48)).

const SHIFT := Vector2(1000, -300)  ## a moved project: the upright frame moved


## project moved by SHIFT (a camera body under b2 would change it; ground must not follow).
class ShiftedView:
	extends BoardView

	func project(p_cells: Vector2, h_cells := 0.0) -> Vector2:
		return super.project(p_cells, h_cells) + SHIFT


## Records every ground / project / cells_to_px argument it is asked for.
class RecordingView:
	extends BoardView
	var grounds: Array[Vector2] = []
	var projects: Array[Vector2] = []
	var lengths: Array[float] = []

	func ground(p_cells: Vector2) -> Vector2:
		grounds.append(p_cells)
		return super.ground(p_cells)

	func project(p_cells: Vector2, h_cells := 0.0) -> Vector2:
		projects.append(p_cells)
		return super.project(p_cells, h_cells)

	func cells_to_px(len_cells: float) -> float:
		lengths.append(len_cells)
		return super.cells_to_px(len_cells)


## Calls view.ring once inside its own _draw (drawing is only allowed there).
class RingHost:
	extends Node2D
	var view: BoardView
	var draws := 0

	func _draw() -> void:
		draws += 1
		view.ring(self, Vector2(2.5, 1.5), 1.75, Color.RED, 2.0, 16, 0.25, 1.5)


# 7.2 ring: the draw_arc of today (centre via ground, radius in px), whatever the camera.

func test_ring_centres_on_ground_and_scales_the_radius_by_the_cell() -> void:
	var v := RecordingView.new()
	v.grid = SquareGrid.new(W, H)
	var host := RingHost.new()
	host.view = v
	_vp = GameFixture.make_viewport(self)
	_vp.add_child(host)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(host.draws).is_greater(0)
	var grounds := v.grounds.duplicate()
	var lengths := v.lengths.duplicate()
	assert_int(grounds.size()).is_equal(host.draws)  # one ground call per ring
	assert_array(grounds.filter(func(g: Vector2) -> bool: return g != Vector2(2.5, 1.5))).is_empty()
	assert_array(v.projects).is_empty()  # a ring is G: never through project
	assert_int(lengths.size()).is_equal(host.draws)
	assert_array(lengths.filter(func(r: float) -> bool: return r != 1.75)).is_empty()
	assert_vector(v.ground(Vector2(2.5, 1.5))).is_equal(Vector2(100, 60))
	assert_float(v.cells_to_px(1.75)).is_equal(70.0)


## draw_arc's arguments cannot be read back headless (no renderer, and a script override of
## the native draw_arc is not reached through a CanvasItem parameter), so the pass-through of
## points / start / end / colour / width to the old draw_arc order is pinned on the source.
func test_ring_passes_points_start_end_colour_and_width_through_to_draw_arc() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/board/board_view.gd")
	var at := src.find("\nfunc ring(")
	assert_int(at).is_greater_equal(0)
	var body := src.substr(at, src.find("\nfunc ", at + 1) - at)
	assert_str(body).contains("points := 48, start := 0.0, end := TAU)")
	assert_str(body).contains(
		"ci.draw_arc(ground(centre_cells), cells_to_px(r_cells), start, end, points, color, width)")


# 7.3 ground: p * cell, never the camera, never project.

func test_ground_and_ground_rect_are_the_plain_cell_scale_whatever_the_camera() -> void:
	_view.set_target(Vector2(3, 1), 9.0)
	for p: Vector2 in [Vector2(2.5, 1.5), Vector2(-1.25, 3.75), Vector2(0.1, -7.5)]:
		assert_vector(_view.ground(p)).is_equal(p * _view.cells_to_px(1.0))
		assert_vector(_view.ground(p)).is_equal(p * TILE)
	assert_that(_view.ground_rect(Rect2(-2, -1, 9, 7))).is_equal(Rect2(-80, -40, 360, 280))
	assert_that(_view.ground_rect(Rect2(0, 0, W, H))).is_equal(Rect2(0, 0, W * TILE, H * TILE))


func test_ground_sites_do_not_follow_a_moved_project() -> void:
	var v := ShiftedView.new()
	v.grid = SquareGrid.new(W, H)
	var c := Vector2i(3, 2)
	assert_vector(v.ground(Vector2(3.5, 2.5))).is_equal(Vector2(140, 100))
	assert_that(v.ground_rect(Rect2(0, 0, W, H))).is_equal(Rect2(0, 0, W * TILE, H * TILE))
	assert_array(Array(v.cell_polygon(c))).is_equal(Array(_view.cell_polygon(c)))
	assert_array(Array(v.cell_polygon(c, 4.0))).is_equal(Array(_view.cell_polygon(c, 4.0)))
	assert_array(Array(_view.cell_polygon(c))).contains_exactly_in_any_order(
		[Vector2(120, 80), Vector2(160, 80), Vector2(160, 120), Vector2(120, 120)])


# 7.4 upright-first picking through the running Game, under a moved camera.

func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.sim.step()
	_game.advance(0.0)


func test_a_click_on_an_enemy_body_picks_the_enemy_else_the_ground_cell_or_outside() -> void:
	await _start_game()
	_night()
	await get_tree().process_frame
	var board := _game.board
	var view := board.view
	var cam := board.camera
	while cam.easing():  # the night V (overlay hidden): finish its ease first
		cam.tick(0.1, Vector2(-100, -100), false)
	var v := cam.visible_rect
	cam.zoom_by(2.0, v.get_center(), false)
	cam.pan_by(Vector2(1.0e5, 0))  # to the left end: the sea past the map's left edge shows
	var picks: Array = []
	board.enemy_clicked.connect(func(id: int) -> void: picks.append(["enemy", id]))
	board.cell_clicked.connect(func(c: Vector2i) -> void: picks.append(["cell", c]))
	board.outside_clicked.connect(func() -> void: picks.append(["outside"]))
	var id := _game.sim.spawn_enemy("cultist")
	GameFixture.sync(_game)
	var at := view.unproject(v.get_center()) + Vector2(0.4, 0)  # a ground point in V
	var body := view.origin() + board.entity_layer.figure_anchor(at, false)
	var under: Vector2i = view.cell_at_screen(body)
	assert_bool(view.grid.contains(under)).is_true()  # the ground cell the body hides
	board.last_pos.clear()
	board.last_pos[id] = at
	await _click(body)
	board.last_pos.clear()  # the frame after the click redrew last_pos from the sim
	board.last_pos[id] = at
	# a ground cell two cells right of the body: outside every reach
	var far := at + Vector2(2.0, 0)
	var far_cell := view.grid.cell_at(far)
	var far_at := view.cell_to_screen(view.grid.centre(far_cell))
	assert_bool(v.has_point(far_at)).is_true()
	await _click(far_at)
	board.last_pos.clear()
	board.last_pos[id] = at
	var outside := _off_board_point(board)
	assert_bool(outside != Vector2.INF).override_failure_message("no sea in V").is_true()
	await _click(outside)
	assert_array(picks).is_equal([["enemy", id], ["cell", far_cell], ["outside"]])
