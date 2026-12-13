class_name BotBarricadePolicyTest
extends BarricadeTestBase
## LT-182 §2 (docs/design/LT-182-bot-v2.md; owner answers Q2: one barricade per day after
## build_first towers, before upgrades; Q3: remove only as a same-day revert of a
## fire-lowering detour). The bot's day barricade policy on BarricadeTestBase's FORK map:
## inert with the shipped table (barricade_max 0) or with barricades off; repairs first;
## builds at most one barricade per day on the planned-route cell covered by the most acting
## towers (>= barricade_min_cover, ties to the first); reverts a detour that lowers the
## route fire the same day (gold-neutral) and never tries that cell again in the run.
##
## Tower layouts (riflemen, L1 range 3, no min_range):
## - REVERT, below the short branch: covers the short branch, not the long one, so blocking
##   the short branch detours the next wave onto less fire.
## - BREACH, around the trunk: the best-covered cell is a trunk cell, where no detour exists.
## - LOOP, inside the loop between the branches: covers the long branch more than the short
##   one, so blocking the short branch detours onto more fire.

const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Placement := preload("res://tools/bot/bot_placement.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const RIFLE := "rifleman"
const STRAT := "mundane"
const REVERT := [Vector2i(2, 5), Vector2i(3, 5), Vector2i(4, 5)]
const BREACH := [Vector2i(8, 2), Vector2i(9, 2), Vector2i(8, 4)]
const LOOP := [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2)]
const FAR := [Vector2i(13, 1), Vector2i(14, 1)]  ## out of range of every route cell's cover
## A full bot run's tick cap (one bot wave), as in CrewBotTest.
const CAP := 6 * 60 * 30

var _bot_script: GDScript
var _bots: Array[Object] = []


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


## The shipped table with `tunables` patched in.
func _table(tunables := {}) -> Table:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	for k: String in tunables:
		raw["tunables"][k] = tunables[k]
	var t := Table.parse_text(JSON.stringify(raw))
	assert_array(t.errors).is_empty()
	return t


func _policy(cfg: GameConfig, tunables := {}) -> Strategies:
	var st := Strategies.new()
	st.cfg = cfg
	st.table = _table(tunables)
	st.upgrades = true
	st.lighthouse = true
	st.flare = false
	return st


## FORK in its first BUILD (barricades per `barricades`), riflemen on `towers`, gold 100000,
## events drained.
func _fork(towers: Array, barricades: Variant = FIX) -> Simulation:
	var sim := directed(fork_sim(barricades))
	for c: Vector2i in towers:
		assert_int(sim.build_tower(RIFLE, c)).override_failure_message("tower at %s" % c) \
			.is_equal(R.OK)
	sim.state.gold = 100000
	sim.drain_events()
	return sim


## Spec oracle of cover(c): real acting towers t with within range (grid.within), outside the strict dead zone (LT-209).
func _cover(sim: Simulation, c: Vector2i) -> int:
	var n := 0
	for t in sim.state.towers:
		if t.post or not t.stats().acts():
			continue
		var g := sim.config.map.grid
		var cb := g.centre(t.cell)
		var cp := g.centre(c)
		if g.within(cb, t.stats().range_cells, cp) \
				and not (t.stats().min_range > 0.0 and g.strictly_within(cb, t.stats().min_range, cp)):
			n += 1
	return n


## Spec oracle of the build pick: among planned_route_cells (in order) that
## can_build_barricade accepts and `skip` lacks, the first with the most cover, when that
## cover >= min_cover; else (-1, -1).
func _pick(sim: Simulation, min_cover: int, skip := {}) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_n := -1
	for c in sim.planned_route_cells():
		if skip.has(c) or sim.can_build_barricade(c) != R.OK:
			continue
		var n := _cover(sim, c)
		if n >= min_cover and n > best_n:
			best_n = n
			best = c
	return best


