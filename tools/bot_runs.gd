extends SceneTree
## Headless bot harness for the playtest baseline (LT-15). Run:
##   $GODOT --headless --path . -s res://tools/bot_runs.gd -- [--seeds=10] [--out=<file>]
##   [--data=<dir>] (a config directory other than res://data, e.g. a tuning variant)
##   [--upgrades=0] (never upgrade: the pre-LT-24 baseline; RUN lines then carry no
##   "upgrades"/"upgrade_gold" keys. Since LT-27 the economy differs, so no run compares
##   byte for byte with a pre-LT-27 harness; only the key set does)
##   [--branch=<tower>:<a|b>[,<tower>:<a|b>...]] (LT-29: override the rows' branches for these
##   tower def ids in every strategy, e.g. --branch=rifleman:b,harpooner:b; other towers keep
##   the strategy's pick; a branch other than a or b is an error)
##   [--strategies=<name>[,<name>...]] (LT-56: play only these strategies, in the table's
##   order; an unknown name is an error. tools/balance/ runs one strategy per process)
##   [--bot-strategies=<path>] (LT-112: play the strategy table in this file instead of
##   tools/bot/strategies.json; validated like the default, a bad file quits 1 before any run.
##   Set by tools/balance/ for a variant with a "bot" key)
## For each strategy x seed it plays one full run on data/ with a fresh sim (SimDriver.start:
## Simulation + WaveDirector; LT-147: tools hold only the driver) and prints one "RUN {json}"
## line per run, then a "SUMMARY {json}" line.
##
## Strategies (LT-101): one row each in tools/bot/strategies.json, in play order, with its
## description (`about`); the bot builds the next item of its order (`prefix`, then `cycle`
## repeated) as soon as it can pay for it. Cap guard (LT-23 §4, rows with `cap_floor`): an
## occult build or upgrade only while sanity_cap - its reserve delta >= the row's cap_floor;
## a blocked occult build is skipped (`on_blocked: "skip"`, mixed) or replaced by the row's
## `fallback` tower while the run has fewer than `fallback_max` of them, otherwise the bot
## tries an upgrade that passes the guard and else saves its gold (`"fallback"`, occult).
## Rows with `buy_sanity` try buy_sanity() in madness (refused under the "permanent" exit rule).
## Placement (greedy): the free buildable cell with the most path cells whose centre is
## within the tower's L1 range (and not inside its L1 min_range, LT-48); ties go to the
## lowest row-major cell. LT-182 §1 (exposure score, LT-18 §8): the path cells are counted
## per route of the next wave's plan (Simulation.planned_routes), so a trunk shared by k
## routes counts k times; a v1 map has one route (map.path) and scores as before. No sells.
## LT-204: on a two-front map a day build looks ahead over the wave table instead: the next
## `front_lookahead` waves (tunable, default 3; 1 = next wave only) weighted 4/2/1
## (Simulation.upcoming_routes); night posts and barricades keep the next wave's routes.
## Barricades (LT-182 §2): off unless the table's optional `barricade_max` (default 0) is
## above 0 and data/ has barricades. Then by day, once the board has build_first towers and
## before the purchases, the bot repairs damaged barricades (id order, until refused), builds
## at most one on the planned-route cell covered by the most acting towers (at least
## `barricade_min_cover`, default 2), and removes it again the same day (full refund) only
## when it made the next wave detour onto routes with less tower fire. RUN lines add no key;
## the events tallies (BARRICADE_*, GOLD_CHANGED:barricade*) carry it. LT-247 §2.2: with the
## optional `barricade_flood` above 0 (default 0) the bot also dams a sea-level flood on its
## eve (the forecast cell keeping the most cells dry, at least `barricade_flood_min`, default
## 2), swapping out its weakest route-fire barricade at its limit, and removes its dams the
## first day the next wave has no sea-level flood. RUN keys `dams_built` (dams the bot built)
## and `flood_cells` (cells of every FLOOD_RISING summed, the flooded sets of the run's floods).
## Upgrades (LT-24 §5, "wide then deep"): while the board has fewer than build_first towers
## the next purchase is the next build; after that it is the cheapest upgrade (gold; ties
## -> lower tower id) among the towers, L3 branch from the row's branches. A tower whose picked
## branch is missing or has_pending() (none since LT-29) stays at L2; the cap guard skips an
## upgrade whose reserve delta would leave the cap below the row's cap_floor. With no upgrade left the next purchase is a build. The
## bot buys the next purchase or stops for the round (it saves, never skips to something
## cheaper).
## Day/night (LT-27 §5): in BUILD (day), sell_relics() first, spend what the next purchase
## allows, then call_wave() at once (lighting the lamp at once gives the night its maximum
## luck). During a wave (night) building, upgrades and sales are refused, so the bot only
## tries buy_sanity() (rows with buy_sanity), re-checking every second.
## Lighthouse (LT-30 §3.2/§3.4, LT-57 §5): by day, once the board has build_first towers
## (towers first, then the oil reserve; LT-57 S2 decision), the bot tops the lamp oil up to
## one flare's flare.cost_oil (buy_oil() until the stock is there or a call is refused),
## before any upgrade, and in the
## purchase loop buys the next lighthouse level when its cost is at most the cheapest tower
## upgrade's (or no tower upgrade is left); a refused level is not retried that day and the
## loop falls through to tower upgrades and builds (LT-30 S10); at night it fires the flare when at least
## flare_min_live live enemies are on the map (LT-69: the flare lights the whole map).
## [--lighthouse=0] never upgrades the lighthouse,
## [--flare=0] never buys oil and never fires. A beam-off arm is a --data=<dir> variant.
## RUN lines add "lighthouse_level", "flares", "oil_bought", "oil_gold" and "lit_shots"
## (shots by a tower lit by the lighthouse beam or the flare; LT-70: a tower inside a
## Searchlight's radius does not count, `lit_tower_ticks` covers every light source),
## "lit_tower_ticks" / "shadow_tower_ticks" (tower-ticks with the net `lit` / `shadowed` flag)
## and "shadowed_mundane_builds" (mundane towers the bot placed inside a shadow caster's radius).
## LT-70 §6: placement is light/shadow-aware for every strategy (`Placement.cast_term`, CAST_WEIGHT);
## the `light` strategy builds the Searchlight.
## LT-117: RUN lines add "lifts" (count of TOWER_LIFTED events, night-gaunt tower_lift).
## Loot is random (seeded LOOT stream): compare strategies over the default 10 seeds.
## RUN lines add "relics_sold" ($ from sales), "drops" (real relics credited per kind, config
## order), "star_stones" and "wage" ($ of dawn wages).
## Crew (LT-32 §5, data/crew.json): the build price hires a tower's missing crew, so with an
## empty reserve the bot pays what it paid before crew. Two optional tunables in
## tools/bot/strategies.json (patched through a balance variant's "bot" key, no CLI flag):
## `crew_reserve` (default 0): by day, after the purchases, the bot hires the cheapest crew
## kind until the reserve holds that many men; `post_min_live` (default 4): at night, with at
## least that many live enemies on the map, it deploys every post the reserve allows (crew.json
## kind order, the rifleman's best free cell). With crew_reserve 0 no man is hired and no post
## deployed, so every RUN line equals the crew-off run's. RUN lines add "crew_hired" (men),
## "crew_gold" ($ of hires), "posts" (posts deployed) and "post_shots" (shots by a post);
## "towers_final" lists real towers only.
## A run is capped at the table's `ticks_per_wave` (strategies.json tunables, LT-139; shipped
## 10800 = 6 simulated minutes) per wave of the config (LT-101 §7; outcome "timeout").
## LT-139: every sim event is counted generically, so a new SimEvent type needs no harness
## edit. RUN lines add "events" (every SimEvent.Type name -> count, zeros included),
## "event_deltas" ("<TYPE>:<reason>" -> sum of data.delta over the events carrying a String
## reason and a numeric delta) and "event_flags" ("<TYPE>.<field>" -> events whose data field
## is the bool true). Keys are sorted by name (JSON.stringify sorts every RUN key). The plain counts and sums among the
## named fields above (shots, missed, astray, flares, lifts, posts, relics_sold, wage,
## oil_bought, oil_gold, crew_hired, crew_gold) are read from these tallies; the rest stay
## explicit derived metrics (_play).
## LT-196 (two-front maps only: `_cfg.map.two_front`; one-front and v1 runs add no key and run
## none of this): RUN lines add "centre_kills" / "tower_kills" and "rift_sites" / "rift_lit" /
## "rift_spawned" / "rift_base" (front_tally). Kill attribution: the last tower (or post) whose
## SHOT or BLAST hit the enemy gets its kill; a centre tower stands within R of the lighthouse
## (ChokepointMetric.within, R = MapGenParams.two_front().tower_range, read once; the same R as the
## generator's centre overlap, which instead means cells within R of both trunks). A kill nobody hit (and a fake's or a debug kill) counts nowhere.
## Rifts are counted at RIFT_OPENED: sites, sites lit at the freeze, creatures spawned (route_row
## included) and the config's unhalved spawns total of the wave.
## LT-216 (rooms on only: `_cfg.rooms_on()`; rooms-off runs add no key): the bot buys rooms by
## rule R (tools/bot/bot_strategies.gd act). RUN lines add "rooms" (room id -> day built,
## wave_index + 1 when the buying act ran; built-in rooms left out), "room_gold" ($ paid for
## rooms), "arrivals" (crew kind -> men arrived at dawn), "unlocks_used" ("tower:<id>" ->
## builds, "branch:<t>.<b>" -> L3 upgrades, only targets some room opens), "locked_waits" (days
## the purchases ended saving for a room or its beam level), "slot_beams" (LT-290: beam levels
## bought because no place was free for a regular room) and "rooms_unreachable" (sorted
## targets the bot gave up on).

