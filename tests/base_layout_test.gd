class_name BaseLayoutTest
extends ConfigTestBase
## LT-226 (docs/design/LT-226-cutaway-art.md §4, §4.1, §3.4; §6.2 items 1-5), LT-290
## (docs/design/LT-290-free-building.md §2, §6): BaseLayout.plan, the slot state of every
## painted slot, driven by a real Simulation (build, sell, rebuild) with the shipped config, and
## BaseLayout.overflow on modded fixtures. Prices do not matter (gold is topped up); the shipped
## slots do: scheme B (tower floors 2-4 and the big house at L1, floor 5 and the lean-to at L2,
## floor 6 and the cellars at L3) and one water hut for the two sea rooms. No frames: run once.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const ROOM := BaseLayout.ROOM
const PLUS := BaseLayout.PLUS
const FREE := BaseLayout.FREE
const LOCKED := BaseLayout.LOCKED
const CLOSED := BaseLayout.CLOSED

var _cfg: GameConfig
var _sim: Simulation


func _shipped() -> GameConfig:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


## A first-BUILD sim of the shipped config with plenty of gold.
func _start() -> void:
	_cfg = _shipped()
	_sim = Simulation.new(_cfg, 1000)
	_sim.set_spawner(WaveDirector.new(_cfg.waves))
	_sim.step()
	assert_int(_sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	_sim.state.gold = 100000


func _build(id: String) -> void:
	assert_int(_sim.build_room(id)).override_failure_message("build " + id).is_equal(R.OK)


## LT-290: build in `slot` ("" = the first free one).
func _build_in(id: String, slot: String) -> void:
	assert_int(_sim.build_room(id, slot)).override_failure_message("build " + id).is_equal(R.OK)


func _plan() -> Dictionary:
	return BaseLayout.plan(_cfg, _sim.state.rooms.duplicate(), _sim.slots_open())


func _shows(p: Dictionary, ids: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for id in ids:
		out.append(p[id]["show"])
	return out


func _rooms_in(p: Dictionary, ids: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = []
	for id in ids:
		out.append(p[id]["room"])
	return out


## A config of the fixture table (tests/fixtures/rooms_full.json) edited by `fn`.
func _fixture(fn: Callable) -> GameConfig:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	if fn.is_valid():
		edit(dir, "rooms.json", fn)
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


# --- 1. the tower ------------------------------------------------------------------------------

func test_at_l1_the_keeper_is_on_the_ground_three_floors_are_plus_and_two_locked() -> void:
	_start()
	var p := _plan()
	assert_str(p["tower_1"]["show"]).is_equal(ROOM)
	assert_str(p["tower_1"]["room"]).is_equal("keepers_quarters")
	assert_array(Array(_shows(p, ["tower_2", "tower_3", "tower_4", "tower_5", "tower_6"]))) \
		.contains_exactly([PLUS, PLUS, PLUS, LOCKED, LOCKED])
	assert_int(p["tower_5"]["opens_at"]).is_equal(2)
	assert_int(p["tower_6"]["opens_at"]).is_equal(3)


func test_each_room_is_planned_in_the_slot_the_sim_put_it_in_and_never_moves() -> void:
	_start()
	_build("shooting_range")  # "" = the first free slot: tower floor 2
	_build("watch_gallery")  # tower floor 3 (LT-290 Q3 A: no pin)
	_build_in("sigil_room", "big_3")
	var p := _plan()
	assert_str(p["tower_2"]["room"]).is_equal("shooting_range")
	assert_str(p["tower_3"]["room"]).is_equal("watch_gallery")
	assert_str(p["tower_4"]["show"]).is_equal(PLUS)
	assert_str(p["big_3"]["room"]).is_equal("sigil_room")
	assert_str(BaseLayout.slot_of(p, "sigil_room")).is_equal("big_3")
	assert_int(_sim.upgrade_lighthouse()).is_equal(R.OK)
	p = _plan()  # L2: floor 5 opens; nothing moves
	assert_str(p["tower_3"]["room"]).is_equal("watch_gallery")
	assert_str(p["tower_5"]["show"]).is_equal(PLUS)
	assert_str(p["tower_6"]["show"]).is_equal(LOCKED)


func test_a_painted_slot_the_table_does_not_list_is_closed() -> void:
	_cfg = _fixture(func(d: Dictionary) -> void:
		(d["slots"] as Dictionary).erase("tower_5")
		(d["slots"] as Dictionary).erase("tower_6"))
	var p := BaseLayout.plan(_cfg, {"keepers_quarters": "tower_1"},
		PackedStringArray(["tower_1", "tower_2", "tower_3", "tower_4", "hut"]))
	assert_array(Array(_shows(p, ["tower_2", "tower_3", "tower_4", "tower_5", "tower_6"]))) \
		.contains_exactly([PLUS, PLUS, PLUS, CLOSED, CLOSED])
	assert_int(p["tower_5"]["opens_at"]).is_equal(0)


# --- 2-3. the houses ---------------------------------------------------------------------------

func test_house_places_show_their_rooms_and_close_until_their_beam() -> void:
	_start()
	_build_in("lamp_shed", "big_4")
	_build_in("shooting_range", "big_1")
	var p := _plan()
	assert_array(Array(_shows(p, ["big_1", "big_2", "big_3", "big_4"]))) \
		.contains_exactly([ROOM, PLUS, PLUS, ROOM])
	assert_array(Array(_rooms_in(p, ["big_1", "big_4"]))) \
		.contains_exactly(["shooting_range", "lamp_shed"])
	assert_array(Array(_shows(p, ["lean_1", "lean_2", "lean_attic"]))) \
		.contains_exactly([CLOSED, CLOSED, CLOSED])
	assert_int(p["lean_1"]["opens_at"]).is_equal(2)
	assert_int(_sim.upgrade_lighthouse()).is_equal(R.OK)
	assert_array(Array(_shows(_plan(), ["lean_1", "lean_2", "lean_attic"]))) \
		.contains_exactly([PLUS, PLUS, PLUS])


func test_selling_a_room_frees_only_its_slot_and_a_rebuild_takes_the_first_free_one() -> void:
	_start()
	for id in ["lamp_shed", "shooting_range", "sigil_room"]:  # tower floors 2, 3, 4
		_build(id)
	assert_int(_sim.sell_room("shooting_range")).is_equal(R.OK)
	var p := _plan()
	assert_array(Array(_shows(p, ["tower_2", "tower_3", "tower_4"]))) \
		.contains_exactly([ROOM, PLUS, ROOM])
	assert_array(Array(_rooms_in(p, ["tower_2", "tower_4"]))) \
		.contains_exactly(["lamp_shed", "sigil_room"])
	_build("shooting_range")
	assert_str(_plan()["tower_3"]["room"]).is_equal("shooting_range")


# --- 4. the water hut --------------------------------------------------------------------------

func test_the_sea_room_takes_the_hut_and_the_cliff_spot_is_gone() -> void:
	_start()
	var p := _plan()
	assert_str(p["hut"]["show"]).is_equal(PLUS)
	assert_bool(p.has("yard")).is_false()  # LT-290: one sea slot, no cliff spot
	_build("boathouse")
	p = _plan()
	assert_str(p["hut"]["room"]).is_equal("boathouse")
	for id in ["shooting_range", "powder_store"]:
		_build(id)
	assert_int(_sim.can_build_room("gun_yard")).is_equal(R.NO_FREE_SLOT)
	assert_str(_plan()["hut"]["room"]).is_equal("boathouse")


func test_an_empty_hut_with_no_sea_room_left_to_build_is_free() -> void:
	_start()
	# pure plan: both sea rooms "built" elsewhere, so nothing unbuilt fits the hut
	var built := {"keepers_quarters": "tower_1", "boathouse": "big_1", "gun_yard": "big_2"}
	var p := BaseLayout.plan(_cfg, built, _sim.slots_open())
	assert_str(p["hut"]["show"]).is_equal(FREE)


# --- 5. "+" on every open empty place that fits; closed cellars ---------------------------------

func test_plus_on_every_open_empty_place_some_unbuilt_room_fits() -> void:
	_start()
	_build("shooting_range")
	var p := _plan()
	assert_array(Array(_shows(p, ["tower_2", "tower_3", "tower_4", "big_1", "big_2", "big_3",
		"big_4", "hut"]))).contains_exactly([ROOM, PLUS, PLUS, PLUS, PLUS, PLUS, PLUS, PLUS])
	for sid in ["under_1", "under_2", "under_3"]:
		assert_str(p[sid]["show"]).is_equal(CLOSED)  # LT-290: drawn closed, no longer hidden
		assert_int(p[sid]["opens_at"]).is_equal(3)
	# every regular room "built": the open regular places that are empty are FREE
	var built := _sim.state.rooms.duplicate()
	for id: String in _cfg.rooms.rooms:
		if not built.has(id) and not _cfg.rooms.rooms[id].sea:
			built[id] = "elsewhere"
	p = BaseLayout.plan(_cfg, built, _sim.slots_open())
	assert_str(p["tower_3"]["show"]).is_equal(FREE)
	assert_str(p["hut"]["show"]).is_equal(PLUS)


# --- §3.4 overflow (behaviour 22) --------------------------------------------------------------

func test_the_shipped_table_fits_the_painting() -> void:
	assert_array(Array(BaseLayout.overflow(_shipped()))).is_empty()


func test_overflow_names_each_slot_the_painting_has_no_place_for() -> void:
	var extra := _fixture(func(d: Dictionary) -> void:
		(d["slots"] as Dictionary)["shed_1"] = {"name": "Shed", "group": "shed"}
		(d["slots"] as Dictionary)["shed_2"] = {"name": "Shed 2", "group": "shed"})
	var lines := BaseLayout.overflow(extra)
	assert_array(Array(lines)).has_size(2)
	assert_str(lines[0]).contains("shed_1")
	assert_str(lines[1]).contains("shed_2")
