class_name LabGenericEventsTest
extends SimTestBase
## LT-139: the lab counts every SimEvent type generically (tools/bot_runs.gd tally_event) and
## reads the run cap and the post tower from strategies.json tunables. Pins: a type with no
## lab special case is counted, `events` lists every type (zeros too), sorted keys, the
## ticks_per_wave cap and its default, tunable validation, post_tower use, reason-gated deltas.

const BOT_PATH := "res://tools/bot_runs.gd"
const Bot := preload("res://tools/bot_runs.gd")
const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const Placement := preload("res://tools/bot/bot_placement.gd")
const R := SimCommand.CommandResult
const RIFLE := "rifleman"
const STRAT := "mundane"
const T := SimEvent.Type

var _bot_script: GDScript
var _bots: Array[Object] = []


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


# --- helpers -----------------------------------------------------------------------------------

func _shipped_raw() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))


## The shipped table with tunables overridden / erased (erase: keys to remove first).
func _table(tunables := {}, erase: Array = []) -> Table:
	var raw := _shipped_raw()
	for k: String in erase:
		raw["tunables"].erase(k)
	for k: String in tunables:
		raw["tunables"][k] = tunables[k]
	return Table.parse_text(JSON.stringify(raw))


## A bot harness on the real config (constructor skipped) capped at `cap` ticks.
func _bot(cap: int, table: Table = null) -> Object:
	if _bot_script == null:
		var src := FileAccess.get_file_as_string(BOT_PATH)
		assert_bool(src.contains("func _init() -> void:")).is_true()
		_bot_script = GDScript.new()
		_bot_script.source_code = src.replace("func _init() -> void:", "func _unused_init() -> void:")
		assert_int(_bot_script.reload()).is_equal(OK)
	var b: Object = _bot_script.new()
	_bots.append(b)
	b.set("_cfg", real_config())
	b.set("_max_ticks", cap)
	if table != null:
		b.set("_table", table)
	return b


## Runs the tally on `evs` into fresh dictionaries; returns [events, deltas, flags].
func _tally(evs: Array) -> Array:
	var events := {}
	for n: String in T.keys():
		events[n] = 0
	var deltas := {}
	var flags := {}
	for ev: SimEvent in evs:
		Bot.tally_event(ev, T.keys(), events, deltas, flags)
	return [events, deltas, flags]


func _day(cfg: GameConfig, gold: int) -> Simulation:
	var sim := Simulation.new(cfg, 1000)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	sim.state.gold = gold
	sim.drain_events()
	return sim


# --- 1: generic counting -------------------------------------------------------------------------

## TARGET_PRIORITY_SET has no lab special case; it is counted by name, others stay 0.
func test_tally_counts_a_type_the_lab_has_no_branch_for() -> void:
	var out := _tally([SimEvent.new(T.TARGET_PRIORITY_SET, 1, 3),
		SimEvent.new(T.TARGET_PRIORITY_SET, 2, 3), SimEvent.new(T.SHOT, 2, 3)])
	assert_int(out[0]["TARGET_PRIORITY_SET"]).is_equal(2)
	assert_int(out[0]["SHOT"]).is_equal(1)
	assert_int(out[0]["LEAKED"]).is_equal(0)
	assert_array(out[0].keys()).is_equal(T.keys())


## In a real run `events` has every SimEvent.Type key; a synthetic event injected through the
## sink shows up in it and in no derived key; absent types are 0.
func test_run_events_list_every_type_and_count_an_injected_one() -> void:
	var b := _bot(300)
	var fired := [false]
	b.set("_event_sink", func(_drv: SimDriver, evs: Array[SimEvent]) -> void:
		if not fired[0]:
			fired[0] = true
			evs.append(SimEvent.new(T.TARGET_PRIORITY_SET, 0, 0))
			evs.append(SimEvent.new(T.TARGET_PRIORITY_SET, 0, 0)))
	var run: Dictionary = b.call("_play", STRAT, 1000)
	var ev: Dictionary = run["events"]
	assert_array(ev.keys()).is_equal(T.keys())
	assert_int(ev["TARGET_PRIORITY_SET"]).is_equal(2)
	assert_int(ev["OUTCOME"]).is_equal(0)
	assert_int(run["shots"]).is_equal(ev["SHOT"])
	assert_int(run["posts"]).is_equal(ev["POST_DEPLOYED"])


