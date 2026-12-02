class_name BarricadeBoardTest
extends BarricadeTestBase
## LT-178: barricades on the board (LT-177; behaviours LT-177/S1 15 and the review fix ceb75a3):
## the ground bed and the upright figure are drawn for every barricade, the figure in the one
## depth-sorted pass with Fig.BARRICADE after ALLY on a tie; the HP bar is hp / max_hp of its
## width; under b2 a click on a barricade's stakes / HP bar over another cell opens that
## barricade, and in the flat view the pick box stays inside its own tile. FORK map through a
## running Game. Frame-driven: run 5x.

const B2 := ["--view=b2"]
const RIFLE_ID := "rifleman"


## Logs each figure and ground bed it is asked to draw, draws nothing.
class Spy:
	extends EntityLayer
	var order: Array[String] = []
	var beds: Array[int] = []

	func _draw_tower(t: TowerRecord) -> void:
		order.append("T%d" % t.id)

	func _draw_enemy(e: EnemyRecord, _p: Vector2) -> void:
		order.append("E%d" % e.id)

	func _draw_ally(a: AllyRecord, _p: Vector2) -> void:
		order.append("A%d" % a.id)

	func _draw_barricade(b: BarricadeRecord) -> void:
		order.append("B%d" % b.id)

	func _draw_barricade_ground(_ci: CanvasItem, b: BarricadeRecord) -> void:
		beds.append(b.id)


## A Board drawing through `v` with the spy layer.
class SpyBoard:
	extends Board
	var spy := Spy.new()

	func _init(v: BoardView) -> void:
		view = v
		camera = BoardCamera.new(view)
		entity_layer = spy


var _vp: SubViewport
var _game: Game


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start(args: Array = []) -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, bconfig(FORK, FIX, true), 7, PackedStringArray(args))
	await get_tree().process_frame
	_game.advance(0.0)
	_game.sim.state.gold = 100000


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		_vp.push_input(ev)
	await get_tree().process_frame


func _spy_board() -> SpyBoard:
	var b := SpyBoard.new(BoardView.new())
	b.game = _game
	_vp.add_child(b)
	await get_tree().process_frame
	b.spy.order.clear()
	b.spy.beds.clear()
	return b


# --- 15: drawing --------------------------------------------------------------------------------------

func test_the_barricade_kind_ties_after_ally() -> void:
	assert_bool(EntityLayer.Fig.ALLY < EntityLayer.Fig.BARRICADE).is_true()
	var a := [0.0, EntityLayer.Fig.ALLY, 9]
	var b := [0.0, EntityLayer.Fig.BARRICADE, 0]
	assert_bool(EntityLayer.figure_before(a, b)).is_true()
	assert_bool(EntityLayer.figure_before([1.0, EntityLayer.Fig.BARRICADE, 0], a)).is_false()


func test_every_barricade_is_drawn_in_the_figure_pass_and_on_the_ground() -> void:
	await _start()
	var ids: Array[int] = []
	for c: Vector2i in [TRUNK_EDGE, SHORT_MID]:
		assert_int(_game.commands.build_barricade(c)).is_equal(R.OK)
		ids.append(_game.sim.state.barricade_at[c])
	GameFixture.sync(_game)
	var board := await _spy_board()
	var s := _game.snapshot
	board.spy._draw_figures(s)
	# identity view: depth 0 everywhere, so snapshot (id) order; no tower, enemy or ally here
	# (the ground pass below would draw them outside a draw notification)
	var want: Array[String] = []
	for id in ids:
		want.append("B%d" % id)
	assert_array(board.spy.order).is_equal(want)
	board.spy.draw_ground(board)
	assert_array(board.spy.beds).is_equal(ids)


func test_the_hp_bar_width_is_the_hp_fraction() -> void:
	# draw calls cannot be observed headless; the bar's width line is pinned on the source
	var src := FileAccess.get_file_as_string("res://scenes/board/entity_layer.gd")
	var at := src.find("\nfunc _draw_barricade(")
	assert_int(at).is_greater(-1)
	var end := src.find("\nfunc ", at + 1)
	var body := src.substr(at, end - at)
	var re := RegEx.create_from_string(
		"bar\\.size\\.x = bw \\* clampf\\(b\\.hp / b\\.max_hp, 0\\.0, 1\\.0\\)")
	assert_bool(re.search(body) != null).override_failure_message(
		"the HP bar is not bw x clampf(hp / max_hp)").is_true()


