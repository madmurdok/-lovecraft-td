class_name RoomRowsTest
extends ConfigTestBase
## LT-256 (docs/design/LT-256-ship-rooms.md §4, §7 behaviours 3-4), successor of room_pin_test
## after LT-290 (docs/design/LT-290-free-building.md §2, §14 Q3 A: the pin is gone, every room
## stands where the sim put it): the old `pin` key is refused readably, and the base screen's
## tower rows show each room in its slot. Fixture (tests/fixtures/rooms_full.json): scheme B
## slots, tower floors 2-4 open at L1, floor 5 at L2; slot "" takes the first free one in file
## order (tower floors first). Frame-driven: 5x.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7

var _vp: SubViewport
var _game: Game
var _screen: BaseScreen


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	_screen = null


func _load(rooms_fn: Callable) -> ConfigLoadResult:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	if rooms_fn.is_valid():
		edit(dir, "rooms.json", rooms_fn)
	return ConfigLoader.load_dir(dir)


func _pin_of(id: String, pin: Variant) -> ConfigLoadResult:
	return _load(func(d: Dictionary) -> void: (d["rooms"] as Dictionary)[id]["pin"] = pin)


func _start(rooms_fn: Callable) -> void:
	var r := _load(rooms_fn)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, SEED, PackedStringArray())
	await get_tree().process_frame
	_screen = _game.base_screen
	_game.sim.state.gold = 100000
	GameFixture.sync(_game)
	_game.open_base()


func _build(id: String) -> void:
	assert_int(_game.commands.build_room(id)).is_equal(R.OK)
	_game.advance(0.0)


## The visible text of floor rows 1..n, "+" for a free row.
func _rows(n: int) -> PackedStringArray:
	var out: PackedStringArray = []
	for i in n:
		out.append(_screen.slot_buttons["tower_%d" % (i + 2)].text)
	return out


# --- 3. parse --------------------------------------------------------------------------------

func test_the_fixture_loads_with_its_slots() -> void:
	var r := _load(Callable())
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_int(r.config.rooms.slots.size()).is_equal(17)


func test_an_old_pin_key_is_an_error_at_its_path() -> void:
	for id: String in ["watch_gallery", "boathouse", "keepers_quarters"]:
		var r := _pin_of(id, "top")
		assert_bool(r.ok).override_failure_message("accepted a pin on " + id).is_false()
		assert_str("\n".join(r.errors)).contains("rooms.%s.pin" % id)
		assert_str("\n".join(r.errors)).contains("LT-290")


# --- 4. base-screen rows ---------------------------------------------------------------------

func test_the_tower_rows_show_each_room_in_the_slot_the_sim_put_it_in() -> void:
	await _start(Callable())
	await _build("shooting_range")
	await _build("watch_gallery")
	await _build("sigil_room")
	await _build("library")  # the tower floors are full: the big house, lower left
	assert_array(_rows(3)).is_equal(
		PackedStringArray(["Shooting range", "Watch gallery", "Sigil room"]))
	assert_str(_game.snapshot.rooms["library"]).is_equal("big_1")
	assert_str(_screen.plan["big_1"]["room"]).is_equal("library")
	assert_str(_screen.floors_label.text).is_equal("Rooms 5 of 9 places")
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)
	_game.advance(0.0)
	assert_array(_rows(4)).is_equal(
		PackedStringArray(["Shooting range", "Watch gallery", "Sigil room", "+"]))
	assert_str(_screen.floors_label.text).is_equal("Rooms 5 of 13 places")


func test_clicking_a_room_row_selects_its_room() -> void:
	await _start(Callable())
	await _build("shooting_range")
	await _build("watch_gallery")
	_screen.slot_buttons["tower_3"].pressed.emit()
	assert_str(_screen.selected).is_equal("watch_gallery")


func test_selling_a_room_frees_only_its_row() -> void:
	await _start(Callable())
	await _build("shooting_range")
	await _build("watch_gallery")
	await _build("sigil_room")
	assert_int(_game.commands.sell_room("watch_gallery")).is_equal(R.OK)
	_game.advance(0.0)
	assert_array(_rows(3)).is_equal(PackedStringArray(["Shooting range", "+", "Sigil room"]))
