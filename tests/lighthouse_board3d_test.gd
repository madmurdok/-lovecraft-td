class_name LighthouseBoard3DTest
extends GdUnitTestSuite
## LT-217 S9 (docs/design/LT-217-lighthouse-3d.md §10, Board3D row): Board3D builds one
## Lighthouse3D on a hex map at lighthouse_centre(), rebuilds it on a map change and keeps none on
## a square map. Written from the spec and the S8 behaviour list. No frames, no timers: _process(0)
## is called by hand.

const DIAMOND := "res://tests/fixtures/maps/v3_diamond"
const ONE_L: Array = [".S..", "#..~", "L..."]  ## a hex map with a single L (v1/v2 style)
const SQUARE: Array = ["S#L", "~.~", "~~~"]

var _map_now: MapDef
var _board: Board3D
var _view: BoardView


func _diamond() -> MapDef:
	var root: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("%s/map.json" % DIAMOND))
	var errors: Array[String] = []
	var m := MapDef.parse_root(root, errors)
	assert_array(errors).is_empty()
	return m


func _map(kind: String, rows: Array) -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


func _start(m: MapDef) -> void:
	_map_now = m
	_view = BoardView.new()
	_view.grid = m.grid
	_view.look = CellLook.for_map(m)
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


func _switch(m: MapDef) -> void:
	_map_now = m
	_view.grid = m.grid
	_view.look = CellLook.for_map(m)
	_board._process(0.0)


func _lighthouses() -> Array[Node]:
	return _board.find_children("*", "Lighthouse3D", true, false)


func _assert_at_centre(m: MapDef) -> void:
	var lh := _board.lighthouse
	assert_bool(lh.visible).is_true()
	assert_bool(lh.is_built()).is_true()
	var c := m.lighthouse_centre()
	assert_float(lh.position.x).is_equal_approx(c.x, 1e-4)
	assert_float(lh.position.y).is_equal_approx(0.0, 1e-4)
	assert_float(lh.position.z).is_equal_approx(c.y, 1e-4)


func test_a_lighthouse_node_exists_from_the_start_hidden_and_unbuilt() -> void:
	var holder := Node2D.new()
	add_child(holder)
	auto_free(holder)
	var v := BoardView.new()
	v.proj = BoardProjection.new()
	var b := Board3D.new(v, holder)
	add_child(b)
	auto_free(b)
	assert_object(b.lighthouse).is_not_null()
	assert_str(b.lighthouse.name).is_equal("Lighthouse")
	assert_bool(b.lighthouse.visible).is_false()
	assert_bool(b.lighthouse.is_built()).is_false()


func test_a_hex_map_gets_one_lighthouse_at_the_diamond_centre() -> void:
	var m := _diamond()
	_start(m)
	assert_int(m.lighthouse_cells().size()).is_equal(4)
	assert_int(_lighthouses().size()).is_equal(1)
	assert_object(_lighthouses()[0]).is_same(_board.lighthouse)
	_assert_at_centre(m)


func test_a_one_l_hex_map_gets_one_lighthouse_at_its_cell_centre() -> void:
	var m := _map("hex", ONE_L)
	_start(m)
	assert_int(m.lighthouse_cells().size()).is_equal(1)
	assert_int(_lighthouses().size()).is_equal(1)
	_assert_at_centre(m)
	var cell := m.lighthouse
	assert_float(_board.lighthouse.position.x).is_equal_approx(m.grid.centre(cell).x, 1e-4)
	assert_float(_board.lighthouse.position.z).is_equal_approx(m.grid.centre(cell).y, 1e-4)


func test_a_square_map_has_no_building() -> void:
	_start(_map("square", SQUARE))
	assert_bool(_board.lighthouse.visible).is_false()
	assert_bool(_board.lighthouse.is_built()).is_false()
	assert_int(_lighthouses().size()).is_equal(1)  # the node stays; it is only hidden


func test_a_map_change_moves_the_one_building_to_the_new_centre() -> void:
	var one := _map("hex", ONE_L)
	_start(one)
	var before := _board.lighthouse.position
	var m := _diamond()
	_switch(m)
	assert_int(_lighthouses().size()).is_equal(1)
	_assert_at_centre(m)
	assert_vector(_board.lighthouse.position).is_not_equal(before)


func test_a_change_from_hex_to_square_hides_it_and_back_shows_it() -> void:
	var m := _diamond()
	_start(m)
	_switch(_map("square", SQUARE))
	assert_bool(_board.lighthouse.visible).is_false()
	_switch(m)
	_assert_at_centre(m)