# --- fix ceb75a3: picking -------------------------------------------------------------------------------------

func test_under_b2_a_click_on_the_stakes_over_another_cell_opens_the_barricade() -> void:
	await _start(B2)
	var board := _game.board
	var view := board.view
	view.proj.tilt_deg = 70.0  # steep: the upright stakes and bar reach over the row behind
	board.camera.fit()
	var c := SHORT_MID
	assert_int(_game.commands.build_barricade(c)).is_equal(R.OK)
	GameFixture.sync(_game)
	var k := view.figure_scale(view.grid.centre(c))
	var a := board.entity_layer.tower_anchor(c)
	var box := board.entity_layer.barricade_box(c)
	var scaled := Rect2(a + (box.position - a) * k, box.size * k)
	var hit := Vector2.INF
	for i in 9:  # the box's top edge, just inside
		var p := Vector2(scaled.position.x + scaled.size.x * (i + 0.5) / 9.0,
			scaled.position.y + 0.5) + view.origin()
		var under := view.cell_at_screen(p)
		if under != c and under != BoardView.OFF_BOARD:
			hit = p
			break
	assert_bool(hit != Vector2.INF).override_failure_message(
		"no box point over another cell (k %s, box %s)" % [k, scaled]).is_true()
	assert_that(board.tower_at_screen(hit)).is_equal(c)
	var picks: Array = []
	board.cell_clicked.connect(func(cell: Vector2i) -> void: picks.append(cell))
	await _click(hit)
	assert_array(picks).is_equal([c])
	assert_bool(_game.barricade_panel.visible).is_true()
	assert_that(_game.barricade_panel.cell).is_equal(c)


func test_under_b2_the_nearer_of_a_tower_and_a_barricade_wins() -> void:
	await _start(B2)
	var board := _game.board
	var view := board.view
	view.proj.tilt_deg = 70.0
	board.camera.fit()
	var bc := SHORT_MID  # (3, 4)
	var tc := Vector2i(3, 3)  # the island right behind it
	assert_int(_game.commands.build(RIFLE_ID, tc)).is_equal(R.OK)
	assert_int(_game.commands.build_barricade(bc)).is_equal(R.OK)
	GameFixture.sync(_game)
	var near := bc if view.depth(view.grid.centre(bc)) > view.depth(view.grid.centre(tc)) \
		else tc
	var kb := view.figure_scale(view.grid.centre(bc))
	var ab := board.entity_layer.tower_anchor(bc)
	var box := board.entity_layer.barricade_box(bc)
	var bbox := Rect2(ab + (box.position - ab) * kb, box.size * kb)
	var kt := view.figure_scale(view.grid.centre(tc))
	var at := board.entity_layer.tower_anchor(tc)
	var plate := Rect2(at + EntityLayer.LETTER_PLATE.position * kt,
		EntityLayer.LETTER_PLATE.size * kt)
	var both := bbox.intersection(plate)
	assert_bool(both.has_area()).override_failure_message(
		"plate %s and box %s do not overlap" % [plate, bbox]).is_true()
	var p := both.get_center() + view.origin()
	assert_that(board.tower_at_screen(p)).is_equal(near)


func test_in_the_flat_view_the_pick_box_is_inside_its_own_tile() -> void:
	await _start()
	var board := _game.board
	var view := board.view
	for c: Vector2i in [TRUNK_EDGE, SHORT_MID, LONG_MID]:
		assert_int(_game.commands.build_barricade(c)).is_equal(R.OK)
	GameFixture.sync(_game)
	for c: Vector2i in [TRUNK_EDGE, SHORT_MID, LONG_MID]:
		var box := board.entity_layer.barricade_box(c)
		var inset := box.grow(-0.5)
		for corner: Vector2 in [inset.position, inset.end,
				Vector2(inset.position.x, inset.end.y), Vector2(inset.end.x, inset.position.y)]:
			assert_that(view.cell_at_screen(corner + view.origin())) \
				.override_failure_message("cell %s corner %s" % [c, corner]).is_equal(c)
		assert_that(board.tower_at_screen(box.get_center() + view.origin())).is_equal(c)
