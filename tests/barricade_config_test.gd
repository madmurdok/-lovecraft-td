class_name BarricadeConfigTest
extends BarricadeTestBase
## LT-178: barricades.json and barricades off (docs/design/LT-176-barricades.md §1, §8.1;
## behaviours LT-176/S2 1-6). Expected values come from the spec's table, not from the code.
##
## Behaviour -> tests:
##   1 no file: every can_* NO_BARRICADES     test_without_the_file_every_command_answers_no_barricades
##   2 enabled false: parsed, still off      test_enabled_false_is_parsed_and_validated_but_off
##   3 bad file is a load error              test_bad_file_* (one per rule)
##   4 defaults, breach replaces the map     test_an_empty_file_takes_every_default,
##                                           test_a_given_breach_replaces_the_default_map
##   5 breach_dps = leak x factor            test_breach_dps_is_leak_damage_times_the_factor
##   6 the optional last registry row        test_barricades_json_is_the_optional_last_registry_row


func _load(barricades: Variant) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		if barricades is String:
			write_file(dir, BARRICADES, barricades)
		elif barricades != null:
			write_file(dir, BARRICADES, JSON.stringify(barricades)))


func _ok(barricades: Variant) -> GameConfig:
	var r := _load(barricades)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _every_command_refused(sim: Simulation, want: R) -> void:
	var m := sim.config.map
	for y in m.height:
		for x in m.width:
			assert_int(sim.can_build_barricade(Vector2i(x, y))) \
				.override_failure_message("cell %s" % Vector2i(x, y)).is_equal(want)
			assert_int(sim.build_barricade(Vector2i(x, y))).is_equal(want)
	for id in [0, 1, 2, sim.state.next_id]:
		assert_int(sim.can_repair_barricade(id)).is_equal(want)
		assert_int(sim.repair_barricade(id)).is_equal(want)
		assert_int(sim.can_remove_barricade(id)).is_equal(want)
		assert_int(sim.remove_barricade(id)).is_equal(want)
	assert_int(sim.state.barricades.size()).is_equal(0)
	assert_int(sim.state.command_log.size()).is_equal(0)


# --- 1, 2: off ---------------------------------------------------------------------------------

func test_without_the_file_every_command_answers_no_barricades() -> void:
	var sim := line_sim(null)
	assert_object(sim.config.barricades).is_null()
	assert_bool(sim.barricades_on()).is_false()
	sim.drain_events()
	_every_command_refused(sim, R.NO_BARRICADES)
	assert_int(sim.barricade_cap()).is_equal(0)
	assert_int(sim.barricade_cost()).is_equal(0)
	assert_array(sim.drain_events()).is_empty()
	var snap := sim.snapshot()
	assert_array(snap.barricades).is_empty()
	assert_int(snap.barricade_cap).is_equal(0)


func test_the_golden_config_has_barricades_off() -> void:
	var cfg := GoldenRuns.golden_config()
	assert_object(cfg.barricades).is_null()
	assert_bool(cfg.barricades_on()).is_false()


func test_enabled_false_is_parsed_and_validated_but_off() -> void:
	var cfg := _ok(fix({"enabled": false, "cost": 55}))
	assert_object(cfg.barricades).is_not_null()
	assert_int(cfg.barricades.cost).is_equal(55)
	assert_bool(cfg.barricades_on()).is_false()
	var sim := Simulation.new(cfg, SEED)
	sim.state.gold = 100000
	_every_command_refused(sim, R.NO_BARRICADES)
	assert_int(sim.barricade_cap()).is_equal(0)
	# still validated while off
	assert_rejected(_load(fix({"enabled": false, "cost": -1})), BARRICADES, "cost")


func test_the_outcome_wins_over_barricades_off() -> void:
	var sim := line_sim(null)
	sim.state.outcome = SimEnums.Outcome.LOST
	_every_command_refused(sim, R.OUTCOME_REACHED)


# --- 3: bad files --------------------------------------------------------------------------------

func test_bad_file_unknown_key() -> void:
	assert_rejected(_load(fix({"walls": 3})), BARRICADES, "walls")


func test_bad_file_breach_key_not_an_enemy_id() -> void:
	assert_rejected(_load(fix({"breach": {"default": 1.0, "kraken": 2.0}})), BARRICADES,
		"breach.kraken")


func test_bad_file_negative_numbers() -> void:
	for key: String in ["cost", "weight_cells", "water_weight_cells", "max_count",
			"per_lighthouse_level", "floor_cells"]:
		assert_rejected(_load(fix({key: -1})), BARRICADES, key)
	assert_rejected(_load(fix({"breach": {"hybrid": -0.5}})), BARRICADES, "breach.hybrid")
	assert_rejected(_load(fix({"breach": {"default": -1.0}})), BARRICADES, "breach.default")


