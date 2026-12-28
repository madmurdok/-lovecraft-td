class_name BotRoomsTest
extends SimTestBase
## LT-216 (docs/design/LT-216-bot-lab-rooms.md §1, §3, §6 behaviours 1-12, §8): the bot buys
## lighthouse rooms by rule R. Config = the shipped data + the room fixtures
## (tests/fixtures/rooms_full.json, crew_rooms.json), starting gold 300 as the lab's rooms_v1.
## Cost numbers are read from the config, never typed in. Room chains, costs and places of the
## fixture: 7 regular places at beam L1 (LT-290 scheme B), one water hut; sigil_room 80 -> library 100 -> ritual_chamber 150 / observatory 180;
## tillinghast_lab needs library + lamp_shed; shrine 120 needs sigil_room.

const BOT_PATH := "res://tools/bot_runs.gd"
const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const Placement := preload("res://tools/bot/bot_placement.gd")
const R := SimCommand.CommandResult
const ROOMS_FILE := "res://tests/fixtures/rooms_full.json"
const CREW_FILE := "res://tests/fixtures/crew_rooms.json"
const RIFLE := "rifleman"
const HARP := "harpooner"
const SIGN := "elder_sign"
const CIRCLE := "summoning_circle"
const ROOM_KEYS := ["rooms", "room_gold", "arrivals", "unlocks_used", "locked_waits",
	"rooms_unreachable", "slot_beams"]
## One bot wave's worth of ticks: a day and a night or so.
const CAP := 6 * 60 * 30

var _bot_script: GDScript
var _bots: Array[Object] = []


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


# --- helpers -----------------------------------------------------------------------------------

## The shipped data (its map has rock-band cells for annexes) with the room fixtures (rooms on),
## starting gold `gold`, the beam table cut to `beam_levels` levels when > 0 (LT-290: and the
## rooms' slots that open above it dropped, as a config must).
func _cfg(rooms := true, gold := 300, beam_levels := -1) -> GameConfig:
	var dir := make_dir()
	if rooms:
		write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FILE))
		write_file(dir, "rooms.json", FileAccess.get_file_as_string(ROOMS_FILE))
		if beam_levels > 0:
			edit(dir, "rooms.json", func(root: Dictionary) -> void:
				var slots: Dictionary = root["slots"]
				for sid: String in slots.keys():
					if int(slots[sid].get("beam", 1)) > beam_levels:
						slots.erase(sid))
	edit(dir, "economy.json", func(root: Dictionary) -> void:
		root["starting_gold"] = gold
		if beam_levels > 0:
			var lv: Array = root["lighthouse"]["beam"]["levels"]
			root["lighthouse"]["beam"]["levels"] = lv.slice(0, beam_levels)
			var secs: Array = root["lighthouse"]["flare"]["seconds"]
			root["lighthouse"]["flare"]["seconds"] = secs.slice(0, beam_levels))
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_bool(r.config.rooms_on()).is_equal(rooms)
	return r.config


## A table of `rows` with the shipped tunables except `tun`.
func _table(rows: Array, tun := {}) -> Table:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	raw["strategies"] = rows
	raw["tunables"]["front_lookahead"] = 1  # one wave in the window: one front, build_first towers suffice
	for k: String in tun:
		raw["tunables"][k] = tun[k]
	var t := Table.parse_text(JSON.stringify(raw))
	assert_array(t.errors).is_empty()
	return t


## Row "r" building the items of `cycle` in order, rifleman pick "a".
func _row(cycle: Array, extra := {}) -> Dictionary:
	var row := {"name": "r", "cycle": cycle, "branches": {RIFLE: "a", HARP: "a"}}
	row.merge(extra, true)
	return row


func _strat(cfg: GameConfig, table: Table, upgrades := false, lighthouse := false) -> Strategies:
	var st := Strategies.new()
	st.cfg = cfg
	st.table = table
	st.upgrades = upgrades
	st.lighthouse = lighthouse
	st.flare = false
	return st


## A first-BUILD sim with `gold`.
func _day(cfg: GameConfig, gold: int) -> Simulation:
	var sim := Simulation.new(cfg, 1000)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	sim.state.gold = gold
	sim.drain_events()
	return sim


func _drv(sim: Simulation) -> SimDriver:
	return SimDriver.for_sim(sim)


func _cell(sim: Simulation) -> Vector2i:
	var m := sim.state.map
	for c in m.grid.cells():
		if m.is_buildable(c) and not sim.state.tower_at.has(c):
			return c
	return Vector2i(-1, -1)


## Places `def_id` free of charge (and upgrades it `level` times: L2, then branch "a").
func _place(sim: Simulation, def_id: String, level := 0) -> SimTower:
	var gold := sim.state.gold
	sim.state.gold = 100000
	assert_int(sim.build_tower(def_id, _cell(sim))).is_equal(R.OK)
	var t: SimTower = sim.state.towers[sim.state.towers.size() - 1]
	if level >= 1:
		assert_int(sim.upgrade_tower(t.id)).is_equal(R.OK)
	sim.state.gold = gold
	sim.drain_events()
	return t


func _rooms(sim: Simulation) -> Array:
	var ids: Array = _drv(sim).rooms_built().keys()
	ids.sort()
	return ids


## Standing towers of `def_id`.
func _count(sim: Simulation, def_id: String) -> int:
	var n := 0
	for t: SimTower in sim.state.towers:
		if t.def.id == def_id:
			n += 1
	return n


func _room_cost(cfg: GameConfig, id: String) -> int:
	return cfg.rooms.rooms[id].cost