## Spec oracle of route fire over `cells` (one planned route): tower-cells of fire.
func _fire(sim: Simulation, cells: Array) -> int:
	var n := 0
	for t in sim.state.towers:
		if t.post or not t.stats().acts():
			continue
		for p: Vector2i in cells:
			var g := sim.config.map.grid
			var cb := g.centre(t.cell)
			var cp := g.centre(p)
			if g.within(cb, t.stats().range_cells, cp) \
					and not (t.stats().min_range > 0.0 and g.strictly_within(cb, t.stats().min_range, cp)):
				n += 1
	return n


func _cells_of(events: Array[SimEvent], t: SimEvent.Type) -> Array:
	var out: Array = []
	for e in of_type(events, t):
		out.append(e.data["cell"])
	return out


func _first_index(events: Array[SimEvent], types: Array) -> int:
	for i in events.size():
		if types.has(events[i].type):
			return i
	return -1


# --- inert -----------------------------------------------------------------------------------

## §2/§3: the shipped table carries barricade_max 0 and barricade_min_cover 2, and with it the
## policy issues nothing even on a board where barricade_max 3 builds.
func test_shipped_table_is_inert() -> void:
	var shipped := Table.default()
	assert_int(shipped.barricade_max).is_equal(0)
	assert_int(shipped.barricade_min_cover).is_equal(2)
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	assert_int(int(raw["tunables"]["barricade_max"])).is_equal(0)
	assert_int(int(raw["tunables"]["barricade_min_cover"])).is_equal(2)
	var sim := _fork(BREACH)
	var st := _policy(sim.config)
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(sim.drain_events()).is_empty()
	assert_int(sim.state.gold).is_equal(100000)
	assert_int(sim.state.barricades.size()).is_equal(0)
	assert_int(st.barricades_built).is_equal(0)
	# Control arm: the same board with the policy on builds.
	var on := _policy(sim.config, {"barricade_max": 3})
	on.day_barricades(SimDriver.for_sim(sim))
	assert_int(sim.state.barricades.size()).is_equal(1)


## §2: a table without the two tunables reads the defaults (0 and 2).
func test_barricade_tunables_are_optional_with_defaults_zero_and_two() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	raw["tunables"].erase("barricade_max")
	raw["tunables"].erase("barricade_min_cover")
	var t := Table.parse_text(JSON.stringify(raw))
	assert_array(t.errors).is_empty()
	assert_int(t.barricade_max).is_equal(0)
	assert_int(t.barricade_min_cover).is_equal(2)


## §2: barricades off (no barricades.json): the policy on is a no-op, no error.
func test_barricades_off_issue_nothing() -> void:
	var sim := _fork(BREACH, null)
	assert_bool(sim.barricades_on()).is_false()
	var st := _policy(sim.config, {"barricade_max": 3})
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(sim.drain_events()).is_empty()
	assert_int(sim.state.gold).is_equal(100000)
	assert_int(st.barricades_built).is_equal(0)


# --- build ------------------------------------------------------------------------------------

## §2.2: one call builds exactly one barricade although gold, cap and other covered
## candidates allow more; on a trunk cell (breach, routes unchanged) it is kept.
func test_one_build_per_day_and_a_breach_is_kept() -> void:
	var sim := _fork(BREACH)
	var want := _pick(sim, 2)
	assert_int(want.x).is_greater_equal(0)
	var routes_before := sim.planned_routes()
	var st := _policy(sim.config, {"barricade_max": 3})
	st.day_barricades(SimDriver.for_sim(sim))
	var ev := sim.drain_events()
	assert_array(_cells_of(ev, T.BARRICADE_BUILT)).is_equal([want])
	assert_array(of_type(ev, T.BARRICADE_REMOVED)).is_empty()
	assert_array(sim.planned_routes()).is_equal(routes_before)  # a breach: no detour
	assert_object(barricade_on(sim, want)).is_not_null()
	assert_int(st.barricades_built).is_equal(1)
	assert_int(st.barricades_reverted).is_equal(0)
	# Precondition: another covered candidate was left for a second build.
	assert_int(_pick(sim, 2).x).is_greater_equal(0)
	assert_int(sim.state.barricades.size()).is_less(sim.barricade_cap())


