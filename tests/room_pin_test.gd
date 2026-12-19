class_name RoomPinTest
extends ConfigTestBase
## LT-256 (docs/design/LT-256-ship-rooms.md §4, §7 behaviours 3-4): the optional room field
## "pin" and the base screen's row order. Fixtures (tests/fixtures/rooms_full.json) stay without
## the pin; each test adds it by edit. Fixture: floors_base 3 (+1 per beam level), floor rooms
## sigil_room, watch_gallery (needs shooting_range), library (needs sigil_room). Frame-driven: 5x.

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


func _pin_gallery(d: Dictionary) -> void:
	(d["rooms"] as Dictionary)["watch_gallery"]["pin"] = "top"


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
		out.append(_screen.floor_buttons[i].text)
	return out


# --- 3. parse --------------------------------------------------------------------------------

func test_the_fixture_has_no_pin_and_loads_with_pin_empty() -> void:
	var r := _load(Callable())
	assert_bool(r.ok).is_true()
	for id: String in r.config.rooms.rooms:
		assert_str((r.config.rooms.rooms[id] as RoomsConfig.Room).pin).is_empty()


func test_pin_top_is_accepted_on_a_floor_room() -> void:
	var r := _pin_of("watch_gallery", "top")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_str((r.config.rooms.rooms["watch_gallery"] as RoomsConfig.Room).pin).is_equal("top")
	assert_str((r.config.rooms.rooms["library"] as RoomsConfig.Room).pin).is_empty()


func test_pin_on_an_annex_is_an_error_at_its_path() -> void:
	var r := _pin_of("boathouse", "top")
	assert_bool(r.ok).is_false()
	assert_str("\n".join(r.errors)).contains("rooms.boathouse.pin")


func test_pin_on_the_built_in_room_is_an_error_at_its_path() -> void:
	var r := _pin_of("keepers_quarters", "top")
	assert_bool(r.ok).is_false()
	assert_str("\n".join(r.errors)).contains("rooms.keepers_quarters.pin")


func test_any_other_pin_value_is_an_error_at_its_path() -> void:
	for bad: Variant in ["bottom", "TOP", "", 1, true]:
		var r := _pin_of("watch_gallery", bad)
		assert_bool(r.ok).override_failure_message("accepted " + str(bad)).is_false()
		assert_str("\n".join(r.errors)).contains("rooms.watch_gallery.pin")


# --- 4. base-screen rows ---------------------------------------------------------------------

func test_a_pinned_gallery_built_first_draws_on_the_top_unlocked_row() -> void:
	await _start(_pin_gallery)
	await _build("shooting_range")
	await _build("watch_gallery")
	assert_array(_rows(3)).is_equal(PackedStringArray(["+", "+", "Watch gallery"]))
	assert_str(_screen.floor_ids[2]).is_equal("watch_gallery")


func test_other_floors_fill_bottom_up_with_plus_between_and_the_beam_moves_the_gallery() -> void:
	await _start(_pin_gallery)
	await _build("shooting_range")
	await _build("watch_gallery")
	await _build("sigil_room")
	assert_array(_rows(3)).is_equal(PackedStringArray(["Sigil room", "+", "Watch gallery"]))
	await _build("library")
	assert_array(_rows(3)).is_equal(PackedStringArray(["Sigil room", "Library", "Watch gallery"]))
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)
	_game.advance(0.0)
	# the design's example (4 slots): rows 1 Sigil room, 2 Library, 3 "+", 4 Watch gallery
	assert_array(_rows(4)).is_equal(
		PackedStringArray(["Sigil room", "Library", "+", "Watch gallery"]))
	assert_str(_screen.floors_label.text).is_equal("Floors 3 of 4 used")


func test_clicking_the_pinned_row_selects_the_gallery() -> void:
	await _start(_pin_gallery)
	await _build("shooting_range")
	await _build("watch_gallery")
	_screen.floor_buttons[2].pressed.emit()
	assert_str(_screen.selected).is_equal("watch_gallery")


func test_without_a_pin_the_rows_are_in_build_order_from_the_bottom() -> void:
	await _start(Callable())
	await _build("shooting_range")
	await _build("watch_gallery")
	await _build("sigil_room")
	await _build("library")
	assert_array(_rows(3)).is_equal(PackedStringArray(["Watch gallery", "Sigil room", "Library"]))
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)
	_game.advance(0.0)
	assert_array(_rows(4)).is_equal(
		PackedStringArray(["Watch gallery", "Sigil room", "Library", "+"]))


func test_selling_the_gallery_frees_the_top_row() -> void:
	await _start(_pin_gallery)
	await _build("shooting_range")
	await _build("watch_gallery")
	await _build("sigil_room")
	assert_int(_game.commands.sell_room("watch_gallery")).is_equal(R.OK)
	_game.advance(0.0)
	assert_array(_rows(3)).is_equal(PackedStringArray(["Sigil room", "+", "+"]))
