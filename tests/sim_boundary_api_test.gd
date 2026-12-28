class_name SimBoundaryApiTest
extends WaveTestBase
## LT-34/S2 pins for the sim API the UI used to re-derive (LT-33 findings 3-6):
## would_drive_mad_build / would_drive_mad_upgrade (the cap-to-zero rule, ported from the
## removed TowerInfo.drives_mad test), debug_set_sanity and replay_command.

const T := SimEvent.Type
const S := SimEnums.SanityState
const R2 := SimCommand.CommandResult
const SIGN := "elder_sign"
const NECRO := "necronomicon_reader"
const RIFLE := "rifleman"
const BARRICADE := Vector2i(2, 0)  ## LT-176: _ready_sim's barricade (path cell, outside the floor)


# --- helpers ---------------------------------------------------------------------------

## A comparable snapshot of everything a query must not touch.
func _digest(sim: Simulation) -> String:
	var s := sim.state
	var ev: Array[String] = []
	for e in sim.events:
		ev.append(str(e))
	return "tick=%d gold=%d sanity=%s cap=%s st=%d out=%d next=%d towers=%d log=%s ev=%s" % [
		s.tick, s.gold, s.sanity, s.sanity_cap, s.sanity_state, s.outcome, s.next_id,
		s.towers.size(), str(s.command_log), "|".join(ev)]


func _l1(sim: Simulation, def_id: String) -> TowerDef.Level:
	return sim.config.towers[def_id].levels[0]


## Puts the sim in the given sanity condition without any command (the cap rule reads state).
func _at(sim: Simulation, cap: float, state: S = S.FRAYING) -> void:
	sim.state.sanity_cap = cap
	sim.state.sanity = minf(sim.state.sanity, cap)
	sim.state.sanity_state = state


func _build_sign(sim: Simulation) -> SimTower:
	sim.state.gold = 100000
	return build(sim, SIGN, Vector2i(3, 1))


## A sim with an Elder Sign at L2 (reserve 8); branch reserves a=2, b=15 edited on the config.
func _sign_at_l2(a_reserve := 10.0, b_reserve := 15.0) -> Array:
	var sim := tsim()
	var def: TowerDef = sim.config.towers[SIGN]
	def.branches["a"].sanity_reserve = a_reserve
	def.branches["b"].sanity_reserve = b_reserve
	var t := _build_sign(sim)
	assert_int(sim.upgrade_tower(t.id)).is_equal(R2.OK)
	sim.drain_events()
	return [sim, t]


# --- would_drive_mad_build -------------------------------------------------------------

func test_would_drive_mad_build_cap_taken_to_zero_outside_madness_only() -> void:
	var sim := tsim()
	for row: Array in [[10.0, 10.0, true], [10.0, 12.0, true], [10.0, 9.5, false],
			[10.0, 0.0, false], [0.0, 0.0, false], [10.0, -5.0, false]]:
		_l1(sim, NECRO).sanity_reserve = row[1]
		_at(sim, row[0])
		assert_bool(sim.would_drive_mad_build(NECRO)).override_failure_message(
			"cap %s reserve %s" % [row[0], row[1]]).is_equal(row[2])
	_l1(sim, NECRO).sanity_reserve = 12.0
	_at(sim, 10.0, S.MADNESS)
	assert_bool(sim.would_drive_mad_build(NECRO)).is_false()


func test_would_drive_mad_build_unknown_tower_and_ignores_gold() -> void:
	var sim := tsim()
	_l1(sim, NECRO).sanity_reserve = 10.0
	_at(sim, 10.0)
	sim.state.gold = 0
	assert_bool(sim.would_drive_mad_build("no_such_tower")).is_false()
	assert_bool(sim.would_drive_mad_build("")).is_false()
	assert_bool(sim.would_drive_mad_build(NECRO)).is_true()
	assert_int(sim.can_build(NECRO, Vector2i(3, 1))).is_equal(R2.NOT_ENOUGH_GOLD)


func test_would_drive_mad_build_changes_nothing() -> void:
	var sim := tsim()
	_l1(sim, NECRO).sanity_reserve = 10.0
	_at(sim, 10.0)
	sim.state.gold = 1000
	var before := _digest(sim)
	for i in 3:
		sim.would_drive_mad_build(NECRO)
		sim.would_drive_mad_build("no_such_tower")
	assert_str(_digest(sim)).is_equal(before)
	assert_array(sim.state.towers).is_empty()


func test_would_drive_mad_build_agrees_with_build_tower() -> void:
	for offset in [0.0, 1.0, -1.0]:  # reserve = max, max + 1 (floors the cap), max - 1
		var sim := tsim()
		_l1(sim, NECRO).sanity_reserve = sim.config.sanity.max_sanity + offset
		sim.state.gold = 1000
		var predicted := sim.would_drive_mad_build(NECRO)
		assert_int(sim.build_tower(NECRO, Vector2i(3, 1))).is_equal(R2.OK)
		assert_bool(sim.state.sanity_state == S.MADNESS).override_failure_message(
			"offset %s" % offset).is_equal(predicted)
		assert_bool(predicted).is_equal(offset >= 0.0)


# --- would_drive_mad_upgrade -----------------------------------------------------------

func test_would_drive_mad_upgrade_uses_the_delta_not_the_absolute_reserve() -> void:
	var sim := tsim()
	var t := _build_sign(sim)  # L1 reserve 5 -> L2 reserve 8: delta 3
	for row: Array in [[3.0, true], [2.0, true], [3.5, false], [5.0, false], [8.0, false]]:
		_at(sim, row[0])
		assert_bool(sim.would_drive_mad_upgrade(t.id)).override_failure_message(
			"cap %s" % row[0]).is_equal(row[1])
	_at(sim, 3.0, S.MADNESS)
	assert_bool(sim.would_drive_mad_upgrade(t.id)).is_false()


func test_would_drive_mad_upgrade_branches_use_their_own_delta() -> void:
	var made := _sign_at_l2(10.0, 15.0)  # from L2 reserve 8: a = +2, b = +7
	var sim: Simulation = made[0]
	var t: SimTower = made[1]
	_at(sim, 5.0)
	assert_bool(sim.would_drive_mad_upgrade(t.id, "a")).is_false()
	assert_bool(sim.would_drive_mad_upgrade(t.id, "b")).is_true()
	_at(sim, 2.0)
	assert_bool(sim.would_drive_mad_upgrade(t.id, "a")).is_true()


