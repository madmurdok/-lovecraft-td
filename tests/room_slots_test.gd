class_name RoomSlotsTest
extends ConfigTestBase
## LT-290 (docs/design/LT-290-free-building.md §2.1, §2.2, §10 items 2, 4-7, 9, 11, 12): building
## a room in a named place, the place refusals and their order, a refusal that changes nothing,
## the replay of a log with rooms, and the readable config errors of the `slots` block. Rules
## come from the fixture tests/fixtures/rooms_full.json (scheme B: tower floors 2-4 and the big
## house open at beam L1, floor 5 and the lean-to at L2, floor 6 and the cellars at L3, one sea
## slot "hut"; Keeper's quarters built in at tower_1; Shrine needs the Sigil room). No price
## is assumed: gold is set far above every cost. Fixture edits come back with sorted keys, so
## every test that cares where a room goes names its slot.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7
const RICH := 100000


func _load(fn := Callable()) -> ConfigLoadResult:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	if fn.is_valid():
		edit(dir, "rooms.json", fn)
	return ConfigLoader.load_dir(dir)


func _sim(fn := Callable()) -> Simulation:
	var r := _load(fn)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var sim := Simulation.new(r.config, SEED)
	sim.state.gold = RICH
	return sim


## Everything a refused build must leave as it was.
func _state_of(sim: Simulation) -> Dictionary:
	return {
		"gold": sim.state.gold,
		"rooms": sim.rooms_built(),
		"room_ids": sim.rooms_built().keys(),
		"today": Array(sim.rooms_today()),
		"log": sim.state.command_log.size(),
		"open": Array(sim.slots_open()),
	}


func _assert_refused_changes_nothing(sim: Simulation, id: String, slot: String,
		want: R) -> void:
	sim.drain_events()
	var before := _state_of(sim)
	assert_int(sim.can_build_room(id, slot)).override_failure_message(
		"can %s in %s" % [id, slot]).is_equal(want)
	assert_int(sim.issue("build_room", [id, slot])).override_failure_message(
		"issue %s in %s" % [id, slot]).is_equal(want)
	assert_int(sim.build_room(id, slot)).is_equal(want)
	assert_dict(_state_of(sim)).override_failure_message("%s in %s changed the state" % [id, slot]) \
		.is_equal(before)
	assert_array(sim.drain_events()).override_failure_message(
		"%s in %s emitted events" % [id, slot]).is_empty()


# --- §10 item 2: a named slot --------------------------------------------------------------

func test_a_named_slot_takes_the_room_and_the_log_holds_it() -> void:
	var sim := _sim()
	assert_int(sim.issue("build_room", ["lamp_shed", "big_3"])).is_equal(R.OK)
	assert_str(sim.rooms_built()["lamp_shed"]).is_equal("big_3")
	assert_str(sim.room_slot("lamp_shed")).is_equal("big_3")
	var log := sim.state.command_log.filter(func(c: Array) -> bool: return c[1] == "build_room")
	assert_array(log).is_equal([[log[0][0], "build_room", "lamp_shed", "big_3"]])
	# the auto-pick is untouched by a named build: the first free regular place is still floor 2
	assert_str(sim.auto_slot("shooting_range")).is_equal("tower_2")


# --- §10 items 4-7: each place refusal, and nothing changes ---------------------------------

func test_a_taken_slot_is_refused_and_nothing_changes() -> void:
	var sim := _sim()
	assert_int(sim.build_room("lamp_shed", "big_1")).is_equal(R.OK)
	_assert_refused_changes_nothing(sim, "shooting_range", "big_1", R.SLOT_TAKEN)
	# the built-in room holds its slot like any other
	_assert_refused_changes_nothing(sim, "shooting_range", "tower_1", R.SLOT_TAKEN)
	assert_str(sim.rooms_built()["lamp_shed"]).is_equal("big_1")


