class_name BaseCutawayTest
extends ConfigTestBase
## LT-226 (docs/design/LT-226-cutaway-art.md §3.4, §3.5, §4.1, §5; §6.2 items 5-8, 10; S20
## behaviours 23-25): the painted base screen in a running Game with the fixture room table
## (tests/fixtures/rooms_full.json, as base_screen_test.gd): buttons only where a click does
## something, the person rule, kept node names, a broken art, the art's warm-up, the cut-away /
## right panel split, and a modded table's overflow rooms. Frame-driven: run 5x in verify.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7

var _vp: SubViewport
var _game: Game
var _screen: BaseScreen
var _extra: Array[Node] = []


func after_test() -> void:
	for n in _extra:
		if is_instance_valid(n):
			n.queue_free()
	_extra.clear()
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	_screen = null


## The fixture table edited by `rooms_fn` (rooms.json root), loaded.
func _config(rooms_fn := Callable()) -> GameConfig:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	if rooms_fn.is_valid():
		edit(dir, "rooms.json", rooms_fn)
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


## A running Game of `cfg` (the fixture table when null), one frame in, plenty of gold.
func _start(cfg: GameConfig = null) -> void:
	if cfg == null:
		cfg = _config()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())
	await get_tree().process_frame
	_screen = _game.base_screen
	_game.sim.state.gold = 100000
	GameFixture.sync(_game)


func _build(id: String) -> void:
	assert_int(_game.commands.build_room(id)).override_failure_message("build " + id) \
		.is_equal(R.OK)
	_game.advance(0.0)


## The names of the slot buttons shown (LT-290 §6: one per painted slot) and the overflow ones.
func _annex_names() -> Array:
	var out := []
	for b: Button in _screen.slot_buttons.values():
		if b.visible:
			out.append(String(b.name))
	for c in _screen.overflow_box.get_children():
		out.append(String(c.name))
	return out


func _annex(id: String) -> Button:
	return _screen.room_button(id)


static func _copy(d: Dictionary, from: String, id: String, name: String) -> void:
	var r: Dictionary = (d["rooms"][from] as Dictionary).duplicate(true)
	r.erase("people")
	r.erase("needs")
	r["name"] = name
	d["rooms"][id] = r


## LT-290: two slots the painting has no place for (a regular shed, a sea dock) and a room for
## each: what only a modded rooms.json can hold.
static func _overflowing(d: Dictionary) -> void:
	d["slots"]["shed_1"] = {"name": "Shed", "group": "shed"}
	d["slots"]["dock"] = {"name": "Dock", "group": "dock", "sea": true}
	_copy(d, "sigil_room", "attic", "Attic")
	_copy(d, "boathouse", "skiff", "Skiff")


# --- 5. buttons only on room and "+" slots -----------------------------------------------------

func test_annex_buttons_stand_only_on_built_rooms_and_open_places_that_fit() -> void:
	await _start()
	_game.open_base()
	# LT-290 at L1: the big house, the water hut and tower floors 1-4 are open; the lean-to,
	# the cellars and floors 5-6 closed (no button)
	var tower := ["Slot_tower_1", "Slot_tower_2", "Slot_tower_3", "Slot_tower_4"]
	assert_array(_annex_names()).contains_exactly_in_any_order(tower +
		["Slot_big_1", "Slot_big_2", "Slot_big_3", "Slot_big_4", "Slot_hut"])
	assert_int(_game.commands.build_room("shooting_range", "big_1")).is_equal(R.OK)
	_game.advance(0.0)
	assert_str(_screen.slot_buttons["big_1"].text).is_equal("Shooting range")
	_build("boathouse")  # the hut taken: its button selects the room
	assert_str(_screen.slot_buttons["hut"].text).is_equal("Boathouse")


# --- 6. the person rule ------------------------------------------------------------------------

func test_a_room_person_shows_only_while_its_people_kind_has_anyone() -> void:
	await _start()
	_game.open_base()
	_build("shooting_range")
	_build("boathouse")
	assert_bool(_screen.view.people_on.get("boathouse", true)).is_false()  # no harpooner yet
	assert_int(_game.commands.hire("harpooner")).is_equal(R.OK)
	_game.advance(0.0)
	assert_bool(_screen.view.people_on.get("boathouse", false)).is_true()
	assert_bool(_screen.view.people_on.has("shooting_range")).is_false()  # brings no people


# --- 7. node names and texts -------------------------------------------------------------------

