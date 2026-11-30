class_name LookCatalogTest
extends GdUnitTestSuite
## LT-104 §2, §4 pins 1, 3, 5, 6, 7: the look catalog without a board. With no override every
## look is the one derived from the attack mode (the built-in rows keep today's colours and
## caps); an override is used only on the levels whose mode its look draws; every enemy
## derives `enemy` (Q2: no built-in boss); validate and check_config name each problem.
## Tests that inject a table restore the shipped file with LookCatalog.use(null).

const FIXTURE := "res://tests/fixtures/looks/variant_looks.json"
const SLOTS := [[0, ""], [1, ""], [2, "a"], [2, "b"]]
const DUP_FILE := "looks_dup.json"

var _config: GameConfig


func before() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config


func after_test() -> void:
	LookCatalog.use(null)
	if FileAccess.file_exists(TestUserDir.path(DUP_FILE)):
		DirAccess.remove_absolute(TestUserDir.path(DUP_FILE))


# --- helpers -----------------------------------------------------------------------------

## A tower of def `id` at `slot` ([level, branch]); the catalog reads only def and stats.
func _tower(id: String, slot: Array) -> TowerRecord:
	var t := SimTower.new()
	t.def = _config.towers[id]
	t.level = slot[0]
	t.branch = slot[1]
	return TowerRecord.from_tower(t)


func _enemy(id: String) -> EnemyRecord:
	var e := EnemyRecord.new()  # LT-85: the catalog reads only def
	e.def = _config.enemies[id]
	return e


static func _fixture() -> Dictionary:
	var r := TextLoader.read_json(FIXTURE)
	return r["data"]


static func _has(errs: Array, part: String) -> bool:
	for e: String in errs:
		if e.contains(part):
			return true
	return false


func _assert_rejects(table: Variant, part: String) -> void:
	var errs := LookCatalog.validate(table)
	assert_bool(_has(errs, part)).override_failure_message(
		"%s: want an error containing '%s', got %s" % [JSON.stringify(table), part, errs]).is_true()


func _assert_accepts(table: Variant) -> void:
	var errs := LookCatalog.validate(table)
	assert_array(errs).override_failure_message("%s: %s" % [JSON.stringify(table), errs]) \
		.is_empty()


# --- 1, 7: no override = the derived look, today's colours -------------------------------

func test_the_shipped_file_is_valid_and_fits_the_shipped_config() -> void:
	LookCatalog.use(null)
	assert_array(LookCatalog.errors()).is_empty()
	assert_array(LookCatalog.check_config(_config)).is_empty()


func test_with_no_override_every_shipped_tower_slot_gets_its_derived_look() -> void:
	for table: Variant in [null, {}]:
		LookCatalog.use(table)
		var n := 0
		for id: String in _config.towers:
			for slot: Array in SLOTS:
				var t := _tower(id, slot)
				assert_str(Board.shot_kind(t)).override_failure_message("%s %s" % [id, slot]) \
					.is_equal(LookCatalog.derived_tower_look(t.stats))
				n += 1
		assert_int(n).is_equal(_config.towers.size() * 4)


func test_built_in_rows_keep_todays_colours_effects_areas_and_caps() -> void:
	LookCatalog.use({})
	var want := {
		"tracer": [Color(2.2, 2.0, 1.2), "tracer", ""],
		"harpoon": [Color(0.4, 1.3, 2.6), "harpoon", ""],
		"wave": [Color(1.8, 0.6, 2.4), "wave", ""],
		"shell": [Color(2.5, 0.8, 0.55), "shell", ""],
		"beam": [Color(1.5, 0.55, 2.7), "beam", ""],
		"dynamite": [Color(2.6, 1.4, 0.45), "dynamite", ""],
		"banish": [Color(2.0, 2.1, 2.6), "banish", ""],
		"aura": [EntityLayer.WARD_COLOR, "", "ward"],
		"searchlight": [EntityLayer.SEARCHLIGHT_COLOR, "", "searchlight"],
		"summon": [EntityLayer.SUMMON_COLOR, "", "summon_ring"],
	}
	for id: String in want:
		var row := LookCatalog.row(id)
		assert_that(EntityLayer.attack_color(id)).override_failure_message(id) \
			.is_equal(want[id][0])
		assert_str(row["fx"]).override_failure_message(id).is_equal(want[id][1])
		assert_str(row["area"]).override_failure_message(id).is_equal(want[id][2])
		assert_int(row["cap"]).override_failure_message(id).is_equal(FxLayer.MAX_FX_PER_TOWER)
	assert_that(EntityLayer.attack_color("no_such_look")).is_equal(Color.BLACK)
	assert_str(LookCatalog.row("no_such_look")["fx"]).is_empty()


