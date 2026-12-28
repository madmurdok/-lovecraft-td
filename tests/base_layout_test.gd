class_name BaseLayoutTest
extends ConfigTestBase
## LT-226 (docs/design/LT-226-cutaway-art.md §4, §4.1, §3.4; §6.2 items 1-5): BaseLayout.plan,
## the slot state of every kit slot, driven by a real Simulation (build order, sell, rebuild)
## with the shipped config, and BaseLayout.overflow on modded fixtures. Prices do not matter
## (gold is topped up); the shipped table's shape does: 5 land/any annexes, 2 sea annexes,
## 3 floor rows at L1 up to 5 at L3, the Watch gallery pinned top. No frames: run once.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const ROOM := BaseLayout.ROOM
const PLUS := BaseLayout.PLUS
const FREE := BaseLayout.FREE
const LOCKED := BaseLayout.LOCKED
const CLOSED := BaseLayout.CLOSED
const HIDDEN := BaseLayout.HIDDEN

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


## §4: can_take(list) = an unbuilt annex of that list ("land": land and any, "sea": sea) still
## has a free cell.
func _can_take(side: String) -> bool:
	for id: String in _cfg.rooms.rooms:
		var room: RoomsConfig.Room = _cfg.rooms.rooms[id]
		if room.slot != RoomsConfig.SLOT_ANNEX or _sim.state.rooms.has(id):
			continue
		if (room.side == RoomsConfig.SIDE_SEA) != (side == RoomsConfig.SIDE_SEA):
			continue
		var cell: Variant = _sim.room_slot(id)
		if cell is Vector2i and cell != UiContext.NO_CELL:
			return true
	return false


func _plan(can_take := Callable()) -> Dictionary:
	if not can_take.is_valid():
		can_take = _can_take
	return BaseLayout.plan(_cfg, _sim.state.rooms.duplicate(), _sim.floor_slots(), can_take)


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


## Adds `n` copies of room `from` (ids `<prefix>_1`..), without people or needs.
static func _copies(d: Dictionary, from: String, prefix: String, n: int) -> void:
	var rooms: Dictionary = d["rooms"]
	for i in n:
		var r: Dictionary = (rooms[from] as Dictionary).duplicate(true)
		r.erase("people")
		r.erase("needs")
		r["name"] = "%s %d" % [prefix.capitalize(), i + 1]
		rooms["%s_%d" % [prefix, i + 1]] = r


# --- 1. the tower ------------------------------------------------------------------------------

func test_at_l1_the_keeper_is_on_the_ground_three_floors_are_plus_and_two_locked() -> void:
	_start()
	var p := _plan()
	assert_str(p["tower_1"]["show"]).is_equal(ROOM)
	assert_str(p["tower_1"]["room"]).is_equal("keepers_quarters")
	assert_array(Array(p["tower_1"]["rooms"])).contains_exactly(["keepers_quarters"])
	assert_array(Array(_shows(p, ["tower_2", "tower_3", "tower_4", "tower_5", "tower_6"]))) \
		.contains_exactly([PLUS, PLUS, PLUS, LOCKED, LOCKED])
	for sid in ["tower_2", "tower_3", "tower_4"]:
		assert_str(p[sid]["filter"]).is_equal(RoomsConfig.SLOT_FLOOR)
	assert_int(p["tower_5"]["opens_at"]).is_equal(2)
	assert_int(p["tower_6"]["opens_at"]).is_equal(3)
	for k in 6:
		assert_int(p["tower_%d" % (k + 1)]["row"]).is_equal(k)


