class_name RoomsCoreTest
extends ConfigTestBase
## LT-220 (docs/design/LT-211-base-building.md §1-§4, §11 task 1; docs/design/LT-220/edit-map.md
## §6): the rooms core on the shipped board (spit_01) with the full room table of
## tests/fixtures/rooms_full.json (every rooms-on sim here builds its config from that fixture,
## not from data/rooms.json, which ships since LT-256 at other prices). Expected values come
## from the spec and the fixture, and the annex cell is checked against an independent
## recomputation of the owner's rule.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
## LT-222: the shipped crew.json plus the Initiates row the fixture's Ritual chamber needs.
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7
const BOATHOUSE_CELL := Vector2i(26, 6)  # edit-map §6: text (29,6), axial (26,6) on spit_01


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


## Independent oracle of the owner's rule: free band cell of `side` ("any" = all) with the
## fewest steps to any lighthouse cell, ties lower row then lower column.
func _oracle(sim: Simulation, side: String, taken: Array) -> Vector2i:
	var m := sim.state.map
	var best := Vector2i(-1, -1)
	var best_key := []
	for c in m.band_cells():
		if taken.has(c):
			continue
		var x := m.grid.centre(c).x
		var lx := m.lighthouse_centre().x
		var cell_side := "land" if x < lx else ("sea" if x > lx else "")
		if side != "any" and cell_side != side:
			continue
		var steps := 1000
		for l in m.lighthouse_cells():
			steps = mini(steps, m.grid.steps(c, l))
		var key := [steps, c.y, c.x]
		if best_key.is_empty() or key < best_key:
			best_key = key
			best = c
	return best


# --- exit scenario -------------------------------------------------------------------------

func test_harpooner_locked_until_boathouse_then_built_on_nearest_sea_cell() -> void:
	var sim := _sim()
	var cell := _cells(sim)[0]
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.LOCKED)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.LOCKED)
	assert_int(sim.state.towers.size()).is_equal(0)
	assert_int(sim.can_hire("harpooner")).is_equal(R.NO_HIRE)
	assert_int(sim.can_build("rifleman", cell)).is_equal(R.OK)  # built-in Keeper's quarters
	assert_vector(sim.room_slot("boathouse")).is_equal(BOATHOUSE_CELL)
	var gold := sim.state.gold
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(gold - 60)
	assert_vector(sim.rooms_built()["boathouse"]).is_equal(BOATHOUSE_CELL)
	assert_vector(sim.room_slot("boathouse")).is_equal(BOATHOUSE_CELL)
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.OK)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	assert_int(sim.state.towers.size()).is_equal(1)
	var built := _events(sim, SimEvent.Type.ROOM_BUILT)
	assert_int(built.size()).is_equal(1)
	assert_str(built[0].data["room"]).is_equal("boathouse")
	assert_int(built[0].data["cost"]).is_equal(60)
	assert_vector(built[0].data["cell"]).is_equal(BOATHOUSE_CELL)


func test_build_room_through_the_command_table() -> void:
	var sim := _sim()
	assert_int(sim.issue("build_room", ["boathouse"])).is_equal(R.OK)
	assert_bool(sim.rooms_built().has("boathouse")).is_true()
	assert_int(sim.issue("build_room", ["boathouse"])).is_equal(R.ALREADY_BUILT)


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


# --- annex cells -----------------------------------------------------------------------------