func test_would_drive_mad_upgrade_false_without_a_target_or_a_positive_delta() -> void:
	var made := _sign_at_l2(2.0, 15.0)  # branch a frees cap: 2 - 8 = -6
	var sim: Simulation = made[0]
	var t: SimTower = made[1]
	_at(sim, 1.0)
	assert_bool(sim.would_drive_mad_upgrade(t.id, "a")).is_false()
	assert_bool(sim.would_drive_mad_upgrade(t.id, "b")).is_true()
	assert_bool(sim.would_drive_mad_upgrade(t.id)).is_false()  # L2 needs a branch
	assert_bool(sim.would_drive_mad_upgrade(t.id, "x")).is_false()
	assert_bool(sim.would_drive_mad_upgrade(9999, "b")).is_false()
	sim.state.gold = 100000
	assert_int(sim.upgrade_tower(t.id, "b")).is_equal(R2.OK)  # now L3
	_at(sim, 0.5)
	assert_bool(sim.would_drive_mad_upgrade(t.id, "a")).is_false()
	assert_bool(sim.would_drive_mad_upgrade(t.id, "b")).is_false()
	assert_bool(sim.would_drive_mad_upgrade(t.id)).is_false()
	# A fresh L1 tower refuses a branch.
	var sim2 := tsim()
	var t2 := _build_sign(sim2)
	_at(sim2, 0.5)
	assert_bool(sim2.would_drive_mad_upgrade(t2.id, "a")).is_false()
	assert_bool(sim2.would_drive_mad_upgrade(t2.id)).is_true()


func test_would_drive_mad_upgrade_changes_nothing_and_ignores_gold() -> void:
	var sim := tsim()
	var t := _build_sign(sim)
	_at(sim, 3.0)
	sim.state.gold = 0
	var before := _digest(sim)
	assert_bool(sim.would_drive_mad_upgrade(t.id)).is_true()
	sim.would_drive_mad_upgrade(t.id, "a")
	sim.would_drive_mad_upgrade(9999)
	assert_str(_digest(sim)).is_equal(before)
	assert_int(t.level).is_equal(0)


func test_would_drive_mad_upgrade_agrees_with_upgrade_tower() -> void:
	for l2: float in [100.0, 99.0]:  # L1 reserve 5 leaves cap 95; the delta takes it to 0 / 4
		var sim := tsim()
		sim.config.towers[SIGN].levels[1].sanity_reserve = l2
		var t := _build_sign(sim)
		var predicted := sim.would_drive_mad_upgrade(t.id)
		assert_int(sim.upgrade_tower(t.id)).is_equal(R2.OK)
		assert_bool(sim.state.sanity_state == S.MADNESS).override_failure_message(
			"L2 reserve %s" % l2).is_equal(predicted)
		assert_bool(predicted).is_equal(l2 >= 100.0)


# --- debug_set_sanity ------------------------------------------------------------------

func test_debug_set_sanity_sets_logs_and_emits_debug_reason() -> void:
	var sim := tsim()
	sim.drain_events()
	assert_int(sim.debug_set_sanity(40.0)).is_equal(R2.OK)
	assert_float(sim.state.sanity).is_equal(40.0)
	assert_array(sim.state.command_log).is_equal([[0, "debug_set_sanity", 40.0]])
	var ch := of_type(sim.drain_events(), T.SANITY_CHANGED)
	assert_int(ch.size()).is_equal(1)
	assert_str(ch[0].data["reason"]).is_equal("debug")
	assert_float(ch[0].data["delta"]).is_equal_approx(-60.0, 0.0001)
	assert_float(ch[0].data["sanity"]).is_equal(40.0)
	assert_int(ch[0].id).is_equal(0)


func test_debug_set_sanity_clamps_to_zero_and_to_the_cap() -> void:
	var sim := tsim()
	sim.config.towers[NECRO].levels[0].sanity_reserve = 30.0
	sim.state.gold = 1000
	build(sim, NECRO)
	assert_float(sim.state.sanity_cap).is_equal_approx(70.0, 0.0001)
	assert_int(sim.debug_set_sanity(10.0)).is_equal(R2.OK)
	assert_int(sim.debug_set_sanity(1000.0)).is_equal(R2.OK)
	assert_float(sim.state.sanity).is_equal_approx(70.0, 0.0001)
	assert_int(sim.debug_set_sanity(-5.0)).is_equal(R2.OK)
	assert_float(sim.state.sanity).is_equal(0.0)


func test_debug_set_sanity_to_zero_starts_madness() -> void:
	var sim := tsim()
	sim.drain_events()
	sim.debug_set_sanity(0.0)
	assert_int(sim.state.sanity_state).is_equal(S.MADNESS)
	var evs := sim.drain_events()
	assert_int(of_type(evs, T.SANITY_STATE_CHANGED).size()).is_equal(1)
	assert_str(of_type(evs, T.SANITY_CHANGED)[0].data["reason"]).is_equal("debug")


func test_debug_set_sanity_in_madness_applies_nothing_but_is_ok_and_logged() -> void:
	var sim := tsim()
	sim.config.sanity.madness.exit_rule = "permanent"  # LT-121: the shipped default "recover" changes the madness text / lets debug through
	sim.debug_set_sanity(0.0)
	sim.drain_events()
	assert_int(sim.debug_set_sanity(50.0)).is_equal(R2.OK)
	assert_float(sim.state.sanity).is_equal(0.0)
	assert_int(sim.state.sanity_state).is_equal(S.MADNESS)
	assert_array(sim.drain_events()).is_empty()
	assert_int(sim.state.command_log.size()).is_equal(2)


func test_debug_set_sanity_to_the_current_value_is_logged_without_an_event() -> void:
	var sim := tsim()
	sim.drain_events()
	assert_int(sim.debug_set_sanity(sim.state.sanity)).is_equal(R2.OK)
	assert_array(sim.drain_events()).is_empty()
	assert_int(sim.state.command_log.size()).is_equal(1)


func test_debug_set_sanity_is_refused_once_the_run_is_over() -> void:
	for outcome in [SimEnums.Outcome.WON, SimEnums.Outcome.LOST]:
		var sim := tsim()
		sim.drain_events()
		sim.state.outcome = outcome
		var before := _digest(sim)
		assert_int(sim.debug_set_sanity(10.0)).is_equal(R2.OUTCOME_REACHED)
		assert_str(_digest(sim)).is_equal(before)
		assert_array(sim.state.command_log).is_empty()
		assert_float(sim.state.sanity).is_equal(100.0)
	# A real outcome too: a lighthouse of 1 HP is overrun.
	var lost := tsim({}, 1)
	put(lost, "cultist", 13.0).base_units_per_tick = 100000
	for i in 200:
		lost.step()
	assert_int(lost.state.outcome).is_equal(SimEnums.Outcome.LOST)
	assert_int(lost.debug_set_sanity(1.0)).is_equal(R2.OUTCOME_REACHED)


