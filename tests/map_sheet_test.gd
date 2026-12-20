class_name MapSheetTest
extends GdUnitTestSuite
## LT-230 (docs/design/LT-210-spit-map.md §2.7): the map viewer's data, headless: MapCheck.analyse
## (per-check verdicts and failing cells), MapSheet.load_dir (the layers the sheet draws) and
## MapSheet.map_dirs (paging a folder). No pixels: the sheet's draw code reads exactly these.
## Maps: the committed fixtures tests/fixtures/maps/v3_* and the spit generator at seed 3 (written
## to the test user dir with a meta.json, never committed).
##
## Controls (code revert -> failing test), described in scratchpad/LT-230-controls.md:
##  V1 MapCheck.route_id back to `def.route_ids[ri]` -> test_route_labels_match_the_provider.
##  V2 MapCheck._metric_checks: C11 gets no cells -> test_c11_cliff_highlights_its_cells.
##  V3 MapCheck._check: the parse entry drops its cells -> test_parse_failure_names_its_cell.
##  V4 MapSheet._load_flood: levels filled with barricade-free mask replaced by level_mask(level+1)
##      -> test_flood_layer_equals_the_sim_flood.
##  V5 MapSheet.load_dir: footprint from lighthouse_cells only -> test_footprint_layer.
##  V6 MapCheck._finding_cells: route findings take no route cells / C7 only the named cell
##      -> test_route_finding_and_c7_highlight_whole_sets.
##  V7 MapSheet.map_dirs: no sort -> test_map_dirs_pages_a_folder.
##  V8 MapSheet._load_fails: bad keyed by the last failing check -> test_bad_maps_cells_to_first_fail.
## LT-219 (docs/design/LT-219-map-editor.md §7), groups in the S13 controls file:
##  E1 MapCheck._check ignores `map_root` -> test_b1_*, test_b2_*, test_b14_*.

const MapCheck := preload("res://tools/mapgen/map_check.gd")
const MapSheet := preload("res://tools/proto/map_sheet.gd")
const FIXTURES := "res://tests/fixtures/maps"
const MIN := "res://tests/fixtures/maps/v3_min"

var _spit_dir := ""
var _spit_params: MapGenParams


func before() -> void:
	_spit_params = MapGenParams.spit()
	var r := MapGenerator.generate(3, _spit_params)
	assert_object(r.map).is_not_null()
	_spit_dir = _write("spit3", r.map.to_map_dict(), {"preset": "spit", "seed": 3, "params": {}})


func after() -> void:
	_rm(_spit_dir)


func _write(name: String, root: Dictionary, meta: Variant = null) -> String:
	var dir := TestUserDir.path("map_sheet_%s" % name)
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open("%s/map.json" % dir, FileAccess.WRITE)
	f.store_string(JSON.stringify(root, " "))
	f.close()
	if meta is Dictionary:
		var g := FileAccess.open("%s/meta.json" % dir, FileAccess.WRITE)
		g.store_string(JSON.stringify(meta))
		g.close()
	elif meta == true:
		DirAccess.copy_absolute("%s/meta.json" % MIN, "%s/meta.json" % dir)
	return dir


func _rm(dir: String) -> void:
	for n in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute("%s/%s" % [dir, n])
	DirAccess.remove_absolute(dir)


func _min_root() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % MIN))


func _set_char(root: Dictionary, key: String, x: int, y: int, ch: String) -> void:
	var row: String = root[key][y]
	root[key][y] = row.substr(0, x) + ch + row.substr(x + 1)


func _broken(name: String, root: Dictionary) -> Dictionary:
	var dir := _write(name, root, true)
	var a := MapCheck.analyse(dir)
	_rm(dir)
	return a


func _check(a: Dictionary, code: String) -> Dictionary:
	for e: Dictionary in a["checks"]:
		if e["code"] == code:
			return e
	return {}


func _codes(a: Dictionary) -> Array:
	return a["checks"].map(func(e: Dictionary) -> String: return e["code"])


func _cells_of(e: Dictionary) -> Array:
	var c: Array = e["cells"].duplicate()
	c.sort()
	return c