## What a tower costs the bot: measured on a scratch sim after building the rooms `chain`
## (crewed towers hire on the spot, so the price is not the tower's cost alone).
func _price(cfg: GameConfig, def_id: String, chain := []) -> int:
	var sim := _day(cfg, 100000)
	for room: String in chain:
		assert_int(sim.build_room(room)).override_failure_message(room).is_equal(R.OK)
	var before := sim.state.gold
	assert_int(sim.build_tower(def_id, _cell(sim))).is_equal(R.OK)
	return before - sim.state.gold


## `_bot` of the harness with `_cfg` and an optional table, capped at CAP ticks.
func _harness(cfg: GameConfig, table: Table = null) -> Object:
	if _bot_script == null:
		var src := FileAccess.get_file_as_string(BOT_PATH)
		assert_bool(src.contains("func _init() -> void:")).is_true()
		_bot_script = GDScript.new()
		_bot_script.source_code = src.replace("func _init() -> void:", "func _unused_init() -> void:")
		assert_int(_bot_script.reload()).is_equal(OK)
	var b: Object = _bot_script.new()
	_bots.append(b)
	b.set("_cfg", cfg)
	b.set("_max_ticks", CAP)
	if table != null:
		b.set("_table", table)
	return b


# --- 3. rule R: a locked build item buys its room chain (behaviours 2, 3) ----------------------

## A locked build item after build_first buys its opener room, then the tower, the same day.
func test_locked_item_buys_the_opener_room_then_the_tower() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var price := _price(cfg, HARP, ["boathouse"])
	sim.state.gold = _room_cost(cfg, "boathouse") + price
	var t := _table([_row([HARP])], {"build_first": 0})
	var st := _strat(cfg, t)
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["boathouse", "keepers_quarters"])
	assert_int(_count(sim, HARP)).is_equal(1)
	assert_int(sim.state.gold).is_equal(0)
	assert_int(st.locked_waits).is_equal(0)


## A target a room does not guard (the rifleman: a built-in room opens it) buys no room.
func test_an_open_item_buys_no_room() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 1000)
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0}))
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["keepers_quarters"])
	assert_int(_count(sim, RIFLE)).is_greater(0)


## room_to_buy walks the chain prerequisites first: gate = Sigil, Library, Observatory.
func test_room_to_buy_returns_prerequisites_first() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	var st := _strat(cfg, _table([_row([RIFLE])]))
	var d := _drv(sim)
	var chain := ["sigil_room", "library", "observatory"]
	for room: String in chain:
		assert_str(st.room_to_buy(d, "tower:silver_key")).is_equal(room)
		assert_int(sim.build_room(room)).is_equal(R.OK)
	assert_str(st.room_to_buy(d, "tower:silver_key")).is_equal("")


## A room with two prerequisites lists them in the order rooms.json gives (Resonator: Library,
## then Lamp shed, with the Sigil room under the Library).
func test_room_to_buy_follows_the_listed_order_of_needs() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	var st := _strat(cfg, _table([_row([RIFLE])]))
	var d := _drv(sim)
	for room: String in ["sigil_room", "library", "lamp_shed", "tillinghast_lab"]:
		assert_str(st.room_to_buy(d, "tower:resonator")).is_equal(room)
		assert_int(sim.build_room(room)).is_equal(R.OK)
	assert_str(st.room_to_buy(d, "tower:resonator")).is_equal("")


## "" for an open target and for one no room opens.
func test_room_to_buy_is_empty_for_open_and_unknown_targets() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var st := _strat(cfg, _table([_row([RIFLE])]))
	assert_str(st.room_to_buy(_drv(sim), "tower:rifleman")).is_equal("")
	assert_str(st.room_to_buy(_drv(sim), "tower:nosuch")).is_equal("")


## The gate row's chain is bought through act, prerequisite by prerequisite, same day.
func test_a_chain_is_bought_in_order_through_act() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var chain := _room_cost(cfg, "sigil_room") + _room_cost(cfg, "library") \
		+ _room_cost(cfg, "observatory")
	sim.state.gold = chain
	var st := _strat(cfg, _table([_row(["silver_key"])], {"build_first": 0}))
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["keepers_quarters", "library", "observatory", "sigil_room"])
	assert_int(sim.state.gold).is_equal(0)


# --- 4. SAVE, SKIP (behaviours 4, 5, 6) ----------------------------------------------------------

## A room it cannot afford saves: nothing else is bought that day, locked_waits counts it once.
func test_an_unaffordable_room_saves_the_day() -> void:
	var cfg := _cfg()
	var gold := _room_cost(cfg, "boathouse") - 1
	var sim := _day(cfg, gold)
	var t := _table([_row([HARP, RIFLE])], {"build_first": 0})
	var st := _strat(cfg, t)
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["keepers_quarters"])
	assert_int(sim.state.towers.size()).is_equal(0)  # not even the affordable rifleman
	assert_int(sim.state.gold).is_equal(gold)
	assert_int(st.locked_waits).is_equal(1)


## try_room: SAVE twice on one day counts one wait; a new day counts another.
func test_locked_waits_counts_once_per_day() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var st := _strat(cfg, _table([_row([HARP])]))
	var d := _drv(sim)
	assert_int(st.try_room(d, "r", "boathouse", "tower:harpooner")).is_equal(Strategies.ROOM_SAVE)
	assert_int(st.try_room(d, "r", "boathouse", "tower:harpooner")).is_equal(Strategies.ROOM_SAVE)
	assert_int(st.locked_waits).is_equal(1)
	var next_day := _day(cfg, 0)
	next_day.state.wave_index = 1
	assert_int(st.try_room(_drv(next_day), "r", "boathouse", "tower:harpooner")) \
		.is_equal(Strategies.ROOM_SAVE)
	assert_int(st.locked_waits).is_equal(2)
	assert_bool(st.unreachable.is_empty()).is_true()