func test_a_regular_room_in_the_sea_slot_and_a_sea_room_in_a_regular_slot_are_wrong() -> void:
	var sim := _sim()
	_assert_refused_changes_nothing(sim, "lamp_shed", "hut", R.WRONG_SLOT)
	_assert_refused_changes_nothing(sim, "boathouse", "big_1", R.WRONG_SLOT)
	# each still goes in a place of its own kind
	assert_int(sim.can_build_room("lamp_shed", "big_1")).is_equal(R.OK)
	assert_int(sim.can_build_room("boathouse", "hut")).is_equal(R.OK)


func test_a_slot_above_the_beam_is_closed_until_the_beam_reaches_it() -> void:
	var sim := _sim()
	_assert_refused_changes_nothing(sim, "lamp_shed", "tower_5", R.SLOT_CLOSED)
	_assert_refused_changes_nothing(sim, "lamp_shed", "lean_2", R.SLOT_CLOSED)
	assert_int(sim.issue("upgrade_lighthouse", [])).is_equal(R.OK)  # beam L2
	assert_int(sim.build_room("lamp_shed", "lean_2")).is_equal(R.OK)
	assert_str(sim.rooms_built()["lamp_shed"]).is_equal("lean_2")
	# L3 places stay closed at L2
	assert_int(sim.can_build_room("shooting_range", "under_1")).is_equal(R.SLOT_CLOSED)


func test_an_unknown_slot_is_no_such_slot() -> void:
	var sim := _sim()
	_assert_refused_changes_nothing(sim, "lamp_shed", "no_such_slot", R.NO_SUCH_SLOT)
	_assert_refused_changes_nothing(sim, "boathouse", "no_such_slot", R.NO_SUCH_SLOT)


# --- §2.2 check order ------------------------------------------------------------------------

func test_needs_comes_before_every_place_refusal() -> void:
	var sim := _sim()
	assert_int(sim.build_room("lamp_shed", "big_1")).is_equal(R.OK)
	# the Shrine needs the Sigil room; each slot would be refused for its own reason
	for slot: String in ["", "no_such_slot", "hut", "tower_6", "big_1", "tower_1"]:
		assert_int(sim.can_build_room("shrine", slot)).override_failure_message(slot) \
			.is_equal(R.ROOM_NEEDS)
	# Gun yard (sea, needs the Powder store) in a regular closed slot: still the needs
	assert_int(sim.can_build_room("gun_yard", "tower_6")).is_equal(R.ROOM_NEEDS)


func test_the_place_refusals_come_in_the_documented_order() -> void:
	var sim := _sim()
	# WRONG_SLOT before SLOT_CLOSED: a sea room in a closed regular slot
	assert_int(sim.can_build_room("boathouse", "tower_6")).is_equal(R.WRONG_SLOT)
	# WRONG_SLOT before SLOT_TAKEN: a sea room in the slot the built-in room holds
	assert_int(sim.can_build_room("boathouse", "tower_1")).is_equal(R.WRONG_SLOT)
	# SLOT_CLOSED before SLOT_TAKEN: a room left in a place whose beam is now above the level
	sim.state.lighthouse_level = 1
	assert_int(sim.build_room("lamp_shed", "tower_5")).is_equal(R.OK)
	sim.state.lighthouse_level = 0
	assert_int(sim.can_build_room("shooting_range", "tower_5")).is_equal(R.SLOT_CLOSED)


func test_the_place_comes_before_gold() -> void:
	var sim := _sim()
	assert_int(sim.build_room("lamp_shed", "big_1")).is_equal(R.OK)
	sim.state.gold = 0
	assert_int(sim.can_build_room("shooting_range", "no_such_slot")).is_equal(R.NO_SUCH_SLOT)
	assert_int(sim.can_build_room("shooting_range", "hut")).is_equal(R.WRONG_SLOT)
	assert_int(sim.can_build_room("shooting_range", "tower_5")).is_equal(R.SLOT_CLOSED)
	assert_int(sim.can_build_room("shooting_range", "big_1")).is_equal(R.SLOT_TAKEN)
	assert_int(sim.can_build_room("shooting_range", "big_2")).is_equal(R.NOT_ENOUGH_GOLD)


# --- §10 items 9 and 11: sale, rebuild elsewhere, replay -------------------------------------

