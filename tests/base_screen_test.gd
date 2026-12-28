class_name BaseScreenTest
extends ConfigTestBase
## LT-223 S9 (docs/design/LT-223-base-screen.md §1-§3, §8; LT-211 §3.1/§7): the base screen in a
## running Game with the room table of tests/fixtures/rooms_full.json (not data/rooms.json,
## which ships since LT-256 at other prices). Expected texts and numbers come from the spec
## and the fixture: LT-290 scheme B slots (tower floors 2-4 and the big house at L1: 9 open
## places with the ground floor and the water hut; floor 5 and the lean-to at L2: 13), Sigil
## room $80, Library $100, Boathouse $60, same_day_refund_ratio 1.0. Frame-driven: run 5x.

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


## A running Game. `rooms` false = the open profile (OpenData, no rooms.json, LT-256).
## `economy_fn` edits economy.json's root, `waves_fn` waves.json's.
func _start(rooms := true, economy_fn := Callable(), waves_fn := Callable()) -> void:
	var cfg: GameConfig
	if rooms:
		var dir := make_dir()
		write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
		write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
		if economy_fn.is_valid():
			edit(dir, "economy.json", economy_fn)
		if waves_fn.is_valid():
			edit(dir, "waves.json", waves_fn)
		var r := ConfigLoader.load_dir(dir)
		assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
		cfg = r.config
	else:
		var r := OpenData.config()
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


## LT-224: waves.json without build_phase_seconds = no day timer (LT-221), so only events refresh
## the HUD by day.
func _no_timer(d: Dictionary) -> void:
	d.erase("build_phase_seconds")


func _annex(id: String) -> Button:
	return _screen.room_button(id)


func _plus(sid: String) -> Button:
	return _screen.slot_buttons[sid]


## Tower floor `k` (1 = the ground floor)'s slot button.
func _floor(k: int) -> Button:
	return _screen.slot_buttons["tower_%d" % k]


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
	assert_int(level).is_equal(0)
	assert_str(_screen.floors_label.text).is_equal("Rooms 1 of 13 places")  # LT-290: L2 opens 4


# --- floors ------------------------------------------------------------------------------------

func test_floor_rows_are_plus_while_free_and_locked_above_the_slots() -> void:
	await _start()
	_game.open_base()
	assert_str(_screen.floors_label.text).is_equal("Rooms 1 of 9 places")  # Keeper's quarters
	for k in range(2, 5):
		assert_str(_floor(k).text).is_equal("+")
		assert_bool(_floor(k).visible).is_true()
	# LT-290 §6: a locked floor has no button, only its caption
	assert_bool(_floor(5).visible).is_false()
	assert_str(_screen.captions["tower_5"].text).is_equal("locked: beam L2")
	assert_bool(_floor(6).visible).is_false()
	assert_str(_screen.captions["tower_6"].text).is_equal("locked: beam L3")


func test_a_built_floor_room_fills_the_lowest_row_and_the_count_follows() -> void:
	await _start()
	_game.open_base()
	await _build("sigil_room")
	assert_str(_floor(2).text).is_equal("Sigil room")
	assert_str(_screen.plan["tower_2"]["room"]).is_equal("sigil_room")
	assert_str(_floor(3).text).is_equal("+")
	assert_str(_screen.floors_label.text).is_equal("Rooms 2 of 9 places")
	assert_bool(_screen.build_rows["sigil_room"].visible).is_false()  # built: off the list


func test_ground_row_shows_the_built_in_room_and_it_has_no_sell() -> void:
	await _start()
	_game.open_base()
	assert_str(_floor(1).text).is_equal("Keeper's quarters")
	_floor(1).pressed.emit()
	assert_str(_screen.selected).is_equal("keepers_quarters")
	assert_bool(_screen.sell_button.visible).is_false()
	assert_str(_screen.info_label.text).contains("Built in")


func test_plus_filters_the_build_list_to_rooms_that_fit_and_show_all_clears_it() -> void:
	await _start()
	_game.open_base()
	assert_bool(_screen.build_rows["boathouse"].visible).is_true()
	assert_bool(_screen.show_all_button.visible).is_false()
	_floor(2).pressed.emit()
	assert_str(_screen.filter).is_equal("tower_2")  # LT-290: the slot of that floor
	assert_bool(_screen.build_rows["sigil_room"].visible).is_true()
	assert_bool(_screen.build_rows["shooting_range"].visible).is_true()  # any regular room
	assert_bool(_screen.build_rows["boathouse"].visible).is_false()  # a sea room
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
	assert_str(_floor(3).text).is_equal("+")
	assert_str(_row("watch_gallery")).contains("Needs: Shooting range")
	assert_str(_row("watch_gallery")).not_contains("No free place")