## LT-86: the harness (this file: CLI args, seed loop, RUN lines) plays the strategies of
## tools/bot/bot_strategies.gd, which place towers with tools/bot/bot_placement.gd. LT-101:
## the strategy rows and tunables (build_first, flare_min_live) live in
## tools/bot/strategies.json (tools/bot/strategy_table.gd).
const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Placement := preload("res://tools/bot/bot_placement.gd")
const StrategyTable := preload("res://tools/bot/strategy_table.gd")

var _cfg: GameConfig
var _score_cache := {}  ## def id -> Array of [score, cell] sorted best first
var _upgrades := true  ## false with --upgrades=0
var _lighthouse := true  ## false with --lighthouse=0
var _flare := true  ## false with --flare=0
var _branch_override := {}  ## tower def id -> branch from --branch=, wins over the row's branches
var _strategies: Array = []  ## strategies to play (the table's names), narrowed by --strategies=
var _max_ticks := 0  ## run cap in ticks; 0: the table's ticks_per_wave x the config's waves
## LT-73 golden replay (tests/golden_runs.gd): when valid, _play calls it with (driver, events)
## after every drain; a golden sink only reads them, so the runs and RUN lines do not change
## (LT-147: a test sink reaches the live sim through SimDriver.simulation_for_tests).
var _event_sink := Callable()
var _strategy: Strategies  ## created on first use by _policy()
var _table: StrategyTable = null  ## --bot-strategies= table; null: the policy's default table
var _type_names: Array = SimEvent.Type.keys()  ## SimEvent.Type value -> its name (enum order)
var _centre_r := -1.0  ## LT-196: R of _is_centre, read on first use; < 0: not read yet


