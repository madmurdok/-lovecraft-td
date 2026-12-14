class_name BotFloodDamTest
extends FloodTestBase
## LT-247 (docs/design/LT-247-flood-aware-bot-barricades.md §2, §2.4, §4): the flood-aware bot
## barricade ("dam") on fixture v3_flood, whose level-2 flood fills the lane (18..24, 4):
## a barricade on DAM (21,4) keeps (18..21, 4) dry (saved 4, the forecast shrinks to AT_DAM);
## a barricade on a shoal cell (22..24, 4) keeps only itself dry (saved 1). Expected sets are
## hand-derived from the fixture, as in flood_level_test.gd. Route fire is off (min cover 99).
##
## Behaviours -> tests:
##   B1  test_flood_eve_builds_exactly_the_best_saved_cell
##   B2  test_barricade_flood_0_and_the_shipped_table_build_nothing
##   B3  test_dam_levels_0_builds_nothing
##   B4  test_preview_query_is_the_what_if_forecast_and_pure
##   B5  test_full_cap_swaps_the_fire_barricade_for_the_dam
##   B6  test_dam_stays_while_flooding_and_is_removed_on_the_first_dry_day
##   B7  test_run_reports_dams_built_and_flood_cells
##   (deviation) test_a_dam_destroyed_at_night_is_dropped_from_the_record