func test_no_free_place_when_every_regular_place_is_used() -> void:
	# acceptance screenshot 2 (LT-290: places, not floors): the 7 regular places of L1 full,
	# the gallery greyed with "No free place: upgrade the beam"
	await _start()
	_game.open_base()
	for id in ["shooting_range", "sigil_room", "library", "ritual_chamber", "lamp_shed",
			"shrine", "powder_store"]:
		await _build(id)
	assert_str(_screen.floors_label.text).is_equal("Rooms 8 of 9 places")
	for k in range(2, 5):
		assert_str(_floor(k).text).is_not_equal("+")
	assert_bool(_screen.build_rows["watch_gallery"].disabled).is_true()
	assert_str(_row("watch_gallery")).contains("No free place: upgrade the beam")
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


## LT-290 §6: a row of the full list with several places enters place mode; a lit place builds.
func test_clicking_a_build_row_builds_the_room_and_selects_it() -> void:
	await _start()
	_game.open_base()
	var gold := _game.sim.state.gold
	_screen.build_rows["sigil_room"].pressed.emit()
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_bool(_game.sim.rooms_built().has("sigil_room")).is_false()
	_floor(3).pressed.emit()
	assert_str(_game.sim.rooms_built().get("sigil_room", "")).is_equal("tower_3")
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
	assert_str(_floor(2).text).is_equal("+")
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


# --- LT-224: gaps found by the rooms test audit (docs/design/LT-224-gaps.md) --------------------

## G1 (LT-211 §6): with no day timer the "Light the lamp" button shows the luck the night will
## get, and follows the Shrine being built or sold; at luck 1.0 it shows no suffix (LT-256 §5).
func test_hud_lamp_button_follows_the_shrine_built_and_sold_with_no_timer() -> void:
	await _start(true, Callable(), _no_timer)
	var button := _game.hud.call_wave_button
	assert_str(button.text).is_equal("Light the lamp")
	await _build("sigil_room")
	await _build("shrine")
	assert_str(button.text).is_equal("Light the lamp (luck %s)" % Hud.luck_text(1.8))
	assert_int(_game.commands.sell_room("shrine")).is_equal(R.OK)
	_game.advance(0.0)
	assert_str(button.text).is_equal("Light the lamp")


## G2 (LT-223 Q1): the beam and oil buttons inside the base act, and the strip shows the result.
func test_base_strip_buttons_act_and_the_strip_shows_the_new_oil_and_level() -> void:
	await _start()
	_game.open_base()
	var strip := _screen.lighthouse
	var oil := _game.snapshot.oil
	var gold := _game.sim.state.gold
	assert_str(strip.oil_label.text).contains("Lamp oil: %d /" % oil)
	strip.oil_button.pressed.emit()
	_game.advance(0.0)
	assert_int(_game.snapshot.oil).is_greater(oil)
	assert_int(_game.sim.state.gold).is_less(gold)
	assert_str(strip.oil_label.text).contains("Lamp oil: %d /" % _game.snapshot.oil)
	var level := _game.snapshot.lighthouse_level
	var shown := strip.upgrade_button.text
	strip.upgrade_button.pressed.emit()
	_game.advance(0.0)
	assert_int(_game.snapshot.lighthouse_level).is_equal(level + 1)
	assert_str(strip.upgrade_button.text).is_not_equal(shown)
	assert_int(level).is_equal(0)
	assert_str(_screen.floors_label.text).is_equal("Rooms 1 of 13 places")  # LT-290: L2 opens 4


## G3 (LT-211 §7), LT-290: a "+" outside the tower filters the list to the rooms that fit its
## slot (the water hut: sea rooms only; a house place: every regular room), and a build from the
## filtered list goes into that slot.
func test_a_slot_plus_filters_to_the_rooms_that_fit_and_builds_there() -> void:
	await _start()
	_game.open_base()
	_plus("hut").pressed.emit()
	assert_str(_screen.filter).is_equal("hut")
	assert_str(_screen.build_title.text).is_equal("BUILD in Water hut")
	assert_bool(_screen.build_rows["boathouse"].visible).is_true()
	assert_bool(_screen.build_rows["lamp_shed"].visible).is_false()
	assert_bool(_screen.build_rows["sigil_room"].visible).is_false()
	_plus("big_3").pressed.emit()
	assert_str(_screen.filter).is_equal("big_3")
	assert_str(_screen.build_title.text).is_equal("BUILD in Big house, upper left")
	assert_bool(_screen.build_rows["shooting_range"].visible).is_true()
	assert_bool(_screen.build_rows["lamp_shed"].visible).is_true()
	assert_bool(_screen.build_rows["sigil_room"].visible).is_true()
	assert_bool(_screen.build_rows["boathouse"].visible).is_false()
	_screen.build_rows["lamp_shed"].pressed.emit()
	assert_str(_game.sim.rooms_built()["lamp_shed"]).is_equal("big_3")