## The room is bought when the gold is there: BOUGHT, gold paid, nothing waits.
func test_try_room_buys_an_affordable_room() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, _room_cost(cfg, "boathouse"))
	var st := _strat(cfg, _table([_row([HARP])]))
	assert_int(st.try_room(_drv(sim), "r", "boathouse", "tower:harpooner")) \
		.is_equal(Strategies.ROOM_BOUGHT)
	assert_int(sim.state.gold).is_equal(0)
	assert_int(st.locked_waits).is_equal(0)


## Fill the 7 regular places of beam L1 (LT-290; tillinghast_lab's needs among them).
func _full_floors(sim: Simulation) -> void:
	for room in ["sigil_room", "library", "ritual_chamber", "lamp_shed", "shooting_range",
			"shrine", "powder_store"]:
		assert_int(sim.build_room(room)).override_failure_message(room).is_equal(R.OK)


## Places full: the next beam level is bought before the room (the room next call); LT-290:
## any regular room, and slot_beams counts the level.
func test_full_floors_buy_the_beam_level_before_the_floor_room() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	_full_floors(sim)
	var st := _strat(cfg, _table([_row([RIFLE])]), true, true)
	var d := _drv(sim)
	assert_int(sim.can_build_room("tillinghast_lab")).is_equal(R.NO_FREE_SLOT)
	var level := sim.state.lighthouse_level
	assert_int(st.try_room(d, "r", "tillinghast_lab", "tower:resonator")) \
		.is_equal(Strategies.ROOM_BOUGHT)
	assert_int(sim.state.lighthouse_level).is_equal(level + 1)
	assert_int(st.slot_beams).is_equal(1)
	assert_bool(_drv(sim).rooms_built().has("tillinghast_lab")).is_false()
	assert_int(st.try_room(d, "r", "tillinghast_lab", "tower:resonator")) \
		.is_equal(Strategies.ROOM_BOUGHT)
	assert_bool(_drv(sim).rooms_built().has("tillinghast_lab")).is_true()
	assert_bool(st.unreachable.is_empty()).is_true()


## Full floors and too poor for the beam level: SAVE (not SKIP), one wait.
func test_full_floors_and_no_gold_for_the_beam_level_save() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	_full_floors(sim)
	sim.state.gold = _drv(sim).lighthouse_upgrade_cost() - 1
	var st := _strat(cfg, _table([_row([RIFLE])]), true, true)
	assert_int(st.try_room(_drv(sim), "r", "tillinghast_lab", "tower:resonator")) \
		.is_equal(Strategies.ROOM_SAVE)
	assert_int(st.locked_waits).is_equal(1)
	assert_bool(st.unreachable.is_empty()).is_true()


## With the lighthouse flag off (--lighthouse=0) a full floor cannot grow: SKIP, the target
## is unreachable.
func test_full_floors_without_the_lighthouse_flag_skip() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	_full_floors(sim)
	var st := _strat(cfg, _table([_row([RIFLE])]), true, false)
	assert_int(st.try_room(_drv(sim), "r", "tillinghast_lab", "tower:resonator")) \
		.is_equal(Strategies.ROOM_SKIP)
	assert_bool(st.unreachable.has("tower:resonator")).is_true()
	assert_int(sim.state.lighthouse_level).is_equal(0)


## No beam level left (the table has one level): SKIP and unreachable.
func test_full_floors_with_no_beam_level_left_skip() -> void:
	var cfg := _cfg(true, 300, 1)
	var sim := _day(cfg, 100000)
	_full_floors(sim)
	assert_int(_drv(sim).lighthouse_upgrade_cost()).is_equal(0)
	var st := _strat(cfg, _table([_row([RIFLE])]), true, true)
	assert_int(st.try_room(_drv(sim), "r", "tillinghast_lab", "tower:resonator")) \
		.is_equal(Strategies.ROOM_SKIP)
	assert_bool(st.unreachable.has("tower:resonator")).is_true()


## LT-290 §7: no free place for a sea room means the water hut is taken; a beam level opens no
## sea place, so the bot skips (no level bought, slot_beams stays 0, the target unreachable).
func test_a_sea_room_with_the_hut_taken_skips_and_buys_no_beam_level() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	for room in ["boathouse", "shooting_range", "powder_store"]:
		assert_int(sim.build_room(room)).override_failure_message(room).is_equal(R.OK)
	assert_int(sim.can_build_room("gun_yard")).is_equal(R.NO_FREE_SLOT)
	var level := sim.state.lighthouse_level
	var gold := sim.state.gold
	var st := _strat(cfg, _table([_row([RIFLE])]), true, true)
	assert_int(_drv(sim).lighthouse_upgrade_cost()).is_greater(0)  # a level is there to buy
	assert_int(st.try_room(_drv(sim), "r", "gun_yard", "tower:coast_battery")) \
		.is_equal(Strategies.ROOM_SKIP)
	assert_int(sim.state.lighthouse_level).is_equal(level)
	assert_int(sim.state.gold).is_equal(gold)
	assert_int(st.slot_beams).is_equal(0)
	assert_int(st.locked_waits).is_equal(0)
	assert_bool(st.unreachable.has("tower:coast_battery")).is_true()
	assert_bool(_drv(sim).rooms_built().has("gun_yard")).is_false()


## act: a skipped (unreachable) item is passed over, the day still ends (loop guard), and the
## next item of the order is built.
func test_act_passes_over_an_unreachable_item_and_ends_the_day() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	_full_floors(sim)
	var t := _table([_row(["resonator"])], {"build_first": 0})
	var st := _strat(cfg, t, false, false)
	var idx := st.act(_drv(sim), "r", 0, {})
	assert_bool(st.unreachable.has("tower:resonator")).is_true()
	assert_int(idx).is_greater(0)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)  # the day ended, the wave called
	assert_int(_count(sim, "resonator")).is_equal(0)


# --- 5. early fill (behaviour 7) -----------------------------------------------------------------

