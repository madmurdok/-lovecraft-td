class_name ExportMapTest
extends SimTestBase
## LT-182 §3 (docs/design/LT-182-bot-v2.md, owner answer Q5): tools/mapgen/export_map.gd
## writes a generated map as lab data files: <preset>_s<N>.map.json (GenMap.to_map_dict) and
## <preset>_s<N>.waves.json (the waves file with each group's route cycling the entry routes
## by its index in its wave). The shipped small seed 1 files load as a v2 config whose every
## entry route reaches L, and the exporter reproduces them byte for byte.

const Export := preload("res://tools/mapgen/export_map.gd")
const SCRIPT := "res://tools/mapgen/export_map.gd"
const MAPS := "res://tools/balance/maps/"
## LT-236: the waves every lab file was exported from (data/waves.json before spit_01 shipped
## level floods); the reproduction pins export from it, not from today's data.
const LAB_WAVES := "res://tests/fixtures/lab_waves_lt198.json"

var _out_dirs: Array[String] = []


func after_test() -> void:
	for d in _out_dirs:
		if not DirAccess.dir_exists_absolute(d):
			continue
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
		DirAccess.remove_absolute(d)
	_out_dirs.clear()


func _out_dir() -> String:
	var d := ProjectSettings.globalize_path("user://lt182_export_%d" % Time.get_ticks_usec())
	_out_dirs.append(d)
	return d


func _export(args: Array) -> Array:
	var out: Array = []
	# With an output array OS.execute runs the command through a shell, each argument wrapped
	# in double quotes, so a JSON argument's own quotes must be escaped to survive (LT-196).
	var quoted: Array = args.map(func(a: String) -> String: return a.replace('"', '\\"'))
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "-s", SCRIPT, "--"] + quoted, out, true)
	return [code, "\n".join(PackedStringArray(out))]


## Groups of each wave cycle the ids by their index in that wave (restarting per wave);
## nothing else changes, and whole numbers stay ints.
func test_cycle_routes_sets_route_by_group_index_per_wave() -> void:
	var waves: Dictionary = JSON.parse_string(JSON.stringify({"build_phase_seconds": 20, "waves": [
		{"groups": [{"type": "a", "count": 8, "interval": 1.2}, {"type": "b", "count": 4},
			{"type": "c", "count": 1}, {"type": "d", "count": 2, "delay": 12}]},
		{"groups": [{"type": "e", "count": 3, "route": "old"}]},
	]}))
	Export.cycle_routes(waves, PackedStringArray(["entry_1", "entry_2", "entry_3"]))
	var routes: Array = []
	for w: Dictionary in waves["waves"]:
		for g: Dictionary in w["groups"]:
			routes.append(g["route"])
	assert_array(routes).is_equal(["entry_1", "entry_2", "entry_3", "entry_1", "entry_1"])
	var g0: Dictionary = waves["waves"][0]["groups"][0]
	assert_int(typeof(g0["count"])).is_equal(TYPE_INT)
	assert_int(typeof(waves["build_phase_seconds"])).is_equal(TYPE_INT)
	assert_float(g0["interval"]).is_equal(1.2)
	assert_str(waves["waves"][0]["groups"][3]["type"]).is_equal("d")
	assert_int(waves["waves"][0]["groups"][3]["delay"]).is_equal(12)
	assert_int(waves["waves"][0]["groups"][0].size()).is_equal(4)  # type, count, interval, route


## One-front route ids are entry_1..n in entry order, the ids MapDef gives the same map; a
## two-front map MapDef rejects yields no ids.
func test_route_ids_follow_map_def() -> void:
	var res := MapGenerator.generate(1, MapGenParams.p1_small())
	assert_object(res.map).is_not_null()
	var ids := Export.route_ids(res.map)
	assert_int(ids.size()).is_equal(res.map.entries.size())
	var errors: Array[String] = []
	var def := MapDef.parse_root(res.map.to_map_dict(), errors)
	assert_array(errors).is_empty()
	assert_array(Array(ids)).is_equal(Array(def.route_ids))
	for i in ids.size():
		assert_str(ids[i]).is_equal("entry_%d" % (i + 1))
	var bad := GenMap.from_rows("square", ["S###L", "....."])
	bad.two_front = true
	assert_array(Array(Export.route_ids(bad))).is_empty()