## G4 (LT-211 §7), LT-290: rooms outside the tower are drawn on their own slots: the big house
## left of the tower, the water hut right of it.
func test_rooms_outside_the_tower_are_drawn_on_their_slots() -> void:
	await _start()
	_game.open_base()
	await _build("boathouse")  # the water hut
	assert_int(_game.commands.build_room("shooting_range", "big_2")).is_equal(R.OK)
	assert_int(_game.commands.build_room("lamp_shed", "big_1")).is_equal(R.OK)
	_game.advance(0.0)
	var tower_left := _screen.tower_rect.position.x
	var tower_right := _screen.tower_rect.end.x
	assert_float(_annex("boathouse").position.x).is_greater_equal(tower_right)
	assert_float(_annex("shooting_range").position.x + _annex("shooting_range").size.x) \
		.is_less_equal(tower_left)
	assert_float(_annex("lamp_shed").position.x + _annex("lamp_shed").size.x) \
		.is_less_equal(tower_left)


## G5 (LT-211 §4, §7): the People section's beds line and Hire follow a room built while open.
func test_base_people_beds_and_hire_follow_a_room_built_while_open() -> void:
	await _start()
	_game.open_base()
	var people := _screen.people
	assert_str(people.beds["harpooner"].text).is_equal("no room: cannot hire")
	assert_bool(people.hire_buttons["harpooner"].disabled).is_true()
	_screen.build_rows["boathouse"].pressed.emit()
	_game.advance(0.0)
	assert_str(people.beds["harpooner"].text).is_equal("beds 4, +1 at dawn")
	assert_bool(people.hire_buttons["harpooner"].disabled).is_false()
	var gold := _game.sim.state.gold
	var reserve: int = _game.sim.crew_reserve().get("harpooner", 0)
	people.hire_buttons["harpooner"].pressed.emit()
	_game.advance(0.0)
	assert_int(_game.sim.crew_reserve().get("harpooner", 0)).is_equal(reserve + 1)
	assert_int(_game.sim.state.gold).is_equal(
		gold - _screen.ctx.config.crew.crews["harpooner"].hire)


## G6 (LT-211 §3.1): a room whose sanity reserve would take the cap to 0 warns on its row.
func test_a_room_reserve_that_would_drive_mad_warns_on_its_row() -> void:
	await _start()
	_game.sim.state.sanity_cap = 5.0  # the Sigil room reserves 5, the Boathouse reserves nothing
	GameFixture.sync(_game)
	_game.open_base()
	assert_str(_row("sigil_room")).contains(TowerText.MADNESS_WARNING)
	assert_str(_row("boathouse")).not_contains(TowerText.MADNESS_WARNING)


# --- LT-292 §4.3 Part A: tabs, the card's Sell, the strip, one click (S9 behaviours 7, 9-17) -----

## LT-292 §4.3, §8.1 item 3: open() shows the Build tab, the crew button the People tab.
func test_open_shows_the_build_tab_and_the_crew_button_the_people_tab() -> void:
	await _start()
	_game.open_base()
	assert_str(_screen.tab).is_equal("build")
	assert_bool(_screen.build_scroll.visible).is_true()
	assert_bool(_screen.people_scroll.visible).is_false()
	_game.close_base()
	_game.open_crew_panel()
	assert_str(_screen.tab).is_equal("people")
	assert_bool(_screen.people_scroll.visible).is_true()
	assert_bool(_screen.build_scroll.visible).is_false()
	_game.close_base()
	_game.open_base()  # a plain open goes back to Build
	assert_str(_screen.tab).is_equal("build")


func _tab_marked(t: String) -> bool:
	return _screen.tab_buttons[t].get_theme_color("font_color") == BaseScreen.COLOR_SELECTED