## §2.2: no build while live barricades reach barricade_max (below the sim's cap).
func test_no_build_at_barricade_max() -> void:
	var sim := _fork(BREACH)
	put_barricade(sim, Vector2i(9, 3))
	sim.drain_events()
	assert_int(sim.barricade_cap()).is_greater(1)
	assert_int(_pick(sim, 2).x).is_greater_equal(0)  # a candidate exists
	var st := _policy(sim.config, {"barricade_max": 1})
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(of_type(sim.drain_events(), T.BARRICADE_BUILT)).is_empty()
	assert_int(sim.state.barricades.size()).is_equal(1)


## §2.2: the pick is the first candidate (route order) with the most cover; posts aside, a
## non-acting tower (searchlight) adds no cover.
func test_pick_is_the_first_max_cover_candidate() -> void:
	var sim := _fork(REVERT)
	var drv := SimDriver.for_sim(sim)
	var want := _pick(sim, 2)
	assert_that(Placement.barricade_cell(drv, 2)).is_equal(want)
	assert_that(Placement.barricade_cell(drv, 2, {})).is_equal(want)
	# Preconditions: the first acceptable candidate has less cover than the pick, and a
	# later candidate ties the pick (so "first" and "last max" both differ from the rule).
	var first := Vector2i(-1, -1)
	var ties := 0
	for c in sim.planned_route_cells():
		if sim.can_build_barricade(c) != R.OK:
			continue
		if first.x < 0:
			first = c
		if _cover(sim, c) == _cover(sim, want):
			ties += 1
	assert_int(_cover(sim, first)).is_less(_cover(sim, want))
	assert_int(ties).is_greater(1)
	for c in sim.planned_route_cells():
		assert_int(Placement.cover(drv, c)).override_failure_message("cover %s" % c) \
			.is_equal(_cover(sim, c))
	# A searchlight (no damage: not acting) next to the pick adds no cover.
	var n := Placement.cover(drv, want)
	var light := Vector2i(0, 5)
	assert_float(sim.config.map.grid.distance(light, want)) \
		.is_less_equal(sim.config.towers["searchlight"].levels[0].range_cells)
	assert_int(drv.issue("build", ["searchlight", light])).is_equal(R.OK)
	assert_object(drv.board_snapshot().tower_at(light)).is_not_null()
	assert_int(Placement.cover(drv, want)).is_equal(n)


## §2.2: below barricade_min_cover nothing is picked and nothing built.
func test_nothing_below_min_cover() -> void:
	var sim := _fork(REVERT)
	var drv := SimDriver.for_sim(sim)
	var top := _cover(sim, _pick(sim, 0))
	assert_int(top).is_greater_equal(2)
	assert_that(Placement.barricade_cell(drv, top)).is_equal(_pick(sim, top))
	assert_that(Placement.barricade_cell(drv, top + 1)).is_equal(Vector2i(-1, -1))
	var st := _policy(sim.config, {"barricade_max": 3, "barricade_min_cover": top + 1})
	st.day_barricades(drv)
	assert_array(sim.drain_events()).is_empty()
	assert_int(sim.state.gold).is_equal(100000)


# --- repair ------------------------------------------------------------------------------------

## §2.1: a damaged barricade is repaired to full before the day's build.
func test_repair_comes_before_the_build() -> void:
	var sim := _fork(BREACH)
	var b := put_barricade(sim, Vector2i(9, 3))
	b.hp = b.max_hp / 2.0
	sim.drain_events()
	var st := _policy(sim.config, {"barricade_max": 3})
	st.day_barricades(SimDriver.for_sim(sim))
	var ev := sim.drain_events()
	assert_float(b.hp).is_equal(b.max_hp)
	var rep := _first_index(ev, [T.BARRICADE_REPAIRED])
	var built := _first_index(ev, [T.BARRICADE_BUILT])
	assert_int(rep).is_greater_equal(0)
	assert_int(built).is_greater(rep)