func test_floor_rooms_fill_rows_bottom_up_and_the_pinned_room_takes_the_top_open_floor() -> void:
	_start()
	_build("shooting_range")  # the Watch gallery needs it
	_build("watch_gallery")  # shipped pin "top"
	_build("sigil_room")
	var p := _plan()
	assert_str(p["tower_2"]["room"]).is_equal("sigil_room")
	assert_str(p["tower_3"]["show"]).is_equal(PLUS)
	assert_str(p["tower_4"]["room"]).is_equal("watch_gallery")
	assert_str(p["tower_5"]["show"]).is_equal(LOCKED)
	assert_int(_sim.upgrade_lighthouse()).is_equal(R.OK)
	p = _plan()  # L2: the top open floor moves up and the pinned room with it
	assert_str(p["tower_4"]["show"]).is_equal(PLUS)
	assert_str(p["tower_5"]["room"]).is_equal("watch_gallery")
	assert_str(p["tower_6"]["show"]).is_equal(LOCKED)


func test_a_table_with_fewer_floor_rows_closes_the_tower_slots_above_them() -> void:
	_cfg = _fixture(func(d: Dictionary) -> void: d["floors_per_beam_level"] = 0)  # 3 rows
	var p := BaseLayout.plan(_cfg, {"keepers_quarters": 0}, 3, func(_s: String) -> bool: return true)
	assert_array(Array(_shows(p, ["tower_2", "tower_3", "tower_4", "tower_5", "tower_6"]))) \
		.contains_exactly([PLUS, PLUS, PLUS, CLOSED, CLOSED])


# --- 2-3. the houses ---------------------------------------------------------------------------

func test_land_and_any_annexes_fill_the_houses_in_build_order() -> void:
	_start()
	# Build order differs from rooms.json order (shooting_range, lamp_shed, shrine, powder_store).
	for id in ["lamp_shed", "shooting_range", "powder_store", "sigil_room", "shrine", "library",
			"observatory"]:
		_build(id)
	var p := _plan()
	assert_array(Array(_rooms_in(p, ["big_1", "big_2", "lean_1", "big_3", "big_4"]))) \
		.contains_exactly(["lamp_shed", "shooting_range", "powder_store", "shrine", "observatory"])
	assert_array(Array(_shows(p, BaseLayout.HOUSES))).contains_exactly(
		[ROOM, ROOM, ROOM, ROOM, ROOM, CLOSED, CLOSED])


func test_selling_an_annex_moves_the_later_ones_down_and_rebuilding_puts_it_last() -> void:
	_start()
	for id in ["lamp_shed", "shooting_range", "powder_store"]:
		_build(id)
	assert_int(_sim.sell_room("lamp_shed")).is_equal(R.OK)
	var p := _plan()
	assert_array(Array(_rooms_in(p, ["big_1", "big_2"]))) \
		.contains_exactly(["shooting_range", "powder_store"])
	assert_str(p["lean_1"]["show"]).is_equal(PLUS)
	_build("lamp_shed")
	p = _plan()
	assert_array(Array(_rooms_in(p, ["big_1", "big_2", "lean_1"]))) \
		.contains_exactly(["shooting_range", "powder_store", "lamp_shed"])


func test_an_any_annex_on_a_sea_cell_goes_to_a_house_never_to_the_sea_slots() -> void:
	_start()
	var built := _sim.state.rooms.duplicate()
	var sea_cell: Variant = _sim.room_slot("boathouse")  # a free sea cell
	assert_bool(sea_cell is Vector2i and sea_cell != UiContext.NO_CELL).is_true()
	built["lamp_shed"] = sea_cell
	var p := BaseLayout.plan(_cfg, built, _sim.floor_slots(), func(_s: String) -> bool: return true)
	assert_str(BaseLayout.slot_of(p, "lamp_shed")).is_equal("big_1")
	assert_str(p["hut"]["show"]).is_equal(PLUS)
	assert_str(p["hut"]["filter"]).is_equal(RoomsConfig.SIDE_SEA)
	assert_str(p["yard"]["show"]).is_equal(HIDDEN)


# --- 4. the sea slots --------------------------------------------------------------------------

