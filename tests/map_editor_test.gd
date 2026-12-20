class_name MapEditorTest
extends GdUnitTestSuite
## LT-219 (docs/design/LT-219-map-editor.md §2.3-§2.5, §7 B15-B17, B19; the S8 editing loop):
## the map editor's scene script, built the way a test may build it (`_build()` + `load_map(dir)`
## before add_child, no launch args): picking on the 3D board in both tilts, the stroke that does
## not rebuild before its release, the NEW tag, marks after an undo, a refused save, the quit
## guard, the eyedropper, F, the parse banner, bad folders, and the launch script's exit codes.
## Every file written lives under the test user dir (copies of spit_01); maps/ is only read.
##
## Controls (production-code revert -> failing tests), see scratchpad LT-219/S13-controls.md:
##  E1 MapEditor.toggle_steep leaves tilt_deg alone -> test_b16_*.
##  E2 MapEditor._show_check: new_codes = every failing code -> test_new_*.
##  E3 MapEditor.end_stroke / stroke_at: refresh() on every stroke_at -> test_stroke_*.
##  E4 MapEditor.save: failing edit still written (MapEdit.save ignores the verdict) -> test_save_*.
##  E5 MapEditor._try_quit: quits without asking edit.request_quit -> test_quit_*.
##  E6 MapEditor._show_check: banner never shown (L5) -> test_banner_*.
##  E7 MapEditor.load_map: no parse_for_view null check (L3b) -> test_load_*.

const E := preload("res://tools/editor/map_editor.gd")
const MapEdit := preload("res://tools/editor/map_edit.gd")
const EditMarks := preload("res://tools/editor/edit_marks.gd")
const ExportMap := preload("res://tools/mapgen/export_map.gd")
const SPIT := "res://maps/spit_01"
const CUT := Vector2i(1, 8)  ## text coords: a channel cell; rock there cuts the sea route (`parse`)
const SHALLOW_BREAK := Vector2i(12, 8)  ## text coords: rock there fails C5, the map still parses
const RAISED := Vector2i(1, 1)  ## text coords: rock at level 4
const LIGHTHOUSE := Vector2i(28, 7)

var _dirs: Array[String] = []
var _editors: Array = []


func after_test() -> void:
	for e: Variant in _editors:
		if is_instance_valid(e):
			var b: Variant = e.board_3d
			if is_instance_valid(b) and (b as Node).get_parent() == null:
				(b as Node).free()
			(e as Node).free()
	_editors.clear()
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


func _copy_of_spit(name: String) -> String:
	var dir := TestUserDir.path("map_editor_%s" % name)
	_rm_tree(dir)
	_copy(SPIT, dir)
	_dirs.append(dir)
	return dir


## Rewrites `dir`/map.json with the rows character at text (x, y) set to `ch`.
func _break_file(dir: String, t: Vector2i, ch: String) -> void:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % dir))
	var row: String = root["rows"][t.y]
	root["rows"][t.y] = row.substr(0, t.x) + ch + row.substr(t.x + 1)
	var f := FileAccess.open("%s/map.json" % dir, FileAccess.WRITE)
	f.store_string(ExportMap.json_text(root))
	f.close()


func _editor(dir: String) -> Variant:
	var e: Variant = E.new()
	_editors.append(e)
	e._build()
	assert_bool(e.load_map(dir)).override_failure_message("load_map %s: %s" % [dir, e.load_error]).is_true()
	return e


func _cell(e: Variant, t: Vector2i) -> Vector2i:
	return e.edit.grid.cell_of_text(t.x, t.y)


## One whole stroke of the editor's current tool on `cell`.
func _stroke(e: Variant, cell: Vector2i) -> bool:
	e.begin_stroke()
	e.stroke_at(cell)
	return e.end_stroke()


func _marks(e: Variant) -> Array:
	return EditMarks.marks(e.marks.bad, e.marks.fails, e.marks.new_codes, e.marks.hover, e.marks.preview)


# --- B16: picking on the 3D board ------------------------------------------------------------

