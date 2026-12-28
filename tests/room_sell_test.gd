class_name RoomSellTest
extends ConfigTestBase
## LT-223 S9 (docs/design/LT-223-base-screen.md §1-§3, §8; LT-211 §3.1): the same-day room sale
## on the shipped board with the room table of tests/fixtures/rooms_full.json (the pre-LT-256
## prices; data/rooms.json ships its own since LT-256). Sim ticks only, no frames. Expected
## values come from the spec and the fixture: costs 60 / 80 / 100, the refusal order, the
## sticky-slot rule (LT-290: a sale frees only its own slot).

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
## LT-222: the shipped crew.json plus the Initiates row the fixture's Ritual chamber needs.
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7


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


func _cell(sim: Simulation) -> Vector2i:
	var band := sim.state.map.band_cells()
	for c in sim.state.map.grid.cells():
		if sim.state.map.is_buildable(c) and not band.has(c):
			return c
	return Vector2i(-1, -1)


func _events(sim: Simulation, type: SimEvent.Type) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for e in sim.drain_events():
		if e.type == type:
			out.append(e)
	return out


func _night(sim: Simulation) -> void:
	sim.state.phase = SimEnums.Phase.WAVE  # no WaveDirector here: set the night directly


# --- the sale ----------------------------------------------------------------------------------

func test_same_day_sale_refunds_full_cost_frees_the_slot_and_relocks_the_tower() -> void:
	var sim := _sim()
	var cell := _cell(sim)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	var slot: String = sim.rooms_built()["boathouse"]
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.OK)
	var gold := sim.state.gold
	assert_array(sim.rooms_today()).contains_exactly(["boathouse"])
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.OK)
	assert_int(sim.sell_room("boathouse")).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(gold + 60)
	assert_bool(sim.rooms_built().has("boathouse")).is_false()
	assert_int(sim.rooms_today().size()).is_equal(0)
	assert_int(sim.can_build("harpooner", cell)).is_equal(R.LOCKED)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.LOCKED)
	# the slot is free again: the room takes the same one on a rebuild
	assert_str(sim.auto_slot("boathouse")).is_equal(slot)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_str(sim.rooms_built()["boathouse"]).is_equal(slot)


func test_sale_refund_follows_the_same_day_ratio() -> void:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	edit(dir, "economy.json", func(root: Dictionary) -> void:
		root["same_day_refund_ratio"] = 0.5)
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var sim := Simulation.new(r.config, SEED)
	sim.state.gold = 1000
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)  # cost 80
	assert_int(sim.state.gold).is_equal(920)
	assert_int(sim.sell_room("shooting_range")).is_equal(R.OK)
	assert_int(sim.state.gold).is_equal(960)  # roundi(80 x 0.5)


func test_sale_events_and_log_come_in_the_documented_order() -> void:
	var sim := _sim()
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)  # tower_2, sanity_reserve 5
	sim.drain_events()
	var ticks := sim.state.command_log.size()
	assert_int(sim.issue("sell_room", ["sigil_room"])).is_equal(R.OK)
	var types: Array[int] = []
	var sold: SimEvent
	for e in sim.drain_events():
		types.append(e.type)
		if e.type == SimEvent.Type.ROOM_SOLD:
			sold = e
	assert_array(types).contains_exactly([SimEvent.Type.ROOM_SOLD, SimEvent.Type.GOLD_CHANGED,
		SimEvent.Type.SANITY_CAP_CHANGED])
	assert_str(sold.data["room"]).is_equal("sigil_room")
	assert_int(sold.data["refund"]).is_equal(80)
	assert_str(sold.data["slot"]).is_equal("tower_2")  # LT-290: the slot id, no floor / cell
	assert_bool(sold.data.has("cell") or sold.data.has("floor")).is_false()
	assert_int(sim.state.command_log.size()).is_equal(ticks + 1)
	var entry: Array = sim.state.command_log.back()
	assert_str(entry[1]).is_equal("sell_room")
	assert_str(entry[2]).is_equal("sigil_room")


