class_name InnsmouthStripTest
extends GdUnitTestSuite
## LT-240 (LT-210 §1.3, §14 X): InnsmouthStrip, the town backdrop west of column 0 of a two-front
## hex map. Written from the behaviour list: the rule (fits), the rows, the pure mesh (never over a
## cell, one colour per vertex, lit windows, no house on a lane), the Board3D mount (one surface,
## hidden elsewhere), the land side's fit and pan bounds, and the night feed from Lighting.
## No timers or frames of its own: Board3D._process and Lighting.ease_night are called by hand.

const EPS := 1e-4
const HEX_FIT: Array = ["S...", "....", "#...", "....", "L..."]  ## column 0: five land cells
const HEX_WATER_WEST: Array = ["~S..", "~...", "~#..", "~...", "~L.."]
const HEX_SHORT_WEST: Array = ["S...", "....", "~...", "~...", "~L.."]  ## 2 land cells in column 0

var _map_now: MapDef
var _board: Board3D
var _vp: SubViewport
var _game: Game


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


# --- maps ------------------------------------------------------------------------------------

func _hex(rows: Array, two_front := true, kind := "hex") -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	m.two_front = two_front
	return m


func _shipped() -> MapDef:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var m: MapDef = r.config.map
	assert_bool(m.two_front).is_true()
	assert_str(m.grid.kind()).is_equal("hex")
	return m


## The square two-front fixture of the two-front suites (9 x 5, spine x = 4).
func _square_two() -> MapDef:
	var rd := ConfigReader.new("map.json")
	var m := MapDef.parse(rd, {"version": 2, "two_front": true, "width": 9, "height": 5,
		"rows": TwoFrontWavesTest.TWO})
	assert_array(rd.errors).is_empty()
	assert_str(m.grid.kind()).is_equal("square")
	return m


## Text column 0's non-water rows of the shipped map file, as z (cells) of the row centres:
## read from the JSON text, not through the grid, so the expectation does not share the code.
func _west_z_from_file() -> PackedFloat32Array:
	var f := FileAccess.open("res://data/map.json", FileAccess.READ)
	var root: Dictionary = JSON.parse_string(f.get_as_text())
	var out := PackedFloat32Array()
	var rows: Array = root["rows"]
	for y in rows.size():
		if (rows[y] as String)[0] != "~":
			out.append(1.0 / sqrt(3.0) + y * sqrt(3.0) / 2.0)
	return out


# --- B1, B2, B3, B8: the rule and the rows -------------------------------------------------------

func test_fits_only_a_two_front_hex_map_with_four_land_rows_in_column_0() -> void:
	assert_bool(InnsmouthStrip.fits(_hex(HEX_FIT))).is_true()
	assert_bool(InnsmouthStrip.fits(_shipped())).is_true()
	assert_bool(InnsmouthStrip.fits(_hex(HEX_FIT, false))).override_failure_message(
		"one front").is_false()
	assert_bool(InnsmouthStrip.fits(_hex(["S...", "....", "#...", "....", "L..."], true,
		"square"))).override_failure_message("square grid").is_false()
	assert_bool(InnsmouthStrip.fits(_square_two())).override_failure_message(
		"square two-front fixture").is_false()
	assert_bool(InnsmouthStrip.fits(_hex(HEX_WATER_WEST))).override_failure_message(
		"water west coast").is_false()
	assert_bool(InnsmouthStrip.fits(_hex(HEX_SHORT_WEST))).override_failure_message(
		"2 land rows").is_false()
	assert_bool(InnsmouthStrip.fits(null)).is_false()


func test_west_rows_are_the_column_0_land_z_ascending() -> void:
	var want := _west_z_from_file()
	var got := InnsmouthStrip.west_rows(_shipped())
	assert_int(got.size()).is_equal(want.size())
	for i in want.size():
		assert_float(got[i]).is_equal_approx(want[i], EPS)
	assert_array(InnsmouthStrip.west_rows(_hex(HEX_SHORT_WEST))).is_empty()
	assert_int(InnsmouthStrip.west_rows(_hex(HEX_FIT)).size()).is_equal(5)


func test_lane_rows_are_ascending_land_entries_at_the_west_edge() -> void:
	var m := _shipped()
	var lanes := InnsmouthStrip.lane_rows(m)
	assert_bool(lanes.size() > 0).is_true()
	for i in lanes.size():
		if i > 0:
			assert_bool(lanes[i] >= lanes[i - 1]).is_true()
		assert_bool(lanes[i] > 0.0 and lanes[i] < m.grid.bounds().end.y).is_true()
	var west := 0
	for e in m.entries:
		if m.grid.text_of(e).x <= 1 and m.kind_at(e) != MapDef.Kind.WATER:
			west += 1
	assert_int(lanes.size()).is_equal(west)