## The shipped small_s1 files load as a v2 config (MapDef checks every entry reaches L):
## 3 entry routes; each route wave 1 plans ends at L.
func test_shipped_map_files_load_and_every_entry_reaches_l() -> void:
	var r := load_edited(func(dir: String) -> void:
		for f: String in ["map.json", "waves.json"]:
			write_file(dir, f, FileAccess.get_file_as_string(MAPS + "small_s1." + f)))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var cfg := r.config
	assert_int(cfg.map.version).is_equal(2)
	assert_array(Array(cfg.map.route_ids)).is_equal(["entry_1", "entry_2", "entry_3"])
	var sim := Simulation.new(cfg, 1)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	# Wave 1's groups cycle entry_1.. by group index, so it plans the first n entries.
	var n := mini(3, cfg.waves.waves[0].groups.size())
	var want: Array = ["entry_1", "entry_2", "entry_3"].slice(0, n)
	var ids: Array = []
	for rt: Dictionary in sim.planned_routes():
		ids.append(rt["id"])
		var cells: Array = rt["cells"]
		assert_int(cells.size()).is_greater(1)
		assert_that(cells[-1]).override_failure_message(rt["id"]).is_equal(cfg.map.lighthouse)
	assert_array(ids).is_equal(want)


## Re-running the exporter on small seed 1 reproduces the shipped files byte for byte; the
## one-front waves carry no wave "side" or "rift" though the input waves have both (LT-198 P2).
func test_exporter_reproduces_the_shipped_files() -> void:
	var dir := _out_dir()
	var got := _export(["--preset", "small", "--seed", "1", "--out", dir, "--waves", LAB_WAVES])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	for f: String in ["small_s1.map.json", "small_s1.waves.json"]:
		var want := FileAccess.get_file_as_bytes(MAPS + f)
		assert_int(want.size()).is_greater(0)
		assert_bool(FileAccess.get_file_as_bytes(dir.path_join(f)) == want) \
			.override_failure_message(f + " differs").is_true()
	var data := _parse(FileAccess.get_file_as_string(LAB_WAVES))["waves"] as Array
	assert_bool(data.any(func(w: Dictionary) -> bool: return w.has("side"))).is_true()
	assert_bool(data.any(func(w: Dictionary) -> bool: return w.has("rift"))).is_true()
	for w: Dictionary in _waves_at(dir.path_join("small_s1.waves.json")):
		assert_bool(w.has("side") or w.has("rift")).override_failure_message(str(w)).is_false()


## Bad arguments exit 2 and write nothing.
func test_bad_arguments_exit_2_and_write_nothing() -> void:
	var dir := _out_dir()
	for args: Array in [["--preset", "nosuch", "--seed", "1", "--out", dir],
			["--preset", "small", "--seed", "x", "--out", dir],
			["--preset", "small", "--out", dir]]:
		var got := _export(args)
		assert_int(got[0]).override_failure_message("%s\n%s" % [args, got[1]]).is_equal(2)
		assert_bool(DirAccess.dir_exists_absolute(dir) and DirAccess.get_files_at(dir).size() > 0) \
			.is_false()


## LT-236: the default waves have level floods; a preset whose map has no heights cannot load
## them, so the export exits 2 with a message naming --waves and writes nothing.
func test_level_flood_waves_on_a_map_without_heights_exit_2_and_write_nothing() -> void:
	var dir := _out_dir()
	var got := _export(["--preset", "small", "--seed", "1", "--out", dir])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(2)
	assert_bool(str(got[1]).contains("--waves")).override_failure_message(got[1]).is_true()
	assert_bool(DirAccess.dir_exists_absolute(dir) and DirAccess.get_files_at(dir).size() > 0) \
		.is_false()


# --- LT-196: two-front export (docs/design/LT-196-lab-two-front.md §2.1) ------------------------

## Parsed JSON with whole-number floats back to ints (as the exporter writes them).
func _parse(text: String) -> Dictionary:
	return Export._ints(JSON.parse_string(text))


## The waves of a written or shipped waves file.
func _waves_at(path: String) -> Array:
	return _parse(FileAccess.get_file_as_string(path))["waves"]


func _group_sum(w: Dictionary) -> int:
	var n := 0
	for g: Dictionary in w.get("groups", []):
		n += int(g["count"])
	return n


## auto: "sea" for a wave with a deep_one group, else "land" (a wave without groups is land).
func test_auto_sides_sea_only_with_a_deep_one_group() -> void:
	var waves := {"waves": [
		{"groups": [{"type": "cultist", "count": 3}]},
		{"groups": [{"type": "cultist", "count": 3}, {"type": "deep_one", "count": 1}]},
		{"groups": []},
		{"groups": [{"type": "deep_one", "count": 2}]},
		{"groups": [{"type": "hybrid", "count": 4}]},
	]}
	assert_array(Array(Export.auto_sides(waves))).is_equal(["land", "sea", "land", "sea", "land"])


