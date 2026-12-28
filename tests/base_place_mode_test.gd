class_name BasePlaceModeTest
extends ConfigTestBase
## LT-290 (docs/design/LT-290-free-building.md §6, §10 items 16-17): the base screen's place
## mode, the Esc order, the modes settling after a change under the screen, the info plate's
## texts and the closed groups' captions, in a running Game with the room table of
## tests/fixtures/rooms_full.json. Rules from the fixture (scheme B): at beam L1 the open
## places are the tower floors 1-4 (1 holds Keeper's quarters), the big house (4) and the water
## hut, 9 of 17; beam L2 adds tower floor 5 and the lean-to's 3 places; the cellars open at L3.
## Prices are read from the config, never assumed. Frame-driven (Esc goes through the
## viewport): run 5x in verify.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7
## The regular places open and empty at beam L1 (tower_1 holds the built-in room).
const L1_REGULAR := ["tower_2", "tower_3", "tower_4", "big_1", "big_2", "big_3", "big_4"]

var _vp: SubViewport
var _game: Game
var _screen: BaseScreen


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	_screen = null


func _config(rooms_fn := Callable()) -> GameConfig:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	if rooms_fn.is_valid():
		edit(dir, "rooms.json", rooms_fn)
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


## A running Game with the base screen open.
func _start(cfg: GameConfig = null) -> void:
	if cfg == null:
		cfg = _config()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())
	await get_tree().process_frame
	_screen = _game.base_screen
	_game.sim.state.gold = 100000
	GameFixture.sync(_game)
	_game.open_base()


func _cost(id: String) -> int:
	return _screen.ctx.config.rooms.rooms[id].cost


func _build_in(id: String, slot: String) -> void:
	assert_int(_game.commands.build_room(id, slot)).override_failure_message(
		"%s in %s" % [id, slot]).is_equal(R.OK)
	_game.advance(0.0)


func _esc() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	_vp.push_input(ev)
	await get_tree().process_frame
	ev = ev.duplicate()
	ev.pressed = false
	_vp.push_input(ev)
	await get_tree().process_frame


## The painted slots whose flat button shows "+" now.
func _lit() -> Array:
	var out := []
	for sid: String in BaseLayout.PAINTED:
		var b: Button = _screen.slot_buttons[sid]
		if b.visible and b.text == "+":
			out.append(sid)
	out.sort()
	return out


func _dimmed() -> Array:
	var out := []
	for c in _screen.dims.get_children():
		out.append(String(c.name).trim_prefix("Dim_"))
	out.sort()
	return out


static func _sorted(a: Array) -> Array:
	var out := a.duplicate()
	out.sort()
	return out


## Visible caption texts, slot id -> text.
func _captions() -> Dictionary:
	var out := {}
	for sid: String in _screen.captions:
		var l: Label = _screen.captions[sid]
		if l.visible:
			out[sid] = l.text
	return out


# --- one valid place builds at once (§6, behaviour 26) ---------------------------------------

func test_a_sea_room_row_builds_in_the_hut_at_once() -> void:
	await _start()
	var gold := _game.sim.state.gold
	_screen.build_rows["boathouse"].pressed.emit()
	assert_str(_screen.placing).is_equal("")
	assert_str(_game.sim.rooms_built().get("boathouse", "")).is_equal("hut")
	assert_int(_game.sim.state.gold).is_equal(gold - _cost("boathouse"))
	assert_str(_screen.selected).is_equal("boathouse")


func test_a_regular_room_with_one_free_place_builds_there_at_once() -> void:
	await _start()
	var fill := {"tower_2": "lamp_shed", "tower_3": "shooting_range", "tower_4": "sigil_room",
		"big_1": "library", "big_2": "powder_store", "big_4": "watch_gallery"}
	for sid: String in fill:
		_build_in(fill[sid], sid)
	_screen.build_rows["shrine"].pressed.emit()
	assert_str(_screen.placing).is_equal("")
	assert_str(_game.sim.rooms_built().get("shrine", "")).is_equal("big_3")
	assert_str(_screen.selected).is_equal("shrine")