# --- analyse: verdicts equal check_map ---------------------------------------------------

func test_passing_map_every_check_passes_and_lines_equal_check() -> void:
	for dir: String in [MIN, _spit_dir]:
		var a := MapCheck.analyse(dir)
		var c := MapCheck.check(dir)
		assert_bool(a["ok"]).override_failure_message(dir).is_true()
		assert_bool(c["ok"]).is_equal(a["ok"])
		assert_array(Array(c["lines"])).is_equal(Array(a["lines"]))
		assert_array(_codes(a).slice(0, 2)).is_equal(["parse", "meta"])
		for e: Dictionary in a["checks"]:
			assert_str(e["status"]).override_failure_message("%s %s" % [dir, e["code"]]).is_equal("pass")
			assert_array(e["cells"]).is_empty()
		assert_array(_codes(a)).contains(["C1", "C7", "C8", "C9", "C10", "C11", "C12"])
		assert_array(_codes(a)).not_contains(["S1", "S2"])
		assert_object(a["report"]).is_not_null()


func test_each_check_verdict_equals_the_metric_report() -> void:
	var a := MapCheck.analyse(_spit_dir)
	var rep: ChokepointMetric.MetricReport = a["report"]
	for e: Dictionary in a["checks"]:
		if e["code"] == "parse" or e["code"] == "meta":
			continue
		assert_bool(e["status"] == "fail").is_equal(rep.reasons.has(e["code"]))


func test_c11_cliff_highlights_its_cells() -> void:
	var root := _min_root()
	_set_char(root, "heights", 23, 4, "3")  # level 3 at (23,4), neighbours 2/1
	var a := _broken("cliff", root)
	assert_bool(a["ok"]).is_false()
	var e := _check(a, "C11")
	assert_str(e["status"]).is_equal("fail")
	assert_bool(e["findings"].size() > 0).is_true()
	var m: GenMap = a["map"]
	var cliff := m.grid.cell_of_text(23, 4)
	assert_array(e["cells"]).contains([cliff])
	# the cells are exactly those the findings name, as text coordinates
	var named := {}
	for f: String in e["findings"]:
		var rx := RegEx.create_from_string("\\((\\d+), ?(\\d+)\\)")
		for hit in rx.search_all(f):
			named[m.grid.cell_of_text(hit.get_string(1).to_int(), hit.get_string(2).to_int())] = true
	assert_int(e["cells"].size()).is_equal(named.size())
	for c: Vector2i in e["cells"]:
		assert_bool(named.has(c)).is_true()
		# the cliff cell or a neighbour of it
		assert_bool(c == cliff or m.grid.neighbours(c).has(cliff)).is_true()
	# the other checks are unaffected
	for o: Dictionary in a["checks"]:
		if o["code"] != "C11":
			assert_str(o["status"]).override_failure_message(o["code"]).is_equal("pass")
			assert_array(o["cells"]).is_empty()


func test_parse_failure_names_its_cell() -> void:
	var root := _min_root()
	_set_char(root, "rows", 12, 3, "#")  # a band cell made PATH
	var a := _broken("bandpath", root)
	assert_bool(a["ok"]).is_false()
	assert_array(_codes(a)).is_equal(["parse"])
	var e: Dictionary = a["checks"][0]
	assert_str(e["status"]).is_equal("fail")
	assert_bool(e["findings"].size() > 0).is_true()
	assert_str("\n".join(e["findings"])).contains("band cell")
	assert_object(a["def"]).is_null()
	assert_object(a["report"]).is_null()
	assert_object(a["map"]).is_not_null()  # drawable
	var m: GenMap = a["map"]
	assert_array(e["cells"]).contains([m.grid.cell_of_text(12, 3)])
	var c := MapCheck.check(MIN)
	assert_bool(c["ok"]).is_true()


