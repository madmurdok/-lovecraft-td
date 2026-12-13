class_name TownPlanTest
extends GdUnitTestSuite
## LT-244 (docs/design/LT-244-innsmouth-town.md §8 behaviours 1-5, 7): the town of Innsmouth west
## of text column 0, the presentation side: TownPlan (cells, roles, heights, bounds), the seamless
## join with column 0 (CellLook, TerraceBuilder), the houses (TownHouses), picking, the camera and
## the board texture's seams (MapLayer). The sim walk is tests/town_walk_test.gd, the night feed
## tests/town_night_test.gd.
## Expected cells and rows come from the shipped map.json text (read as a file, not through the
## grid) and from the note's rules; maps are two-front hex fixtures parsed by MapDef.
## No frames, timers or randomness of their own (the camera is stepped by hand).
##
## Behaviours (§8) -> tests:
##   B1  test_the_plan_is_pure_and_per_map, test_no_town_where_the_map_does_not_fit
##   B2  test_town_cells_are_the_land_rows_of_column_0_by_four_columns,
##       test_each_land_entry_has_a_street_ending_next_to_it,
##       test_street_points_walk_the_planned_street, test_the_church_and_the_heath
##   B3  test_town_cells_share_their_corners_with_column_0,
##       test_town_tops_are_the_column_0_plateau_plus_the_role_terrace,
##       test_no_wall_between_a_lot_and_a_land_cell_of_equal_height,
##       test_the_board_texture_has_no_coast_seam_between_column_0_and_the_town
##   B4  test_no_house_vertex_is_east_of_x_limit_minus_the_gap,
##       test_no_house_vertex_is_over_a_board_cell_on_screen
##   B5  test_picking_a_town_cell_returns_off_board
##   B7  test_the_land_fit_grows_west_by_fit_cells_and_nothing_else_moves,
##       test_a_pinch_from_zoom_one_moves_the_target_only_by_the_pinch,
##       test_the_overview_shows_the_map_and_the_town
## Controls: LT-244-S13-controls.md (scratchpad; the verify slice builds them).

const EPS := 1e-4
const DT := 0.05
const TWO: Array = [
	"~~~~^~~~~",
	"S###L###S",
	"...#^#...",
	"S###^###S",
	"~~~~^~~~~",
]
## TWO with a water column in front (and behind): the land entries are in text column 1.
const TWO_WATER_WEST: Array = [
	"~~~~~^~~~~~",
	"~S###L###S~",
	"~...#^#...~",
	"~S###^###S~",
	"~~~~~^~~~~~",
]

var _shipped_map: MapDef


# --- maps ------------------------------------------------------------------------------------

func _parse(rows: Array, two_front: bool, grid := "hex") -> MapDef:
	var r := ConfigReader.new("map.json")
	var m := MapDef.parse(r, {"version": 2, "two_front": two_front, "grid": grid,
		"width": String(rows[0]).length(), "height": rows.size(), "rows": rows})
	assert_array(r.errors).override_failure_message("map rejected: %s" % str(r.errors)) \
		.is_empty()
	return m


func _shipped() -> MapDef:
	if _shipped_map == null:
		var r := ConfigLoader.load_dir("res://data")
		assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
		_shipped_map = r.config.map
		assert_bool(_shipped_map.two_front).is_true()
		assert_str(_shipped_map.grid.kind()).is_equal("hex")
	return _shipped_map


## The rows of the shipped map.json as text.
func _file_rows() -> Array:
	var f := FileAccess.open("res://data/map.json", FileAccess.READ)
	var root: Dictionary = JSON.parse_string(f.get_as_text())
	return root["rows"]


## Text rows of the shipped map whose column 0 is not water, read from the file.
func _land_rows() -> Array[int]:
	var out: Array[int] = []
	var rows := _file_rows()
	for y in rows.size():
		if (rows[y] as String)[0] != "~":
			out.append(y)
	return out


