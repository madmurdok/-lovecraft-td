class_name MapDefTest
extends SimTestBase
## LT-4 §3.1: map.json loads and derives the path; malformed maps are rejected with
## LT-3-style error paths (behaviours 14, 17).


func _load_map(rows: Array, width := -1, height := -1) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		own_map_in(dir, rows, {"width": width if width >= 0 else String(rows[0]).length(),
			"height": height if height >= 0 else rows.size()}))


func _assert_map_rejected(rows: Array, path: String, fragment: String) -> void:
	assert_rejected(_load_map(rows), MAP, path, fragment)


# --- the real map (LT-236: the shipped v3 hex map spit_01, read from data/map.json) -------

func _real_rows() -> Array:
	return _real_map_root()["rows"]


## Cells whose text character in the shipped rows is `ch`.
func _real_cells_of(m: MapDef, ch: String) -> Array[Vector2i]:
	var rows := _real_rows()
	var out: Array[Vector2i] = []
	for c in m.grid.cells():
		var t := m.grid.text_of(c)
		if String(rows[t.y])[t.x] == ch:
			out.append(c)
	return out


func test_real_map_loads() -> void:
	var root := _real_map_root()
	var m := real_config().map
	assert_int(m.version).is_equal(3)
	assert_str(m.grid.kind()).is_equal("hex")
	assert_bool(m.two_front).is_true()
	assert_int(m.width).is_equal(int(root["width"]))
	assert_int(m.height).is_equal(int(root["height"]))
	var starts := _real_cells_of(m, "S")
	assert_int(starts.size()).is_greater(0)
	assert_array(m.entries).contains_exactly_in_any_order(starts)
	# LT-228: the v3 lighthouse is the footprint's 4-cell diamond, every "L" of the rows.
	assert_array(m.lighthouse_cells()).contains_exactly_in_any_order(_real_cells_of(m, "L"))
	assert_int(m.lighthouse_cells().size()).is_equal(4)
	assert_int(m.max_height()).is_greater(0)
	assert_int(m.band_cells().size()).is_greater(0)
	assert_int(m.route_provider().ids().size()).is_equal(m.entries.size())


func test_real_map_every_entry_walks_to_l() -> void:
	var m := real_config().map
	var p := m.route_provider()
	var starts: Array[Vector2i] = []
	for id in p.ids():
		var cells := p.cells(id, PackedInt64Array())
		assert_array(cells).override_failure_message(id).is_not_empty()
		if cells.is_empty():
			continue
		starts.append(cells[0])
		# LT-228: a walk ends on the first lighthouse cell it reaches (the goal set).
		assert_bool(m.lighthouse_cells().has(cells[-1])).override_failure_message(id).is_true()
		var seen := {}
		for i in cells.size():
			var c: Vector2i = cells[i]
			assert_bool(seen.has(c)).override_failure_message("%s: %s twice" % [id, c]).is_false()
			seen[c] = true
			assert_int(m.kind_at(c)).is_equal(MapDef.Kind.PATH)
			if i > 0:
				assert_bool(m.grid.neighbours(cells[i - 1]).has(c)) \
					.override_failure_message("%s step %d" % [id, i]).is_true()
	assert_array(starts).contains_exactly_in_any_order(m.entries)


func test_real_map_buildable_cells() -> void:
	var m := real_config().map
	var rows := _real_rows()
	var buildable := 0
	for c in m.grid.cells():
		var t := m.grid.text_of(c)
		var want := String(rows[t.y])[t.x] == "."
		assert_bool(m.is_buildable(c)).override_failure_message(str(c)).is_equal(want)
		if want:
			buildable += 1
	assert_int(buildable).is_equal(_real_cells_of(m, ".").size())
	assert_int(buildable).is_greater(0)
	var p := m.route_provider()
	for id in p.ids():
		for c in p.cells(id, PackedInt64Array()):
			assert_bool(m.is_buildable(c)).is_false()
	for c in m.lighthouse_cells():
		assert_bool(m.is_buildable(c)).is_false()
	for c in m.entries:
		assert_bool(m.is_buildable(c)).is_false()
	assert_bool(m.is_buildable(Vector2i(-100, -100))).is_false()  # out of bounds


func test_custom_map_derives_path_in_walking_order() -> void:
	var r := _load_map([
		"S#..",
		".#..",
		".##L",
	])
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var path: Array = r.config.map.path
	assert_array(path).is_equal([Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1),
		Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)])


# --- rejections -------------------------------------------------------------

func test_rejects_wrong_row_count() -> void:
	assert_rejected(_load_map(["S##L", "...."], 4, 3), MAP, "rows", "expected 3 rows")


