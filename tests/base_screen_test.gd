class_name BaseScreenTest
extends ConfigTestBase
## LT-223 S9 (docs/design/LT-223-base-screen.md §1-§3, §8; LT-211 §3.1/§7): the base screen in a
## running Game with the room table of tests/fixtures/rooms_full.json (data/rooms.json is not
## shipped; owner: rooms stay off in the release). Expected texts and numbers come from the spec
## and the fixture: floors_base 3 + 1 per beam level (3 beam levels -> 5 floor rows), Sigil room
## $80, Library $100, Boathouse $60, same_day_refund_ratio 1.0. Frame-driven: run 5x.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
## LT-222: the shipped crew.json plus the Initiates row the fixture's Ritual chamber needs.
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


## A running Game. `rooms` false = the shipped data (no rooms.json). `economy_fn` edits
## economy.json's root.
func _start(rooms := true, economy_fn := Callable()) -> void:
	var cfg: GameConfig
	if rooms:
		var dir := make_dir()
		write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
		write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
		if economy_fn.is_valid():
			edit(dir, "economy.json", economy_fn)
		var r := ConfigLoader.load_dir(dir)
		assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
		cfg = r.config
	else:
		var r := ConfigLoader.load_dir("res://data")
		assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
		cfg = r.config
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())
	await get_tree().process_frame
	_screen = _game.base_screen
	_game.sim.state.gold = 100000
	GameFixture.sync(_game)


func _build(id: String) -> void:
	assert_int(_game.commands.build_room(id)).is_equal(R.OK)
	_game.advance(0.0)


func _key(code: Key, pressed := true) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	_vp.push_input(ev)
	await get_tree().process_frame


func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(R.OK)
	_game.sim.step()
	_game.advance(0.0)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.WAVE)


func _lighthouse_cell() -> Vector2i:
	return _game.snapshot.map.lighthouse_cells()[0]


func _buildable_cell() -> Vector2i:
	var m := _game.sim.state.map
	var band := m.band_cells()
	for c in m.grid.cells():
		if m.is_buildable(c) and not band.has(c):
			return c
	return Vector2i(-1, -1)


func _row(id: String) -> String:
	return _screen.build_rows[id].text


# --- open and close ----------------------------------------------------------------------------

func test_the_screen_exists_only_with_rooms_on_and_starts_hidden() -> void:
	await _start(false)
	assert_object(_game.base_screen).is_null()
	assert_object(_game.hud.base_button).is_null()
	assert_bool(_game.base_open()).is_false()
	await _start()
	assert_object(_screen).is_not_null()
	assert_bool(_screen.visible).is_false()
	assert_bool(_game.base_open()).is_false()


func test_the_footer_button_opens_the_base_by_day_and_is_disabled_by_night() -> void:
	await _start()
	var b := _game.hud.base_button
	assert_str(b.text).is_equal("Base")
	assert_bool(b.disabled).is_false()
	b.pressed.emit()
	assert_bool(_game.base_open()).is_true()
	_game.close_base()
	await _night()
	assert_bool(b.disabled).is_true()


func test_back_button_closes_the_screen() -> void:
	await _start()
	_game.open_base()
	assert_bool(_screen.visible).is_true()
	(_screen.get_node("BackButton") as Button).pressed.emit()
	assert_bool(_screen.visible).is_false()


func test_b_toggles_and_escape_closes() -> void:
	await _start()
	await _key(KEY_B)
	assert_bool(_game.base_open()).is_true()
	await _key(KEY_B, false)
	await _key(KEY_B)
	assert_bool(_game.base_open()).is_false()
	_game.open_base()
	await _key(KEY_ESCAPE)
	assert_bool(_game.base_open()).is_false()


func test_b_does_nothing_by_night() -> void:
	await _start()
	await _night()
	await _key(KEY_B)
	assert_bool(_game.base_open()).is_false()
	_game.open_base()
	assert_bool(_game.base_open()).is_false()


