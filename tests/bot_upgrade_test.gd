class_name BotUpgradeTest
extends SimTestBase
## LT-24 §5 bot "wide then deep" (Decision 6): build build_first towers first, then the
## cheapest upgrade (ties -> lower id), L3 from the row's branches (or `--branch=`, LT-29), pending
## branches skipped (none since LT-29), the occult sanity guard, no upgrade during a wave, and
## `--upgrades=0`.
## tools/bot_runs.gd is a SceneTree script whose _init plays every run and quits, so the
## suite compiles a copy of its source with _init renamed and calls the bot's functions on
## constructed sims (real res://data config). The L3 pick is pinned here, not on full runs:
## with today's config no bot reaches L3 (LT-24/S2 behaviour 13 correction).

const BOT_PATH := "res://tools/bot_runs.gd"
const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Placement := preload("res://tools/bot/bot_placement.gd")
const Table := preload("res://tools/bot/strategy_table.gd")  ## LT-101: tools/bot/strategies.json
const R := SimCommand.CommandResult
const RIFLE := "rifleman"
const HARP := "harpooner"
const SIGN := "elder_sign"
const NECRO := "necronomicon_reader"
## RUN keys of the pre-LT-24 harness (`--upgrades=0` must print exactly these).
const BASELINE_KEYS := ["strategy", "seed", "outcome", "waves_survived", "gold",
	"final_sanity", "wave_end_sanity", "seconds", "fakes", "astray", "missed", "shots",
	"towers", "lighthouse_hp", "ticks"]
## RUN keys LT-23 §4 appends to every line, upgrades on or off.
const LT23_KEYS := ["min_sanity", "final_cap", "cap_per_wave", "madness_tick", "reserve_peak",
	"free_reserve", "hp_lost_per_wave", "towers_final"]
## RUN keys LT-27 §5 appends to every line, upgrades on or off.
const LT27_KEYS := ["relics_sold", "drops", "star_stones", "wage"]
## RUN keys LT-30 §3.4 appends to every line, upgrades on or off.
const LT30_KEYS := ["lighthouse_level", "flares", "lifts", "oil_bought", "oil_gold", "lit_shots",
	"lit_tower_ticks", "shadow_tower_ticks", "shadowed_mundane_builds",  # LT-70 §6 appended
	"crew_hired", "crew_gold", "posts", "post_shots",  # LT-32 §5 appended
	"madness_entries", "madness_exits",  # LT-121 §4 appended
	"dams_built", "flood_cells"]  # LT-247 §3 appended
## RUN keys LT-139 appends to every line: the generic event tallies.
const LT139_KEYS := ["events", "event_deltas", "event_flags"]

var _bot_script: GDScript
var _bots: Array[Object] = []
var _one_cfg: GameConfig


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


## LT-147: the bot's _beam_lit on a driver over `sim`, for the record of live tower `t`.
func _beam_lit(bot: Object, sim: Simulation, t: SimTower) -> bool:
	var d := SimDriver.for_sim(sim)
	return bot.call("_beam_lit", d, d.snapshot().tower(t.id))


## LT-198: res://data on the one-front lab map (one_front_in, route-less waves), loaded once
## per suite. For tests whose subject is the one-front build order: on the shipped two-front
## map build_first counts per front (LT-205) and the RUN line adds the front keys.
func _one() -> GameConfig:
	if _one_cfg == null:
		var r := load_edited(func(dir: String) -> void: one_front_in(dir))
		assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
		assert_bool(r.config.map.two_front).is_false()
		_one_cfg = r.config
	return _one_cfg


## A bot harness instance whose constructor does nothing; `_cfg` is `cfg` (default the real
## config).
func _bot(upgrades := true, lighthouse := true, flare := true, cfg: GameConfig = null) -> Object:
	if _bot_script == null:
		var src := FileAccess.get_file_as_string(BOT_PATH)
		assert_bool(src.contains("func _init() -> void:")).is_true()
		_bot_script = GDScript.new()
		_bot_script.source_code = src.replace("func _init() -> void:", "func _unused_init() -> void:")
		assert_int(_bot_script.reload()).is_equal(OK)
	var b: Object = _bot_script.new()
	_bots.append(b)
	b.set("_cfg", cfg if cfg != null else real_config())
	b.set("_upgrades", upgrades)
	b.set("_lighthouse", lighthouse)
	b.set("_flare", flare)
	return b


## The policy object under test, configured the way the harness's _policy() does.
func _strat(upgrades := true, lighthouse := true, flare := true, cfg: GameConfig = null) -> Strategies:
	var st := Strategies.new()
	st.cfg = cfg if cfg != null else real_config()
	st.upgrades = upgrades
	st.lighthouse = lighthouse
	st.flare = flare
	return st


## The strategy names in play order (LT-101: the table's, the list balance.py reads).
func _strategy_names() -> Array:
	var names: Array = []
	names.assign(Table.default().names)
	return names


## LT-30: money the bot spends by day topping the lamp oil up from oil.start to
## one flare's cost_oil (LT-57 §5), once it has build_first towers, before any upgrade.
func _oil_topup() -> int:
	var target: int = real_config().economy.flare.cost_oil
	var oil := real_config().economy.oil
	return maxi(0, target - oil.start) * oil.price


## A fresh open-profile config (OpenData, LT-256) the test may edit (real_config() is shared
## by the suite).
func _fresh() -> GameConfig:
	var r := OpenData.config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


## Real-config (or `cfg`) sim with a WaveDirector, stepped into the first build phase.
func _sim(gold := 0, cfg: GameConfig = null) -> Simulation:
	if cfg == null:
		cfg = real_config()
	var sim := Simulation.new(cfg, 1000)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	sim.state.gold = gold
	sim.drain_events()
	return sim