## A row no place takes (needs missing) is greyed and its click does nothing.
func test_a_row_refused_everywhere_neither_builds_nor_enters_place_mode() -> void:
	await _start()
	assert_bool(_screen.build_rows["shrine"].disabled).is_true()
	_screen.build_rows["shrine"].pressed.emit()
	assert_str(_screen.placing).is_equal("")
	assert_bool(_game.sim.rooms_built().has("shrine")).is_false()


# --- place mode (§6, behaviour 27) -----------------------------------------------------------

func test_place_mode_lights_only_the_valid_places_and_dims_every_other_painted_one() -> void:
	await _start()
	_screen.build_rows["sigil_room"].pressed.emit()
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_array(_lit()).is_equal(_sorted(L1_REGULAR))
	assert_array(Array(_screen.places)).is_equal(L1_REGULAR)
	var rest := []
	for sid: String in BaseLayout.PAINTED:
		if not L1_REGULAR.has(sid):
			rest.append(sid)
	assert_array(_dimmed()).is_equal(_sorted(rest))  # the hut, the keeper, closed places
	# the view draws no "+" on the hut, which this room cannot take
	assert_str(_screen.view.plan["hut"]["show"]).is_equal(BaseLayout.FREE)
	assert_str(_screen.plan["hut"]["show"]).is_equal(BaseLayout.PLUS)
	assert_str(_screen.info_title.text).is_equal(
		"Choose a place for Sigil room (%s)" % TowerText.money(_cost("sigil_room")))
	assert_str(_screen.info_label.text).is_equal("Click a lit place. Esc to cancel.")
	# a dimmed place does nothing
	_screen.slot_buttons["hut"].pressed.emit()
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_bool(_game.sim.rooms_built().has("sigil_room")).is_false()
	# a lit place builds there, ends place mode and the dimming
	_screen.slot_buttons["big_4"].pressed.emit()
	assert_str(_game.sim.rooms_built().get("sigil_room", "")).is_equal("big_4")
	assert_str(_screen.placing).is_equal("")
	assert_array(_dimmed()).is_empty()
	assert_str(_screen.info_label.text).contains("Built today · Big house, upper right")


## A slot the painting has no place for gets a "Build in <name>" button in place mode.
func test_place_mode_offers_an_unpainted_place_as_an_overflow_button() -> void:
	await _start(_config(func(d: Dictionary) -> void:
		d["slots"]["shed_1"] = {"name": "Shed", "group": "shed"}))
	_screen.build_rows["sigil_room"].pressed.emit()
	var b := _screen.overflow_box.get_node_or_null("Place_shed_1") as Button
	assert_object(b).is_not_null()
	assert_str(b.text).is_equal("Build in Shed")
	b.pressed.emit()
	assert_str(_game.sim.rooms_built().get("sigil_room", "")).is_equal("shed_1")
	assert_bool(_screen.overflow_box.has_node("Place_shed_1")).is_false()
	assert_object(_screen.room_button("sigil_room")).is_not_null()  # Room_sigil_room now


# --- Esc order (§6 Keyboard, behaviour 30) ---------------------------------------------------

func test_esc_leaves_place_mode_first_and_the_screen_stays_open() -> void:
	await _start()
	_screen.build_rows["sigil_room"].pressed.emit()
	await _esc()
	assert_str(_screen.placing).is_equal("")
	assert_bool(_game.base_open()).is_true()
	assert_array(_dimmed()).is_empty()
	assert_bool(_game.sim.rooms_built().has("sigil_room")).is_false()
	await _esc()
	assert_bool(_game.base_open()).is_false()


func test_esc_clears_the_slot_filter_before_closing() -> void:
	await _start()
	_screen.slot_buttons["big_3"].pressed.emit()
	assert_str(_screen.filter).is_equal("big_3")
	await _esc()
	assert_str(_screen.filter).is_equal("")
	assert_bool(_game.base_open()).is_true()
	assert_str(_screen.build_title.text).is_equal("BUILD")
	await _esc()
	assert_bool(_game.base_open()).is_false()