func test_the_wave_start_closes_the_open_base() -> void:
	await _start()
	_game.open_base()
	assert_bool(_game.base_open()).is_true()
	await _night()
	assert_bool(_game.base_open()).is_false()
	assert_bool(_game.board.visible).is_true()


func test_the_outcome_closes_the_open_base_and_blocks_reopening() -> void:
	await _start()
	_game.open_base()
	# the way the sim ends a run: the outcome in the state, then the OUTCOME event
	_game.sim.state.outcome = SimEnums.Outcome.LOST
	_game.sim.get("_ctx").emit(SimEvent.Type.OUTCOME, 0, {"result": "lost"})
	GameFixture.sync(_game)
	_game.advance(0.0)
	assert_int(_game.snapshot.outcome).is_not_equal(SimEnums.Outcome.NONE)
	assert_bool(_game.base_open()).is_false()
	_game.open_base()
	assert_bool(_game.base_open()).is_false()


func test_while_open_the_board_is_hidden_and_takes_no_input_and_comes_back() -> void:
	await _start()
	assert_bool(_game.board.visible).is_true()
	assert_bool(_game.board.is_processing_unhandled_input()).is_true()
	assert_bool(_game.board.is_processing_unhandled_key_input()).is_true()
	_game.open_base()
	assert_bool(_game.board.visible).is_false()
	assert_bool(_game.board_3d.visible).is_false()
	assert_bool(_game.side_panel.visible).is_false()
	assert_bool(_game.board.is_processing_unhandled_input()).is_false()
	assert_bool(_game.board.is_processing_unhandled_key_input()).is_false()
	_game.close_base()
	assert_bool(_game.board.visible).is_true()
	assert_bool(_game.board_3d.visible).is_true()
	assert_bool(_game.board.is_processing_unhandled_input()).is_true()
	assert_bool(_game.board.is_processing_unhandled_key_input()).is_true()


func test_opening_the_base_releases_held_camera_keys() -> void:
	await _start()
	await _key(KEY_W)
	var held: Dictionary = _game.board.camera.get("_held")
	assert_bool(held.is_empty()).override_failure_message("W press did not reach the camera") \
		.is_false()
	_game.open_base()
	assert_bool((_game.board.camera.get("_held") as Dictionary).is_empty()).is_true()


# --- who opens it ------------------------------------------------------------------------------

func test_a_lighthouse_click_with_rooms_on_opens_the_base_not_the_old_panel() -> void:
	await _start()
	_game._on_cell_clicked(_lighthouse_cell())
	assert_bool(_game.base_open()).is_true()
	assert_bool(_game.lighthouse_panel.visible).is_false()


func test_a_lighthouse_click_with_rooms_off_opens_the_old_panel() -> void:
	await _start(false)
	_game._on_cell_clicked(_lighthouse_cell())
	assert_bool(_game.lighthouse_panel.visible).is_true()
	assert_bool(_game.base_open()).is_false()


func test_a_lighthouse_click_by_night_opens_the_old_panel() -> void:
	await _start()
	await _night()
	_game._on_cell_clicked(_lighthouse_cell())
	assert_bool(_game.base_open()).is_false()
	assert_bool(_game.lighthouse_panel.visible).is_true()


func test_the_crew_button_opens_the_base_at_people_by_day() -> void:
	await _start()
	_game.open_crew_panel()
	assert_bool(_game.base_open()).is_true()
	assert_bool(_screen.at_people).is_true()
	assert_bool(_game.crew_panel.visible).is_false()


func test_beam_upgrade_and_oil_live_inside_the_base() -> void:
	await _start()
	_game.open_base()
	assert_bool(_screen.lighthouse.visible).is_true()
	assert_bool(_screen.lighthouse.embedded).is_true()
	var level := _game.snapshot.lighthouse_level
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)
	_game.advance(0.0)
	assert_int(_game.snapshot.lighthouse_level).is_equal(level + 1)
	assert_str(_screen.floors_label.text).is_equal("Floors 0 of %d used" % (3 + level + 1))


