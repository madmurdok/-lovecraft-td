class_name Board3DTerraceTest
extends GdUnitTestSuite
## LT-162 (LT-149 §3 D5, §7 F3): Board3D shows exactly one of BoardPlane / BoardTerrace. A map
## with a raised cell (hex or square) shows the terrace; an all-flat map keeps the plane; a hex
## map waits for its own look (the look follows the map one draw later); a new map rebuilds;
## the terrace is one surface (as many draw calls as the plane) with an sRGB vertex-colour
## material.

const SQ_RAISED: Array = ["S#L", "~.~", "~~~"]
const SQ_RAISED_2: Array = ["S#L", "...", "~~~"]
const SQ_FLAT: Array = ["S#L", "~~~", "~~~"]
const HEX_RAISED: Array = [".S..", "#..~", "L..."]

var _map_now: MapDef
var _view: BoardView
var _board: Board3D


func _map(kind: String, rows: Array) -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


## A Board3D in the tree whose map_source returns `_map_now`; `look` is the view's look.
func _start(m: MapDef, look: CellLook) -> void:
	_map_now = m
	_view = BoardView.new()
	_view.grid = m.grid
	_view.look = look
	_view.proj = BoardProjection.new()
	var holder := Node2D.new()
	add_child(holder)
	auto_free(holder)
	var ground := Node2D.new()
	holder.add_child(ground)
	_board = Board3D.new(_view, ground)
	_board.map_source = func() -> MapDef: return _map_now
	add_child(_board)
	auto_free(_board)
	_board._process(0.0)


func _one_shown() -> void:
	assert_bool(_board.board_plane.visible != _board.board_terrace.visible).is_true()


func test_square_map_with_a_raised_cell_shows_only_the_terrace() -> void:
	_start(_map("square", SQ_RAISED), null)
	_one_shown()
	assert_bool(_board.board_terrace.visible).is_true()
	assert_int(_board.terrace_tris).is_equal(4 + 8 + 2)
	assert_object(_board.board_terrace.mesh).is_not_null()


func test_flat_map_keeps_the_plane() -> void:
	_start(_map("square", SQ_FLAT), null)
	_one_shown()
	assert_bool(_board.board_plane.visible).is_true()
	assert_int(_board.terrace_tris).is_equal(0)
	assert_object(_board.board_terrace.mesh).is_null()


func test_hex_map_with_its_own_look_shows_the_terrace() -> void:
	var m := _map("hex", HEX_RAISED)
	_start(m, CellLook.for_map(m))
	_one_shown()
	assert_bool(_board.board_terrace.visible).is_true()
	assert_int(_board.terrace_tris).is_greater(0)


func test_hex_map_waits_for_its_own_look() -> void:
	var m := _map("hex", HEX_RAISED)
	_start(m, null)  # the look has not caught up with the map yet
	_one_shown()
	assert_bool(_board.board_plane.visible).is_true()
	assert_int(_board.terrace_tris).is_equal(0)
	# a look of another grid is not this map's look either
	var other := _map("hex", HEX_RAISED)
	_view.look = CellLook.for_map(other)
	_board._process(0.0)
	assert_bool(_board.board_plane.visible).is_true()
	assert_int(_board.terrace_tris).is_equal(0)
	_view.look = CellLook.for_map(m)  # its own look arrives
	_board._process(0.0)
	_one_shown()
	assert_bool(_board.board_terrace.visible).is_true()
	assert_int(_board.terrace_tris).is_greater(0)


func test_a_new_map_rebuilds_the_terrace() -> void:
	_start(_map("square", SQ_FLAT), null)
	assert_bool(_board.board_plane.visible).is_true()
	_map_now = _map("square", SQ_RAISED)
	_view.grid = _map_now.grid
	_board._process(0.0)
	_one_shown()
	assert_int(_board.terrace_tris).is_equal(4 + 8 + 2)
	var first := _board.board_terrace.mesh
	_map_now = _map("square", SQ_RAISED_2)
	_view.grid = _map_now.grid
	_board._process(0.0)
	_one_shown()
	assert_int(_board.terrace_tris).is_equal(3 * 4 + 8 * 2 + 2)
	assert_object(_board.board_terrace.mesh).is_not_same(first)
	_map_now = _map("square", SQ_FLAT)
	_view.grid = _map_now.grid
	_board._process(0.0)
	assert_bool(_board.board_plane.visible).is_true()
	assert_int(_board.terrace_tris).is_equal(0)


func test_the_same_map_does_not_rebuild() -> void:
	_start(_map("square", SQ_RAISED), null)
	var first := _board.board_terrace.mesh
	_board._process(0.0)
	assert_object(_board.board_terrace.mesh).is_same(first)


func test_terrace_is_one_surface_like_the_plane() -> void:
	_start(_map("square", SQ_RAISED), null)
	assert_int(_board.board_terrace.mesh.get_surface_count()).is_equal(1)
	assert_int(_board.board_plane.mesh.get_surface_count()).is_equal(1)


func test_terrace_material_reads_vertex_colours_as_srgb() -> void:
	_start(_map("square", SQ_RAISED), null)
	var tm := _board.board_terrace.material_override as StandardMaterial3D
	assert_bool(tm.vertex_color_use_as_albedo).is_true()
	assert_bool(tm.vertex_color_is_srgb).is_true()
	assert_object(tm.albedo_texture).is_same((_board.board_plane.material_override
			as StandardMaterial3D).albedo_texture)