func test_rejects_wrong_row_width() -> void:
	assert_rejected(_load_map(["S##L", "..."], 4, 2), MAP, "rows[1]",
		"expected 4 characters")


func test_rejects_unknown_character() -> void:
	_assert_map_rejected(["S#xL"], "rows[0]", "unknown character \"x\" at column 2")


func test_rejects_bad_width_and_height() -> void:
	assert_rejected(_load_map(["S##L"], 0, 1), MAP, "width")
	assert_rejected(_load_map(["S##L"], 4, 0), MAP, "height")


func test_rejects_missing_or_duplicate_s() -> void:
	_assert_map_rejected([".##L"], "rows", "exactly one S")
	_assert_map_rejected(["S##L", "S..."], "rows", "exactly one S")


func test_rejects_missing_or_duplicate_l() -> void:
	_assert_map_rejected(["S##."], "rows", "exactly one L")
	_assert_map_rejected(["S##L", "...L"], "rows", "exactly one L")


func test_rejects_fork() -> void:
	_assert_map_rejected(["S###L", "..#.."], "rows[0]", "path forks at column 2")


func test_rejects_orphan_path_cell() -> void:
	_assert_map_rejected(["S###L", ".....", "..#.."], "rows[2]",
		"path cell at column 2 is not on the walk from S to L")


func test_rejects_disconnected_path() -> void:
	_assert_map_rejected(["S#.#L"], "rows[0]", "path from S ends at column 1 without reaching L")


func test_rejects_s_in_the_middle_of_the_path() -> void:
	_assert_map_rejected(["#S##L"], "rows[0]", "S must be a path end")


func test_rejects_l_in_the_middle_of_the_path() -> void:
	_assert_map_rejected(["S##L#"], "rows[0]", "L must be a path end")


func test_rejects_isolated_s() -> void:
	_assert_map_rejected(["S.#L"], "rows[0]", "S must be a path end")


# --- the "grid" key (LT-77 §6 behaviour 8) -----------------------------------------------

func test_grid_key_absent_loads_as_square() -> void:
	var r := _load_map(["S#..", ".#..", ".##L"])
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var m := r.config.map
	assert_str(m.grid.kind()).is_equal("square")
	assert_int(m.grid.cell_count()).is_equal(m.width * m.height)


func test_grid_key_square_loads() -> void:
	var r := load_edited(func(dir: String) -> void:
		own_map_in(dir, ["S#..", ".#..", ".##L"], {"grid": "square"}))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_str(r.config.map.grid.kind()).is_equal("square")


func test_grid_key_unregistered_kind_is_rejected_as_unknown() -> void:
	assert_rejected(load_json_edit(MAP, func(root: Dictionary) -> void: root["grid"] = "tri"),
		MAP, "grid", "unknown grid")


func test_other_unknown_map_keys_are_still_rejected() -> void:
	assert_rejected(load_json_edit(MAP, func(root: Dictionary) -> void: root["gridd"] = "square"),
		MAP, "gridd", "unknown field")


# --- a hex topology (LT-108 §6 item 5b, F6) -------------------------------------

## A MapDef on a factory-built HexGrid(4, 3), rows read in.
func _hex_map(rows: Array, r: ConfigReader) -> MapDef:
	var m := MapDef.new()
	m.width = 4
	m.height = 3
	m.grid = GridFactory.make("hex", 4, 3)
	m._read_rows(r, rows)
	return m


func test_hex_rows_read_into_axial_ids_and_the_path_follows_hex_neighbours() -> void:
	# text (1,0) -> (0,1) -> (0,2) is a square diagonal but hex-adjacent (odd-r rows)
	var r := ConfigReader.new("map.json")
	var m := _hex_map([".S..", "#..~", "L..."], r)
	assert_array(r.errors).is_empty()
	assert_object(m.spawn).is_equal(Vector2i(1, 0))  # text (1, 0)
	assert_object(m.lighthouse).is_equal(Vector2i(-1, 2))  # text (0, 2)
	assert_array(m.path).is_equal([Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 2)])
	assert_int(m.kind_at(Vector2i(-1, 2))).is_equal(MapDef.Kind.PATH)  # L
	assert_int(m.kind_at(Vector2i(0, 2))).is_equal(MapDef.Kind.BUILDABLE)  # text (1, 2)
	assert_int(m.kind_at(Vector2i(3, 1))).is_equal(MapDef.Kind.WATER)  # text (3, 1) "~"
	assert_int(m.kind_at(Vector2i(2, 2))).is_equal(MapDef.Kind.BUILDABLE)  # text (3, 2)
	assert_int(m.kind_at(Vector2i(3, 2))).is_equal(MapDef.Kind.WATER)  # text (4, 2): off board