func test_the_tower_and_annex_nodes_keep_their_names_and_texts_over_the_painting() -> void:
	await _start()
	_game.open_base()
	assert_int(_game.commands.build_room("shooting_range", "big_1")).is_equal(R.OK)
	_game.advance(0.0)
	for sid: String in BaseLayout.PAINTED:
		assert_object(_screen.get_node("Slots/Slot_" + sid)).is_same(_screen.slot_buttons[sid])
	var floor2 := _screen.slot_buttons["tower_2"]
	assert_bool(floor2.has_meta("flat")).is_true()  # drawn by the painting
	assert_str(floor2.text).is_equal("+")
	assert_bool(_screen.captions["tower_2"].visible).is_false()  # an open floor: no caption
	assert_bool(_screen.captions["tower_5"].visible).is_true()  # "locked: beam L2"
	var range_button := _annex("shooting_range")
	assert_str(range_button.text).is_equal("Shooting range")  # the full name
	assert_str(range_button.tooltip_text).starts_with("Shooting range")
	assert_str(_screen.slot_buttons["big_2"].text).is_equal("+")
	var cap := _screen.get_node("Captions/Caption_tower_1") as Label
	assert_bool(cap.visible).is_true()
	assert_str(cap.text).is_equal("Keeper's quarters")
	assert_str((_screen.get_node("Captions/Caption_big_1") as Label).text) \
		.is_equal("Shooting range")
	assert_bool((_screen.get_node("Captions/Caption_big_2") as Label).visible).is_false()


# --- 8. a broken art ---------------------------------------------------------------------------

func test_a_broken_art_still_builds_selects_and_sells_on_plain_buttons() -> void:
	await _start()
	var path := make_dir().path_join("screen.json")  # no such file
	var r := {}
	await assert_error(func() -> void: r["art"] = BaseArt.load_from(path)) \
		.is_push_error("BaseArt: %s: no file" % path)
	_screen.art = r["art"]
	_game.open_base()
	_screen.build_rows["boathouse"].pressed.emit()
	_game.advance(0.0)
	var b := _annex("boathouse")
	assert_object(b).is_not_null()
	assert_bool(b.has_meta("flat")).is_false()
	assert_bool(_screen.slot_buttons["tower_2"].has_meta("flat")).is_false()
	_screen.selected = ""
	b.pressed.emit()
	assert_str(_screen.selected).is_equal("boathouse")
	_screen.sell_button.pressed.emit()
	_game.advance(0.0)
	assert_bool(_game.snapshot.rooms.has("boathouse")).is_false()
	for l: Label in _screen.captions.values():
		assert_bool(l.visible).is_false()


# --- 8. warm-up: once per process, never with rooms off ----------------------------------------

func test_a_rooms_on_game_loads_the_art_on_its_second_frame() -> void:
	BaseArt.forget_shared()
	var before := BaseArt.loads
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, _config(), SEED, PackedStringArray())
	assert_bool(BaseArt.is_loaded()).is_false()  # not in _ready
	await get_tree().process_frame
	assert_bool(BaseArt.is_loaded()).is_false()  # not before the first frame is drawn
	await get_tree().process_frame
	assert_bool(BaseArt.is_loaded()).is_true()
	assert_int(BaseArt.loads).is_equal(before + 1)
	GameFixture.sync(_game)
	_game.open_base()  # the open reuses it
	assert_object(_game.base_screen.art).is_same(BaseArt.shared())
	assert_int(BaseArt.loads).is_equal(before + 1)


func test_the_first_open_loads_the_art_when_the_warm_up_has_not_run_and_only_once() -> void:
	BaseArt.forget_shared()
	var before := BaseArt.loads
	await _start()  # one frame: no warm-up yet
	assert_bool(BaseArt.is_loaded()).is_false()
	_game.open_base()
	assert_bool(BaseArt.is_loaded()).is_true()
	assert_int(BaseArt.loads).is_equal(before + 1)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_int(BaseArt.loads).is_equal(before + 1)


func test_a_rooms_off_game_never_loads_the_art() -> void:
	BaseArt.forget_shared()
	var r := OpenData.config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, SEED, PackedStringArray())
	for i in 3:
		await get_tree().process_frame
	assert_object(_game.base_screen).is_null()
	assert_bool(BaseArt.is_loaded()).is_false()


func test_a_game_that_left_the_tree_stops_its_warm_up() -> void:
	BaseArt.forget_shared()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, _config(), SEED, PackedStringArray())
	_vp.remove_child(_game)
	_extra.append(_game)
	for i in 3:
		await get_tree().process_frame
	assert_bool(BaseArt.is_loaded()).is_false()


