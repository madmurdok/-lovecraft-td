class_name MapEditTest
extends GdUnitTestSuite
## LT-219 (docs/design/LT-219-map-editor.md §7): the map editor's headless model (MapEdit) and its
## pure helpers: the library writer (ExportMap.json_text), the cell paints, strokes with undo /
## redo, the 7-cell brush, the live check on an edited root, saves (refused while the check
## fails, owner Q2), the quit guard, MapDef.parse_for_view and EditMarks.marks. Every file that is
## written lives under the test user dir (copies of library maps); maps/ is only read.
##
## Controls (production-code revert -> failing tests), see scratchpad LT-219/S13-controls.md:
##  M1 ExportMap.json_text without _ints -> test_b3_*, test_b4_*.
##  M2 MapEdit.paint_kind swaps x and y -> test_b5_*.
##  M3 MapEdit.paint_kind drops the height reset on `~` -> test_b6_*.
##  M4 MapEdit.paint_kind loses the L-cell guard -> test_b7_*.
##  M5 MapEdit.paint_level loses the `~` skip -> test_b8_*.
##  M6 MapEdit.brush_cells returns only the cell -> test_b10_*.
##  M7 MapEdit.save ignores the verdict -> test_b13_*.
##  M8 MapEdit.request_quit ignores dirty -> test_b19_*.
##  M9 EditMarks.marks ignores new_codes -> test_b17_*.
##  M10 MapEdit.save: dirty / _clean_text cleared after the svg write (L1) -> test_l1_*.

const MapEdit := preload("res://tools/editor/map_edit.gd")
const MapCheck := preload("res://tools/mapgen/map_check.gd")
const ExportMap := preload("res://tools/mapgen/export_map.gd")
const EditMarks := preload("res://tools/editor/edit_marks.gd")
const MapSheet := preload("res://tools/proto/map_sheet.gd")
const LIBRARY := ["spit_01", "small_s1", "two_front_s1"]
const SPIT := "res://maps/spit_01"
const SMALL := "res://maps/small_s1"
## spit_01 text coordinates (x, y): a channel cell whose repaint to rock cuts the sea route (the
## check says `parse`), a raised rock (level 4) on the edge of the island, the lighthouse.
const CUT := Vector2i(1, 8)
const RAISED := Vector2i(1, 1)
# a rock cell off the diagonal (x != y, and rows[x][y] is not rock), so a swapped x/y paint is caught
const OFF_DIAG := Vector2i(6, 2)
const LIGHTHOUSE := Vector2i(28, 7)

var _dirs: Array[String] = []


func after_test() -> void:
	for d in _dirs:
		_rm_tree(d)
	_dirs.clear()


# --- helpers -----------------------------------------------------------------------------

func _copy(src: String, dst: String) -> void:
	DirAccess.make_dir_recursive_absolute(dst)
	for f in DirAccess.get_files_at(src):
		DirAccess.copy_absolute("%s/%s" % [src, f], "%s/%s" % [dst, f])
	for d in DirAccess.get_directories_at(src):
		_copy("%s/%s" % [src, d], "%s/%s" % [dst, d])


func _rm_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		_rm_tree("%s/%s" % [dir, d])
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute("%s/%s" % [dir, f])
	DirAccess.remove_absolute(dir)


## A copy of library map `src` in the test user dir; removed after the test.
func _copy_of(src: String, name: String) -> String:
	var dir := TestUserDir.path("map_edit_%s" % name)
	_rm_tree(dir)
	_copy(src, dir)
	_dirs.append(dir)
	return dir


func _open(dir: String) -> MapEdit:
	var e: MapEdit = MapEdit.open(dir)
	assert_object(e).override_failure_message("open %s: %s" % [dir, MapEdit.open_error]).is_not_null()
	return e


func _cell(e: MapEdit, t: Vector2i) -> Vector2i:
	return e.grid.cell_of_text(t.x, t.y)


## One whole stroke painting terrain `ch` on `cell`.
func _stroke_kind(e: MapEdit, cell: Vector2i, ch: String) -> bool:
	e.begin_stroke()
	var ok := e.paint_kind(cell, ch)
	e.end_stroke()
	return ok


