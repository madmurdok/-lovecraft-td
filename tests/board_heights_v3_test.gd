class_name BoardHeightsV3Test
extends GdUnitTestSuite
## LT-235 (docs/design/LT-210-spit-map.md §3.3, §12.1; LT-128 §6): the b2 view reads map v3
## ground levels. Written from the spec on tests/fixtures/maps/v3_min (27 x 9 hex, TOP 3) and
## its TOP-4 copy (every level 3 raised to 4, so the ROCK band tops at 4 * 0.08 + 0.3 = 0.62),
## and on maps/two_front_s1 (v2, 57 x 18 hex) for "v1/v2 unchanged". No Game, no timers.
## Numbers are written out from the spec (STEP 0.08, BUILDABLE 0.2, ROCK 0.3), not read back
## from TerraceBuilder, except where a test says it compares two code paths.
##
## Controls (code revert -> failing test), described in scratchpad/LT-235-controls.md:
##  C1 TerraceBuilder.height_at drops the level * STEP term -> test_surface_per_kind_and_level.
##  C2 TerraceBuilder.levels stops adding 0.0 / sorts ascending -> test_levels_*.
##  C3 TerraceBuilder.build skips PATH cells again -> test_build_raises_passages_and_walls_steps.
##  C4 BoardView.cell_at_screen loops the old fixed planes -> test_pick_*.
##  C5 BoardView.flight_h back to the fixed ROCK_H -> test_top_and_flight_h_*.
##  C6 BoardCamera._refit passes 0.0 as top -> test_camera_fits_at_the_top_surface.
##  C7 BoardProjection.camera_transform mirrors x -> test_land_stays_left.
##  C8 TerraceBuilder.STEP 0.08 -> 0.12 -> test_flood_never_covers_an_island_top.

const FIXTURE := "res://tests/fixtures/maps/v3_min"
const V2_MAP := "res://maps/two_front_s1/map.json"
const STEP := 0.08
const H := 0.2
const ROCK_H := 0.3
const TOP := 4  ## the spit map's default TOP (§3.3); the TOP-4 copy of the fixture
const EPS := 1e-5


func _root(top4 := false) -> Dictionary:
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/map.json" % FIXTURE))
	if top4:
		var rows: Array = []
		for row: String in root["heights"]:
			rows.append(row.replace("3", "4"))
		root["heights"] = rows
	return root


func _parse(root: Dictionary) -> MapDef:
	var errors: Array[String] = []
	var m := MapDef.parse_root(root, errors)
	assert_array(errors).is_empty()
	assert_object(m).is_not_null()
	return m


func _v3(top4 := false) -> MapDef:
	return _parse(_root(top4))


func _v2() -> MapDef:
	return _parse(JSON.parse_string(FileAccess.get_file_as_string(V2_MAP)))