## LT-292 §4.3: a tab press swaps the list shown and the amber mark; the filter, the selection
## and the card stay as they were.
func test_a_tab_press_swaps_the_list_and_the_mark_and_nothing_else() -> void:
	await _start()
	_game.open_base()
	_plus("hut").pressed.emit()
	assert_str(_screen.filter).is_equal("hut")
	var card := [_screen.info_title.text, _screen.info_label.text]
	assert_bool(_tab_marked("build")).is_true()
	assert_bool(_tab_marked("people")).is_false()
	_screen.tab_buttons["people"].pressed.emit()
	assert_bool(_screen.people_scroll.visible).is_true()
	assert_bool(_screen.build_scroll.visible).is_false()
	assert_bool(_screen.build_title.visible).is_false()  # the filter row belongs to Build
	assert_bool(_screen.show_all_button.visible).is_false()
	assert_bool(_tab_marked("people")).is_true()
	assert_bool(_tab_marked("build")).is_false()
	assert_str(_screen.filter).is_equal("hut")
	assert_array([_screen.info_title.text, _screen.info_label.text]).is_equal(card)
	assert_bool(_game.base_open()).is_true()
	_screen.tab_buttons["build"].pressed.emit()
	assert_bool(_screen.build_scroll.visible).is_true()
	assert_bool(_screen.build_title.visible).is_true()
	assert_str(_screen.build_title.text).is_equal("BUILD in Water hut")


## LT-292 §4.3: a "+" clicked while People shows switches to Build, filtered to that place, with
## the filter row on the list top and the rows FILTER_H lower; Show all takes the row away.
func test_a_plus_from_the_people_tab_switches_to_build_filtered_to_that_place() -> void:
	await _start()
	_game.open_crew_panel()
	assert_str(_screen.tab).is_equal("people")
	assert_bool(_screen.build_title.visible).is_false()
	_plus("hut").pressed.emit()
	assert_str(_screen.tab).is_equal("build")
	assert_bool(_screen.build_scroll.visible).is_true()
	assert_bool(_screen.people_scroll.visible).is_false()
	assert_str(_screen.build_title.text).is_equal("BUILD in Water hut")
	assert_bool(_screen.build_title.visible).is_true()
	assert_bool(_screen.show_all_button.visible).is_true()
	assert_float(_screen.build_scroll.position.y) \
		.is_equal(BaseScreen.LIST_Y + BaseScreen.FILTER_H)
	_screen.show_all_button.pressed.emit()
	assert_bool(_screen.build_title.visible).is_false()
	assert_bool(_screen.show_all_button.visible).is_false()
	assert_float(_screen.build_scroll.position.y).is_equal(BaseScreen.LIST_Y)


## LT-292 §4.3: a refused Sell keeps "Sell (+$N)" and the reason on one line each, the whole
## reason as the tooltip; an enabled Sell has no tooltip.
func test_a_refused_sell_shows_its_reason_on_one_line_and_in_the_tooltip() -> void:
	await _start()
	_game.open_base()
	await _build("sigil_room")
	_screen.select_room("sigil_room")
	assert_bool(_screen.sell_button.disabled).is_false()
	assert_str(_screen.sell_button.tooltip_text).is_empty()
	await _build("library")
	_screen.select_room("sigil_room")
	var b := _screen.sell_button
	assert_bool(b.disabled).is_true()
	assert_str(b.tooltip_text).contains("In use: Library")
	assert_str(b.text).is_equal("Sell (+$80)\n" + b.tooltip_text)
	assert_int(b.autowrap_mode).is_equal(TextServer.AUTOWRAP_OFF)