func _init() -> void:
	var seeds := 10
	var out := ""
	var data_dir := ""
	var table_path := StrategyTable.DEFAULT_PATH
	var own_table := false  # --bot-strategies= given (an empty path is an error, not the default)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--bot-strategies="):
			table_path = a.substr(17)
			own_table = true
	var table := StrategyTable.load_file(table_path) if own_table else StrategyTable.default()
	if not table.errors.is_empty():
		printerr("strategies.json errors: ", table.errors, " (file %s)" % table_path)
		quit(1)
		return
	if own_table:
		_table = table
	_strategies = table.names.duplicate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds = int(a.substr(8))
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--data="):
			data_dir = a.substr(7)
		elif a.begins_with("--upgrades="):
			_upgrades = a.substr(11) != "0"
		elif a.begins_with("--lighthouse="):
			_lighthouse = a.substr(13) != "0"
		elif a.begins_with("--flare="):
			_flare = a.substr(8) != "0"
		elif a.begins_with("--branch="):
			for pair in a.substr(9).split(",", false):
				var kv := pair.split(":")
				if kv.size() != 2 or kv[1] not in ["a", "b"]:
					printerr("bad --branch pair: ", pair)
					quit(1)
					return
				_branch_override[kv[0]] = kv[1]
		elif a.begins_with("--strategies="):
			var picked := a.substr(13).split(",", false)
			for name in picked:
				if name not in table.names:
					printerr("unknown strategy in --strategies: ", name, " (known: ", table.names, ")")
					quit(1)
					return
			_strategies = table.names.filter(func(x): return x in picked)
			if _strategies.is_empty():
				printerr("--strategies names no strategy")
				quit(1)
				return
	var res := ConfigLoader.load_dir(data_dir) if data_dir != "" else ConfigLoader.load_dir()
	if not res.ok:
		printerr("config errors: ", res.errors)
		quit(1)
		return
	_cfg = res.config
	var tower_errors := table.check_towers(_cfg)
	if not tower_errors.is_empty():
		printerr("strategies.json errors: ", tower_errors)
		quit(1)
		return
	var runs: Array = []
	for strat in _strategies:
		for s in seeds:
			var r := _play(strat, 1000 + s)
			runs.append(r)
			print("RUN ", JSON.stringify(r))
	var summary := JSON.stringify(runs)
	print("SUMMARY ", summary)
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(summary)
		f.close()
	quit(0)


