class_name MapDefTest
extends SimTestBase
## LT-4 §3.1: map.json loads and derives the path; malformed maps are rejected with
## LT-3-style error paths (behaviours 14, 17).


func _load_map(rows: Array, width := -1, height := -1) -> ConfigLoadResult:
	return load_json_edit(MAP, func(root: Dictionary) -> void:
		root["width"] = width if width >= 0 else String(rows[0]).length()
		root["height"] = height if height >= 0 else rows.size()
		root["rows"] = rows)


func _assert_map_rejected(rows: Array, path: String, fragment: String) -> void:
	assert_rejected(_load_map(rows), MAP, path, fragment)


# --- the real map -----------------------------------------------------------

func test_real_map_loads() -> void:
	var m := real_config().map
	assert_int(m.width).is_equal(24)
	assert_int(m.height).is_equal(14)
	assert_int(m.path.size()).is_equal(41)
	assert_that(m.path[0]).is_equal(m.spawn)
	assert_that(m.path[-1]).is_equal(m.lighthouse)
	assert_that(m.spawn).is_equal(Vector2i(0, 1))
	assert_that(m.lighthouse).is_equal(Vector2i(21, 10))


func test_real_map_path_is_a_simple_4_connected_walk() -> void:
	var m := real_config().map
	var seen := {}
	for i in m.path.size():
		var c: Vector2i = m.path[i]
		assert_bool(seen.has(c)).is_false()
		seen[c] = true
		assert_int(m.kind_at(c)).is_equal(MapDef.Kind.PATH)
		if i > 0:
			var d: Vector2i = c - m.path[i - 1]
			assert_int(absi(d.x) + absi(d.y)).is_equal(1)
	# Every path cell of the grid is on the walk (no orphans).
	var path_cells := 0
	for y in m.height:
		for x in m.width:
			if m.kind_at(Vector2i(x, y)) == MapDef.Kind.PATH:
				path_cells += 1
	assert_int(path_cells).is_equal(m.path.size())


func test_real_map_buildable_cells() -> void:
	var m := real_config().map
	assert_bool(m.is_buildable(m.lighthouse)).is_false()
	assert_bool(m.is_buildable(m.spawn)).is_false()
	for c in m.path:
		assert_bool(m.is_buildable(c)).is_false()
	assert_bool(m.is_buildable(Vector2i(0, 2))).is_true()  # "." row 2
	assert_bool(m.is_buildable(Vector2i(0, 0))).is_false()  # "~"
	assert_bool(m.is_buildable(Vector2i(-1, 2))).is_false()  # out of bounds
	assert_int(m.kind_at(Vector2i(24, 0))).is_equal(MapDef.Kind.WATER)
	var buildable := 0
	for y in m.height:
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				buildable += 1
	assert_int(buildable).is_between(100, 140)  # GDD target ~120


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
	var m := real_config().map
	assert_str(m.grid.kind()).is_equal("square")
	assert_int(m.grid.cell_count()).is_equal(m.width * m.height)


func test_grid_key_square_loads() -> void:
	var r := load_json_edit(MAP, func(root: Dictionary) -> void: root["grid"] = "square")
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

## LT-171: data/map.json as parsed before map v2 (8bef883, release-0.18.0), dumped from that
## commit's MapDef: the S ... L walk and kind_at per text row (0 BUILDABLE, 1 PATH, 2 WATER).
const V1_PATH: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
	Vector2i(5, 1), Vector2i(5, 2), Vector2i(5, 3), Vector2i(5, 4), Vector2i(5, 5),
	Vector2i(6, 5), Vector2i(7, 5), Vector2i(8, 5), Vector2i(9, 5), Vector2i(10, 5),
	Vector2i(11, 5), Vector2i(12, 5), Vector2i(12, 6), Vector2i(12, 7), Vector2i(12, 8),
	Vector2i(12, 9), Vector2i(13, 9), Vector2i(14, 9), Vector2i(15, 9), Vector2i(16, 9),
	Vector2i(17, 9), Vector2i(18, 9), Vector2i(18, 8), Vector2i(18, 7), Vector2i(18, 6),
	Vector2i(18, 5), Vector2i(18, 4), Vector2i(19, 4), Vector2i(20, 4), Vector2i(21, 4),
	Vector2i(21, 5), Vector2i(21, 6), Vector2i(21, 7), Vector2i(21, 8), Vector2i(21, 9),
	Vector2i(21, 10)]
const V1_KIND_ROWS: Array[String] = [
	"222222222222222222222222",
	"111111222222222222222222",
	"000001000000022222222222",
	"000001000000000000000022",
	"000001000000000000111122",
	"000001111111100000100122",
	"000000000000100000100122",
	"222200000000100000100122",
	"222200000000100000100122",
	"222200000000111111100122",
	"222222222222222222222122",
	"222222222222222222222222",
	"222222222222222222222222",
	"222222222222222222222222"]