## §2.1: without gold the repair is refused: no error, nothing built (no gold either).
func test_a_refused_repair_is_harmless() -> void:
	var sim := _fork(BREACH)
	var b := put_barricade(sim, Vector2i(9, 3))
	b.hp = b.max_hp / 2.0
	sim.state.gold = 0
	sim.drain_events()
	var st := _policy(sim.config, {"barricade_max": 3})
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(sim.drain_events()).is_empty()
	assert_float(b.hp).is_equal(b.max_hp / 2.0)


# --- revert ------------------------------------------------------------------------------------

## §2.3: a build that detours the next wave onto less fire is removed the same day, gold
## unchanged (same-day refund 1.0), routes back to before, nothing more built that day.
func test_a_fire_lowering_detour_is_reverted_the_same_day() -> void:
	var sim := _fork(REVERT)
	var want := _pick(sim, 2)
	assert_array(short_cells()).contains([want])  # on the short branch: blocking it detours
	assert_int(_fire(sim, long_cells())).is_less(_fire(sim, short_cells()))  # precondition
	var st := _policy(sim.config, {"barricade_max": 3})
	st.day_barricades(SimDriver.for_sim(sim))
	var ev := sim.drain_events()
	assert_array(_cells_of(ev, T.BARRICADE_BUILT)).is_equal([want])
	assert_array(_cells_of(ev, T.BARRICADE_REMOVED)).is_equal([want])
	assert_int(_first_index(ev, [T.BARRICADE_REMOVED])) \
		.is_greater(_first_index(ev, [T.BARRICADE_BUILT]))
	assert_int(sim.state.gold).is_equal(100000)
	assert_int(sim.state.barricades.size()).is_equal(0)
	assert_array(next_cells(sim)).is_equal(short_cells())
	assert_int(st.barricades_built).is_equal(1)
	assert_int(st.barricades_reverted).is_equal(1)


## §2.3 (S13): a reverted cell is never tried again in the run; the next build takes the
## best of the other candidates.
func test_a_reverted_cell_is_skipped_later() -> void:
	var sim := _fork(REVERT)
	var first := _pick(sim, 2)
	var st := _policy(sim.config, {"barricade_max": 3})
	var drv := SimDriver.for_sim(sim)
	st.day_barricades(drv)
	sim.drain_events()
	assert_int(st.barricades_reverted).is_equal(1)
	var second := _pick(sim, 2, {first: true})
	assert_int(second.x).is_greater_equal(0)
	assert_that(second).is_not_equal(first)
	assert_that(_pick(sim, 2)).is_equal(first)  # precondition: without the skip, first again
	st.day_barricades(drv)
	assert_array(_cells_of(sim.drain_events(), T.BARRICADE_BUILT)).is_equal([second])
	assert_int(st.barricades_built).is_equal(2)


## §2.3: a detour that raises the fire is kept.
func test_a_fire_raising_detour_is_kept() -> void:
	var sim := _fork(LOOP)
	var want := _pick(sim, 2)
	assert_array(short_cells()).contains([want])
	assert_int(_fire(sim, long_cells())).is_greater_equal(_fire(sim, short_cells()))
	var st := _policy(sim.config, {"barricade_max": 3})
	st.day_barricades(SimDriver.for_sim(sim))
	var ev := sim.drain_events()
	assert_array(_cells_of(ev, T.BARRICADE_BUILT)).is_equal([want])
	assert_array(of_type(ev, T.BARRICADE_REMOVED)).is_empty()
	assert_array(next_cells(sim)).is_equal(long_cells())  # the detour happened
	assert_object(barricade_on(sim, want)).is_not_null()
	assert_int(st.barricades_reverted).is_equal(0)


# --- act ------------------------------------------------------------------------------------

