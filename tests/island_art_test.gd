class_name IslandArtTest
extends GdUnitTestSuite
## LT-238 (docs/design/LT-210-spit-map.md §9, §2.5 step 4): islands as painted shapes. Written
## from the spec and the behaviour list, on the hex v3 fixture (tests/fixtures/maps/v3_min), with
## dummy pngs in a per-checkout user:// folder, never in maps/ or data/.
##
## Controls (production revert -> test that must fail):
##  C1 IslandArt.paintings: ok no longer compares the sidecar hash -> test_stale_painting_is_not_ok
##  C2 IslandArt.warnings returns [] -> test_stale_painting_warns_once_and_a_fitting_one_not
##  C3 IslandArt.cell_hash also feeds the heights -> test_hash_ignores_heights_and_other_islands
##  C4 IslandArt.outline keeps interior shared edges -> test_two_cells_make_one_loop_without_inner_edge
##  C5 check_map.gd skips write_svg -> test_check_map_writes_islands_svg_and_warns_without_failing
##  C6 IslandArt.islands: id from the last cell -> test_ids_are_the_lowest_index_cells_text_coords
##  C7 MapLayer.load_paintings keeps a non-ok painting -> test_map_layer_keeps_only_fitting_paintings
##  C8 Board._ready drops `map_layer.art_dir = art_dir` -> test_game_art_dir_reaches_the_map_layer

const MapCheck := preload("res://tools/mapgen/map_check.gd")
const FIXTURE := "res://tests/fixtures/maps/v3_min"
const CHECK_MAP := "res://tools/mapgen/check_map.gd"
const EXPORT_MAP := "res://tools/mapgen/export_map.gd"

var _dirs: Array[String] = []


func after_test() -> void:
	for d in _dirs:
		_rm_tree(d)
	_dirs.clear()


func _rm_tree(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for sub in DirAccess.get_directories_at(d):
		_rm_tree(d.path_join(sub))
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)


func _tmp(name: String) -> String:
	var d := ProjectSettings.globalize_path(TestUserDir.path("lt238_%s" % name))
	_rm_tree(d)
	DirAccess.make_dir_recursive_absolute(d)
	_dirs.append(d)
	return d


func _root() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % FIXTURE))


func _def(root: Dictionary = {}) -> MapDef:
	var errors: Array[String] = []
	var def := MapDef.parse_root(_root() if root.is_empty() else root, errors)
	assert_array(errors).is_empty()
	return def


func _set_char(root: Dictionary, key: String, x: int, y: int, ch: String) -> void:
	var row: String = root[key][y]
	root[key][y] = row.substr(0, x) + ch + row.substr(x + 1)


## The island whose cell set holds text cell (x, y); null when none.
func _island_at(m: MapDef, x: int, y: int) -> IslandArt.Island:
	var c := m.grid.cell_of_text(x, y)
	for isl in IslandArt.islands(m):
		if isl.cells.has(c):
			return isl
	return null


## A map folder: the fixture's map.json (or `root`) and meta.json under <tmp>/<name>.
func _map_dir(name: String, root: Dictionary = {}) -> String:
	var dir := _tmp(name)
	var f := FileAccess.open("%s/map.json" % dir, FileAccess.WRITE)
	f.store_string(JSON.stringify(_root() if root.is_empty() else root, " "))
	f.close()
	DirAccess.copy_absolute("%s/meta.json" % FIXTURE, "%s/meta.json" % dir)
	return dir


## A dummy island_<id>.png plus sidecar (hash, bbox) in `art`.
func _paint(art: String, id: String, hash: String, bbox: Array = [1.0, 2.0, 3.0, 4.0]) -> void:
	DirAccess.make_dir_recursive_absolute(art)
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 1))
	assert_int(img.save_png(art.path_join("island_%s.png" % id))).is_equal(OK)
	var f := FileAccess.open(art.path_join("island_%s.json" % id), FileAccess.WRITE)
	f.store_string(JSON.stringify({"hash": hash, "px_per_cell": 64, "bbox": bbox}))
	f.close()


func _run(script: String, args: Array) -> Array:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "-s", script, "--"] + args, out, true)
	return [code, "\n".join(PackedStringArray(out))]


# --- islands, ids, hashes ------------------------------------------------------------------