# --- LT-137 P2: the leak red, P9: defaults byte-identical -----------------------------------

func test_the_leak_red_is_todays_literal() -> void:
	assert_that(BoardPalette.COLOR_LEAK).is_equal(Color(1, 0.1, 0.1))


func test_with_the_shipped_file_every_row_is_the_code_row_and_only_five_looks_have_an_accent() -> void:
	LookCatalog.use(null)
	var accents := {"wave": FxLayer.WAVE_FILL, "shell": FxLayer.SHELL_SMOKE,
		"beam": FxLayer.BEAM_CORE, "dynamite": FxLayer.DYN_SMOKE, "banish": FxLayer.BANISH_GHOST}
	var rows := LookCatalog.builtin()
	for id: String in rows:
		var row := LookCatalog.row(id) if id != "enemy" else LookCatalog.enemy_row(id)
		assert_that(row["color"]).override_failure_message(id).is_equal(rows[id]["color"])
		assert_bool(row.has("accent")).override_failure_message(id).is_equal(accents.has(id))
		if accents.has(id):
			assert_that(row["accent"]).override_failure_message(id).is_equal(accents[id])
			assert_that(LookCatalog.accent(id)).override_failure_message(id).is_equal(accents[id])
			assert_that(rows[id]["accent"]).override_failure_message(id).is_equal(accents[id])
		else:
			assert_that(LookCatalog.accent(id)).override_failure_message(id).is_equal(Color.BLACK)
	assert_float(LookCatalog.accent("wave").a).is_equal_approx(0.55, 0.0001)


# --- LT-137 P10, P11: looks.json recolours a built-in; a variant inherits it -------------------

func test_a_built_in_id_entry_recolours_that_row_and_builtin_keeps_the_code_colour() -> void:
	var code: Color = LookCatalog.builtin()["tracer"]["color"]
	assert_array(LookCatalog.use({"looks": {"tracer": {"color": [1, 0, 0]}}})).is_empty()
	assert_that(LookCatalog.row("tracer")["color"]).is_equal(Color(1, 0, 0))
	assert_that(LookCatalog.color("tracer")).is_equal(Color(1, 0, 0))
	assert_that(EntityLayer.attack_color("tracer")).is_equal(Color(1, 0, 0))
	assert_that(LookCatalog.builtin()["tracer"]["color"]).is_equal(code)
	assert_that(code).is_equal(Color(2.2, 2.0, 1.2))
	# The other rows are untouched, and the accent of a recoloured look can be set too.
	assert_that(LookCatalog.color("harpoon")).is_equal(Color(0.4, 1.3, 2.6))
	assert_array(LookCatalog.use({"looks": {"beam": {"accent": [0.1, 0.2, 0.3]}}})).is_empty()
	assert_that(LookCatalog.accent("beam")).is_equal(Color(0.1, 0.2, 0.3))
	assert_that(LookCatalog.color("beam")).is_equal(Color(1.5, 0.55, 2.7))
	assert_that(LookCatalog.builtin()["beam"]["accent"]).is_equal(FxLayer.BEAM_CORE)
	# Back to the code defaults.
	LookCatalog.use({})
	assert_that(LookCatalog.color("tracer")).is_equal(code)
	assert_that(LookCatalog.accent("beam")).is_equal(FxLayer.BEAM_CORE)