## LT-184 (bug B2): a wave with a `flood` block is "sea" even without a deep_one group (the
## loader rejects a flood on a land wave); the shipped waves export to a file that loads.
func test_auto_sides_a_flood_wave_is_sea() -> void:
	var waves := {"waves": [
		{"groups": [{"type": "cultist", "count": 3}], "flood": {"volume": 20, "deep_ones": 6}},
		{"groups": [{"type": "cultist", "count": 3}]},
		{"groups": [], "flood": {"volume": 5, "deep_ones": 0}},
	]}
	assert_array(Array(Export.auto_sides(waves))).is_equal(["sea", "land", "sea"])


## --sides values: auto, land, sea (every wave), a csv (one item per wave, spaces stripped);
## a csv of the wrong length or with a bad item gives an empty array.
func test_resolve_sides_values_and_bad_csv() -> void:
	var waves := {"waves": [
		{"groups": [{"type": "cultist", "count": 3}]},
		{"groups": [{"type": "deep_one", "count": 1}]},
		{"groups": [{"type": "hybrid", "count": 1}]},
	]}
	assert_array(Array(Export.resolve_sides("auto", waves))).is_equal(["land", "sea", "land"])
	assert_array(Array(Export.resolve_sides("land", waves))).is_equal(["land", "land", "land"])
	assert_array(Array(Export.resolve_sides("sea", waves))).is_equal(["sea", "sea", "sea"])
	assert_array(Array(Export.resolve_sides("sea, sea,land", waves))) \
		.is_equal(["sea", "sea", "land"])
	assert_array(Array(Export.resolve_sides("land,sea", waves))).is_empty()
	assert_array(Array(Export.resolve_sides("land,sea,land,sea", waves))).is_empty()
	assert_array(Array(Export.resolve_sides("land,sky,sea", waves))).is_empty()


## h = max(1, (n + d / 2) / d): round(n / d) with halves up, at least 1.
func test_rift_hybrids_round_halves_up_with_a_floor_of_1() -> void:
	var d := Export.RIFT_PER
	assert_int(d).is_equal(4)  # owner Q1: k = 1/4
	for pair: Array in [[12, 3], [22, 6], [36, 9], [55, 14], [1, 1], [0, 1], [2, 1], [6, 2],
			[5, 1], [7, 2]]:
		assert_int(Export.rift_hybrids(pair[0], d)).override_failure_message(str(pair)) \
			.is_equal(pair[1])
	assert_int(Export.rift_hybrids(12, 2)).is_equal(6)
	assert_int(Export.rift_hybrids(22, 2)).is_equal(11)
	assert_int(Export.rift_hybrids(22, 8)).is_equal(3)


## rift_block: a copy of the base plus [hybrids] scaled by the wave's group creatures; a base
## with spawns is written verbatim. The base is not changed.
func test_rift_block_scales_spawns_unless_the_base_has_them() -> void:
	var wave := {"groups": [{"type": "cultist", "count": 8}, {"type": "cultist", "count": 4},
		{"type": "hybrid", "count": 10}]}
	var base := Export.DEFAULT_RIFT.duplicate(true)
	var got := Export.rift_block(wave, base, Export.RIFT_PER)
	var want := Export.DEFAULT_RIFT.duplicate(true)
	want["spawns"] = [{"type": Export.RIFT_TYPE, "count": Export.rift_hybrids(22, Export.RIFT_PER)}]
	assert_dict(got).is_equal(want)
	assert_bool(base.has("spawns")).is_false()
	assert_int(Export.rift_block(wave, base, 2)["spawns"][0]["count"]).is_equal(11)
	var fixed := {"count": 6, "near": 12, "spread": 4, "at_s": 10, "open_s": 8,
		"spawns": [{"type": "cultist", "count": 2}]}
	assert_dict(Export.rift_block(wave, fixed, Export.RIFT_PER)).is_equal(fixed)
	assert_dict(Export.rift_block(wave, fixed, 1)).is_equal(fixed)