func test_s1_marks_every_c_check_skipped() -> void:
	# S1 needs an entry that does not reach L; MapDef already rejects such a map at parse, so the
	# metric entry list is driven with a report that carries the S1 reason.
	var a := MapCheck.analyse(_spit_dir)
	var rep: ChokepointMetric.MetricReport = a["report"]
	rep.reasons.append("S1")
	rep.details.append("S1: entry 1 does not reach L")
	var checks: Array = []
	MapCheck._metric_checks(a["map"], a["params"], rep, checks)
	assert_str(checks[0]["code"]).is_equal("S1")
	assert_str(checks[0]["status"]).is_equal("fail")
	assert_int(checks.size()).is_greater(3)
	for e: Dictionary in checks.slice(1):
		assert_str(e["status"]).override_failure_message(e["code"]).is_equal("skipped")


func test_bad_params_fail_meta_and_keep_the_provenance() -> void:
	var meta := {"preset": "two_front", "params": {"nonsense_key": 1}, "seed": 9}
	var dir := _write("badmeta", _min_root(), meta)
	var a := MapCheck.analyse(dir)
	_rm(dir)
	assert_bool(a["ok"]).is_false()
	assert_str(_check(a, "meta")["status"]).is_equal("fail")
	assert_array(_codes(a)).is_equal(["parse", "meta"])
	assert_int(int(a["meta"]["seed"])).is_equal(9)


func test_named_cells_forms_and_off_grid() -> void:
	var m := GenMap.from_rows("hex", _min_root()["rows"], _min_root()["heights"])
	var g := m.grid
	var got := MapCheck._named_cells(g, "cliff at (23,4) next to (22, 4)")
	assert_array(got).is_equal([g.cell_of_text(23, 4), g.cell_of_text(22, 4)])
	got = MapCheck._named_cells(g, "rows[3]: band cell is not rock at column 12")
	assert_array(got).is_equal([g.cell_of_text(12, 3)])
	got = MapCheck._named_cells(g, "heights[2]: bad level at column 5")
	assert_array(got).is_equal([g.cell_of_text(5, 2)])
	assert_array(MapCheck._named_cells(g, "far (99,99) and (3,4)")).is_equal([g.cell_of_text(3, 4)])
	assert_array(MapCheck._named_cells(g, "no coordinates here")).is_empty()


func test_route_finding_and_c7_highlight_whole_sets() -> void:
	var a := MapCheck.analyse(_spit_dir)
	var rep: ChokepointMetric.MetricReport = a["report"]
	var m: GenMap = a["map"]
	var got := MapCheck._finding_cells(m, rep, "route 1 is too short")
	var want: Array = rep.routes[1]
	assert_array(got).is_equal(want)
	# a finding naming a cell takes the cell, not a route
	var one := MapCheck._finding_cells(m, rep, "route 1 at (3,4)")
	assert_array(one).is_equal([m.grid.cell_of_text(3, 4)])
	# C7: on a map failing it, every clickable cell is highlighted. Tighten the threshold.
	var p2 := MapGenParams.two_front()
	p2.c7_hud_rows = 3  # the top 3 text rows hide island cells
	assert_bool(ChokepointMetric.c7_clickable(m, p2).size() > 1).is_true()
	var checks: Array = []
	var rep2 := ChokepointMetric.evaluate(m, p2)
	rep2.reasons.append("C7")
	rep2.details.append("C7: no clickable choke near (1,1)")
	MapCheck._metric_checks(m, p2, rep2, checks)
	var e7: Dictionary = {}
	for e: Dictionary in checks:
		if e["code"] == "C7":
			e7 = e
	assert_str(e7["status"]).is_equal("fail")
	var cl2 := ChokepointMetric.c7_clickable(m, p2)
	assert_int(e7["cells"].size()).is_equal(cl2.size())
	for c: Vector2i in cl2:
		assert_array(e7["cells"]).contains([c])


# --- route labels (the fixed bug) --------------------------------------------------------