func test_a_variant_inherits_a_recoloured_base_and_keeps_its_own_colour() -> void:
	var table := {"looks": {
		"dynamite": {"color": [0.1, 0.2, 0.3], "accent": [0.4, 0.5, 0.6], "cap": 4},
		"inherits": {"base": "dynamite"},
		"own": {"base": "dynamite", "color": [0.9, 0.8, 0.7], "accent": [0.7, 0.6, 0.5]}}}
	assert_array(LookCatalog.use(table)).is_empty()
	var inh := LookCatalog.row("inherits")
	assert_that(inh["color"]).is_equal(Color(0.1, 0.2, 0.3))
	assert_that(inh["accent"]).is_equal(Color(0.4, 0.5, 0.6))
	assert_int(inh["cap"]).is_equal(4)
	var own := LookCatalog.row("own")
	assert_that(own["color"]).is_equal(Color(0.9, 0.8, 0.7))
	assert_that(own["accent"]).is_equal(Color(0.7, 0.6, 0.5))
	assert_int(own["cap"]).is_equal(4)


func test_accent_and_blast_accent_follow_the_tower_def_look() -> void:
	assert_array(LookCatalog.use({"looks": {
		"green_fuse": {"base": "dynamite", "accent": [0.9, 0.8, 0.7]}},
		"towers": {"dynamite_crew": "green_fuse"}})).is_empty()
	assert_that(LookCatalog.blast_accent("dynamite_crew")).is_equal(Color(0.9, 0.8, 0.7))
	assert_that(LookCatalog.blast_accent("rifleman")).is_equal(FxLayer.DYN_SMOKE)
	assert_that(LookCatalog.blast_accent("")).is_equal(FxLayer.DYN_SMOKE)
	assert_that(LookCatalog.accent("no_such_look")).is_equal(Color.BLACK)


# --- 3: Q2, every enemy derives `enemy` ----------------------------------------------------

func test_every_enemy_derives_the_enemy_look_a_boss_too() -> void:
	LookCatalog.use({})
	for id: String in _config.enemies:
		assert_str(LookCatalog.enemy_look(_enemy(id))).override_failure_message(id) \
			.is_equal("enemy")
	var boss := EnemyDef.new()
	boss.id = "probe_boss"
	boss.traits = {"boss": {}}
	assert_str(LookCatalog.derived_enemy_look(boss)).is_equal("enemy")
	var row := LookCatalog.enemy_row("enemy")
	assert_that(row["color"]).is_equal(EntityLayer.COLOR_ENEMY)
	assert_float(row["radius"]).is_equal(LookCatalog.ENEMY_RADIUS)
	assert_float(LookCatalog.ENEMY_RADIUS).is_equal(0.25)
	assert_bool(row["ring"]).is_false()
	assert_bool(LookCatalog.builtin().has("boss")).is_false()
	# A tower look id is no enemy look: the body falls back to `enemy`.
	assert_that(LookCatalog.enemy_row("tracer")["color"]).is_equal(EntityLayer.COLOR_ENEMY)


func test_an_enemy_override_applies_to_its_def_only() -> void:
	assert_array(LookCatalog.use(_fixture())).is_empty()
	assert_str(LookCatalog.enemy_look(_enemy("shoggoth"))).is_equal("big_body")
	assert_str(LookCatalog.enemy_look(_enemy("deep_one"))).is_equal("enemy")
	assert_str(LookCatalog.enemy_look(_enemy("cultist"))).is_equal("enemy")
	var row := LookCatalog.enemy_row("big_body")
	assert_that(row["color"]).is_equal(Color(0.4, 0.7, 0.9))
	assert_float(row["radius"]).is_equal_approx(0.4, 0.0001)
	assert_bool(row["ring"]).is_true()


# --- 1, 2: an override only where its look draws the level's mode (Q3) ---------------------

