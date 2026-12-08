class_name SpitGeneratorTest
extends GdUnitTestSuite
## LT-229 (docs/design/LT-210-spit-map.md §1.1-§1.4, §3.1, §3.3, §5, §6): the spit generator.
## Written from the spec and the behaviour list, not from the code. Seeds 1-20 are generated
## once (before) and shared by the output tests. Old presets' digests are pinned in
## map_generator_test.gd (ONE_FRONT_DIGESTS, ATTEMPT0_DIGESTS) and two_front_layout_test.gd; here
## only the spit-independent proof that the spit branch leaves them alone.
##
## Controls (code revert -> failing test), described for the verify slice (file in brackets):
##  C1: _heights drowns only components that are wholly level 0 (old F2) -> test_heights_drown_
##      every_level_0_island_cell fails [spit_generator_test]; test_accepted_maps_hold_no_level_0_
##      island fails with it.
##  C2: _jetties starts the BFS at L instead of the outer path cells -> test_jetties_start_at_
##      the_outer_path_cells fails [spit_generator_test].
##  C3: ramp_level drops a level every 2 columns (steeper ramp) -> test_attempts_keep_the_slope_
##      to_one_level and test_ramp_level_defaults fail [spit_generator_test].
##  C4: GenMap.canonical() always appends "|H:" -> test_old_presets_keep_the_legacy_canonical
##      fails [spit_generator_test]; map_generator_test digests fail too [other file].
##  C5: REASON_ORDER back to C1..C9 -> test_reject_reasons_c10_to_c12_are_reported fails
##      [spit_generator_test].
##  C6: RouteField.build starts from the anchor only (goals = [m.lighthouse]) ->
##      test_routes_end_at_the_side_lighthouse_cell fails [spit_generator_test]; the
##      route_field_provider / flood tests in other files may fail as well.
##  C7: _terminals_two uses sea_x0 = lx + 1 on the spit -> test_sea_entries_stand_on_the_tip
##      fails [spit_generator_test].
##  C8: the `height < 7` rule removed from MapGenParams.check() -> test_check_rejects_a_spit_
##      board_that_is_too_small fails [spit_generator_test].

const T := GenMap.Terrain
const SEEDS := 20

var _p: MapGenParams
var _res: Array[MapGenerator.GenResult] = []
var _gen_ms := 0


func before() -> void:
	_p = MapGenParams.spit()
	var t0 := Time.get_ticks_msec()
	for s in range(1, SEEDS + 1):
		_res.append(MapGenerator.generate(s, _p))
	_gen_ms = Time.get_ticks_msec() - t0
	print("spit_generator_test: %d seeds generated in %d ms" % [SEEDS, _gen_ms])


func _txt(m: GenMap, x: int, y: int) -> Vector2i:
	return m.grid.cell_of_text(x, y)


# --- params ------------------------------------------------------------------------------------

func test_spit_preset_passes_check_and_round_trips_new_keys() -> void:
	var p := MapGenParams.spit()
	assert_array(p.check()).is_empty()
	assert_str(p.shape).is_equal("spit")
	assert_bool(p.is_spit()).is_true()
	assert_int(p.fronts).is_equal(2)
	assert_int(p.c7_l_cover).is_equal(0)
	assert_bool(MapGenParams.two_front().is_spit()).is_false()
	var d := p.to_dict()
	for key: String in ["shape", "oval_cx", "oval_cy", "oval_a", "oval_b", "oval_jitter",
			"sea_entry_from", "height_top", "ramp_flat", "ramp_step", "c10_margin"]:
		assert_bool(d.has(key)).override_failure_message("to_dict lacks " + key).is_true()
	var d2 := d.duplicate()
	d2["oval_cx"] = 17.5
	d2["oval_cy"] = 7.25
	d2["height_top"] = 5
	d2["c10_margin"] = 3
	var parsed := MapGenParams.from_dict(d2)
	assert_array(parsed["errors"]).is_empty()
	var q: MapGenParams = parsed["params"]
	assert_float(q.oval_cx).is_equal(17.5)
	assert_float(q.oval_cy).is_equal(7.25)
	assert_str(q.shape).is_equal("spit")
	assert_int(q.height_top).is_equal(5)
	assert_int(q.c10_margin).is_equal(3)
	assert_dict(q.to_dict()).is_equal(d2)