## The three steps in the documented order when both modes are set.
func test_esc_order_is_place_mode_then_filter_then_close() -> void:
	await _start()
	_screen.filter = "big_3"
	_screen.placing = "sigil_room"
	_screen.refresh()
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_str(_screen.filter).is_equal("big_3")
	await _esc()
	assert_str(_screen.placing).is_equal("")
	assert_str(_screen.filter).is_equal("big_3")
	assert_bool(_game.base_open()).is_true()
	await _esc()
	assert_str(_screen.filter).is_equal("")
	assert_bool(_game.base_open()).is_true()
	await _esc()
	assert_bool(_game.base_open()).is_false()


# --- settling after a change under the screen (behaviour 29) ---------------------------------

func test_place_mode_ends_when_the_gold_is_spent() -> void:
	await _start()
	_game.sim.state.gold = _cost("sigil_room") + _cost("lamp_shed") - 1
	GameFixture.sync(_game)
	_screen.refresh()
	_screen.build_rows["sigil_room"].pressed.emit()
	assert_str(_screen.placing).is_equal("sigil_room")
	_build_in("lamp_shed", "big_1")  # what is left is below the Sigil room's price
	assert_str(_screen.placing).is_equal("")
	assert_array(Array(_screen.places)).is_empty()
	assert_array(_dimmed()).is_empty()
	assert_bool(_screen.build_rows["sigil_room"].disabled).is_true()


func test_a_place_taken_meanwhile_drops_out_and_place_mode_goes_on() -> void:
	await _start()
	_screen.build_rows["sigil_room"].pressed.emit()
	_build_in("lamp_shed", "big_1")
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_array(Array(_screen.places)).not_contains(["big_1"])
	assert_array(_lit()).not_contains(["big_1"])
	assert_array(_dimmed()).contains(["big_1"])
	assert_array(_lit()).contains(["big_2"])


func test_a_room_sold_meanwhile_lights_its_place() -> void:
	await _start()
	_build_in("lamp_shed", "big_1")
	_screen.build_rows["sigil_room"].pressed.emit()
	assert_array(_dimmed()).contains(["big_1"])
	assert_int(_game.commands.sell_room("lamp_shed")).is_equal(R.OK)
	_game.advance(0.0)
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_array(Array(_screen.places)).contains(["big_1"])
	assert_array(_lit()).contains(["big_1"])
	assert_array(_dimmed()).not_contains(["big_1"])


func test_a_filter_whose_place_is_filled_meanwhile_is_cleared() -> void:
	await _start()
	_screen.slot_buttons["big_3"].pressed.emit()
	assert_str(_screen.filter).is_equal("big_3")
	_build_in("lamp_shed", "big_3")
	assert_str(_screen.filter).is_equal("")
	assert_str(_screen.build_title.text).is_equal("BUILD")


func test_a_selected_room_sold_meanwhile_is_deselected() -> void:
	await _start()
	_build_in("lamp_shed", "big_1")
	_screen.select_room("lamp_shed")
	assert_int(_game.commands.sell_room("lamp_shed")).is_equal(R.OK)
	_game.advance(0.0)
	assert_str(_screen.selected).is_equal("")
	assert_bool(_screen.sell_button.visible).is_false()


## Selecting a room ends place mode and the filter (behaviour 31).
func test_selecting_a_room_ends_place_mode() -> void:
	await _start()
	_screen.build_rows["sigil_room"].pressed.emit()
	_screen.select_room("keepers_quarters")
	assert_str(_screen.placing).is_equal("")
	assert_array(_dimmed()).is_empty()
	assert_str(_screen.selected).is_equal("keepers_quarters")


# --- info plate texts (§6, behaviour 32) -----------------------------------------------------

func test_the_info_plate_of_a_filtered_place_counts_the_open_places_and_the_next_beam() -> void:
	await _start()
	_screen.slot_buttons["big_3"].pressed.emit()
	assert_str(_screen.info_title.text).is_equal("Big house, upper left")
	assert_str(_screen.info_label.text).contains("Pick a room below")  # LT-292 §4.3: the list
	assert_str(_screen.info_label.text).contains("Places open now: 9 of 17")
	assert_str(_screen.info_label.text).contains("Beam L2: +4 places")
	assert_bool(_screen.sell_button.visible).is_false()