const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const V3_FLOOD := "res://tests/fixtures/maps/v3_flood"
const FLOOD_L2: Array[Vector2i] = [Vector2i(18, 4), Vector2i(19, 4),
	Vector2i(20, 4), Vector2i(21, 4), Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const DAM := Vector2i(21, 4)
const BEHIND_DAM: Array[Vector2i] = [Vector2i(18, 4), Vector2i(19, 4), Vector2i(20, 4)]
const AT_DAM: Array[Vector2i] = [Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const SHOAL := Vector2i(22, 4)
const FIRE := Vector2i(19, 4)  ## a stand-in route-fire barricade (not a dam)
const COVER_OFF := {"barricade_min_cover": 99}

var _bot_script: GDScript
var _bots: Array[Object] = []


func after_test() -> void:
	for b in _bots:
		if is_instance_valid(b):
			b.free()
	_bots.clear()


func _cfg(level := 2, dam_levels := 1) -> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		write_file(dir, MAP, FileAccess.get_file_as_string(V3_FLOOD.path_join(MAP)))
		edit(dir, ECON, func(root: Dictionary) -> void: root["lighthouse"]["hp"] = 100000)
		dark_beam(dir)
		write_file(dir, "barricades.json", JSON.stringify(
			{"enabled": true, "floor_cells": 6, "dam_levels": dam_levels}))
		var w1 := {"groups": one_hybrid(), "side": "sea", "flood":
			{"level": level, "deep_ones": 0, "at_s": 0.0, "rise_s": 1.0, "fall_s": 1.0}}
		write_file(dir, "waves.json", JSON.stringify({"build_phase_seconds": 1.0,
			"waves": [w1, {"groups": one_hybrid(), "side": "sea"}]}, "  ")))
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


## A v3_flood sim in BUILD with the level-2 forecast, gold 100000.
func _sim(dam_levels := 1) -> Simulation:
	var sim := fsim(_cfg(2, dam_levels))
	sim.state.gold = 100000
	return sim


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


func _dam_tunables(extra := {}) -> Dictionary:
	var t := {"barricade_max": 3, "barricade_flood": 1}
	t.merge(COVER_OFF)
	t.merge(extra, true)
	return t


func _cells(sim: Simulation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for b in sim.state.barricades:
		out.append(b.cell)
	return out


func _id_at(sim: Simulation, c: Vector2i) -> int:
	for b in sim.state.barricades:
		if b.cell == c:
			return b.id
	return -1


func _assert_set(got: Array[Vector2i], want: Array[Vector2i], what: String) -> void:
	assert_array(got).override_failure_message("%s: got %s" % [what, str(got)]) \
		.contains_exactly_in_any_order(want)


## From a BUILD with a level flood to the next BUILD (the flood is over): calls the wave,
## kills what spawns, as flood_level_test.gd's snapshot test does.
func _to_next_day(sim: Simulation) -> void:
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	run(sim, 2)
	run_to(sim, 150)
	for _i in 40:
		if sim.state.phase == SimEnums.Phase.BUILD:
			break
		kill_real(sim)
		run(sim, 30)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.snapshot().flood_level).is_equal(0)


# --- B1 ------------------------------------------------------------------------------------

func test_flood_eve_builds_exactly_the_best_saved_cell() -> void:
	var sim := _sim()
	_assert_set(sim.flood_preview(), FLOOD_L2, "forecast before")
	var st := _policy(sim.config, _dam_tunables())
	st.day_barricades(SimDriver.for_sim(sim))
	_assert_set(_cells(sim), [DAM], "barricades")
	_assert_set(sim.flood_preview(), AT_DAM, "forecast after: BEHIND_DAM and DAM left")
	assert_int(st.dams_built).is_equal(1)
	assert_bool(st.dam_cells.has(DAM)).is_true()
	assert_bool(st.barricades_skip.has(DAM)).is_false()
	# a second dam allowed: nothing qualifies (a shoal cell keeps only itself, saved 1 < 2)
	var st2 := _policy(sim.config, _dam_tunables({"barricade_flood": 2}))
	st2.day_barricades(SimDriver.for_sim(sim))
	_assert_set(_cells(sim), [DAM], "barricades, second dam allowed")
	assert_int(st2.dams_built).is_equal(0)


# --- B2 ------------------------------------------------------------------------------------

func test_barricade_flood_0_and_the_shipped_table_build_nothing() -> void:
	var sim := _sim()
	var st := _policy(sim.config, _dam_tunables({"barricade_flood": 0}))
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(_cells(sim)).is_empty()
	assert_int(st.dams_built).is_equal(0)
	# the shipped table has no barricade_max either; with only barricade_max 3 (flood unset,
	# so the optional default) the dam rule stays off too
	assert_int(Table.default().barricade_flood).is_equal(0)
	assert_int(_table({"barricade_max": 3}).barricade_flood).is_equal(0)
	var st2 := _policy(sim.config, {"barricade_max": 3, "barricade_min_cover": 99})
	st2.day_barricades(SimDriver.for_sim(sim))
	assert_array(_cells(sim)).is_empty()
	assert_int(st2.dams_built).is_equal(0)


# --- B3 ------------------------------------------------------------------------------------

func test_dam_levels_0_builds_nothing() -> void:
	var sim := _sim(0)
	_assert_set(sim.flood_preview(), FLOOD_L2, "forecast before")
	assert_int(_table().barricade_flood_min).is_equal(2)
	var st := _policy(sim.config, _dam_tunables())
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(_cells(sim)).is_empty()
	assert_int(st.dams_built).is_equal(0)


# --- B4 ------------------------------------------------------------------------------------

func test_preview_query_is_the_what_if_forecast_and_pure() -> void:
	var sim := _sim()
	var drv := SimDriver.for_sim(sim)
	var forecast := sim.flood_preview()
	var gold := sim.state.gold
	var log_size := sim.state.command_log.size()
	_assert_set(sim.flood_preview_if_barricade(DAM), AT_DAM, "query at DAM")
	_assert_set(drv.flood_preview_if_barricade(DAM), AT_DAM, "driver query at DAM")
	# a shoal barricade keeps only itself dry
	var shoal_want: Array[Vector2i] = []
	for c in FLOOD_L2:
		if c != SHOAL:
			shoal_want.append(c)
	_assert_set(sim.flood_preview_if_barricade(SHOAL), shoal_want, "query at a shoal cell")
	# pure: nothing moved
	_assert_set(sim.flood_preview(), FLOOD_L2, "forecast unchanged")
	assert_array(sim.flood_preview()).is_equal(forecast)
	assert_array(sim.state.barricades).is_empty()
	assert_int(sim.state.gold).is_equal(gold)
	assert_int(sim.state.command_log.size()).is_equal(log_size)
	# a real barricade then shows in the next what-if as standing
	assert_int(sim.build_barricade(DAM)).is_equal(SimCommand.CommandResult.OK)
	_assert_set(sim.flood_preview_if_barricade(SHOAL), AT_DAM.filter(func(c: Vector2i) -> bool:
		return c != SHOAL), "what-if with the standing dam plus a shoal cell")
	# outside BUILD the query answers nothing
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	run(sim, 2)
	assert_array(sim.flood_preview_if_barricade(SHOAL)).is_empty()


# --- B5 ------------------------------------------------------------------------------------

func test_full_cap_swaps_the_fire_barricade_for_the_dam() -> void:
	var sim := _sim()
	assert_int(sim.build_barricade(FIRE)).is_equal(SimCommand.CommandResult.OK)
	var st := _policy(sim.config, _dam_tunables({"barricade_max": 1}))
	st.day_barricades(SimDriver.for_sim(sim))
	_assert_set(_cells(sim), [DAM], "the fire barricade swapped for the dam")
	assert_int(st.dams_built).is_equal(1)
	assert_bool(st.dam_cells.has(DAM)).is_true()
	# without the gold for a new barricade nothing is removed
	var poor := _sim()
	assert_int(poor.build_barricade(FIRE)).is_equal(SimCommand.CommandResult.OK)
	poor.state.gold = 0
	var st2 := _policy(poor.config, _dam_tunables({"barricade_max": 1}))
	st2.day_barricades(SimDriver.for_sim(poor))
	_assert_set(_cells(poor), [FIRE], "poor: the fire barricade stays")
	assert_int(st2.dams_built).is_equal(0)


# --- B6 ------------------------------------------------------------------------------------

func test_dam_stays_while_flooding_and_is_removed_on_the_first_dry_day() -> void:
	# a SimDriver caches its snapshot: a fresh one after every direct sim step or command
	var sim := _sim()
	var st := _policy(sim.config, _dam_tunables())
	st.day_barricades(SimDriver.for_sim(sim))
	_assert_set(_cells(sim), [DAM], "built")
	# the next day still floods: the dam is kept, nothing is rebuilt
	st.day_barricades(SimDriver.for_sim(sim))
	_assert_set(_cells(sim), [DAM], "kept while the next wave floods")
	assert_int(st.dams_built).is_equal(1)
	assert_bool(st.barricades_skip.is_empty()).is_true()
	_to_next_day(sim)
	_assert_set(_cells(sim), [DAM], "survived the night")
	var gold := sim.state.gold
	st.day_barricades(SimDriver.for_sim(sim))
	assert_array(_cells(sim)).is_empty()
	assert_bool(st.dam_cells.is_empty()).is_true()
	assert_int(sim.state.gold).is_greater(gold)  # the refund


## Deviation: a dam destroyed at night is forgotten, so a later barricade on its cell is not
## taken for a dam (and not removed by the dry-day step).
func test_a_dam_destroyed_at_night_is_dropped_from_the_record() -> void:
	var sim := _sim()
	var st := _policy(sim.config, _dam_tunables())
	st.day_barricades(SimDriver.for_sim(sim))
	assert_bool(st.dam_cells.has(DAM)).is_true()
	# the dam is gone (stand-in for a night breach); the next day is dry
	assert_int(sim.remove_barricade(_id_at(sim, DAM))).is_equal(SimCommand.CommandResult.OK)
	_to_next_day(sim)
	st.day_barricades(SimDriver.for_sim(sim))  # the dawn: the record is pruned
	assert_bool(st.dam_cells.is_empty()).is_true()
	assert_int(sim.build_barricade(DAM)).is_equal(SimCommand.CommandResult.OK)
	st.day_barricades(SimDriver.for_sim(sim))
	_assert_set(_cells(sim), [DAM], "a plain barricade on the old dam cell stays")
	assert_bool(st.dam_cells.is_empty()).is_true()


# --- B7 ------------------------------------------------------------------------------------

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
	b.set("_max_ticks", 6 * 60 * 30)
	b.set("_table", table)
	return b


func test_run_reports_dams_built_and_flood_cells() -> void:
	var tun := _dam_tunables({"build_first": 0})
	var on: Dictionary = _bot(_cfg(), _table(tun)).call("_play", "mundane", 1)
	var tun0 := _dam_tunables({"build_first": 0, "barricade_flood": 0})
	var off: Dictionary = _bot(_cfg(), _table(tun0)).call("_play", "mundane", 1)
	assert_int(int(off["dams_built"])).is_equal(0)
	assert_int(int(off["flood_cells"])).is_equal(FLOOD_L2.size())
	assert_int(int(on["dams_built"])).is_equal(1)
	assert_int(int(on["flood_cells"])).is_equal(AT_DAM.size())