# --- floors ------------------------------------------------------------------------------------

func test_floor_rows_are_plus_while_free_and_locked_above_the_slots() -> void:
	await _start()
	_game.open_base()
	assert_int(_screen.floor_buttons.size()).is_equal(5)
	assert_str(_screen.floors_label.text).is_equal("Floors 0 of 3 used")
	for i in 3:
		assert_str(_screen.floor_buttons[i].text).is_equal("+")
		assert_bool(_screen.floor_buttons[i].disabled).is_false()
	assert_str(_screen.floor_buttons[3].text).is_equal("[4]")
	assert_bool(_screen.floor_buttons[3].disabled).is_true()
	assert_str(_screen.floor_notes[3].text).is_equal("locked: beam L2")
	assert_str(_screen.floor_buttons[4].text).is_equal("[5]")
	assert_str(_screen.floor_notes[4].text).is_equal("locked: beam L3")


func test_a_built_floor_room_fills_the_lowest_row_and_the_count_follows() -> void:
	await _start()
	_game.open_base()
	await _build("sigil_room")
	assert_str(_screen.floor_buttons[0].text).is_equal("Sigil room")
	assert_str(_screen.floor_ids[0]).is_equal("sigil_room")
	assert_str(_screen.floor_buttons[1].text).is_equal("+")
	assert_str(_screen.floors_label.text).is_equal("Floors 1 of 3 used")
	assert_bool(_screen.build_rows["sigil_room"].visible).is_false()  # built: off the list


func test_ground_row_shows_the_built_in_room_and_it_has_no_sell() -> void:
	await _start()
	_game.open_base()
	assert_str(_screen.ground_button.text).is_equal("Keeper's quarters")
	_screen.ground_button.pressed.emit()
	assert_str(_screen.selected).is_equal("keepers_quarters")
	assert_bool(_screen.sell_button.visible).is_false()
	assert_str(_screen.info_label.text).contains("Built in")


func test_plus_filters_the_build_list_to_floor_rooms_and_show_all_clears_it() -> void:
	await _start()
	_game.open_base()
	assert_bool(_screen.build_rows["boathouse"].visible).is_true()
	assert_bool(_screen.show_all_button.visible).is_false()
	_screen.floor_buttons[0].pressed.emit()
	assert_str(_screen.filter).is_equal("floor")
	assert_bool(_screen.build_rows["sigil_room"].visible).is_true()
	assert_bool(_screen.build_rows["boathouse"].visible).is_false()  # an annex
	assert_bool(_screen.show_all_button.visible).is_true()
	_screen.show_all_button.pressed.emit()
	assert_str(_screen.filter).is_equal("")
	assert_bool(_screen.build_rows["boathouse"].visible).is_true()
	assert_bool(_screen.show_all_button.visible).is_false()


# --- build list refusals -----------------------------------------------------------------------

func test_needs_refusal_text_and_disabled_row() -> void:
	await _start()
	_game.open_base()
	assert_bool(_screen.build_rows["shrine"].disabled).is_true()
	assert_str(_row("shrine")).contains("Needs: Sigil room")
	assert_str(_row("watch_gallery")).contains("Needs: Shooting range")
	assert_bool(_screen.build_rows["boathouse"].disabled).is_false()
	assert_str(_row("boathouse")).contains("Boathouse").contains("$60").contains("SEA")


func test_a_free_floor_exists_while_the_gallery_waits_for_the_range() -> void:
	# acceptance screenshot 1: an empty "+" floor and the gallery greyed with its Needs
	await _start()
	_game.open_base()
	await _build("sigil_room")
	assert_str(_screen.floor_buttons[1].text).is_equal("+")
	assert_str(_row("watch_gallery")).contains("Needs: Shooting range")
	assert_str(_row("watch_gallery")).not_contains("No free floor")