func test_sea_room_sale_reports_its_slot() -> void:
	var sim := _sim()
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	var slot: String = sim.rooms_built()["boathouse"]
	sim.drain_events()
	assert_int(sim.sell_room("boathouse")).is_equal(R.OK)
	var sold := _events(sim, SimEvent.Type.ROOM_SOLD)
	assert_int(sold.size()).is_equal(1)
	assert_str(sold[0].data["slot"]).is_equal(slot)
	assert_str(slot).is_equal("hut")


func test_a_refused_sale_changes_nothing_and_logs_nothing() -> void:
	var sim := _sim()
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
	assert_int(sim.build_room("library")).is_equal(R.OK)
	sim.drain_events()
	var gold := sim.state.gold
	var log_size := sim.state.command_log.size()
	assert_int(sim.sell_room("sigil_room")).is_equal(R.ROOM_IN_USE)
	assert_int(sim.state.gold).is_equal(gold)
	assert_bool(sim.rooms_built().has("sigil_room")).is_true()
	assert_int(sim.state.command_log.size()).is_equal(log_size)
	assert_int(sim.drain_events().size()).is_equal(0)


# --- refusals, in order ----------------------------------------------------------------------

func test_refusal_order_unknown_not_built_permanent_in_use_night() -> void:
	var sim := _sim()
	assert_int(sim.can_sell_room("no_such_room")).is_equal(R.UNKNOWN_ROOM)
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.NOT_BUILT)
	assert_int(sim.can_sell_room("keepers_quarters")).is_equal(R.ROOM_PERMANENT)  # built-in
	assert_int(sim.sell_room("keepers_quarters")).is_equal(R.ROOM_PERMANENT)
	assert_bool(sim.rooms_built().has("keepers_quarters")).is_true()
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)
	assert_int(sim.build_room("lamp_shed")).is_equal(R.OK)
	_night(sim)
	# a room nothing depends on is refused only by the night
	assert_int(sim.can_sell_room("lamp_shed")).is_equal(R.NOT_BUILD_PHASE)
	assert_int(sim.sell_room("lamp_shed")).is_equal(R.NOT_BUILD_PHASE)
	assert_bool(sim.rooms_built().has("lamp_shed")).is_true()


func test_in_use_is_checked_before_the_night() -> void:
	var sim := _sim()
	var cell := _cell(sim)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	_night(sim)
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.ROOM_IN_USE)


func test_permanent_is_checked_before_in_use() -> void:
	var sim := _sim()
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
	assert_int(sim.build_room("library")).is_equal(R.OK)
	sim.on_dawn(1)
	# sigil_room is also needed by the library, yet the earlier reason wins
	assert_int(sim.can_sell_room("sigil_room")).is_equal(R.ROOM_PERMANENT)
	assert_int(sim.can_sell_room("library")).is_equal(R.ROOM_PERMANENT)


func test_outcome_reached_comes_first() -> void:
	var sim := _sim()
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	sim.state.outcome = SimEnums.Outcome.LOST
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.OUTCOME_REACHED)
	assert_int(sim.can_sell_room("no_such_room")).is_equal(R.OUTCOME_REACHED)


func test_can_sell_agrees_with_sell_and_issue() -> void:
	var sim := _sim()
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.OK)
	assert_int(sim.issue("sell_room", ["boathouse"])).is_equal(R.OK)
	assert_int(sim.issue("sell_room", ["boathouse"])).is_equal(R.NOT_BUILT)


func test_rooms_off_sell_is_unknown_and_nothing_is_today() -> void:
	var sim := _sim(Callable(), false)
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.UNKNOWN_ROOM)
	assert_int(sim.sell_room("boathouse")).is_equal(R.UNKNOWN_ROOM)
	assert_int(sim.rooms_today().size()).is_equal(0)
	assert_int(sim.room_users("boathouse").size()).is_equal(0)


# --- permanence at dawn ----------------------------------------------------------------------

func test_dawn_clears_rooms_today_and_the_room_becomes_permanent() -> void:
	var sim := _sim()
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.build_room("lamp_shed")).is_equal(R.OK)
	assert_array(sim.rooms_today()).contains_exactly(["boathouse", "lamp_shed"])
	sim.on_dawn(1)
	assert_int(sim.rooms_today().size()).is_equal(0)
	assert_int(sim.can_sell_room("lamp_shed")).is_equal(R.ROOM_PERMANENT)
	assert_int(sim.sell_room("lamp_shed")).is_equal(R.ROOM_PERMANENT)
	# a room built after the dawn is today's again
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)
	assert_array(sim.rooms_today()).contains_exactly(["shooting_range"])
	assert_int(sim.can_sell_room("shooting_range")).is_equal(R.OK)