func test_the_same_rows_on_square_are_not_connected() -> void:
	_assert_map_rejected([".S..", "#..~", "L..."], "rows[0]", "S must be a path end")


func test_a_hex_orphan_path_cell_is_named_by_its_text_column() -> void:
	var r := ConfigReader.new("map.json")
	_hex_map([".S..", "#...", "L..#"], r)  # text (3, 2) = axial (2, 2) is off the walk
	assert_array(r.errors).is_equal(
		["map.json: rows[2]: path cell at column 3 is not on the walk from S to L"])


# --- MapDef v2 (LT-171: LT-168 §6.1 I2, LT-18 §2 / §10) ----------------------------------------

## LT-171: a square grid whose index runs column by column, so ascending index differs from
## the text reading order (square and hex index both follow reading order).
class ColumnMajorGrid extends SquareGrid:
	func index(cell: Vector2i) -> int:
		return cell.x * _h + cell.y


func _real_map_root() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/map.json"))


## MapDef.parse on map.json fields; errors land in `r`.
func _parse(root: Dictionary, r: ConfigReader) -> MapDef:
	return MapDef.parse(r, root)


func _v2_root(rows: Array, grid := "") -> Dictionary:
	var root := {"version": 2, "width": String(rows[0]).length(), "height": rows.size(),
		"rows": rows}
	if not grid.is_empty():
		root["grid"] = grid
	return root


func _kind_rows(m: MapDef) -> Array[String]:
	var out: Array[String] = []
	for y in m.height:
		var s := ""
		for x in m.width:
			s += str(m.kind_at(Vector2i(x, y)))
		out.append(s)
	return out


func _assert_v2_errors(rows: Array, expected: Array) -> void:
	var r := ConfigReader.new("map.json")
	_parse(_v2_root(rows), r)
	assert_array(r.errors).contains_exactly_in_any_order(expected)


# behaviour 3: a v1 map's entries are [spawn], version 1

func test_v1_entries_are_the_spawn_and_version_is_1() -> void:
	var custom := _load_map(["S#..", ".#..", ".##L"])
	assert_bool(custom.ok).override_failure_message("\n".join(custom.errors)).is_true()
	assert_int(custom.config.map.version).is_equal(1)
	assert_array(custom.config.map.entries).is_equal([custom.config.map.spawn])
	assert_array(custom.config.map.entries).is_equal([Vector2i(0, 0)])


# behaviour 4: "^" is not a v1 character

func test_v1_rejects_rock() -> void:
	_assert_map_rejected(["S#^L"], "rows[0]", "unknown character \"^\" at column 2")
	var r := load_edited(func(dir: String) -> void:
		own_map_in(dir, ["S#^L"], {"version": 1}))
	assert_rejected(r, MAP, "rows[0]", "unknown character \"^\" at column 2")


# behaviour 5: v1 still rejects what v2 allows (several S, a fork, a loop)

func test_v1_still_rejects_two_entries_and_a_loop() -> void:
	_assert_map_rejected(["S#L", "S#."], "rows", "exactly one S (path start), got 2")
	_assert_map_rejected(["S###", "#..#", "###L"], "rows[0]", "S must be a path end")


# behaviours 6, 7, 8, 9, 10: v2 legend, several entries and a fork, entries, route ids

func test_v2_reads_the_legend_entries_and_route_ids() -> void:
	var r := ConfigReader.new("map.json")
	var m := _parse(_v2_root([
		"S#.^",
		"~#~.",
		"S##L",
	]), r)
	assert_array(r.errors).is_empty()
	assert_int(m.version).is_equal(2)
	assert_array(_kind_rows(m)).is_equal(["1103", "2120", "1111"])
	assert_bool(m.is_buildable(Vector2i(3, 0))).is_false()  # "^"
	assert_bool(m.is_buildable(Vector2i(2, 0))).is_true()  # "."
	assert_bool(m.is_buildable(Vector2i(0, 1))).is_false()  # "~"
	assert_array(m.entries).is_equal([Vector2i(0, 0), Vector2i(0, 2)])
	assert_that(m.spawn).is_equal(Vector2i(0, 0))
	assert_that(m.lighthouse).is_equal(Vector2i(3, 2))
	assert_array(Array(m.route_ids)).is_equal(["entry_1", "entry_2"])
	assert_array(m.path).is_empty()
	assert_dict(m.routes).is_empty()


func test_v2_allows_a_loop() -> void:
	var r := ConfigReader.new("map.json")
	var m := _parse(_v2_root(["S###", "#..#", "###L"]), r)
	assert_array(r.errors).is_empty()
	assert_array(Array(m.route_ids)).is_equal(["entry_1"])
	assert_array(m.path).is_empty()