func test_no_free_floor_when_every_floor_is_used() -> void:
	# acceptance screenshot 2: the floors full, the gallery greyed with "No free floor"
	await _start()
	_game.open_base()
	await _build("shooting_range")
	await _build("sigil_room")
	await _build("library")
	await _build("ritual_chamber")
	assert_str(_screen.floors_label.text).is_equal("Floors 3 of 3 used")
	for i in 3:
		assert_str(_screen.floor_buttons[i].text).is_not_equal("+")
	assert_bool(_screen.build_rows["watch_gallery"].disabled).is_true()
	assert_str(_row("watch_gallery")).contains("No free floor")
	assert_str(_row("watch_gallery")).not_contains("Needs")


func test_not_enough_gold_text() -> void:
	await _start()
	_game.sim.state.gold = 0
	GameFixture.sync(_game)
	_game.open_base()
	assert_bool(_screen.build_rows["boathouse"].disabled).is_true()
	assert_str(_row("boathouse")).contains("Not enough gold")
	# needs outranks gold
	assert_str(_row("shrine")).contains("Needs: Sigil room")


func test_clicking_a_build_row_builds_the_room_and_selects_it() -> void:
	await _start()
	_game.open_base()
	var gold := _game.sim.state.gold
	_screen.build_rows["sigil_room"].pressed.emit()
	assert_bool(_game.sim.rooms_built().has("sigil_room")).is_true()
	assert_int(_game.sim.state.gold).is_equal(gold - 80)
	assert_str(_screen.selected).is_equal("sigil_room")
	assert_str(_screen.info_label.text).contains("Built today")


# --- sell --------------------------------------------------------------------------------------

func test_sell_button_is_enabled_with_the_refund_for_a_room_built_today() -> void:
	await _start()
	_game.open_base()
	await _build("sigil_room")
	_screen.select_room("sigil_room")
	assert_bool(_screen.sell_button.visible).is_true()
	assert_bool(_screen.sell_button.disabled).is_false()
	assert_str(_screen.sell_button.text).is_equal("Sell (+$80)")


func test_sell_label_shows_the_real_refund_not_the_price() -> void:
	await _start(true, func(root: Dictionary) -> void: root["same_day_refund_ratio"] = 0.5)
	_game.open_base()
	await _build("shooting_range")  # cost 80
	_screen.select_room("shooting_range")
	assert_str(_screen.sell_button.text).is_equal("Sell (+$40)")
	var gold := _game.sim.state.gold
	_screen.sell_button.pressed.emit()
	assert_int(_game.sim.state.gold).is_equal(gold + 40)


func test_sell_click_sells_clears_the_selection_and_frees_the_floor() -> void:
	await _start()
	_game.open_base()
	await _build("sigil_room")
	_screen.select_room("sigil_room")
	var gold := _game.sim.state.gold
	_screen.sell_button.pressed.emit()
	_game.advance(0.0)
	assert_int(_game.sim.state.gold).is_equal(gold + 80)
	assert_bool(_game.sim.rooms_built().has("sigil_room")).is_false()
	assert_str(_screen.selected).is_equal("")
	assert_str(_screen.floor_buttons[0].text).is_equal("+")
	assert_bool(_screen.sell_button.visible).is_false()


func test_sell_button_is_greyed_with_the_users_when_a_room_needs_it() -> void:
	await _start()
	_game.open_base()
	await _build("sigil_room")
	await _build("library")
	_screen.select_room("sigil_room")
	assert_bool(_screen.sell_button.visible).is_true()
	assert_bool(_screen.sell_button.disabled).is_true()
	assert_str(_screen.sell_button.text).contains("In use: Library")