func test_route_labels_match_the_provider() -> void:
	var a := MapCheck.analyse(_spit_dir)
	var def: MapDef = a["def"]
	var all := def.route_provider().all_cells(PackedInt64Array())
	var rx := RegEx.create_from_string("^route (\\w+): (\\d+) steps")
	var seen := {}
	for l: String in a["lines"]:
		var hit := rx.search(l)
		if hit != null:
			seen[hit.get_string(1)] = hit.get_string(2).to_int()
	assert_int(seen.size()).is_equal(def.route_ids.size())
	for id: String in def.route_ids:
		assert_bool(seen.has(id)).override_failure_message("label " + id).is_true()
		assert_int(seen[id]).override_failure_message("steps of " + id) \
			.is_equal((all[id] as Array).size() - 1)
	# the labels are by entry: route_id(def, m, ri) names the route that starts at entry ri's cell
	var m: GenMap = a["map"]
	var rep: ChokepointMetric.MetricReport = a["report"]
	for ri in rep.routes.size():
		var id := MapCheck.route_id(def, m, ri)
		assert_int((all[id] as Array).size()).override_failure_message("route " + id) \
			.is_equal(rep.routes[ri].size())
		assert_bool((all[id] as Array).has(m.entries[ri])).is_true()
	# the sides differ in length on this map, so an index labelling cannot pass by luck
	assert_int(seen.values().size()).is_greater(1)
	var lens := {}
	for v: int in seen.values():
		lens[v] = true
	assert_int(lens.size()).is_greater(1)


# --- load_dir: the layers ----------------------------------------------------------------

func _sheet(dir: String) -> MapSheet:
	var s := MapSheet.new()
	s.load_dir(dir)
	return s


func test_flood_layer_equals_the_sim_flood() -> void:
	var s := _sheet(_spit_dir)
	var def: MapDef = s.a["def"]
	var p: MapGenParams = s.a["params"]
	var rep: ChokepointMetric.MetricReport = s.a["report"]
	var top := def.max_height()
	assert_int(s.flood.size()).is_equal(top - 1)
	var base := WalkField.over_cells(def.grid, def.lighthouse_cells(), def.walk_mask(),
		SimTime.UNITS_PER_CELL)
	var mask := FloodRules.passable(def, base, p.floor_cells)
	var cap := FloodRules.capacities(def, mask)
	var any_cells := false
	for i in s.flood.size():
		var level: int = i + 1
		assert_int(s.flood[i]["level"]).is_equal(level)
		var low := FloodRules.level_mask(def, mask, level, {}, FloodRules.DAM_LEVELS)
		var res := FloodRules.compute(def, low, cap, FloodRules.sources(def, low),
			PackedInt64Array(), FloodRules.UNBOUNDED_VOLUME, {})
		var want: Array = res.cells.duplicate()
		var got: Array = s.flood[i]["cells"].duplicate()
		want.sort()
		got.sort()
		assert_array(got).override_failure_message("level %d" % level).is_equal(want)
		any_cells = any_cells or not got.is_empty()
		for row: Array in rep.flood_table:
			if row[0] == level:
				assert_int(s.flood[i]["check"]).is_equal(row[1])
				assert_int(got.size()).override_failure_message("count level %d" % level).is_equal(row[1])
	assert_bool(any_cells).is_true()


func test_flood_level_of_lowest_or_selected() -> void:
	var s := _sheet(_spit_dir)
	var first := {}
	for row: Dictionary in s.flood:
		for c: Vector2i in row["cells"]:
			if not first.has(c):
				first[c] = row["level"]
	assert_bool(first.size() > 0).is_true()
	for c: Vector2i in first:
		assert_int(s.flood_level_of(c)).is_equal(first[c])
	var dry := Vector2i(-1, -1)
	assert_int(s.flood_level_of(dry)).is_equal(0)
	# a picked level: only that level's cells report it, others 0
	var row: Dictionary = s.flood[s.flood.size() - 1]
	s.level_sel = row["level"]
	for c: Vector2i in row["cells"]:
		assert_int(s.flood_level_of(c)).is_equal(row["level"])
	for c: Vector2i in first:
		if not (row["cells"] as Array).has(c):
			assert_int(s.flood_level_of(c)).is_equal(0)


func test_footprint_layer() -> void:
	for dir: String in [MIN, _spit_dir]:
		var s := _sheet(dir)
		var def: MapDef = s.a["def"]
		assert_int(s.footprint["lighthouse"].size()).is_equal(4)
		assert_array(s.footprint["lighthouse"]).is_equal(def.lighthouse_cells())
		assert_array(s.footprint["band"]).is_equal(def.band_cells())
		assert_int(s.footprint["paths"].size()).is_equal(4)
		assert_array(s.footprint["paths"]).is_equal(def.band_paths())
		assert_bool(s.footprint["band"].size() > 0).is_true()