func test_v2_entries_follow_ascending_grid_index() -> void:
	# column-major index: text (0, 1) is index 1, text (2, 0) is index 4
	var r := ConfigReader.new("map.json")
	var m := MapDef.new()
	m.version = 2
	m.width = 3
	m.height = 2
	m.grid = ColumnMajorGrid.new(3, 2)
	m._read_rows(r, ["##S", "S#L"])
	assert_array(r.errors).is_empty()
	assert_array(m.entries).is_equal([Vector2i(0, 1), Vector2i(2, 0)])
	assert_that(m.spawn).is_equal(Vector2i(0, 1))
	assert_array(Array(m.route_ids)).is_equal(["entry_1", "entry_2"])


func test_v2_map_loads_through_the_config_loader() -> void:
	var r := load_edited(func(dir: String) -> void:
		own_map_in(dir, ["S#.^", "~#~.", "S##L"], {"version": 2}))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_int(r.config.map.version).is_equal(2)


# load errors (v2)

func test_v2_rejects_a_map_without_s() -> void:
	_assert_v2_errors(["..#L"], ["map.json: rows: expected at least one S (entry), got 0"])


func test_v2_rejects_zero_or_several_l() -> void:
	_assert_v2_errors(["S##."], ["map.json: rows: expected exactly one L (lighthouse), got 0"])
	_assert_v2_errors(["S#LL"], ["map.json: rows: expected exactly one L (lighthouse), got 2"])


func test_v2_still_rejects_unknown_characters() -> void:
	_assert_v2_errors(["S#xL"], ["map.json: rows[0]: unknown character \"x\" at column 2"])


# behaviour 11: every entry must reach L; one error per entry that does not

func test_v2_rejects_each_entry_that_does_not_reach_l() -> void:
	var r := ConfigReader.new("map.json")
	var m := _parse(_v2_root([
		"S.S#L",
		".....",
		"S#...",
	]), r)
	assert_array(r.errors).contains_exactly_in_any_order([
		"map.json: rows[0]: S at column 0 does not reach L (no channel connects them)",
		"map.json: rows[2]: S at column 0 does not reach L (no channel connects them)"])
	assert_array(Array(m.route_ids)).is_empty()


func test_v2_rock_and_water_do_not_connect() -> void:
	_assert_v2_errors(["S^L"],
		["map.json: rows[0]: S at column 0 does not reach L (no channel connects them)"])
	_assert_v2_errors(["S~L"],
		["map.json: rows[0]: S at column 0 does not reach L (no channel connects them)"])


# behaviour 12: connectivity follows the grid's neighbours

func test_v2_connectivity_follows_hex_neighbours() -> void:
	# text (1,0) -> (0,1) -> (0,2) is a square diagonal but hex-adjacent (odd-r rows)
	var rows := [".S..", "#..~", "L..."]
	var hex := ConfigReader.new("map.json")
	var m := _parse(_v2_root(rows, "hex"), hex)
	assert_array(hex.errors).is_empty()
	assert_array(Array(m.route_ids)).is_equal(["entry_1"])
	_assert_v2_errors(rows,
		["map.json: rows[0]: S at column 1 does not reach L (no channel connects them)"])


# behaviour 13: invalid versions; rows are not read then

func test_rejects_invalid_versions() -> void:
	for c: Array in [
		[0, "map.json: version: must be >= 1, got 0"],
		[4, "map.json: version: must be <= 3, got 4"],  # LT-228: 3 is map v3
		[1.5, "map.json: version: expected integer, got 1.5"],
		["2", "map.json: version: expected number, got string"],
	]:
		var r := ConfigReader.new("map.json")
		var root := _v2_root(["S^xL"])  # bad in both legends: rows must not be read
		root["version"] = c[0]
		_parse(root, r)
		assert_array(r.errors).is_equal([c[1]])


func test_rejects_invalid_version_through_the_config_loader() -> void:
	assert_rejected(load_json_edit(MAP, func(root: Dictionary) -> void: root["version"] = 4),
		MAP, "version", "must be <= 3, got 4")


# behaviour 14: waves.json group routes are checked against the v2 route ids

func _load_v2_with_group_route(route: String) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		own_map_in(dir, ["S#.^", "~#~.", "S##L"], {"version": 2})
		edit(dir, "waves.json", func(d: Dictionary) -> void:
			d["waves"][0]["groups"][0]["route"] = route))


func test_v2_route_ids_are_accepted_as_wave_group_routes() -> void:
	var r := _load_v2_with_group_route("entry_2")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()


func test_v2_map_has_no_main_route_for_wave_groups() -> void:
	assert_rejected(_load_v2_with_group_route("main"), "waves.json",
		"waves[0].groups[0].route", "unknown route \"main\" (map routes: entry_1, entry_2)")