## Before build_first towers stand a locked item becomes the rifleman (no room bought);
## the order index still advances.
func test_early_fill_builds_riflemen_while_fronts_are_not_ready() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var rifle := _price(cfg, RIFLE)
	sim.state.gold = rifle * 2
	var t := _table([_row([HARP])], {"build_first": 3})
	var st := _strat(cfg, t)
	var idx := st.act(_drv(sim), "r", 0, {})
	assert_int(_count(sim, RIFLE)).is_equal(2)
	assert_int(_count(sim, HARP)).is_equal(0)
	assert_array(_rooms(sim)).is_equal(["keepers_quarters"])
	assert_int(idx).is_equal(2)


## Rooms start once build_first towers stand: 3 riflemen, then the Boathouse and the harpooner.
func test_rooms_start_after_build_first_towers() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var rifle := _price(cfg, RIFLE)
	var harp := _price(cfg, HARP, ["boathouse"])
	sim.state.gold = rifle * 3 + _room_cost(cfg, "boathouse") + harp
	var t := _table([_row([HARP])], {"build_first": 3})
	var st := _strat(cfg, t)
	st.act(_drv(sim), "r", 0, {})
	assert_int(_count(sim, RIFLE)).is_equal(3)
	assert_array(_rooms(sim)).is_equal(["boathouse", "keepers_quarters"])
	assert_int(_count(sim, HARP)).is_equal(1)
	assert_int(sim.state.gold).is_equal(0)


# --- 6. L3 picks (behaviour 8) -------------------------------------------------------------------

func _l2_rifle_sim(cfg: GameConfig, gold: int) -> Array:
	var sim := _day(cfg, gold)
	var t := _place(sim, RIFLE, 1)
	assert_int(t.level).is_equal(1)
	return [sim, t]


## next_upgrade names the room behind a locked L3 pick: shooting range first, then the gallery,
## then "" once both stand.
func test_next_upgrade_names_the_room_behind_a_locked_pick() -> void:
	var cfg := _cfg()
	var s := _l2_rifle_sim(cfg, 100000)
	var sim: Simulation = s[0]
	var t: SimTower = s[1]
	var st := _strat(cfg, _table([_row([RIFLE])]), true)
	var d := _drv(sim)
	assert_array(st.next_upgrade(d, "r")).is_equal([t.id, "a", "shooting_range"])
	assert_int(sim.build_room("shooting_range")).is_equal(R.OK)
	assert_array(st.next_upgrade(d, "r")).is_equal([t.id, "a", "watch_gallery"])
	assert_int(sim.build_room("watch_gallery")).is_equal(R.OK)
	assert_array(st.next_upgrade(d, "r")).is_equal([t.id, "a", ""])


## The pick "b" (Shooting range only) needs one room.
func test_next_upgrade_with_pick_b_needs_the_shooting_range_only() -> void:
	var cfg := _cfg()
	var s := _l2_rifle_sim(cfg, 100000)
	var t: SimTower = s[1]
	var st := _strat(cfg, _table([_row([RIFLE], {"branches": {RIFLE: "b"}})]), true)
	var d := _drv(s[0])
	assert_array(st.next_upgrade(d, "r")).is_equal([t.id, "b", "shooting_range"])
	assert_int((s[0] as Simulation).build_room("shooting_range")).is_equal(R.OK)
	assert_array(st.next_upgrade(d, "r")).is_equal([t.id, "b", ""])


## Rooms off: the upgrade stays a pair [tower, branch] (accepted deviation), no room key.
func test_next_upgrade_rooms_off_keeps_two_elements() -> void:
	var cfg := _cfg(false, 100000)
	var s := _l2_rifle_sim(cfg, 100000)
	var st := _strat(cfg, _table([_row([RIFLE])]), true)
	var up := st.next_upgrade(_drv(s[0]), "r")
	assert_int(up.size()).is_equal(2)
	assert_array(up).is_equal([(s[1] as SimTower).id, "a"])


## act: a locked rifleman `a` pick buys the Shooting range, the Watch gallery, then the L3.
func test_act_buys_the_rooms_then_the_locked_l3_upgrade() -> void:
	var cfg := _cfg()
	var s := _l2_rifle_sim(cfg, 0)
	var sim: Simulation = s[0]
	var t: SimTower = s[1]
	var l3 := cfg.towers[RIFLE].branches["a"].upgrade_cost
	sim.state.gold = _room_cost(cfg, "shooting_range") + _room_cost(cfg, "watch_gallery") + l3
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0}), true)
	st.act(_drv(sim), "r", 0, {RIFLE: 1})
	assert_array(_rooms(sim)).is_equal(
		["keepers_quarters", "shooting_range", "watch_gallery"])
	assert_int(t.level).is_equal(2)
	assert_str(t.branch).is_equal("a")


## A pick whose room is unreachable is left out of the upgrade order.
func test_next_upgrade_skips_an_unreachable_pick() -> void:
	var cfg := _cfg()
	var s := _l2_rifle_sim(cfg, 100000)
	var st := _strat(cfg, _table([_row([RIFLE])]), true)
	st.unreachable["branch:rifleman.a"] = true
	assert_array(st.next_upgrade(_drv(s[0]), "r")).is_empty()


# --- 7. the Shrine (behaviour 9) -----------------------------------------------------------------

func _shrine_cost(cfg: GameConfig) -> int:
	return _room_cost(cfg, "sigil_room") + _room_cost(cfg, "shrine")


## No Shrine chain before day shrine_night: gold is spent on towers instead.
func test_no_shrine_before_shrine_night() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	sim.state.wave_index = 1  # day 2
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0, "shrine_night": 3}))
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["keepers_quarters"])