func test_heights_layer_is_height_at() -> void:
	var s := _sheet(_spit_dir)
	var def: MapDef = s.a["def"]
	assert_object(s.m).is_not_null()
	for c in def.grid.cells():
		assert_int(s.m.level_at(c)).override_failure_message(str(c)).is_equal(def.height_at(c))
	assert_int(s.m.top_level()).is_equal(def.max_height())


func test_routes_entries_and_rift_layers() -> void:
	var s := _sheet(_spit_dir)
	var def: MapDef = s.a["def"]
	var all := def.route_provider().all_cells(PackedInt64Array())
	assert_int(s.routes.size()).is_equal(def.route_ids.size())
	for i in def.route_ids.size():
		var id := def.route_ids[i]
		assert_str(s.routes[i]["id"]).is_equal(id)
		assert_str(s.routes[i]["side"]).is_equal(def.route_side(id))
		assert_array(s.routes[i]["cells"]).is_equal(all[id])
	var sides := {}
	for r: Dictionary in s.routes:
		sides[r["side"]] = true
	assert_array(sides.keys()).contains(["land", "sea"])
	assert_array(s.entries).is_equal(def.entries)
	assert_array(s.rift_listed).is_equal(def.rift_cells)
	var m: GenMap = s.a["map"]
	var p: MapGenParams = s.a["params"]
	var f := RouteField.build(m)
	assert_array(s.rift_picks).is_equal(ChokepointMetric.c9_rift_picks(m, f, p))
	assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).is_equal(s.rift_picks.size())


func test_bad_maps_cells_to_first_fail() -> void:
	var clean := _sheet(_spit_dir)
	assert_bool(clean.bad.is_empty()).is_true()
	assert_bool(clean.fails.is_empty()).is_true()
	# a copy failing C11 and also, by the same cliff, possibly more checks
	var root := _min_root()
	_set_char(root, "heights", 23, 4, "3")
	var dir := _write("badsheet", root, true)
	var s := _sheet(dir)
	_rm(dir)
	assert_bool(s.fails.size() >= 1).is_true()
	var union := {}
	for i in s.fails.size():
		for c: Vector2i in s.fails[i]["cells"]:
			if not union.has(c):
				union[c] = i
	assert_int(s.bad.size()).is_equal(union.size())
	for c: Vector2i in union:
		assert_int(s.bad[c]).is_equal(union[c])
	var m: GenMap = s.a["map"]
	assert_bool(s.bad.has(m.grid.cell_of_text(23, 4))).is_true()


func test_parse_failure_sheet_still_has_a_map_and_marks() -> void:
	var root := _min_root()
	_set_char(root, "rows", 12, 3, "#")
	var dir := _write("badparse", root, true)
	var s := _sheet(dir)
	_rm(dir)
	assert_object(s.m).is_not_null()
	assert_bool(s.bad.has(s.m.grid.cell_of_text(12, 3))).is_true()
	assert_bool(s.flood.is_empty()).is_true()
	assert_str(s.flood_note).is_not_empty()


# --- paging ------------------------------------------------------------------------------

func test_map_dirs_pages_a_folder() -> void:
	var dirs := MapSheet.map_dirs(FIXTURES)
	assert_array(Array(dirs)).is_equal(["%s/v3_diamond" % FIXTURES, "%s/v3_flood" % FIXTURES,
		"%s/v3_min" % FIXTURES])
	assert_array(Array(MapSheet.map_dirs(MIN))).is_equal([MIN])
	assert_array(Array(MapSheet.map_dirs("%s/map.json" % MIN))).is_equal([MIN])
	assert_array(Array(MapSheet.map_dirs(FIXTURES + "/"))).is_equal(Array(dirs))
	var empty := TestUserDir.path("map_sheet_empty")
	DirAccess.make_dir_recursive_absolute(empty)
	assert_array(Array(MapSheet.map_dirs(empty))).is_empty()
	DirAccess.remove_absolute(empty)
	# every paged candidate loads
	for d in dirs:
		var s := _sheet(d)
		assert_str(s.label).is_equal(d.get_file())
		assert_object(s.m).is_not_null()


