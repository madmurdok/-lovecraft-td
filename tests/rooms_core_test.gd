class_name RoomsCoreTest
extends ConfigTestBase
## LT-220 (docs/design/LT-211-base-building.md §1-§4, §11 task 1; docs/design/LT-220/edit-map.md
## §6): the rooms core on the shipped board (spit_01) with the full room table of
## tests/fixtures/rooms_full.json (every rooms-on sim here builds its config from that fixture,
## not from data/rooms.json, which ships since LT-256 at other prices). Expected values come
## from the spec and the fixture. LT-290: rooms stand in the fixture's `slots` (scheme B: tower
## floors 2-4 and the big house at L1, floor 5 and the lean-to at L2, floor 6 and the cellars
## at L3, the water hut for one sea room); slot "" takes the first free one in file order.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
## LT-222: the shipped crew.json plus the Initiates row the fixture's Ritual chamber needs.
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7


## A config dir: the shipped data + the crew fixture (the shipped crew.json without rooms) +
## the fixture rooms, `fn(root)` may edit rooms.json; `with_rooms` false leaves rooms.json out.
func _cfg(fn := Callable(), with_rooms := true) -> GameConfig:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(
		CREW_FIXTURE if with_rooms else "res://data/crew.json"))
	if with_rooms:
		write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
		if fn.is_valid():
			edit(dir, "rooms.json", fn)
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _sim(fn := Callable(), with_rooms := true) -> Simulation:
	var sim := Simulation.new(_cfg(fn, with_rooms), SEED)
	sim.state.gold = 100000
	return sim


## Two distinct buildable cells that are not band cells.
func _cells(sim: Simulation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var band := sim.state.map.band_cells()
	for c in sim.state.map.grid.cells():
		if sim.state.map.is_buildable(c) and not band.has(c):
			out.append(c)
			if out.size() == 2:
				break
	assert_int(out.size()).is_equal(2)
	return out


func _events(sim: Simulation, type: SimEvent.Type) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for e in sim.drain_events():
		if e.type == type:
			out.append(e)
	return out


# --- exit scenario -------------------------------------------------------------------------

func test_harpooner_locked_until_boathouse_then_built_in_the_water_hut() -> void:
	var sim := _sim()
	var cell := _cells(sim)[0]
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.LOCKED)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.LOCKED)
	assert_int(sim.state.towers.size()).is_equal(0)
	assert_int(sim.can_hire("harpooner")).is_equal(R.NO_HIRE)
	assert_int(sim.can_build("rifleman", cell)).is_equal(R.OK)  # built-in Keeper's quarters
	assert_str(sim.room_slot("boathouse")).is_empty()  # LT-290: "" until built
	assert_str(sim.auto_slot("boathouse")).is_equal("hut")  # the one sea slot
	var gold := sim.state.gold
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(gold - 60)
	assert_str(sim.rooms_built()["boathouse"]).is_equal("hut")
	assert_str(sim.room_slot("boathouse")).is_equal("hut")
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.OK)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	assert_int(sim.state.towers.size()).is_equal(1)
	var built := _events(sim, SimEvent.Type.ROOM_BUILT)
	assert_int(built.size()).is_equal(1)
	assert_str(built[0].data["room"]).is_equal("boathouse")
	assert_int(built[0].data["cost"]).is_equal(60)
	assert_str(built[0].data["slot"]).is_equal("hut")
	assert_bool(built[0].data.has("cell") or built[0].data.has("floor")).is_false()


func test_build_room_through_the_command_table() -> void:
	var sim := _sim()
	assert_int(sim.issue("build_room", ["boathouse", ""])).is_equal(R.OK)
	assert_bool(sim.rooms_built().has("boathouse")).is_true()
	assert_int(sim.issue("build_room", ["boathouse", ""])).is_equal(R.ALREADY_BUILT)
	# LT-290: the log holds the slot actually used, not the "" asked for
	var log := sim.state.command_log.filter(func(c: Array) -> bool: return c[1] == "build_room")
	assert_array(log).is_equal([[log[0][0], "build_room", "boathouse", "hut"]])


# --- LOCKED order ----------------------------------------------------------------------------