func _play(strat: String, run_seed: int) -> Dictionary:
	# Fakes are counted via the debug accessor: the render isolation test bans the raw flag.
	var sim := SimDriver.start(_cfg, run_seed, OS.is_debug_build())
	if not sim.reveals_fakes():
		push_warning("release build: fakes are not counted")
	var st := sim.board_snapshot()  # re-read after every step and sink; towers and scalars only
	var idx := 0
	var ticks_in_state := [0, 0, 0, 0]
	var wave_end_sanity: Array = []
	var fakes := 0
	var last_fake_id := 0
	var built := {}
	var upgrades := {}  ## "<def>_L2" or "<def>_<branch>" -> count
	var upgrade_gold := 0
	# LT-23 §4 metrics.
	var min_sanity := st.sanity
	var cap_per_wave: Array = []
	var madness_tick := -1
	var reserve_peak := 0.0
	var free_reserve := 0.0  ## reserve taken from the cap but not from current sanity
	var hp_lost_per_wave: Array = []
	var hp_before := st.lighthouse_hp
	# LT-27 §5 metrics.
	var drops := {}
	var lit_shots := 0
	var lit_tower_ticks := 0
	var shadow_tower_ticks := 0
	# LT-32 §5 metrics.
	var post_shots := 0
	var post_ids := {}  ## ids of deployed posts (a post may be gone at dawn by the drain)
	# LT-121 §4 metrics: transitions into and out of MADNESS (SANITY_STATE_CHANGED).
	var madness_entries := 0
	var madness_exits := 0
	# LT-139: generic tallies of every event (see tally_event).
	var events := {}
	for name: String in _type_names:
		events[name] = 0
	var event_deltas := {}
	var event_flags := {}
	# LT-196: two-front metrics (front_tally), only on a two-front map.
	var two_front := _cfg.map.two_front
	var front := {}
	var fake_seen := {}  ## every fake id seen this run (fakes can DIE)
	var centre_of := Callable()
	var rift_base_of := _rift_base
	_policy().shadowed_builds = 0
	_policy().barricades_built = 0
	_policy().barricades_reverted = 0
	_policy().barricades_skip = {}
	_policy().dam_cells = {}
	_policy().dams_built = 0
	_policy().locked_waits = 0
	_policy().slot_beams = 0
	_policy().unreachable = {}
	_policy()._waited_day = -1
	_policy()._own_no_cell_day = -1
	# LT-216: room metrics, only with rooms on.
	var rooms_on := _cfg.rooms_on()
	var rooms_day := {}  ## room id -> day built
	var arrivals := {}  ## crew kind -> men arrived at dawn
	var unlocks_used := {}  ## opens target -> builds / L3 upgrades
	var flood_cells := 0
	for kind in _cfg.economy.relic_ids():
		drops[kind] = 0
	var tick_cap := _tick_cap()
	var act_day := st.wave_index + 1  ## the day of the last act (its call_wave moves wave_index)
	while st.outcome == SimEnums.Outcome.NONE and st.tick < tick_cap:
		if st.tick % 30 == 0:
			act_day = st.wave_index + 1
			idx = _policy().act(sim, strat, idx, built)
		sim.step()
		st = sim.board_snapshot()
		for t in st.towers:
			if t.post:
				continue  # LT-32: tower ticks count real towers only, as towers_final
			if t.lit:
				lit_tower_ticks += 1
			if t.shadowed:
				shadow_tower_ticks += 1
		ticks_in_state[st.sanity_state] += 1
		min_sanity = minf(min_sanity, st.sanity)
		if madness_tick < 0 and st.sanity_state == SimEnums.SanityState.MADNESS:
			madness_tick = st.tick
		reserve_peak = maxf(reserve_peak, sim.reserve_total())
		for id in sim.debug_fake_ids():
			if two_front:
				fake_seen[id] = true
			if id > last_fake_id:
				last_fake_id = id
				fakes += 1
		var evs := sim.drain_events()
		if _event_sink.is_valid():
			_event_sink.call(sim, evs)
			st = sim.board_snapshot()  # a test sink may have written the sim
		if two_front:
			centre_of = _tower_centre.bind(st)
		for ev in evs:
			tally_event(ev, _type_names, events, event_deltas, event_flags)
			if two_front:
				front_tally(ev, centre_of, fake_seen, rift_base_of, front)
			# Derived metrics that are more than a count or a reason sum (LT-139 keeps them).
			match ev.type:
				SimEvent.Type.WAVE_CLEARED:
					wave_end_sanity.append(snappedf(st.sanity, 0.1))
					cap_per_wave.append(snappedf(st.sanity_cap, 0.1))
					hp_lost_per_wave.append(hp_before - st.lighthouse_hp)
					hp_before = st.lighthouse_hp
				SimEvent.Type.SANITY_CAP_CHANGED:
					if ev.data["delta"] < 0.0:
						free_reserve -= ev.data["delta"]
				SimEvent.Type.SANITY_CHANGED:
					if ev.data["reason"] == "reserve":
						free_reserve += ev.data["delta"]  # negative: the part paid from sanity
				SimEvent.Type.SHOT:
					if post_ids.has(ev.id):
						post_shots += 1
					var shooter := st.tower(ev.id)
					if shooter != null and shooter.lit and _beam_lit(sim, shooter):
						lit_shots += 1
				SimEvent.Type.POST_DEPLOYED:
					post_ids[ev.id] = true
				SimEvent.Type.FLOOD_RISING:
					flood_cells += ev.data["cells"].size()
				SimEvent.Type.SANITY_STATE_CHANGED:
					if ev.data["new"] == SimEnums.SanityState.MADNESS:
						madness_entries += 1
					elif ev.data["old"] == SimEnums.SanityState.MADNESS:
						madness_exits += 1
				SimEvent.Type.RELICS_CHANGED:
					if ev.data["reason"] == "kill":
						drops[ev.data["kind"]] += ev.data["delta"]
				SimEvent.Type.TOWER_UPGRADED:
					var b: String = ev.data["branch"]
					var key := "%s_%s" % [ev.data["def"],
						b if b != "" else "L%d" % (ev.data["level"] + 1)]
					upgrades[key] = upgrades.get(key, 0) + 1
					upgrade_gold += ev.data["cost"]
					if rooms_on and b != "":
						_count_unlock(RoomsConfig.branch_target(ev.data["def"], b), unlocks_used)
				SimEvent.Type.TOWER_BUILT:
					if rooms_on:
						_count_unlock(RoomsConfig.tower_target(ev.data["def"]), unlocks_used)
				SimEvent.Type.ROOM_BUILT:
					if rooms_on:
						rooms_day[ev.data["room"]] = act_day  # bought by act before its call_wave
				SimEvent.Type.CREW_CHANGED:
					if rooms_on and ev.data["reason"] == "arrive":
						var kind: String = ev.data["kind"]
						arrivals[kind] = arrivals.get(kind, 0) + ev.data["delta"]
	var outcome := "timeout"
	if st.outcome == SimEnums.Outcome.WON:
		outcome = "won"
	elif st.outcome == SimEnums.Outcome.LOST:
		outcome = "lost"
	var waves_survived := wave_end_sanity.size()
	if st.outcome != SimEnums.Outcome.WON:
		hp_lost_per_wave.append(hp_before - st.lighthouse_hp)  # the wave it ended in
	var towers_final := {}  ## "<def>_L1" / "<def>_L2" / "<def>_<branch>" -> standing count
	for t in st.towers:
		if t.post:
			continue  # LT-32: a run lost at night would list its reserve posts
		var key := "%s_%s" % [t.def.id, t.branch if t.level >= TowerDef.LEVEL_COUNT \
			else "L%d" % (t.level + 1)]
		towers_final[key] = towers_final.get(key, 0) + 1
	var run := {
		"strategy": strat, "seed": run_seed, "outcome": outcome,
		"waves_survived": waves_survived, "gold": st.gold,
		"final_sanity": snappedf(st.sanity, 0.1), "wave_end_sanity": wave_end_sanity,
		"seconds": {
			"lucid": ticks_in_state[0] / 30.0, "whispers": ticks_in_state[1] / 30.0,
			"fraying": ticks_in_state[2] / 30.0, "madness": ticks_in_state[3] / 30.0},
		"fakes": fakes, "astray": event_flags.get("SHOT.astray", 0),
		"missed": event_flags.get("SHOT.miss", 0), "shots": events["SHOT"],
		"towers": built, "lighthouse_hp": st.lighthouse_hp, "ticks": st.tick,
		"min_sanity": snappedf(min_sanity, 0.1), "final_cap": snappedf(st.sanity_cap, 0.1),
		"cap_per_wave": cap_per_wave, "madness_tick": madness_tick,
		"reserve_peak": snappedf(reserve_peak, 0.1), "free_reserve": snappedf(free_reserve, 0.1),
		"hp_lost_per_wave": hp_lost_per_wave, "towers_final": towers_final,
		"relics_sold": event_deltas.get("GOLD_CHANGED:relic_sale", 0), "drops": drops,
		"star_stones": drops.get("star_stone", 0),
		"wage": event_deltas.get("GOLD_CHANGED:wave_bonus", 0),
		"lighthouse_level": st.lighthouse_level, "flares": events["FLARE_FIRED"],
		"lifts": events["TOWER_LIFTED"], "oil_bought": event_deltas.get("OIL_CHANGED:buy", 0),
		"oil_gold": -event_deltas.get("GOLD_CHANGED:oil", 0), "lit_shots": lit_shots,
		"lit_tower_ticks": lit_tower_ticks, "shadow_tower_ticks": shadow_tower_ticks,
		"shadowed_mundane_builds": _policy().shadowed_builds,
		"crew_hired": event_deltas.get("CREW_CHANGED:hire", 0),
		"crew_gold": -event_deltas.get("GOLD_CHANGED:hire", 0),
		"posts": events["POST_DEPLOYED"], "post_shots": post_shots,
		"madness_entries": madness_entries, "madness_exits": madness_exits,
		"dams_built": _policy().dams_built, "flood_cells": flood_cells,
		"events": events, "event_deltas": _sorted_keys(event_deltas),
		"event_flags": _sorted_keys(event_flags),
	}
	if two_front:
		for key in FRONT_KEYS:
			run[key] = front.get(key, 0)
	if rooms_on:
		var unreachable: Array = _policy().unreachable.keys()
		unreachable.sort()
		run["rooms"] = rooms_day
		run["room_gold"] = -event_deltas.get("GOLD_CHANGED:room", 0)
		run["arrivals"] = arrivals
		run["unlocks_used"] = unlocks_used
		run["locked_waits"] = _policy().locked_waits
		run["slot_beams"] = _policy().slot_beams
		run["rooms_unreachable"] = unreachable
	if _upgrades:
		run["upgrades"] = upgrades
		run["upgrade_gold"] = upgrade_gold
	return run