## Free buildable cells in the grid's own order (LT-184: grid.cells(), not an offset
## x/y loop, which walks a skewed set on hex).
func _cells(sim: Simulation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var m := sim.state.map
	for c in m.grid.cells():
		if m.is_buildable(c) and not sim.state.tower_at.has(c):
			out.append(c)
	return out


## Builds `def_id` on the first free buildable cell and raises it to `level` (0-based;
## 2 needs `branch`), paying from a temporary gold top-up.
func _place(sim: Simulation, def_id: String, level := 0, branch := "") -> SimTower:
	var gold := sim.state.gold
	sim.state.gold = 100000
	var cell := _cells(sim)[0]
	assert_int(sim.build_tower(def_id, cell)).is_equal(R.OK)
	var t := sim.tower_by_id(sim.state.tower_at[cell])
	if level >= 1:
		assert_int(sim.upgrade_tower(t.id)).is_equal(R.OK)
	if level >= 2:
		assert_int(sim.upgrade_tower(t.id, branch)).is_equal(R.OK)
	sim.state.gold = gold
	sim.drain_events()
	return t


func _set_sanity(sim: Simulation, v: float) -> void:
	sim.state.sanity = v
	sim.state.sanity_state = sim.sanity_state_for(v)
	sim.drain_events()


func _next(sim: Simulation, strat: String) -> Array:
	return _strat().next_upgrade(SimDriver.for_sim(sim), strat)


# --- _next_upgrade: L3 picks ---------------------------------------------------------------

## LT-29: the Marksman is wired (not pending), so the occult bot buys it too, cheapest first.
func test_occult_buys_the_marksman_and_the_pure_branches_cheapest_first() -> void:
	var sim := _sim()
	var rifle := _place(sim, RIFLE, 1)
	var sign := _place(sim, SIGN, 1)
	var necro := _place(sim, NECRO, 1)
	var cfg := real_config()
	assert_bool(cfg.towers[RIFLE].branches["a"].has_pending()).is_false()
	assert_int(cfg.towers[RIFLE].branches["a"].upgrade_cost) \
		.is_less(cfg.towers[SIGN].branches["a"].upgrade_cost)
	assert_int(cfg.towers[SIGN].branches["a"].upgrade_cost) \
		.is_less(cfg.towers[NECRO].branches["a"].upgrade_cost)
	assert_array(_next(sim, "occult")).is_equal([rifle.id, "a"])
	sim.state.towers.erase(rifle)
	assert_array(_next(sim, "occult")).is_equal([sign.id, "a"])
	sim.state.towers.erase(sign)
	assert_array(_next(sim, "occult")).is_equal([necro.id, "a"])
	sim.state.towers.erase(necro)
	assert_array(_next(sim, "occult")).is_empty()


## LT-29: the Corrupted Seal is wired, so the madness bot buys it (cheaper than the Rite).
func test_madness_buys_the_corrupted_seal_then_the_corrupted_rite() -> void:
	var sim := _sim()
	var sign := _place(sim, SIGN, 1)
	var necro := _place(sim, NECRO, 1)
	assert_bool(real_config().towers[SIGN].branches["b"].has_pending()).is_false()
	assert_int(real_config().towers[SIGN].branches["b"].upgrade_cost) \
		.is_less(real_config().towers[NECRO].branches["b"].upgrade_cost)
	assert_array(_next(sim, "madness")).is_equal([sign.id, "b"])
	sim.state.towers.erase(sign)
	assert_array(_next(sim, "madness")).is_equal([necro.id, "b"])


## LT-29: both mundane picks (Marksman, Barbed) are wired, so the bot takes them to L3.
func test_mundane_buys_the_marksman_then_barbed() -> void:
	var sim := _sim()
	var rifle := _place(sim, RIFLE, 1)
	var harp := _place(sim, HARP, 1)
	assert_int(real_config().towers[RIFLE].branches["a"].upgrade_cost) \
		.is_less(real_config().towers[HARP].branches["a"].upgrade_cost)
	assert_array(_next(sim, "mundane")).is_equal([rifle.id, "a"])
	sim.state.towers.erase(rifle)
	assert_array(_next(sim, "mundane")).is_equal([harp.id, "a"])


## LT-47 (LT-46 §5): the "demolition" strategy builds the Dynamite crew in the mundane
## order's third slot and takes Demolition man (a) at L3.
func test_demolition_builds_the_dynamite_crew_and_buys_branch_a() -> void:
	var b := _strat()
	assert_array(_strategy_names()).contains(["demolition"])
	var sim := _sim()
	var order: Array = []
	for i in 6:
		order.append(b.order("demolition", i, SimDriver.for_sim(sim), {}))
	assert_array(order).is_equal([RIFLE, RIFLE, "dynamite_crew", RIFLE, RIFLE, "dynamite_crew"])
	var dyn := _place(sim, "dynamite_crew", 1)
	assert_array(_next(sim, "demolition")).is_equal([dyn.id, "a"])


## LT-51 (LT-46 §5): the "gate" strategy builds the Silver Key Gate in the mundane order's
## third slot and takes Gate of Slumber (a) at L3.
func test_gate_builds_the_silver_key_and_buys_branch_a() -> void:
	var b := _strat()
	assert_array(_strategy_names()).contains(["gate"])
	var sim := _sim()
	var order: Array = []
	for i in 6:
		order.append(b.order("gate", i, SimDriver.for_sim(sim), {}))
	assert_array(order).is_equal([RIFLE, RIFLE, "silver_key", RIFLE, RIFLE, "silver_key"])
	var gate := _place(sim, "silver_key", 1)
	assert_array(_next(sim, "gate")).is_equal([gate.id, "a"])


## LT-52 (LT-46 §5): the "circle" strategy builds the Summoning Circle in the mundane order's
## third slot and takes Bound ghouls (a) at L3.
func test_circle_builds_the_summoning_circle_and_buys_branch_a() -> void:
	var b := _strat()
	assert_array(_strategy_names()).contains(["circle"])
	var sim := _sim()
	var order: Array = []
	for i in 6:
		order.append(b.order("circle", i, SimDriver.for_sim(sim), {}))
	assert_array(order).is_equal([RIFLE, RIFLE, "summoning_circle", RIFLE, RIFLE,
		"summoning_circle"])
	var circle := _place(sim, "summoning_circle", 1)
	assert_array(_next(sim, "circle")).is_equal([circle.id, "a"])


## LT-29 §4.3: `--branch=<tower>:<a|b>` wins over the row's branches for that tower (in every
## strategy, even one without a pick for it); other towers keep the strategy's pick.
func test_branch_override_wins_over_branch_pick() -> void:
	var sim := _sim()
	var rifle := _place(sim, RIFLE, 1)
	var harp := _place(sim, HARP, 1)
	var b := _strat()
	b.set("branch_override", {RIFLE: "b"})
	assert_array(b.next_upgrade(SimDriver.for_sim(sim), "mundane")).is_equal([rifle.id, "b"])
	sim.state.towers.erase(rifle)
	assert_array(b.next_upgrade(SimDriver.for_sim(sim), "mundane")).is_equal([harp.id, "a"])
	b.set("branch_override", {HARP: "b"})
	assert_array(b.next_upgrade(SimDriver.for_sim(sim), "mundane")).is_equal([harp.id, "b"])
	# madness has no harpooner pick: the override alone makes it buyable.
	assert_array(b.next_upgrade(SimDriver.for_sim(sim), "madness")).is_equal([harp.id, "b"])
	# The strategy table itself is untouched.
	var picks: Dictionary = Table.default().row("mundane").branches
	assert_str(picks[HARP]).is_equal("a")


func test_a_tower_missing_from_branch_pick_stays_at_l2() -> void:
	var sim := _sim()
	_place(sim, RIFLE, 1)  # madness has no rifleman pick
	_place(sim, HARP, 1)
	assert_array(_next(sim, "madness")).is_empty()


func test_l3_towers_offer_nothing() -> void:
	var sim := _sim()
	_place(sim, NECRO, 2, "a")
	_place(sim, SIGN, 2, "a")
	assert_array(_next(sim, "occult")).is_empty()


# --- _next_upgrade: cheapest first, ties, guard ------------------------------------------

func test_cheapest_upgrade_first_over_all_towers() -> void:
	var sim := _sim()
	var cfg := real_config()
	var necro := _place(sim, NECRO, 1)
	var harp := _place(sim, HARP)
	var rifle := _place(sim, RIFLE)
	assert_int(cfg.towers[RIFLE].levels[1].upgrade_cost).is_less(cfg.towers[HARP].levels[1].upgrade_cost)
	assert_array(_next(sim, "mundane")).is_equal([rifle.id, ""])
	sim.state.towers.erase(rifle)
	assert_array(_next(sim, "mundane")).is_equal([harp.id, ""])
	sim.state.towers.erase(harp)
	assert_array(_next(sim, "occult")).is_equal([necro.id, "a"])


func test_equal_costs_go_to_the_lower_tower_id_whatever_the_list_order() -> void:
	var sim := _sim()
	var first := _place(sim, RIFLE)
	var second := _place(sim, RIFLE)
	assert_int(first.id).is_less(second.id)
	assert_array(_next(sim, "mundane")).is_equal([first.id, ""])
	sim.state.towers.reverse()
	assert_array(_next(sim, "mundane")).is_equal([first.id, ""])


## LT-23 pin 20: the occult cap guard skips an upgrade whose reserve delta would leave the
## cap below the row's cap_floor (30), exactly 30 passes; other candidates are still bought.
func test_occult_cap_guard_skips_an_upgrade_leaving_the_cap_below_30() -> void:
	var cfg := _fresh()
	var floors := {}
	for n in Table.default().names:
		if Table.default().row(n).cap_floor != null:
			floors[n] = Table.default().row(n).cap_floor
	assert_dict(floors).is_equal({"occult": 30.0, "mixed": 60.0})
	var top := cfg.sanity.max_sanity
	var sim := _sim(0, cfg)
	var sign := _place(sim, SIGN)
	var rifle := _place(sim, RIFLE, 2, "a")  # L3 (LT-29: no pending branch left): nothing to buy
	cfg.towers[SIGN].levels[1].sanity_reserve = top - 30.0  # leaves exactly 30: allowed
	assert_array(_next(sim, "occult")).is_equal([sign.id, ""])
	cfg.towers[SIGN].levels[1].sanity_reserve = top - 29.5  # leaves 29.5: skipped
	assert_array(_next(sim, "occult")).is_empty()
	# The guard skips only that upgrade: another candidate is still bought.
	var necro := _place(sim, NECRO)
	assert_array(_next(sim, "occult")).is_equal([necro.id, ""])
	assert_int(rifle.level).is_equal(2)


func test_madness_has_no_cap_guard() -> void:
	var cfg := _fresh()
	var sim := _sim(0, cfg)
	var sign := _place(sim, SIGN)
	cfg.towers[SIGN].levels[1].sanity_reserve = cfg.sanity.max_sanity  # cap to 0
	assert_array(_next(sim, "madness")).is_equal([sign.id, ""])


# --- _act: wide then deep, waves, --upgrades=0 --------------------------------------------

## Gold for the first `n` items of the mundane build order (rifle, rifle, harp, ...).
func _mundane_builds(n: int) -> int:
	var total := 0
	for i in n:
		total += real_config().towers[HARP if i % 3 == 2 else RIFLE].cost
	return total


func _levels(sim: Simulation) -> Array:
	var out := []
	for t in sim.state.towers:
		out.append(t.level)
	return out


func test_no_upgrade_before_five_towers() -> void:
	var first := Table.default().build_first
	assert_int(first).is_equal(5)
	# Gold for 4 builds + one rifleman L2: the bot builds 4 and saves for the 5th.
	var sim := _sim(_mundane_builds(4) + real_config().towers[RIFLE].levels[1].upgrade_cost)
	_strat().act(SimDriver.for_sim(sim), "mundane", 0, {})
	assert_array(_levels(sim)).is_equal([0, 0, 0, 0])


func test_after_five_towers_the_cheapest_upgrade_is_bought() -> void:
	var up := real_config().towers[RIFLE].levels[1].upgrade_cost
	var sim := _sim(_mundane_builds(5) + up + _oil_topup(), _one())
	var built := {}
	var idx: int = _strat(true, true, true, _one()).act(SimDriver.for_sim(sim), "mundane", 0, built)
	assert_int(idx).is_equal(5)
	assert_array(_levels(sim)).is_equal([1, 0, 0, 0, 0])
	assert_int(sim.state.gold).is_greater_equal(0)
	assert_bool(sim.state.command_log.any(
		func(c: Array) -> bool: return c[1] == "upgrade" and c[2] == sim.state.towers[0].id)) \
		.is_true()


func test_a_refused_upgrade_mid_wave_ends_the_round_without_building() -> void:
	var sim := _sim()
	for i in 5:
		_place(sim, RIFLE)
	assert_int(sim.call_wave()).is_equal(R.OK)
	sim.step()
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)
	sim.state.gold = 10000
	sim.drain_events()
	var log_size := sim.state.command_log.size()
	_strat().act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_int(sim.state.towers.size()).is_equal(5)
	assert_array(_levels(sim)).is_equal([0, 0, 0, 0, 0])
	assert_int(sim.state.gold).is_equal(10000)
	assert_int(sim.state.command_log.size()).is_equal(log_size)