## sha256 of var_to_str of _v1_state(map) at 8bef883 (same dump).
const V1_STATE_SHA := "59a4a78b38a4986d8e6f2e3c495c023116a8d9684184fa7cf6bb10457e73bb1d"


## LT-171: a square grid whose index runs column by column, so ascending index differs from
## the text reading order (square and hex index both follow reading order).
class ColumnMajorGrid extends SquareGrid:
	func index(cell: Vector2i) -> int:
		return cell.x * _h + cell.y


## The state a v1 map had before map v2, in the order of the 8bef883 dump.
func _v1_state(m: MapDef) -> Array:
	var p := m.route_provider()
	return [m.width, m.height, m.spawn, m.lighthouse, m.path, m.routes, m.route_ids,
		m.grid.kind(), m._kinds, p.ids(), p.cells(MapDef.DEFAULT_ROUTE, PackedInt64Array())]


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


# behaviour 1: a map without `version` parses exactly as before map v2

func test_v1_real_map_state_is_unchanged_from_before_map_v2() -> void:
	var m := real_config().map
	assert_array(m.path).is_equal(V1_PATH)
	assert_array(_kind_rows(m)).is_equal(V1_KIND_ROWS)
	assert_dict(m.routes).is_equal({MapDef.DEFAULT_ROUTE: V1_PATH})
	assert_array(Array(m.route_ids)).is_equal([MapDef.DEFAULT_ROUTE])
	assert_str(var_to_str(_v1_state(m)).sha256_text()).is_equal(V1_STATE_SHA)


# behaviour 2: "version": 1 is the same as no version

func test_v1_explicit_version_1_parses_like_absent() -> void:
	var root := _real_map_root()
	assert_bool(root.has("version")).is_false()
	var r := ConfigReader.new("map.json")
	var absent := _parse(root, r)
	root["version"] = 1
	var explicit := _parse(root, r)
	assert_array(r.errors).is_empty()
	assert_str(var_to_str(_v1_state(explicit))).is_equal(var_to_str(_v1_state(absent)))
	assert_str(var_to_str(_v1_state(explicit)).sha256_text()).is_equal(V1_STATE_SHA)
	assert_int(explicit.version).is_equal(1)
	assert_array(explicit.entries).is_equal(absent.entries)


func test_v1_explicit_version_1_loads_through_the_config_loader() -> void:
	var r := load_json_edit(MAP, func(root: Dictionary) -> void: root["version"] = 1)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_array(r.config.map.path).is_equal(V1_PATH)


# behaviour 3: a v1 map's entries are [spawn], version 1

func test_v1_entries_are_the_spawn_and_version_is_1() -> void:
	var m := real_config().map
	assert_int(m.version).is_equal(1)
	assert_array(m.entries).is_equal([m.spawn])
	var custom := _load_map(["S#..", ".#..", ".##L"])
	assert_bool(custom.ok).override_failure_message("\n".join(custom.errors)).is_true()
	assert_array(custom.config.map.entries).is_equal([Vector2i(0, 0)])


# behaviour 4: "^" is not a v1 character

func test_v1_rejects_rock() -> void:
	_assert_map_rejected(["S#^L"], "rows[0]", "unknown character \"^\" at column 2")
	var r := load_json_edit(MAP, func(root: Dictionary) -> void:
		root["version"] = 1
		root["width"] = 4
		root["height"] = 1
		root["rows"] = ["S#^L"])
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
	var r := load_json_edit(MAP, func(root: Dictionary) -> void:
		root.merge(_v2_root(["S#.^", "~#~.", "S##L"]), true))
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
		[3, "map.json: version: must be <= 2, got 3"],
		[1.5, "map.json: version: expected integer, got 1.5"],
		["2", "map.json: version: expected number, got string"],
	]:
		var r := ConfigReader.new("map.json")
		var root := _v2_root(["S^xL"])  # bad in both legends: rows must not be read
		root["version"] = c[0]
		_parse(root, r)
		assert_array(r.errors).is_equal([c[1]])


func test_rejects_invalid_version_through_the_config_loader() -> void:
	assert_rejected(load_json_edit(MAP, func(root: Dictionary) -> void: root["version"] = 3),
		MAP, "version", "must be <= 2, got 3")


# behaviour 14: waves.json group routes are checked against the v2 route ids

func _load_v2_with_group_route(route: String) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void:
			root.merge(_v2_root(["S#.^", "~#~.", "S##L"]), true))
		edit(dir, "waves.json", func(d: Dictionary) -> void:
			d["waves"][0]["groups"][0]["route"] = route))


func test_v2_route_ids_are_accepted_as_wave_group_routes() -> void:
	var r := _load_v2_with_group_route("entry_2")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()


func test_v2_map_has_no_main_route_for_wave_groups() -> void:
	assert_rejected(_load_v2_with_group_route("main"), "waves.json",
		"waves[0].groups[0].route", "unknown route \"main\" (map routes: entry_1, entry_2)")