## LT-216: counts one use of opens target `target` when some room opens it.
func _count_unlock(target: String, used: Dictionary) -> void:
	if not _cfg.rooms.openers_of(target).is_empty():
		used[target] = used.get(target, 0) + 1


## The run cap in ticks: `_max_ticks` when set (golden cuts), else the strategy table's
## ticks_per_wave (LT-139) per wave of the config.
func _tick_cap() -> int:
	return _max_ticks if _max_ticks > 0 else _policy().table.ticks_per_wave * _cfg.waves.waves.size()


## LT-139: adds one event to the generic tallies, whatever its type. `events`: type name ->
## count (the caller seeds every name with 0, so the RUN key set is fixed). `deltas`:
## "<TYPE>:<reason>" -> sum of data.delta when data holds a String reason and a numeric delta
## (ints stay ints). `flags`: "<TYPE>.<field>" -> events whose data field is the bool true.
static func tally_event(ev: SimEvent, type_names: Array, events: Dictionary,
		deltas: Dictionary, flags: Dictionary) -> void:
	var name: String = type_names[ev.type]
	events[name] = events.get(name, 0) + 1
	var reason: Variant = ev.data.get("reason")
	var delta: Variant = ev.data.get("delta")
	if typeof(reason) == TYPE_STRING and typeof(delta) in [TYPE_INT, TYPE_FLOAT]:
		var k := "%s:%s" % [name, reason]
		deltas[k] = deltas.get(k, 0) + delta
	for field: Variant in ev.data:
		var v: Variant = ev.data[field]
		if typeof(v) == TYPE_BOOL and v:
			var k := "%s.%s" % [name, field]
			flags[k] = flags.get(k, 0) + 1