func test_upgrades_off_keeps_building_and_never_upgrades() -> void:
	var sim := _sim(_mundane_builds(7), _one())
	sim.state.gold += _oil_topup()
	_strat(false, true, true, _one()).act(SimDriver.for_sim(sim), "mundane", 0, {})
	assert_array(_levels(sim)).is_equal([0, 0, 0, 0, 0, 0, 0])


func test_run_lines_carry_upgrade_keys_only_with_upgrades_on() -> void:
	# LT-30: --upgrades=0 --lighthouse=0 --flare=0 still prints the LT-30 keys, all zero.
	# LT-198: on the one-front map (the front keys are lab_two_front's subject).
	var off: Dictionary = _bot(false, false, false, _one()).call("_play", "mundane", 1000)
	assert_array(off.keys()).is_equal(BASELINE_KEYS + LT23_KEYS + LT27_KEYS + LT30_KEYS
		+ LT139_KEYS)
	assert_array([off["lighthouse_level"], off["flares"], off["oil_bought"], off["oil_gold"]]) \
		.is_equal([0, 0, 0, 0])
	var on: Dictionary = _bot(true, true, true, _one()).call("_play", "mundane", 1000)
	assert_array(on.keys()).is_equal(BASELINE_KEYS + LT23_KEYS + LT27_KEYS + LT30_KEYS
		+ LT139_KEYS + ["upgrades", "upgrade_gold"])
	var oil := real_config().economy.oil
	assert_int(on["oil_gold"]).is_equal(on["oil_bought"] * oil.price)
	assert_int(on["flares"] * real_config().economy.flare.cost_oil) \
		.is_less_equal(oil.start + on["oil_bought"])
	assert_int(on["lit_shots"]).is_between(0, on["shots"])
	assert_int(on["lighthouse_level"]).is_between(0, real_config().economy.beam.levels.size() - 1)
	# LT-29: L2s and the mundane L3 picks (branch "a" for both), never another branch.
	assert_dict(on["upgrades"]).is_not_empty()
	var allowed := [RIFLE + "_L2", HARP + "_L2", RIFLE + "_a", HARP + "_a"]
	for k: String in on["upgrades"]:
		assert_bool(k in allowed).override_failure_message(k).is_true()
	assert_int(on["upgrade_gold"]).is_greater_equal(0)
	# Same strategy and seed twice: the same RUN line.
	var again: Dictionary = _bot(true, true, true, _one()).call("_play", "mundane", 1000)
	assert_str(JSON.stringify(again)).is_equal(JSON.stringify(on))


# --- LT-23 pin 20: cap guard, true occult, mixed, RUN metrics -------------------------------

func _cap_allows(strat: String, sim: Simulation, delta: float) -> bool:
	return _strat().cap_allows(SimDriver.for_sim(sim), strat, delta)


func test_cap_allows_at_and_above_the_strategy_floor_only() -> void:
	var cfg := _fresh()
	var sim := _sim(0, cfg)
	var cap := sim.state.sanity_cap
	assert_bool(_cap_allows("occult", sim, cap - 30.0)).is_true()
	assert_bool(_cap_allows("occult", sim, cap - 29.5)).is_false()
	assert_bool(_cap_allows("mixed", sim, cap - 60.0)).is_true()
	assert_bool(_cap_allows("mixed", sim, cap - 59.5)).is_false()
	for strat: String in ["mundane", "madness"]:
		assert_bool(_cap_allows(strat, sim, cap)).override_failure_message(strat).is_true()
	# A delta <= 0 (a lower reserve) always passes.
	assert_bool(_cap_allows("mixed", sim, 0.0)).is_true()
	assert_bool(_cap_allows("mixed", sim, -5.0)).is_true()


## A bot whose `_cfg` is `cfg` (edited reserves).
func _bot_on(cfg: GameConfig) -> Strategies:
	var b := _strat(true, true, true, cfg)
	return b


func test_occult_order_falls_back_to_riflemen_below_three_then_saves() -> void:
	var cfg := _fresh()
	var sim := _sim(0, cfg)
	var b := _bot_on(cfg)
	assert_int(Table.default().row("occult").fallback_max).is_equal(3)
	assert_str(b.order("occult", 0, SimDriver.for_sim(sim), {})).is_equal(RIFLE)
	# Item 1 is an Elder Sign: allowed while the cap stays >= 30.
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap - 30.0
	assert_str(b.order("occult", 1, SimDriver.for_sim(sim), {RIFLE: 1})).is_equal(SIGN)
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap - 29.5
	assert_str(b.order("occult", 1, SimDriver.for_sim(sim), {RIFLE: 1})).is_equal(RIFLE)
	assert_str(b.order("occult", 1, SimDriver.for_sim(sim), {RIFLE: 2})).is_equal(RIFLE)
	assert_str(b.order("occult", 1, SimDriver.for_sim(sim), {RIFLE: 3})).is_equal("")


