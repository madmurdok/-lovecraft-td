class_name BandAnnexesTest
extends GdUnitTestSuite
## LT-257 (docs/design/LT-257-annexes-on-board.md §2, §4): the built annexes on their band cells
## in the 3D board. Written from the spec. No frames, no timers: Board3D._process(0) is called by
## hand. Room cards are fixtures (assets/rooms has no art yet): tests/fixtures/room_art.

const FIX := "res://tests/fixtures/room_art"
const SRC := "res://scenes/board/band_annexes.gd"
const ROWS: Array = ["S#L", "~.~", "~~~"]  ## square map with raised cells
const RAISED := Vector2i(1, 1)  ## a raised cell of ROWS (height checked in the first test)
const FLAT := Vector2i(1, 0)
const AMB := Color(0.4, 0.5, 0.7)

var _map_now: MapDef
var _rooms_now: Dictionary = {}
var _view: BoardView
var _board: Board3D


func _map(rows: Array) -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make("square", m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


func _view_of(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	return v


## A BandAnnexes in the tree on `ROWS`, its art swapped for the fixture set or empty.
func _annexes(with_art: bool) -> BandAnnexes:
	_map_now = _map(ROWS)
	_view = _view_of(_map_now)
	var a := BandAnnexes.new()
	a.art = BuildingArt.new(FIX, false) if with_art else BuildingArt.new("res://tests/no_room_art")
	add_child(a)
	auto_free(a)
	return a


func _card_node(a: BandAnnexes, id: String) -> Node3D:
	return a.get_node_or_null("Annex_" + id) as Node3D


func _centre3(cell: Vector2i, v: BoardView) -> Vector3:
	var c := v.grid.centre(cell)
	return Vector3(c.x, v.cell_h(cell), c.y)


# --- 1. position -------------------------------------------------------------------------------

func test_each_annex_stands_at_its_cells_foot_point() -> void:
	var a := _annexes(true)
	assert_float(_view.cell_h(RAISED)).is_greater(0.0)  # the fixture map really has height
	assert_float(_view.cell_h(FLAT)).is_equal(0.0)
	a.show_rooms({"fx_a": RAISED, "fx_b": FLAT}, _view)
	for pair: Array in [["fx_a", RAISED], ["fx_b", FLAT]]:
		var want := _centre3(pair[1], _view)
		var n := _card_node(a, pair[0])
		assert_object(n).is_not_null()
		assert_vector(n.position).is_equal_approx(want, Vector3(1e-4, 1e-4, 1e-4))
		assert_vector(a.feet[pair[0]]).is_equal_approx(want, Vector3(1e-4, 1e-4, 1e-4))


func test_hut_annexes_stand_at_their_foot_points_too() -> void:
	var a := _annexes(false)
	a.show_rooms({"nohut": RAISED}, _view)
	var want := _centre3(RAISED, _view)
	assert_vector(a.feet["nohut"]).is_equal_approx(want, Vector3(1e-4, 1e-4, 1e-4))
	var box := a.huts.mesh.get_aabb()
	assert_float(box.position.y).is_equal_approx(want.y, 1e-4)  # the hut's base is the foot
	assert_float(box.get_center().x).is_equal_approx(want.x, 1e-4)
	assert_float(box.get_center().z).is_equal_approx(want.z, 1e-4)


func test_floor_rooms_get_no_annex() -> void:
	var a := _annexes(true)
	a.show_rooms({"keepers_quarters": 0, "fx_a": RAISED, "lib": 2}, _view)
	assert_array(a.feet.keys()).contains_exactly(["fx_a"])
	assert_object(_card_node(a, "keepers_quarters")).is_null()
	assert_object(_card_node(a, "lib")).is_null()
	assert_int(a.get_child_count()).is_equal(2)  # Huts + the one card


func test_only_floor_rooms_leave_the_node_hidden() -> void:
	var a := _annexes(true)
	a.show_rooms({"keepers_quarters": 0}, _view)
	assert_bool(a.visible).is_false()
	assert_object(a.huts.mesh).is_null()


# --- 2. card or placeholder --------------------------------------------------------------------

func test_a_room_with_art_is_a_card_and_not_a_hut() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED}, _view)
	assert_object(_card_node(a, "fx_a")).is_not_null()
	assert_object(a.huts.mesh).is_null()
	assert_bool(a.visible).is_true()


func test_a_room_without_art_is_a_hut_and_not_a_card() -> void:
	var a := _annexes(true)
	a.show_rooms({"no_art_room": RAISED}, _view)
	assert_object(_card_node(a, "no_art_room")).is_null()
	assert_object(a.huts.mesh).is_not_null()
	assert_bool(a.huts.visible).is_true()
	assert_bool(a.visible).is_true()