## From day shrine_night (day = wave_index + 1) the chain is bought: Sigil room, then Shrine.
func test_shrine_chain_is_bought_from_shrine_night() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, _shrine_cost(cfg))
	sim.state.wave_index = 2  # day 3
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0, "shrine_night": 3}))
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["keepers_quarters", "shrine", "sigil_room"])
	assert_int(sim.state.gold).is_equal(0)


## Saving for the Shrine goes ahead of builds: too poor for the chain, nothing else is bought.
func test_shrine_saving_comes_before_builds() -> void:
	var cfg := _cfg()
	var gold := _shrine_cost(cfg) - 1
	var sim := _day(cfg, gold)
	sim.state.wave_index = 2
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0, "shrine_night": 3}))
	st.act(_drv(sim), "r", 0, {})
	assert_int(sim.state.towers.size()).is_equal(0)
	assert_int(st.locked_waits).is_equal(1)
	assert_int(sim.state.gold).is_less(gold + 1)


## shrine_night 0 never buys the Shrine, however late.
func test_shrine_night_zero_never_buys_the_shrine() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	sim.state.wave_index = 7
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0, "shrine_night": 0}))
	st.act(_drv(sim), "r", 0, {})
	assert_array(_rooms(sim)).is_equal(["keepers_quarters"])


## shrine_night 1 buys it on day 1.
func test_shrine_night_one_buys_on_day_one() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, _shrine_cost(cfg))
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 0, "shrine_night": 1}))
	st.act(_drv(sim), "r", 0, {})
	assert_bool(_drv(sim).rooms_built().has("shrine")).is_true()


## The Shrine waits for fronts_ready: with build_first towers missing it is not bought.
func test_shrine_waits_for_fronts_ready() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var rifle := _price(cfg, RIFLE)
	sim.state.gold = rifle
	sim.state.wave_index = 4
	var st := _strat(cfg, _table([_row([RIFLE])], {"build_first": 3, "shrine_night": 3}))
	st.act(_drv(sim), "r", 0, {})
	assert_bool(_drv(sim).rooms_built().has("shrine")).is_false()
	assert_int(_count(sim, RIFLE)).is_equal(1)


# --- 8. cap guard (behaviour 10) -----------------------------------------------------------------

func _occult_row() -> Dictionary:
	return {"name": "r", "prefix": [RIFLE], "cycle": [SIGN], "branches": {RIFLE: "a"},
		"cap_floor": 30, "on_blocked": "fallback", "fallback": RIFLE, "fallback_max": 3}


## A Sigil room whose sanity_reserve would break cap_floor is not bought: the fallback
## rifleman is built instead.
func test_cap_guard_blocks_the_room_and_the_row_takes_its_fallback() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	cfg.rooms.rooms["sigil_room"].sanity_reserve = sim.state.sanity_cap - 29.0  # cap < 30
	var st := _strat(cfg, _table([_occult_row()], {"build_first": 0}))
	assert_int(st.try_room(_drv(sim), "r", "sigil_room", "tower:elder_sign")) \
		.is_equal(Strategies.ROOM_BLOCKED)
	st.act(_drv(sim), "r", 0, {})
	assert_bool(_drv(sim).rooms_built().has("sigil_room")).is_false()
	assert_int(_count(sim, SIGN)).is_equal(0)
	assert_int(_count(sim, RIFLE)).is_greater(1)  # the prefix and a fallback


## The same row with a harmless reserve buys the room and the elder sign.
func test_cap_guard_lets_a_harmless_room_through() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	var st := _strat(cfg, _table([_occult_row()], {"build_first": 0}))
	st.act(_drv(sim), "r", 0, {})
	assert_bool(_drv(sim).rooms_built().has("sigil_room")).is_true()
	assert_int(_count(sim, SIGN)).is_greater(0)


## A "skip" row passes a cap-blocked room item over to its next item.
func test_cap_guard_skip_row_moves_to_the_next_item() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 100000)
	cfg.rooms.rooms["sigil_room"].sanity_reserve = sim.state.sanity_cap - 29.0
	var row := {"name": "r", "cycle": [SIGN, RIFLE], "branches": {RIFLE: "a"},
		"cap_floor": 30, "on_blocked": "skip"}
	var st := _strat(cfg, _table([row], {"build_first": 0}))
	st.act(_drv(sim), "r", 0, {})
	assert_bool(_drv(sim).rooms_built().has("sigil_room")).is_false()
	assert_int(_count(sim, RIFLE)).is_greater(0)


# --- 9. hire_reserve (behaviour 11) --------------------------------------------------------------

## hire_reserve hires the cheapest kind among kinds whose room stands: a cheaper harpooner is
## not hired until the Boathouse is built.
func test_hire_reserve_hires_only_kinds_whose_room_stands() -> void:
	var cfg := _cfg()
	cfg.crew.crews[HARP].hire = 1  # cheaper than the riflemen
	var sim := _day(cfg, 100000)
	var st := _strat(cfg, _table([_row([RIFLE])], {"crew_reserve": 2, "build_first": 99}))
	var d := _drv(sim)
	assert_bool(d.can_hire_kind(HARP)).is_false()
	st.hire_reserve(d)
	assert_int(d.crew_reserve().get(HARP, 0)).is_equal(0)
	assert_int(d.crew_reserve().get(RIFLE, 0)).is_equal(2)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_bool(d.can_hire_kind(HARP)).is_true()
	var st2 := _strat(cfg, _table([_row([RIFLE])], {"crew_reserve": 4, "build_first": 99}))
	st2.hire_reserve(d)
	assert_int(d.crew_reserve().get(HARP, 0)).is_greater(0)


# --- 10. own tower first (owner decision, §8) ----------------------------------------------------

func _circle_row() -> Dictionary:
	return {"name": "circle", "cycle": [RIFLE, RIFLE, CIRCLE],
		"branches": {RIFLE: "a", CIRCLE: "a"}}