func test_b16_a_low_cell_behind_a_raised_one_is_picked_at_the_play_tilt_and_reached_by_the_steep_toggle() -> void:
	var e: Variant = _editor(SPIT)
	var v: BoardView = e.view
	assert_float(v.proj.tilt_deg).is_equal(BoardProjection.DEFAULT_TILT)
	assert_bool(e.steep()).is_false()
	var low := BoardView.OFF_BOARD
	var raised := BoardView.OFF_BOARD
	for c: Vector2i in v.grid.cells():
		if e.edit.kind_char(c) == "~":
			continue
		var s := v.project(v.grid.centre(c)) + v.origin()
		var got := v.cell_at_screen(s)
		if got != c and got != BoardView.OFF_BOARD and v.cell_h(got) > v.cell_h(c):
			low = c
			raised = got
			break
	assert_bool(low != BoardView.OFF_BOARD).override_failure_message("no hidden cell found").is_true()
	var s35 := v.project(v.grid.centre(low)) + v.origin()
	assert_object(e.pick(s35)).is_equal(raised)
	assert_object(e.pick(s35)).is_equal(v.cell_at_screen(s35))
	e.toggle_steep()
	assert_bool(e.steep()).is_true()
	assert_float(v.proj.tilt_deg).is_equal(e.STEEP_TILT)
	var s10 := v.project(v.grid.centre(low)) + v.origin()
	assert_object(e.pick(s10)).is_equal(low)
	e.toggle_steep()
	assert_bool(e.steep()).is_false()
	assert_float(v.proj.tilt_deg).is_equal(BoardProjection.DEFAULT_TILT)
	assert_float(e.camera.zoom).is_equal(1.0)


func test_a_point_over_the_rule_panel_picks_nothing() -> void:
	var e: Variant = _editor(SPIT)
	var edge: float = e.camera.visible_rect.end.x
	assert_object(e.pick(Vector2(edge, 300.0))).is_equal(BoardView.OFF_BOARD)
	assert_object(e.pick(Vector2(edge + 40.0, 300.0))).is_equal(BoardView.OFF_BOARD)


func test_set_hover_marks_and_names_the_cell_in_map_json_coordinates() -> void:
	var e: Variant = _editor(SPIT)
	var c := _cell(e, RAISED)
	e.set_hover(c)
	assert_object(e.marks.hover).is_equal(c)
	assert_str(e.hover_label.text).is_equal("(1,1) ^ 4")
	assert_array(_marks(e)).is_equal([[c, EditMarks.HOVER_FILL, EditMarks.HOVER_OUTLINE, EditMarks.HOVER_COLOR]])


# --- strokes: no rebuild before the release ---------------------------------------------------

func test_stroke_changes_neither_the_board_nor_the_pick_until_its_release() -> void:
	var e: Variant = _editor(SPIT)
	var v: BoardView = e.view
	var c := _cell(e, RAISED)
	var p := v.project(v.grid.centre(c), v.cell_h(c)) + v.origin()
	var picked: Vector2i = e.pick(p)
	var sheet_before: Object = e.sheet
	var def_before: Object = e._shown_def
	var h_before := v.cell_h(c)
	e.height_tool = true
	e.level = 9
	e.begin_stroke()
	e.stroke_at(c)
	assert_dict(e.marks.preview).is_equal({c: 9})  # the preview shows the paint
	assert_int(e.edit.level(c)).is_equal(9)  # the model already has it
	assert_object(e.sheet).is_same(sheet_before)  # no recheck
	assert_object(e._shown_def).is_same(def_before)  # no rebuild
	assert_float(v.cell_h(c)).is_equal(h_before)
	assert_object(e.pick(p)).is_equal(picked)
	assert_bool(e.end_stroke()).is_true()
	assert_dict(e.marks.preview).is_empty()
	assert_object(e._shown_def).is_not_same(def_before)  # rebuilt once, at the release
	assert_object(e.sheet).is_not_same(sheet_before)
	assert_float(v.cell_h(c)).is_greater(h_before)


func test_a_stroke_that_changes_nothing_does_not_rebuild() -> void:
	var e: Variant = _editor(SPIT)
	var def_before: Object = e._shown_def
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, RAISED))).is_false()  # already rock
	assert_object(e._shown_def).is_same(def_before)
	assert_bool(e.edit.dirty).is_false()


# --- the check after a stroke: NEW, marks, banner -----------------------------------------------

