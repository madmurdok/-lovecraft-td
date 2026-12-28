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


func _annex_names() -> Array:
	return _screen.annexes.get_children().map(func(c: Node) -> String: return String(c.name))


func _annex(id: String) -> Button:
	return _screen.annexes.get_node("Annex_" + id) as Button


static func _copy(d: Dictionary, from: String, id: String, name: String) -> void:
	var r: Dictionary = (d["rooms"][from] as Dictionary).duplicate(true)
	r.erase("people")
	r.erase("needs")
	r["name"] = name
	d["rooms"][id] = r


## Six floor rows (one more than the painted tower floors), a sixth floor room and a third sea
## annex: what only a modded rooms.json can hold.
static func _overflowing(d: Dictionary) -> void:
	d["floors_base"] = 6
	d["floors_per_beam_level"] = 0
	_copy(d, "sigil_room", "attic", "Attic")
	_copy(d, "boathouse", "skiff", "Skiff")


# --- 5. buttons only on room and "+" slots -----------------------------------------------------

func test_annex_buttons_stand_only_on_built_rooms_and_the_next_plus_of_each_list() -> void:
	await _start()
	_game.open_base()
	assert_array(_annex_names()).contains_exactly_in_any_order(
		["AnnexPlus_land", "AnnexPlus_sea"])
	_build("shooting_range")
	assert_array(_annex_names()).contains_exactly_in_any_order(
		["Annex_shooting_range", "AnnexPlus_land", "AnnexPlus_sea"])
	for id in ["lamp_shed", "powder_store", "sigil_room", "shrine", "library", "observatory"]:
		_build(id)  # every land/any annex of the table: no land "+" is left
	_build("boathouse")
	assert_array(_annex_names()).contains_exactly_in_any_order(
		["Annex_shooting_range", "Annex_lamp_shed", "Annex_powder_store", "Annex_shrine",
		"Annex_observatory", "Annex_boathouse", "AnnexPlus_sea"])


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
	_build("shooting_range")
	assert_object(_screen.get_node("GroundRow")).is_same(_screen.ground_button)
	for k in range(1, 6):
		assert_object(_screen.get_node("Floor%d" % k)).is_same(_screen.floor_buttons[k - 1])
		assert_object(_screen.get_node("FloorNote%d" % k)).is_same(_screen.floor_notes[k - 1])
	assert_bool(_screen.floor_buttons[0].has_meta("flat")).is_true()  # drawn by the painting
	assert_str(_screen.floor_buttons[0].text).is_equal("+")
	assert_bool(_screen.floor_notes[0].visible).is_false()  # an open floor: no note
	assert_bool(_screen.floor_notes[3].visible).is_true()  # locked: "locked: beam L2" caption
	var range_button := _annex("shooting_range")
	assert_str(range_button.text).is_equal("Shooting range")  # the full name
	assert_str(range_button.tooltip_text).starts_with("Shooting range")
	assert_str((_screen.annexes.get_node("AnnexPlus_land") as Button).text).is_equal("+")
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
	assert_bool(_screen.floor_buttons[0].has_meta("flat")).is_false()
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
	for id in ["shooting_range", "lamp_shed", "powder_store", "sigil_room", "shrine", "library",
			"observatory", "watch_gallery", "boathouse", "gun_yard"]:
		_build(id)
	_screen.select_room("gun_yard")
	var left: Array[Control] = [_screen.ground_button, _screen.lighthouse, _screen.sell_button,
		_screen.info_label, _screen.floors_label]
	left.append_array(_screen.floor_buttons)
	left.append_array(_screen.floor_notes)
	left.append_array(_screen.captions.values())
	for c in _screen.annexes.get_children():
		left.append(c as Control)
	for n in ["HeaderPlate", "LighthousePlate", "InfoStrip", "BackButton", "Title"]:
		left.append(_screen.get_node(n) as Control)
	var seen := 0
	for c in left:
		if not c.is_visible_in_tree():
			continue
		seen += 1
		assert_float(_x1(c)).override_failure_message("%s ends at x %.1f" % [c.name, _x1(c)]) \
			.is_less_equal(BaseScreen.LEFT_W)
	assert_int(seen).is_greater(20)
	for n in ["BuildTitle", "ShowAllButton", "BuildScroll", "PeopleTitle", "PeopleScroll"]:
		var c := _screen.get_node(n) as Control
		assert_float(_x0(c)).override_failure_message("%s starts at x %.1f" % [n, _x0(c)]) \
			.is_greater_equal(BaseScreen.LEFT_W)


# --- §3.4 overflow (behaviours 23-25) ----------------------------------------------------------

func test_each_overflow_case_logs_one_error_per_config() -> void:
	var cfg := _config(func(d: Dictionary) -> void:
		d["floors_base"] = 6
		d["floors_per_beam_level"] = 0)
	_vp = GameFixture.make_viewport(self)
	var r := {}
	await assert_error(func() -> void:
		r["game"] = GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())) \
		.is_push_error("BaseScreen: rooms.json has 6 floor rows, the painting has 5; "
			+ "the extra rooms get plain buttons")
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
	for id in ["sigil_room", "library", "ritual_chamber", "shooting_range", "watch_gallery",
			"lamp_shed", "tillinghast_lab"]:
		_build(id)
	var row6 := _screen.floor_buttons[5]
	assert_bool(row6.visible).is_false()  # an empty row above the painted floors: no button
	_build("attic")
	assert_str(_screen.floor_ids[5]).is_equal("attic")
	assert_bool(row6.visible).is_true()
	assert_bool(row6.has_meta("flat")).is_false()
	assert_vector(row6.position).is_equal(BaseScreen.OVERFLOW.position)
	for id in ["boathouse", "skiff", "powder_store", "gun_yard"]:
		_build(id)
	var gun := _annex("gun_yard")  # the third sea annex: no sea slot left
	assert_bool(gun.has_meta("flat")).is_false()
	assert_float(gun.position.x).is_equal(BaseScreen.OVERFLOW.position.x)
	assert_float(gun.position.y).is_greater(row6.position.y + row6.size.y - 1)
	gun.pressed.emit()
	assert_str(_screen.selected).is_equal("gun_yard")
	_screen.sell_button.pressed.emit()
	_game.advance(0.0)
	assert_bool(_game.snapshot.rooms.has("gun_yard")).is_false()
	row6.pressed.emit()
	assert_str(_screen.selected).is_equal("attic")
	_screen.sell_button.pressed.emit()
	_game.advance(0.0)
	assert_bool(_game.snapshot.rooms.has("attic")).is_false()
	assert_bool(row6.visible).is_false()


func test_a_room_without_art_warns_once_per_art_and_shows_its_caption() -> void:
	var cfg := _config(func(d: Dictionary) -> void: _copy(d, "sigil_room", "attic", "Attic"))
	await _start(cfg)
	var art := BaseArt.load_from(BaseArt.LAYOUT)  # its own art: no other test warned with it
	_screen.art = art
	await assert_error(func() -> void: _game.open_base()) \
		.is_push_warning("BaseScreen: room attic has no art in %s: caption only" % BaseArt.LAYOUT)
	_build("attic")
	var cap := _screen.get_node("Captions/Caption_tower_2") as Label
	assert_bool(cap.visible).is_true()
	assert_str(cap.text).is_equal("Attic")
	var second := GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())
	_extra.append(second)
	await get_tree().process_frame
	GameFixture.sync(second)
	second.base_screen.art = art
	await assert_error(func() -> void: second.open_base()).is_success()