func test_a_debug_run_replays_through_replay_command() -> void:
	var a := _debug_run()
	var b := wsim([[group("deep_one", 2, 0.5)]], 2)
	b.state.gold = 10000
	_replay(b, a.state.command_log, a.state.tick)
	assert_str(_digest_all(b)).is_equal(_digest_all(a))
	assert_array(b.state.command_log).is_equal(a.state.command_log)
	var names: Array = a.state.command_log.map(func(c: Array) -> String: return c[1])
	assert_array(names).contains(["debug_set_sanity", "build", "upgrade", "call_wave"])
	# Control: without the debug entry the sanity differs.
	var c := wsim([[group("deep_one", 2, 0.5)]], 2)
	c.state.gold = 10000
	_replay(c, a.state.command_log.filter(func(e: Array) -> bool: return e[1] != "debug_set_sanity"),
		a.state.tick)
	assert_bool(_digest_all(c) == _digest_all(a)).is_false()


# --- replay_command --------------------------------------------------------------------

func _debug_run() -> Simulation:
	var sim := wsim([[group("deep_one", 2, 0.5)]], 2)
	sim.state.gold = 10000
	sim.debug_set_sanity(35.0)
	for i in 5:
		sim.step()
	var t := build(sim, SIGN, Vector2i(3, 1))
	build(sim, RIFLE, Vector2i(6, 1))
	sim.step()
	assert_int(sim.upgrade_tower(t.id)).is_equal(R2.OK)
	assert_int(sim.call_wave()).is_equal(R2.OK)
	for i in 400:
		sim.step()
	return sim


## State digest including every event emitted so far (events are not drained).
func _digest_all(sim: Simulation) -> String:
	return _digest(sim) + " enemies=" + str(sim.state.enemies.map(
		func(e: SimEnemy) -> String: return "%d:%s:%d" % [e.id, e.hp, e.distance]))


## Re-applies `log` on a fresh sim: steps to each entry's tick, then replay_command.
func _replay(sim: Simulation, log: Array, end_tick: int) -> void:
	for entry: Array in log:
		while sim.state.tick < int(entry[0]):
			sim.step()
		sim.replay_command(entry)
	while sim.state.tick < end_tick:
		sim.step()


## LT-32: crew on for a test sim (the wsim config has no crew.json, so hire and deploy would
## always be NO_CREW): the shipped data/crew.json, parsed into the sim's own config.
func _crew_on(sim: Simulation) -> void:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crew.json"))
	var r := ConfigReader.new("crew.json")
	sim.config.crew = CrewConfig.parse(r, root)
	assert_array(r.errors).is_empty()
	assert_bool(sim.config.crew_on()).is_true()


## LT-176: barricades on for a test sim (the wsim config has no barricades.json): the shipped
## data/barricades.json, parsed into the sim's own config.
func _barricades_on(sim: Simulation) -> void:
	var root: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/barricades.json"))
	var r := ConfigReader.new("barricades.json")
	sim.config.barricades = BarricadeConfig.parse(r, root, sim.config.enemies.keys())
	assert_array(r.errors).is_empty()
	assert_bool(sim.config.barricades_on()).is_true()


## LT-220: rooms on for a test sim (the wsim config has no rooms.json): a built-in "hall"
## that opens every tower and brings riflemen (so hire still applies), already in
## state.rooms, a room "study" (cost 10) that build_room can apply, and a room "den" built
## today that sell_room can apply (LT-223); LT-290: three regular slots "s0".."s2".
func _rooms_on(sim: Simulation) -> void:
	var opens: Array = []
	for id: String in sim.config.towers:
		opens.append(RoomsConfig.tower_target(id))
	var root := {"slots": {
		"s0": {"name": "Slot 0", "group": "g"}, "s1": {"name": "Slot 1", "group": "g"},
		"s2": {"name": "Slot 2", "group": "g"}},
		"rooms": {
		"hall": {"name": "Hall", "built_in": "s0", "cost": 0, "opens": opens,
			"people": {"kind": RIFLE, "arrive": 1, "beds": 4}},
		"study": {"name": "Study", "cost": 10},
		"den": {"name": "Den", "cost": 10}}}
	var r := ConfigReader.new("rooms.json")
	sim.config.rooms = RoomsConfig.parse(r, root)
	assert_array(r.errors).is_empty()
	assert_bool(sim.config.rooms_on()).is_true()
	sim.state.rooms["hall"] = "s0"  # what RoomSystem's constructor writes for a built-in room
	sim.state.rooms["den"] = "s1"  # LT-223: built today (what build_room writes), so sellable
	sim.state.rooms_today["den"] = true


func _twin() -> Array:
	var pair: Array = []
	for i in 2:
		var sim := wsim([[group("deep_one", 1)]], 5)
		_crew_on(sim)
		_barricades_on(sim)
		_rooms_on(sim)
		sim.state.gold = 100000
		sim.state.relics["star_stone"] = 2
		sim.config.sanity.madness.exit_rule = "buyout"
		pair.append(sim)
	return pair


## `entry` through replay_command on one twin and `direct` on the other: same result, same
## state, and the replayed command is logged (when it succeeded) exactly like the original.
func _same_as_direct(pair: Array, entry: Array, direct: Callable) -> void:
	var viaReplay: int = pair[0].replay_command(entry)
	var viaDirect: int = direct.call(pair[1])
	assert_int(viaReplay).override_failure_message("%s" % [entry]).is_equal(viaDirect)
	assert_str(_digest(pair[0])).override_failure_message("%s" % [entry]).is_equal(
		_digest(pair[1]))
	if viaReplay == R2.OK:
		assert_array(pair[0].state.command_log.back()).is_equal(entry)


func test_replay_command_build_sell_upgrade_priority() -> void:
	var p := _twin()
	var c := Vector2i(3, 1)
	_same_as_direct(p, [0, "build", SIGN, c], func(s: Simulation) -> int:
		return s.build_tower(SIGN, c))
	_same_as_direct(p, [0, "build", SIGN, c], func(s: Simulation) -> int:
		return s.build_tower(SIGN, c))  # occupied on both
	_same_as_direct(p, [0, "build", RIFLE, Vector2i(5, 1)], func(s: Simulation) -> int:
		return s.build_tower(RIFLE, Vector2i(5, 1)))
	var rid: int = p[0].state.tower_at[Vector2i(5, 1)]
	_same_as_direct(p, [0, "set_target_priority", rid, "strongest"], func(s: Simulation) -> int:
		return s.set_target_priority(rid, "strongest"))
	_same_as_direct(p, [0, "upgrade", rid, ""], func(s: Simulation) -> int:
		return s.upgrade_tower(rid, ""))
	_same_as_direct(p, [0, "upgrade", rid, "b"], func(s: Simulation) -> int:
		return s.upgrade_tower(rid, "b"))  # L2 -> L3 branch b
	var sid: int = p[0].state.tower_at[c]
	_same_as_direct(p, [0, "sell", sid], func(s: Simulation) -> int:
		return s.sell_tower(sid))
	assert_int(p[0].state.towers.size()).is_equal(1)
	assert_int(p[0].state.tower_at.size()).is_equal(1)
	var rt: SimTower = p[0].tower_by_id(rid)
	assert_int(rt.level).is_equal(2)
	assert_str(rt.target_priority).is_equal("strongest")