func _lines(text: String) -> PackedStringArray:
	return text.split("\n")


## The indexes at which two texts differ line by line (equal line counts expected).
func _diff(a: String, b: String) -> Array[int]:
	var la := _lines(a)
	var lb := _lines(b)
	assert_int(la.size()).is_equal(lb.size())
	var out: Array[int] = []
	for i in mini(la.size(), lb.size()):
		if la[i] != lb[i]:
			out.append(i)
	return out


func _codes(a: Dictionary, status: String) -> Array:
	var out: Array = []
	for e: Dictionary in a["checks"]:
		if e["status"] == status:
			out.append(e["code"])
	return out


# --- B3, B4: the writer and a no-edit open are byte-identical -----------------------------

func test_b3_json_text_of_a_parsed_library_map_equals_the_file_bytes() -> void:
	for m: String in LIBRARY:
		var text := FileAccess.get_file_as_string("res://maps/%s/map.json" % m)
		assert_str(text).is_not_empty()
		assert_str(ExportMap.json_text(JSON.parse_string(text))).override_failure_message(m).is_equal(text)


func test_b4_open_then_text_without_an_edit_is_byte_identical() -> void:
	for m: String in LIBRARY:
		var e := _open("res://maps/%s" % m)
		assert_str(e.text()).override_failure_message(m).is_equal(
			FileAccess.get_file_as_string("res://maps/%s/map.json" % m))
		assert_bool(e.dirty).is_false()
		assert_bool(e.undo()).is_false()