func test_an_override_is_used_on_the_levels_whose_mode_its_look_draws() -> void:
	assert_array(LookCatalog.use(_fixture())).is_empty()
	# Coast battery: L1, L2 and branch a fire single shots (tracer draws SINGLE); branch b
	# is a BLAST, which tracer cannot draw: the derived shell there.
	for slot: Array in [[0, ""], [1, ""], [2, "a"]]:
		assert_str(Board.shot_kind(_tower("coast_battery", slot))) \
			.override_failure_message(str(slot)).is_equal("tracer")
	assert_str(Board.shot_kind(_tower("coast_battery", [2, "b"]))).is_equal("shell")
	# Rifleman: its variant on every slot, the BURST branch included.
	for slot: Array in SLOTS:
		assert_str(Board.shot_kind(_tower("rifleman", slot))) \
			.override_failure_message(str(slot)).is_equal("pale_tracer")
	# A tower with no override keeps its derived look.
	assert_str(Board.shot_kind(_tower("harpooner", [0, ""]))).is_equal("harpoon")


func test_a_variant_copies_its_base_and_overrides_colour_and_cap_only() -> void:
	assert_array(LookCatalog.use(_fixture())).is_empty()
	var v := LookCatalog.row("pale_tracer")
	var b := LookCatalog.row("tracer")
	assert_that(v["color"]).is_equal(Color(1.2, 2.0, 2.4))
	assert_that(EntityLayer.attack_color("pale_tracer")).is_equal(Color(1.2, 2.0, 2.4))
	assert_int(v["cap"]).is_equal(3)
	for k: String in ["fx", "area", "modes", "marker", "kind"]:
		assert_that(v[k]).override_failure_message(k).is_equal(b[k])
	# The base row is not recoloured (Q4).
	assert_that(b["color"]).is_equal(LookCatalog.color("tracer"))
	assert_int(b["cap"]).is_equal(FxLayer.MAX_FX_PER_TOWER)
	assert_int(LookCatalog.row("wide_gate")["cap"]).is_equal(5)
	assert_that(LookCatalog.row("wide_gate")["color"]).is_equal(LookCatalog.color("banish"))
	assert_that(LookCatalog.row("violet_pack")["color"]).is_equal(Color(1.5, 0.4, 2.0, 0.9))


# --- 5: blast and ally colours from the tower def id ---------------------------------------

func test_blast_and_ally_colours_follow_the_tower_def_look() -> void:
	LookCatalog.use({})
	assert_that(LookCatalog.blast_color("dynamite_crew")).is_equal(LookCatalog.color("dynamite"))
	assert_that(LookCatalog.blast_color("")).is_equal(LookCatalog.color("dynamite"))
	assert_that(LookCatalog.ally_color("summoning_circle")).is_equal(EntityLayer.SUMMON_COLOR)
	assert_array(LookCatalog.use(_fixture())).is_empty()
	assert_that(LookCatalog.blast_color("dynamite_crew")).is_equal(Color(0.5, 2.0, 0.5))
	assert_that(LookCatalog.ally_color("summoning_circle")).is_equal(Color(1.5, 0.4, 2.0, 0.9))
	# An override that draws no FUSE / SUMMON leaves the built-in colour.
	assert_that(LookCatalog.blast_color("rifleman")).is_equal(LookCatalog.color("dynamite"))
	assert_that(LookCatalog.ally_color("rifleman")).is_equal(EntityLayer.SUMMON_COLOR)
	assert_that(LookCatalog.blast_color("no_such_tower")).is_equal(LookCatalog.color("dynamite"))


# --- 6: validate --------------------------------------------------------------------------

func test_validate_accepts_the_fixture_empty_sections_and_edge_values() -> void:
	_assert_accepts(_fixture())
	_assert_accepts({})
	_assert_accepts({"looks": {}, "towers": {}, "enemies": {}})
	_assert_accepts({"looks": {"a": {"base": "tracer", "cap": 1, "color": [0, 0, 0]},
		"b": {"base": "beam", "cap": 8, "color": [4, 4, 4, 4]},
		"c": {"base": "enemy", "radius": 0.15, "ring": false},
		"d": {"base": "enemy", "radius": 0.5}}})
	_assert_accepts({"towers": {"rifleman": "harpoon"}, "enemies": {"cultist": "enemy"}})