func test_check_rejects_bad_spit_knobs_and_accepts_old_presets() -> void:
	var cases := {
		"shape": {"shape": "disc"},
		"one front": {"fronts": 1},
		"square": {"grid_kind": "square"},
		"height_top 0": {"height_top": 0},
		"height_top 10": {"height_top": 10},
		"ramp_step": {"ramp_step": 2},
		"oval_jitter": {"oval_jitter": 8},
		"sea_entry_from": {"sea_entry_from": 40},
		"sea_entry_from 0": {"sea_entry_from": 0},
		"c10_margin": {"c10_margin": -1},
	}
	for name: String in cases:
		var parsed := MapGenParams.from_dict(cases[name], MapGenParams.spit())
		var errors: PackedStringArray = parsed["errors"]
		assert_object(parsed["params"]).override_failure_message(name + ": " + str(errors)) \
			.is_null()
		assert_bool(errors.size() > 0).override_failure_message(name).is_true()
	for p in [MapGenParams.p1_small(), MapGenParams.p1_large(), MapGenParams.two_front()]:
		assert_array(p.check()).is_empty()


func test_check_rejects_a_spit_board_that_is_too_small() -> void:
	var p := MapGenParams.spit()
	p.height = 6
	assert_str("; ".join(p.check())).contains("lighthouse footprint")
	p.height = 7
	assert_str("; ".join(p.check())).not_contains("lighthouse footprint")


func test_params_failing_the_footprint_rule_are_refused_by_generate() -> void:
	var p := MapGenParams.spit()
	p.height = 6
	var res := MapGenerator.generate(1, p)
	assert_object(res.map).is_null()
	assert_int(res.attempts).is_equal(0)
	assert_str(res.error).starts_with("params:")


# --- fixed pieces of the generator ---------------------------------------------------------------

func test_ramp_level_defaults() -> void:
	var p := MapGenParams.spit()
	var want := {29: 4, 32: 4, 33: 3, 37: 3, 38: 2, 42: 2, 43: 1, 47: 1, 48: 0, 56: 0, 60: 0}
	for x: int in want:
		assert_int(MapGenerator.ramp_level(p, x)).override_failure_message("x %d" % x) \
			.is_equal(want[x])


func test_spine_and_footprint_are_fixed() -> void:
	var m := GenMap.blank("hex", 57, 18)
	var l := MapGenerator._spit_spine(m)
	assert_vector(l).is_equal(_txt(m, 28, 8))
	assert_vector(m.lighthouse).is_equal(_txt(m, 28, 8))
	for xy: Array in [[28, 7], [28, 8], [29, 8], [28, 9]]:
		assert_int(m.kind_at(_txt(m, xy[0], xy[1]))).override_failure_message(str(xy)) \
			.is_equal(T.LIGHTHOUSE)
	for xy: Array in [[26, 8], [27, 8], [30, 8], [31, 8]]:
		assert_int(m.kind_at(_txt(m, xy[0], xy[1]))).override_failure_message(str(xy)) \
			.is_equal(T.CHANNEL)
	for y in 18:
		if y != 7 and y != 8 and y != 9:
			assert_int(m.kind_at(_txt(m, 28, y))).override_failure_message("spine y %d" % y) \
				.is_equal(T.ROCK)
	assert_int(m.kind_at(_txt(m, 27, 7))).is_equal(T.ROCK)  # band


## §1.2 step 6: the jetty BFS starts at the outer path cells. L itself is surrounded by the ROCK
## band, so a BFS from L finds nothing and no jetty is cut.
func test_jetties_start_at_the_outer_path_cells() -> void:
	var m := GenMap.blank("hex", 57, 18)
	MapGenerator._spit_spine(m)
	m.set_kind(_txt(m, 20, 8), T.CHANNEL)
	m.set_kind(_txt(m, 38, 8), T.CHANNEL)
	var adj := SegmentGraph.neighbour_table(m.grid)
	MapGenerator._jetties(m, adj, MapGenParams.spit())
	var walk := PackedByteArray()
	walk.resize(m.grid.cell_count())
	for c in m.grid.cells():
		walk[m.grid.index(c)] = 1 if m.kind_at(c) == T.CHANNEL else 0
	var west := WalkField.over(m.grid, _txt(m, 20, 8), walk, 1)
	var east := WalkField.over(m.grid, _txt(m, 38, 8), walk, 1)
	assert_bool(west.reaches(_txt(m, 26, 8))).override_failure_message("west jetty").is_true()
	assert_bool(east.reaches(_txt(m, 31, 8))).override_failure_message("east jetty").is_true()
	# the footprint stays: band ROCK, the four path cells CHANNEL, L cells LIGHTHOUSE
	assert_int(m.kind_at(_txt(m, 27, 7))).is_equal(T.ROCK)
	assert_int(m.kind_at(_txt(m, 28, 8))).is_equal(T.LIGHTHOUSE)