## LT-292 §4.3, §8.1 item 5: the base's strip keeps one-line rows: "LIGHTHOUSE  L1" with the
## stats beside it, the lamp and flare lines as the title's tooltip, the oil and flare on one
## line, refusal reasons as tooltips (no second line); max level clears the tooltip. The map's
## own lighthouse panel keeps its two-line texts and no tooltip.
func test_the_strip_keeps_one_line_rows_and_puts_reasons_in_tooltips() -> void:
	await _start()
	_game.open_base()
	var strip := _screen.lighthouse
	var reader := _screen.ctx.reader
	var s := _game.sim.state
	var cover := LighthousePanel.coverage_percent(reader.beam_count(),
		_game.sim.config.economy.beam.half_width_ratio)
	assert_str(strip.title_label.text).is_equal("LIGHTHOUSE  L1")
	assert_str(strip.stats_label.text).is_equal("Beams %d · Coverage %d %%" % [
		reader.beam_count(), cover])
	assert_str(strip.title_label.tooltip_text).contains(LighthousePanel.LAMP_LINE)
	assert_str(strip.title_label.tooltip_text).contains("Flare:")
	assert_str(strip.oil_label.text).is_equal("Lamp oil: %d / %d · Flare: %d oil, %s s" % [
		s.oil, reader.oil_cap(), reader.flare_cost_oil(), TowerText.fmt(reader.flare_seconds())])
	s.gold = 0
	s.oil = reader.oil_cap()
	GameFixture.sync(_game)
	_screen.refresh()
	for b: Button in [strip.upgrade_button, strip.oil_button]:
		assert_bool(b.disabled).override_failure_message(b.name).is_true()
		assert_str(b.text).override_failure_message(b.name).not_contains("\n")
		assert_str(b.tooltip_text).override_failure_message(b.name).is_not_empty()
	assert_str(strip.upgrade_button.tooltip_text).contains("Not enough money")
	assert_str(strip.oil_button.tooltip_text).contains("Tank full")
	s.lighthouse_level = 2  # max level, still no money: the old reason must go
	GameFixture.sync(_game)
	_screen.refresh()
	assert_str(strip.upgrade_button.text).is_equal("Max level")
	assert_str(strip.upgrade_button.tooltip_text).is_empty()
	s.lighthouse_level = 0
	GameFixture.sync(_game)
	_game.close_base()
	var panel := _game.lighthouse_panel
	panel.open()
	panel.refresh()
	assert_str(panel.upgrade_button.text).contains("\n")
	assert_str(panel.upgrade_button.text).contains("Not enough money")
	assert_str(panel.upgrade_button.tooltip_text).is_empty()
	assert_str(panel.oil_label.text).contains("\nFlare:")
	assert_str(panel.oil_button.text).contains("\n")
	assert_str(panel.oil_button.tooltip_text).is_empty()


## A real left click at the centre of `c` (press and release through the viewport).
func _click(c: Control) -> void:
	var pos := c.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		_vp.push_input(ev)
	await get_tree().process_frame
	_game.advance(0.0)


## Puts the screen into `state` from a fresh open (beam L1, empty tank, a stash, no Boathouse).
func _enter(state: String) -> void:
	var s := _game.sim.state
	if _game.sim.rooms_built().has("boathouse"):
		assert_int(_game.commands.sell_room("boathouse")).is_equal(R.OK)
	s.lighthouse_level = 0
	s.oil = 0
	s.gold = 100000
	_game.sim._add_relics("amber", 2, "test", 0)
	GameFixture.sync(_game)
	_game.advance(0.0)
	_game.close_base()
	_game.open_base(state == "people")
	match state:
		"room":
			_screen.select_room("keepers_quarters")
		"filter":
			_plus("hut").pressed.emit()
		"place":
			_screen.build_rows["sigil_room"].pressed.emit()
			assert_str(_screen.placing).is_equal("sigil_room")
		"buyer":  # a buyer still coming in, then new relics (a mod's day relics) relight the row
			_screen.arrive_seconds = 10.0
			_screen.buyer_buttons["nodens"].pressed.emit()
			_game.advance(0.0)
			assert_str(_screen.came).is_equal("nodens")
			_game.sim._add_relics("amber", 2, "test", 0)
			GameFixture.sync(_game)
			_game.advance(0.0)
	await get_tree().process_frame


## LT-292 §2, §4.5 (owner: "Одно: пришёл и купил"; nothing waits for the motion): in every state
## of the screen one real click upgrades the beam, buys oil, sells the stash to a buyer and
## builds a room (the Build tab).
func test_one_click_upgrades_buys_oil_sells_and_builds_in_every_state() -> void:
	await _start()
	for state: String in ["hint", "room", "filter", "place", "buyer", "people"]:
		var s := _game.sim.state
		await _enter(state)
		await _click(_screen.lighthouse.upgrade_button)
		assert_int(s.lighthouse_level).override_failure_message(state + ": upgrade").is_equal(1)
		await _click(_screen.lighthouse.oil_button)
		assert_int(s.oil).override_failure_message(state + ": oil").is_greater(0)
		var n := _game.sim.state.command_log.size()
		await _click(_screen.buyer_buttons["smugglers"])
		assert_int(s.relics.get("amber", 0)).override_failure_message(state + ": sale") \
			.is_equal(0)
		assert_int(_game.sim.state.command_log.size()).is_equal(n + 1)
		if state == "people":
			continue
		await _click(_screen.build_rows["boathouse"])
		assert_bool(_game.sim.rooms_built().has("boathouse")) \
			.override_failure_message(state + ": build").is_true()