## A log with auto-picked builds, a named build, a sale and a rebuild that lands in another
## place replays into a fresh sim to the same rooms, in the same order, and the same gold.
func test_replay_of_a_log_with_rooms_reproduces_the_rooms_exactly() -> void:
	var a := _sim()
	for step: Array in [["boathouse", ""], ["sigil_room", ""], ["lamp_shed", "big_3"],
			["shooting_range", ""]]:
		assert_int(a.issue("build_room", step)).override_failure_message(str(step)) \
			.is_equal(R.OK)
	assert_str(a.rooms_built()["sigil_room"]).is_equal("tower_2")
	assert_int(a.issue("sell_room", ["sigil_room"])).is_equal(R.OK)
	assert_int(a.issue("build_room", ["powder_store", ""])).is_equal(R.OK)
	assert_str(a.rooms_built()["powder_store"]).is_equal("tower_2")  # the freed place
	assert_int(a.issue("build_room", ["sigil_room", ""])).is_equal(R.OK)
	assert_str(a.rooms_built()["sigil_room"]).is_equal("tower_4")  # rebuilt elsewhere
	assert_str(a.rooms_built()["shooting_range"]).is_equal("tower_3")  # the others kept theirs
	assert_str(a.rooms_built()["lamp_shed"]).is_equal("big_3")
	# no logged build_room holds "": the replay never re-runs the auto-pick
	for entry: Array in a.state.command_log:
		if entry[1] == "build_room":
			assert_str(entry[3]).override_failure_message(str(entry)).is_not_empty()
	var b := _sim()
	for entry: Array in a.state.command_log:
		assert_int(b.replay_command(entry)).override_failure_message(str(entry)).is_equal(R.OK)
	assert_array(b.rooms_built().keys()).is_equal(a.rooms_built().keys())
	assert_array(b.rooms_built().values()).is_equal(a.rooms_built().values())
	assert_int(b.state.gold).is_equal(a.state.gold)
	assert_array(Array(b.rooms_today())).is_equal(Array(a.rooms_today()))


## A logged named slot is honoured on replay even where the auto-pick would choose another.
func test_replay_puts_a_logged_room_in_its_logged_slot() -> void:
	var a := _sim()
	assert_int(a.issue("build_room", ["lamp_shed", "big_4"])).is_equal(R.OK)
	var b := _sim()
	assert_str(b.auto_slot("lamp_shed")).is_equal("tower_2")
	for entry: Array in a.state.command_log:
		assert_int(b.replay_command(entry)).is_equal(R.OK)
	assert_str(b.rooms_built()["lamp_shed"]).is_equal("big_4")


# --- §10 item 12: config errors, each readable at its path -----------------------------------

func _beam_levels() -> int:
	var r := _load()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config.economy.beam.levels.size()


func test_a_missing_slots_block_is_one_error_with_no_follow_ons() -> void:
	var r := _load(func(d: Dictionary) -> void: d.erase("slots"))
	assert_rejected(r, "rooms.json", "slots", "LT-290")
	assert_array(r.errors).override_failure_message("\n".join(r.errors)).has_size(1)


func test_an_empty_slots_block_is_one_error_with_no_follow_ons() -> void:
	var r := _load(func(d: Dictionary) -> void: d["slots"] = {})
	assert_rejected(r, "rooms.json", "slots", "empty")
	assert_array(r.errors).override_failure_message("\n".join(r.errors)).has_size(1)


func test_old_room_table_keys_are_readable_errors_at_their_path() -> void:
	var cases := [
		["floors_base", func(d: Dictionary) -> void: d["floors_base"] = 4],
		["floors_per_beam_level", func(d: Dictionary) -> void: d["floors_per_beam_level"] = 1],
		["rooms.lamp_shed.slot", func(d: Dictionary) -> void: d["rooms"]["lamp_shed"]["slot"] = "floor"],
		["rooms.boathouse.side", func(d: Dictionary) -> void: d["rooms"]["boathouse"]["side"] = "sea"],
	]
	for c: Array in cases:
		var r := _load(c[1])
		assert_rejected(r, "rooms.json", c[0], "LT-290")