func test_new_a_check_that_fails_only_after_the_edit_is_new_and_marks_follow_undo() -> void:
	var e: Variant = _editor(SPIT)
	assert_array(e.load_fail_codes).is_empty()
	assert_array(e.failing_codes()).is_empty()
	var hov := _cell(e, Vector2i(20, 8))
	e.set_hover(hov)
	e.kind = "^"
	var c := _cell(e, CUT)
	assert_bool(_stroke(e, c)).is_true()
	assert_array(e.failing_codes()).contains(["parse"])
	assert_array(e.new_codes).contains(["parse"])
	assert_int(e.edit.undo_stack.size()).is_equal(1)
	# every failing cell is marked, the new check with the thick outline, then the hover last
	var m := _marks(e)
	assert_object(m[m.size() - 1][0]).is_equal(hov)
	var fail_marks := m.slice(0, m.size() - 1)
	assert_array(fail_marks).is_not_empty()
	assert_int(fail_marks.size()).is_equal(e.sheet.bad.size())
	for mk: Array in fail_marks:
		assert_float(mk[2]).is_equal(EditMarks.NEW_OUTLINE)
	e.undo()
	assert_array(e.failing_codes()).is_empty()
	assert_array(e.new_codes).is_empty()
	assert_array(_marks(e)).is_equal([[hov, EditMarks.HOVER_FILL, EditMarks.HOVER_OUTLINE, EditMarks.HOVER_COLOR]])
	assert_bool(e.edit.dirty).is_false()


func test_new_a_check_failing_at_load_is_not_new_after_a_further_edit() -> void:
	var dir := _copy_of_spit("new_at_load")
	_break_file(dir, CUT, "^")
	var e: Variant = _editor(dir)
	assert_array(e.load_fail_codes).contains(["parse"])
	assert_array(e.failing_codes()).contains(["parse"])
	assert_array(e.new_codes).is_empty()
	e.kind = "."
	assert_bool(_stroke(e, _cell(e, RAISED))).is_true()
	assert_array(e.failing_codes()).contains(["parse"])
	assert_array(e.new_codes).is_empty()
	for mk: Array in _marks(e):
		assert_float(mk[2]).is_equal(EditMarks.FAIL_OUTLINE)


func test_banner_shows_while_the_map_does_not_parse_and_not_for_another_failing_check() -> void:
	var e: Variant = _editor(SPIT)
	assert_bool(e.banner.visible).is_false()
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, CUT))).is_true()
	assert_bool(e.banner.visible).is_true()
	e.undo()
	assert_bool(e.banner.visible).is_false()
	assert_bool(_stroke(e, _cell(e, SHALLOW_BREAK))).is_true()
	assert_array(e.failing_codes()).is_not_empty()
	assert_array(e.failing_codes()).not_contains(["parse"])
	assert_bool(e.banner.visible).is_false()


func test_a_map_that_no_longer_reads_keeps_the_last_drawn_def() -> void:
	var e: Variant = _editor(SPIT)
	var def: Object = e._shown_def
	var rows: Array = e.edit.root["rows"]
	rows[0] = "Z" + (rows[0] as String).substr(1)
	e.refresh()
	assert_object(e._shown_def).is_same(def)
	assert_array(e.failing_codes()).contains(["parse"])


# --- saving through the editor --------------------------------------------------------------------

func test_save_of_a_failing_edit_is_refused_in_the_message_and_writes_nothing() -> void:
	var dir := _copy_of_spit("save")
	var before := FileAccess.get_file_as_string("%s/map.json" % dir)
	var e: Variant = _editor(dir)
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, CUT))).is_true()
	e.save()
	assert_str(e.message).starts_with("NOT SAVED: fails")
	assert_str(e.message).contains("parse")
	assert_bool(e.message_bad).is_true()
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(before)
	assert_bool(e.edit.dirty).is_true()
	e.undo()
	e.kind = "."
	assert_bool(_stroke(e, _cell(e, RAISED))).is_true()
	e.save()
	assert_str(e.message).is_equal("saved")
	assert_bool(e.message_bad).is_false()
	assert_bool(e.edit.dirty).is_false()
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_equal(e.edit.text())
	assert_str(FileAccess.get_file_as_string("%s/map.json" % dir)).is_not_equal(before)


func test_save_without_a_change_says_so() -> void:
	var dir := _copy_of_spit("save_clean")
	var e: Variant = _editor(dir)
	e.save()
	assert_str(e.message).starts_with("saved (no change to map.json)")
	assert_str(e.message).not_contains("promote_map")  # a copy is not the played map


# --- the quit guard ------------------------------------------------------------------------------

func test_quit_a_dirty_map_is_not_closed_by_the_first_request_and_the_panel_says_why() -> void:
	var e: Variant = _editor(_copy_of_spit("quit"))
	e.kind = "."
	assert_bool(_stroke(e, _cell(e, RAISED))).is_true()
	e._try_quit()  # must not quit the test run: the guard refuses the first request
	assert_str(e.message).contains("unsaved changes")
	assert_bool(e.message_bad).is_true()
	assert_bool(e.edit.request_quit()).is_true()  # armed by the editor's refused request