func test_blocked_occult_bot_out_of_riflemen_upgrades_below_build_first() -> void:
	var cfg := _fresh()
	var sim := _sim(0, cfg)
	var necro := _place(sim, NECRO)
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap  # blocks every Sign
	var up := cfg.towers[NECRO].levels[1].upgrade_cost
	sim.state.gold = up  # LT-57: below build_first towers no oil top-up
	var log_size := sim.state.command_log.size()
	var idx: int = _bot_on(cfg).act(SimDriver.for_sim(sim), "occult", 1, {RIFLE: 3})
	assert_int(idx).is_equal(1)
	assert_int(sim.state.towers.size()).is_equal(1)
	assert_int(necro.level).is_equal(1)
	# One upgrade (all the gold), then the round's call_wave (its bonus is the only gold);
	# LT-57: no oil top-up below build_first towers.
	var cmds := sim.state.command_log.slice(log_size).map(func(c: Array) -> String: return c[1])
	assert_array(cmds).is_equal(["upgrade", "call_wave"])


func test_blocked_occult_bot_with_nothing_to_upgrade_saves_its_gold() -> void:
	var cfg := _fresh()
	var sim := _sim(10000, cfg)
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap
	var log_size := sim.state.command_log.size()
	var idx: int = _bot_on(cfg).act(SimDriver.for_sim(sim), "occult", 1, {RIFLE: 3})
	assert_int(idx).is_equal(1)
	assert_int(sim.state.towers.size()).is_equal(0)
	# Only the call_wave of the round: no build, no upgrade, no oil (LT-57: below build_first).
	var cmds := sim.state.command_log.slice(log_size).map(func(c: Array) -> String: return c[1])
	assert_array(cmds).is_equal(["call_wave"])


func test_mixed_skips_a_blocked_occult_item_and_builds_the_next() -> void:
	var cfg := _fresh()
	var order: Array = Table.default().row("mixed").cycle
	assert_str(order[2]).is_equal(SIGN)
	assert_str(order[3]).is_equal(RIFLE)
	var sim := _sim(cfg.towers[RIFLE].cost, cfg)
	# Cap 100 - 41 = 59: under the mixed floor 60 (the occult floor 30 would allow it).
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap - 59.0
	var built := {}
	var idx: int = _bot_on(cfg).act(SimDriver.for_sim(sim), "mixed", 2, built)
	assert_int(idx).is_equal(4)
	assert_int(sim.state.towers.size()).is_equal(1)
	assert_str(sim.state.towers[0].def.id).is_equal(RIFLE)
	assert_dict(built).is_equal({RIFLE: 1})
	# Not blocked: the Sign is built.
	cfg.towers[SIGN].levels[0].sanity_reserve = sim.state.sanity_cap - 60.0
	sim = _sim(cfg.towers[SIGN].cost, cfg)
	idx = _bot_on(cfg).act(SimDriver.for_sim(sim), "mixed", 2, {})
	assert_int(idx).is_equal(3)
	assert_str(sim.state.towers[0].def.id).is_equal(SIGN)


## RUN metrics hold together: no sells, so the cap only falls and the final cap is max minus
## the peak reserve; free_reserve (reserve not taken from current sanity) lies in 0..peak and
## is below the peak, since the first occult build happens at full sanity.
func test_occult_run_line_metrics_are_consistent() -> void:
	var cfg := real_config()
	var run_line: Dictionary = _bot(true).call("_play", "occult", 1000)
	var top := cfg.sanity.max_sanity
	var peak: float = run_line["reserve_peak"]
	assert_float(peak).is_greater(0.0)
	assert_float(run_line["final_cap"]).is_equal_approx(maxf(0.0, top - peak), 0.1)
	var free: float = run_line["free_reserve"]
	assert_float(free).is_greater_equal(0.0)
	assert_float(free).is_less(peak)
	var caps: Array = run_line["cap_per_wave"]
	assert_int(caps.size()).is_equal(run_line["waves_survived"])
	for i in range(1, caps.size()):
		assert_float(caps[i]).is_less_equal(caps[i - 1])
	assert_float(run_line["min_sanity"]).is_less_equal(run_line["final_sanity"])
	assert_bool(run_line["madness_tick"] >= 0).is_equal(run_line["seconds"]["madness"] > 0.0)
	var lost := 0
	for h: int in run_line["hp_lost_per_wave"]:
		lost += h
	assert_int(lost).is_equal(cfg.economy.lighthouse_hp - run_line["lighthouse_hp"])
	var standing := 0
	for k: String in run_line["towers_final"]:
		standing += run_line["towers_final"][k]
	var built := 0
	for k: String in run_line["towers"]:
		built += run_line["towers"][k]
	assert_int(standing).is_equal(built)  # no sells
	# The occult bot keeps the cap at or above its floor.
	assert_float(run_line["final_cap"]).is_greater_equal(30.0)
	assert_int(run_line["towers"].get(RIFLE, 0)).is_less_equal(3)


## LT-121 §4: madness_entries / madness_exits count the SANITY_STATE_CHANGED events into and
## out of MADNESS, checked against an independent count of the events the run emits. The sink
## sends the run to sanity 0 at its 10th tick and to 30 (above exit_sanity 20, "recover") at
## its 20th, so the run has an entry and an exit whatever the strategy does.
func test_run_line_counts_madness_entries_and_exits_from_state_changes() -> void:
	var cfg := _fresh()
	cfg.sanity.madness.exit_rule = "recover"
	cfg.sanity.madness.exit_sanity = 20.0
	var bot := _bot(true)
	bot.set("_cfg", cfg)
	var seen := [0, 0, 0]  # entries, exits, sink calls
	bot.set("_event_sink", func(drv: SimDriver, evs: Array[SimEvent]) -> void:
		var sim := drv.simulation_for_tests()
		seen[2] += 1
		if seen[2] == 10:
			sim.debug_set_sanity(0.0)
		elif seen[2] == 20:
			sim.debug_set_sanity(30.0)
		for ev in evs:
			if ev.type != SimEvent.Type.SANITY_STATE_CHANGED:
				continue
			if ev.data["new"] == SimEnums.SanityState.MADNESS:
				seen[0] += 1
			elif ev.data["old"] == SimEnums.SanityState.MADNESS:
				seen[1] += 1)
	var run_line: Dictionary = bot.call("_play", "mundane", 1000)
	assert_int(run_line["madness_entries"]).is_equal(seen[0])
	assert_int(run_line["madness_exits"]).is_equal(seen[1])
	assert_int(run_line["madness_entries"]).is_greater_equal(1)
	assert_int(run_line["madness_exits"]).is_greater_equal(1)


## LT-31 decision 12: bots never switch target priority, so their towers keep "first" and
## their runs are those of before LT-31.
func test_bots_never_set_target_priority() -> void:
	var src := FileAccess.get_file_as_string(BOT_PATH)
	assert_bool(src.contains("set_target_priority")).is_false()
	var sim := _sim(_mundane_builds(7) + 1000)
	_strat().act(SimDriver.for_sim(sim), "mundane", 0, {})
	assert_int(sim.state.towers.size()).is_greater(0)
	for t in sim.state.towers:
		assert_str(t.target_priority).is_equal(SimTower.DEFAULT_TARGET_PRIORITY)
	assert_bool(sim.state.command_log.any(
		func(c: Array) -> bool: return c[1] == "set_target_priority")).is_false()


# --- LT-30: the lighthouse, lamp oil and the flare -----------------------------------------