func test_islands_are_the_buildable_components_ordered_by_lowest_cell() -> void:
	var m := _def()
	var islands := IslandArt.islands(m)
	assert_int(islands.size()).is_greater(1)
	var owner := {}
	var prev := -1
	for isl in islands:
		assert_int(isl.cells.size()).is_greater(0)
		var low := m.grid.index(isl.cells[0])
		assert_int(low).is_greater(prev)  # islands ordered by their lowest cell
		prev = low
		var last := -1
		for c in isl.cells:
			assert_int(m.kind_at(c)).is_equal(MapDef.Kind.BUILDABLE)
			assert_bool(owner.has(c)).is_false()  # in exactly one island
			owner[c] = isl.id
			assert_int(m.grid.index(c)).is_greater(last)  # cells in grid.index order
			last = m.grid.index(c)
	for c in m.grid.cells():
		assert_bool(owner.has(c)).is_equal(m.kind_at(c) == MapDef.Kind.BUILDABLE)
	# a component is closed under touching: no buildable neighbour belongs to another island
	for c: Vector2i in owner:
		for nb in m.grid.neighbours(c):
			if m.kind_at(nb) == MapDef.Kind.BUILDABLE:
				assert_str(owner[nb]).is_equal(owner[c])


func test_ids_are_the_lowest_index_cells_text_coords() -> void:
	var m := _def()
	var seen := {}
	for isl in IslandArt.islands(m):
		var low := isl.cells[0]
		for c in isl.cells:
			assert_bool(m.grid.index(c) >= m.grid.index(low)).is_true()
		var t := m.grid.text_of(low)
		assert_str(isl.id).is_equal("isl_%d_%d" % [t.x, t.y])
		assert_bool(seen.has(isl.id)).is_false()
		seen[isl.id] = true


func test_same_map_gives_the_same_ids_and_hashes() -> void:
	var a := IslandArt.islands(_def())
	var b := IslandArt.islands(_def())  # a fresh parse of the same map
	assert_int(a.size()).is_equal(b.size())
	for i in a.size():
		assert_str(a[i].id).is_equal(b[i].id)
		assert_str(a[i].hash).is_equal(b[i].hash)
	assert_str(IslandArt.svg(_def())).is_equal(IslandArt.svg(_def()))


func test_hash_is_the_sha1_of_the_cell_list() -> void:
	var m := _def()
	for isl in IslandArt.islands(m):
		var parts := PackedStringArray()
		for c in isl.cells:
			var t := m.grid.text_of(c)
			parts.append("%d,%d" % [t.x, t.y])
		assert_str(isl.hash).is_equal(";".join(parts).sha1_text())


func test_hash_follows_the_cells_not_other_islands() -> void:
	var m := _def()
	var base := {}
	for isl in IslandArt.islands(m):
		base[isl.id] = isl.hash
	# (0,0) is in the big top-left island; (18,3) is in the small enclosed one
	var edited := _root()
	_set_char(edited, "rows", 18, 3, "^")  # a buildable cell becomes rock
	var m2 := _def(edited)
	var changed := 0
	for isl in IslandArt.islands(m2):
		if base.has(isl.id):
			if base[isl.id] != isl.hash:
				changed += 1
	assert_int(changed).is_equal(1)  # exactly the edited island; the others keep hash and id
	assert_str(_island_at(m, 0, 0).hash).is_equal(_island_at(m2, 0, 0).hash)


func test_hash_ignores_heights_and_other_islands() -> void:
	var m := _def()
	var before := _island_at(m, 0, 0)
	var edited := _root()
	_set_char(edited, "heights", 0, 0, "2")  # one cell one level lower
	var m2 := _def(edited)
	var after := _island_at(m2, 0, 0)
	assert_str(after.id).is_equal(before.id)
	assert_str(after.hash).is_equal(before.hash)
	assert_str(before.level_text()).is_equal("3")
	assert_str(after.level_text()).is_equal("2-3")


# --- outline and svg -----------------------------------------------------------------------

func test_two_cells_make_one_loop_without_inner_edge() -> void:
	var m := _def()
	var a := m.grid.cell_of_text(2, 1)
	var b: Vector2i = m.grid.neighbours(a)[0]
	var loops := IslandArt.outline(m, null, {a: true, b: true})
	var each := m.grid.polygon(a).size()
	assert_int(loops.size()).is_equal(1)
	assert_int(loops[0].size()).is_equal(2 * each - 2)  # the shared edge's 2 corners merge away


func test_island_loop_is_closed_and_a_hole_adds_a_loop() -> void:
	var m := _def()
	var look := CellLook.for_map(m)
	var set := {}
	for c in _island_at(m, 0, 0).cells:
		set[c] = true
	assert_int(IslandArt.outline(m, look, set).size()).is_equal(1)
	var edited := _root()
	_set_char(edited, "rows", 5, 1, "^")  # a rock cell in the middle of the island
	var m2 := _def(edited)
	var set2 := {}
	for c in _island_at(m2, 0, 0).cells:
		set2[c] = true
	var loops := IslandArt.outline(m2, CellLook.for_map(m2), set2)
	assert_int(loops.size()).is_equal(2)
	for l in loops:
		assert_int(l.size()).is_greater_equal(3)