## §3.1/§3.3: every ISLAND cell at ground level 0 drowns, also inside a mixed component. A
## blank map is one ISLAND component, partly at level >= 1, partly at level 0.
func test_heights_drown_every_level_0_island_cell() -> void:
	var p := MapGenParams.spit()
	var m := GenMap.blank("hex", 57, 18)
	MapGenerator._spit_spine(m)
	var adj := SegmentGraph.neighbour_table(m.grid)
	var touch := MapGenerator._touch_table(adj)
	MapGenerator._heights(m, MapRng.new(7), p, touch)
	assert_int(m.levels.size()).is_equal(m.grid.cell_count())
	var kept := 0
	var drowned := 0
	for c in m.grid.cells():
		var i := m.grid.index(c)
		var t := m.grid.text_of(c)
		if m.terrain[i] == T.ISLAND:
			kept += 1
			assert_int(m.levels[i]).override_failure_message("ISLAND at level 0: %s" % t) \
				.is_greater(0)
		if m.terrain[i] == T.SEA:
			assert_int(m.levels[i]).is_equal(0)
		if t.x <= 28 and m.terrain[i] != T.SEA:
			assert_int(m.levels[i]).override_failure_message("west %s" % t).is_equal(p.height_top)
		if t.x >= 50 and m.terrain[i] != T.ROCK:
			drowned += 1
			assert_int(m.terrain[i]).override_failure_message("east %s" % t).is_equal(T.SEA)
	assert_int(kept).is_greater(0)
	assert_int(drowned).is_greater(0)


# --- the 20 seeds -------------------------------------------------------------------------------

func test_20_seeds_generate_within_the_cap_and_pass_c10_to_c12() -> void:
	assert_int(_res.size()).is_equal(SEEDS)
	for i in SEEDS:
		var r := _res[i]
		var s := i + 1
		assert_object(r.map).override_failure_message("seed %d: %s" % [s, r.error]).is_not_null()
		assert_int(r.attempts).override_failure_message("seed %d attempts" % s) \
			.is_less_equal(_p.attempt_cap)
		assert_bool(r.report.passed).is_true()
		assert_array(r.report.reasons).override_failure_message("seed %d" % s).is_empty()
		assert_int(r.rejects.size()).is_equal(r.attempts - 1)
		var m := r.map
		# the check path again, and C10-C12 by their own functions
		var rep := MapGenerator.check(m, _p)
		assert_bool(rep.passed).override_failure_message("seed %d re-check" % s).is_true()
		assert_bool(rep.reasons.has("C10") or rep.reasons.has("C11") or rep.reasons.has("C12")) \
			.is_false()
		assert_array(Array(ChokepointMetric.c11_slope(m))).override_failure_message("C11 s%d" % s) \
			.is_empty()
		assert_array(Array(ChokepointMetric.c12_footprint(m, rep.routes, rep.sides))) \
			.override_failure_message("C12 s%d" % s).is_empty()
		assert_bool(rep.flood_table.size() > 0).override_failure_message("C10 table s%d" % s).is_true()
		for row: Array in rep.flood_table:
			assert_int(row[2]).override_failure_message("seed %d level %d" % [s, row[0]]) \
				.is_greater_equal(_p.floor_cells + _p.c10_margin)
		# v3 output that MapDef parses
		var d := m.to_map_dict()
		assert_int(d["version"]).is_equal(3)
		var errors: Array[String] = []
		assert_object(MapDef.parse_root(d, errors)).override_failure_message(
			"seed %d: %s" % [s, errors]).is_not_null()


func test_accepted_maps_hold_no_level_0_island_and_no_small_island() -> void:
	for i in SEEDS:
		var m := _res[i].map
		for c in m.grid.cells():
			if m.kind_at(c) == T.ISLAND:
				assert_int(m.level_at(c)).override_failure_message(
					"seed %d: ISLAND at level 0, %s" % [i + 1, m.grid.text_of(c)]).is_greater(0)
		for comp in MapGenerator._land_components(m):
			assert_int(comp.size()).override_failure_message("seed %d island" % (i + 1)) \
				.is_greater_equal(_p.island_min)


func test_accepted_maps_hold_the_slope_and_the_flat_plateau() -> void:
	for i in SEEDS:
		var m := _res[i].map
		assert_int(_max_step(m)).override_failure_message("seed %d" % (i + 1)).is_less_equal(1)
		assert_int(m.top_level()).is_equal(_p.height_top)
		for c in m.grid.cells():
			if m.kind_at(c) == T.SEA:
				assert_int(m.level_at(c)).is_equal(0)
			elif m.side_of(c) <= 0:
				assert_int(m.level_at(c)).is_equal(_p.height_top)