func test_replay_command_call_wave_sell_relics_buy_sanity_debug() -> void:
	var p := _twin()
	_same_as_direct(p, [0, "sell_relics", "star_stone"], func(s: Simulation) -> int:
		return s.sell_relics("star_stone"))
	assert_int(p[0].state.relics["star_stone"]).is_equal(0)
	_same_as_direct(p, [0, "sell_relics", "star_stone"], func(s: Simulation) -> int:
		return s.sell_relics("star_stone"))  # NO_RELICS on both
	_same_as_direct(p, [0, "buy_sanity"], func(s: Simulation) -> int: return s.buy_sanity())
	_same_as_direct(p, [0, "debug_set_sanity", 0.0], func(s: Simulation) -> int:
		return s.debug_set_sanity(0.0))
	assert_int(p[0].state.sanity_state).is_equal(S.MADNESS)
	_same_as_direct(p, [0, "buy_sanity"], func(s: Simulation) -> int: return s.buy_sanity())
	assert_float(p[0].state.sanity).is_greater(0.0)
	_same_as_direct(p, [0, "debug_set_sanity", 12.5], func(s: Simulation) -> int:
		return s.debug_set_sanity(12.5))
	_same_as_direct(p, [0, "call_wave"], func(s: Simulation) -> int: return s.call_wave())
	assert_int(p[0].state.phase).is_equal(SimEnums.Phase.WAVE)
	var names: Array = p[0].state.command_log.map(func(e: Array) -> String: return e[1])
	assert_array(names).is_equal(["sell_relics", "debug_set_sanity", "buy_sanity",
		"debug_set_sanity", "call_wave"])


## LT-30: upgrade_lighthouse and buy_oil by day, fire_flare at night, refusals included.
func test_replay_command_lighthouse_oil_flare() -> void:
	var p := _twin()
	for s: Simulation in p:
		s.step()
		assert_int(s.state.phase).is_equal(SimEnums.Phase.BUILD)
		s.state.oil = s.config.economy.flare.cost_oil - 1  # LT-57: one buy away from a flare
	_same_as_direct(p, [1, "upgrade_lighthouse"], func(s: Simulation) -> int:
		return s.upgrade_lighthouse())
	_same_as_direct(p, [1, "buy_oil"], func(s: Simulation) -> int: return s.buy_oil())
	_same_as_direct(p, [1, "fire_flare"], func(s: Simulation) -> int:
		return s.fire_flare())  # NOT_NIGHT on both
	_same_as_direct(p, [1, "call_wave"], func(s: Simulation) -> int: return s.call_wave())
	_same_as_direct(p, [1, "fire_flare"], func(s: Simulation) -> int: return s.fire_flare())
	_same_as_direct(p, [1, "buy_oil"], func(s: Simulation) -> int:
		return s.buy_oil())  # NOT_BUILD_PHASE on both
	for s: Simulation in p:
		assert_int(s.state.lighthouse_level).is_equal(1)
		assert_int(s.state.oil).is_equal(0)  # cost_oil - 1 + 1 bought - cost_oil burnt
		assert_int(s.state.flare_ticks_left).is_greater(0)
	var names: Array = p[0].state.command_log.map(func(e: Array) -> String: return e[1])
	assert_array(names).is_equal(["upgrade_lighthouse", "buy_oil", "call_wave", "fire_flare"])


## A run with the three LT-30 commands replays to the same state, beam and oil included.
func test_a_lighthouse_run_replays_through_replay_command() -> void:
	var a := _lighthouse_run()
	var b := _lighthouse_twin()
	_replay(b, a.state.command_log, a.state.tick)
	assert_str(_lh_digest(b)).is_equal(_lh_digest(a))
	# Control: without the flare entry the oil (and the beam's turn) differ.
	var c := _lighthouse_twin()
	_replay(c, a.state.command_log.filter(func(e: Array) -> bool: return e[1] != "fire_flare"),
		a.state.tick)
	assert_bool(_lh_digest(c) == _lh_digest(a)).is_false()


func _lighthouse_twin() -> Simulation:
	var sim := wsim([[group("deep_one", 3, 0.5)]], 2)
	sim.state.gold = 10000
	sim.state.oil = sim.config.economy.flare.cost_oil - 1  # LT-57: one buy away from a flare
	return sim


func _lighthouse_run() -> Simulation:
	var sim := _lighthouse_twin()
	for i in 3:
		sim.step()
	assert_int(sim.upgrade_lighthouse()).is_equal(R2.OK)
	sim.step()
	assert_int(sim.buy_oil()).is_equal(R2.OK)
	build(sim, RIFLE, Vector2i(6, 1))
	assert_int(sim.call_wave()).is_equal(R2.OK)
	for i in 20:
		sim.step()
	assert_int(sim.fire_flare()).is_equal(R2.OK)
	for i in 200:
		sim.step()
	return sim


func _lh_digest(sim: Simulation) -> String:
	var s := sim.state
	return _digest_all(sim) + " lh=%d oil=%d beam=%s,%s flare=%d/%d" % [s.lighthouse_level,
		s.oil, s.beam_dx, s.beam_dy, s.flare_ticks_left, s.flare_cooldown_ticks]


func test_replay_command_unknown_or_short_entries_change_nothing() -> void:
	var sim := tsim()
	sim.drain_events()
	var before := _digest(sim)
	for entry: Array in [[0, "no_such_command"], [0, "no_such_command", 1, 2], [0], [], [0, ""]]:
		var r := {"v": -1}
		await assert_error(func() -> void: r["v"] = sim.replay_command(entry)) \
			.is_push_error("Simulation.replay_command: unknown entry %s" % [entry])
		assert_int(r["v"]).override_failure_message("%s" % [entry]).is_equal(
			R2.UNKNOWN_COMMAND)
	assert_str(_digest(sim)).is_equal(before)


func test_unknown_command_is_a_distinct_result() -> void:
	var seen := {}
	for k: String in R2:
		assert_bool(seen.has(R2[k])).is_false()
		seen[R2[k]] = true
	# LT-36/LT-30: appended, values never shift.
	assert_int(R2.UNKNOWN_COMMAND).is_equal(R2.NO_RELICS + 1)
	assert_int(R2.BAD_ARGS).is_equal(R2.UNKNOWN_COMMAND + 1)
	assert_int(R2.NOT_NIGHT).is_equal(R2.BAD_ARGS + 1)
	assert_int(R2.NO_BARRICADES).is_equal(R2.NOT_A_TOWER + 1)  # LT-176 appended six
	assert_int(R2.RIFT_SITE).is_equal(R2.FULL_HP + 1)  # LT-192 appended one
	assert_int(R2.UNKNOWN_ROOM).is_equal(R2.RIFT_SITE + 1)  # LT-220 appended six
	assert_int(R2.NOT_BUILT).is_equal(R2.NO_HIRE + 1)  # LT-223 appended three
	assert_int(R2.NO_SUCH_SLOT).is_equal(R2.ROOM_IN_USE + 1)  # LT-290 appended four
	assert_int(R2.SLOT_TAKEN).is_equal(R2.size() - 1)
	assert_int(R2.NO_CREW).is_equal(R2.OIL_FULL + 1)
	assert_int(R2.OK).is_equal(0)