func test_dawn_clears_rooms_today_even_with_rooms_off() -> void:
	var sim := _sim(Callable(), false)
	sim.state.rooms_today["ghost"] = true
	sim.on_dawn(1)
	assert_int(sim.state.rooms_today.size()).is_equal(0)


# --- who depends on a room -------------------------------------------------------------------

func test_users_are_the_needing_rooms_then_the_standing_towers() -> void:
	var sim := _sim()
	var cell := _cell(sim)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.room_users("boathouse").size()).is_equal(0)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	assert_array(sim.room_users("boathouse")).contains_exactly(["Harpooner"])
	assert_int(sim.can_sell_room("boathouse")).is_equal(R.ROOM_IN_USE)
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
	assert_int(sim.build_room("library")).is_equal(R.OK)
	assert_array(sim.room_users("sigil_room")).contains_exactly(["Library"])
	assert_int(sim.can_sell_room("sigil_room")).is_equal(R.ROOM_IN_USE)
	# nothing needs the library: sellable (the tower of another room does not count)
	assert_int(sim.room_users("library").size()).is_equal(0)
	assert_int(sim.sell_room("library")).is_equal(R.OK)
	assert_int(sim.can_sell_room("sigil_room")).is_equal(R.OK)


func test_a_standing_l3_branch_keeps_the_room_that_opens_it() -> void:
	var sim := _sim()
	var cell := _cell(sim)
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)  # opens branch:rifleman.b
	assert_int(sim.build_tower("rifleman", cell)).is_equal(R.OK)  # keeper's quarters opens it
	var id: int = sim.state.towers[0].id
	assert_int(sim.upgrade_tower(id)).is_equal(R.OK)
	assert_int(sim.room_users("shooting_range").size()).is_equal(0)  # an L2 uses no branch
	assert_int(sim.upgrade_tower(id, "b")).is_equal(R.OK)
	var users := sim.room_users("shooting_range")
	assert_int(users.size()).is_equal(1)
	assert_str(users[0]).is_equal(sim.state.towers[0].def.branches["b"].name)  # the branch name
	assert_int(sim.can_sell_room("shooting_range")).is_equal(R.ROOM_IN_USE)


func test_a_second_built_opener_means_the_room_is_not_in_use() -> void:
	var sim := _sim(func(root: Dictionary) -> void:
		root["rooms"]["lamp_shed"]["opens"] = ["tower:searchlight", "tower:harpooner"])
	var cell := _cell(sim)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.build_room("lamp_shed")).is_equal(R.OK)
	assert_int(sim.build_tower("harpooner", cell)).is_equal(R.OK)
	assert_int(sim.room_users("boathouse").size()).is_equal(0)
	assert_int(sim.room_users("lamp_shed").size()).is_equal(0)
	assert_int(sim.sell_room("boathouse")).is_equal(R.OK)
	# the other one is now the only opener
	assert_array(sim.room_users("lamp_shed")).contains_exactly(["Harpooner"])
	assert_int(sim.can_sell_room("lamp_shed")).is_equal(R.ROOM_IN_USE)


func test_users_are_empty_for_an_unbuilt_or_unknown_room() -> void:
	var sim := _sim()
	assert_int(sim.room_users("boathouse").size()).is_equal(0)
	assert_int(sim.room_users("no_such_room").size()).is_equal(0)


# --- slots (LT-290: sticky) -------------------------------------------------------------------

func test_a_sale_frees_only_its_slot_and_the_others_keep_theirs() -> void:
	var sim := _sim()
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)  # tower_2
	assert_int(sim.build_room("watch_gallery")).is_equal(R.OK)  # tower_3
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)  # tower_4
	assert_int(sim.sell_room("watch_gallery")).is_equal(R.OK)
	assert_str(sim.auto_slot("library")).is_equal("tower_3")  # the freed one, first in order
	assert_int(sim.build_room("library")).is_equal(R.OK)
	assert_str(sim.rooms_built()["library"]).is_equal("tower_3")
	assert_str(sim.rooms_built()["shooting_range"]).is_equal("tower_2")  # nothing shifted
	assert_str(sim.rooms_built()["sigil_room"]).is_equal("tower_4")
	assert_str(sim.auto_slot("ritual_chamber")).is_equal("big_1")