func test_annex_takes_the_nearest_free_cell_of_its_side_by_the_tie_rule() -> void:
	var sim := _sim()
	var m := sim.state.map
	var taken: Array = []
	var seen := {}
	# order obeys the needs chain; sides: boathouse sea, shooting_range land, lamp_shed any
	for step: Array in [["boathouse", "sea"], ["shooting_range", "land"], ["lamp_shed", "any"],
			["powder_store", "land"], ["gun_yard", "sea"], ["shrine", "land"]]:
		var id: String = step[0]
		if id == "shrine":
			assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
		var want := _oracle(sim, step[1], taken)
		assert_vector(sim.room_slot(id)).override_failure_message(id).is_equal(want)
		assert_int(sim.build_room(id)).override_failure_message(id).is_equal(R.OK)
		var cell: Vector2i = sim.rooms_built()[id]
		assert_vector(cell).override_failure_message(id).is_equal(want)
		assert_bool(m.band_cells().has(cell)).is_true()
		assert_bool(seen.has(cell)).override_failure_message("cell reused: %s" % id).is_false()
		seen[cell] = true
		taken.append(cell)
		var lx := m.lighthouse_centre().x
		if step[1] == "sea":
			assert_float(m.grid.centre(cell).x).is_greater(lx)
		elif step[1] == "land":
			assert_float(m.grid.centre(cell).x).is_less(lx)
	assert_vector(sim.rooms_built()["boathouse"]).is_equal(BOATHOUSE_CELL)


func test_annex_has_no_free_cell_once_its_side_is_full() -> void:
	var sim := _sim(func(root: Dictionary) -> void:
		for i in 40:
			root["rooms"]["sea_%d" % i] = {"name": "Sea %d" % i, "slot": "annex",
				"side": "sea", "cost": 1})
	var m := sim.state.map
	var sea := 0
	for c in m.band_cells():
		if m.grid.centre(c).x > m.lighthouse_centre().x:
			sea += 1
	assert_int(sea).is_greater(0)
	var cells := {}
	for i in sea:
		assert_int(sim.build_room("sea_%d" % i)).is_equal(R.OK)
		cells[sim.rooms_built()["sea_%d" % i]] = true
	assert_int(cells.size()).is_equal(sea)
	assert_int(sim.can_build_room("sea_%d" % sea)).is_equal(R.NO_FREE_SLOT)
	assert_int(sim.build_room("sea_%d" % sea)).is_equal(R.NO_FREE_SLOT)
	assert_vector(sim.room_slot("sea_%d" % sea)).is_equal(Vector2i(-1, -1))
	# gold stays: a refused build changes nothing
	var gold := sim.state.gold
	sim.build_room("sea_%d" % sea)
	assert_int(sim.state.gold).is_equal(gold)
	# the land side is untouched by a full sea side
	assert_int(sim.can_build_room("shooting_range")).is_equal(R.OK)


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


# --- floors ----------------------------------------------------------------------------------

func test_floor_slots_run_out_and_grow_with_the_beam_level() -> void:
	var sim := _sim()
	assert_int(sim.rooms_built()["keepers_quarters"]).is_equal(0)  # built-in: floor 0, no slot
	assert_int(sim.room_slot("sigil_room")).is_equal(1)
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)  # an annex takes no floor
	assert_int(sim.room_slot("library")).is_equal(2)
	assert_int(sim.build_room("library")).is_equal(R.OK)
	assert_int(sim.room_slot("watch_gallery")).is_equal(3)
	assert_int(sim.build_room("watch_gallery")).is_equal(R.OK)
	assert_int(sim.rooms_built()["watch_gallery"]).is_equal(3)
	# three floors used of floors_base 3 at lighthouse level 0
	sim.state.gold = 0
	assert_int(sim.can_build_room("ritual_chamber")).is_equal(R.NO_FREE_SLOT)  # before gold
	sim.state.gold = 100000
	assert_int(sim.build_room("ritual_chamber")).is_equal(R.NO_FREE_SLOT)
	assert_bool(sim.rooms_built().has("ritual_chamber")).is_false()
	sim.state.lighthouse_level = 1  # +floors_per_beam_level
	assert_int(sim.room_slot("ritual_chamber")).is_equal(4)
	assert_int(sim.build_room("ritual_chamber")).is_equal(R.OK)
	assert_int(sim.rooms_built()["ritual_chamber"]).is_equal(4)
	assert_int(sim.can_build_room("tillinghast_lab")).is_equal(R.ROOM_NEEDS)  # lamp_shed first
	assert_int(sim.build_room("lamp_shed")).is_equal(R.OK)
	assert_int(sim.can_build_room("tillinghast_lab")).is_equal(R.NO_FREE_SLOT)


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