func test_the_info_plate_names_the_place_of_a_built_in_and_a_bought_room() -> void:
	await _start()
	_screen.select_room("keepers_quarters")
	assert_str(_screen.info_title.text).is_equal("Keeper's quarters")
	assert_str(_screen.info_label.text).contains("Built in · Ground floor")
	_build_in("lamp_shed", "big_2")
	_screen.select_room("lamp_shed")
	assert_str(_screen.info_label.text).contains("Built today · Big house, lower right")
	_game.sim.on_dawn(1)
	GameFixture.sync(_game)
	_screen.refresh()
	assert_str(_screen.info_label.text).contains("Permanent · Big house, lower right")


func test_with_nothing_chosen_the_info_plate_shows_the_hint() -> void:
	await _start()
	assert_str(_screen.info_title.text).is_equal("")
	# LT-292 §3 L2: the hint, then the open places
	assert_str(_screen.info_label.text).starts_with(BaseScreen.HINT_TEXT + "\n")
	assert_str(_screen.info_label.text).contains("Places open now: 9 of 17")


# --- closed groups (§6, behaviours 33-34) ----------------------------------------------------

func test_each_closed_group_has_one_caption_with_its_beam_and_one_padlock() -> void:
	await _start()
	var caps := _captions()
	var lean := caps.keys().filter(func(s: String) -> bool: return caps[s] == "Lean-to: beam L2")
	var cellars := caps.keys().filter(func(s: String) -> bool: return caps[s] == "Cellars: beam L3")
	assert_array(lean).has_size(1)
	assert_array(cellars).has_size(1)
	assert_bool(String(lean[0]).begins_with("lean_")).is_true()
	assert_bool(String(cellars[0]).begins_with("under_")).is_true()
	# no other caption on a closed house or cellar place; the open big house has none
	for sid: String in caps:
		if sid.begins_with("lean_") or sid.begins_with("under_") or sid.begins_with("big_"):
			assert_bool(lean.has(sid) or cellars.has(sid)).override_failure_message(
				"extra caption on %s: %s" % [sid, caps[sid]]).is_true()
	# the view's padlocks sit on the same slots
	assert_array(_sorted(_screen.view.locks.keys())).is_equal(_sorted([lean[0], cellars[0]]))
	# beam L2 opens the lean-to: its caption and padlock go, the cellars keep theirs
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)
	_game.advance(0.0)
	caps = _captions()
	assert_array(caps.values()).not_contains(["Lean-to: beam L2"])
	assert_array(_screen.view.locks.keys()).is_equal([cellars[0]])
	assert_str(caps.get(cellars[0], "")).is_equal("Cellars: beam L3")


# --- LT-292 §4.3: Cancel in the card (S9 behaviour 8) ---------------------------------------

## Cancel shows only in place mode; a press ends place mode (Esc's first step), the filter and
## the open screen stay.
func test_cancel_shows_only_in_place_mode_and_ends_it_keeping_the_filter_and_the_screen() -> void:
	await _start()
	assert_bool(_screen.cancel_button.visible).is_false()
	_screen.slot_buttons["big_3"].pressed.emit()
	assert_bool(_screen.cancel_button.visible).is_false()  # a filter alone: no Cancel
	_screen.placing = "sigil_room"
	_screen.refresh()
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_bool(_screen.cancel_button.visible).is_true()
	assert_str(_screen.cancel_button.text).is_equal("Cancel")
	_screen.cancel_button.pressed.emit()
	assert_str(_screen.placing).is_equal("")
	assert_array(_dimmed()).is_empty()
	assert_str(_screen.filter).is_equal("big_3")
	assert_bool(_game.base_open()).is_true()
	assert_bool(_screen.cancel_button.visible).is_false()
	assert_bool(_game.sim.rooms_built().has("sigil_room")).is_false()
	_screen.select_room("keepers_quarters")
	assert_bool(_screen.cancel_button.visible).is_false()