func test_svg_has_one_outline_path_per_island_and_the_context_layer() -> void:
	var m := _def()
	var svg := IslandArt.svg(m)
	var b := m.grid.bounds()
	var x := XMLParser.new()
	assert_int(x.open_buffer(svg.to_utf8_buffer())).is_equal(OK)
	var vb := ""
	var in_islands := false
	var in_context := false
	var ids := {}
	var context := {}
	while x.read() == OK:
		if x.get_node_type() == XMLParser.NODE_ELEMENT:
			var n := x.get_node_name()
			if n == "svg":
				vb = x.get_named_attribute_value("viewBox")
			elif n == "g":
				in_islands = x.get_named_attribute_value_safe("id") == "islands"
				in_context = x.get_named_attribute_value_safe("id") == "context"
			elif n == "path":
				var id := x.get_named_attribute_value("id")
				if in_islands:
					ids[id] = [x.get_named_attribute_value("data-hash"),
						x.get_named_attribute_value("data-level"),
						x.get_named_attribute_value("data-bbox")]
				elif in_context:
					context[id] = true
	var p := vb.split_floats(" ")
	assert_float(p[0]).is_equal_approx(b.position.x, 0.01)
	assert_float(p[1]).is_equal_approx(b.position.y, 0.01)
	assert_float(p[2]).is_equal_approx(b.size.x, 0.01)
	assert_float(p[3]).is_equal_approx(b.size.y, 0.01)
	var islands := IslandArt.islands(m)
	assert_int(ids.size()).is_equal(islands.size())
	for isl in islands:
		assert_bool(ids.has(isl.id)).is_true()
		assert_str(ids[isl.id][0]).is_equal(isl.hash)
		assert_str(ids[isl.id][1]).is_equal(isl.level_text())
		assert_int(ids[isl.id][2].split(" ").size()).is_equal(4)
	for k in ["sea", "channels", "rock", "lighthouse"]:
		assert_bool(context.has(k)).override_failure_message(k).is_true()


func test_write_svg_writes_what_svg_returns() -> void:
	var m := _def()
	var path := _tmp("write").path_join("map_art/islands.svg")  # the folder is created
	assert_bool(IslandArt.write_svg(m, path)).is_true()
	assert_str(FileAccess.get_file_as_string(path)).is_equal(IslandArt.svg(m))


# --- paintings and warnings ----------------------------------------------------------------

func test_a_painting_with_the_current_hash_fits_and_uses_the_sidecar_bbox() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var art := _tmp("fit")
	_paint(art, isl.id, isl.hash, [1.0, 2.0, 3.0, 4.0])
	var ps := IslandArt.paintings(m, art)
	assert_int(ps.size()).is_equal(1)
	assert_str(ps[0]["id"]).is_equal(isl.id)
	assert_bool(ps[0]["ok"]).is_true()
	assert_object(ps[0]["bbox"]).is_equal(Rect2(1, 2, 3, 4))
	assert_array(IslandArt.warnings(m, art)).is_empty()


func test_a_sidecar_without_a_bbox_falls_back_to_the_outline_bbox() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var art := _tmp("nobbox")
	_paint(art, isl.id, isl.hash, [])
	var ps := IslandArt.paintings(m, art)
	assert_bool(ps[0]["ok"]).is_true()
	var bb: Rect2 = ps[0]["bbox"]
	assert_float(bb.size.x).is_greater(1.0)
	assert_float(bb.size.y).is_greater(1.0)


func test_stale_painting_is_not_ok() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var art := _tmp("stale")
	_paint(art, isl.id, "0".repeat(40))
	var ps := IslandArt.paintings(m, art)
	assert_int(ps.size()).is_equal(1)
	assert_bool(ps[0]["ok"]).is_false()


func test_missing_sidecar_or_unknown_island_is_not_ok() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var art := _tmp("nosidecar")
	_paint(art, isl.id, isl.hash)
	DirAccess.remove_absolute(art.path_join("island_%s.json" % isl.id))
	_paint(art, "isl_99_99", isl.hash)  # no such island
	var ps := IslandArt.paintings(m, art)
	assert_int(ps.size()).is_equal(2)
	for e in ps:
		assert_bool(e["ok"]).is_false()
	assert_int(IslandArt.warnings(m, art).size()).is_equal(2)