func test_validate_rejects_bad_roots_sections_and_bases() -> void:
	_assert_rejects([], "root must be an object")
	_assert_rejects({"look": {}}, "look: unknown section")
	_assert_rejects({"looks": []}, "looks: must be an object")
	_assert_rejects({"towers": "x"}, "towers: must be an object")
	_assert_rejects({"enemies": []}, "enemies: must be an object")
	_assert_rejects({"looks": {"tracer": {"base": "tracer"}}},
		"looks.tracer.base: a built-in look takes no base")
	_assert_rejects({"looks": {"x": 3}}, "looks.x: must be an object")
	_assert_rejects({"looks": {"x": {}}}, "looks.x.base: must be a built-in look id")
	_assert_rejects({"looks": {"x": {"base": "laser"}}}, "looks.x.base: must be a built-in")
	_assert_rejects({"looks": {"a": {"base": "tracer"}, "b": {"base": "a"}}},
		"looks.b.base: must be a built-in")


func test_validate_rejects_fields_that_do_not_fit_the_kind() -> void:
	_assert_rejects({"looks": {"x": {"base": "tracer", "radius": 0.3}}},
		"looks.x.radius: unknown field for a tower look")
	_assert_rejects({"looks": {"x": {"base": "enemy", "cap": 3}}},
		"looks.x.cap: unknown field for an enemy look")
	_assert_rejects({"looks": {"x": {"base": "tracer", "fx": "beam"}}},
		"looks.x.fx: unknown field for a tower look")


func test_validate_rejects_bad_colours_caps_radii_and_rings() -> void:
	var colour := "looks.x.color: must be [r, g, b] or [r, g, b, a]"
	var channel := "looks.x.color: each channel must be a number 0..4"
	for c: Variant in [[1, 2], [1, 2, 3, 4, 5], "red", {"r": 1}]:
		_assert_rejects({"looks": {"x": {"base": "tracer", "color": c}}}, colour)
	for c: Variant in [[1, 4.5, 1], [-0.1, 1, 1], ["a", 1, 1], [1, 1, 1, null]]:
		_assert_rejects({"looks": {"x": {"base": "tracer", "color": c}}}, channel)
	for cap: Variant in [0, 9, 2.5, "3", true]:
		_assert_rejects({"looks": {"x": {"base": "tracer", "cap": cap}}},
			"looks.x.cap: must be a whole number 1..8")
	for r: Variant in [0.1, 0.6, "0.3"]:
		_assert_rejects({"looks": {"x": {"base": "enemy", "radius": r}}}, "looks.x.radius: must be")
	_assert_rejects({"looks": {"x": {"base": "enemy", "ring": "yes"}}},
		"looks.x.ring: must be true or false")


func test_validate_rejects_assignments_to_unknown_or_wrong_kind_looks() -> void:
	_assert_rejects({"towers": {"rifleman": "laser"}}, "towers.rifleman: \"laser\" is not a look")
	_assert_rejects({"towers": {"rifleman": 3}}, "towers.rifleman: \"3\" is not a look")
	_assert_rejects({"towers": {"rifleman": "enemy"}}, "towers.rifleman: \"enemy\" is not a tower look")
	_assert_rejects({"enemies": {"cultist": "tracer"}},
		"enemies.cultist: \"tracer\" is not an enemy look")
	_assert_rejects({"looks": {"v": {"base": "enemy"}}, "towers": {"rifleman": "v"}},
		"towers.rifleman: \"v\" is not a tower look")
	# A variant with a bad base names no look.
	_assert_rejects({"looks": {"v": {"base": "laser"}}, "towers": {"rifleman": "v"}},
		"towers.rifleman: \"v\" is not a look")


func test_a_duplicate_key_in_a_looks_file_is_an_error() -> void:
	DirAccess.make_dir_recursive_absolute(TestUserDir.root())
	var path := TestUserDir.path(DUP_FILE)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string('{"towers": {"rifleman": "tracer", "rifleman": "harpoon"}}')
	f.close()
	var r := TextLoader.read_json(path)
	assert_bool(_has(r["errors"], "towers.rifleman: duplicate key")) \
		.override_failure_message(str(r["errors"])).is_true()