## set_sides: every wave gets its side, land waves a rift block, sea waves none (an input rift
## is dropped), every group loses its route, whole floats become ints.
func test_set_sides_writes_sides_rifts_and_drops_routes() -> void:
	var waves: Dictionary = JSON.parse_string(JSON.stringify({"build_phase_seconds": 20, "waves": [
		{"groups": [{"type": "cultist", "count": 8, "route": "entry_1"},
			{"type": "cultist", "count": 4, "route": "entry_2", "interval": 1.5}]},
		{"groups": [{"type": "deep_one", "count": 2, "route": "entry_1"}],
			"rift": {"count": 1}},
	]}))
	Export.set_sides(waves, PackedStringArray(["land", "sea"]), Export.DEFAULT_RIFT)
	var w0: Dictionary = waves["waves"][0]
	var w1: Dictionary = waves["waves"][1]
	assert_str(w0["side"]).is_equal("land")
	assert_str(w1["side"]).is_equal("sea")
	assert_bool(w1.has("rift")).is_false()
	var want := Export.DEFAULT_RIFT.duplicate(true)
	want["spawns"] = [{"type": Export.RIFT_TYPE, "count": Export.rift_hybrids(12, Export.RIFT_PER)}]
	assert_dict(w0["rift"]).is_equal(want)
	for w: Dictionary in waves["waves"]:
		for g: Dictionary in w["groups"]:
			assert_bool(g.has("route")).is_false()
	assert_int(typeof(w0["groups"][0]["count"])).is_equal(TYPE_INT)
	assert_int(typeof(waves["build_phase_seconds"])).is_equal(TYPE_INT)
	assert_float(w0["groups"][1]["interval"]).is_equal(1.5)
	# d is passed through.
	Export.set_sides(waves, PackedStringArray(["land", "land"]), Export.DEFAULT_RIFT, 1)
	assert_int(waves["waves"][0]["rift"]["spawns"][0]["count"]).is_equal(12)
	assert_int(waves["waves"][1]["rift"]["spawns"][0]["count"]).is_equal(2)


## The exporter reproduces the shipped two-front files (seed 1, --sides auto; the all-sea
## control with --sides sea) byte for byte; the output loads with ConfigLoader as a two-front
## v2 config whose land waves (and only those) have a scaled rift, and whose groups are
## LAB_WAVES' with no route.
func test_two_front_export_reproduces_shipped_files_and_loads() -> void:
	var dir := _out_dir()
	var got := _export(["--preset", "two_front", "--seed", "1", "--out", dir, "--waves",
		LAB_WAVES])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	got = _export(["--preset", "two_front", "--seed", "1", "--out", dir, "--waves", LAB_WAVES,
		"--sides", "sea",
		"--name", "two_front_s1_allsea"])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	for f: String in ["two_front_s1.map.json", "two_front_s1.waves.json",
			"two_front_s1_allsea.waves.json"]:
		var want := FileAccess.get_file_as_bytes(MAPS + f)
		assert_int(want.size()).is_greater(0)
		assert_bool(FileAccess.get_file_as_bytes(dir.path_join(f)) == want) \
			.override_failure_message(f + " differs").is_true()
	assert_bool(FileAccess.get_file_as_bytes(dir.path_join("two_front_s1_allsea.map.json")) \
		== FileAccess.get_file_as_bytes(MAPS + "two_front_s1.map.json")).is_true()
	var data: Array = _parse(FileAccess.get_file_as_string(LAB_WAVES))["waves"]
	var land_want := 0  # LT-184: a wave with a deep_one group or a flood block is sea
	for w: Dictionary in data:
		if not _is_sea(w):
			land_want += 1
	assert_int(land_want).is_greater(0)
	assert_int(land_want).is_less(data.size())
	for stem: String in ["two_front_s1", "two_front_s1_allsea"]:
		var r := load_edited(func(d: String) -> void:
			write_file(d, "map.json", FileAccess.get_file_as_string(dir.path_join("two_front_s1.map.json")))
			write_file(d, "waves.json", FileAccess.get_file_as_string(dir.path_join(stem + ".waves.json"))))
		assert_bool(r.ok).override_failure_message(stem + "\n" + "\n".join(r.errors)).is_true()
		assert_bool(r.config.map.two_front).is_true()
		var waves := _waves_at(dir.path_join(stem + ".waves.json"))
		assert_int(waves.size()).is_equal(data.size())
		var land := 0
		for i in waves.size():
			var w: Dictionary = waves[i]
			var sea: bool = stem.ends_with("allsea") or _is_sea(data[i])
			assert_array(w["groups"]).is_equal(_fitted(_routeless(data[i]["groups"]),
				"sea" if sea else "land"))
			assert_bool(w.has("flood")).is_equal(data[i].has("flood"))
			assert_str(w["side"]).is_equal("sea" if sea else "land")
			assert_bool(w.has("rift")).is_equal(not sea)
			if not sea:
				land += 1
				assert_array(w["rift"]["spawns"]).is_equal([{"type": Export.RIFT_TYPE,
					"count": Export.rift_hybrids(_group_sum(w), Export.RIFT_PER)}])
		assert_int(land).is_equal(0 if stem.ends_with("allsea") else land_want)