func test_cards_and_huts_mix_and_all_huts_share_one_mesh() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "h1": FLAT, "h2": Vector2i(0, 1)}, _view)
	assert_object(_card_node(a, "fx_a")).is_not_null()
	assert_int(a.huts.mesh.get_surface_count()).is_equal(1)
	var one := _annexes(false)
	one.show_rooms({"h1": FLAT}, _view)
	var tris_one := (one.huts.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var tris_two := (a.huts.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	assert_int(tris_two).is_equal(tris_one * 2)  # two huts, one mesh


func test_card_quad_is_canvas_over_px_per_cell_with_anchor_on_the_foot() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "fx_b": FLAT}, _view)
	# fixture canvas 160 x 128 at 160 px per cell; anchors (80,120) and (60,100)
	for case: Array in [["fx_a", Vector2(80, 120)], ["fx_b", Vector2(60, 100)]]:
		var quad := (_card_node(a, case[0]).get_node("Card") as MeshInstance3D).mesh as QuadMesh
		assert_vector(quad.size).is_equal_approx(Vector2(1.0, 0.8), Vector2(1e-4, 1e-4))
		var anchor: Vector2 = case[1]
		# the anchor's point of the quad (x right, y up from the quad's centre) is the origin
		var anchor_in_quad := Vector2(anchor.x / 160.0 - 0.5, 0.4 - anchor.y / 160.0)
		assert_float(quad.center_offset.x + anchor_in_quad.x).is_equal_approx(0.0, 1e-4)
		assert_float(quad.center_offset.y + anchor_in_quad.y).is_equal_approx(0.0, 1e-4)


func test_card_is_a_billboard_with_alpha_scissor() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED}, _view)
	var mat := (_card_node(a, "fx_a").get_node("Card") as MeshInstance3D).material_override \
			as StandardMaterial3D
	assert_int(mat.billboard_mode).is_equal(BaseMaterial3D.BILLBOARD_ENABLED)
	assert_int(mat.transparency).is_equal(BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR)
	assert_float(mat.alpha_scissor_threshold).is_equal(0.5)


func test_glow_layer_only_when_the_card_has_one_and_is_depth_tested_additive() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "fx_b": FLAT}, _view)
	assert_object(_card_node(a, "fx_b").get_node_or_null("Glow")).is_null()
	var glow := _card_node(a, "fx_a").get_node("Glow") as MeshInstance3D
	var gm := glow.material_override as StandardMaterial3D
	assert_int(gm.blend_mode).is_equal(BaseMaterial3D.BLEND_MODE_ADD)
	assert_bool(gm.no_depth_test).is_false()


# --- 3. size on screen (§2.6) ------------------------------------------------------------------

func test_card_size_on_screen_at_31_and_78_px_per_cell() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED}, _view)
	var quad := (_card_node(a, "fx_a").get_node("Card") as MeshInstance3D).mesh as QuadMesh
	for cell_px: float in [31.0, 78.0]:
		# the art is <= 128 art px wide (0.8 cell) and the canvas 0.8 cell tall
		assert_float(quad.size.y * cell_px).is_less_equal(0.8 * cell_px + 1e-3)
	assert_float(quad.size.y * 31.0).is_less_equal(25.0)
	assert_float(quad.size.y * 78.0).is_less_equal(63.0)


func test_hut_size_on_screen_at_31_and_78_px_per_cell() -> void:
	var a := _annexes(false)
	a.show_rooms({"h": FLAT}, _view)
	var box := a.huts.mesh.get_aabb()
	# spec: about 16 x 16 px at 31 px per cell, 39 x 40 px at 78
	assert_float(box.size.x * 31.0).is_between(14.0, 17.0)
	assert_float(box.size.y * 31.0).is_between(14.0, 17.0)
	assert_float(box.size.x * 78.0).is_between(37.0, 41.0)
	assert_float(box.size.y * 78.0).is_between(38.0, 42.0)


# --- 4. sell / rebuild -------------------------------------------------------------------------

func test_a_sold_annex_is_gone_and_a_rebuilt_one_comes_back() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "fx_b": FLAT}, _view)
	a.show_rooms({"fx_b": FLAT}, _view)  # fx_a sold
	assert_object(_card_node(a, "fx_a")).is_null()
	assert_bool(a.feet.has("fx_a")).is_false()
	assert_object(_card_node(a, "fx_b")).is_not_null()
	a.show_rooms({"fx_a": Vector2i(0, 1), "fx_b": FLAT}, _view)  # rebuilt, maybe on another cell
	var n := _card_node(a, "fx_a")
	assert_object(n).is_not_null()
	assert_vector(n.position).is_equal_approx(_centre3(Vector2i(0, 1), _view),
			Vector3(1e-4, 1e-4, 1e-4))