## LT-57 S2 decision: towers first, then the oil reserve. The top-up runs right after the
## build_first-th tower, before any upgrade.
func test_day_tops_the_oil_up_after_the_first_towers() -> void:
	var target: int = real_config().economy.flare.cost_oil  # LT-57: one flare's oil
	assert_int(target).is_equal(12)  # LT-71: 8 -> 12
	var first := Table.default().build_first
	var one := _one()  # LT-198: build_first towers in all, not per front
	var sim := _sim(1000, one)
	var start := sim.state.oil
	_strat(true, true, true, one).act(SimDriver.for_sim(sim), "mundane", 0, {})
	assert_int(sim.state.oil).is_equal(target)
	var names: Array = sim.state.command_log.map(func(c: Array) -> String: return c[1])
	var n := target - start
	var want := []
	for i in first:
		want.append("build")
	for i in n:
		want.append("buy_oil")
	assert_int(n).is_greater(0)
	assert_array(names.slice(0, first + n)).is_equal(want)
	# Too poor for the whole top-up: buys what it can, then stops.
	var poor := _sim(0, one)
	for i in first:
		_place(poor, RIFLE)
	poor.state.gold = real_config().economy.oil.price + 5
	_strat(true, true, true, one).act(SimDriver.for_sim(poor), "mundane", first, {})
	assert_int(poor.state.oil).is_equal(start + 1)
	# Below build_first towers: no oil.
	var few := _sim(real_config().towers[RIFLE].cost, one)
	_strat(true, true, true, one).act(SimDriver.for_sim(few), "mundane", 0, {})
	assert_int(few.state.oil).is_equal(start)


## LT-57 (orchestrator rule): no oil while the board has fewer than build_first towers, even
## with money left over after the builds; with them the bot tops up to one flare's oil and
## keeps that reserve (buys nothing when it already holds it).
func test_no_oil_below_five_towers_and_one_flare_reserve_after() -> void:
	var first := Table.default().build_first
	var cost: int = real_config().economy.flare.cost_oil
	var price: int = real_config().economy.oil.price
	var rifle: int = real_config().towers[RIFLE].cost
	assert_int(rifle - 1).is_greater_equal(price)  # the leftover could buy oil
	# One rifle affordable, oil money left over: builds it and saves the rest.
	var few := _sim(rifle + rifle - 1)
	_strat().act(SimDriver.for_sim(few), "mundane", 0, {})
	assert_int(few.state.towers.size()).is_equal(1)
	assert_int(few.state.oil).is_equal(0)
	assert_int(few.state.gold).is_equal(rifle - 1)
	# first - 1 towers, not enough for the next one: still no oil.
	var four := _sim(0)
	for i in first - 1:
		_place(four, RIFLE)
	four.state.gold = rifle - 1
	_strat().act(SimDriver.for_sim(four), "mundane", first - 1, {})
	assert_int(four.state.oil).is_equal(0)
	# build_first towers and the reserve held: no buy_oil.
	var full := _sim(0)
	for i in first:
		_place(full, RIFLE)
	full.state.oil = cost
	full.state.gold = 1000
	var n := full.state.command_log.size()
	_strat().act(SimDriver.for_sim(full), "mundane", first, {})
	assert_int(full.state.oil).is_equal(cost)
	for c: Array in full.state.command_log.slice(n):
		assert_str(c[1]).is_not_equal("buy_oil")
	# Part of the reserve held: buys only the difference.
	var part := _sim(0)
	for i in first:
		_place(part, RIFLE)
	part.state.oil = cost - 3
	part.state.gold = 1000
	_strat().act(SimDriver.for_sim(part), "mundane", first, {})
	assert_int(part.state.oil).is_equal(cost)


func test_flare_off_never_buys_oil_nor_fires() -> void:
	var day := _sim(1000)
	_strat(true, true, false).act(SimDriver.for_sim(day), "mundane", 0, {})
	assert_int(day.state.oil).is_equal(real_config().economy.oil.start)
	var night := _night_with_live(4)
	_strat(true, true, false).act(SimDriver.for_sim(night), "mundane", 5, {})
	assert_int(night.state.flare_cooldown_ticks).is_equal(0)
	for c: Array in day.state.command_log + night.state.command_log:
		assert_bool(c[1] in ["buy_oil", "fire_flare"]).override_failure_message(str(c)).is_false()


## A WAVE sim with exactly `live` live enemies on the map (LT-69: the bot counts them
## anywhere), none flagged lit, oil for a flare.
func _night_with_live(live: int) -> Simulation:
	var sim := _sim()
	assert_int(sim.call_wave()).is_equal(R.OK)
	for e in sim.state.enemies:
		e.lit = false
	for i in live:
		var e := sim.enemy_by_id(sim.spawn_enemy("cultist", false))
		e.lit = false
	assert_int(sim.state.enemies.filter(func(e: SimEnemy) -> bool: return e.is_live()).size()) \
		.is_equal(live)
	sim.state.oil = sim.config.economy.flare.cost_oil
	sim.drain_events()
	return sim


func test_night_fires_the_flare_at_four_live_enemies() -> void:
	var min_live: int = Table.default().flare_min_live
	assert_int(min_live).is_equal(4)
	var cost := real_config().economy.flare.cost_oil
	var sim := _night_with_live(min_live)
	_strat().act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_array(sim.state.command_log.back()).is_equal([sim.state.tick, "fire_flare"])
	assert_int(sim.state.oil).is_equal(0)
	var few := _night_with_live(min_live - 1)
	var log_size := few.state.command_log.size()
	_strat().act(SimDriver.for_sim(few), "mundane", 5, {})
	assert_int(few.state.command_log.size()).is_equal(log_size)
	assert_int(few.state.oil).is_equal(cost)


## Five L3 Marksmen: mundane has no tower upgrade left (LT-29: L2 riflemen now buy the
## Marksman, cheaper than a lighthouse level).
func _five_l3_rifles(gold: int, cfg: GameConfig = null) -> Simulation:
	var sim := _sim(gold, cfg)
	for i in 5:
		_place(sim, RIFLE, 2, "a")
	sim.state.oil = real_config().economy.flare.cost_oil  # no oil top-up in the way
	return sim


func test_bot_buys_lighthouse_levels_when_no_tower_upgrade_is_cheaper() -> void:
	var levels := real_config().economy.beam.levels
	var both := levels[1].upgrade_cost + levels[2].upgrade_cost
	var sim := _five_l3_rifles(both, _one())  # LT-198: five towers in all, not per front
	_strat(true, true, true, _one()).act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_int(sim.state.lighthouse_level).is_equal(2)
	var names: Array = sim.state.command_log.map(func(c: Array) -> String: return c[1])
	assert_int(names.count("upgrade_lighthouse")).is_equal(2)
	# --lighthouse=0 and --upgrades=0 never buy it.
	for flags: Array in [[true, false], [false, true]]:
		var off := _five_l3_rifles(both, _one())
		_strat(flags[0], flags[1], true, _one()).act(SimDriver.for_sim(off), "mundane", 5, {})
		assert_int(off.state.lighthouse_level).override_failure_message(str(flags)).is_equal(0)
		assert_bool(off.state.command_log.any(func(c: Array) -> bool:
			return c[1] == "upgrade_lighthouse")).is_false()


func test_lighthouse_waits_for_cheaper_tower_upgrades() -> void:
	var cfg := _fresh()
	var lh_cost: int = cfg.economy.beam.levels[1].upgrade_cost
	var sim := _sim(0, cfg)
	for i in 5:
		_place(sim, RIFLE)
	var b := _bot_on(cfg)
	cfg.towers[RIFLE].levels[1].upgrade_cost = lh_cost - 1
	assert_bool(b.lighthouse_next(SimDriver.for_sim(sim), "mundane")).is_false()
	cfg.towers[RIFLE].levels[1].upgrade_cost = lh_cost  # equal: the lighthouse first
	assert_bool(b.lighthouse_next(SimDriver.for_sim(sim), "mundane")).is_true()
	sim.state.lighthouse_level = cfg.economy.beam.levels.size() - 1
	assert_bool(b.lighthouse_next(SimDriver.for_sim(sim), "mundane")).is_false()  # at the top