## A b2 view over `m`, fitted by a BoardCamera at zoom 1 in the play rect.
func _view(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.proj.viewport_size = BoardProjection.base_size()
	var cam := BoardCamera.new(v)
	cam.fit()
	return v


func _cell(m: MapDef, x: int, y: int) -> Vector2i:
	return m.grid.cell_of_text(x, y)


## The surface the spec gives a text char at `level`.
func _surface(ch: String, level: int) -> float:
	var terrace := 0.0
	if ch == ".":
		terrace = H
	elif ch == "^":
		terrace = ROCK_H
	return level * STEP + terrace


# --- height_at / surface --------------------------------------------------------------------

func test_surface_per_kind_and_level() -> void:
	var m := _v3()
	# Level 3 land (0,0): 0.24 + 0.2; level 3 rock (13,0): 0.24 + 0.3; level 1 land (21,1):
	# 0.08 + 0.2; level 2 path (18,4): 0.16; level 3 lighthouse (13,3): 0.24; sea (24,0): 0.
	assert_float(TerraceBuilder.height_at(m, _cell(m, 0, 0))).is_equal_approx(0.44, EPS)
	assert_float(TerraceBuilder.height_at(m, _cell(m, 13, 0))).is_equal_approx(0.54, EPS)
	assert_float(TerraceBuilder.height_at(m, _cell(m, 21, 1))).is_equal_approx(0.28, EPS)
	assert_float(TerraceBuilder.height_at(m, _cell(m, 18, 4))).is_equal_approx(0.16, EPS)
	assert_float(TerraceBuilder.height_at(m, _cell(m, 13, 3))).is_equal_approx(0.24, EPS)
	assert_float(TerraceBuilder.height_at(m, _cell(m, 24, 0))).is_equal_approx(0.0, EPS)
	# TOP-4 rock: the highest surface of the spec.
	var t := _v3(true)
	assert_float(TerraceBuilder.height_at(t, _cell(t, 13, 0))).is_equal_approx(0.62, EPS)


func test_every_cell_matches_the_spec_formula() -> void:
	var root := _root()
	var m := _parse(root)
	for y in m.height:
		for x in m.width:
			var want := _surface((root["rows"][y] as String)[x], (root["heights"][y] as String)[x].to_int())
			assert_float(TerraceBuilder.height_at(m, _cell(m, x, y))).override_failure_message(
				"cell text (%d, %d)" % [x, y]).is_equal_approx(want, EPS)


func test_off_the_map_is_zero() -> void:
	var m := _v3()
	assert_float(TerraceBuilder.height_at(m, Vector2i(-1, -1))).is_equal(0.0)
	assert_float(TerraceBuilder.height_at(m, Vector2i(m.width, m.height))).is_equal(0.0)


func test_v2_map_heights_are_the_terrace_only() -> void:
	var m := _v2()
	for c in m.grid.cells():
		var want := 0.0
		match m.kind_at(c):
			MapDef.Kind.BUILDABLE: want = H
			MapDef.Kind.ROCK: want = ROCK_H
		assert_float(TerraceBuilder.height_at(m, c)).is_equal_approx(want, EPS)


# --- levels ---------------------------------------------------------------------------------

func test_levels_of_a_v2_map_are_the_old_planes() -> void:
	var m := _v2()
	assert_array(TerraceBuilder.levels(m)).has_size(3)
	var lv := TerraceBuilder.levels(m)
	assert_float(lv[0]).is_equal_approx(0.3, EPS)
	assert_float(lv[1]).is_equal_approx(0.2, EPS)
	assert_float(lv[2]).is_equal(0.0)


func test_levels_of_a_flat_map_is_just_the_floor() -> void:
	var m := MapDef.new()
	m.height = 3
	m.width = 3
	m.grid = GridFactory.make("square", 3, 3)
	m._read_rows(ConfigReader.new("map.json"), ["S#L", "~~~", "~~~"])
	var lv := TerraceBuilder.levels(m)
	assert_array(lv).has_size(1)
	assert_float(lv[0]).is_equal(0.0)


func test_levels_are_the_sorted_distinct_surfaces_of_a_v3_map() -> void:
	for top4 in [false, true]:
		var root := _root(top4)
		var m := _parse(root)
		var want: Array[float] = [0.0]
		for y in m.height:
			for x in m.width:
				var s := _surface((root["rows"][y] as String)[x], (root["heights"][y] as String)[x].to_int())
				var known := false
				for w in want:
					known = known or absf(w - s) < EPS
				if not known:
					want.append(s)
		want.sort()
		want.reverse()
		var got := TerraceBuilder.levels(m)
		assert_int(got.size()).is_equal(want.size())
		for i in want.size():
			assert_float(got[i]).is_equal_approx(want[i], EPS)
		assert_float(got[got.size() - 1]).is_equal(0.0)
		assert_bool(got.size() <= (m.max_height() + 1) * 3).is_true()


# --- build: passages and walls --------------------------------------------------------------

## The vertex count of the arrays whose colour is not white (walls), and all of them.
func _wall_verts(arrays: Array) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in v.size():
		if not c[i].is_equal_approx(Color.WHITE):
			out.append(v[i])
	return out


func test_build_raises_passages_and_walls_steps() -> void:
	var m := _v3()
	var g := m.grid
	var arrays := TerraceBuilder.build(m, null, g.bounds().grow(1.0))
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# A PATH cell at level 3 has a top: its centre vertex sits at 0.24.
	var path := _cell(m, 4, 4)
	assert_int(m.kind_at(path)).is_equal(MapDef.Kind.PATH)
	var ctr := g.centre(path)
	var found := false
	for p in verts:
		found = found or (absf(p.x - ctr.x) < EPS and absf(p.z - ctr.y) < EPS and absf(p.y - 0.24) < EPS)
	assert_bool(found).override_failure_message("no top fan at 0.24 over the level-3 path").is_true()
	# Exact triangle count from the spec rule: a fan triangle per polygon point of every raised
	# cell, two triangles per edge whose far side (or the map edge, surface 0) is lower, two
	# for the floor. Equal surfaces (the level-3 path run) add none.
	var want := 2
	for c in g.cells():
		var hc := TerraceBuilder.height_at(m, c)
		if hc <= 0.0:
			continue
		var n := g.polygon(c).size()
		var nbs := g.neighbours(c)
		want += n + 2 * (n - nbs.size())
		for nb in nbs:
			if TerraceBuilder.height_at(m, nb) < hc - EPS:
				want += 2
	assert_int(TerraceBuilder.triangle_count(arrays)).is_equal(want)


func test_a_one_level_step_between_two_path_cells_builds_a_wall() -> void:
	var m := _v3()
	var g := m.grid
	# Row 4's path: (17,4) at level 3 (0.24), (18,4) at level 2 (0.16): a 0.08 step.
	var hi := _cell(m, 17, 4)
	var lo := _cell(m, 18, 4)
	assert_int(m.kind_at(hi)).is_equal(MapDef.Kind.PATH)
	assert_int(m.kind_at(lo)).is_equal(MapDef.Kind.PATH)
	assert_bool(g.neighbours(hi).has(lo)).is_true()
	var arrays := TerraceBuilder.build(m, null, g.bounds().grow(1.0))
	var mid_x := (g.centre(hi).x + g.centre(lo).x) * 0.5
	var lip := false
	var foot := false
	for p in _wall_verts(arrays):
		if absf(p.x - mid_x) > 0.1 or absf(p.z - g.centre(hi).y) > 0.6:
			continue
		lip = lip or absf(p.y - 0.24) < EPS
		foot = foot or absf(p.y - 0.16) < EPS
	assert_bool(lip).override_failure_message("no wall lip at 0.24").is_true()
	assert_bool(foot).override_failure_message("wall foot is not the neighbour's 0.16").is_true()


# --- BoardView: cell_h / levels -------------------------------------------------------------

func test_view_cell_h_and_levels_follow_the_map() -> void:
	var m := _v3()
	var v := _view(m)
	for c in m.grid.cells():
		assert_float(v.cell_h(c)).is_equal(TerraceBuilder.height_at(m, c))
	assert_float(v.cell_h(Vector2i(-1, -1))).is_equal(0.0)
	assert_array(v.levels()).is_equal(TerraceBuilder.levels(m))
	# Replacing the map recomputes the levels (the cache is keyed on the MapDef).
	var t := _v3(true)
	v.grid = t.grid
	v.map = t
	assert_float(v.levels()[0]).is_equal_approx(0.62, EPS)
	assert_array(v.levels()).is_equal(TerraceBuilder.levels(t))


func test_a_view_without_a_map_is_flat() -> void:
	var v := BoardView.new()
	v.grid = GridFactory.make("hex", 5, 5)
	assert_array(v.levels()).is_equal([0.0])
	assert_float(v.cell_h(Vector2i(2, 2))).is_equal(0.0)
	assert_float(v.top_h()).is_equal(0.0)
	assert_float(v.flight_h()).is_equal(0.0)


# --- top_h / flight_h -----------------------------------------------------------------------

func test_top_and_flight_h_follow_the_top_surface() -> void:
	var t := _v3(true)
	var v := _view(t)
	assert_float(v.top_h()).is_equal_approx(0.62, EPS)
	assert_float(v.flight_h()).is_equal_approx(0.62, EPS)
	# v2: unchanged 0.3, with rock and without it (flyers keep the old altitude).
	var v2 := _view(_v2())
	assert_float(v2.top_h()).is_equal_approx(0.3, EPS)
	assert_float(v2.flight_h()).is_equal_approx(0.3, EPS)
	var m := MapDef.new()
	m.version = 2
	m.height = 3
	m.width = 3
	m.grid = GridFactory.make("square", 3, 3)
	m._read_rows(ConfigReader.new("map.json"), ["S#L", ".~~", "~~~"])
	var v1 := BoardView.new()
	v1.grid = m.grid
	v1.map = m
	assert_float(v1.top_h()).is_equal_approx(0.2, EPS)
	assert_float(v1.flight_h()).is_equal_approx(0.3, EPS)


func test_camera_fits_at_the_top_surface() -> void:
	var t := _v3(true)
	var v := BoardView.new()
	v.grid = t.grid
	v.map = t
	v.proj.viewport_size = BoardProjection.base_size()
	var cam := BoardCamera.new(v)
	cam.fit()
	var p := BoardProjection.new()
	p.viewport_size = v.proj.viewport_size
	# LT-244 §5: with no side fit the camera fits the whole map plus its town (pan_bounds)
	p.fit(v.pan_bounds(), cam.visible_rect, 0.62)
	assert_float(cam.d_fit).is_equal_approx(p.distance, 1e-3)
	p.fit(v.pan_bounds(), cam.visible_rect, 0.0)
	assert_bool(absf(cam.d_fit - p.distance) > 1e-3).override_failure_message(
		"the fit ignores the raised edge").is_true()


# --- picking --------------------------------------------------------------------------------

func _assert_every_top_picks_itself(m: MapDef) -> void:
	var v := _view(m)
	for c in m.grid.cells():
		var ctr := m.grid.centre(c)
		var s := v.proj.to_screen(Vector3(ctr.x, v.cell_h(c), ctr.y))
		assert_vector(Vector2(v.cell_at_screen(s))).override_failure_message(
			"top of %s at level surface %.2f picked %s" % [c, v.cell_h(c), v.cell_at_screen(s)]
		).is_equal(Vector2(c))


func test_pick_hits_every_cell_on_every_level_v3() -> void:
	_assert_every_top_picks_itself(_v3())


func test_pick_hits_every_cell_on_a_top_4_map() -> void:
	_assert_every_top_picks_itself(_v3(true))


func test_pick_v2_map_unchanged() -> void:
	_assert_every_top_picks_itself(_v2())


## The projected top face of every cell: cell -> [bounding Rect2, polygon].
func _top_faces(m: MapDef, v: BoardView) -> Dictionary:
	var out := {}
	for o in m.grid.cells():
		var poly := PackedVector2Array()
		for q in m.grid.polygon(o):
			poly.append(v.proj.to_screen(Vector3(q.x, v.cell_h(o), q.y)))
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for pt in poly:
			lo = lo.min(pt)
			hi = hi.max(pt)
		out[o] = [Rect2(lo, hi - lo), poly, v.cell_h(o)]
	# LT-244: a raised town cell west of column 0 (off the map) occludes like a map cell
	for o: Vector2i in TownPlan.of(m):
		var poly := PackedVector2Array()
		for q in m.grid.polygon(o):
			poly.append(v.proj.to_screen(Vector3(q.x, v.town_h(o), q.y)))
		var lo := Vector2.INF
		var hi := -Vector2.INF
		for pt in poly:
			lo = lo.min(pt)
			hi = hi.max(pt)
		out[o] = [Rect2(lo, hi - lo), poly, v.town_h(o)]
	return out


## True if another, higher cell's projected top face covers screen point `s` (that cell
## legitimately occludes `c`'s top there, so the pick may not be `c`).
func _occluded(ch: float, faces: Dictionary, c: Vector2i, s: Vector2) -> bool:
	for o: Vector2i in faces:
		var f: Array = faces[o]
		if o == c or float(f[2]) <= ch:
			continue
		if (f[0] as Rect2).has_point(s) and Geometry2D.is_point_in_polygon(s, f[1]):
			return true
	return false


## Off-centre picks: points 85% of the way from a cell's centre to each corner of its top face,
## at the true surface height (ray-plane truth: the point is inside c's polygon by construction).
## A wrong plane height lands the parallax in another cell, which centre picks never see.
func _assert_off_centre_top_points_pick_their_cell(m: MapDef) -> int:
	var v := _view(m)
	var faces := _top_faces(m, v)
	var checked := 0
	for c in m.grid.cells():
		var ctr := m.grid.centre(c)
		var h := v.cell_h(c)
		for q in m.grid.polygon(c):
			var w: Vector2 = ctr.lerp(q, 0.85)
			var s := v.proj.to_screen(Vector3(w.x, h, w.y))
			if _occluded(h, faces, c, s):
				continue
			checked += 1
			assert_vector(Vector2(v.cell_at_screen(s))).override_failure_message(
				"off-centre top point of %s (surface %.2f) picked %s" % [c, h, v.cell_at_screen(s)]
			).is_equal(Vector2(c))
	return checked


func test_off_centre_top_points_pick_their_cell_v3() -> void:
	assert_int(_assert_off_centre_top_points_pick_their_cell(_v3())).is_greater(100)


func test_off_centre_top_points_pick_their_cell_on_a_top_4_map() -> void:
	# Level 4 ROCK is 0.62, far above every fixed plane of the old [0.3, 0.2, 0].
	assert_int(_assert_off_centre_top_points_pick_their_cell(_v3(true))).is_greater(100)


func test_a_high_far_cell_does_not_steal_a_low_near_cell() -> void:
	var root := _root()
	# Land columns 0-10: row 0 (the far row) at level 4, rows 1-2 at level 0, so a level-4 top
	# (0.52) stands right behind a level-0 top (0.2).
	var rows: Array = root["heights"]
	for y in 3:
		var s: String = rows[y]
		var lvl := "4" if y == 0 else "0"
		rows[y] = lvl.repeat(11) + s.substr(11)
	var m := _parse(root)
	var v := _view(m)
	for x in 11:
		var far := _cell(m, x, 0)
		var near := _cell(m, x, 1)
		assert_float(v.cell_h(far)).is_equal_approx(0.52, EPS)
		assert_float(v.cell_h(near)).is_equal_approx(0.2, EPS)
		for c in [far, near]:
			var ctr := m.grid.centre(c)
			var s := v.proj.to_screen(Vector3(ctr.x, v.cell_h(c), ctr.y))
			assert_vector(Vector2(v.cell_at_screen(s))).override_failure_message(
				"top of %s picked %s" % [c, v.cell_at_screen(s)]).is_equal(Vector2(c))


# --- screen orientation and the far-row tap target ------------------------------------------

func test_land_stays_left() -> void:
	# §12.1: column 0 is left of the last column at zoom 1, on a 57-wide v2 map and the fixture.
	for m in [_v2(), _v3(true)]:
		var v := _view(m)
		for y in [0, m.height - 1]:
			var west := v.proj.to_screen(Vector3(m.grid.centre(_cell(m, 0, y)).x, 0, m.grid.centre(_cell(m, 0, y)).y))
			var last := _cell(m, m.width - 1, y)
			var east := v.proj.to_screen(Vector3(m.grid.centre(last).x, 0, m.grid.centre(last).y))
			assert_bool(west.x < east.x).override_failure_message(
				"column 0 at x %.1f, last column at %.1f" % [west.x, east.x]).is_true()


func test_flood_never_covers_an_island_top() -> void:
	# §3.3: the highest flood a wave may ask is TOP - 1, drawn at (TOP - 1) * STEP; the lowest
	# island that survives stands at 1 * STEP + H.
	assert_bool((TOP - 2) * TerraceBuilder.STEP < TerraceBuilder.H).is_true()
	assert_bool((TOP - 1) * TerraceBuilder.STEP < 1 * TerraceBuilder.STEP + TerraceBuilder.H).is_true()
	# On the TOP-4 map: every BUILDABLE cell above level 0 stands above the TOP - 1 water.
	var m := _v3(true)
	var flood := (m.max_height() - 1) * STEP
	var lowest := INF
	for c in m.grid.cells():
		if m.kind_at(c) == MapDef.Kind.BUILDABLE and m.height_at(c) >= 1:
			lowest = minf(lowest, TerraceBuilder.height_at(m, c))
	assert_float(lowest).is_less(INF)
	assert_bool(flood < lowest).override_failure_message(
		"flood %.2f vs lowest island %.2f" % [flood, lowest]).is_true()


## The smaller side (base px) of the screen bbox of far-row cell (x, 0)'s ground polygon.
func _far_cell_min_side(p: BoardProjection, g: GridTopology, x: int) -> float:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for q in g.polygon(g.cell_of_text(x, 0)):
		var s := p.to_screen(Vector3(q.x, 0.0, q.y))
		lo = lo.min(s)
		hi = hi.max(s)
	var d := hi - lo
	return minf(d.x, d.y)


func test_far_row_tap_target_at_top_062() -> void:
	# LT-128 §6: the far-row cell's smaller side >= 20 base px at fit zoom (zoom 1 is the
	# active front's fit, FrontView.fit_rect), the fit bounding the raised edge at 0.62.
	# 57-wide two-front hex map (maps/two_front_s1), 1200 x 675, tilt 35, fov 20.
	var m := _v2()
	var p := BoardProjection.new()
	p.viewport_size = Vector2(1200, 675)
	assert_float(p.tilt_deg).is_equal(35.0)
	assert_float(p.fov_deg).is_equal(20.0)
	for side in [-1, 1]:
		var r := FrontView.fit_rect(m, side)
		assert_bool(r.has_area()).is_true()
		p.fit(r, BoardView.play_rect(), 0.62)
		# Far-row cells inside the fit rect.
		for x in [r.position.x + 2.0, r.get_center().x, r.end.x - 2.0]:
			var side_px := _far_cell_min_side(p, m.grid, int(x))
			assert_bool(side_px >= 20.0).override_failure_message(
				"side %d, far-row cell %d: smaller side %.1f px < 20" % [side, int(x), side_px]
			).is_true()


func test_far_row_tap_target_through_the_camera_on_a_top_062_map() -> void:
	var t := _v3(true)
	var v := _view(t)
	assert_float(v.top_h()).is_equal_approx(0.62, EPS)
	# The 20 px bound itself, measured through the real camera (whatever its tilt).
	for x in [0, 6, 13, 20, 26]:
		var side := _far_cell_min_side(v.proj, t.grid, x)
		assert_bool(side >= 20.0).override_failure_message(
			"far-row cell %d: smaller side %.1f px < 20 (tilt %.1f)" % [x, side, v.proj.tilt_deg]
		).is_true()
