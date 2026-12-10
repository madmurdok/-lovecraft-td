class_name LabTwoFrontTest
extends SimTestBase
## LT-196 §1/§3 (docs/design/LT-196-lab-two-front.md): the lab's two-front RUN keys
## (tools/bot_runs.gd). Kill attribution goes to the last tower that hit the enemy (SHOT id,
## BLAST data.tower); a centre tower stands within R = MapGenParams.two_front().tower_range of
## the lighthouse; rifts are counted at RIFT_OPENED (sites, lit, spawned incl. route_row, the
## config's base). The six keys exist only on a two-front map. Centre attribution is pinned
## with constructed events, not a lab run (the current bot builds no centre tower).

const BOT_PATH := "res://tools/bot_runs.gd"
const Bot := preload("res://tools/bot_runs.gd")
const MAPS := "res://tools/balance/maps/"
const STRAT := "mundane"
const T := SimEvent.Type
const CENTRE := 1
const FAR := 2
const GONE := 3  ## a tower id the snapshot lacks (centre_of -> -1)

var _bot_script: GDScript
var _bots: Array[Object] = []


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


# --- helpers -----------------------------------------------------------------------------------

## A bot harness on `cfg` (constructor skipped) capped at `cap` ticks.
func _bot(cfg: GameConfig, cap := 300) -> Object:
	if _bot_script == null:
		var src := FileAccess.get_file_as_string(BOT_PATH)
		assert_bool(src.contains("func _init() -> void:")).is_true()
		_bot_script = GDScript.new()
		_bot_script.source_code = src.replace("func _init() -> void:", "func _unused_init() -> void:")
		assert_int(_bot_script.reload()).is_equal(OK)
	var b: Object = _bot_script.new()
	_bots.append(b)
	b.set("_cfg", cfg)
	b.set("_max_ticks", cap)
	return b


## The config of a shipped lab map: `stem`.map.json + `stem`.waves.json over data/.
func _map_config(map_stem: String, waves_stem := "") -> GameConfig:
	var ws := waves_stem if waves_stem != "" else map_stem
	var r := load_edited(func(dir: String) -> void:
		write_file(dir, "map.json", FileAccess.get_file_as_string(MAPS + map_stem + ".map.json"))
		write_file(dir, "waves.json", FileAccess.get_file_as_string(MAPS + ws + ".waves.json")))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


## The shipped data is a two-front map (LT-198: two_front_s1; LT-236: spit_01), so the
## two-front config is res://data itself.
func _two_front() -> GameConfig:
	var cfg := real_config()
	assert_bool(cfg.map.two_front).is_true()
	return cfg


## centre_of over fixed towers: CENTRE -> 1, FAR -> 0, anything else -> -1.
func _centre_of() -> Callable:
	return func(id: int) -> int:
		if id == CENTRE:
			return 1
		if id == FAR:
			return 0
		return -1


## rift_base_of that encodes the wave it was asked for (100 per wave).
func _base_of() -> Callable:
	return func(wave: int) -> int: return 100 * wave


## Runs front_tally over `evs` into a fresh acc (fakes: ids -> true).
func _tally(evs: Array, fakes := {}) -> Dictionary:
	var acc := {}
	for ev: SimEvent in evs:
		Bot.front_tally(ev, _centre_of(), fakes, _base_of(), acc)
	return acc


func _shot(tower: int, hits: Array) -> SimEvent:
	return SimEvent.new(T.SHOT, 0, tower, {"hits": hits})


func _died(id: int, source := "rifleman") -> SimEvent:
	return SimEvent.new(T.DIED, 0, id, {"source": source})


func _n(acc: Dictionary, key: String) -> int:
	return acc.get(key, 0)


# --- 1-4a: kill attribution ------------------------------------------------------------------------