func test_quit_message_for_a_failing_map_says_it_cannot_be_saved() -> void:
	var e: Variant = _editor(_copy_of_spit("quit_failing"))
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, CUT))).is_true()
	e._try_quit()
	assert_str(e.message).contains("unsaved changes")
	assert_str(e.message).contains("cannot be saved")


# --- the eyedropper, F, undo / redo ------------------------------------------------------------------

func test_pick_tool_takes_terrain_or_level_and_refuses_the_lighthouse() -> void:
	var e: Variant = _editor(SPIT)
	e.kind = "."
	e.pick_tool(_cell(e, LIGHTHOUSE))
	assert_str(e.kind).is_equal(".")
	assert_bool(e.message_bad).is_true()
	e.pick_tool(_cell(e, RAISED))
	assert_str(e.kind).is_equal("^")
	e.height_tool = true
	e.level = 1
	e.pick_tool(_cell(e, RAISED))
	assert_int(e.level).is_equal(4)


func test_next_failure_names_each_cell_and_check_and_wraps() -> void:
	var e: Variant = _editor(SPIT)
	e.next_failure()
	assert_str(e.message).is_equal("no failing cells")
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, SHALLOW_BREAK))).is_true()
	var pairs: Array = e.failures()
	assert_array(pairs).is_not_empty()
	var seen := {}
	for p: Array in pairs:
		assert_bool(seen.has(p)).is_false()  # one entry per (cell, check)
		seen[p] = true
		assert_array(e.failing_codes()).contains([p[1]])
	for i in pairs.size():
		e.next_failure()
		assert_str(e.message).starts_with("failure %d/%d: %s at (" % [i + 1, pairs.size(), pairs[i][1]])
	e.next_failure()
	assert_str(e.message).starts_with("failure 1/%d: " % pairs.size())


func test_undo_and_redo_rebuild_and_say_so() -> void:
	var e: Variant = _editor(_copy_of_spit("undo"))
	e.undo()
	assert_str(e.message).is_equal("nothing to undo")
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, CUT))).is_true()
	assert_array(e.failing_codes()).contains(["parse"])
	e.undo()
	assert_str(e.message).is_equal("undone")
	assert_array(e.failing_codes()).is_empty()
	e.redo()
	assert_str(e.message).is_equal("redone")
	assert_array(e.failing_codes()).contains(["parse"])
	e.redo()
	assert_str(e.message).is_equal("nothing to redo")


# --- opening ------------------------------------------------------------------------------------------

func test_load_refuses_a_missing_folder_and_rows_that_do_not_read() -> void:
	var e: Variant = E.new()
	_editors.append(e)
	e._build()
	assert_bool(e.load_map(TestUserDir.path("map_editor_no_such_folder"))).is_false()
	assert_str(e.load_error).is_not_empty()
	var dir := _copy_of_spit("bad_rows")
	_break_file(dir, Vector2i(3, 3), "Z")
	assert_bool(e.load_map(dir)).is_false()
	assert_str(e.load_error).contains("do not read")
	assert_object(e.edit).is_null()


# --- B15 on the real board: a map that does not parse still draws -------------------------------------

func test_b15_a_map_with_a_cut_route_builds_the_board_without_an_error() -> void:
	var e: Variant = _editor(_copy_of_spit("board"))
	add_child(e)
	await get_tree().process_frame
	assert_bool(e.board_3d.is_inside_tree()).is_true()
	e.kind = "^"
	assert_bool(_stroke(e, _cell(e, CUT))).is_true()
	assert_array(e.failing_codes()).contains(["parse"])
	await get_tree().process_frame
	await get_tree().process_frame
	e.toggle_steep()
	await get_tree().process_frame
	e.undo()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(e.failing_codes()).is_empty()
	assert_bool(e.board_3d.is_inside_tree()).is_true()
	remove_child(e)


# --- the launch script ------------------------------------------------------------------------------------

func test_the_launch_script_exits_2_without_an_argument_and_for_a_folder_without_a_map() -> void:
	var script := ProjectSettings.globalize_path("res://scripts/map-editor.sh")
	var out := []
	assert_int(OS.execute("bash", [script], out, true)).is_equal(2)
	out.clear()
	assert_int(OS.execute("bash", [script, "no_such_map_s13"], out, true)).is_equal(2)
	out.clear()
	assert_int(OS.execute("bash", [script, TestUserDir.path("map_editor_no_such_dir") + "/x"], out, true)).is_equal(2)