## LT-48 (LT-46 §5): the "battery" strategy builds the Coast battery in the mundane order's
## third slot and takes AP shells (a) at L3.
func test_battery_builds_the_coast_battery_and_buys_branch_a() -> void:
	var b := _strat()
	assert_array(_strategy_names()).contains(["battery"])
	assert_dict(Table.default().row("battery").branches) \
		.contains_key_value("coast_battery", "a")
	var sim := _sim()
	var order: Array = []
	for i in 6:
		order.append(b.order("battery", i, SimDriver.for_sim(sim), {}))
	assert_array(order).is_equal([RIFLE, RIFLE, "coast_battery", RIFLE, RIFLE, "coast_battery"])
	var cb := _place(sim, "coast_battery", 1)
	assert_array(_next(sim, "battery")).is_equal([cb.id, "a"])


## Path cells of `cfg`'s map whose distance from `c` is within [lo, hi].
## LT-184 (LT-182 §1 spec): cells of each next-wave planned route with lo <= grid.distance
## <= hi, summed over the routes (a v2 map has no map.path).
func _window_score(sim: Simulation, c: Vector2i, lo: float, hi: float) -> int:
	var grid := sim.config.map.grid
	var n := 0
	for r: Dictionary in sim.planned_routes():
		for p: Vector2i in r["cells"]:
			if grid.within(grid.centre(c), hi, grid.centre(p)) \
					and not (lo > 0.0 and grid.strictly_within(grid.centre(c), lo, grid.centre(p))):
				n += 1
	return n


## LT-48: placement scores only path cells in the ring min_range <= d <= range. A wide dead
## zone (an edit) makes the ring's best cell differ from the full disc's best.
func test_best_cell_scores_only_path_cells_outside_the_dead_zone() -> void:
	var cfg := _fresh()
	var l1: TowerDef.Level = cfg.towers["coast_battery"].levels[0]
	l1.min_range = 5.0
	var b := _strat(true, true, true, cfg)
	var sim := _sim(0, cfg)
	var best_ring := 0
	var best_disc := 0
	var ring_tops: Array[Vector2i] = []
	for c: Vector2i in _cells(sim):
		var s := _window_score(sim, c, l1.min_range, l1.range_cells)
		best_disc = maxi(best_disc, _window_score(sim, c, 0.0, l1.range_cells))
		if s > best_ring:
			best_ring = s
			ring_tops = [c]
		elif s == best_ring:
			ring_tops.append(c)
	var got: Vector2i = Placement.best_cell(b.cfg, SimDriver.for_sim(sim), "coast_battery", b.score_cache)
	assert_array(ring_tops).contains([got])
	# Precondition: no ring-best cell is also a disc-best cell, so a scorer that ignores
	# the dead zone picks elsewhere.
	for c in ring_tops:
		assert_int(_window_score(sim, c, 0.0, l1.range_cells)).is_less(best_disc)


# --- LT-30 S10: a refused lighthouse buy falls through to the day's builds -----------------

## A sim that counts upgrade_lighthouse() calls (refused ones included). Past
## RETRY_GUARD calls it lifts the lighthouse to its top level, so _lighthouse_next turns
## false and a bot retrying a refused buy in one day ends instead of hanging the suite.
class CountingSim extends Simulation:
	const RETRY_GUARD := 20
	var lighthouse_calls := 0

	func _init(p_config: GameConfig, run_seed: int) -> void:
		super(p_config, run_seed)

	func upgrade_lighthouse() -> SimCommand.CommandResult:
		lighthouse_calls += 1
		if lighthouse_calls > RETRY_GUARD:
			state.lighthouse_level = config.economy.beam.levels.size() - 1
		return super()


## _five_l3_rifles on a CountingSim over `cfg` (default the real config): no tower upgrade
## left, so the lighthouse is next.
func _counting_five_l3(gold: int, cfg: GameConfig = null) -> CountingSim:
	if cfg == null:
		cfg = real_config()
	var sim := CountingSim.new(cfg, 1000)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	sim.state.gold = gold
	sim.drain_events()
	for i in 5:
		_place(sim, RIFLE, 2, "a")
	sim.state.oil = real_config().economy.flare.cost_oil  # no oil top-up in the way
	assert_bool(_strat(true, true, true, cfg).lighthouse_next(SimDriver.for_sim(sim), "mundane")) \
		.is_true()
	return sim


func test_a_refused_lighthouse_buy_falls_through_to_the_days_build() -> void:
	var lh_cost: int = real_config().economy.beam.levels[1].upgrade_cost
	var id: String = _strat().order("mundane", 5, null, {})
	var build_cost: int = real_config().towers[id].cost
	assert_int(build_cost).is_less(lh_cost)  # affords the build, not the lighthouse
	var sim := _counting_five_l3(build_cost)  # a retry loop ends at RETRY_GUARD, no hang
	var idx: int = _strat().act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_int(idx).is_equal(6)
	assert_int(sim.state.towers.size()).is_equal(6)
	assert_str(sim.state.towers[5].def.id).is_equal(id)
	assert_int(sim.state.lighthouse_level).is_equal(0)
	assert_int(sim.state.gold).is_equal(0)


func test_a_refused_lighthouse_buy_is_not_retried_the_same_day() -> void:
	var sim := _counting_five_l3(real_config().economy.beam.levels[1].upgrade_cost - 1, _one())
	_strat(true, true, true, _one()).act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_int(sim.lighthouse_calls).is_equal(1)
	assert_int(sim.state.lighthouse_level).is_equal(0)


func test_the_lighthouse_is_tried_again_the_next_day() -> void:
	var lh_cost: int = real_config().economy.beam.levels[1].upgrade_cost
	# LT-198: one-front map, so the five towers are build_first in all (not per front).
	var sim := _counting_five_l3(0, _one())  # day 1: refused, nothing affordable, the wave is called
	var b := _strat(true, true, true, _one())
	b.act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_int(sim.lighthouse_calls).is_equal(1)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)
	var steps := 0
	while sim.state.phase != SimEnums.Phase.BUILD and steps < 100000:
		sim.step()
		steps += 1
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.state.outcome).is_equal(SimEnums.Outcome.NONE)
	# Day 2: the same bot affords the level after its oil top-up (LT-71: 4 oil short of one
	# flare). LT-184: paid for explicitly; on the old map wave 1's relic sales covered it.
	var flare_oil := real_config().economy.flare.cost_oil
	sim.state.oil = flare_oil - 4
	sim.state.gold = lh_cost + 4 * real_config().economy.oil.price
	sim.drain_events()
	b.act(SimDriver.for_sim(sim), "mundane", 5, {})
	assert_int(sim.state.lighthouse_level).is_equal(1)
	# Day 2: level 1 bought, level 2 refused once (too poor), not retried.
	assert_int(sim.lighthouse_calls).is_equal(3)


## LT-50 (LT-46 §5): the "resonator" strategy builds the Resonator in the mundane order's
## third slot, takes Pure (a) at L3 and has no cap guard (lower sanity is what it feeds on).
func test_resonator_builds_the_resonator_and_buys_branch_a() -> void:
	var b := _strat()
	assert_array(_strategy_names()).contains(["resonator"])
	assert_dict(Table.default().row("resonator").branches).contains_key_value("resonator", "a")
	var sim := _sim()
	var order: Array = []
	for i in 6:
		order.append(b.order("resonator", i, SimDriver.for_sim(sim), {}))
	assert_array(order).is_equal([RIFLE, RIFLE, "resonator", RIFLE, RIFLE, "resonator"])
	var rs := _place(sim, "resonator", 1)
	assert_array(_next(sim, "resonator")).is_equal([rs.id, "a"])
	assert_bool(_cap_allows("resonator", sim, sim.state.sanity_cap)).is_true()


