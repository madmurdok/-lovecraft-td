class_name InitiatesPickerTest
extends ConfigTestBase
## LT-222 (LT-211 §4): the night tower picker shows a post row per crew kind that stands
## posts, and none for Initiates (`"post": false`). Config: the crew + rooms fixtures.

const CIRCLE := "summoning_circle"

var _vp: SubViewport
var _game: Game


func before_test() -> void:
	_vp = GameFixture.make_viewport(self)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _config() -> GameConfig:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string("res://tests/fixtures/crew_rooms.json"))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string("res://tests/fixtures/rooms_full.json"))
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func test_night_picker_has_no_post_row_for_initiates() -> void:
	var config := _config()
	_game = GameFixture.make_game(_vp, config, 7)
	await get_tree().process_frame
	_game.sim.state.gold = 10000
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.advance(0.0)
	assert_int(_game.sim.state.phase).is_equal(SimEnums.Phase.WAVE)
	var m := _game.sim.state.map
	var cell := Vector2i(-1, -1)
	for y in m.height:
		for x in m.width:
			if cell.x < 0 and m.is_buildable(Vector2i(x, y)) and not _game.sim.state.tower_at.has(Vector2i(x, y)):
				cell = Vector2i(x, y)
	_game._on_cell_clicked(cell)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_bool(_game.picker.visible).is_true()
	assert_bool(_game.picker.post_box.visible).is_true()
	var names: Array = _game.picker.post_box.get_children().map(func(n: Node) -> String: return n.name)
	assert_bool(names.has("Post_rifleman")).override_failure_message(str(names)).is_true()
	assert_bool(names.has("Post_" + CIRCLE)).override_failure_message(str(names)).is_false()
	assert_bool(config.crew.crews.has(CIRCLE)).is_true()  # the kind exists; only its row does not