# --- 10. the cut-away left of x 872, the right panel right of it -------------------------------

func _x0(c: Control) -> float:
	return c.get_global_rect().position.x - _screen.get_global_rect().position.x


func _x1(c: Control) -> float:
	return c.get_global_rect().end.x - _screen.get_global_rect().position.x


func test_no_cut_away_control_reaches_into_the_right_panel_and_none_of_it_crosses_back() -> void:
	await _start()
	_game.open_base()
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)  # LT-290: 11 regular places
	for id in ["shooting_range", "lamp_shed", "powder_store", "sigil_room", "shrine", "library",
			"observatory", "watch_gallery", "boathouse"]:
		_build(id)
	_screen.select_room("boathouse")
	# LT-292 §4.3: only the Back plate stays on the painting; strip, card and tabs moved right
	var left: Array[Control] = []
	left.append_array(_screen.slot_buttons.values())
	left.append_array(_screen.captions.values())
	for c in _screen.overflow_box.get_children():
		left.append(c as Control)
	for n in ["HeaderPlate", "BackButton"]:
		left.append(_screen.get_node(n) as Control)
	var seen := 0
	for c in left:
		if not c.is_visible_in_tree():
			continue
		seen += 1
		assert_float(_x1(c)).override_failure_message("%s ends at x %.1f" % [c.name, _x1(c)]) \
			.is_less_equal(BaseScreen.LEFT_W)
	assert_int(seen).is_greater(20)
	# LT-292 §4.3: the Back plate ends left of the messenger's wing tip (kit x 166, 156 base)
	assert_float(_x1(_screen.get_node("HeaderPlate") as Control)).is_less_equal(156.0)
	var right: Array[Control] = [_screen.lighthouse, _screen.info_plate, _screen.info_title,
		_screen.info_label, _screen.sell_button, _screen.cancel_button, _screen.floors_label,
		_screen.build_scroll, _screen.people_scroll]
	right.append_array(_screen.tab_buttons.values())
	for n in ["BuildTitle", "ShowAllButton"]:
		right.append(_screen.get_node(n) as Control)
	for c in right:
		assert_float(_x0(c)).override_failure_message("%s starts at x %.1f" % [c.name, _x0(c)]) \
			.is_greater_equal(BaseScreen.LEFT_W)


# --- §3.4 overflow (behaviours 23-25) ----------------------------------------------------------

func test_each_overflow_case_logs_one_error_per_config() -> void:
	var cfg := _config(func(d: Dictionary) -> void:
		d["slots"]["shed_1"] = {"name": "Shed", "group": "shed"})
	_vp = GameFixture.make_viewport(self)
	var r := {}
	await assert_error(func() -> void:
		r["game"] = GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())) \
		.is_push_error("BaseScreen: rooms.json has slot shed_1, which the painting has no place "
			+ "for; a room there gets a plain button")
	_game = r["game"]
	await get_tree().process_frame
	GameFixture.sync(_game)
	await assert_error(func() -> void:
		_game.open_base()
		_game.base_screen.refresh()).is_success()
	await assert_error(func() -> void:
		_extra.append(GameFixture.make_game(_vp, cfg, SEED, PackedStringArray()))).is_success()


func test_overflow_rooms_get_plain_buttons_in_one_column_and_can_be_sold() -> void:
	await _start(_config(_overflowing))
	_game.open_base()
	assert_int(_game.commands.build_room("attic", "shed_1")).is_equal(R.OK)
	_game.advance(0.0)
	var attic := _annex("attic")  # a slot the painting has no place for
	assert_bool(attic.has_meta("flat")).is_false()
	assert_vector(attic.position).is_equal(BaseScreen.OVERFLOW.position)
	assert_int(_game.commands.build_room("skiff", "dock")).is_equal(R.OK)
	_game.advance(0.0)
	var skiff := _annex("skiff")
	assert_bool(skiff.has_meta("flat")).is_false()
	assert_float(skiff.position.x).is_equal(BaseScreen.OVERFLOW.position.x)
	assert_float(skiff.position.y).is_greater(attic.position.y)  # the next row of the column
	skiff.pressed.emit()
	assert_str(_screen.selected).is_equal("skiff")
	_screen.sell_button.pressed.emit()
	_game.advance(0.0)
	assert_bool(_game.snapshot.rooms.has("skiff")).is_false()
	_annex("attic").pressed.emit()
	assert_str(_screen.selected).is_equal("attic")
	_screen.sell_button.pressed.emit()
	_game.advance(0.0)
	assert_bool(_game.snapshot.rooms.has("attic")).is_false()
	assert_bool(_screen.overflow_box.has_node("Room_attic")).is_false()