## The auto side rule, written out: sea for a deep_one group or a flood block.
func _is_sea(w: Dictionary) -> bool:
	return w.has("flood") \
		or w["groups"].any(func(g: Dictionary) -> bool: return g["type"] == "deep_one")


## LT-198 oracle for fit_fronts, from data/enemies.json: a group whose enemy has "fronts"
## without `side` becomes hybrids, count round(count * hp / hybrid hp), at least 1.
func _fitted(groups: Array, side: String) -> Array:
	var enemies: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/enemies.json"))["enemies"]
	var out: Array = groups.duplicate(true)
	for g: Dictionary in out:
		var e: Dictionary = enemies[g["type"]]
		if e.has("fronts") and not side in e["fronts"]:
			g["count"] = maxi(1, roundi(g["count"] * e["hp"] / float(enemies["hybrid"]["hp"])))
			g["type"] = "hybrid"
	return out


## LT-198 (owner Q1): fit_fronts swaps each group off its wave's front for hybrids of about the
## same HP (a shoggoth 3600 = 15 hybrids of 240; one Deep One of 135 rounds to 1), keeps its
## other keys, leaves legal and unknown types alone and reports each swap.
func test_fit_fronts_swaps_off_front_groups_for_equal_hp_hybrids() -> void:
	var enemies := {"hybrid": {"hp": 240}, "cultist": {"hp": 60},
		"shoggoth": {"hp": 3600, "fronts": ["land"]}, "deep_one": {"hp": 135, "fronts": ["sea"]}}
	var waves := {"waves": [
		{"groups": [{"type": "shoggoth", "count": 2, "delay": 5}, {"type": "deep_one", "count": 3},
			{"type": "cultist", "count": 4}, {"type": "nosuch", "count": 1}]},
		{"groups": [{"type": "shoggoth", "count": 1}, {"type": "deep_one", "count": 1}]},
	]}
	var lines := Export.fit_fronts(waves, PackedStringArray(["sea", "land"]), enemies)
	assert_array(waves["waves"][0]["groups"]).is_equal([
		{"type": "hybrid", "count": 30, "delay": 5}, {"type": "deep_one", "count": 3},
		{"type": "cultist", "count": 4}, {"type": "nosuch", "count": 1}])
	assert_array(waves["waves"][1]["groups"]).is_equal([
		{"type": "shoggoth", "count": 1}, {"type": "hybrid", "count": 1}])
	assert_int(lines.size()).is_equal(2)
	assert_str(lines[0]).contains("shoggoth x2 -> hybrid x30")
	assert_str(lines[1]).contains("deep_one x1 -> hybrid x1")


## LT-198 (owner Q1 "Пересобрать все"): every two-front lab waves file is the exporter's output
## for its LT-196/197 arguments on the LT-198 data (LAB_WAVES; byte for byte), and each loads
## on its map.
func test_two_front_lab_files_are_the_exporters_output_and_load() -> void:
	var dir := _out_dir()
	var arms := {
		"two_front_s1_late": ["--sides", "land,land,sea,land,sea,sea,land,sea,sea,sea"],
		"two_front_s1_rp2": ["--rift-per", "2"],
		"two_front_s1_rp8": ["--rift-per", "8"],
		"two_front_s1_sink100": ["--params", '{"sink_pct": 100}'],
		"two_front_s1_sink30": ["--params", '{"sink_pct": 30}'],
	}
	for stem: String in arms:
		var got := _export(["--preset", "two_front", "--seed", "1", "--out", dir, "--waves",
			LAB_WAVES, "--name", stem]
			+ arms[stem])
		assert_int(got[0]).override_failure_message(stem + "\n" + got[1]).is_equal(0)
	var files := DirAccess.get_files_at(ProjectSettings.globalize_path(MAPS))
	for f: String in files:
		if not f.begins_with("two_front_s1") or not f.ends_with(".waves.json"):
			continue
		var stem := f.trim_suffix(".waves.json")
		var map_stem := stem if files.has(stem + ".map.json") else "two_front_s1"
		var r := load_edited(func(d: String) -> void:
			write_file(d, "map.json", FileAccess.get_file_as_string(MAPS + map_stem + ".map.json"))
			write_file(d, "waves.json", FileAccess.get_file_as_string(MAPS + f)))
		assert_bool(r.ok).override_failure_message(f + "\n" + "\n".join(r.errors)).is_true()
		if not arms.has(stem):
			assert_array(["two_front_s1", "two_front_s1_allsea"]).contains([stem])
			continue
		assert_bool(FileAccess.get_file_as_bytes(dir.path_join(f)) \
			== FileAccess.get_file_as_bytes(MAPS + f)).override_failure_message(f + " differs") \
			.is_true()
		assert_bool(FileAccess.get_file_as_bytes(dir.path_join(stem + ".map.json")) \
			== FileAccess.get_file_as_bytes(MAPS + map_stem + ".map.json")) \
			.override_failure_message(stem + ".map.json differs").is_true()