func test_no_dir_or_no_pngs_gives_no_paintings_and_no_warnings() -> void:
	var m := _def()
	assert_array(IslandArt.paintings(m, "")).is_empty()
	assert_array(IslandArt.paintings(m, _tmp("none").path_join("absent"))).is_empty()
	assert_array(IslandArt.paintings(m, _tmp("empty"))).is_empty()
	assert_array(IslandArt.warnings(m, "")).is_empty()
	assert_array(IslandArt.warnings(m, _tmp("empty2"))).is_empty()


func test_stale_painting_warns_once_and_a_fitting_one_not() -> void:
	var m := _def()
	var a := _island_at(m, 0, 0)
	var b := _island_at(m, 18, 3)
	var art := _tmp("warn")
	_paint(art, a.id, "f".repeat(40))
	_paint(art, b.id, b.hash)
	var w := IslandArt.warnings(m, art)
	assert_int(w.size()).is_equal(1)
	assert_str(w[0]).starts_with("WARN island %s:" % a.id)


# --- check_map / MapCheck ------------------------------------------------------------------

func test_map_check_adds_a_warn_line_and_never_fails_on_it() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var dir := _map_dir("mc")
	var plain := MapCheck.check(dir)
	assert_str("\n".join(plain["lines"])).not_contains("WARN island")
	_paint(dir.path_join("map_art"), isl.id, "a".repeat(40))
	var res := MapCheck.check(dir)
	var warns := 0
	for l: String in res["lines"]:
		if l.begins_with("WARN island %s:" % isl.id):
			warns += 1
	assert_int(warns).is_equal(1)
	assert_bool(res["ok"]).is_equal(plain["ok"])


func test_check_map_writes_islands_svg_and_warns_without_failing() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var dir := _map_dir("cm")
	var r := _run(CHECK_MAP, ["--map", dir])
	assert_int(r[0]).override_failure_message(r[1]).is_equal(0)
	assert_str(r[1]).contains("islands: %s/map_art/islands.svg" % dir)
	assert_str(FileAccess.get_file_as_string(dir.path_join("map_art/islands.svg"))) \
		.is_equal(IslandArt.svg(m))
	_paint(dir.path_join("map_art"), isl.id, "b".repeat(40))
	var r2 := _run(CHECK_MAP, ["--map", dir])
	assert_int(r2[0]).override_failure_message(r2[1]).is_equal(0)  # exit code unchanged
	assert_str(r2[1]).contains("WARN island %s:" % isl.id)


func test_check_map_writes_nothing_when_the_map_does_not_parse() -> void:
	var dir := _tmp("bad")
	var f := FileAccess.open(dir.path_join("map.json"), FileAccess.WRITE)
	f.store_string("{ not json")
	f.close()
	var r := _run(CHECK_MAP, ["--map", dir])
	assert_int(r[0]).is_equal(1)
	assert_bool(DirAccess.dir_exists_absolute(dir.path_join("map_art"))).is_false()


# --- MapLayer ------------------------------------------------------------------------------

func _layer(art_dir: String, m: MapDef) -> Board.MapLayer:
	var layer := Board.MapLayer.new()
	layer.art_dir = art_dir
	add_child(layer)
	auto_free(layer)
	layer.set_map(m)
	return layer


func test_map_layer_keeps_only_fitting_paintings() -> void:
	var m := _def()
	var isl := _island_at(m, 0, 0)
	var art := _tmp("layer")
	_paint(art, isl.id, isl.hash, [1.0, 2.0, 3.0, 4.0])
	var layer := _layer(art, m)
	assert_int(layer.paintings.size()).is_equal(1)
	assert_object(layer.paintings[0][0]).is_instanceof(Texture2D)
	assert_object(layer.paintings[0][1]).is_equal(Rect2(1, 2, 3, 4))
	# the same png with a stale sidecar: procedural look only
	var stale := _tmp("layer_stale")
	_paint(stale, isl.id, "c".repeat(40))
	assert_int(_layer(stale, m).paintings.size()).is_equal(0)
	assert_int(_layer("", m).paintings.size()).is_equal(0)  # no art_dir
	assert_int(_layer(_tmp("layer_empty"), m).paintings.size()).is_equal(0)


## The art_dir plumbing Game -> Board -> MapLayer: a Game given a folder with a fitting painting
## ends up with exactly that one painting in its board's MapLayer.
func test_game_art_dir_reaches_the_map_layer() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var game := GameFixture.make_game(null, r.config, 7)
	auto_free(game)
	var isls := IslandArt.islands(game.sim.state.map)
	assert_bool(isls.is_empty()).is_false()
	var art := _tmp("plumbing")
	_paint(art, isls[0].id, isls[0].hash)
	game.art_dir = art
	var vp := GameFixture.make_viewport(self)
	vp.add_child(game)
	game.set_process(false)
	await get_tree().process_frame
	assert_int(game.board.map_layer.paintings.size()).is_equal(1)
	vp.queue_free()