# --- 2: deterministic order ----------------------------------------------------------------------

func test_sorted_keys_orders_by_key_and_keeps_values() -> void:
	var out: Dictionary = Bot._sorted_keys({"b:x": 2, "a.y": 1, "GOLD_CHANGED:oil": -3})
	assert_array(out.keys()).is_equal(["GOLD_CHANGED:oil", "a.y", "b:x"])
	assert_array(out.values()).is_equal([-3, 1, 2])


func test_run_delta_and_flag_keys_are_sorted() -> void:
	var b := _bot(300)
	b.set("_event_sink", func(_drv: SimDriver, evs: Array[SimEvent]) -> void:
		evs.append(SimEvent.new(T.GOLD_CHANGED, 0, 0, {"delta": 1, "reason": "zeta"}))
		evs.append(SimEvent.new(T.GOLD_CHANGED, 0, 0, {"delta": 1, "reason": "alpha"})))
	var run: Dictionary = b.call("_play", STRAT, 1000)
	var keys: Array = run["event_deltas"].keys()
	var sorted := keys.duplicate()
	sorted.sort()
	assert_array(keys).is_equal(sorted)
	assert_bool(keys.has("GOLD_CHANGED:alpha")).is_true()
	var fkeys: Array = run["event_flags"].keys()
	var fsorted := fkeys.duplicate()
	fsorted.sort()
	assert_array(fkeys).is_equal(fsorted)


# --- 3: run cap ----------------------------------------------------------------------------------

func test_tick_cap_uses_ticks_per_wave_and_defaults_to_10800() -> void:
	var waves := real_config().waves.waves.size()
	var t := _table({"ticks_per_wave": 500})
	assert_array(t.errors).is_empty()
	assert_int(_bot(0, t).call("_tick_cap")).is_equal(500 * waves)
	var d := _table({}, ["ticks_per_wave"])
	assert_array(d.errors).is_empty()
	assert_int(d.ticks_per_wave).is_equal(10800)
	assert_int(_bot(0, d).call("_tick_cap")).is_equal(10800 * waves)


# --- 4: tunable validation -----------------------------------------------------------------------

func test_read_tunables_rejects_bad_ticks_per_wave_and_post_tower() -> void:
	for bad: Variant in [0, -5]:
		var t := _table({"ticks_per_wave": bad})
		assert_bool(t.errors.any(func(e: String) -> bool: return e.contains("ticks_per_wave"))) \
			.override_failure_message("ticks_per_wave %s accepted" % [bad]).is_true()
	var one := _table({"ticks_per_wave": 1})
	assert_array(one.errors).is_empty()
	for bad: Variant in ["", 5, null, true]:
		var t := _table({"post_tower": bad})
		assert_bool(t.errors.any(func(e: String) -> bool: return e.contains("post_tower"))) \
			.override_failure_message("post_tower %s accepted" % [bad]).is_true()
	var dflt := _table({}, ["post_tower"])
	assert_array(dflt.errors).is_empty()
	assert_str(dflt.post_tower).is_equal(RIFLE)


# --- 5: post_tower -------------------------------------------------------------------------------

func test_check_towers_validates_post_tower() -> void:
	var cfg := real_config()
	assert_array(_table({"post_tower": "nosuch_tower"}).check_towers(cfg)) \
		.contains("tunables.post_tower: unknown tower \"nosuch_tower\"")
	assert_array(_table().check_towers(cfg)).is_empty()


