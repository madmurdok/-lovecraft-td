class_name PlinthBatchTest
extends GdUnitTestSuite
## LT-260 option A: the batched plinths of EntityLayer (_draw_plinths): one batch for all
## towers, far to near, rebuilt only when the camera or a plinth's cell / colours change,
## night gain on faces and top but not on the rim. _draw_plinths is called directly on the
## game's real entity layer with the game's snapshot (no frame wait between the calls of one
## test, so the layer's own draw cannot interleave); plinth_batch_rebuilds counts the rebuilds.

const ART_DIR := "res://tests/fixtures/buildings"
const RIFLE := "rifleman"

var _vp: SubViewport
var _game: Game
var _el: EntityLayer


func before_test() -> void:
	var r := GameFixture.v2_board_config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7, PackedStringArray())
	await get_tree().process_frame
	_game.sim.state.gold = 100000
	_el = _game.board.entity_layer
	_el.art = BuildingArt.new(ART_DIR)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	_el = null


func _land(n: int) -> Vector2i:
	var m := _game.sim.state.map
	var seen := 0
	for y in m.height:
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				if seen == n:
					return Vector2i(x, y)
				seen += 1
	return Vector2i(-1, -1)


func _build(cell: Vector2i) -> TowerRecord:
	assert_int(_game.commands.build(RIFLE, cell) as int).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	for t in _game.snapshot.towers:
		if t.cell == cell:
			return t
	return null


## One batch draw of the current snapshot, by day (no gain) unless `night` is set.
func _draw(night := false) -> void:
	_el._tint = night
	_el._draw_plinths(_game.snapshot)
	_el._tint = false


func _rebuilds_after_a_still_draw() -> int:
	_draw()
	return _el.plinth_batch_rebuilds


# --- one batch, far to near -----------------------------------------------------------------

func test_n_towers_make_one_batch_in_far_to_near_order() -> void:
	var cells: Array[Vector2i] = [_land(0), _land(3), _land(6), _land(9), _land(12)]
	for c in cells:
		_build(c)
	_draw()
	assert_int(_el.plinth_batch_cells.size()).is_equal(cells.size())
	# one array, one colour per vertex: the batch is a single triangle array
	assert_int(_el._pb_base.size()).is_equal(_el._pb_points.size())
	var depth := {}
	for t in _game.snapshot.towers:
		depth[t.cell] = _game.board.view.depth(t.centre)
	var last := -INF
	for c in _el.plinth_batch_cells:
		assert_bool(depth[c] >= last).is_true()  # farther first (figure_before's order)
		last = depth[c]
	for i in cells.size():
		var faces := _el.plinth_faces(_el.plinth_batch_cells[i]).size()
		assert_int(_el.plinth_batch_counts[i]).is_equal(faces + 1)


func test_the_batch_is_empty_with_no_plinth_towers() -> void:
	_draw()
	assert_int(_el.plinth_batch_cells.size()).is_equal(0)
	assert_int(_el._pb_points.size()).is_equal(0)


# --- the cache: when it rebuilds -----------------------------------------------------------

func test_a_still_frame_does_not_rebuild_the_batch() -> void:
	_build(_land(0))
	_build(_land(3))
	var n := _rebuilds_after_a_still_draw()
	_draw()
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n)


func test_a_pan_rebuilds_the_batch_once_with_moved_points() -> void:
	_build(_land(0))
	var n := _rebuilds_after_a_still_draw()
	var before := _el._pb_points.duplicate()
	var view := _game.board.view
	view.set_target(view.proj.target + Vector2(0.5, 0), view.proj.distance)
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)
	assert_bool(_el._pb_points == before).is_false()
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)


func test_a_zoom_rebuilds_the_batch_once_with_moved_points() -> void:
	_build(_land(0))
	var n := _rebuilds_after_a_still_draw()
	var before := _el._pb_points.duplicate()
	var view := _game.board.view
	view.set_target(view.proj.target, view.proj.distance / 1.5)
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)
	assert_bool(_el._pb_points == before).is_false()