func test_locked_is_checked_before_every_other_refusal_but_unknown_tower() -> void:
	var sim := _sim()
	var cells := _cells(sim)
	assert_int(sim.build_tower("rifleman", cells[0])).is_equal(R.OK)
	sim.state.gold = 0
	var water := Vector2i(-1, -1)
	for c in sim.state.map.grid.cells():
		if not sim.state.map.is_buildable(c):
			water = c
			break
	assert_bool(water != Vector2i(-1, -1)).is_true()
	# not buildable, occupied, no gold: each one is LOCKED while the tower is locked
	assert_int(sim.can_build("harpooner", water)).is_equal(R.LOCKED)
	assert_int(sim.can_build("harpooner", cells[0])).is_equal(R.LOCKED)
	assert_int(sim.can_build("harpooner", cells[1])).is_equal(R.LOCKED)
	assert_int(sim.can_build("no_such_tower", cells[1])).is_equal(R.UNKNOWN_TOWER)
	# an unlocked tower keeps its old order
	assert_int(sim.can_build("rifleman", water)).is_equal(R.NOT_BUILDABLE)
	assert_int(sim.can_build("rifleman", cells[0])).is_equal(R.OCCUPIED)
	assert_int(sim.can_build("rifleman", cells[1])).is_equal(R.NOT_ENOUGH_GOLD)


func test_every_tower_without_a_built_room_is_locked() -> void:
	var sim := _sim()
	var cell := _cells(sim)[0]
	for id: String in sim.config.towers:
		var want: int = R.OK if id == "rifleman" else R.LOCKED
		assert_int(sim.can_build(id, cell)).override_failure_message(id).is_equal(want)


# --- hiring (NO_HIRE) ------------------------------------------------------------------------

func _no_boathouse_people(root: Dictionary) -> void:
	root["rooms"]["boathouse"].erase("people")


func test_hire_through_the_room_and_through_the_build_price() -> void:
	var sim := _sim()
	var cell := _cells(sim)[0]
	assert_int(sim.can_hire("harpooner")).is_equal(R.NO_HIRE)
	assert_int(sim.can_hire("dynamite_crew")).is_equal(R.NO_HIRE)
	assert_int(sim.can_hire("rifleman")).is_equal(R.OK)
	assert_int(sim.hire("harpooner")).is_equal(R.NO_HIRE)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.can_hire("harpooner")).is_equal(R.OK)
	# the build price hires on the spot again: def.cost with an empty reserve
	assert_int(sim.build_price("harpooner")).is_equal(sim.config.towers["harpooner"].cost)
	var gold := sim.state.gold
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	assert_int(gold - sim.state.gold).is_equal(sim.config.towers["harpooner"].cost)


func test_unhireable_kind_builds_only_from_the_reserve_at_frame_price() -> void:
	var sim := _sim(_no_boathouse_people)
	var cell := _cells(sim)[0]
	var k: CrewConfig.CrewKind = sim.config.crew.crews["harpooner"]
	var frame: int = sim.config.towers["harpooner"].cost - k.per_tower * k.hire
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)  # tower open, nobody to hire
	assert_int(sim.can_hire("harpooner")).is_equal(R.NO_HIRE)
	assert_int(sim.hire("harpooner")).is_equal(R.NO_HIRE)
	assert_int(sim.build_price("harpooner")).is_equal(frame)
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.NO_HIRE)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.NO_HIRE)
	# NO_HIRE sits after OCCUPIED / NOT_BUILDABLE and before NOT_ENOUGH_GOLD
	sim.state.gold = 0
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.NO_HIRE)
	sim.state.gold = 100000
	# a reserve that covers the need lets the build through at the frame price
	sim.state.crew["harpooner"] = k.per_tower
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.OK)
	var gold := sim.state.gold
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	assert_int(gold - sim.state.gold).is_equal(frame)
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(0)


# --- slots (LT-290) -------------------------------------------------------------------------