func test_the_first_sea_annex_takes_the_hut_and_the_second_the_cliff_spot() -> void:
	_start()
	var p := _plan()
	assert_array(Array(_shows(p, BaseLayout.SEA))).contains_exactly([PLUS, HIDDEN])
	_build("boathouse")
	p = _plan()
	assert_str(p["hut"]["room"]).is_equal("boathouse")
	assert_str(p["yard"]["show"]).is_equal(PLUS)  # the Gun yard still has a sea cell
	assert_str(p["yard"]["filter"]).is_equal(RoomsConfig.SIDE_SEA)
	for id in ["shooting_range", "powder_store", "gun_yard"]:
		_build(id)
	p = _plan()
	assert_array(Array(_rooms_in(p, BaseLayout.SEA))).contains_exactly(["boathouse", "gun_yard"])


func test_an_empty_hut_is_free_never_hidden_and_an_unused_cliff_spot_is_hidden() -> void:
	_start()
	var none := func(_s: String) -> bool: return false
	var p := _plan(none)
	assert_array(Array(_shows(p, BaseLayout.SEA))).contains_exactly([FREE, HIDDEN])
	_build("boathouse")
	p = _plan(none)
	assert_array(Array(_shows(p, BaseLayout.SEA))).contains_exactly([ROOM, HIDDEN])


# --- 5. one "+" per list, later / closed / hidden ----------------------------------------------

func test_one_plus_per_list_only_while_its_rooms_have_a_cell() -> void:
	_start()
	_build("shooting_range")
	var p := _plan(func(_s: String) -> bool: return true)
	assert_array(Array(_shows(p, BaseLayout.HOUSES))).contains_exactly(
		[ROOM, PLUS, FREE, FREE, FREE, CLOSED, CLOSED])
	assert_str(p["big_2"]["filter"]).is_equal(RoomsConfig.SIDE_LAND)
	p = _plan(func(s: String) -> bool: return s == RoomsConfig.SIDE_SEA)
	assert_array(Array(_shows(p, BaseLayout.HOUSES))).contains_exactly(
		[ROOM, FREE, FREE, FREE, FREE, CLOSED, CLOSED])
	assert_str(p["hut"]["show"]).is_equal(PLUS)
	for sid in BaseLayout.UNDER:
		assert_str(p[sid]["show"]).is_equal(HIDDEN)


# --- §3.4 overflow (behaviour 22) --------------------------------------------------------------

func test_the_shipped_table_fits_the_painting() -> void:
	assert_array(Array(BaseLayout.overflow(_shipped()))).is_empty()


func test_overflow_names_each_case_a_modded_table_cannot_fit() -> void:
	var floors := _fixture(func(d: Dictionary) -> void: d["floors_base"] = 4)  # 4, 5, 6 rows
	assert_array(Array(BaseLayout.overflow(floors))).has_size(1)
	assert_str(BaseLayout.overflow(floors)[0]).contains("floor rows")
	var land := _fixture(func(d: Dictionary) -> void: _copies(d, "shooting_range", "shed", 3))
	assert_array(Array(BaseLayout.overflow(land))).has_size(1)  # 8 land/any annexes, 7 houses
	assert_str(BaseLayout.overflow(land)[0]).contains("land/any")
	var sea := _fixture(func(d: Dictionary) -> void: _copies(d, "boathouse", "skiff", 1))
	assert_array(Array(BaseLayout.overflow(sea))).has_size(1)  # 3 sea annexes, 2 sea slots
	assert_str(BaseLayout.overflow(sea)[0]).contains("sea")
	var all := _fixture(func(d: Dictionary) -> void:
		d["floors_base"] = 4
		_copies(d, "shooting_range", "shed", 3)
		_copies(d, "boathouse", "skiff", 1))
	assert_array(Array(BaseLayout.overflow(all))).has_size(3)
	var fits := _fixture(func(d: Dictionary) -> void: _copies(d, "shooting_range", "shed", 2))
	assert_array(Array(BaseLayout.overflow(fits))).is_empty()  # 7 land/any annexes fill the 7 houses