func test_a_disabled_tower_rebuilds_with_darker_colours() -> void:
	var t := _build(_land(0))
	var n := _rebuilds_after_a_still_draw()
	var before := _el._pb_base.duplicate()
	t.disabled = true
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)
	assert_bool(_el._pb_base == before).is_false()
	t.disabled = false
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 2)
	assert_bool(_el._pb_base == before).is_true()


func test_a_lit_and_a_shadowed_flip_rebuild_the_batch() -> void:
	var t := _build(_land(0))
	var n := _rebuilds_after_a_still_draw()
	var plain := _el._pb_base.duplicate()
	t.lit = true
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)
	var lit := _el._pb_base.duplicate()
	assert_bool(lit == plain).is_false()
	t.lit = false
	t.shadowed = true
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 2)
	assert_bool(_el._pb_base == lit).is_false()
	assert_bool(_el._pb_base == plain).is_false()


func test_a_build_preview_tint_rebuilds_the_batch() -> void:
	# the tint a selected light / shadow cast gives a covered tower (overlay_layer.preview_cast)
	var t := _build(_land(0))
	var n := _rebuilds_after_a_still_draw()
	var plain := _el._pb_base.duplicate()
	var preview := ["light"]
	var ov := _game.board.overlay_layer
	# the spy: the colours read the layer's preview_cast, so the batch must follow it
	var layer := PreviewLayer.new(preview)
	layer.board = _game.board
	auto_free(layer)
	_game.board.overlay_layer = layer
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)
	assert_bool(_el._pb_base == plain).is_false()
	preview[0] = ""
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 2)
	assert_bool(_el._pb_base == plain).is_true()
	_game.board.overlay_layer = ov
	assert_object(t).is_not_null()


class PreviewLayer:
	extends OverlayLayer
	var cast: Array

	func _init(c: Array) -> void:
		cast = c

	func preview_cast(_t: TowerRecord) -> String:
		return cast[0]


func test_selling_removes_the_plinth_and_the_last_sale_empties_the_batch() -> void:
	var a := _build(_land(0))
	var b := _build(_land(3))
	var n := _rebuilds_after_a_still_draw()
	assert_int(_el.plinth_batch_cells.size()).is_equal(2)
	assert_int(_game.commands.sell(a.id) as int).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 1)
	assert_array(_el.plinth_batch_cells).is_equal([b.cell])
	assert_int(_game.commands.sell(b.id) as int).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	_draw()
	assert_int(_el.plinth_batch_rebuilds).is_equal(n + 2)
	assert_int(_el.plinth_batch_cells.size()).is_equal(0)
	assert_int(_el._pb_points.size()).is_equal(0)


# --- night ---

## A light that doubles every colour's rgb everywhere (the fixture board has no lamp lit).
class DoubleLight:
	extends FigureLight

	func gain(_p: Vector2) -> Color:
		return Color(2, 2, 2, 1)


func test_night_gains_faces_and_top_but_not_the_rim() -> void:
	_build(_land(0))
	_el.figure_light = DoubleLight.new()
	_el._tint = true
	_el._draw_plinths(_game.snapshot)
	_el._tint = false
	var gained := false
	for i in _el._pb_base.size():
		if _el._pb_owner[i] < 0:
			assert_bool(_el._pb_colors[i] == _el._pb_base[i]).is_true()
		elif not _el._pb_colors[i].is_equal_approx(_el._pb_base[i]):
			gained = true
	assert_bool(gained).override_failure_message("night changed no face / top colour").is_true()


func test_by_day_the_base_colours_are_drawn_as_they_are_and_night_does_not_rebuild() -> void:
	_build(_land(0))
	var n := _rebuilds_after_a_still_draw()
	_el.figure_light = DoubleLight.new()
	_el._tint = true
	_el._draw_plinths(_game.snapshot)
	_el._tint = false
	assert_int(_el.plinth_batch_rebuilds).is_equal(n)  # only the colours are re-gained