func test_view_extent_is_the_view_depth_only_where_the_strip_shows() -> void:
	assert_float(InnsmouthStrip.view_extent(_shipped())).is_equal(InnsmouthStrip.VIEW_DEPTH)
	assert_float(InnsmouthStrip.view_extent(_square_two())).is_equal(0.0)
	assert_float(InnsmouthStrip.view_extent(_hex(HEX_WATER_WEST))).is_equal(0.0)
	assert_float(InnsmouthStrip.view_extent(_hex(HEX_FIT, false))).is_equal(0.0)


# --- B4, B5, B6: the mesh ----------------------------------------------------------------------

func _town() -> Array:
	return InnsmouthStrip.build(0.5, 6.5, PackedFloat32Array([2.0, 3.0, 4.0, 5.0]))


func test_no_vertex_is_over_a_cell_and_the_arrays_are_consistent() -> void:
	# every cell polygon of the shipped map starts at x >= 0 (column 0's west corner is x = 0)
	var m := _shipped()
	var cell_min := INF
	for c in m.grid.cells():
		for p in m.grid.polygon(c):
			cell_min = minf(cell_min, p.x)
	assert_float(cell_min).is_greater_equal(-EPS)
	var arrays := _town()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	assert_int(v.size()).is_greater(0)
	assert_int(v.size() % 3).is_equal(0)
	assert_int(v.size()).is_equal(c.size())
	var max_x := -INF
	var min_x := INF
	for p in v:
		max_x = maxf(max_x, p.x)
		min_x = minf(min_x, p.x)
		assert_float(p.y).is_greater_equal(0.0)
	assert_float(max_x).override_failure_message("east-most vertex x %s" % max_x) \
		.is_less_equal(-InnsmouthStrip.GAP + EPS)
	assert_float(min_x).is_greater_equal(-InnsmouthStrip.GAP - InnsmouthStrip.DEPTH - 0.9)


func test_build_is_pure() -> void:
	var a := _town()
	var b := _town()
	assert_array(a[Mesh.ARRAY_VERTEX]).is_equal(b[Mesh.ARRAY_VERTEX])
	assert_array(a[Mesh.ARRAY_COLOR]).is_equal(b[Mesh.ARRAY_COLOR])


func test_no_house_stands_on_a_lane() -> void:
	var lanes := PackedFloat32Array([2.0, 3.0, 4.0, 5.0])
	var arrays := InnsmouthStrip.build(0.5, 6.5, lanes)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var raised_off_lane := 0
	for p in v:
		if p.y <= InnsmouthStrip.LANE_Y + EPS:
			continue
		var on := false
		for z in lanes:
			on = on or absf(p.z - z) < InnsmouthStrip.LANE_W * 0.5 - 0.05
		assert_bool(on).override_failure_message("raised vertex %s over a lane" % p).is_false()
		raised_off_lane += 1
	assert_int(raised_off_lane).override_failure_message("a town with houses").is_greater(0)


func test_only_the_windows_are_translucent_for_the_shader() -> void:
	var c: PackedColorArray = _town()[Mesh.ARRAY_COLOR]
	var lit := 0
	for col in c:
		if col.a < 0.9:
			lit += 1
		else:
			assert_float(col.a).is_equal(1.0)
	assert_int(lit).override_failure_message("lit windows").is_greater(0)


# --- B7: the Board3D mount ------------------------------------------------------------------------

func _start(m: MapDef) -> void:
	_map_now = m
	var view := BoardView.new()
	view.grid = m.grid
	view.proj = BoardProjection.new()
	var holder := Node2D.new()
	add_child(holder)
	auto_free(holder)
	var ground := Node2D.new()
	holder.add_child(ground)
	_board = Board3D.new(view, ground)
	_board.map_source = func() -> MapDef: return _map_now
	add_child(_board)
	auto_free(_board)
	_board._process(0.0)