## The post goes to the best free cell of the table's post_tower: two towers with different
## ranges score cells differently, and the post follows whichever the table names.
func test_night_posts_use_the_post_tower_cell() -> void:
	var cfg := real_config()
	var men := cfg.crew.post.crew
	var cells := {}
	for id: String in cfg.towers:
		var sim := _day(cfg, 0)
		sim.state.crew[RIFLE] = men
		assert_int(sim.call_wave()).is_equal(R.OK)
		for e in sim.state.enemies:
			e.dead = true
		for i in 4:
			sim.spawn_enemy("cultist", false)
		sim.drain_events()
		var st := Strategies.new()
		st.cfg = cfg
		st.table = _table({"post_tower": id, "post_min_live": 1})
		var drv := SimDriver.for_sim(sim)
		var want := Placement.best_cell(cfg, drv, id, {})
		st.night_posts(drv)
		var posts := sim.state.towers.filter(func(t: SimTower) -> bool: return t.post)
		assert_int(posts.size()).is_equal(1)
		assert_object(posts[0].cell).is_equal(want)
		cells[want] = true
	# At least two post towers disagree on the cell, so the id is what picked it.
	assert_int(cells.size()).is_greater(1)


# --- 6: reason-gated deltas ----------------------------------------------------------------------

func test_tally_deltas_need_a_string_reason_and_a_numeric_delta() -> void:
	var out := _tally([
		SimEvent.new(T.GOLD_CHANGED, 1, 0, {"delta": 5, "reason": "relic_sale"}),
		SimEvent.new(T.GOLD_CHANGED, 1, 0, {"delta": 2, "reason": "relic_sale"}),
		SimEvent.new(T.GOLD_CHANGED, 1, 0, {"delta": -3, "reason": "oil"}),
		SimEvent.new(T.OIL_CHANGED, 1, 0, {"delta": 4, "reason": "relic_sale"}),
		SimEvent.new(T.GOLD_CHANGED, 1, 0, {"delta": 9}),
		SimEvent.new(T.GOLD_CHANGED, 1, 0, {"reason": "relic_sale"})])
	assert_dict(out[1]).is_equal({"GOLD_CHANGED:relic_sale": 7, "GOLD_CHANGED:oil": -3,
		"OIL_CHANGED:relic_sale": 4})
	assert_int(out[0]["GOLD_CHANGED"]).is_equal(5)


## RUN keys read the gated sums: relics_sold only counts GOLD_CHANGED relic_sale, oil_gold
## GOLD_CHANGED oil, oil_bought OIL_CHANGED buy; same reason on another type or another
## reason on the same type adds nothing.
func test_run_gated_keys_count_only_their_type_and_reason() -> void:
	var b := _bot(300)
	var fired := [false]
	b.set("_event_sink", func(_drv: SimDriver, evs: Array[SimEvent]) -> void:
		if fired[0]:
			return
		fired[0] = true
		evs.append(SimEvent.new(T.GOLD_CHANGED, 0, 0, {"delta": 7, "reason": "relic_sale"}))
		evs.append(SimEvent.new(T.GOLD_CHANGED, 0, 0, {"delta": -11, "reason": "oil"}))
		evs.append(SimEvent.new(T.OIL_CHANGED, 0, 0, {"delta": 13, "reason": "buy"}))
		evs.append(SimEvent.new(T.OIL_CHANGED, 0, 0, {"delta": 100, "reason": "relic_sale"}))
		evs.append(SimEvent.new(T.GOLD_CHANGED, 0, 0, {"delta": 100, "reason": "other"})))
	var run: Dictionary = b.call("_play", STRAT, 1000)
	# The same seed without the injection is the baseline (the bot's own events count too).
	var base: Dictionary = _bot(300).call("_play", STRAT, 1000)
	assert_int(run["relics_sold"] - base["relics_sold"]).is_equal(7)
	assert_int(run["oil_gold"] - base["oil_gold"]).is_equal(11)
	assert_int(run["oil_bought"] - base["oil_bought"]).is_equal(13)