func test_an_invalid_injected_table_is_used_as_empty_and_null_reloads_the_file() -> void:
	var errs := LookCatalog.use({"towers": {"rifleman": "pale_tracer"}})
	assert_array(errs).is_not_empty()
	assert_array(LookCatalog.errors()).is_equal(errs)
	assert_str(Board.shot_kind(_tower("rifleman", [0, ""]))).is_equal("tracer")
	assert_array(LookCatalog.use(null)).is_empty()
	assert_array(LookCatalog.errors()).is_empty()


# --- 7: check_config ------------------------------------------------------------------------

func test_check_config_flags_unknown_ids_and_a_dead_override() -> void:
	assert_array(LookCatalog.use({"towers": {"ghost_tower": "tracer", "rifleman": "harpoon",
		"coast_battery": "wave", "harpooner": "harpoon"},
		"enemies": {"ghost": "enemy", "cultist": "enemy"}})).is_empty()
	var errs := LookCatalog.check_config(_config)
	assert_bool(_has(errs, "towers.ghost_tower: no such tower")).is_true()
	assert_bool(_has(errs, "towers.rifleman: look \"harpoon\" draws none of this tower's modes")) \
		.is_true()
	assert_bool(_has(errs, "enemies.ghost: no such enemy")).is_true()
	# Coast battery's branch b is a BLAST, which wave draws: a live override.
	assert_bool(_has(errs, "coast_battery")).override_failure_message(str(errs)).is_false()
	assert_bool(_has(errs, "harpooner")).is_false()
	assert_bool(_has(errs, "cultist")).is_false()
	assert_int(errs.size()).override_failure_message(str(errs)).is_equal(3)


func test_check_config_passes_the_fixture() -> void:
	assert_array(LookCatalog.use(_fixture())).is_empty()
	assert_array(LookCatalog.check_config(_config)).is_empty()


# --- LT-137 P13: validation of built-in recolours and accents ---------------------------------

func test_validate_accepts_built_in_recolours_and_accents_where_a_row_has_one() -> void:
	_assert_accepts({"looks": {"tracer": {"color": [1, 0, 0], "cap": 3},
		"wave": {"accent": [0.1, 0.2, 0.3]},
		"beam": {"accent": [0, 0, 0, 0.5]},
		"enemy": {"color": [0.4, 0.7, 0.9], "radius": 0.3},
		"v": {"base": "shell", "accent": [4, 4, 4, 4]}}})


func test_validate_rejects_an_accent_on_a_look_without_one_and_a_base_on_a_built_in() -> void:
	var table := {"looks": {"tracer": {"accent": [1, 0, 0]}}}
	_assert_rejects(table, "looks.tracer.accent: look tracer has no accent colour")
	_assert_rejects({"looks": {"v": {"base": "tracer", "accent": [1, 0, 0]}}},
		"looks.v.accent: look tracer has no accent colour")
	_assert_rejects({"looks": {"enemy": {"accent": [1, 0, 0]}}},
		"looks.enemy.accent: unknown field for an enemy look")
	_assert_rejects({"looks": {"beam": {"base": "beam"}}},
		"looks.beam.base: a built-in look takes no base")
	# Each problem is an error in use(), and the table then reads as {} (code defaults).
	assert_bool(_has(LookCatalog.use(table), "looks.tracer.accent")).is_true()
	assert_array(LookCatalog.errors()).is_not_empty()
	assert_bool(LookCatalog.row("tracer").has("accent")).is_false()
	assert_that(LookCatalog.color("tracer")).is_equal(Color(2.2, 2.0, 1.2))


func test_validate_rejects_a_bad_accent_value() -> void:
	_assert_rejects({"looks": {"beam": {"accent": [5, 0, 0]}}}, "looks.beam.accent")
	_assert_rejects({"looks": {"beam": {"accent": [1, 1]}}}, "looks.beam.accent")
	_assert_rejects({"looks": {"v": {"base": "wave", "accent": "red"}}}, "looks.v.accent")
	assert_bool(_has(LookCatalog.use({"looks": {"beam": {"accent": [5, 0, 0]}}}),
		"looks.beam.accent")).is_true()
	assert_that(LookCatalog.accent("beam")).is_equal(FxLayer.BEAM_CORE)  # {} in use