func test_sell_button_is_greyed_while_a_tower_it_opened_stands() -> void:
	await _start()
	_game.open_base()
	await _build("boathouse")
	assert_int(_game.commands.build("harpooner", _buildable_cell())).is_equal(R.OK)
	_game.advance(0.0)
	_screen.select_room("boathouse")
	assert_bool(_screen.sell_button.disabled).is_true()
	assert_str(_screen.sell_button.text).contains("In use: Harpooner")
	_screen.sell_button.pressed.emit()  # a click on the greyed button sells nothing
	assert_bool(_game.sim.rooms_built().has("boathouse")).is_true()


func test_a_room_built_before_dawn_is_permanent_in_the_screen() -> void:
	await _start()
	_game.open_base()
	await _build("boathouse")
	_game.sim.on_dawn(1)
	GameFixture.sync(_game)
	_screen.select_room("boathouse")
	assert_bool(_screen.sell_button.disabled).is_true()
	assert_str(_screen.sell_button.text).contains("Permanent after dawn")
	assert_str(_screen.info_label.text).contains("Permanent")


# --- the tower panel and the picker (§3.2, §3.3) -----------------------------------------------

func _l2_rifleman() -> TowerRecord:
	var cell := _buildable_cell()
	assert_int(_game.commands.build("rifleman", cell)).is_equal(R.OK)
	var t := _game.snapshot.tower_at(cell)
	assert_int(_game.commands.upgrade(t.id)).is_equal(R.OK)
	_game.advance(0.0)
	_game.tower_panel.open_for(t.id)
	return _game.snapshot.tower_at(cell)


func test_tower_panel_shows_locked_branches_disabled_with_their_room() -> void:
	await _start()
	var t := _l2_rifleman()
	var a := _game.tower_panel.upgrade_buttons["a"]
	var b := _game.tower_panel.upgrade_buttons["b"]
	assert_bool(a.visible).is_true()
	assert_bool(a.disabled).is_true()
	assert_str(a.text).contains("Marksman").contains("(Needs: Watch gallery)")
	assert_bool(b.visible).is_true()
	assert_bool(b.disabled).is_true()
	assert_str(b.text).contains("Gangsters").contains("(Needs: Shooting range)")
	assert_bool(_game.tower_panel.max_label.visible).is_false()  # an L2 tower is not at max
	assert_int(t.level).is_equal(1)


func test_tower_panel_enables_a_branch_once_its_room_stands() -> void:
	await _start()
	await _build("shooting_range")
	_l2_rifleman()
	var a := _game.tower_panel.upgrade_buttons["a"]
	var b := _game.tower_panel.upgrade_buttons["b"]
	assert_bool(b.disabled).is_false()
	assert_str(b.text).not_contains("Needs")
	assert_bool(a.disabled).is_true()
	assert_str(a.text).contains("(Needs: Watch gallery)")
	assert_bool(_game.tower_panel.max_label.visible).is_false()


func test_max_level_label_only_at_l3() -> void:
	await _start()
	await _build("shooting_range")
	var t := _l2_rifleman()
	assert_int(_game.commands.upgrade(t.id, "b")).is_equal(R.OK)
	_game.advance(0.0)
	_game.tower_panel.open_for(t.id)
	assert_bool(_game.tower_panel.max_label.visible).is_true()


func test_picker_title_stays_build_here_with_locked_rows_and_names_the_room_in_the_tip() -> void:
	await _start()
	_game.picker.open_for(_buildable_cell())
	assert_str(_game.picker.title_label.text).is_equal(TowerPicker.TITLE_TEXT)
	assert_bool(_game.picker.buttons["harpooner"].disabled).is_true()
	assert_str(_game.picker.buttons["harpooner"].tooltip_text).contains("(Needs: Boathouse)")
	assert_bool(_game.picker.buttons["rifleman"].disabled).is_false()


func test_picker_unlocks_the_row_when_the_room_is_built() -> void:
	await _start()
	await _build("boathouse")
	_game.picker.open_for(_buildable_cell())
	assert_bool(_game.picker.buttons["harpooner"].disabled).is_false()
	assert_str(_game.picker.buttons["harpooner"].tooltip_text).not_contains("Needs")