func test_open_refuses_what_it_cannot_edit_and_says_why() -> void:
	var dir := TestUserDir.path("map_edit_bad_open")
	_dirs.append(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	assert_object(MapEdit.open(dir)).is_null()  # no map.json
	assert_str(MapEdit.open_error).is_not_empty()
	var cases := {
		"[1, 2]": "not an object",
		"{\"version\": 2, \"width\": 3, \"height\": 2, \"grid\": \"square\", \"rows\": [\"...\"]}": "rows count",
		"{\"version\": 2, \"width\": 3, \"height\": 1, \"grid\": \"square\", \"rows\": [\"..\"]}": "row width",
		"{\"version\": 2, \"width\": 3, \"height\": 1, \"grid\": \"cube\", \"rows\": [\"...\"]}": "grid",
		"{\"version\": 3, \"width\": 3, \"height\": 1, \"grid\": \"square\", \"rows\": [\"...\"], \"heights\": [\"..\"]}": "heights size",
	}
	for text: String in cases:
		var f := FileAccess.open("%s/map.json" % dir, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		assert_object(MapEdit.open(dir)).override_failure_message(cases[text]).is_null()
		assert_str(MapEdit.open_error).override_failure_message(cases[text]).is_not_empty()


# --- B5-B8: single paints -----------------------------------------------------------------

func test_b5_one_painted_cell_changes_exactly_one_rows_line_and_undo_restores_the_bytes() -> void:
	var e := _open(SPIT)
	var before := e.text()
	var c := _cell(e, OFF_DIAG)
	assert_str(e.kind_char(c)).is_equal("^")
	assert_bool(_stroke_kind(e, c, ".")).is_true()
	assert_str(e.kind_char(c)).is_equal(".")
	var changed := _diff(before, e.text())
	assert_array(changed).is_equal([changed[0]])
	assert_bool(e.dirty).is_true()
	# the changed line is rows[OFF_DIAG.y] and only the character at OFF_DIAG.x differs
	assert_str((e.root["rows"] as Array)[OFF_DIAG.y][OFF_DIAG.x]).is_equal(".")
	var orig := _open(SPIT)
	for y in (e.root["rows"] as Array).size():
		var want: String = (orig.root["rows"] as Array)[y]
		if y == OFF_DIAG.y:
			want = want.substr(0, OFF_DIAG.x) + "." + want.substr(OFF_DIAG.x + 1)
		assert_str((e.root["rows"] as Array)[y]).is_equal(want)
	assert_bool(e.undo()).is_true()
	assert_str(e.text()).is_equal(before)
	assert_bool(e.dirty).is_false()


func test_a_paint_that_changes_nothing_records_nothing() -> void:
	var e := _open(SPIT)
	var c := _cell(e, RAISED)
	e.begin_stroke()
	assert_bool(e.paint_kind(c, "^")).is_false()  # already rock
	assert_bool(e.paint_kind(c, "?")).is_false()  # not a terrain
	assert_bool(e.paint_kind(Vector2i(-5, -5), ".")).is_false()  # off the grid
	assert_bool(e.end_stroke()).is_false()
	assert_array(e.undo_stack).is_empty()
	assert_bool(e.dirty).is_false()


func test_b6_sea_on_a_raised_cell_zeroes_its_height_and_one_undo_restores_both() -> void:
	var e := _open(SPIT)
	var before := e.text()
	var c := _cell(e, RAISED)
	assert_int(e.level(c)).is_equal(4)
	assert_bool(_stroke_kind(e, c, "~")).is_true()
	assert_str(e.kind_char(c)).is_equal("~")
	assert_int(e.level(c)).is_equal(0)
	assert_int(e.undo_stack.size()).is_equal(1)
	assert_bool(e.undo()).is_true()
	assert_str(e.kind_char(c)).is_equal("^")
	assert_int(e.level(c)).is_equal(4)
	assert_str(e.text()).is_equal(before)


func test_b7_the_lighthouse_is_locked() -> void:
	var e := _open(SPIT)
	var before := e.text()
	var lh := _cell(e, LIGHTHOUSE)
	assert_str(e.kind_char(lh)).is_equal("L")
	e.begin_stroke()
	assert_bool(e.paint_kind(_cell(e, RAISED), "L")).is_false()  # L is never a paint
	assert_bool(e.paint_kind(lh, ".")).is_false()  # an L cell takes no terrain
	assert_bool(e.paint_kind(lh, "~")).is_false()
	assert_bool(e.paint_level(lh, 1)).is_false()  # nor a height
	assert_bool(e.end_stroke()).is_false()
	assert_array(e.undo_stack).is_empty()
	assert_bool(e.dirty).is_false()
	assert_str(e.text()).is_equal(before)
	assert_str(e.error).is_not_empty()


func test_b8_heights_refused_on_a_v2_map_and_on_sea_and_an_accepted_digit_lands_in_heights() -> void:
	var small := _open(SMALL)
	assert_bool(small.has_heights()).is_false()
	small.begin_stroke()
	assert_bool(small.paint_level(Vector2i(2, 2), 3)).is_false()
	assert_bool(small.end_stroke()).is_false()
	assert_bool(small.dirty).is_false()
	assert_str(small.error).is_not_empty()
	var e := _open(SPIT)
	assert_bool(e.has_heights()).is_true()
	var sea := Vector2i.ZERO
	for y in (e.root["rows"] as Array).size():
		for x in (e.root["rows"] as Array)[y].length():
			if (e.root["rows"] as Array)[y][x] == "~":
				sea = Vector2i(x, y)
	var c := _cell(e, sea)
	assert_str(e.kind_char(c)).is_equal("~")
	e.begin_stroke()
	assert_bool(e.paint_level(c, 3)).is_false()  # sea has no height
	assert_bool(e.end_stroke()).is_false()
	assert_bool(e.dirty).is_false()
	var r := _cell(e, RAISED)
	e.begin_stroke()
	assert_bool(e.paint_level(r, 2)).is_true()
	e.end_stroke()
	assert_str((e.root["heights"] as Array)[RAISED.y][RAISED.x]).is_equal("2")
	assert_int(e.level(r)).is_equal(2)
	assert_bool(e.undo()).is_true()
	assert_int(e.level(r)).is_equal(4)


# --- B9, B10: strokes and the brush -------------------------------------------------------

func test_b9_one_stroke_over_many_cells_is_one_undo_step_redo_reapplies_and_a_new_stroke_clears_redo() -> void:
	var e := _open(SPIT)
	var before := e.text()
	var cells: Array[Vector2i] = [_cell(e, RAISED), _cell(e, Vector2i(2, 1)), _cell(e, Vector2i(3, 1))]
	e.begin_stroke()
	var n := 0
	for c in cells:
		if e.paint_kind(c, "."):
			n += 1
	assert_int(n).is_greater(1)
	assert_array(e.undo_stack).is_empty()  # not closed yet
	assert_bool(e.end_stroke()).is_true()
	assert_int(e.undo_stack.size()).is_equal(1)
	var painted := e.text()
	assert_bool(e.undo()).is_true()
	assert_str(e.text()).is_equal(before)  # every cell back in one step
	assert_bool(e.undo()).is_false()
	assert_bool(e.redo()).is_true()
	assert_str(e.text()).is_equal(painted)
	assert_bool(e.redo()).is_false()
	assert_bool(e.undo()).is_true()
	assert_int(e.redo_stack.size()).is_equal(1)
	assert_bool(_stroke_kind(e, cells[0], "#")).is_true()  # a new stroke
	assert_array(e.redo_stack).is_empty()
	assert_bool(e.redo()).is_false()


func test_b10_a_7_cell_brush_is_the_cell_plus_its_in_grid_neighbours() -> void:
	var e := _open(SPIT)
	var mid := _cell(e, Vector2i(20, 8))
	var brush: Array[Vector2i] = e.brush_cells(mid, 7)
	assert_int(brush.size()).is_equal(7)
	assert_array(brush).contains([mid])
	for n in e.grid.neighbours(mid):
		assert_array(brush).contains([n])
	var edge := _cell(e, Vector2i(0, 0))
	var edge_brush: Array[Vector2i] = e.brush_cells(edge, 7)
	var in_grid := 1
	for n in e.grid.neighbours(edge):
		if e.grid.contains(n):
			in_grid += 1
	assert_int(edge_brush.size()).is_equal(in_grid)
	assert_int(edge_brush.size()).is_less(7)
	for c in edge_brush:
		assert_bool(e.grid.contains(c)).is_true()
	assert_array(e.brush_cells(mid, 1)).is_equal([mid])


# --- B11: the live check on an edit -------------------------------------------------------

func test_b11_a_rule_breaking_stroke_fails_the_check_with_that_cell_and_undo_passes_again() -> void:
	var e := _open(SPIT)
	assert_bool(MapCheck.analyse(SPIT, e.root.duplicate(true))["ok"]).is_true()
	var c := _cell(e, CUT)
	assert_str(e.kind_char(c)).is_equal("#")
	assert_bool(_stroke_kind(e, c, "^")).is_true()
	var a := MapCheck.analyse(SPIT, e.root.duplicate(true))
	assert_bool(a["ok"]).is_false()
	var named: Array = []
	for ch: Dictionary in a["checks"]:
		if ch["status"] == "fail":
			named.append_array(ch["cells"])
	assert_array(named).is_not_empty()
	# the cells are the check's: the edited cell is one of them or sits next to one
	var near := false
	for n: Vector2i in named:
		near = near or n == c or e.grid.neighbours(c).has(n)
	assert_bool(near).override_failure_message("named %s, edited %s" % [named, c]).is_true()
	assert_bool(e.undo()).is_true()
	assert_bool(MapCheck.analyse(SPIT, e.root.duplicate(true))["ok"]).is_true()


# --- B12, B13: saving ---------------------------------------------------------------------

func test_b12_a_passing_edit_saves_map_json_and_the_svg_and_a_second_save_writes_nothing() -> void:
	var dir := _copy_of(SPIT, "b12")
	var e := _open(dir)
	assert_bool(_stroke_kind(e, _cell(e, RAISED), ".")).is_true()
	assert_bool(e.dirty).is_true()
	var r := e.save()
	assert_bool(r["ok"]).is_true()
	assert_bool(r["written"]).is_true()
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(e.text())
	assert_bool(e.dirty).is_false()
	assert_bool(MapCheck.check(dir)["ok"]).is_true()
	assert_bool(FileAccess.file_exists("%s/map_art/islands.svg" % dir)).is_true()
	assert_str(FileAccess.get_file_as_string("%s/map_art/islands.svg" % dir)).is_equal(
		IslandArt.svg(MapCheck.analyse(dir)["def"]))
	var again := e.save()
	assert_bool(again["ok"]).is_true()
	assert_bool(again["written"]).is_false()
	assert_bool(again["svg_written"]).is_false()


func test_b12_a_map_with_no_change_saves_nothing() -> void:
	var dir := _copy_of(SPIT, "b12_clean")
	var before := FileAccess.get_file_as_string("%s/map.json" % dir)
	var svg_before := FileAccess.get_file_as_string("%s/map_art/islands.svg" % dir)
	var r := _open(dir).save()
	assert_bool(r["ok"]).is_true()
	assert_bool(r["written"]).is_false()
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(before)
	assert_str(FileAccess.get_file_as_string("%s/map_art/islands.svg" % dir)).is_equal(svg_before)


func test_b13_a_save_of_a_failing_edit_is_refused_and_writes_nothing() -> void:
	var dir := _copy_of(SPIT, "b13")
	var before := FileAccess.get_file_as_string("%s/map.json" % dir)
	var svg_before := FileAccess.get_file_as_string("%s/map_art/islands.svg" % dir)
	var e := _open(dir)
	assert_bool(_stroke_kind(e, _cell(e, CUT), "^")).is_true()
	var r := e.save()
	assert_bool(r["ok"]).is_false()
	assert_bool(r["written"]).is_false()
	assert_bool(r["svg_written"]).is_false()
	assert_array(Array(r["fails"])).is_not_empty()
	assert_array(Array(r["fails"])).contains(["parse"])
	assert_str(e.error).contains("NOT SAVED")
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(before)
	assert_str(FileAccess.get_file_as_string("%s/map_art/islands.svg" % dir)).is_equal(svg_before)
	assert_bool(e.dirty).is_true()
	# the edit is still there: undoing it makes the same save pass (and write nothing new)
	assert_bool(e.undo()).is_true()
	assert_bool(e.save()["ok"]).is_true()
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(before)


func test_l1_map_json_counts_as_saved_even_when_the_svg_cannot_be_written() -> void:
	var dir := _copy_of(SPIT, "l1")
	_rm_tree("%s/map_art" % dir)
	var f := FileAccess.open("%s/map_art" % dir, FileAccess.WRITE)  # a file where the folder goes
	f.store_string("x")
	f.close()
	var e := _open(dir)
	assert_bool(_stroke_kind(e, _cell(e, RAISED), ".")).is_true()
	var r := e.save()
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(e.text())
	assert_bool(r["written"]).is_true()
	assert_bool(r["ok"]).is_false()
	assert_bool(r["svg_written"]).is_false()
	assert_bool(e.dirty).is_false()  # the edit is on disk
	assert_str(e.error).contains("map.json saved")


# --- B15: parse_for_view -------------------------------------------------------------------

func test_b15_parse_for_view_returns_a_def_for_a_map_with_a_cut_route_where_parse_root_is_null() -> void:
	var e := _open(SPIT)
	assert_bool(_stroke_kind(e, _cell(e, CUT), "^")).is_true()
	var errors: Array[String] = []
	assert_object(MapDef.parse_root(e.root, errors)).is_null()
	assert_array(errors).is_not_empty()
	var def := MapDef.parse_for_view(e.root)
	assert_object(def).is_not_null()
	assert_object(def.grid).is_not_null()
	assert_bool(def.grid.contains(_cell(e, Vector2i(56, 17)))).is_true()
	assert_bool(def.grid.contains(_cell(e, Vector2i(57, 0)))).is_false()
	# a valid map parses the same through both
	assert_object(MapDef.parse_for_view(_open(SPIT).root)).is_not_null()


func test_b15_parse_for_view_is_null_when_the_rows_do_not_read() -> void:
	var e := _open(SPIT)
	var rows: Array = e.root["rows"]
	rows[0] = "Z" + (rows[0] as String).substr(1)
	assert_object(MapDef.parse_for_view(e.root)).is_null()


# --- B17: the editor's marks ---------------------------------------------------------------

func test_b17_marks_list_failing_cells_with_check_colours_new_checks_thick_preview_and_hover_last() -> void:
	var bad := {Vector2i(1, 1): 0, Vector2i(2, 2): 1}
	var fails: Array = [{"code": "C1"}, {"code": "C2"}]
	var preview := {Vector2i(3, 3): Color.RED, Vector2i(4, 4): 5}
	var hover := Vector2i(5, 5)
	var m: Array = EditMarks.marks(bad, fails, ["C2"], hover, preview)
	assert_int(m.size()).is_equal(5)
	var c0: Color = MapSheet.FAIL_COLOURS[0]
	var c1: Color = MapSheet.FAIL_COLOURS[1]
	assert_array(m[0]).is_equal([Vector2i(1, 1), Color(c0, EditMarks.FAIL_ALPHA), EditMarks.FAIL_OUTLINE, c0])
	assert_array(m[1]).is_equal([Vector2i(2, 2), Color(c1, EditMarks.FAIL_ALPHA), EditMarks.NEW_OUTLINE, c1])
	assert_float(EditMarks.NEW_OUTLINE).is_greater(EditMarks.FAIL_OUTLINE)
	assert_array(m[2]).is_equal([Vector2i(3, 3), Color(Color.RED, EditMarks.PREVIEW_ALPHA), 0.0, Color.TRANSPARENT])
	assert_array(m[3]).is_equal([Vector2i(4, 4), EditMarks.LEVEL_FILL, 0.0, Color.TRANSPARENT])
	assert_array(m[4]).is_equal([hover, EditMarks.HOVER_FILL, EditMarks.HOVER_OUTLINE, EditMarks.HOVER_COLOR])
	# no NEW check: both failing cells take the plain outline; no hover: no hover mark
	var plain: Array = EditMarks.marks(bad, fails, [], BoardView.OFF_BOARD, {})
	assert_int(plain.size()).is_equal(2)
	assert_float(plain[1][2]).is_equal(EditMarks.FAIL_OUTLINE)
	assert_array(EditMarks.marks({}, [], [], BoardView.OFF_BOARD, {})).is_empty()


func test_b17_check_colours_cycle_with_the_check_index() -> void:
	var n := MapSheet.FAIL_COLOURS.size()
	var fails: Array = []
	for i in n + 1:
		fails.append({"code": "C%d" % i})
	var m: Array = EditMarks.marks({Vector2i(0, 0): n}, fails, [], BoardView.OFF_BOARD, {})
	assert_object(m[0][3]).is_equal(MapSheet.FAIL_COLOURS[0])


# --- B19: the quit guard -------------------------------------------------------------------

func test_b19_request_quit_is_true_when_clean_and_needs_two_requests_when_dirty() -> void:
	var e := _open(SPIT)
	assert_bool(e.request_quit()).is_true()
	assert_bool(_stroke_kind(e, _cell(e, RAISED), ".")).is_true()
	assert_bool(e.request_quit()).is_false()  # arms
	assert_bool(e.request_quit()).is_true()  # the second request in a row
	assert_bool(e.request_quit()).is_true()
	# a paint in between re-arms
	var f := _open(SPIT)
	assert_bool(_stroke_kind(f, _cell(f, RAISED), ".")).is_true()
	assert_bool(f.request_quit()).is_false()
	assert_bool(_stroke_kind(f, _cell(f, Vector2i(2, 1)), ".")).is_true()
	assert_bool(f.request_quit()).is_false()
	assert_bool(f.request_quit()).is_true()
	# undo back to the loaded state is clean: no guard
	var g := _open(SPIT)
	assert_bool(_stroke_kind(g, _cell(g, RAISED), ".")).is_true()
	assert_bool(g.undo()).is_true()
	assert_bool(g.request_quit()).is_true()