# --- LT-219 B1, B2, B14: the check on an edited root -------------------------------------

const LIBRARY_MAPS := ["res://maps/spit_01", "res://maps/small_s1", "res://maps/two_front_s1"]


func _statuses(a: Dictionary) -> Array:
	return a["checks"].map(func(e: Dictionary) -> String: return "%s=%s" % [e["code"], e["status"]])


func _cells_by_code(a: Dictionary) -> Dictionary:
	var out := {}
	for e: Dictionary in a["checks"]:
		out[e["code"]] = _cells_of(e)
	return out


func test_b1_analyse_on_the_parsed_file_equals_analyse_on_the_folder() -> void:
	for dir: String in LIBRARY_MAPS:
		var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % dir))
		var plain := MapCheck.analyse(dir)
		var given := MapCheck.analyse(dir, root)
		assert_bool(plain["ok"]).override_failure_message(dir).is_true()
		assert_bool(given["ok"]).override_failure_message(dir).is_equal(plain["ok"])
		assert_array(Array(given["lines"])).override_failure_message(dir).is_equal(Array(plain["lines"]))
		assert_array(_statuses(given)).override_failure_message(dir).is_equal(_statuses(plain))
		assert_dict(_cells_by_code(given)).override_failure_message(dir).is_equal(_cells_by_code(plain))


func test_b2_a_repainted_root_fails_from_the_root_while_meta_and_the_files_come_from_the_folder() -> void:
	var dir := "res://maps/spit_01"
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % dir))
	assert_str(root["rows"][8][1]).is_equal("#")
	_set_char(root, "rows", 1, 8, "^")  # a channel cell repainted to rock: the sea route is cut
	var a := MapCheck.analyse(dir, root)
	assert_bool(a["ok"]).is_false()
	assert_array(_codes(a)).contains(["parse"])
	assert_str(_check(a, "parse")["status"]).is_equal("fail")
	assert_array(_check(a, "parse")["cells"]).is_not_empty()
	# the folder's own map.json is untouched and still passes
	assert_bool(MapCheck.analyse(dir)["ok"]).is_true()
	# meta.json comes from the folder, not from the root
	assert_dict(a["meta"]).is_equal(MapCheck.analyse(dir)["meta"])
	assert_dict(a["meta"]).is_not_empty()
	# the passed root is the one that was analysed
	assert_str(a["root"]["rows"][8]).is_equal(root["rows"][8])


func test_b14_a_check_failing_only_after_the_edit_is_new_and_one_failing_at_load_is_not() -> void:
	var dir := "res://maps/spit_01"
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % dir))
	var loaded := MapSheet.new()
	loaded.load_root(dir, root)
	assert_array(loaded.fails).is_empty()
	var edited_root: Dictionary = root.duplicate(true)
	_set_char(edited_root, "rows", 1, 8, "^")
	var edited := MapSheet.new()
	edited.load_root(dir, edited_root)
	var load_codes: Array = loaded.fails.map(func(f: Dictionary) -> String: return str(f["code"]))
	var now: Array = edited.fails.map(func(f: Dictionary) -> String: return str(f["code"]))
	assert_array(now).contains(["parse"])
	var new_codes := now.filter(func(c: String) -> bool: return not load_codes.has(c))
	assert_array(new_codes).is_equal(now)  # nothing failed at load: every failing check is NEW
	# a map that already fails at load: the same failure is not new after another edit of it
	var broken := MapSheet.new()
	broken.load_root(dir, edited_root)
	var broken_codes: Array = broken.fails.map(func(f: Dictionary) -> String: return str(f["code"]))
	var again := MapSheet.new()
	again.load_root(dir, edited_root.duplicate(true))
	var again_codes: Array = again.fails.map(func(f: Dictionary) -> String: return str(f["code"]))
	assert_array(again_codes.filter(func(c: String) -> bool: return not broken_codes.has(c))).is_empty()