## own_tower: the first item that is neither post_tower nor the row's fallback.
func test_own_tower_of_the_shipped_rows() -> void:
	var st := _strat(_cfg(), Table.default())
	var want := {"mundane": HARP, "occult": SIGN, "mixed": SIGN, "madness": "necronomicon_reader",
		"demolition": "dynamite_crew", "battery": "coast_battery", "resonator": "resonator",
		"gate": "silver_key", "circle": CIRCLE, "light": "searchlight"}
	for name: String in want:
		assert_str(st.own_tower(name)).override_failure_message(name).is_equal(want[name])
	assert_str(_strat(_cfg(), _table([_row([RIFLE])])).own_tower("r")).is_equal("")


## own_first: needs fronts_ready, an unbuilt own tower, and neither unreachable nor cap-blocked.
func test_own_first_conditions() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var st := _strat(cfg, _table([_circle_row()], {"build_first": 2}), true)
	assert_bool(st.own_first(_drv(sim), "circle", {}, 2)).is_false()  # no towers stand yet
	_place(sim, RIFLE)
	_place(sim, RIFLE)
	assert_bool(st.own_first(_drv(sim), "circle", {RIFLE: 2}, 2)).is_true()
	assert_bool(st.own_first(_drv(sim), "circle", {RIFLE: 2, CIRCLE: 1}, 2)).is_false()  # it stood once
	st.unreachable["tower:" + CIRCLE] = true
	assert_bool(st.own_first(_drv(sim), "circle", {RIFLE: 2}, 2)).is_false()
	st.unreachable.clear()
	assert_bool(st.own_first(_drv(sim), "circle", {RIFLE: 2}, 2)).is_true()


## A cap-blocked own tower does not hold the upgrades back.
func test_own_first_is_false_when_the_cap_guard_blocks_the_own_tower() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	_place(sim, RIFLE)
	var row := {"name": "m", "cycle": [RIFLE, SIGN], "branches": {RIFLE: "a"},
		"cap_floor": 30, "on_blocked": "skip"}
	var st := _strat(cfg, _table([row], {"build_first": 1}), true)
	assert_bool(st.own_first(_drv(sim), "m", {RIFLE: 1}, 1)).is_true()
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap  # cap would hit 0
	assert_bool(st.own_first(_drv(sim), "m", {RIFLE: 1}, 1)).is_false()


## Own tower first: with gold for the room chain and the circle only, the chain and the circle
## are bought and no rifleman is upgraded (the upgrade would have come first before S13).
func test_act_buys_the_own_tower_and_its_rooms_before_upgrades() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	var circle := _price(cfg, CIRCLE, ["sigil_room", "library", "ritual_chamber"])
	var up := cfg.towers[RIFLE].levels[1].upgrade_cost
	var chain := _room_cost(cfg, "sigil_room") + _room_cost(cfg, "library") \
		+ _room_cost(cfg, "ritual_chamber")
	_place(sim, RIFLE)
	_place(sim, RIFLE)
	sim.state.gold = chain + circle + up - 1  # one gold short of chain + circle + an upgrade
	var st := _strat(cfg, _table([_circle_row()], {"build_first": 2}), true)
	st.act(_drv(sim), "circle", 2, {RIFLE: 2})
	assert_array(_rooms(sim)).is_equal(
		["keepers_quarters", "library", "ritual_chamber", "sigil_room"])
	assert_int(_count(sim, CIRCLE)).is_equal(1)
	for t: SimTower in sim.state.towers:
		if t.def.id == RIFLE:
			assert_int(t.level).is_equal(0)


## Upgrades resume once the own tower has been built this run.
func test_upgrades_resume_after_the_own_tower_is_built() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	_place(sim, RIFLE)
	_place(sim, RIFLE)
	sim.state.gold = cfg.towers[RIFLE].levels[1].upgrade_cost
	var st := _strat(cfg, _table([_circle_row()], {"build_first": 2}), true)
	st.act(_drv(sim), "circle", 2, {RIFLE: 2, CIRCLE: 1})
	var levels := sim.state.towers.map(func(t: SimTower) -> int: return t.level)
	assert_array(levels).contains([1])


## Upgrades resume when the own tower is unreachable.
func test_upgrades_resume_when_the_own_tower_is_unreachable() -> void:
	var cfg := _cfg()
	var sim := _day(cfg, 0)
	_place(sim, RIFLE)
	_place(sim, RIFLE)
	sim.state.gold = cfg.towers[RIFLE].levels[1].upgrade_cost
	var st := _strat(cfg, _table([_circle_row()], {"build_first": 2}), true)
	st.unreachable["tower:" + CIRCLE] = true
	st.act(_drv(sim), "circle", 2, {RIFLE: 2})
	var levels := sim.state.towers.map(func(t: SimTower) -> int: return t.level)
	assert_array(levels).contains([1])


## Fills every buildable cell with a free rifleman, so a build finds no cell (Placement.NO_CELL).
func _fill_board(sim: Simulation) -> void:
	var gold := sim.state.gold
	sim.state.gold = 1000000
	for c in sim.state.map.grid.cells():
		if sim.state.map.is_buildable(c) and not sim.state.tower_at.has(c):
			sim.build_tower(RIFLE, c)
	sim.state.gold = gold
	sim.drain_events()


## A day's scene where the circle is the own tower and the board is full: [sim, strategies].
func _no_cell_scene(cfg: GameConfig, extra_gold: int) -> Array:
	var sim := _day(cfg, 0)
	_fill_board(sim)
	assert_bool(Placement.best_cell(cfg, _drv(sim), CIRCLE, {}, 1) == Placement.NO_CELL).is_true()
	var chain := _room_cost(cfg, "sigil_room") + _room_cost(cfg, "library") \
		+ _room_cost(cfg, "ritual_chamber")
	sim.state.gold = chain + extra_gold
	var st := _strat(cfg, _table([_circle_row()], {"build_first": 2}), true)
	return [sim, st]