## The generator's own slope, without the metric to filter: attempt 0 of seeds 1-20 (maps that
## stopped early have no levels and are skipped; at least half must have them).
func test_attempts_keep_the_slope_to_one_level() -> void:
	var with_levels := 0
	for s in range(1, SEEDS + 1):
		var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), _p)
		if m.levels.is_empty():
			continue
		with_levels += 1
		assert_int(_max_step(m)).override_failure_message("seed %d attempt 0" % s) \
			.is_less_equal(1)
	assert_int(with_levels).is_greater_equal(SEEDS / 2)


## Largest level difference between two neighbouring non-SEA cells.
func _max_step(m: GenMap) -> int:
	var worst := 0
	for c in m.grid.cells():
		if m.kind_at(c) == T.SEA:
			continue
		for nb in m.grid.neighbours(c):
			if m.kind_at(nb) != T.SEA:
				worst = maxi(worst, absi(m.level_at(nb) - m.level_at(c)))
	return worst


func test_footprint_paths_are_channel_and_sea_entries_stand_on_the_tip() -> void:
	var lx := 28
	for i in SEEDS:
		var m := _res[i].map
		for xy: Array in [[26, 8], [27, 8], [30, 8], [31, 8]]:
			assert_int(m.kind_at(_txt(m, xy[0], xy[1]))).override_failure_message(
				"seed %d path %s" % [i + 1, xy]).is_equal(T.CHANNEL)
		var sea := 0
		var land := 0
		for e in m.entries:
			var t := m.grid.text_of(e)
			if m.side_of(e) > 0:
				sea += 1
				assert_int(t.x).override_failure_message("seed %d sea entry %s" % [i + 1, t]) \
					.is_greater_equal(lx + _p.sea_entry_from)
			else:
				land += 1
				assert_int(t.x).is_less(lx)
		assert_int(sea).is_greater(0)
		assert_int(land).is_greater(0)


func test_sea_entries_stand_on_the_tip() -> void:
	# a farther sea_entry_from moves the entries with it (same attempt seeds, any outcome)
	var p := MapGenParams.spit()
	p.sea_entry_from = 20
	var checked := 0
	for s in range(1, 9):
		var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
		for e in m.entries:
			if m.side_of(e) > 0:
				checked += 1
				assert_int(m.grid.text_of(e).x).is_greater_equal(28 + 20)
	assert_int(checked).is_greater(0)


# --- reject reasons --------------------------------------------------------------------------------

func test_reject_reasons_c10_to_c12_are_reported() -> void:
	var order := Array(MapGenerator.REASON_ORDER)
	assert_array(order.slice(order.size() - 4)).is_equal(["C9", "C10", "C11", "C12"])
	var r := MapGenerator.GenResult.new()
	r.rejects.append(PackedStringArray(["C10", "C11"]))
	r.rejects.append(PackedStringArray(["C12"]))
	r.rejects.append(PackedStringArray(["C11"]))
	var p := MapGenParams.spit()
	p.attempt_cap = 3
	assert_str(MapGenerator.cap_error(r, p, 5)) \
		.is_equal("attempt cap 3 reached (seed 5): C10 x1, C11 x2, C12 x1")


## A real run: a c10_margin no board can meet makes C10 the cap reason.
func test_a_c10_margin_that_cannot_be_met_hits_the_cap_with_c10_in_the_error() -> void:
	var p := MapGenParams.spit()
	p.c10_margin = 60
	p.attempt_cap = 3
	var res := MapGenerator.generate(1, p)
	assert_object(res.map).is_null()
	assert_int(res.attempts).is_equal(3)
	var with_c10 := 0
	for rj in res.rejects:
		if rj.has("C10"):
			with_c10 += 1
	assert_int(with_c10).is_greater(0)
	assert_str(res.error).contains("C10 x%d" % with_c10)


func test_a_raised_c10_margin_turns_a_pass_into_a_c10_fail() -> void:
	var m := _res[0].map
	var p := MapGenParams.spit()
	assert_bool(MapGenerator.check(m, p).passed).is_true()
	p.c10_margin = 60
	var rep := MapGenerator.check(m, p)
	assert_bool(rep.passed).is_false()
	assert_bool(rep.reasons.has("C10")).is_true()
	assert_bool(rep.reasons.has("C11")).is_false()