# --- LT-36: replay_command refuses malformed entries; buyout_applies ----------------------

## Malformed entries per known command: missing, extra and wrong-typed args.
const BAD_ENTRIES := {
	"build": [[0, "build"], [0, "build", SIGN], [0, "build", SIGN, Vector2i(3, 1), 1],
		[0, "build", 5, Vector2i(3, 1)], [0, "build", SIGN, Vector2(3, 1)], [0, "build", SIGN, "3,1"]],
	"sell": [[0, "sell"], [0, "sell", 1, 2], [0, "sell", "1"], [0, "sell", 1.0], [0, "sell", null]],
	"upgrade": [[0, "upgrade"], [0, "upgrade", 1], [0, "upgrade", 1, "", 3],
		[0, "upgrade", "1", ""], [0, "upgrade", 1, null], [0, "upgrade", 1, 2]],
	"set_target_priority": [[0, "set_target_priority", 1], [0, "set_target_priority", 1, 7],
		[0, "set_target_priority", "strongest", 1]],
	"call_wave": [[0, "call_wave", 1], [0, "call_wave", null]],
	"buy_sanity": [[0, "buy_sanity", ""]],
	"sell_relics": [[0, "sell_relics"], [0, "sell_relics", 3], [0, "sell_relics", "star_stone", 1]],
	"debug_set_sanity": [[0, "debug_set_sanity"], [0, "debug_set_sanity", "40"],
		[0, "debug_set_sanity", true], [0, "debug_set_sanity", 1.0, 2.0]],
	"upgrade_lighthouse": [[0, "upgrade_lighthouse", 1], [0, "upgrade_lighthouse", ""]],
	"buy_oil": [[0, "buy_oil", 1], [0, "buy_oil", null]],
	"fire_flare": [[0, "fire_flare", ""], [0, "fire_flare", 1, 2]],
	"debug_end_night": [[0, "debug_end_night", 1], [0, "debug_end_night", null]],
	"hire": [[0, "hire"], [0, "hire", 1], [0, "hire", "rifleman", 1]],
	"deploy": [[0, "deploy"], [0, "deploy", "rifleman"], [0, "deploy", "rifleman", Vector2(3, 1)],
		[0, "deploy", 1, Vector2i(3, 1)], [0, "deploy", "rifleman", Vector2i(3, 1), 1]],
	"build_barricade": [[0, "build_barricade"], [0, "build_barricade", Vector2(3, 0)],
		[0, "build_barricade", Vector2i(3, 0), 1]],
	"repair_barricade": [[0, "repair_barricade"], [0, "repair_barricade", "1"],
		[0, "repair_barricade", 1, 2]],
	"remove_barricade": [[0, "remove_barricade"], [0, "remove_barricade", 1.0],
		[0, "remove_barricade", null]],
	"build_room": [[0, "build_room"], [0, "build_room", "study"], [0, "build_room", 1, ""],
		[0, "build_room", "study", 1], [0, "build_room", "study", "", ""]],
	"sell_room": [[0, "sell_room"], [0, "sell_room", 1], [0, "sell_room", "study", 1]],
}


## A sim where every well-formed command could apply: gold, relics, a tower (id known),
## exit rule "buyout" and the player in MADNESS. LT-176: barricades on and one at half HP on
## BARRICADE (id third), so repair and remove could apply.
func _ready_sim() -> Array:
	var sim := wsim([[group("deep_one", 1)]], 5)
	sim.state.gold = 100000
	sim.state.relics["star_stone"] = 2
	sim.config.sanity.madness.exit_rule = "buyout"
	sim.state.oil = 13  # LT-30: room for buy_oil, enough for fire_flare (LT-57: cost 12, cap 16)
	var t := build(sim, RIFLE, Vector2i(5, 1))
	_crew_on(sim)  # after the build: the tower is uncrewed; two riflemen wait in the reserve
	sim.state.crew["rifleman"] = 2
	_barricades_on(sim)
	_rooms_on(sim)
	assert_int(sim.build_barricade(BARRICADE)).is_equal(R2.OK)
	var bid: int = sim.state.barricade_at[BARRICADE]
	sim.state.barricades[0].hp = sim.state.barricades[0].max_hp / 2.0
	sim.drain_events()
	# LT-30: a day sim, so upgrade_lighthouse and buy_oil would apply; fire_flare (night
	# only) gets its own night sim in the bad-args test.
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.can_buy_oil()).is_equal(R2.OK)
	assert_int(sim.can_upgrade_lighthouse()).is_equal(R2.OK)
	return [sim, t.id, bid]


func test_bad_entries_cover_every_replayable_command() -> void:
	var keys: Array = BAD_ENTRIES.keys()
	keys.sort()
	var want: Array = CommandTable.COMMANDS.keys()
	want.sort()
	assert_array(keys).is_equal(want)


func test_replay_command_known_name_with_bad_args_is_bad_args_and_changes_nothing() -> void:
	var p := _ready_sim()
	var sim: Simulation = p[0]
	var before := _digest_all(sim)
	for cmd: String in BAD_ENTRIES:
		for entry: Array in BAD_ENTRIES[cmd]:
			var r := {"v": -1}
			await assert_error(func() -> void: r["v"] = sim.replay_command(entry)) \
				.is_push_error("Simulation.replay_command: bad args %s" % [entry])
			assert_int(r["v"]).override_failure_message("%s" % [entry]).is_equal(R2.BAD_ARGS)
	assert_str(_digest_all(sim)).is_equal(before)
	assert_array(sim.drain_events()).is_empty()
	# LT-30: a night sim where a well-formed fire_flare would apply.
	var night: Simulation = _ready_sim()[0]
	assert_int(night.call_wave()).is_equal(R2.OK)
	night.drain_events()
	assert_int(night.can_fire_flare()).is_equal(R2.OK)
	var at_night := _digest_all(night)
	for entry: Array in BAD_ENTRIES["fire_flare"]:
		var r := {"v": -1}
		await assert_error(func() -> void: r["v"] = night.replay_command(entry)) \
			.is_push_error("Simulation.replay_command: bad args %s" % [entry])
		assert_int(r["v"]).override_failure_message("%s" % [entry]).is_equal(R2.BAD_ARGS)
	assert_str(_digest_all(night)).is_equal(at_night)
	assert_int(night.state.oil).is_equal(13)