## LT-196: the RUN keys front_tally fills (two-front maps only).
const FRONT_KEYS := ["centre_kills", "tower_kills", "rift_sites", "rift_lit", "rift_spawned",
	"rift_base"]


## LT-196 §1.1/§1.2: adds one event to the two-front tallies in `acc` (FRONT_KEYS -> int, plus
## "hit_centre": enemy id -> bool, the centre flag of the last tower that hit it). Pure over its
## arguments. `centre_of.call(tower_id) -> int`: 1 a centre tower, 0 not, -1 no such tower (its
## hits are not recorded). `fakes`: fake ids seen in the run (their DIED counts nowhere).
## `rift_base_of.call(wave) -> int`: the config's spawns total of that (1-based) wave's rift.
## SHOT (id = the shooter) and BLAST (data.tower) record the shooter's flag for every hit id;
## DIED (source not "debug", not a fake) of a recorded enemy adds tower_kills, and centre_kills
## when the flag is set. RIFT_OPENED adds its sites, its lit sites, every counts dict's
## creatures (route_row's too) and the wave's base.
static func front_tally(ev: SimEvent, centre_of: Callable, fakes: Dictionary,
		rift_base_of: Callable, acc: Dictionary) -> void:
	if not acc.has("hit_centre"):
		acc["hit_centre"] = {}
	var hit: Dictionary = acc["hit_centre"]
	match ev.type:
		SimEvent.Type.SHOT, SimEvent.Type.BLAST:
			var shooter: int = ev.id if ev.type == SimEvent.Type.SHOT else int(ev.data["tower"])
			var c: int = centre_of.call(shooter)
			if c < 0:
				return
			for e: int in ev.data.get("hits", []):
				hit[e] = c == 1
		SimEvent.Type.DIED:
			if ev.data.get("source") == "debug" or fakes.has(ev.id) or not hit.has(ev.id):
				return
			acc["tower_kills"] = acc.get("tower_kills", 0) + 1
			if hit[ev.id]:
				acc["centre_kills"] = acc.get("centre_kills", 0) + 1
			hit.erase(ev.id)
		SimEvent.Type.RIFT_OPENED:
			var lit := 0
			for f: bool in ev.data["lit"]:
				if f:
					lit += 1
			var spawned := 0
			var counts: Array = ev.data["counts"].duplicate()
			if ev.data.has("route_row"):
				counts.append(ev.data["route_row"]["counts"])
			for d: Dictionary in counts:
				for k: Variant in d:
					spawned += int(d[k])
			acc["rift_sites"] = acc.get("rift_sites", 0) + ev.data["cells"].size()
			acc["rift_lit"] = acc.get("rift_lit", 0) + lit
			acc["rift_spawned"] = acc.get("rift_spawned", 0) + spawned
			acc["rift_base"] = acc.get("rift_base", 0) + int(rift_base_of.call(int(ev.data["wave"])))