func test_c12_survives_sides_shorter_than_routes() -> void:
	var m := _res[0].map
	var rep := MapGenerator.check(m, _p)
	var none: Array[int] = []
	assert_array(Array(ChokepointMetric.c12_footprint(m, rep.routes, none))).is_empty()
	var routes: Array = rep.routes.duplicate()
	routes.append([] as Array[Vector2i])
	assert_array(Array(ChokepointMetric.c12_footprint(m, routes, none))).is_empty()


# --- routes to the goal set ---------------------------------------------------------------------

func test_routes_end_at_the_side_lighthouse_cell() -> void:
	for i in SEEDS:
		var m := _res[i].map
		var f := RouteField.build(m)
		var l_west := _txt(m, 28, 8)
		var l_east := _txt(m, 29, 8)
		assert_int(m.lighthouse_cells().size()).is_equal(4)
		for c in m.lighthouse_cells():
			assert_int(f.cost_at(c)).is_equal(0)
		for e in m.entries:
			var r := f.route(e)
			assert_bool(r.size() > 0).is_true()
			var want := l_east if m.side_of(e) > 0 else l_west
			assert_vector(r[r.size() - 1]).override_failure_message(
				"seed %d entry %s" % [i + 1, m.grid.text_of(e)]).is_equal(want)


func test_a_blocked_lighthouse_cell_is_not_walled() -> void:
	var m := _res[0].map
	var goal := _txt(m, 29, 8)
	var f := RouteField.build(m, [goal])
	assert_int(f.cost_at(goal)).is_equal(0)
	var g := _txt(m, 30, 8)  # a path cell: blocking it does wall it
	assert_bool(RouteField.build(m, [g]).reaches(g)).is_false()


## Without levels the goal set is the anchor alone: the field equals a WalkField.over(anchor).
func test_old_presets_route_field_equals_the_anchor_only_field() -> void:
	for name: String in ["small", "large", "two_front"]:
		var p := _old(name)
		for s in [1, 2, 3]:
			var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
			if m.layout_error != "" or m.lighthouse == GenMap.NO_CELL:
				continue
			assert_int(m.lighthouse_cells().size()).is_equal(1)
			var walk := PackedByteArray()
			walk.resize(m.grid.cell_count())
			for c in m.grid.cells():
				walk[m.grid.index(c)] = 1 if m.is_walkable(c) else 0
			var anchor := WalkField.over(m.grid, m.lighthouse, walk, SimTime.UNITS_PER_CELL)
			var f := RouteField.build(m)
			for c in m.grid.cells():
				assert_int(f.cost_at(c)).override_failure_message("%s %d %s" % [
					name, s, m.grid.text_of(c)]).is_equal(anchor.cost_at(c))


# --- old presets stay as they were -----------------------------------------------------------------

func _old(name: String) -> MapGenParams:
	match name:
		"small":
			return MapGenParams.p1_small()
		"large":
			return MapGenParams.p1_large()
	return MapGenParams.two_front()


## The spit branch must not touch rect maps: no levels, the legacy canonical text (no "|H:"),
## the digest = sha256 of it. The pinned digest values live in map_generator_test.gd
## (ONE_FRONT_DIGESTS, ATTEMPT0_DIGESTS) and two_front_layout_test.gd (ATTEMPT0_DIGESTS).
func test_old_presets_keep_the_legacy_canonical() -> void:
	for name: String in ["small", "large", "two_front"]:
		var p := _old(name)
		assert_str(p.shape).is_equal("rect")
		assert_bool(p.is_spit()).is_false()
		for s in [1, 2, 3]:
			var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
			var key := "%s seed %d" % [name, s]
			assert_bool(m.levels.is_empty()).override_failure_message(key).is_true()
			assert_str(m.canonical()).override_failure_message(key).not_contains("|H:")
			var parts := PackedStringArray()
			for c in m.entries:
				var t := m.grid.text_of(c)
				parts.append("%d,%d" % [t.x, t.y])
			var pocket := PackedStringArray()
			for c in m.pocket_cells():
				var t := m.grid.text_of(c)
				pocket.append("%d,%d" % [t.x, t.y])
			var legacy := "mapv2|%s|%dx%d|%s|E:%s|P:%s" % [m.grid.kind(), m.width, m.height,
				"\n".join(m.rows()), ";".join(parts), ";".join(pocket)]
			assert_str(m.canonical()).override_failure_message(key).is_equal(legacy)
			assert_str(m.digest()).is_equal(legacy.sha256_text())
			assert_int(m.to_map_dict()["version"]).is_equal(2)
	# and the spit does carry levels
	var sm := MapGenerator.attempt(MapRng.attempt_seed(1, 0), MapGenParams.spit())
	assert_str(sm.canonical()).contains("|H:")