func test_replay_command_non_string_or_unknown_name_stays_unknown_command() -> void:
	var sim: Simulation = _ready_sim()[0]
	var before := _digest_all(sim)
	for entry: Array in [[0, 5], [0, null], [0, ["build"]], [0, &"no_such_command"],
			[0, "Build", RIFLE, Vector2i(6, 1)], [0, "build_tower", RIFLE, Vector2i(6, 1)]]:
		var r := {"v": -1}
		await assert_error(func() -> void: r["v"] = sim.replay_command(entry)) \
			.is_push_error("Simulation.replay_command: unknown entry %s" % [entry])
		assert_int(r["v"]).override_failure_message("%s" % [entry]).is_equal(
			R2.UNKNOWN_COMMAND)
	assert_str(_digest_all(sim)).is_equal(before)


func test_replay_command_accepts_string_name_for_string_and_int_for_float() -> void:
	var a: Array = _ready_sim()
	var b: Array = _ready_sim()
	assert_int(a[0].replay_command([0, &"sell_relics", &"star_stone"])).is_equal(R2.OK)
	assert_int(b[0].sell_relics("star_stone")).is_equal(R2.OK)
	assert_int(a[0].replay_command([0, "upgrade", a[1], &"b"])).is_equal(
		b[0].upgrade_tower(b[1], "b"))
	assert_int(a[0].replay_command([0, "debug_set_sanity", 12])).is_equal(R2.OK)
	assert_int(b[0].debug_set_sanity(12.0)).is_equal(R2.OK)
	assert_str(_digest_all(a[0])).is_equal(_digest_all(b[0]))
	assert_float(a[0].state.sanity).is_equal(minf(12.0, a[0].state.sanity_cap))


func test_buyout_applies_only_with_the_buyout_rule_in_madness() -> void:
	for rule: String in ["permanent", "buyout", "auto_restore"]:
		for st: S in [S.LUCID, S.WHISPERS, S.FRAYING, S.MADNESS]:
			var sim := tsim()
			sim.config.sanity.madness.exit_rule = rule
			sim.state.sanity_state = st
			var before := _digest_all(sim)
			assert_bool(sim.buyout_applies()).override_failure_message("%s %d" % [rule, st]) \
				.is_equal(rule == "buyout" and st == S.MADNESS)
			assert_str(_digest_all(sim)).is_equal(before)


func test_buyout_applies_ignores_gold_cap_and_outcome() -> void:
	# It says whether the button exists; can_buy_sanity says whether pressing it works.
	var sim := tsim()
	sim.config.sanity.madness.exit_rule = "buyout"
	_at(sim, 0.0, S.MADNESS)
	sim.state.gold = 0
	assert_int(sim.can_buy_sanity()).is_not_equal(R2.OK)
	assert_bool(sim.buyout_applies()).is_true()
	sim.state.outcome = SimEnums.Outcome.LOST
	assert_int(sim.can_buy_sanity()).is_equal(R2.OUTCOME_REACHED)
	assert_bool(sim.buyout_applies()).is_true()


# --- LT-107: the command table (CommandTable.COMMANDS, issue, can_issue) --------------------

const SIM_SCRIPT := "res://sim/core/simulation.gd"
## A command_log entry written by a log_command site: [tick, "<name>", ...].
const LOG_SITE := "log_command\\(\\[[^,\\]]+,\\s*\"([A-Za-z_]+)\""


func _sim_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_sim_files(dir.path_join(d)))
	return out


## The body of `func <fname>(` in `src` (lines after the signature up to the next top-level line).
func _func_body(src: String, fname: String) -> String:
	var lines := src.split("\n")
	var start := -1
	for i in lines.size():
		if lines[i].begins_with("func %s(" % fname):
			start = i
			break
	assert_int(start).override_failure_message("no func %s in %s" % [fname, SIM_SCRIPT]) \
		.is_greater(-1)
	var body: Array[String] = []
	for i in range(start + 1, lines.size()):
		var l := lines[i]
		if not l.is_empty() and not l.begins_with("\t") and not l.begins_with(" "):
			break
		body.append(l)
	return "\n".join(body)


## Every name a log_command site writes is a table entry and every entry has a site (LT-32:
## a new command without an entry, or an entry nothing logs, fails here).
func test_commands_keys_are_the_names_log_command_writes() -> void:
	var re := RegEx.create_from_string(LOG_SITE)
	var names := {}
	var sites := 0
	for f: String in _sim_files("res://sim"):
		for m: RegExMatch in re.search_all(FileAccess.get_file_as_string(f)):
			names[m.get_string(1)] = true
			sites += 1
	assert_int(sites).is_greater_equal(CommandTable.COMMANDS.size())
	var got: Array = names.keys()
	got.sort()
	var want: Array = CommandTable.COMMANDS.keys()
	want.sort()
	assert_array(want).is_equal(got)
	assert_int(want.size()).is_equal(19)  # LT-176: + three barricade commands; LT-220: build_room; LT-223: sell_room


## Each entry: exactly the four fields; args a list of Variant types; text a String; can and
## apply Simulation methods that take args.size() arguments (defaults allowed).
func test_every_command_entry_is_well_formed() -> void:
	var methods := {}
	for m: Dictionary in (load(SIM_SCRIPT) as Script).get_script_method_list():
		methods[m.name] = m
	for cmd: String in CommandTable.COMMANDS:
		var e: Dictionary = CommandTable.COMMANDS[cmd]
		var fields: Array = e.keys()
		fields.sort()
		assert_array(fields).override_failure_message("%s fields %s" % [cmd, fields]) \
			.is_equal(["apply", "args", "can", "text"])
		assert_bool(e.args is Array).is_true()
		for t: Variant in e.args:
			assert_bool(t is int and int(t) > TYPE_NIL and int(t) < TYPE_MAX) \
				.override_failure_message("%s arg type %s" % [cmd, t]).is_true()
		assert_bool(e.text is String).override_failure_message("%s text" % cmd).is_true()
		var n: int = e.args.size()
		for field: String in ["can", "apply"]:
			var mname := String(e[field])
			assert_bool(methods.has(mname)).override_failure_message(
				"%s.%s: Simulation has no method %s" % [cmd, field, mname]).is_true()
			if not methods.has(mname):
				continue
			var m: Dictionary = methods[mname]
			var most: int = m.args.size()
			var least: int = most - m.default_args.size()
			assert_bool(n >= least and n <= most).override_failure_message(
				"%s.%s: %s takes %d..%d args, the entry has %d" % [cmd, field, mname, least,
				most, n]).is_true()