## LT-196: front_tally's centre_of over the snapshot `st`: 1 when tower `id` stands at a centre
## cell, 0 when not, -1 when `st` has no such tower.
func _tower_centre(id: int, st: SimSnapshot) -> int:
	var t := st.tower(id)
	if t == null:
		return -1
	return 1 if _is_centre(t.cell) else 0


## LT-196 §1.1: whether `cell` lies within R hex steps of the lighthouse (ChokepointMetric.within,
## R = MapGenParams.two_front().tower_range, read once; not the generator's centre overlap).
## LT-234: within R of any lighthouse cell (the one cell on a v1/v2 map).
func _is_centre(cell: Vector2i) -> bool:
	if _centre_r < 0.0:
		_centre_r = MapGenParams.two_front().tower_range
	for l in _cfg.map.lighthouse_cells():
		if ChokepointMetric.within(_cfg.map.grid, cell, l, _centre_r):
			return true
	return false


## LT-196 §1.2: the config's (unhalved) rift spawns total of 1-based wave `wave`; 0 when the
## wave is out of range or has no rift.
func _rift_base(wave: int) -> int:
	if wave < 1 or wave > _cfg.waves.waves.size() or _cfg.waves.waves[wave - 1].rift == null:
		return 0
	var n := 0
	for s in _cfg.waves.waves[wave - 1].rift.spawns:
		n += s.count
	return n