func test_a_slot_beam_must_be_a_level_the_lighthouse_has() -> void:
	var top := _beam_levels()
	assert_rejected(_load(func(d: Dictionary) -> void: d["slots"]["big_1"]["beam"] = 0),
		"rooms.json", "slots.big_1.beam")
	assert_rejected(_load(func(d: Dictionary) -> void: d["slots"]["big_1"]["beam"] = top + 1),
		"rooms.json", "slots.big_1.beam", "L%d" % (top + 1))
	var r := _load(func(d: Dictionary) -> void: d["slots"]["big_1"]["beam"] = top)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_int(r.config.rooms.slots["big_1"].beam).is_equal(top)


func test_slot_fields_name_is_required_and_unknown_fields_are_refused() -> void:
	assert_rejected(_load(func(d: Dictionary) -> void: d["slots"]["big_1"].erase("name")),
		"rooms.json", "slots.big_1.name")
	assert_rejected(_load(func(d: Dictionary) -> void: d["slots"]["big_1"]["colour"] = "red"),
		"rooms.json", "slots.big_1.colour")


func test_a_built_in_room_must_stand_in_a_known_regular_slot_open_at_l1() -> void:
	var kq := "rooms.keepers_quarters.built_in"
	assert_rejected(_load(func(d: Dictionary) -> void:
		d["rooms"]["keepers_quarters"]["built_in"] = "hut"), "rooms.json", kq, "sea slot")
	assert_rejected(_load(func(d: Dictionary) -> void:
		d["rooms"]["keepers_quarters"]["built_in"] = "tower_5"), "rooms.json", kq, "L2")
	assert_rejected(_load(func(d: Dictionary) -> void:
		d["rooms"]["keepers_quarters"]["built_in"] = "no_such_slot"), "rooms.json", kq,
		"no_such_slot")


func test_two_built_in_rooms_in_one_slot_and_a_sea_built_in_are_refused() -> void:
	assert_rejected(_load(func(d: Dictionary) -> void:
		d["rooms"]["second_keep"] = {"name": "Second keep", "built_in": "tower_1", "cost": 0}),
		"rooms.json", "rooms.second_keep.built_in", "keepers_quarters")
	assert_rejected(_load(func(d: Dictionary) -> void:
		d["rooms"]["keepers_quarters"]["sea"] = true), "rooms.json", "rooms.keepers_quarters.sea")


func test_a_sea_room_with_no_sea_slot_is_an_error_at_its_sea_flag() -> void:
	var r := _load(func(d: Dictionary) -> void: d["slots"].erase("hut"))
	assert_rejected(r, "rooms.json", "rooms.boathouse.sea", "sea")
	assert_rejected(r, "rooms.json", "rooms.gun_yard.sea", "sea")
	# the regular rooms are fine
	assert_bool(has_error(r, "rooms.json", "rooms.lamp_shed")).is_false()


## L2 of the S11 review: the only regular slot held by the built-in room leaves no place for a
## bought regular room, so the table is refused.
func test_a_table_whose_only_regular_slot_holds_the_built_in_room_is_refused() -> void:
	var r := _load(func(d: Dictionary) -> void:
		var slots: Dictionary = d["slots"]
		for sid: String in slots.keys():
			if sid != "tower_1" and sid != "hut":
				slots.erase(sid))
	assert_rejected(r, "rooms.json", "rooms.lamp_shed", "regular")
	# the built-in room itself and the sea rooms have their place
	assert_bool(has_error(r, "rooms.json", "rooms.keepers_quarters")).is_false()
	assert_bool(has_error(r, "rooms.json", "rooms.boathouse")).is_false()
	# one more regular slot is enough
	var ok := _load(func(d: Dictionary) -> void:
		var slots: Dictionary = d["slots"]
		for sid: String in slots.keys():
			if sid != "tower_1" and sid != "tower_2" and sid != "hut":
				slots.erase(sid))
	assert_bool(ok.ok).override_failure_message("\n".join(ok.errors)).is_true()