## A kill of an enemy a centre tower hit counts in both keys; one a far tower hit only in
## tower_kills.
func test_kill_counts_centre_only_for_a_centre_hitter() -> void:
	var acc := _tally([_shot(CENTRE, [10]), _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(1)
	assert_int(_n(acc, "centre_kills")).is_equal(1)
	acc = _tally([_shot(FAR, [11]), _died(11)])
	assert_int(_n(acc, "tower_kills")).is_equal(1)
	assert_int(_n(acc, "centre_kills")).is_equal(0)
	# Mixed run: two kills, one of them central.
	acc = _tally([_shot(CENTRE, [10]), _shot(FAR, [11]), _died(11), _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(2)
	assert_int(_n(acc, "centre_kills")).is_equal(1)


## The last tower that hit the enemy decides, in either order.
func test_last_hitter_decides_the_centre_flag() -> void:
	var acc := _tally([_shot(CENTRE, [10]), _shot(FAR, [10]), _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(1)
	assert_int(_n(acc, "centre_kills")).is_equal(0)
	acc = _tally([_shot(FAR, [10]), _shot(CENTRE, [10]), _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(1)
	assert_int(_n(acc, "centre_kills")).is_equal(1)


## BLAST attributes its hits to data.tower, not to the event id.
func test_blast_attributes_to_data_tower() -> void:
	var blast := SimEvent.new(T.BLAST, 0, FAR, {"tower": CENTRE, "hits": [10, 12]})
	var acc := _tally([blast, _died(10), _died(12)])
	assert_int(_n(acc, "tower_kills")).is_equal(2)
	assert_int(_n(acc, "centre_kills")).is_equal(2)
	blast = SimEvent.new(T.BLAST, 0, CENTRE, {"tower": FAR, "hits": [10]})
	acc = _tally([blast, _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(1)
	assert_int(_n(acc, "centre_kills")).is_equal(0)


## A kill nobody hit, a fake's death and a debug kill count nowhere.
func test_unhit_fake_and_debug_kills_count_nowhere() -> void:
	var acc := _tally([_died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(0)
	assert_int(_n(acc, "centre_kills")).is_equal(0)
	acc = _tally([_shot(CENTRE, [20]), _died(20)], {20: true})
	assert_int(_n(acc, "tower_kills")).is_equal(0)
	assert_int(_n(acc, "centre_kills")).is_equal(0)
	acc = _tally([_shot(CENTRE, [10]), _died(10, "debug")])
	assert_int(_n(acc, "tower_kills")).is_equal(0)
	assert_int(_n(acc, "centre_kills")).is_equal(0)


## A shot from a tower the snapshot lacks records nothing: alone its target's kill counts
## nowhere, after a centre hit the centre flag stands.
func test_shot_of_an_unknown_tower_records_nothing() -> void:
	var acc := _tally([_shot(GONE, [10]), _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(0)
	acc = _tally([_shot(CENTRE, [10]), _shot(GONE, [10]), _died(10)])
	assert_int(_n(acc, "tower_kills")).is_equal(1)
	assert_int(_n(acc, "centre_kills")).is_equal(1)


# --- 6: rifts ----------------------------------------------------------------------------------------

## RIFT_OPENED adds its sites, its lit sites, every counts dict's creatures (route_row's too)
## and rift_base_of(data.wave); a 0-site wave adds no site.
func test_rift_opened_counts_sites_lit_spawned_and_base() -> void:
	var opened := SimEvent.new(T.RIFT_OPENED, 0, 0, {"wave": 2,
		"cells": [Vector2i(1, 1), Vector2i(2, 2), Vector2i(3, 3)], "lit": [true, false, true],
		"counts": [{"hybrid": 2}, {"hybrid": 1, "cultist": 1}, {}]})
	var acc := _tally([opened])
	assert_int(_n(acc, "rift_sites")).is_equal(3)
	assert_int(_n(acc, "rift_lit")).is_equal(2)
	assert_int(_n(acc, "rift_spawned")).is_equal(4)
	assert_int(_n(acc, "rift_base")).is_equal(200)
	var row_only := SimEvent.new(T.RIFT_OPENED, 0, 0, {"wave": 3, "cells": [], "lit": [],
		"counts": [], "route_row": {"route": "land_1", "counts": {"hybrid": 5}, "lit": false}})
	acc = _tally([opened, row_only])
	assert_int(_n(acc, "rift_sites")).is_equal(3)
	assert_int(_n(acc, "rift_lit")).is_equal(2)
	assert_int(_n(acc, "rift_spawned")).is_equal(9)
	assert_int(_n(acc, "rift_base")).is_equal(500)


## Events front_tally does not handle add no FRONT_KEYS.
func test_other_events_add_no_front_key() -> void:
	var acc := _tally([SimEvent.new(T.WAVE_CLEARED, 0, 0, {}), _shot(CENTRE, [10])])
	for key: String in Bot.FRONT_KEYS:
		assert_bool(acc.has(key)).override_failure_message(key).is_false()


## _rift_base: the (unhalved) spawns total of a 1-based wave's rift in the config, read here
## from the shipped waves file (res://data/waves.json); 0 for a sea wave and out of range.
func test_rift_base_sums_the_config_spawns_of_the_wave() -> void:
	var b := _bot(_two_front())
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/waves.json"))
	var waves: Array = raw["waves"]
	var land := 0
	for i in waves.size():
		var want := 0
		if waves[i].has("rift"):
			land += 1
			for s: Dictionary in waves[i]["rift"]["spawns"]:
				want += int(s["count"])
		assert_int(b.call("_rift_base", i + 1)).override_failure_message("wave %d" % (i + 1)) \
			.is_equal(want)
	assert_int(land).is_greater(0)
	assert_int(land).is_less(waves.size())  # a sea wave is among those giving 0
	assert_int(b.call("_rift_base", 0)).is_equal(0)
	assert_int(b.call("_rift_base", waves.size() + 1)).is_equal(0)


# --- 5/5a: the centre ------------------------------------------------------------------------------

## A cell exactly R = MapGenParams.two_front().tower_range hex steps from L is centre, one step
## farther is not; R is read once into _centre_r.
## LT-236: on the lab's one-cell-L map two_front_s1 (v2). _is_centre measures from every
## lighthouse cell (LT-234), so on the shipped spit_01 (a 4-cell diamond) a cell R + 1 steps
## from the anchor L is still within R of a neighbouring L cell; the goal-set case is
## lighthouse_goal_set_test's test_bot_centre_is_within_r_of_any_l_cell.
func test_is_centre_includes_exactly_r_and_reads_r_once() -> void:
	var cfg := _map_config("two_front_s1")
	assert_int(cfg.map.lighthouse_cells().size()).is_equal(1)
	var b := _bot(cfg)
	var r := MapGenParams.two_front().tower_range
	var l: Vector2i = cfg.map.lighthouse
	var n := int(r)
	assert_float(float(n)).is_equal(r)  # R is a whole number of steps
	for d: Vector2i in [Vector2i(n, 0), Vector2i(0, n), Vector2i(-n, 0)]:
		# Fixture check: the cell lies exactly at R (not within R - 0.1).
		assert_bool(ChokepointMetric.within(cfg.map.grid, l + d, l, r - 0.1)).is_false()
		assert_bool(b.call("_is_centre", l + d)).override_failure_message(str(d)).is_true()
	assert_bool(b.call("_is_centre", l)).is_true()
	assert_bool(b.call("_is_centre", l + Vector2i(n + 1, 0))).is_false()
	assert_bool(b.call("_is_centre", l + Vector2i(0, n + 1))).is_false()
	assert_float(b.get("_centre_r")).is_equal(r)
	# Cached: a changed _centre_r is used as is, not read again.
	b.set("_centre_r", 1.0)
	assert_bool(b.call("_is_centre", l + Vector2i(n, 0))).is_false()


## _tower_centre over a snapshot: 1 for a tower within R of L, 0 for one beyond, -1 for an id
## the snapshot lacks.
func test_tower_centre_reads_the_snapshot() -> void:
	var cfg := _two_front()
	var b := _bot(cfg)
	var r := MapGenParams.two_front().tower_range
	var l: Vector2i = cfg.map.lighthouse
	var sim := Simulation.new(cfg, 1000)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	sim.state.gold = 100000
	var def_id: String = cfg.towers.keys()[0]
	var near := Vector2i(-1, -1)
	var far := Vector2i(-1, -1)
	for y in cfg.map.height:
		for x in cfg.map.width:
			var c := Vector2i(x, y)
			if sim.can_build(def_id, c) != SimCommand.CommandResult.OK:
				continue
			if ChokepointMetric.within(cfg.map.grid, c, l, r):
				if near.x < 0:
					near = c
			elif far.x < 0:
				far = c
	assert_int(far.x).is_greater_equal(0)
	assert_int(near.x).is_greater_equal(0)
	assert_int(sim.build_tower(def_id, far)).is_equal(SimCommand.CommandResult.OK)
	assert_int(sim.build_tower(def_id, near)).is_equal(SimCommand.CommandResult.OK)
	var st := SimDriver.for_sim(sim).board_snapshot()
	var max_id := 0
	var seen := 0
	for t in st.towers:
		max_id = maxi(max_id, t.id)
		var want := 1 if t.cell == near else 0
		assert_int(b.call("_tower_centre", t.id, st)).override_failure_message(str(t.cell)) \
			.is_equal(want)
		seen += 1
	assert_int(seen).is_equal(2)
	assert_int(b.call("_tower_centre", max_id + 1000, st)).is_equal(-1)


# --- 7/8: the gate -----------------------------------------------------------------------------------

## On a two-front map every RUN has the six keys as ints: all 0 before anything happens, and
## after wave 1 (land, with a rift) its sites and the config's base of the waves begun.
func test_two_front_run_has_the_six_keys() -> void:
	# LT-218: shipped waves 1-6 have no rift, so this run plays the shipped waves 11-20 (the
	# LT-198 waves, wave 11 opens a rift) as its waves 1-10, on a config of its own.
	var cfg := ConfigLoader.load_dir("res://data").config
	assert_bool(cfg.map.two_front).is_true()
	cfg.waves.waves = cfg.waves.waves.slice(10)
	var short: Dictionary = _bot(cfg, 30).call("_play", STRAT, 1000)
	for key: String in Bot.FRONT_KEYS:
		assert_bool(short.has(key)).override_failure_message(key).is_true()
		assert_int(typeof(short[key])).override_failure_message(key).is_equal(TYPE_INT)
		assert_int(short[key]).override_failure_message(key).is_equal(0)
	assert_object(cfg.waves.waves[0].rift).is_not_null()
	var w1_base := 0
	for s in cfg.waves.waves[0].rift.spawns:
		w1_base += s.count
	# Long enough for wave 1's rift to open (build phase + at_s + open_s).
	var cap := SimTime.TICK_RATE * (int(cfg.waves.build_phase_seconds) + 60)
	var run: Dictionary = _bot(cfg, cap).call("_play", STRAT, 1000)
	for key: String in Bot.FRONT_KEYS:
		assert_int(typeof(run[key])).override_failure_message(key).is_equal(TYPE_INT)
	assert_int(run["rift_sites"]).is_greater(0)
	assert_int(run["rift_lit"]).is_between(0, run["rift_sites"])
	# LT-198: on the shipped waves wave 2 is land too, and the bot may reach it inside the cap,
	# so the base is the config's sum over the waves begun: through waves_survived (+1 when the
	# current wave's rift has opened), never less than wave 1's.
	var begun: int = run["waves_survived"]
	var sums := [0]
	for w in cfg.waves.waves:
		var base := 0
		if w.rift != null:
			for s in w.rift.spawns:
				base += s.count
		sums.append(sums[-1] + base)
	assert_int(run["rift_base"]).is_greater_equal(w1_base)
	assert_array([sums[begun], sums[mini(begun + 1, sums.size() - 1)]]) \
		.override_failure_message("rift_base %d, waves_survived %d, sums %s" % [run["rift_base"],
			begun, sums]).contains([run["rift_base"]])
	assert_int(run["centre_kills"]).is_between(0, run["tower_kills"])


## The one-front v2 map (lt182) adds none of the six keys, and the two-front run's key set is
## its set plus exactly the six. (LT-198: the v1 data arm is gone; the shipped data is
## two-front and the v1 map format no longer ships.)
func test_one_front_runs_have_no_front_key() -> void:
	var one: Dictionary = _bot(_map_config("small_s1")).call("_play", STRAT, 1000)
	var two: Dictionary = _bot(_two_front()).call("_play", STRAT, 1000)
	for key: String in Bot.FRONT_KEYS:
		assert_bool(one.has(key)).override_failure_message("lt182 " + key).is_false()
	var k1 := one.keys()
	k1.sort()
	var want := k1 + Bot.FRONT_KEYS
	want.sort()
	var got := two.keys()
	got.sort()
	assert_array(got).is_equal(want)