func test_a_sale_gives_the_place_back_when_all_are_used() -> void:
	var sim := _sim()
	for id: String in ["shooting_range", "sigil_room", "watch_gallery", "library", "lamp_shed",
			"shrine", "powder_store"]:  # the 7 regular places of L1
		assert_int(sim.build_room(id)).override_failure_message(id).is_equal(R.OK)
	assert_int(sim.slots_open().size()).is_equal(9)  # + tower_1 (built in) and the hut
	assert_int(sim.can_build_room("ritual_chamber")).is_equal(R.NO_FREE_SLOT)
	var freed: String = sim.rooms_built()["library"]
	assert_int(sim.sell_room("library")).is_equal(R.OK)
	assert_int(sim.can_build_room("ritual_chamber")).is_equal(R.ROOM_NEEDS)  # library again
	assert_str(sim.auto_slot("ritual_chamber")).is_equal(freed)


func test_sale_returns_the_rooms_sanity_reserve() -> void:
	var sim := _sim()
	var cap := sim.state.sanity_cap
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)  # sanity_reserve 5
	assert_float(sim.state.sanity_cap).is_equal_approx(cap - 5.0, 1e-4)
	assert_int(sim.sell_room("sigil_room")).is_equal(R.OK)
	assert_float(sim.state.sanity_cap).is_equal_approx(cap, 1e-4)


func test_slot_open_formula() -> void:
	var cfg := _cfg()
	assert_bool(cfg.rooms.slot_open_at("tower_4", 0)).is_true()  # no beam: L1
	assert_bool(cfg.rooms.slot_open_at("tower_5", 0)).is_false()  # beam 2
	assert_bool(cfg.rooms.slot_open_at("tower_5", 1)).is_true()
	assert_bool(cfg.rooms.slot_open_at("under_1", 1)).is_false()  # beam 3
	assert_bool(cfg.rooms.slot_open_at("under_1", 2)).is_true()
	assert_bool(cfg.rooms.slot_open_at("no_such_slot", 2)).is_false()
	var other := _cfg(func(root: Dictionary) -> void:
		root["slots"]["under_1"]["beam"] = 2)
	assert_bool(other.rooms.slot_open_at("under_1", 1)).is_true()
	var sim := Simulation.new(other, SEED)
	assert_array(Array(sim.slots_open())).not_contains(["under_1", "tower_5"])
	sim.state.lighthouse_level = 1
	assert_array(Array(sim.slots_open())).contains(["under_1", "tower_5"])


# --- config ----------------------------------------------------------------------------------

func _rooms_result(fn: Callable) -> ConfigLoadResult:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	edit(dir, "rooms.json", fn)
	return ConfigLoader.load_dir(dir)


func test_a_built_in_room_with_a_cost_is_rejected() -> void:
	var r := _rooms_result(func(root: Dictionary) -> void:
		root["rooms"]["keepers_quarters"]["cost"] = 40)
	assert_bool(r.ok).is_false()
	assert_bool(has_error(r, "rooms.json", "rooms.keepers_quarters.cost")).override_failure_message(
		"\n".join(r.errors)).is_true()


func test_a_built_in_room_with_a_sanity_reserve_is_rejected() -> void:
	var r := _rooms_result(func(root: Dictionary) -> void:
		root["rooms"]["keepers_quarters"]["sanity_reserve"] = 3)
	assert_bool(r.ok).is_false()
	assert_bool(has_error(r, "rooms.json", "rooms.keepers_quarters.sanity_reserve")) \
		.override_failure_message("\n".join(r.errors)).is_true()


func test_a_built_in_room_with_no_cost_and_no_reserve_loads() -> void:
	var r := _rooms_result(func(root: Dictionary) -> void:
		root["rooms"]["keepers_quarters"]["cost"] = 0)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