func test_selling_the_last_annex_hides_the_node_and_clears_the_huts() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "h": FLAT}, _view)
	a.show_rooms({}, _view)
	assert_bool(a.visible).is_false()
	assert_object(a.huts.mesh).is_null()
	assert_int(a.get_child_count()).is_equal(1)  # only Huts
	assert_bool(a.feet.is_empty()).is_true()


# --- 5. rebuild only on change -----------------------------------------------------------------

func test_the_same_rooms_do_not_rebuild() -> void:
	var a := _annexes(true)
	var rooms := {"fx_a": RAISED, "k": 0}
	a.show_rooms(rooms, _view)
	var n := a.rebuilds
	var card := _card_node(a, "fx_a")
	a.show_rooms(rooms.duplicate(), _view)  # equal by value, another object
	a.show_rooms(rooms, _view)
	assert_int(a.rebuilds).is_equal(n)
	assert_object(_card_node(a, "fx_a")).is_same(card)


func test_a_changed_cell_or_id_or_floor_rebuilds() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "k": 0}, _view)
	var n := a.rebuilds
	a.show_rooms({"fx_a": FLAT, "k": 0}, _view)
	assert_int(a.rebuilds).is_equal(n + 1)
	a.show_rooms({"fx_b": FLAT, "k": 0}, _view)
	assert_int(a.rebuilds).is_equal(n + 2)
	a.show_rooms({"fx_b": FLAT, "k": 1}, _view)  # a floor room moved: accepted extra rebuild
	assert_int(a.rebuilds).is_equal(n + 3)


func test_a_new_map_or_a_new_grid_rebuilds_with_the_new_heights() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED}, _view)
	var n := a.rebuilds
	var flat := _map(["S.L", "~~~", "~~~"])
	var v2 := _view_of(flat)
	a.show_rooms({"fx_a": RAISED}, v2)  # the same rooms on another view/map
	assert_int(a.rebuilds).is_equal(n + 1)
	assert_float(v2.cell_h(RAISED)).is_not_equal(_view.cell_h(RAISED))  # the maps differ in height
	assert_float(a.feet["fx_a"].y).is_equal_approx(v2.cell_h(RAISED), 1e-4)
	# the same view object, its grid replaced (commit 2efca0f): feet follow the new centres
	var m3 := _map(["S#L#", "~.~.", "~~~~"])
	v2.map = m3
	v2.grid = m3.grid
	var n2 := a.rebuilds
	a.show_rooms({"fx_a": RAISED}, v2)
	assert_int(a.rebuilds).is_equal(n2 + 1)
	assert_vector(a.feet["fx_a"]).is_equal_approx(_centre3(RAISED, v2), Vector3(1e-4, 1e-4, 1e-4))
	var n3 := a.rebuilds
	var g := m3.grid
	v2.grid = GridFactory.make("square", 4, 3)  # a grid change alone (map unchanged)
	assert_object(v2.grid).is_not_same(g)
	a.show_rooms({"fx_a": RAISED}, v2)
	assert_int(a.rebuilds).is_equal(n3 + 1)


# --- 6. light ----------------------------------------------------------------------------------

func test_day_and_night_light_on_cards_glow_and_huts() -> void:
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED, "h": FLAT}, _view)
	a.set_light(Color.WHITE, 0.0)
	var card := (_card_node(a, "fx_a").get_node("Card") as MeshInstance3D).material_override \
			as StandardMaterial3D
	var glow := _card_node(a, "fx_a").get_node("Glow") as MeshInstance3D
	assert_bool(glow.visible).is_false()
	assert_float(a.hut_material.get_shader_parameter("night")).is_equal(0.0)
	a.set_light(AMB, 1.0)
	assert_bool(card.albedo_color.is_equal_approx(Color(AMB.r, AMB.g, AMB.b))).is_true()
	assert_bool(glow.visible).is_true()
	assert_float((glow.material_override as StandardMaterial3D).albedo_color.a).is_equal(1.0)
	assert_float(a.hut_material.get_shader_parameter("night")).is_equal(1.0)
	var amb: Vector3 = a.hut_material.get_shader_parameter("ambient")
	assert_vector(amb).is_equal_approx(Vector3(AMB.r, AMB.g, AMB.b), Vector3(1e-4, 1e-4, 1e-4))
	a.set_light(AMB, 0.4)
	assert_float((glow.material_override as StandardMaterial3D).albedo_color.a).is_equal_approx(
			0.4, 1e-4)