## Own tower with no free cell: own_first is false for the rest of that day (act sets
## _own_no_cell_day) and true again the next day (the retry).
func test_own_first_is_false_on_the_no_cell_day_and_retries_the_next_day() -> void:
	var cfg := _cfg()
	var s := _no_cell_scene(cfg, cfg.towers[RIFLE].levels[1].upgrade_cost)
	var sim: Simulation = s[0]
	var st: Strategies = s[1]
	var d := _drv(sim)
	var built := {RIFLE: 2}
	assert_bool(st.own_first(d, "circle", built, 2)).is_true()
	var day := Strategies.day_of(d)
	st.act(d, "circle", 2, built)  # ends by calling the wave: the sim is on day + 1 now
	assert_int(_count(sim, CIRCLE)).is_equal(0)
	assert_int(st._own_no_cell_day).is_equal(day)
	# act's call_wave moved the sim on; put it back on the day the mark was set for.
	sim.state.wave_index = day - 1
	assert_bool(st.own_first(d, "circle", built, 2)).is_false()
	st._own_no_cell_day = day - 1  # a mark of an earlier day: the retry
	assert_bool(st.own_first(d, "circle", built, 2)).is_true()


## On the no-cell day act goes on to buy a tower upgrade that same day (the chain of rooms is
## bought, the circle finds no cell, the upgrade is not held back).
func test_no_cell_day_goes_on_to_buy_an_upgrade() -> void:
	var cfg := _cfg()
	var s := _no_cell_scene(cfg, cfg.towers[RIFLE].levels[1].upgrade_cost)
	var sim: Simulation = s[0]
	(s[1] as Strategies).act(_drv(sim), "circle", 2, {RIFLE: 2})
	assert_int(_count(sim, CIRCLE)).is_equal(0)
	var levels := sim.state.towers.map(func(t: SimTower) -> int: return t.level)
	assert_array(levels).contains([1])


## The same day with the lighthouse flag: a lighthouse level is bought when it is the next
## purchase (cheaper than any tower upgrade).
func test_no_cell_day_goes_on_to_buy_the_lighthouse() -> void:
	var cfg := _cfg()
	var s := _no_cell_scene(cfg, 0)
	var sim: Simulation = s[0]
	var st: Strategies = s[1]
	st.lighthouse = true
	var d := _drv(sim)
	var lh := d.lighthouse_upgrade_cost()
	assert_int(lh).is_greater(0)
	cfg.towers[RIFLE].levels[1].upgrade_cost = lh + 1  # the lighthouse is the cheaper purchase
	assert_bool(st.lighthouse_next(d, "circle")).is_true()
	sim.state.gold += lh
	var level := sim.state.lighthouse_level
	st.act(d, "circle", 2, {RIFLE: 2})
	assert_int(_count(sim, CIRCLE)).is_equal(0)
	assert_int(sim.state.lighthouse_level).is_equal(level + 1)


## A cap-blocked room on the own tower's way: own_first is false (skip and fallback rows) and
## nothing is marked unreachable.
func test_own_first_is_false_while_the_next_room_is_cap_blocked() -> void:
	var rows := [
		{"name": "m", "cycle": [RIFLE, SIGN], "branches": {RIFLE: "a"},
			"cap_floor": 30, "on_blocked": "skip"},
		_occult_row()]
	for row: Dictionary in rows:
		var cfg := _cfg()
		var sim := _day(cfg, 0)
		_place(sim, RIFLE)
		var name: String = row["name"]
		var st := _strat(cfg, _table([row], {"build_first": 1}), true)
		assert_bool(st.own_first(_drv(sim), name, {RIFLE: 1}, 1)).override_failure_message(name).is_true()
		cfg.rooms.rooms["sigil_room"].sanity_reserve = sim.state.sanity_cap - 29.0  # cap < 30
		assert_bool(st.own_first(_drv(sim), name, {RIFLE: 1}, 1)).override_failure_message(name).is_false()
		sim.state.gold = 100000
		st.act(_drv(sim), name, 1, {RIFLE: 1})
		assert_bool(_drv(sim).rooms_built().has("sigil_room")).is_false()
		assert_dict(st.unreachable).override_failure_message(name).is_empty()


## Rooms off: upgrades still come before the next build (unchanged behaviour).
func test_rooms_off_upgrades_stay_before_builds() -> void:
	var cfg := _cfg(false, 0)
	var sim := _day(cfg, 0)
	_place(sim, RIFLE)
	_place(sim, RIFLE)
	var up := cfg.towers[RIFLE].levels[1].upgrade_cost
	sim.state.gold = up
	var st := _strat(cfg, _table([_circle_row()], {"build_first": 2}), true)
	st.act(_drv(sim), "circle", 2, {RIFLE: 2})
	var levels := sim.state.towers.map(func(t: SimTower) -> int: return t.level)
	assert_array(levels).contains([1])
	assert_int(_count(sim, CIRCLE)).is_equal(0)


# --- 11. rooms off (behaviour 1) -----------------------------------------------------------------

## Rooms off: no build_room command is ever issued and the RUN line has no room key.
func test_rooms_off_issues_no_room_command_and_adds_no_run_key() -> void:
	var cfg := _cfg(false)
	assert_bool(_drv(_day(cfg, 0)).rooms_on()).is_false()
	var b := _harness(cfg, _table([_row([RIFLE, HARP])], {"build_first": 0}))
	var run: Dictionary = b.call("_play", "r", 1000)
	for k: String in ROOM_KEYS:
		assert_bool(run.has(k)).override_failure_message(k).is_false()
	var sim := _day(cfg, 1000)
	var st := _strat(cfg, _table([_row([RIFLE, HARP])], {"build_first": 0}), true)
	st.act(_drv(sim), "r", 0, {})
	assert_bool(sim.state.command_log.any(
		func(c: Array) -> bool: return c[1] == "build_room")).is_false()
	assert_int(st.locked_waits).is_equal(0)