## `groups` without their "route" keys (a two-front export drops them).
func _routeless(groups: Array) -> Array:
	var out: Array = groups.duplicate(true)
	for g: Dictionary in out:
		g.erase("route")
	return out


## --rift keys override the block and keep the scaled spawns; --rift-per changes d; --rift
## spawns are written verbatim; --params and --name write <name>.* .
func test_two_front_rift_flags_params_and_name() -> void:
	var dir := _out_dir()
	var got := _export(["--preset", "two_front", "--seed", "1", "--out", dir, "--waves",
		LAB_WAVES, "--rift", '{"count": 6, "near": 24}', "--rift-per", "2", "--name", "scaled"])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	var land := 0
	for w: Dictionary in _waves_at(dir.path_join("scaled.waves.json")):
		if w["side"] != "land":
			continue
		land += 1
		var want := Export.DEFAULT_RIFT.duplicate(true)
		want["count"] = 6
		want["near"] = 24
		want["spawns"] = [{"type": Export.RIFT_TYPE, "count": Export.rift_hybrids(_group_sum(w), 2)}]
		assert_dict(w["rift"]).is_equal(want)
	assert_int(land).is_greater(0)
	got = _export(["--preset", "two_front", "--seed", "1", "--out", dir, "--waves", LAB_WAVES,
		"--sides", "land", "--rift", '{"spawns": [{"type": "cultist", "count": 2}]}', "--name", "verbatim"])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	for w: Dictionary in _waves_at(dir.path_join("verbatim.waves.json")):
		assert_str(w["side"]).is_equal("land")
		assert_array(w["rift"]["spawns"]).is_equal([{"type": "cultist", "count": 2}])
	got = _export(["--preset", "two_front", "--seed", "1", "--out", dir, "--waves",
		LAB_WAVES, "--params", '{"sink_pct": 100}', "--name", "sink100"])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	assert_bool(FileAccess.file_exists(dir.path_join("sink100.map.json"))).is_true()
	assert_bool(FileAccess.file_exists(dir.path_join("sink100.waves.json"))).is_true()


## Bad two-front flags, and two-front flags on a one-front preset, exit 2 and write nothing.
func test_bad_two_front_flags_exit_2_and_write_nothing() -> void:
	var dir := _out_dir()
	var tf := ["--preset", "two_front", "--seed", "1", "--out", dir, "--waves", LAB_WAVES]
	var small := ["--preset", "small", "--seed", "1", "--out", dir]
	for args: Array in [
			tf + ["--rift", '{"spawns": [{"type": "hybrid", "count": 1}]}', "--rift-per", "2"],
			tf + ["--rift", '{"nosuch": 1}'],
			tf + ["--rift", "[1]"],
			tf + ["--rift-per", "0"],
			tf + ["--rift-per", "x"],
			tf + ["--sides", "land,sea"],
			tf + ["--sides", "sky"],
			tf + ["--params", '{"nosuch": 1}'],
			tf + ["--params", '{"sink_pct": "x"}'],
			tf + ["--name", "a/b"],
			small + ["--sides", "auto"],
			small + ["--rift", '{"count": 3}'],
			small + ["--rift-per", "4"]]:
		var got := _export(args)
		assert_int(got[0]).override_failure_message("%s\n%s" % [args, got[1]]).is_equal(2)
		assert_bool(DirAccess.dir_exists_absolute(dir) and DirAccess.get_files_at(dir).size() > 0) \
			.override_failure_message(str(args)).is_false()