# --- LT-56: --strategies=a,b -----------------------------------------------------------------

## Members appended to the copy of the bot whose _init runs with `_test_args` as its command
## line: _play, quit and printerr are recorded instead of played / quitting / printed.
const MAIN_HARNESS := """

var _test_args := PackedStringArray()
var _test_played: Array = []
var _test_exit := -1
var _test_errors := ""


func _test_play(strat: String, run_seed: int) -> Dictionary:
	_test_played.append(strat)
	return {"strategy": strat, "seed": run_seed}


func _test_quit(code := 0) -> void:
	if _test_exit == -1:
		_test_exit = code


func _test_printerr(a: Variant = "", b: Variant = "", c: Variant = "", d: Variant = "",
		e: Variant = "", f: Variant = "") -> void:
	_test_errors += str(a, b, c, d, e, f) + "\\n"
"""

var _main_script: GDScript


## Runs the bot's _init on `args` (a copy of its source: _init renamed to _test_main, the
## command line, _play, quit and printerr redirected to MAIN_HARNESS). Returns the instance.
func _run_main(args: Array) -> Object:
	if _main_script == null:
		var src := FileAccess.get_file_as_string(BOT_PATH)
		for s in ["func _init() -> void:", "OS.get_cmdline_user_args()",
				"var r := _play(strat, 1000 + s)", "quit(", "printerr("]:
			assert_bool(src.contains(s)).override_failure_message(s).is_true()
		src = src.replace("func _init() -> void:", "func _test_main() -> void:") \
			.replace("OS.get_cmdline_user_args()", "_test_args") \
			.replace("var r := _play(strat, 1000 + s)", "var r := _test_play(strat, 1000 + s)") \
			.replace("quit(", "_test_quit(").replace("printerr(", "_test_printerr(")
		_main_script = GDScript.new()
		_main_script.source_code = src + MAIN_HARNESS
		assert_int(_main_script.reload()).is_equal(OK)
	var b: Object = _main_script.new()
	_bots.append(b)
	b.set("_test_args", PackedStringArray(args))
	b.call("_test_main")
	return b


func test_strategies_flag_plays_only_those_strategies_in_strategies_order() -> void:
	var b := _run_main(["--seeds=2", "--strategies=occult,mundane"])
	assert_int(b.get("_test_exit")).is_equal(0)
	assert_array(b.get("_test_played")).is_equal(["mundane", "mundane", "occult", "occult"])
	b = _run_main(["--strategies=battery", "--seeds=1"])
	assert_int(b.get("_test_exit")).is_equal(0)
	assert_array(b.get("_test_played")).is_equal(["battery"])


func test_without_strategies_flag_every_strategy_is_played() -> void:
	var b := _run_main(["--seeds=1"])
	var strategies := _strategy_names()
	assert_int(b.get("_test_exit")).is_equal(0)
	assert_array(strategies).contains(["mundane", "occult", "battery"])
	assert_array(b.get("_test_played")).is_equal(strategies)


func test_unknown_strategy_name_quits_1_before_any_run() -> void:
	var b := _run_main(["--seeds=1", "--strategies=mundane,nosuch"])
	assert_int(b.get("_test_exit")).is_equal(1)
	assert_array(b.get("_test_played")).is_empty()
	assert_str(b.get("_test_errors")).contains("unknown strategy in --strategies")
	assert_str(b.get("_test_errors")).contains("nosuch")


func test_unknown_strategy_name_exits_1_as_a_process() -> void:
	# The real script, command line and exit code: it quits in argument parsing, no game runs.
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "-s", BOT_PATH, "--", "--seeds=1",
		"--strategies=nosuch"], out, true)
	var text := "\n".join(PackedStringArray(out))
	assert_int(code).override_failure_message("exit %d:\n%s" % [code, text]).is_equal(1)
	assert_str(text).contains("unknown strategy in --strategies")
	assert_bool(text.contains("RUN ")).override_failure_message(text).is_false()


# --- LT-70 §6: the `light` strategy and the cast term in placement ----------------------------

const SL := "searchlight"


## Builds `def_id` at `cell` (gold topped up) and returns the tower.
func _build_at(sim: Simulation, def_id: String, cell: Vector2i) -> SimTower:
	var gold := sim.state.gold
	sim.state.gold = 100000
	assert_int(sim.build_tower(def_id, cell)).is_equal(R.OK)
	sim.state.gold = gold
	sim.drain_events()
	return sim.tower_by_id(sim.state.tower_at[cell])


## Centre distance on the shipped map's grid (LT-184: what Placement uses, not Euclid on
## coordinates, which is wrong on hex).
func _dist(a: Vector2i, b: Vector2i) -> float:
	return real_config().map.grid.distance(a, b)


## Whether an L1 `caster_id` (searchlight / elder sign) at `at` covers `cell`'s centre: the
## sim's own rule (LightRules.covers), so a cell at the radius's float edge (hex centres;
## LT-184) is judged as cast_term judges it.
func _covers(caster_id: String, at: Vector2i, cell: Vector2i) -> bool:
	var cfg := real_config()
	var g := cfg.map.grid
	return LightRules.covers(g, at, cfg.towers[caster_id].levels[0].range_cells, g.centre(cell))


## Two free buildable cells one cell apart (inside every tower's range).
func _pair(sim: Simulation) -> Array[Vector2i]:
	for c in _cells(sim):
		if sim.state.map.is_buildable(c + Vector2i(1, 0)) \
				and not sim.state.tower_at.has(c + Vector2i(1, 0)):
			return [c, c + Vector2i(1, 0)]
	fail("no two adjacent buildable cells")
	return [Vector2i.ZERO, Vector2i.ZERO]


## A copy of the config with every casts_light / casts_shadow flag cleared.
func _no_casts() -> GameConfig:
	var cfg := _fresh()
	for def: TowerDef in cfg.towers.values():
		var all: Array = [] as Array
		all.append_array(def.levels)
		all.append_array(def.branches.values())
		for l: TowerDef.Level in all:
			l.effects.erase("casts_light")
			l.effects.erase("casts_shadow")
	return cfg


func test_light_is_the_last_strategy_and_builds_a_searchlight_third() -> void:
	var b := _strat()
	assert_str(_strategy_names()[-1]).is_equal("light")
	var sim := _sim(0)
	var order := []
	for i in 6:
		order.append(b.order("light", i, SimDriver.for_sim(sim), {}))
	assert_array(order).is_equal([RIFLE, RIFLE, SL, HARP, RIFLE, RIFLE])


func test_light_buys_rifleman_a_harpooner_a_and_searchlight_b() -> void:
	var picks: Dictionary = Table.default().row("light").branches
	assert_dict(picks).is_equal({RIFLE: "a", HARP: "a", SL: "b"})


func test_cast_term_signs_of_a_caster_and_of_a_firing_tower() -> void:
	var sim := _sim(0)
	var b := _strat()
	var p := _pair(sim)
	# A new caster next to one tower: light helps mundane, hurts occult; shadow the reverse.
	var rifle := _build_at(sim, RIFLE, p[0])
	assert_int(Placement.cast_term(b.cfg, SimDriver.for_sim(sim), SL, p[1])).is_equal(1)
	assert_int(Placement.cast_term(b.cfg, SimDriver.for_sim(sim), SIGN, p[1])).is_equal(-1)
	sim.sell_tower(rifle.id)
	sim.drain_events()
	_build_at(sim, NECRO, p[0])
	assert_int(Placement.cast_term(b.cfg, SimDriver.for_sim(sim), SL, p[1])).is_equal(-1)
	assert_int(Placement.cast_term(b.cfg, SimDriver.for_sim(sim), SIGN, p[1])).is_equal(1)