## §2 / Q2: in act(), with build_first towers standing at the start of the day, one
## barricade is built before any tower purchase.
func test_act_runs_the_policy_before_purchases() -> void:
	var sim := _fork(BREACH + FAR)
	var st := _policy(sim.config, {"barricade_max": 3})
	assert_int(sim.state.towers.size()).is_equal(st.table.build_first)
	sim.state.gold = 400
	st.act(SimDriver.for_sim(sim), STRAT, 0, {})
	var ev := sim.drain_events()
	assert_int(of_type(ev, T.BARRICADE_BUILT).size()).is_equal(1)
	var buy := _first_index(ev, [T.TOWER_BUILT, T.TOWER_UPGRADED, T.LIGHTHOUSE_UPGRADED])
	assert_int(buy).is_greater_equal(0)  # precondition: the day bought something
	assert_int(_first_index(ev, [T.BARRICADE_BUILT])).is_less(buy)


## §2 / Q2: below build_first towers at the start of the day the policy does not run, even
## when the day's purchases reach build_first.
func test_act_skips_the_policy_below_build_first() -> void:
	var sim := _fork(BREACH + [FAR[0]])
	var st := _policy(sim.config, {"barricade_max": 3})
	assert_int(sim.state.towers.size()).is_equal(st.table.build_first - 1)
	sim.state.gold = 400
	st.act(SimDriver.for_sim(sim), STRAT, 0, {})
	var ev := sim.drain_events()
	assert_array(of_type(ev, T.BARRICADE_BUILT)).is_empty()
	assert_int(sim.state.towers.size()).is_greater_equal(st.table.build_first)  # precondition


# --- full runs ----------------------------------------------------------------------------------

## A bot harness on `cfg` (constructor skipped), capped at CAP ticks, playing `table`.
func _bot(cfg: GameConfig, table: Table) -> Object:
	if _bot_script == null:
		var src := FileAccess.get_file_as_string("res://tools/bot_runs.gd")
		assert_bool(src.contains("func _init() -> void:")).is_true()
		_bot_script = GDScript.new()
		_bot_script.source_code = src.replace("func _init() -> void:", "func _unused_init() -> void:")
		assert_int(_bot_script.reload()).is_equal(OK)
	var b: Object = _bot_script.new()
	_bots.append(b)
	b.set("_cfg", cfg)
	b.set("_max_ticks", CAP)
	b.set("_table", table)
	return b


func _data() -> GameConfig:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


## §2/§3: on the shipped data (barricades on) a full run with the shipped table has no
## barricade event nor barricade gold; with barricade_max 3 the same run builds some.
func test_shipped_table_full_run_has_no_barricade_events() -> void:
	var cfg := _data()
	assert_bool(cfg.barricades_on()).is_true()
	var off: Dictionary = _bot(cfg, Table.default()).call("_play", STRAT, 1000)
	for k: String in ["BARRICADE_BUILT", "BARRICADE_REPAIRED", "BARRICADE_REMOVED",
			"BARRICADE_BROKEN"]:
		assert_int(int(off["events"][k])).override_failure_message(k).is_equal(0)
	for k: String in off["event_deltas"]:
		assert_bool(k.contains("barricade")).override_failure_message(k).is_false()
	var on: Dictionary = _bot(cfg, _table({"barricade_max": 3})).call("_play", STRAT, 1000)
	assert_int(int(on["events"]["BARRICADE_BUILT"])).is_greater(0)


## bot_runs.gd: the policy's counters and skip set are reset at the start of every run.
func test_policy_counters_reset_per_run() -> void:
	var cfg := _data()
	var table := _table({"barricade_max": 3})
	var fresh := _bot(cfg, table)
	fresh.call("_play", STRAT, 1000)
	var want_built: int = fresh.call("_policy").barricades_built
	assert_int(want_built).is_greater(0)
	var b := _bot(cfg, table)
	var pol: Strategies = b.call("_policy")
	pol.barricades_built = 999
	pol.barricades_reverted = 999
	pol.barricades_skip = {Vector2i(99, 99): true}
	b.call("_play", STRAT, 1000)
	assert_int(pol.barricades_built).is_equal(want_built)
	assert_int(pol.barricades_reverted).is_equal(fresh.call("_policy").barricades_reverted)
	assert_bool(pol.barricades_skip.has(Vector2i(99, 99))).is_false()