## Text rows of the shipped map with an S in column 0, read from the file.
func _entry_rows() -> Array[int]:
	var out: Array[int] = []
	var rows := _file_rows()
	for y in rows.size():
		if (rows[y] as String)[0] == "S":
			out.append(y)
	return out


func _view(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.look = CellLook.for_map(m)
	v.proj = BoardProjection.new()
	v.proj.viewport_size = BoardProjection.base_size()
	return v


func _assert_rect(got: Rect2, want: Rect2, what: String) -> void:
	assert_bool(got.position.is_equal_approx(want.position) \
		and got.size.is_equal_approx(want.size)).override_failure_message(
		"%s: rect %s, want %s" % [what, got, want]).is_true()


func _day_v() -> Rect2:
	var v := BoardView.play_rect()
	v.end.x = SidePanel.panel_rect().position.x
	return v


## A camera at zoom 1 fitted on `side`'s rect of `m` (the day V).
func _cam(m: MapDef, side := -1) -> BoardCamera:
	var cam := BoardCamera.new(_view(m))
	cam.visible_rect = _day_v()
	cam.fit_rect = FrontView.fit_rect(m, side)
	cam.fit()
	return cam


## The west-most x of every cell of side -1 or the spine, over their polygons (the fit's own
## rule, computed here from the grid polygons).
func _land_lo(m: MapDef) -> float:
	var lo := INF
	for c in m.grid.cells():
		var s := m.side_of(c)
		if s != -1 and s != 0:
			continue
		for p in m.grid.polygon(c):
			lo = minf(lo, p.x)
	return lo


# --- B1: pure per map, no town where the map does not fit ---------------------------------------

func test_the_plan_is_pure_and_per_map() -> void:
	var m := _shipped()
	var a := TownPlan.of(m)
	var b := TownPlan.of(m)
	assert_int(a.size()).is_greater(0)
	assert_dict(b).is_equal(a)
	# a second parse of the same text: the same plan
	assert_dict(TownPlan.of(_parse(TWO, true))).is_equal(TownPlan.of(_parse(TWO, true)))
	assert_int(TownPlan.of(_parse(TWO, true)).size()).is_greater(0)
	assert_bool(TownRules.fits(_parse(TWO, true))).is_true()
	# another map, another town
	assert_bool(TownPlan.of(_parse(TWO, true)).size() != a.size()).is_true()


func test_no_town_where_the_map_does_not_fit() -> void:
	var one_front := _parse(TWO, false)
	var square := _parse(TWO, true, "square")
	var water := _parse(TWO_WATER_WEST, true)
	for m: MapDef in [one_front, square, water]:
		var what := "%s two_front %s" % [m.grid.kind(), m.two_front]
		assert_bool(TownRules.fits(m)).override_failure_message(what).is_false()
		assert_dict(TownPlan.of(m)).override_failure_message(what).is_empty()
		_assert_rect(TownPlan.ground_bounds(m), m.grid.bounds(), what)
		_assert_rect(TownPlan.pan_bounds(m), m.grid.bounds(), what)
		assert_int(TownRules.walk_cells(_cfg_with(m))).override_failure_message(what).is_equal(0)
		assert_array(TownHouses.build(m, CellLook.for_map(m))).override_failure_message(what) \
			.is_empty()
	assert_bool(TownRules.fits(null)).is_false()
	assert_dict(TownPlan.of(null)).is_empty()
	# the fit of a map without a town does not grow west
	for m: MapDef in [water]:
		assert_float(FrontView.fit_rect(m, -1).position.x).is_equal_approx(_land_lo(m), EPS)
	_assert_rect(FrontView.fit_rect(one_front, -1), Rect2(), "one-front fit")


## A config whose map is `m` (res://data otherwise), for TownRules.walk_cells.
func _cfg_with(m: MapDef) -> GameConfig:
	var r := ConfigLoader.load_dir("res://data")
	r.config.map = m
	return r.config


# --- B2: the cells and the streets -----------------------------------------------------------------

func test_town_cells_are_the_land_rows_of_column_0_by_four_columns() -> void:
	var m := _shipped()
	var want: Array[Vector2i] = []
	for y in _land_rows():
		for x in range(-TownRules.DEPTH - TownRules.HEATH, 0):
			want.append(m.grid.cell_of_text(x, y))
	want.sort()
	var got: Array[Vector2i] = []
	got.assign(TownPlan.of(m).keys())
	got.sort()
	assert_array(got).is_equal(want)
	assert_int(want.size()).is_equal(_land_rows().size() * 4)
	for c in got:
		assert_bool(m.grid.contains(c)).override_failure_message("town cell %s on the map" % c) \
			.is_false()


func test_each_land_entry_has_a_street_ending_next_to_it() -> void:
	var m := _shipped()
	var plan := TownPlan.of(m)
	var rows := _entry_rows()
	assert_int(rows.size()).is_greater(0)
	for y in rows:
		var entry := m.grid.cell_of_text(0, y)
		assert_bool(m.entries.has(entry)).is_true()
		for x in range(-TownRules.DEPTH, 0):
			assert_int(plan[m.grid.cell_of_text(x, y)]).override_failure_message(
				"entry row %d column %d" % [y, x]).is_equal(TownPlan.Role.STREET)
		var last := m.grid.cell_of_text(-1, y)
		# adjacent hexes: centres one cell apart (neighbours() lists on-map cells only)
		assert_float(m.grid.centre(last).distance_to(m.grid.centre(entry))).override_failure_message(
			"street end %s not next to entry %s" % [last, entry]).is_equal_approx(1.0, EPS)
	# the lane column is a street on every town row
	for y in _land_rows():
		assert_int(plan[m.grid.cell_of_text(TownPlan.LANE_COL, y)]).is_equal(TownPlan.Role.STREET)


func test_street_points_walk_the_planned_street() -> void:
	var m := _shipped()
	var plan := TownPlan.of(m)
	var checked := 0
	for id in m.side_route_ids("land"):
		var entry := m.entries[m.route_ids.find(id)]
		var y := m.grid.text_of(entry).y
		var pts := TownRules.street_points(m, id)
		assert_int(pts.size()).is_equal(TownRules.DEPTH + 1)
		for i in pts.size():
			var x := i - TownRules.DEPTH
			assert_vector(pts[i]).is_equal_approx(m.grid.centre(m.grid.cell_of_text(x, y)),
				Vector2(EPS, EPS))
			if x < 0:
				assert_int(plan[m.grid.cell_of_text(x, y)]).is_equal(TownPlan.Role.STREET)
		assert_vector(pts[pts.size() - 1]).is_equal_approx(m.grid.centre(entry),
			Vector2(EPS, EPS))
		for i in range(1, pts.size()):  # one cell apart
			assert_float(pts[i].distance_to(pts[i - 1])).is_equal_approx(1.0, EPS)
		assert_int(TownRules.street_points(m, id, 2).size()).is_equal(3)
		assert_int(TownRules.street_points(m, id, 0).size()).is_equal(0)
		checked += 1
	assert_int(checked).is_greater(0)
	for id in m.side_route_ids("sea"):
		assert_int(TownRules.street_points(m, id).size()).is_equal(0)
		assert_bool(TownRules.is_town_route(m, id)).is_false()


func test_the_church_and_the_heath() -> void:
	var m := _shipped()
	var plan := TownPlan.of(m)
	var churches := 0
	for c in plan:
		var t := m.grid.text_of(c)
		match plan[c]:
			TownPlan.Role.CHURCH:
				churches += 1
				assert_int(t.x).is_equal(TownPlan.CHURCH_COL)
			TownPlan.Role.HEATH:
				assert_int(t.x).is_equal(-TownRules.DEPTH - TownRules.HEATH)
	assert_int(churches).is_equal(1)
	# the heath is the outermost column wherever it is not a street
	for y in _land_rows():
		var c := m.grid.cell_of_text(-TownRules.DEPTH - TownRules.HEATH, y)
		assert_bool(plan[c] == TownPlan.Role.HEATH or plan[c] == TownPlan.Role.STREET).is_true()


# --- B3: the join with column 0 --------------------------------------------------------------------------

func test_town_cells_share_their_corners_with_column_0() -> void:
	var m := _shipped()
	var look := CellLook.for_map(m)
	var plan := TownPlan.of(m)
	var shared := 0
	for c in plan:
		var poly := look.polygon(c)
		for e in poly.size() >> 1:
			var n := look.edge_neighbour(c, e)
			if not m.grid.contains(n):
				continue
			assert_int(m.grid.text_of(n).x).is_equal(0)
			var np := look.polygon(n)
			for k in 3:  # corner, midpoint, next corner of the shared edge
				var p := poly[(2 * e + k) % poly.size()]
				var found := false
				for q in np:
					found = found or p.is_equal_approx(q)
				assert_bool(found).override_failure_message(
					"%s edge %d point %s is not a point of %s" % [c, e, p, n]).is_true()
			shared += 1
	assert_int(shared).is_greater(0)


func test_town_tops_are_the_column_0_plateau_plus_the_role_terrace() -> void:
	var m := _shipped()
	var plan := TownPlan.of(m)
	var raised := 0
	for c in plan:
		var y := m.grid.text_of(c).y
		var plateau := m.height_at(m.grid.cell_of_text(0, y)) * TerraceBuilder.STEP
		var role: TownPlan.Role = plan[c]
		var terrace := 0.0
		if role != TownPlan.Role.STREET and role != TownPlan.Role.HEATH:
			terrace = TerraceBuilder.H
			raised += 1
		assert_float(TownPlan.top_h(m, c, role)).override_failure_message(
			"%s role %d" % [c, role]).is_equal_approx(plateau + terrace, EPS)
	assert_int(raised).is_greater(0)
	var hs := TownPlan.heights(m, plan)
	assert_int(hs.size()).is_equal(plan.size())
	for c in plan:
		assert_float(hs[c]).is_equal_approx(TownPlan.top_h(m, c, plan[c]), EPS)


func test_no_wall_between_a_lot_and_a_land_cell_of_equal_height() -> void:
	var m := _shipped()
	var look := CellLook.for_map(m)
	var plan := TownPlan.of(m)
	var town := TownPlan.heights(m, plan)
	var rect := TownPlan.ground_bounds(m).grow(2.0)
	var arrays := TerraceBuilder.build(m, look, rect, town)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var pairs := 0
	var unequal := 0
	for c in plan:
		var poly := look.polygon(c)
		for e in poly.size() >> 1:
			var n := look.edge_neighbour(c, e)
			if not m.grid.contains(n):
				continue
			var h: float = town[c]
			var mid := poly[2 * e + 1]
			var lowest := INF
			for v in verts:
				if absf(v.x - mid.x) < 1e-4 and absf(v.z - mid.y) < 1e-4:
					lowest = minf(lowest, v.y)
			if absf(TerraceBuilder.height_at(m, n) - h) < 1e-6:
				pairs += 1
				assert_float(lowest).override_failure_message(
					"%s (h %s) next to %s: a wall foot at %s" % [c, h, n, lowest]) \
					.is_greater_equal(h - 1e-4)
			elif h > TerraceBuilder.height_at(m, n):
				unequal += 1
				assert_float(lowest).override_failure_message(
					"%s (h %s) over %s: no wall foot" % [c, h, n]).is_less(h - 1e-4)
	assert_int(pairs).override_failure_message("no lot next to an equal land cell").is_greater(0)
	assert_int(unequal).is_greater(0)  # the rule still builds a wall where the town is higher


## Coast-coloured seam vertices of `layer.tris` whose ground x is within `w` cells of x = 0,
## by row: the map's west coast along column 0.
func _coast_near_column_0(layer: Board.MapLayer, rows: Array[int]) -> int:
	var tris := layer.tris
	var m := layer.map
	var n := 0
	for i in tris.verts.size():
		if not tris.colors[i].is_equal_approx(CellLook.SEAM_COAST):
			continue
		var p := tris.verts[i]
		for y in rows:
			var c := m.grid.centre(m.grid.cell_of_text(0, y))
			var west := layer.view.ground(Vector2(0.0, c.y))
			if absf(p.x - west.x) < 3.0 and absf(p.y - west.y) < layer.view.cells_to_px(0.45):
				n += 1
				break
	return n


func test_the_board_texture_has_no_coast_seam_between_column_0_and_the_town() -> void:
	var m := _shipped()
	var layer := Board.MapLayer.new()
	add_child(layer)
	auto_free(layer)
	layer.set_map(m)
	assert_dict(layer.town).is_equal(TownPlan.of(m))
	# a town cell's kind in a seam is its role's kind; beyond the town it is off the map
	var street := m.grid.cell_of_text(-1, _entry_rows()[0])
	assert_int(layer._kind(street)).is_equal(MapDef.Kind.PATH)
	var lot := Vector2i.MAX
	for c in layer.town:
		if layer.town[c] == TownPlan.Role.LOT:
			lot = c
	assert_int(layer._kind(lot)).is_equal(MapDef.Kind.BUILDABLE)
	assert_int(layer._kind(m.grid.cell_of_text(-9, 3))).is_equal(-1)
	# the rows with a town have no coast line along column 0's west edge
	var rows := _land_rows()
	var with_town := _coast_near_column_0(layer, rows)
	var bare := Board.MapLayer.new()
	add_child(bare)
	auto_free(bare)
	bare.set_map(m)
	bare.town.clear()  # the same map drawn as before LT-244: the edge faces the sea
	bare.tris = bare.build_tris()
	var without := _coast_near_column_0(bare, rows)
	assert_int(without).override_failure_message("the bare map has a coast along column 0") \
		.is_greater(0)
	assert_int(with_town).override_failure_message(
		"coast seam vertices near column 0: with the town %d, without %d" % [with_town,
		without]).is_less(without)


# --- B4: the houses ---------------------------------------------------------------------------------------

func test_no_house_vertex_is_east_of_x_limit_minus_the_gap() -> void:
	var m := _shipped()
	var look := CellLook.for_map(m)
	var lo := INF
	for c in m.grid.cells():
		if m.grid.text_of(c).x != 0:
			continue
		for p in m.grid.polygon(c):  # the plain hex corners of column 0
			lo = minf(lo, p.x)
	var lim := TownPlan.x_limit(m, look)
	# the drawn polygons jitter by at most CORNER_AMP round the plain corners
	assert_float(absf(lim - lo)).is_less_equal(CellLook.CORNER_AMP + EPS)
	var arrays := TownHouses.build(m, look)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_int(v.size()).is_greater(0)
	assert_int(v.size() % 3).is_equal(0)
	assert_int((arrays[Mesh.ARRAY_COLOR] as PackedColorArray).size()).is_equal(v.size())
	var east := -INF
	for p in v:
		east = maxf(east, p.x)
	assert_float(east).override_failure_message("easternmost house vertex %s, limit %s" % [east,
		lim - TownPlan.HOUSE_GAP]).is_less_equal(lim - TownPlan.HOUSE_GAP + EPS)
	# the limit is a real clamp: some house stands against it (a house is not pushed far west)
	assert_float(east).is_greater(lim - TownPlan.HOUSE_GAP - 0.6)


func _assert_no_house_over_a_cell(cam: BoardCamera, what: String) -> void:
	var m := cam.view.map
	var look := cam.view.look
	var v: PackedVector3Array = TownHouses.build(m, look)[Mesh.ARRAY_VERTEX]
	var polys: Array[PackedVector2Array] = []
	for c in m.grid.cells():
		if m.grid.text_of(c).x > 3:
			continue
		var poly := PackedVector2Array()
		var h := cam.view.cell_h(c)
		for p in look.polygon(c):
			poly.append(cam.view.proj.to_screen(Vector3(p.x, h, p.y)))
		polys.append(poly)
	assert_int(polys.size()).is_greater(0)
	var hits := 0
	for p in v:
		var s := cam.view.proj.to_screen(p)
		for poly in polys:
			if Geometry2D.is_point_in_polygon(s, poly):
				hits += 1
				break
	assert_int(hits).override_failure_message("%s: %d house vertices over a board cell" % [what,
		hits]).is_equal(0)


func test_no_house_vertex_is_over_a_board_cell_on_screen() -> void:
	var m := _shipped()
	var cam := _cam(m)
	_assert_no_house_over_a_cell(cam, "zoom-1 fit")
	# ZOOM_MAX with the target on the west pan bound
	var centre := cam.visible_rect.get_center()
	var fit_x := cam.view.proj.target.x
	cam.zoom_by(BoardCamera.ZOOM_MAX, centre, false)
	var west := cam.view.clamp_target(Vector2(-100.0, cam.view.proj.target.y), cam.visible_rect)
	cam.view.set_target(west, cam.view.proj.distance)
	assert_float(west.x).override_failure_message("the target moved to the west bound") \
		.is_less(fit_x - 1.0)
	_assert_no_house_over_a_cell(cam, "ZOOM_MAX at the west bound")


# --- B5: picking ---------------------------------------------------------------------------------------------

func test_picking_a_town_cell_returns_off_board() -> void:
	var m := _shipped()
	var cam := _cam(m)
	var v := cam.view
	var plan := TownPlan.of(m)
	for state in 2:
		if state == 1:
			cam.zoom_by(BoardCamera.ZOOM_MAX, cam.visible_rect.get_center(), false)
			v.set_target(v.clamp_target(Vector2(-100.0, v.proj.target.y), cam.visible_rect),
				v.proj.distance)
		for c in plan:
			# the centre and six points inside the drawn top (not on a shared border)
			var ctr := m.grid.centre(c)
			var poly := v.look.polygon(c)
			var pts: Array[Vector2] = [ctr]
			for i in 6:
				pts.append(ctr.lerp(poly[2 * i], 0.6))
			for pt in pts:
				var s := v.proj.to_screen(Vector3(pt.x, v.town_h(c), pt.y))
				var got := v.cell_at_screen(s)
				# the town picks nothing; a board cell may answer only as a taller occluder
				# standing in front of the point (the pick tries the planes top down)
				var ok_pick := got == BoardView.OFF_BOARD or v.cell_h(got) > v.town_h(c) + 1e-6
				assert_bool(ok_pick).override_failure_message(
					"state %d: town cell %s picked as %s (h %s, town h %s) at %s" % [state, c,
					got, v.cell_h(got), v.town_h(c), pt]).is_true()
		# and a board cell still picks itself
		var ok := 0
		for c in m.grid.cells():
			if m.grid.text_of(c).x == 6 and m.kind_at(c) != MapDef.Kind.WATER:
				var ctr := m.grid.centre(c)
				var s := v.proj.to_screen(Vector3(ctr.x, v.cell_h(c), ctr.y))
				if cam.visible_rect.has_point(s):
					assert_vector(Vector2(v.cell_at_screen(s))).is_equal(Vector2(c))
					ok += 1
		if state == 0:
			assert_int(ok).is_greater(0)


# --- B7: the camera ----------------------------------------------------------------------------------------------

func test_the_land_fit_grows_west_by_fit_cells_and_nothing_else_moves() -> void:
	var m := _shipped()
	var land := FrontView.fit_rect(m, -1)
	assert_float(land.position.x).is_equal_approx(_land_lo(m) - TownRules.FIT_CELLS, EPS)
	assert_float(TownRules.FIT_CELLS).is_equal(1.5)  # owner decision: 1.5 cells
	# the east end, the depth and the sea side are as before
	var hi := -INF
	for c in m.grid.cells():
		var s := m.side_of(c)
		if s == -1 or s == 0:
			for p in m.grid.polygon(c):
				hi = maxf(hi, p.x)
	assert_float(land.end.x).is_equal_approx(hi, EPS)
	assert_float(land.size.y).is_equal_approx(m.grid.bounds().size.y, EPS)
	var sea := FrontView.fit_rect(m, 1)
	var sea_lo := INF
	for c in m.grid.cells():
		var s := m.side_of(c)
		if s == 1 or s == 0:
			for p in m.grid.polygon(c):
				sea_lo = minf(sea_lo, p.x)
	assert_float(sea.position.x).is_equal_approx(sea_lo, EPS)
	_assert_rect(FrontView.fit_rect(m, 0), Rect2(), "side 0")
	# pan bounds: the map grown west by the town minus half a cell, ground by the whole town
	var b := m.grid.bounds()
	var w := float(TownRules.DEPTH + TownRules.HEATH)
	_assert_rect(TownPlan.ground_bounds(m), Rect2(b.position.x - w, b.position.y,
		b.size.x + w, b.size.y), "ground")
	_assert_rect(TownPlan.pan_bounds(m), Rect2(b.position.x - w + 0.5, b.position.y,
		b.size.x + w - 0.5, b.size.y), "pan")
	_assert_rect(_view(m).pan_bounds(), TownPlan.pan_bounds(m), "view pan")


func test_a_pinch_from_zoom_one_moves_the_target_only_by_the_pinch() -> void:
	var m := _shipped()
	var cam := _cam(m)
	var at := cam.visible_rect.get_center()
	assert_float(cam.zoom).is_equal(1.0)
	var bounds_before := cam.view.pan_bounds()
	# the target the pinch alone would give (no pan clamp), by the camera's own zoom maths
	var p := cam.view.proj
	var t0 := p.target
	var d0 := p.distance
	var before := cam.view.unproject(at)
	p.distance = cam.d_fit / 0.99
	var unclamped := p.target + before - cam.view.unproject(at)
	p.target = t0
	p.distance = d0
	cam.zoom_by(0.99, at, false)
	assert_float(cam.zoom).is_equal_approx(0.99, EPS)
	var moved := cam.view.proj.target
	# the pinch itself moves the target (so the comparison is not vacuous) ...
	assert_float(unclamped.distance_to(t0)).is_greater(0.01)
	# ... but the pan clamp adds less than 0.01 cell at zoom 0.99, as at zoom 1
	assert_float(moved.distance_to(unclamped)).override_failure_message(
		"the clamp moved the pinched target by %s cells (unclamped %s, got %s)" % [
		moved.distance_to(unclamped), unclamped, moved]).is_less(0.01)
	_assert_rect(cam.view.pan_bounds(), bounds_before, "pan bounds moved")
	# far below: the bounds are still the same rect
	cam.zoom_by(0.1, at, false)
	assert_float(cam.zoom).is_equal(cam.zoom_min)
	_assert_rect(cam.view.pan_bounds(), bounds_before, "pan bounds moved")


func test_the_overview_shows_the_map_and_the_town() -> void:
	var m := _shipped()
	var cam := _cam(m)
	assert_float(cam.zoom_min).is_less(1.0)
	cam.zoom_by(0.001, cam.visible_rect.get_center(), false)
	assert_float(cam.zoom).is_equal(cam.zoom_min)
	var box := cam.view.proj.screen_bbox(TownPlan.pan_bounds(m), cam.view.top_h())
	assert_bool(cam.visible_rect.grow(0.5).encloses(box)).override_failure_message(
		"map plus town %s outside V %s" % [box, cam.visible_rect]).is_true()
	# one-front hex map: no town, the overview is the map and zoom_min stays 1
	var one := _cam(_parse(TWO, false), 0)
	assert_float(one.zoom_min).is_equal(1.0)
	_assert_rect(one.view.pan_bounds(), one.view.grid.bounds(), "one-front pan")