# --- 12. RUN keys (behaviour 12, F1) -------------------------------------------------------------

## Rooms on: every room key is on the line, with values the events support. A room bought in
## day 1's act is logged for day 1 (F1), not day 2.
func test_run_keys_match_the_events_and_the_room_day_is_the_buying_day() -> void:
	var cfg := _cfg()
	var boathouse := _room_cost(cfg, "boathouse")
	var b := _harness(cfg, _table([_row([HARP])], {"build_first": 0, "shrine_night": 0}))
	var run: Dictionary = b.call("_play", "r", 1000)
	for k: String in ROOM_KEYS:
		assert_bool(run.has(k)).override_failure_message(k).is_true()
	var rooms: Dictionary = run["rooms"]
	assert_bool(rooms.has("keepers_quarters")).is_false()  # built-in rooms are left out
	assert_int(rooms["boathouse"]).is_equal(1)  # day 1: the build phase before wave 1
	assert_int(run["room_gold"]).is_equal(boathouse)
	assert_int(run["locked_waits"]).is_equal(0)
	assert_array(run["rooms_unreachable"]).is_empty()
	var used: Dictionary = run["unlocks_used"]
	assert_int(used["tower:harpooner"]).is_greater(0)
	assert_bool(run["arrivals"] is Dictionary).is_true()


## Dawn arrivals are counted per kind: the Boathouse sends 1 harpooner a dawn.
func test_run_arrivals_count_men_by_kind() -> void:
	var cfg := _cfg()
	var b := _harness(cfg, _table([_row([HARP])], {"build_first": 0}))
	b.set("_max_ticks", 3 * CAP)
	var run: Dictionary = b.call("_play", "r", 1000)
	assert_bool(run["rooms"].has("boathouse")).is_true()
	var arrivals: Dictionary = run["arrivals"]
	assert_int(arrivals.get(HARP, 0)).is_greater(0)
	assert_int(arrivals[HARP]).is_less_equal(cfg.rooms.rooms["boathouse"].people.beds)
	assert_bool(arrivals.has("dynamite_crew")).is_false()  # its room never stood


## The harness plays a run to its end with rooms on and a SAVE on the line (locked_waits).
func test_run_locked_waits_counts_saving_days() -> void:
	var cfg := _cfg(true, 0)
	var b := _harness(cfg, _table([_row([HARP])], {"build_first": 0}))
	var run: Dictionary = b.call("_play", "r", 1000)
	assert_int(run["locked_waits"]).is_greater(0)
	assert_int(run["room_gold"]).is_equal(0)


# --- 12b. RUN keys, exact (verify F3) ------------------------------------------------------------

## Collects what the run's events say, by its own count: TOWER_BUILT per def, TOWER_UPGRADED
## per "<def>.<branch>" and dawn arrivals per crew kind.
class EventTally:
	var built := {}
	var branched := {}
	var arrived := {}

	func sink(_sim, evs: Array) -> void:
		for ev: SimEvent in evs:
			if ev.type == SimEvent.Type.TOWER_BUILT:
				built[ev.data["def"]] = built.get(ev.data["def"], 0) + 1
			elif ev.type == SimEvent.Type.TOWER_UPGRADED and ev.data["branch"] != "":
				var k: String = "%s.%s" % [ev.data["def"], ev.data["branch"]]
				branched[k] = branched.get(k, 0) + 1
			elif ev.type == SimEvent.Type.CREW_CHANGED and ev.data["reason"] == "arrive":
				arrived[ev.data["kind"]] = arrived.get(ev.data["kind"], 0) + ev.data["delta"]


## A harpooner-only row (the harpooner is the only room-opened tower it builds) with upgrades
## off: unlocks_used is exactly {"tower:harpooner": N}, N = harpooners built; arrivals count the
## men the events say arrived, per kind.
func test_run_unlocks_used_counts_the_own_tower_exactly() -> void:
	var cfg := _cfg()
	var tally := EventTally.new()
	var b := _harness(cfg, _table([_row([HARP])], {"build_first": 0}))
	b.set("_upgrades", false)
	b.set("_event_sink", tally.sink)
	var run: Dictionary = b.call("_play", "r", 1000)
	var n: int = tally.built.get(HARP, 0)
	assert_int(n).is_greater(0)  # the row builds nothing else, so the run built harpooners
	assert_dict(run["unlocks_used"]).is_equal({"tower:" + HARP: n})
	assert_dict(run["arrivals"]).is_equal(tally.arrived)
	assert_int(run["arrivals"].get(HARP, 0)).is_greater(0)


## Riflemen with the pick "a" and gold for the rooms: the shooting range and gallery are bought and
## the L3 branch comes; unlocks_used names "branch:rifleman.a" with the L3 upgrades counted by
## the events (the rifleman is opened by a room too: its "tower:" key counts its builds).
func test_run_unlocks_used_counts_an_unlocked_branch() -> void:
	var cfg := _cfg(true, 3000)
	var tally := EventTally.new()
	var b := _harness(cfg, _table([_row([RIFLE])], {"build_first": 0}))
	b.set("_upgrades", true)
	b.set("_event_sink", tally.sink)
	var run: Dictionary = b.call("_play", "r", 1000)
	var l3: int = tally.branched.get("rifleman.a", 0)
	assert_int(l3).is_greater(0)
	assert_bool(run["rooms"].has("shooting_range")).is_true()
	assert_dict(run["unlocks_used"]).is_equal(
		{"branch:rifleman.a": l3, "tower:" + RIFLE: tally.built.get(RIFLE, 0)})
