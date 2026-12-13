class_name BoardHeightGameTest
extends GdUnitTestSuite
## LT-163 (docs/design/LT-149-art-direction.md §4.4, §7 F4) through a running b2 Game: the
## tower letter plate and a flyer's body are picked where they are drawn (lifted by the
## surface / the flight height, not at the y = 0 point), and a shot's body end meets a flyer
## at flight_h, a ground target on its surface. No pixels: geometry and effect dicts.

const EPS := Vector2(1e-3, 1e-3)

var _vp: SubViewport
var _game: Game
var _config: GameConfig


## LT-236: on the v2 board (maps/two_front_s1) the game shipped before spit_01: the LT-163
## lift is TerraceBuilder.H on a v2 raised cell; v3 levels are board_heights_v3_test's.
func before_test() -> void:
	var r := GameFixture.v2_board_config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, _config, 7, PackedStringArray())
	await get_tree().process_frame
	_game.sim.state.gold = 10000


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


## The n-th buildable (raised) cell of the running map.
func _land(n := 0) -> Vector2i:
	var m := _game.sim.state.map
	var seen := 0
	for y in m.height:
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				if seen == n:
					return Vector2i(x, y)
				seen += 1
	return Vector2i(-1, -1)


## A cell that is neither buildable nor path: open water (height 0).
func _sea() -> Vector2i:
	var m := _game.sim.state.map
	for y in m.height:
		for x in m.width:
			if m.kind_at(Vector2i(x, y)) == MapDef.Kind.WATER:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _enemy(def_id: String, at: Vector2) -> int:
	var id := _game.sim.spawn_enemy(def_id)
	GameFixture.sync(_game)
	_game.board.last_pos.clear()
	_game.board.last_pos[id] = at
	return id


func _reach(at: Vector2) -> float:
	var view := _game.board.view
	return maxf(view.cells_to_px(Board.PICK_RADIUS) * view.figure_scale(at), Board.PICK_FLOOR_PX)


# --- picking follows the drawn anchors ------------------------------------------------------------

func test_a_tower_plate_is_picked_where_it_is_drawn_on_the_raised_top() -> void:
	var cell := _land(0)
	assert_int(_game.commands.build("rifleman", cell) as int).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	var board := _game.board
	# LT-213: the letter plate is the marker of a tower without art (a card picks by its box)
	board.entity_layer.art = BuildingArt.new("res://tests/no_building_art")
	var view := board.view
	var o := view.origin()
	var centre := view.grid.centre(cell)
	var k := view.figure_scale(centre)
	var plate := EntityLayer.LETTER_PLATE
	var lifted := board.entity_layer.tower_anchor(cell)
	assert_vector(lifted).is_equal(view.project(centre, TerraceBuilder.H))
	var flat := view.project(centre)
	assert_float(flat.y - lifted.y).is_greater(2.0)
	# one px under the lifted plate's top edge: inside it, above the y = 0 plate's top edge
	var click := o + lifted + plate.position * k + Vector2(plate.size.x * k * 0.5, 1.0)
	assert_bool(Rect2(flat + plate.position * k, plate.size * k).has_point(click - o)).is_false()
	assert_vector(Vector2(board.tower_at_screen(click))).is_equal(Vector2(cell))
	# one px above the y = 0 plate's bottom edge: inside that, below the lifted plate
	var low := o + flat + plate.position * k + Vector2(plate.size.x * k * 0.5, plate.size.y * k - 1.0)
	assert_bool(Rect2(lifted + plate.position * k, plate.size * k).has_point(low - o)).is_false()
	assert_vector(Vector2(board.tower_at_screen(low))).is_equal(Vector2(BoardView.OFF_BOARD))


func test_a_flyer_is_picked_at_its_altitude_not_on_the_ground_below_it() -> void:
	var sea := _sea()
	var at := _game.board.view.grid.centre(sea)
	var id := _enemy("night_gaunt", at)
	var board := _game.board
	var view := board.view
	var o := view.origin()
	var air := view.project(at, view.flight_h())
	assert_vector(board.entity_layer.figure_anchor(at, true)).is_equal_approx(air, EPS)
	assert_float(view.project(at).y - air.y).is_greater(2.0)
	var r := _reach(at)
	assert_int(board.enemy_at_screen(o + air)).is_equal(id)
	assert_int(board.enemy_at_screen(o + air + Vector2(0, -0.9 * r))).is_equal(id)
	# at the ground point below it (past the reach of the flyer, within the reach of a walker)
	assert_int(board.enemy_at_screen(o + view.project(at) + Vector2(0, 0.9 * r))).is_equal(0)