## The args each command is tried with in the can/apply test: a valid call and, for the
## commands with a target, one naming a missing target or an occupied cell.
func _calls(tid: int, bid := -1) -> Array:
	return [["build", [RIFLE, Vector2i(6, 1)]], ["build", [RIFLE, Vector2i(5, 1)]],
		["sell", [tid]], ["sell", [9999]], ["upgrade", [tid, ""]], ["upgrade", [9999, ""]],
		["set_target_priority", [tid, "strongest"]], ["set_target_priority", [9999, "strongest"]],
		["call_wave", []], ["buy_sanity", []], ["sell_relics", ["star_stone"]],
		["sell_relics", ["no_such_relic"]], ["debug_set_sanity", [12.0]],
		["upgrade_lighthouse", []], ["buy_oil", []], ["fire_flare", []], ["debug_end_night", []],
		["hire", [RIFLE]], ["hire", ["no_such_kind"]],
		["deploy", [RIFLE, Vector2i(9, 1)]], ["deploy", [RIFLE, Vector2i(5, 1)]],
		["build_barricade", [Vector2i(3, 0)]], ["build_barricade", [BARRICADE]],
		["repair_barricade", [bid]], ["repair_barricade", [9999]],
		["remove_barricade", [bid]], ["remove_barricade", [9999]],
		["build_room", ["study", ""]], ["build_room", ["no_such_room", ""]],
		["sell_room", ["den"]], ["sell_room", ["no_such_room"]]]


## A fresh _ready_sim in condition `st`: day, night (wave called), over (run lost), poor (no
## gold, relics or oil) or mad (sanity 0, MADNESS, exit rule buyout).
func _sim_in(st: String) -> Array:
	var p := _ready_sim()
	var sim: Simulation = p[0]
	match st:
		"night":
			assert_int(sim.call_wave()).is_equal(R2.OK)
		"over":
			sim.state.outcome = SimEnums.Outcome.LOST
		"poor":
			sim.state.gold = 0
			sim.state.relics.clear()
			sim.state.oil = 0
		"mad":
			assert_int(sim.debug_set_sanity(0.0)).is_equal(R2.OK)
			assert_int(sim.state.sanity_state).is_equal(S.MADNESS)
	sim.drain_events()
	return p


## can changes nothing; a refused apply returns can's result and changes nothing (state,
## log, events); where can is OK, apply is OK and logs one entry. Every command is seen both
## refused and OK, so the agreement is not vacuous.
func test_can_and_apply_agree_for_every_command() -> void:
	var refused := {}
	var ok := {}
	for st: String in ["day", "night", "over", "poor", "mad"]:
		for i in _calls(-1).size():
			var p := _sim_in(st)
			var sim: Simulation = p[0]
			var call: Array = _calls(p[1], p[2])[i]
			var args: Array = call[1]
			var cmd: String = call[0]
			var e: Dictionary = CommandTable.COMMANDS[cmd]
			var where := "%s %s %s" % [st, cmd, args]
			var before := _digest_all(sim)
			var can: int = sim.callv(e.can, args)
			assert_str(_digest_all(sim)).override_failure_message("can %s" % where) \
				.is_equal(before)
			var n: int = sim.state.command_log.size()
			var applied: int = sim.callv(e.apply, args)
			if can == R2.OK:
				ok[cmd] = true
				assert_int(applied).override_failure_message("apply %s" % where).is_equal(R2.OK)
				assert_int(sim.state.command_log.size()).override_failure_message(where) \
					.is_equal(n + 1)
			else:
				refused[cmd] = true
				assert_int(applied).override_failure_message("apply %s" % where).is_equal(can)
				assert_str(_digest_all(sim)).override_failure_message("apply %s" % where) \
					.is_equal(before)
	for cmd: String in CommandTable.COMMANDS:
		assert_bool(ok.has(cmd)).override_failure_message("%s never OK" % cmd).is_true()
		assert_bool(refused.has(cmd)).override_failure_message("%s never refused" % cmd) \
			.is_true()


## The two extracted debug checks: by day / at night / once the run is over.
func test_can_debug_end_night_and_can_debug_set_sanity() -> void:
	var want := {"day": [R2.NOT_NIGHT, R2.OK], "night": [R2.OK, R2.OK],
		"over": [R2.OUTCOME_REACHED, R2.OUTCOME_REACHED]}
	for st: String in want:
		var sim: Simulation = _sim_in(st)[0]
		var before := _digest_all(sim)
		assert_array([sim.can_debug_end_night(), sim.can_debug_set_sanity(40.0)]) \
			.override_failure_message(st).is_equal(want[st])
		assert_array([sim.can_issue("debug_end_night", []),
			sim.can_issue("debug_set_sanity", [40.0])]).override_failure_message(st) \
			.is_equal(want[st])
		assert_str(_digest_all(sim)).is_equal(before)
	# Without a WaveDirector (a plain tower sim) there is no night to end.
	var plain := tsim()
	assert_int(plain.can_debug_end_night()).is_equal(R2.NOT_NIGHT)


## `name`/`args` through issue on one twin and `direct` on the other: same result, same
## state, same last log entry.
func _issued_same_as_direct(pair: Array, name: String, args: Array, direct: Callable) -> void:
	var where := "%s %s" % [name, args]
	var via_issue: int = pair[0].issue(name, args)
	var via_direct: int = direct.call(pair[1])
	assert_int(via_issue).override_failure_message(where).is_equal(via_direct)
	assert_str(_digest(pair[0])).override_failure_message(where).is_equal(_digest(pair[1]))
	assert_array(pair[0].state.command_log).override_failure_message(where) \
		.is_equal(pair[1].state.command_log)