func test_cast_term_of_a_firing_tower_counts_the_casters_in_range() -> void:
	for row: Array in [[SL, RIFLE, 1], [SL, NECRO, -1], [SIGN, RIFLE, -1], [SIGN, NECRO, 1]]:
		var sim := _sim(0)
		var p := _pair(sim)
		_build_at(sim, row[0], p[0])
		assert_int(Placement.cast_term(real_config(), SimDriver.for_sim(sim), row[1], p[1])) \
			.override_failure_message("%s" % [row]).is_equal(row[2])
	# Out of the caster's range: nothing.
	var sim2 := _sim(0)
	var far: Array = _cells(sim2).filter(func(c: Vector2i) -> bool:
		return _dist(c, _cells(sim2)[0]) > 12.0)
	_build_at(sim2, SIGN, _cells(sim2)[0])
	assert_int(Placement.cast_term(real_config(), SimDriver.for_sim(sim2), RIFLE, far[0])).is_equal(0)


func test_cast_term_is_zero_without_casts_flags() -> void:
	var cfg := _no_casts()
	var sim := _sim(0, cfg)
	var p := _pair(sim)
	_build_at(sim, RIFLE, p[0])
	var b := _bot_on(cfg)
	for id: String in [SL, SIGN]:
		assert_int(Placement.cast_term(b.cfg, SimDriver.for_sim(sim), id, p[1])).is_equal(0)


func test_an_elder_sign_avoids_the_cell_covering_a_rifleman_and_a_searchlight_seeks_it() -> void:
	var weight: int = Placement.CAST_WEIGHT
	# Sign: riflemen inside the sign's radius around the top-scored cell push the pick off it;
	# with casts_* removed from the config the pick stays on the top cell (today's placement).
	# LT-184: each rifleman costs the top cell CAST_WEIGHT, and on the shipped map one does not
	# beat its lead (measured: 14 vs 12 / 10), so riflemen are added until the pick moves.
	var sim := _sim(0)
	var b := _strat()
	var top: Vector2i = Placement.best_cell(b.cfg, SimDriver.for_sim(sim), SIGN, b.score_cache)
	var rifles: Array[Vector2i] = []
	for c in _cells(sim):
		if c == top or not _covers(SIGN, top, c):
			continue
		_build_at(sim, RIFLE, c)
		rifles.append(c)
		if Placement.best_cell(b.cfg, SimDriver.for_sim(sim), SIGN, b.score_cache) != top:
			break
	assert_int(rifles.size()).is_greater(0)
	assert_int(Placement.cast_term(b.cfg, SimDriver.for_sim(sim), SIGN, top)).is_equal(-rifles.size())
	assert_bool(Placement.best_cell(b.cfg, SimDriver.for_sim(sim), SIGN, b.score_cache) != top).is_true()
	var cfg := _no_casts()
	var plain := _bot_on(cfg)
	var sim2 := _sim(0, cfg)
	var top2: Vector2i = Placement.best_cell(plain.cfg, SimDriver.for_sim(sim2), SIGN, plain.score_cache)
	assert_that(top2).is_equal(top)
	for c in rifles:
		_build_at(sim2, RIFLE, c)
	assert_that(Placement.best_cell(plain.cfg, SimDriver.for_sim(sim2), SIGN, plain.score_cache)).is_equal(top2)
	# Searchlight: find a rifleman spot r and a cell c2 within the lamp's range 3 of r whose
	# path score beats the top cell's by less than the cast weight, with the top out of r's
	# reach; the lamp then goes to c2, while without casts it stays on the top cell.
	var sim3 := _sim(0)
	var b3 := _strat()
	var top3: Vector2i = Placement.best_cell(b3.cfg, SimDriver.for_sim(sim3), SL, b3.score_cache)
	var cache: Array = b3.score_cache[SL]
	var top_score: int = cache[0][0]
	var found := false
	for r in _cells(sim3):
		if r == top3 or _covers(SL, top3, r):
			continue
		for e: Array in cache:
			var c2: Vector2i = e[1]
			if c2 != r and _covers(SL, c2, r) and e[0] + weight > top_score:
				_build_at(sim3, RIFLE, r)
				assert_int(Placement.cast_term(b3.cfg, SimDriver.for_sim(sim3), SL, c2)).is_equal(1)
				assert_that(Placement.best_cell(b3.cfg, SimDriver.for_sim(sim3), SL, b3.score_cache)).is_not_equal(top3)
				found = true
				break
		if found:
			break
	assert_bool(found).override_failure_message("no rifleman spot found for the lamp").is_true()


func test_shadow_radius_and_beam_lit_helpers() -> void:
	var sim := _sim(0)
	var b := _bot()
	var p := _pair(sim)
	var far: Vector2i = _cells(sim).filter(
		func(c: Vector2i) -> bool: return _dist(c, p[0]) > 12.0)[0]
	_build_at(sim, SIGN, p[0])
	assert_bool(Placement.in_shadow_radius(SimDriver.for_sim(sim), p[1])).is_true()
	assert_bool(Placement.in_shadow_radius(SimDriver.for_sim(sim), far)).is_false()
	var sim2 := _sim(0)
	var q := _pair(sim2)
	_build_at(sim2, SL, q[0])
	var r := _build_at(sim2, RIFLE, q[1])
	assert_bool(_beam_lit(b, sim2, r)).is_false()  # a Searchlight covers it
	var sim3 := _sim(0)
	var r3 := _build_at(sim3, RIFLE, _pair(sim3)[1])
	assert_bool(_beam_lit(b, sim3, r3)).is_true()


# --- LT-86: direct pins of the split ----------------------------------------------------------

func test_night_flare_fires_at_the_threshold_only_and_not_with_flare_off() -> void:
	var sim := _night_with_live(Table.default().flare_min_live)
	_strat().night_flare(SimDriver.for_sim(sim))
	assert_array(sim.state.command_log.back()).is_equal([sim.state.tick, "fire_flare"])
	var few := _night_with_live(Table.default().flare_min_live - 1)
	var n := few.state.command_log.size()
	_strat().night_flare(SimDriver.for_sim(few))
	assert_int(few.state.command_log.size()).is_equal(n)
	var off := _night_with_live(Table.default().flare_min_live)
	n = off.state.command_log.size()
	_strat(true, true, false).night_flare(SimDriver.for_sim(off))
	assert_int(off.state.command_log.size()).is_equal(n)


func test_bot_oil_target_is_one_flare_of_oil() -> void:
	var sim := _sim(0)
	assert_int(Strategies.bot_oil_target(SimDriver.for_sim(sim))).is_equal(sim.flare_cost_oil())
	assert_int(Strategies.bot_oil_target(SimDriver.for_sim(sim))).is_equal(real_config().economy.flare.cost_oil)


## The harness's _policy() copies its fields onto the strategies object on every call, so a
## test that sets them after construction is honoured.
func test_policy_copies_harness_fields_on_each_call() -> void:
	var b := _bot(true, true, true)
	var cfg := _fresh()
	var st: Strategies = b.call("_policy")
	assert_bool(st.upgrades and st.lighthouse and st.flare).is_true()
	assert_bool(st.cfg == b.get("_cfg")).is_true()
	assert_object(b.call("_policy")).is_same(st)
	b.set("_cfg", cfg)
	b.set("_upgrades", false)
	b.set("_lighthouse", false)
	b.set("_flare", false)
	b.set("_branch_override", {RIFLE: "b"})
	var cache := {"x": []}
	b.set("_score_cache", cache)
	var st2: Strategies = b.call("_policy")
	assert_object(st2).is_same(st)
	assert_bool(st2.cfg == cfg).is_true()
	assert_bool(st2.upgrades).is_false()
	assert_bool(st2.lighthouse).is_false()
	assert_bool(st2.flare).is_false()
	assert_dict(st2.branch_override).is_equal({RIFLE: "b"})
	assert_bool(st2.score_cache == cache).is_true()