func test_a_room_without_art_warns_once_per_art_and_shows_its_caption() -> void:
	var cfg := _config(func(d: Dictionary) -> void: _copy(d, "sigil_room", "attic", "Attic"))
	await _start(cfg)
	var art := BaseArt.load_from(BaseArt.LAYOUT)  # its own art: no other test warned with it
	_screen.art = art
	await assert_error(func() -> void: _game.open_base()) \
		.is_push_warning("BaseScreen: room attic has no art in %s: caption only" % BaseArt.LAYOUT)
	# LT-290: an explicit slot; an edited fixture's slots come back key-sorted (JSON.stringify),
	# so "" would pick big_1 here
	assert_int(_game.commands.build_room("attic", "tower_2")).is_equal(R.OK)
	_game.advance(0.0)
	var cap := _screen.get_node("Captions/Caption_tower_2") as Label
	assert_bool(cap.visible).is_true()
	assert_str(cap.text).is_equal("Attic")
	var second := GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())
	_extra.append(second)
	await get_tree().process_frame
	GameFixture.sync(second)
	second.base_screen.art = art
	await assert_error(func() -> void: second.open_base()).is_success()


# --- LT-292 §4.3 Part A: the right column holds still (S9 behaviours 3, 4, 12, 18) --------------

## The info card's local rect of child `c`.
static func _in_card(c: Control) -> Rect2:
	return Rect2(c.position, c.size)


## LT-292 §4.3, §8.1 item 2: the card keeps one rect for the hint, a selected room with a refused
## Sell, a filtered place and place mode with the madness warning; its title, text and visible
## buttons sit inside it, and the text ends above the button (only the lines that fit show).
func test_the_info_card_keeps_its_rect_in_every_state_and_holds_its_text_and_buttons() -> void:
	await _start()
	_game.sim.state.sanity_cap = 5.0  # the Sigil room reserves 5: place mode warns of madness
	GameFixture.sync(_game)
	_game.open_base()
	var states := {}
	var check := func(state: String) -> void:
		var plate := _screen.info_plate
		states[state] = plate.get_global_rect()
		var inside := Rect2(Vector2.ZERO, plate.size)
		var shown: Array[Control] = []
		for c: Control in [_screen.info_title, _screen.info_label, _screen.sell_button,
				_screen.cancel_button]:
			if c.visible:
				shown.append(c)
				assert_bool(inside.encloses(_in_card(c))).override_failure_message(
					"%s: %s %s outside the card %s" % [state, c.name, _in_card(c), inside]) \
					.is_true()
		for b: Button in [_screen.sell_button, _screen.cancel_button]:
			if b.visible:
				var text_end := _screen.info_label.position.y + _screen.info_label.size.y
				assert_float(text_end).override_failure_message("%s: the text runs under %s"
					% [state, b.name]).is_less_equal(b.position.y)
		assert_int(shown.size()).override_failure_message(state).is_greater_equal(1)
	check.call("hint")
	_screen.build_rows["sigil_room"].pressed.emit()  # several places: place mode
	assert_str(_screen.placing).is_equal("sigil_room")
	assert_str(_screen.info_label.text).contains(TowerText.MADNESS_WARNING.strip_edges())
	assert_bool(_screen.cancel_button.visible).is_true()
	check.call("place mode")
	_screen.placing = ""
	_screen.slot_buttons["big_3"].pressed.emit()
	assert_str(_screen.filter).is_equal("big_3")
	check.call("filter")
	_screen.show_all()
	_game.sim.state.sanity_cap = 100.0
	GameFixture.sync(_game)
	_build("sigil_room")
	_build("library")  # needs the Sigil room: its Sell is refused
	_screen.select_room("sigil_room")
	assert_bool(_screen.sell_button.visible and _screen.sell_button.disabled).is_true()
	check.call("refused sell")
	for s: String in states:
		assert_that(states[s]).override_failure_message("%s: %s, hint %s" % [s, states[s],
			states["hint"]]).is_equal(states["hint"])