func test_light_is_reapplied_after_a_rebuild() -> void:
	var a := _annexes(true)
	a.set_light(AMB, 1.0)  # before anything is built
	a.show_rooms({"fx_a": RAISED}, _view)
	var card := (_card_node(a, "fx_a").get_node("Card") as MeshInstance3D).material_override \
			as StandardMaterial3D
	assert_bool(card.albedo_color.is_equal_approx(Color(AMB.r, AMB.g, AMB.b))).is_true()
	assert_bool((_card_node(a, "fx_a").get_node("Glow") as MeshInstance3D).visible).is_true()
	a.show_rooms({"fx_a": FLAT}, _view)  # rebuilt: fresh materials
	var card2 := (_card_node(a, "fx_a").get_node("Card") as MeshInstance3D).material_override \
			as StandardMaterial3D
	assert_bool(card2.albedo_color.is_equal_approx(Color(AMB.r, AMB.g, AMB.b))).is_true()
	assert_float(a.hut_material.get_shader_parameter("night")).is_equal(1.0)


func test_the_annexes_have_no_sanity_tint_of_their_own() -> void:
	for line in FileAccess.get_file_as_string(SRC).to_lower().split("\n"):
		if not line.strip_edges().begins_with("#"):  # the header comment mentions it
			assert_bool(line.contains("sanity")).override_failure_message(line).is_false()
	var a := _annexes(true)
	a.show_rooms({"fx_a": RAISED}, _view)
	a.set_light(Color.WHITE, 0.0)
	var card := (_card_node(a, "fx_a").get_node("Card") as MeshInstance3D).material_override \
			as StandardMaterial3D
	assert_bool(card.albedo_color.is_equal_approx(Color.WHITE)).is_true()  # the ambient and nothing else


# --- 7. in Board3D: fed by rooms_source --------------------------------------------------------

func _board_with_art() -> void:
	_map_now = _map(ROWS)
	_view = _view_of(_map_now)
	var holder := Node2D.new()
	add_child(holder)
	auto_free(holder)
	var ground := Node2D.new()
	holder.add_child(ground)
	_board = Board3D.new(_view, ground)
	_board.map_source = func() -> MapDef: return _map_now
	_board.rooms_source = func() -> Dictionary: return _rooms_now
	_rooms_now = {}
	add_child(_board)
	auto_free(_board)
	_board.annexes.art = BuildingArt.new(FIX, false)  # before the first show_rooms of a non-empty set


func test_board_shows_sells_and_clears_annexes_from_rooms_source() -> void:
	_board_with_art()
	_board._process(0.0)
	assert_bool(_board.annexes.visible).is_false()
	_rooms_now = {"keepers_quarters": 0, "fx_a": RAISED}
	_board._process(0.0)
	assert_bool(_board.annexes.visible).is_true()
	assert_vector(_board.annexes.get_node("Annex_fx_a").position).is_equal_approx(
			_centre3(RAISED, _view), Vector3(1e-4, 1e-4, 1e-4))
	_rooms_now = {"keepers_quarters": 0}  # sold the same day
	_board._process(0.0)
	assert_bool(_board.annexes.visible).is_false()
	assert_object(_board.annexes.get_node_or_null("Annex_fx_a")).is_null()


func test_board_does_not_rebuild_on_still_frames_and_follows_a_map_change() -> void:
	_board_with_art()
	_rooms_now = {"fx_a": RAISED}
	_board._process(0.0)
	var n := _board.annexes.rebuilds
	for i in 5:
		_board._process(0.0)
	assert_int(_board.annexes.rebuilds).is_equal(n)
	_map_now = _map(["S.L", "~~~", "~~~"])  # a new map (a load): the heights change
	_view.grid = _map_now.grid
	_board._process(0.0)
	assert_int(_board.annexes.rebuilds).is_greater(n)
	assert_float(_view.cell_h(RAISED)).is_equal(0.0)
	assert_float(_board.annexes.feet["fx_a"].y).is_equal_approx(_view.cell_h(RAISED), 1e-4)


# --- 8. presentation only ----------------------------------------------------------------------

func test_room_ids_are_not_literals_in_the_annex_code() -> void:
	var src := FileAccess.get_file_as_string(SRC)
	var cfg := ConfigLoader.load_dir("res://data")
	assert_bool(cfg.ok).is_true()
	assert_bool(cfg.config.rooms.rooms.size() > 0).is_true()
	for id: String in cfg.config.rooms.rooms:
		assert_bool(src.contains("\"%s\"" % id)).override_failure_message(id).is_false()


func test_annex_code_never_reads_the_simulation() -> void:
	var src := FileAccess.get_file_as_string(SRC)
	for word: String in ["Simulation", "SimState", "state.", "SimCommand"]:
		assert_bool(src.contains(word)).override_failure_message(word).is_false()