func test_board_3d_shows_one_surface_on_a_fitting_map_and_hides_it_elsewhere() -> void:
	_start(_hex(HEX_FIT))
	var s := _board.innsmouth
	assert_bool(s.visible).is_true()
	assert_object(s.mesh).is_not_null()
	assert_int(s.mesh.get_surface_count()).is_equal(1)
	assert_int(s.triangles).is_greater(0)
	assert_int(s.triangles).is_equal(
		(s.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3)
	_map_now = _hex(HEX_FIT, false)  # a map switch hides it
	_board.view.grid = _map_now.grid
	_board._process(0.0)
	assert_bool(s.visible).is_false()
	assert_object(s.mesh).is_null()
	assert_int(s.triangles).is_equal(0)
	_map_now = _hex(HEX_FIT)  # and back
	_board.view.grid = _map_now.grid
	_board._process(0.0)
	assert_bool(s.visible).is_true()
	assert_int(s.mesh.get_surface_count()).is_equal(1)


func test_board_3d_shows_the_town_on_the_shipped_map_and_not_on_the_square_fixture() -> void:
	_start(_shipped())
	assert_bool(_board.innsmouth.visible).is_true()
	assert_int(_board.innsmouth.triangles).is_greater(0)
	_map_now = _square_two()
	_board.view.grid = _map_now.grid
	_board._process(0.0)
	assert_bool(_board.innsmouth.visible).is_false()
	assert_int(_board.innsmouth.triangles).is_equal(0)


# --- B9, B10, B12: the land side's fit and the pan bounds -------------------------------------------

func _view(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.proj = BoardProjection.new()
	v.proj.viewport_size = BoardProjection.base_size()
	return v


func test_the_land_fit_takes_in_the_town_and_nothing_else_moves() -> void:
	var m := _shipped()
	var land := FrontView.fit_rect(m, -1)
	# the leftmost land-side cell edge is x = 0 (column 0, an even row)
	assert_float(land.position.x).is_equal_approx(-InnsmouthStrip.VIEW_DEPTH, EPS)
	assert_float(land.end.x).is_greater(0.0)
	assert_float(FrontView.fit_rect(m, 1).position.x).is_greater_equal(-EPS)
	assert_bool(FrontView.fit_rect(m, 0).has_area()).is_false()
	var sq := _square_two()
	assert_float(FrontView.fit_rect(sq, -1).position.x).is_greater_equal(-EPS)


func test_the_pan_bounds_grow_west_by_the_town_only_when_asked_and_only_where_it_shows() -> void:
	var m := _shipped()
	var v := _view(m)
	var far := Vector2(-100.0, m.grid.bounds().get_center().y)
	var vis := BoardView.play_rect()
	var plain := v.clamp_target(far, vis)
	assert_vector(v.clamp_target(far, vis, false)).is_equal_approx(plain, Vector2(EPS, EPS))
	var town := v.clamp_target(far, vis, true)
	assert_float(plain.x - town.x).override_failure_message("plain %s town %s" % [plain, town]) \
		.is_equal_approx(InnsmouthStrip.VIEW_DEPTH, 1e-3)
	var sq := _square_two()
	var vs := _view(sq)
	var far_sq := Vector2(-100.0, sq.grid.bounds().get_center().y)
	assert_vector(vs.clamp_target(far_sq, vis, true)).is_equal_approx(
		vs.clamp_target(far_sq, vis, false), Vector2(EPS, EPS))


func test_a_zoom_one_land_camera_shows_the_town() -> void:
	var m := _shipped()
	var cam := BoardCamera.new(_view(m))
	cam.visible_rect = BoardView.play_rect()
	cam.fit_rect = FrontView.fit_rect(m, -1)
	cam.fit()
	var b := m.grid.bounds()
	var town := Rect2(-InnsmouthStrip.VIEW_DEPTH, b.position.y, InnsmouthStrip.VIEW_DEPTH - 0.3,
		b.size.y)
	var box := cam.view.proj.screen_bbox(town, cam.view.top_h())
	assert_bool(cam.visible_rect.grow(0.5).encloses(box)).override_failure_message(
		"town box %s outside V %s" % [box, cam.visible_rect]).is_true()


# --- B11: the night feed ------------------------------------------------------------------------------

func test_lighting_feeds_the_town_its_ambient_and_night() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7)
	await get_tree().process_frame
	var mat: ShaderMaterial = _game.board_3d.innsmouth.material
	var l := _game.lighting
	l.ease_night(0.0)
	var day_amb: Vector3 = mat.get_shader_parameter("ambient")
	assert_float(mat.get_shader_parameter("night")).is_equal(0.0)
	assert_float(day_amb.x).is_equal_approx(Lighting.AMBIENT_DAY.r, EPS)
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	l.ease_night(10.0)
	var night_amb: Vector3 = mat.get_shader_parameter("ambient")
	assert_float(mat.get_shader_parameter("night")).is_equal(1.0)
	assert_float(night_amb.x).is_equal_approx(Lighting.AMBIENT_NIGHT.r, EPS)
	assert_float(night_amb.y).is_equal_approx(Lighting.AMBIENT_NIGHT.g, EPS)
	assert_float(night_amb.z).is_equal_approx(Lighting.AMBIENT_NIGHT.b, EPS)
	assert_bool(day_amb.is_equal_approx(night_amb)).is_false()