func test_slot_empty_string_takes_the_first_open_free_slot_in_file_order() -> void:
	var sim := _sim()
	# order obeys the needs chain; a sea room skips the regular slots, a regular one the hut
	for step: Array in [["boathouse", "hut"], ["shooting_range", "tower_2"],
			["lamp_shed", "tower_3"], ["sigil_room", "tower_4"], ["shrine", "big_1"],
			["powder_store", "big_2"]]:
		var id: String = step[0]
		assert_str(sim.auto_slot(id)).override_failure_message(id).is_equal(step[1])
		assert_int(sim.build_room(id)).override_failure_message(id).is_equal(R.OK)
		assert_str(sim.rooms_built()[id]).override_failure_message(id).is_equal(step[1])
	assert_str(sim.rooms_built()["keepers_quarters"]).is_equal("tower_1")  # built in, untouched


func test_sea_room_has_no_free_slot_once_the_hut_is_taken() -> void:
	var sim := _sim()
	for id: String in ["boathouse", "shooting_range", "powder_store"]:
		assert_int(sim.build_room(id)).override_failure_message(id).is_equal(R.OK)
	assert_int(sim.can_build_room("gun_yard")).is_equal(R.NO_FREE_SLOT)
	assert_int(sim.build_room("gun_yard")).is_equal(R.NO_FREE_SLOT)
	assert_str(sim.auto_slot("gun_yard")).is_empty()
	# gold stays: a refused build changes nothing
	var gold := sim.state.gold
	sim.build_room("gun_yard")
	assert_int(sim.state.gold).is_equal(gold)
	assert_bool(sim.rooms_built().has("gun_yard")).is_false()
	# the regular places are untouched by a taken hut
	assert_int(sim.can_build_room("lamp_shed")).is_equal(R.OK)


# --- build_room refusal order ----------------------------------------------------------------

func test_build_room_refusal_order() -> void:
	var sim := _sim()
	assert_int(sim.can_build_room("no_such_room")).is_equal(R.UNKNOWN_ROOM)
	assert_int(sim.can_build_room("keepers_quarters")).is_equal(R.ALREADY_BUILT)  # built-in
	assert_int(sim.can_build_room("shrine")).is_equal(R.ROOM_NEEDS)
	sim.state.gold = 0
	assert_int(sim.can_build_room("shrine")).is_equal(R.ROOM_NEEDS)  # needs before gold
	assert_int(sim.can_build_room("boathouse")).is_equal(R.NOT_ENOUGH_GOLD)
	assert_int(sim.build_room("boathouse")).is_equal(R.NOT_ENOUGH_GOLD)
	assert_bool(sim.rooms_built().has("boathouse")).is_false()
	sim.state.gold = 60
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(0)
	assert_int(sim.can_build_room("boathouse")).is_equal(R.ALREADY_BUILT)


# --- places run out and grow with the beam (LT-290 scheme B) --------------------------------

func test_regular_places_run_out_and_grow_with_the_beam_level() -> void:
	var sim := _sim()
	assert_str(sim.rooms_built()["keepers_quarters"]).is_equal("tower_1")  # built in
	# 7 regular places at L1: tower floors 2-4, then the big house
	for step: Array in [["sigil_room", "tower_2"], ["shooting_range", "tower_3"],
			["library", "tower_4"], ["watch_gallery", "big_1"], ["lamp_shed", "big_2"],
			["shrine", "big_3"], ["powder_store", "big_4"]]:
		assert_int(sim.build_room(step[0])).override_failure_message(step[0]).is_equal(R.OK)
		assert_str(sim.rooms_built()[step[0]]).override_failure_message(step[0]) \
			.is_equal(step[1])
	sim.state.gold = 0
	assert_int(sim.can_build_room("ritual_chamber")).is_equal(R.NO_FREE_SLOT)  # before gold
	sim.state.gold = 100000
	assert_int(sim.build_room("ritual_chamber")).is_equal(R.NO_FREE_SLOT)
	assert_bool(sim.rooms_built().has("ritual_chamber")).is_false()
	sim.state.lighthouse_level = 1  # beam L2 opens tower floor 5 and the lean-to
	assert_str(sim.auto_slot("ritual_chamber")).is_equal("tower_5")
	assert_int(sim.build_room("ritual_chamber")).is_equal(R.OK)
	assert_str(sim.rooms_built()["ritual_chamber"]).is_equal("tower_5")
	assert_int(sim.build_room("tillinghast_lab")).is_equal(R.OK)
	assert_str(sim.rooms_built()["tillinghast_lab"]).is_equal("lean_1")
	assert_array(Array(sim.slots_open())).contains(["tower_5", "lean_1", "lean_2", "lean_attic"])
	assert_array(Array(sim.slots_open())).not_contains(["tower_6", "under_1"])