## A copy of `d` with its keys in sorted order (deterministic RUN key order, LT-139).
static func _sorted_keys(d: Dictionary) -> Dictionary:
	var keys := d.keys()
	keys.sort()
	var out := {}
	for k: Variant in keys:
		out[k] = d[k]
	return out


## The strategies object, its fields synced from the harness's (a test sets those after
## construction, so they are copied on every call).
func _policy() -> Strategies:
	if _strategy == null:
		_strategy = Strategies.new()
	_strategy.cfg = _cfg
	_strategy.score_cache = _score_cache
	_strategy.upgrades = _upgrades
	_strategy.lighthouse = _lighthouse
	_strategy.flare = _flare
	_strategy.branch_override = _branch_override
	if _table != null:
		_strategy.table = _table
	return _strategy


## LT-70 §6: `lit_shots` keeps its meaning (lighthouse beam / flare value): a lit shooter that
## no other casts_light tower covers (Simulation.light_at's light_casters). A tower under both
## the beam and a Searchlight is not counted (an undercount, kept so the RUN lines stay
## identical; light_at's `beam` would count it); `lit_tower_ticks` counts every light source.
func _beam_lit(sim: SimDriver, t: TowerRecord) -> bool:
	return int(sim.light_at(t.centre, t.id)["light_casters"]) == 0
