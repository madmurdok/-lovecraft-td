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
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "-s", SCRIPT, "--"] + args, out, true)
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


## Re-running the exporter on small seed 1 reproduces the shipped files byte for byte.
func test_exporter_reproduces_the_shipped_files() -> void:
	var dir := _out_dir()
	var got := _export(["--preset", "small", "--seed", "1", "--out", dir])
	assert_int(got[0]).override_failure_message(got[1]).is_equal(0)
	for f: String in ["small_s1.map.json", "small_s1.waves.json"]:
		var want := FileAccess.get_file_as_bytes(MAPS + f)
		assert_int(want.size()).is_greater(0)
		assert_bool(FileAccess.get_file_as_bytes(dir.path_join(f)) == want) \
			.override_failure_message(f + " differs").is_true()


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