# --- dawn arrivals ---------------------------------------------------------------------------

func test_dawn_brings_the_rooms_people_up_to_the_beds() -> void:
	var sim := _sim()
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	sim.drain_events()
	sim.on_dawn(1)
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(1)
	assert_int(sim.crew_reserve().get("rifleman", 0)).is_equal(1)  # built-in room, from the start
	assert_int(sim.crew_reserve().get("dynamite_crew", 0)).is_equal(0)  # its room is not built
	var arrivals := 0
	for e in _events(sim, SimEvent.Type.CREW_CHANGED):
		if e.data.get("reason") == "arrive":
			arrivals += 1
	assert_int(arrivals).is_equal(2)
	for n in range(2, 8):
		sim.on_dawn(n)
	# beds 4 for both: the reserve stops at the beds
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(4)
	assert_int(sim.crew_reserve().get("rifleman", 0)).is_equal(4)
	sim.drain_events()
	sim.on_dawn(8)
	assert_int(_events(sim, SimEvent.Type.CREW_CHANGED).size()).is_equal(0)  # full: no event


func test_dawn_beds_count_the_men_on_towers_and_arrive_is_capped_by_the_free_beds() -> void:
	var sim := _sim(func(root: Dictionary) -> void:
		root["rooms"]["boathouse"]["people"] = {"kind": "harpooner", "arrive": 3, "beds": 4})
	var cell := _cells(sim)[0]
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)  # 2 men on the tower
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(0)
	sim.on_dawn(1)  # 4 beds - 2 men on the tower = 2 free, arrive 3 -> 2
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(2)
	sim.on_dawn(2)
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(2)


func test_no_dawn_arrivals_before_the_room_is_built() -> void:
	var sim := _sim()
	sim.on_dawn(1)
	assert_int(sim.crew_reserve().get("harpooner", 0)).is_equal(0)
	assert_int(sim.crew_reserve().get("coast_battery", 0)).is_equal(0)


# --- sanity reserve --------------------------------------------------------------------------

func test_room_sanity_reserve_survives_tower_build_and_sale() -> void:
	var sim := _sim()
	var max_s: float = sim.config.sanity.max_sanity
	var cell := _cells(sim)[0]
	assert_float(sim.state.sanity_cap).is_equal(max_s)
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)  # sanity_reserve 5
	assert_float(sim.state.sanity_cap).is_equal(max_s - 5.0)
	var caps := _events(sim, SimEvent.Type.SANITY_CAP_CHANGED)
	assert_int(caps.size()).is_equal(1)
	assert_str(caps[0].data["reason"]).is_equal("room")
	assert_int(sim.build_tower("elder_sign", cell)).is_equal(R.OK)
	var tower_reserve: float = sim.config.towers["elder_sign"].levels[0].sanity_reserve
	assert_float(tower_reserve).is_greater(0.0)
	assert_float(sim.state.sanity_cap).is_equal(max_s - 5.0 - tower_reserve)
	var tid: int = sim.state.towers[0].id
	assert_int(sim.sell_tower(tid)).is_equal(R.OK)
	assert_float(sim.state.sanity_cap).is_equal(max_s - 5.0)  # the room's share stays held


func test_room_reserves_add_up_and_a_room_without_one_changes_no_cap() -> void:
	var sim := _sim()
	var max_s: float = sim.config.sanity.max_sanity
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_float(sim.state.sanity_cap).is_equal(max_s)
	assert_int(_events(sim, SimEvent.Type.SANITY_CAP_CHANGED).size()).is_equal(0)
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
	assert_int(sim.build_room("library")).is_equal(R.OK)
	assert_int(sim.build_room("watch_gallery")).is_equal(R.ROOM_NEEDS)
	assert_int(sim.build_room("ritual_chamber")).is_equal(R.OK)  # reserve 10
	assert_float(sim.state.sanity_cap).is_equal(max_s - 15.0)


# --- branch locks ----------------------------------------------------------------------------