# --- shot ends --------------------------------------------------------------------------------

func _shoot(cell: Vector2i, target: int, hits: Array, to: Vector2, miss := false) -> Dictionary:
	assert_int(_game.commands.build("rifleman", cell) as int) \
		.is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	var t := _game.sim.tower_by_id(_game.sim.state.tower_at[cell])
	var ev := SimEvent.new(SimEvent.Type.SHOT, 0, t.id, {"def": t.def.id,
		"target": target, "hits": hits, "to": to, "miss": miss, "astray": false})
	_game.board.on_event(ev)
	return _game.board.fx_layer.effects.back()


func test_a_shot_at_a_live_flyer_ends_at_flight_height_and_at_a_walker_on_its_surface() -> void:
	var land := _land(0)
	var at := _game.board.view.grid.centre(land)
	var fly := _enemy("night_gaunt", at)
	var walker := _game.sim.spawn_enemy("cultist")
	GameFixture.sync(_game)
	_game.board.last_pos.clear()  # nothing drawn yet: the shot must read the defs
	_game.board.last_air.clear()
	var view := _game.board.view
	var fxl := _game.board.fx_layer
	var fx := _shoot(_land(1), fly, [fly], at)
	assert_array(fx["hit_air"]).is_equal([true])
	assert_bool(fx["target_air"]).is_true()
	assert_vector(fxl._body_end(at, FxLayer._air(fx))).is_equal_approx(view.project(at, view.flight_h()), EPS)
	var fx2 := _shoot(_land(2), walker, [walker], at)
	assert_array(fx2["hit_air"]).is_equal([false])
	assert_bool(fx2["target_air"]).is_false()
	assert_vector(fxl._body_end(at, FxLayer._air(fx2))).is_equal(view.on_surface(at))
	assert_float(view.on_surface(at).distance_to(view.project(at))).is_greater(1.0)


func test_a_shot_that_killed_a_flyer_still_ends_at_flight_height() -> void:
	var at := _game.board.view.grid.centre(_land(0))
	var gone := 987654  # not in the snapshot: killed by this very shot, drawn as a flyer
	_game.board.last_pos[gone] = at
	_game.board.last_air[gone] = true
	var view := _game.board.view
	var fx := _shoot(_land(1), gone, [gone], at)
	assert_array(fx["hit_air"]).is_equal([true])
	assert_vector(_game.board.fx_layer._body_end(at, FxLayer._air(fx))) \
		.is_equal_approx(view.project(at, view.flight_h()), EPS)
	# one drawn as a walker (in last_pos only) ends on the surface
	var gone2 := 987655
	_game.board.last_pos[gone2] = at
	var fx2 := _shoot(_land(2), gone2, [gone2], at)
	assert_array(fx2["hit_air"]).is_equal([false])


func test_a_tracer_miss_at_a_flyer_ends_at_flight_height_and_at_a_walker_on_the_surface() -> void:
	var at := _game.board.view.grid.centre(_land(0))
	var fly := _enemy("night_gaunt", at)
	var view := _game.board.view
	var fxl := _game.board.fx_layer
	var fx := _shoot(_land(1), fly, [], at, true)
	assert_str(fx["kind"]).is_equal("tracer")
	assert_bool(fx["miss"]).is_true()
	assert_bool(fx["target_air"]).is_true()
	var end: Vector2 = fx["end"]
	assert_vector(fxl._body_end(end, FxLayer._air(fx) or fx["target_air"])) \
		.is_equal_approx(view.project(end, view.flight_h()), EPS)
	var walker := _game.sim.spawn_enemy("cultist")
	GameFixture.sync(_game)
	var fx2 := _shoot(_land(2), walker, [], at, true)
	assert_bool(fx2["miss"]).is_true()
	assert_bool(fx2["target_air"]).is_false()
	var end2: Vector2 = fx2["end"]
	assert_vector(fxl._body_end(end2, FxLayer._air(fx2) or fx2["target_air"])) \
		.is_equal(view.on_surface(end2))