## All 18 commands, OK and refused, through issue == the named method.
func test_issue_equals_the_direct_call_for_every_command() -> void:
	var p := _twin()
	for s: Simulation in p:
		s.step()
		assert_int(s.state.phase).is_equal(SimEnums.Phase.BUILD)
		s.state.oil = s.config.economy.flare.cost_oil - 1
	var c := Vector2i(3, 1)
	_issued_same_as_direct(p, "build", [SIGN, c], func(s: Simulation) -> int:
		return s.build_tower(SIGN, c))
	_issued_same_as_direct(p, "build", [SIGN, c], func(s: Simulation) -> int:
		return s.build_tower(SIGN, c))  # occupied on both
	_issued_same_as_direct(p, "build", [RIFLE, Vector2i(5, 1)], func(s: Simulation) -> int:
		return s.build_tower(RIFLE, Vector2i(5, 1)))
	var rid: int = p[0].state.tower_at[Vector2i(5, 1)]
	_issued_same_as_direct(p, "set_target_priority", [rid, "strongest"],
		func(s: Simulation) -> int: return s.set_target_priority(rid, "strongest"))
	_issued_same_as_direct(p, "upgrade", [rid, ""], func(s: Simulation) -> int:
		return s.upgrade_tower(rid, ""))
	var sid: int = p[0].state.tower_at[c]
	_issued_same_as_direct(p, "sell", [sid], func(s: Simulation) -> int: return s.sell_tower(sid))
	_issued_same_as_direct(p, "sell_relics", ["star_stone"], func(s: Simulation) -> int:
		return s.sell_relics("star_stone"))
	_issued_same_as_direct(p, "debug_set_sanity", [0.0], func(s: Simulation) -> int:
		return s.debug_set_sanity(0.0))
	_issued_same_as_direct(p, "buy_sanity", [], func(s: Simulation) -> int: return s.buy_sanity())
	_issued_same_as_direct(p, "debug_set_sanity", [12], func(s: Simulation) -> int:
		return s.debug_set_sanity(12))  # int for float, logged as 12.0 on both
	_issued_same_as_direct(p, "upgrade_lighthouse", [], func(s: Simulation) -> int:
		return s.upgrade_lighthouse())
	_issued_same_as_direct(p, "buy_oil", [], func(s: Simulation) -> int: return s.buy_oil())
	_issued_same_as_direct(p, "fire_flare", [], func(s: Simulation) -> int:
		return s.fire_flare())  # NOT_NIGHT on both
	_issued_same_as_direct(p, "debug_end_night", [], func(s: Simulation) -> int:
		return s.debug_end_night())  # NOT_NIGHT on both
	_issued_same_as_direct(p, "hire", [RIFLE], func(s: Simulation) -> int: return s.hire(RIFLE))
	_issued_same_as_direct(p, "hire", [RIFLE], func(s: Simulation) -> int: return s.hire(RIFLE))
	_issued_same_as_direct(p, "hire", ["no_such_kind"], func(s: Simulation) -> int:
		return s.hire("no_such_kind"))  # NO_CREW on both
	_issued_same_as_direct(p, "deploy", [RIFLE, Vector2i(9, 1)], func(s: Simulation) -> int:
		return s.deploy(RIFLE, Vector2i(9, 1)))  # NOT_NIGHT on both
	# LT-176: build (OK, then OCCUPIED), repair a half-HP one, remove it (then gone).
	var bc := Vector2i(3, 0)
	_issued_same_as_direct(p, "build_barricade", [bc], func(s: Simulation) -> int:
		return s.build_barricade(bc))
	_issued_same_as_direct(p, "build_barricade", [bc], func(s: Simulation) -> int:
		return s.build_barricade(bc))  # occupied on both
	var bid: int = p[0].state.barricade_at[bc]
	for s: Simulation in p:
		s.state.barricades[0].hp = s.state.barricades[0].max_hp / 2.0
	_issued_same_as_direct(p, "repair_barricade", [bid], func(s: Simulation) -> int:
		return s.repair_barricade(bid))
	_issued_same_as_direct(p, "repair_barricade", [bid], func(s: Simulation) -> int:
		return s.repair_barricade(bid))  # FULL_HP on both
	_issued_same_as_direct(p, "remove_barricade", [bid], func(s: Simulation) -> int:
		return s.remove_barricade(bid))
	_issued_same_as_direct(p, "remove_barricade", [bid], func(s: Simulation) -> int:
		return s.remove_barricade(bid))  # gone on both
	# LT-220: build a room (OK, then ALREADY_BUILT).
	_issued_same_as_direct(p, "build_room", ["study", "s2"], func(s: Simulation) -> int:
		return s.build_room("study", "s2"))
	_issued_same_as_direct(p, "build_room", ["study", "s2"], func(s: Simulation) -> int:
		return s.build_room("study", "s2"))  # built on both
	# LT-223: sell it the same day (OK, then NOT_BUILT).
	_issued_same_as_direct(p, "sell_room", ["study"], func(s: Simulation) -> int:
		return s.sell_room("study"))
	_issued_same_as_direct(p, "sell_room", ["study"], func(s: Simulation) -> int:
		return s.sell_room("study"))  # gone on both
	_issued_same_as_direct(p, "call_wave", [], func(s: Simulation) -> int: return s.call_wave())
	_issued_same_as_direct(p, "hire", [RIFLE], func(s: Simulation) -> int: return s.hire(RIFLE))
	_issued_same_as_direct(p, "deploy", [RIFLE, Vector2i(9, 1)], func(s: Simulation) -> int:
		return s.deploy(RIFLE, Vector2i(9, 1)))
	_issued_same_as_direct(p, "fire_flare", [], func(s: Simulation) -> int: return s.fire_flare())
	_issued_same_as_direct(p, "debug_end_night", [], func(s: Simulation) -> int:
		return s.debug_end_night())
	var names := {}
	for e: Array in p[0].state.command_log:
		names[e[1]] = true
	var got: Array = names.keys()
	got.sort()
	var want: Array = CommandTable.COMMANDS.keys()
	want.sort()
	assert_array(got).is_equal(want)  # every command applied at least once


## issue / can_issue on an unknown name or bad args: the error, the result, no change.
func test_issue_and_can_issue_refuse_unknown_names_and_bad_args() -> void:
	var sim: Simulation = _ready_sim()[0]
	var before := _digest_all(sim)
	var bad: Array = []
	for name: String in ["no_such_command", "", "Build", "build_tower"]:
		bad.append([name, [RIFLE, Vector2i(6, 1)], R2.UNKNOWN_COMMAND])
	for cmd: String in BAD_ENTRIES:
		for entry: Array in BAD_ENTRIES[cmd]:
			bad.append([cmd, entry.slice(2), R2.BAD_ARGS])
	for b: Array in bad:
		var key: String = R2.find_key(b[2])
		for fn: String in ["issue", "can_issue"]:
			var r := {"v": -1}
			await assert_error(func() -> void: r["v"] = sim.call(fn, b[0], b[1])) \
				.is_push_error("Simulation.%s: %s %s %s" % [fn, key, b[0], b[1]])
			assert_int(r["v"]).override_failure_message("%s %s" % [fn, b]).is_equal(b[2])
	assert_str(_digest_all(sim)).is_equal(before)
	assert_array(sim.drain_events()).is_empty()


## LT-107: replay, issue and can_issue dispatch through the table only: no `match` and no
## command name literal in their bodies (or in _check / _args_ok).
func test_command_paths_have_no_per_name_dispatch() -> void:
	var src := FileAccess.get_file_as_string(SIM_SCRIPT)
	var match_re := RegEx.create_from_string("\\bmatch\\b")
	for fname: String in ["replay_command", "issue", "can_issue", "_check", "_args_ok"]:
		var body := _func_body(src, fname)
		assert_bool(body.strip_edges().is_empty()).override_failure_message(fname).is_false()
		assert_object(match_re.search(body)).override_failure_message(
			"%s has a match" % fname).is_null()
		for cmd: String in CommandTable.COMMANDS:
			assert_bool(body.contains("\"%s\"" % cmd)).override_failure_message(
				"%s names the command %s" % [fname, cmd]).is_false()