func test_l3_branches_are_locked_until_their_room_is_built() -> void:
	var sim := _sim()
	var cell := _cells(sim)[0]
	assert_int(sim.build_tower("rifleman", cell)).is_equal(R.OK)
	var tid: int = sim.state.towers[0].id
	assert_int(sim.upgrade_tower(tid, "")).is_equal(R.OK)  # L1 -> L2 needs no room
	assert_int(sim.can_upgrade(tid, "")).is_equal(R.NEED_BRANCH)  # NEED_BRANCH before LOCKED
	assert_int(sim.can_upgrade(tid, "a")).is_equal(R.LOCKED)
	assert_int(sim.can_upgrade(tid, "b")).is_equal(R.LOCKED)
	assert_int(sim.can_upgrade(tid, "x")).is_equal(R.BAD_BRANCH)  # not a branch at all
	assert_int(sim.upgrade_branches_of(tid).size()).is_equal(0)
	sim.state.gold = 0
	assert_int(sim.can_upgrade(tid, "b")).is_equal(R.LOCKED)  # before gold
	sim.state.gold = 100000
	assert_int(sim.upgrade_tower(tid, "b")).is_equal(R.LOCKED)
	assert_int(sim.state.towers[0].level).is_equal(1)  # level is 0-based: 1 = L2
	# shooting range opens b only
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)
	assert_array(Array(sim.upgrade_branches_of(tid))).is_equal(["b"])
	assert_int(sim.can_upgrade(tid, "a")).is_equal(R.LOCKED)
	assert_int(sim.can_upgrade(tid, "b")).is_equal(R.OK)
	# watch gallery (floor, needs the range) opens a
	assert_int(sim.build_room("watch_gallery")).is_equal(R.OK)
	assert_array(Array(sim.upgrade_branches_of(tid))).is_equal(["a", "b"])
	assert_int(sim.upgrade_tower(tid, "a")).is_equal(R.OK)
	assert_int(sim.state.towers[0].level).is_equal(2)  # L3


func test_a_branch_no_room_names_is_open() -> void:
	var sim := _sim()
	var cell := _cells(sim)[0]
	assert_int(sim.build_room("lamp_shed")).is_equal(R.OK)  # opens tower:searchlight
	assert_int(sim.build_tower("searchlight", cell)).is_equal(R.OK)
	var tid: int = sim.state.towers[0].id
	assert_int(sim.upgrade_tower(tid, "")).is_equal(R.OK)
	assert_array(Array(sim.upgrade_branches_of(tid))).is_equal(["a", "b"])
	assert_int(sim.can_upgrade(tid, "a")).is_equal(R.OK)


# --- rooms absent / off ----------------------------------------------------------------------

func _assert_rooms_inert(sim: Simulation) -> void:
	var cell := _cells(sim)[0]
	assert_bool(sim.rooms_on()).is_false()
	assert_dict(sim.rooms_built()).is_empty()
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.OK)
	assert_int(sim.can_hire("harpooner")).is_equal(R.OK)
	assert_int(sim.can_build_room("boathouse")).is_equal(R.UNKNOWN_ROOM)
	assert_int(sim.build_room("boathouse")).is_equal(R.UNKNOWN_ROOM)
	assert_int(sim.build_tower("elder_sign", cell)).is_equal(R.OK)
	assert_int(sim.upgrade_tower(sim.state.towers[0].id, "")).is_equal(R.OK)
	assert_array(Array(sim.upgrade_branches_of(sim.state.towers[0].id))).is_equal(["a", "b"])
	sim.on_dawn(1)
	assert_int(sim.crew_reserve().get("rifleman", 0)).is_equal(0)  # no arrivals
	assert_float(sim.state.sanity_cap).is_equal(
		sim.config.sanity.max_sanity - sim.state.towers[0].stats().sanity_reserve)


func test_rooms_absent_nothing_is_locked_and_no_rooms_exist() -> void:
	var sim := _sim(Callable(), false)
	assert_object(sim.config.rooms).is_null()
	_assert_rooms_inert(sim)


func test_rooms_disabled_behaves_like_absent() -> void:
	var sim := _sim(func(root: Dictionary) -> void: root["enabled"] = false)
	assert_object(sim.config.rooms).is_not_null()
	_assert_rooms_inert(sim)