## The global rects of the right column's blocks; the build list's top counted without the
## filter row (§4.3: the rows start FILTER_H lower while a filter shows).
func _blocks() -> Dictionary:
	var out := {}
	var strip := _screen.lighthouse
	for c: Control in [strip, strip.title_label, strip.stats_label, strip.upgrade_button,
			strip.oil_label, strip.oil_button, _screen.info_plate, _screen.buyers_note,
			_screen.floors_label, _screen.people_scroll]:
		out[String(c.name)] = c.get_global_rect()
	out["BuyersTitle"] = (_screen.get_node("BuyersTitle") as Control).get_global_rect()
	for id: String in _screen.buyer_buttons:
		out["Buyer_" + id] = _screen.buyer_buttons[id].get_global_rect()
	for t: String in _screen.tab_buttons:
		out["Tab_" + t] = _screen.tab_buttons[t].get_global_rect()
	var r := _screen.build_scroll.get_global_rect()
	r.position.y -= BaseScreen.FILTER_H if _screen.filter != "" else 0.0
	r.size.y += BaseScreen.FILTER_H if _screen.filter != "" else 0.0
	out["BuildScroll"] = r
	return out


func _hover(c: Control) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = c.get_global_rect().get_center()
	ev.global_position = ev.position
	_vp.push_input(ev)
	await get_tree().process_frame
	await get_tree().process_frame


## LT-292 §3 L2, §4.3 (owner: "всё справа"): no block of the right column moves or changes size
## across the screen's states (refusals, a refused Sell, a filter, place mode, a buyer who came,
## max level, the People tab) or while the mouse rests on a button of the column.
func test_no_block_of_the_right_column_moves_across_states_and_hover() -> void:
	await _start()
	var s := _game.sim.state
	s.sanity_cap = 5.0
	GameFixture.sync(_game)
	_screen.arrive_seconds = 0.0
	_game.open_base()
	await get_tree().process_frame
	var want := _blocks()
	var seen: Array[String] = []
	var same := func(state: String) -> void:
		seen.append(state)
		var got := _blocks()
		for k: String in want:
			assert_that(got[k]).override_failure_message("%s: %s is %s, was %s" % [state, k,
				got[k], want[k]]).is_equal(want[k])
	# refusals in the strip: no money for the beam, a full tank
	s.gold = 0
	s.oil = _game.sim.oil_cap()
	GameFixture.sync(_game)
	_screen.refresh()
	await get_tree().process_frame
	assert_str(_screen.lighthouse.upgrade_button.tooltip_text).is_not_empty()
	assert_str(_screen.lighthouse.oil_button.tooltip_text).is_not_empty()
	same.call("strip refusals")
	s.gold = 100000
	s.oil = 0
	GameFixture.sync(_game)
	_screen.refresh()
	_screen.build_rows["sigil_room"].pressed.emit()
	await get_tree().process_frame
	assert_str(_screen.placing).is_equal("sigil_room")
	same.call("place mode, madness")
	_screen.placing = ""
	_screen.slot_buttons["big_3"].pressed.emit()
	await get_tree().process_frame
	assert_float(_screen.build_scroll.position.y).is_equal(BaseScreen.LIST_Y + BaseScreen.FILTER_H)
	same.call("filter")
	_screen.show_all()
	_game.sim._add_relics("amber", 3, "test", 0)
	GameFixture.sync(_game)
	_game.advance(0.0)
	await get_tree().process_frame
	same.call("stash")
	_screen.buyer_buttons["yith"].pressed.emit()
	_game.advance(0.0)
	await get_tree().process_frame
	assert_str(_screen.came).is_equal("yith")
	same.call("a buyer came")
	s.lighthouse_level = 2
	GameFixture.sync(_game)
	_screen.refresh()
	await get_tree().process_frame
	assert_str(_screen.lighthouse.upgrade_button.text).is_equal("Max level")
	same.call("max level")
	s.lighthouse_level = 0
	s.sanity_cap = 100.0
	GameFixture.sync(_game)
	_build("sigil_room")
	_build("library")
	_screen.select_room("sigil_room")
	await get_tree().process_frame
	assert_bool(_screen.sell_button.disabled).is_true()
	same.call("refused sell")
	_screen.tab_buttons["people"].pressed.emit()
	await get_tree().process_frame
	assert_bool(_screen.people_scroll.visible).is_true()
	same.call("people tab")
	for c: Control in [_screen.lighthouse.upgrade_button, _screen.lighthouse.oil_button,
			_screen.buyer_buttons["smugglers"], _screen.tab_buttons["build"], _screen.sell_button,
			_screen.lighthouse.title_label]:
		await _hover(c)
		assert_object(_vp.gui_get_hovered_control()).override_failure_message(
			"no hover on %s" % c.name).is_same(c)
		same.call("hover " + c.name)
	assert_int(seen.size()).is_equal(14)