# --- export_map and the committed files -----------------------------------------------------

func test_export_map_writes_islands_svg_for_spit_only() -> void:
	var out := _tmp("export_spit")
	var r := _run(EXPORT_MAP, ["--preset", "spit", "--seed", "10", "--out", out])
	assert_int(r[0]).override_failure_message(r[1]).is_equal(0)
	var svg := out.path_join("spit_s10.islands.svg")
	assert_bool(FileAccess.file_exists(svg)).is_true()
	var errors: Array[String] = []
	var def := MapDef.parse_root(JSON.parse_string(FileAccess.get_file_as_string(
		out.path_join("spit_s10.map.json"))), errors)
	assert_str(FileAccess.get_file_as_string(svg)).is_equal(IslandArt.svg(def))
	var small := _tmp("export_small")
	var r2 := _run(EXPORT_MAP, ["--preset", "small", "--seed", "1", "--out", small, "--waves",
		"res://tests/fixtures/lab_waves_lt198.json"])
	assert_int(r2[0]).override_failure_message(r2[1]).is_equal(0)
	for f in DirAccess.get_files_at(small):
		assert_bool(f.ends_with(".svg")).override_failure_message(f).is_false()


func test_shipped_islands_svg_is_the_promoted_copy_of_the_maps_one() -> void:
	var shipped := FileAccess.get_file_as_bytes("res://data/map_art/islands.svg")
	var promoted := FileAccess.get_file_as_bytes("res://maps/spit_01/map_art/islands.svg")
	assert_int(shipped.size()).is_greater(0)
	assert_bool(shipped == promoted).is_true()
	var errors: Array[String] = []
	var def := MapDef.parse_root(JSON.parse_string(FileAccess.get_file_as_string(
		"res://data/map.json")), errors)
	assert_array(errors).is_empty()
	assert_str(shipped.get_string_from_utf8()).is_equal(IslandArt.svg(def))


## An export-like folder: `<name>.png.import` (and the like) only, no raw png.
func _touch(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("x")
	f.close()


func test_png_names_lists_an_imported_png_by_its_import_file() -> void:
	var dir := _tmp("png_names")
	_touch(dir.path_join("a.png.import"))  # export: the raw png is absent
	_touch(dir.path_join("b.png.remap"))
	_touch(dir.path_join("c.png"))  # not imported: the raw file
	_touch(dir.path_join("d.png"))  # both raw and import: once
	_touch(dir.path_join("d.png.import"))
	_touch(dir.path_join("e.json"))
	_touch(dir.path_join("f.json.import"))
	var names := IslandArt.png_names(dir)
	names.sort()
	assert_array(names).is_equal(["a.png", "b.png", "c.png", "d.png"] as Array[String])


func test_load_texture_loads_an_imported_png_whose_raw_file_is_missing() -> void:
	# Export-like: the import file points at an already imported .ctex of the project (its
	# `path=` line, read here, not written from memory); the raw png does not exist.
	var src := FileAccess.get_file_as_string("res://assets/lighthouse/lighthouse.png.import")
	var ctex := ""
	for line in src.split("\n"):
		if line.begins_with("path=\""):
			ctex = line.trim_prefix("path=\"").trim_suffix("\"")
	assert_str(ctex).is_not_empty()
	assert_bool(FileAccess.file_exists(ctex)).is_true()
	var dir := _tmp("export_like")
	var png := dir.path_join("gone.png")
	var f := FileAccess.open(png + ".import", FileAccess.WRITE)
	f.store_string("[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\npath=\"%s\"\n" % ctex)
	f.close()
	assert_bool(FileAccess.file_exists(png)).is_false()
	var tex := IslandArt.load_texture(png)
	assert_object(tex).is_not_null()
	assert_bool(tex is Texture2D).is_true()
	assert_int(tex.get_width()).is_greater(0)


func test_load_texture_falls_back_to_the_raw_bytes_of_an_unimported_png() -> void:
	var dir := _tmp("raw_png")
	var img := Image.create(8, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 0, 1, 1))
	var png := dir.path_join("raw.png")
	assert_int(img.save_png(png)).is_equal(OK)
	var tex := IslandArt.load_texture(png)
	assert_object(tex).is_not_null()
	assert_int(tex.get_width()).is_equal(8)
	assert_int(tex.get_height()).is_equal(4)
	assert_object(IslandArt.load_texture(dir.path_join("nothing.png"))).is_null()