func test_bad_file_hp_not_above_zero() -> void:
	assert_rejected(_load(fix({"hp": 0})), BARRICADES, "hp")
	assert_rejected(_load(fix({"hp": -5})), BARRICADES, "hp")


func test_bad_file_non_integer_counts() -> void:
	for key: String in ["cost", "weight_cells", "max_count", "floor_cells"]:
		assert_rejected(_load(fix({key: 1.5})), BARRICADES, key)


func test_bad_file_wrong_types() -> void:
	assert_rejected(_load(fix({"enabled": "yes"})), BARRICADES, "enabled")
	assert_rejected(_load(fix({"breach": [1, 2]})), BARRICADES, "breach")


func test_zero_values_are_allowed() -> void:
	var cfg := _ok(fix({"cost": 0, "weight_cells": 0, "max_count": 0, "floor_cells": 0,
		"per_lighthouse_level": 0, "water_weight_cells": 0, "breach": {"default": 0.0}}))
	assert_int(cfg.barricades.cost).is_equal(0)
	assert_float(cfg.barricades.breach_default).is_equal(0.0)


func test_dam_levels_parses_defaults_to_one_and_rejects_negative() -> void:  # LT-245
	assert_int(_ok(fix({})).barricades.dam_levels).is_equal(1)
	assert_int(_ok(fix({"dam_levels": 0})).barricades.dam_levels).is_equal(0)
	assert_int(_ok(fix({"dam_levels": 2})).barricades.dam_levels).is_equal(2)
	assert_rejected(_load(fix({"dam_levels": -1})), BARRICADES, "dam_levels")


# --- 4, 5: defaults and breach ---------------------------------------------------------------------

func test_an_empty_file_takes_every_default() -> void:
	var cfg := _ok({})
	var c := cfg.barricades
	assert_bool(cfg.barricades_on()).is_true()
	assert_int(c.cost).is_equal(40)
	assert_float(c.hp).is_equal(100.0)
	assert_int(c.weight_cells).is_equal(8)
	assert_int(c.water_weight_cells).is_equal(4)
	assert_int(c.max_count).is_equal(3)
	assert_int(c.per_lighthouse_level).is_equal(1)
	assert_int(c.floor_cells).is_equal(6)
	assert_float(c.breach_default).is_equal(1.0)
	assert_float(c.breach_dps(cfg.enemies["cultist"])).is_equal(1.0)
	assert_float(c.breach_dps(cfg.enemies["hybrid"])).is_equal(2.0)
	assert_float(c.breach_dps(cfg.enemies["shoggoth"])).is_equal(20.0)  # leak 5 x 4


func test_a_given_breach_replaces_the_default_map() -> void:
	var cfg := _ok({"breach": {"hybrid": 3.0}})
	var c := cfg.barricades
	assert_float(c.breach_default).is_equal(1.0)  # default absent keeps 1.0
	assert_float(c.breach_dps(cfg.enemies["hybrid"])).is_equal(3.0)
	# shoggoth is no longer listed: leak 5 x the default 1.0, not x 4
	assert_float(c.breach_dps(cfg.enemies["shoggoth"])).is_equal(5.0)
	assert_float(c.breach_dps(cfg.enemies["cultist"])).is_equal(1.0)


func test_breach_dps_is_leak_damage_times_the_factor() -> void:
	var cfg := _ok({"breach": {"default": 2.5, "night_gaunt": 0.5}})
	var c := cfg.barricades
	for id: String in cfg.enemies:
		var def: EnemyDef = cfg.enemies[id]
		var f := 0.5 if id == "night_gaunt" else 2.5
		assert_float(c.breach_dps(def)).override_failure_message(id) \
			.is_equal_approx(def.leak_damage * f, 1e-9)


# --- 6: registry -----------------------------------------------------------------------------------

func test_barricades_json_is_the_optional_last_registry_row() -> void:
	var rows := GameConfig.section_files()
	# LT-220: rooms.json is appended after it; barricades.json is the last row before it.
	var i := rows.size() - 2
	assert_str(rows[rows.size() - 1][0]).is_equal(GameConfig.ROOMS_FILE)
	assert_str(rows[i][0]).is_equal(BARRICADES)
	assert_bool(rows[i][1]).is_false()  # not required
	# absent is fine (behaviour 1); present and broken names the file
	assert_bool(_load(null).ok).is_true()
	var bad := _load("{ not json")
	assert_bool(bad.ok).is_false()
	assert_bool(has_error(bad, BARRICADES, "")).override_failure_message(
		"\n".join(bad.errors)).is_true()
