class_name TerraceBuilderTest
extends GdUnitTestSuite
## LT-162 (LT-149 §3 D5, §7 F3): TerraceBuilder, the raised board as geometry. Pinned from the
## spec: BUILDABLE tops at 0.2 cell, everything else at 0; every top vertex has the flat
## plane's UV at its xz; a wall quad per polygon segment where a cell is higher than the
## neighbour across it (map edges included), once per edge, none between equal heights; wall
## shade 0.62 at the lip to 0.38 at the foot; [] when nothing is raised. Counts are exact on
## small maps: a top fan is one triangle per polygon point, a wall segment two triangles, the
## floor two.

const H := 0.2  ## spec D5, written out on purpose (not TerraceBuilder.H)
const RECT := Rect2(-1.0, -1.0, 6.0, 6.0)
const EPS := 1e-5

## One raised cell in the middle of water, a path on the top row.
const SQ_ONE: Array = ["S#L", "~.~", "~~~"]
## A raised row under the path: edge cells touch the map edge; the middle cell has equal
## neighbours left and right.
const SQ_ROW: Array = ["S#L", "...", "~~~"]
const SQ_FLAT: Array = ["S#L", "~~~", "~~~"]
const HEX_ROWS: Array = [".S..", "#..~", "L..."]
const HEX_FLAT: Array = ["~S~~", "#~~~", "L~~~"]


func _map(kind: String, rows: Array) -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


func _verts(arrays: Array) -> PackedVector3Array:
	return arrays[Mesh.ARRAY_VERTEX]


func _uvs(arrays: Array) -> PackedVector2Array:
	return arrays[Mesh.ARRAY_TEX_UV]


func _cols(arrays: Array) -> PackedColorArray:
	return arrays[Mesh.ARRAY_COLOR]


## Vertex indices of wall triangles (shaded, not white) as whole triangles' vertex indices.
func _wall_idx(arrays: Array) -> Array[int]:
	var out: Array[int] = []
	var cols := _cols(arrays)
	for i in cols.size():
		if not cols[i].is_equal_approx(Color.WHITE):
			out.append(i)
	return out


## The lip segments (two top-height points, rounded, sorted) of every wall quad: key per
## quad, so a repeated key is an edge built twice.
func _wall_keys(arrays: Array) -> Array[String]:
	var v := _verts(arrays)
	var keys: Array[String] = []
	var idx := _wall_idx(arrays)
	for q in idx.size() / 6:
		var pts: Array[String] = []
		for j in 6:
			var p := v[idx[q * 6 + j]]
			if absf(p.y - H) < EPS:
				var s := "%.3f,%.3f" % [p.x, p.z]
				if not pts.has(s):
					pts.append(s)
		pts.sort()
		keys.append("|".join(pts))
	return keys


func _has_dupes(a: Array[String]) -> bool:
	var seen := {}
	for s in a:
		if seen.has(s):
			return true
		seen[s] = true
	return false


# --- height_of ---------------------------------------------------------------------------

func test_height_of_land_is_a_fifth_of_a_cell_and_all_else_is_zero() -> void:
	assert_float(TerraceBuilder.height_of(MapDef.Kind.BUILDABLE)).is_equal(H)
	assert_float(TerraceBuilder.height_of(MapDef.Kind.PATH)).is_equal(0.0)
	assert_float(TerraceBuilder.height_of(MapDef.Kind.WATER)).is_equal(0.0)
	assert_float(TerraceBuilder.height_of(-1)).is_equal(0.0)


# --- nothing raised ----------------------------------------------------------------------

func test_build_returns_empty_when_nothing_is_raised() -> void:
	assert_array(TerraceBuilder.build(_map("square", SQ_FLAT), null, RECT)).is_empty()
	var hm := _map("hex", HEX_FLAT)
	assert_array(TerraceBuilder.build(hm, CellLook.for_map(hm), RECT)).is_empty()
	assert_int(TerraceBuilder.triangle_count([])).is_equal(0)


# --- square maps (no look) ---------------------------------------------------------------

func test_square_single_cell_counts_and_heights() -> void:
	var a := TerraceBuilder.build(_map("square", SQ_ONE), null, RECT)
	# top fan 4 + 4 walls x 2 (path above, water on the other three sides) + floor 2
	assert_int(TerraceBuilder.triangle_count(a)).is_equal(4 + 8 + 2)
	assert_int(_verts(a).size()).is_equal(14 * 3)
	var tops := 0
	for i in _verts(a).size():
		if _cols(a)[i].is_equal_approx(Color.WHITE) and absf(_verts(a)[i].y - H) < EPS:
			tops += 1
	assert_int(tops).is_equal(4 * 3)  # the fan's triangles, at 0.2


func test_square_floor_covers_the_rect_at_zero() -> void:
	var a := TerraceBuilder.build(_map("square", SQ_ONE), null, RECT)
	var v := _verts(a)
	var n := v.size()
	for i in range(n - 6, n):  # the last two triangles
		assert_float(v[i].y).is_equal(0.0)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for i in range(n - 6, n):
		lo = lo.min(Vector2(v[i].x, v[i].z))
		hi = hi.max(Vector2(v[i].x, v[i].z))
	assert_vector(lo).is_equal_approx(RECT.position, Vector2.ONE * EPS)
	assert_vector(hi).is_equal_approx(RECT.end, Vector2.ONE * EPS)


func test_square_row_walls_only_on_drops_and_map_edges() -> void:
	var a := TerraceBuilder.build(_map("square", SQ_ROW), null, RECT)
	# cells (0,1) and (2,1): map edge + path above + water below = 3 walls each; (1,1): path
	# above + water below = 2; the two edges between equal-height cells build nothing.
	assert_int(_wall_idx(a).size()).is_equal(8 * 6)
	assert_int(TerraceBuilder.triangle_count(a)).is_equal(3 * 4 + 8 * 2 + 2)
	var keys := _wall_keys(a)
	assert_bool(_has_dupes(keys)).is_false()
	assert_array(keys).contains(["0.000,1.000|0.000,2.000"])  # (0,1)'s left edge: the map edge
	assert_array(keys).contains(["3.000,1.000|3.000,2.000"])  # (2,1)'s right edge
	assert_array(keys).not_contains(["1.000,1.000|1.000,2.000"])  # between equal cells
	assert_array(keys).not_contains(["2.000,1.000|2.000,2.000"])


func test_square_wall_runs_from_the_lip_to_the_foot_on_the_higher_side_only() -> void:
	var a := TerraceBuilder.build(_map("square", SQ_ONE), null, RECT)
	var v := _verts(a)
	for i in _wall_idx(a):
		assert_float(v[i].y).is_between(-EPS, H + EPS)  # no wall dips below the floor or rises past a top
	# the edge y = 1 between the path (above) and the raised cell: one quad, 0 .. 0.2
	var n := 0
	for k in _wall_keys(a):
		if k == "1.000,1.000|2.000,1.000":
			n += 1
	assert_int(n).is_equal(1)


# --- UVs and shade -----------------------------------------------------------------------

func test_every_top_and_floor_vertex_has_the_plane_uv() -> void:
	for sc in [["square", SQ_ROW, false], ["hex", HEX_ROWS, true]]:
		var m := _map(sc[0], sc[1])
		var look: CellLook = CellLook.for_map(m) if sc[2] else null
		var a := TerraceBuilder.build(m, look, RECT)
		var v := _verts(a)
		var checked := 0
		for i in v.size():
			if _cols(a)[i].is_equal_approx(Color.WHITE):
				var want := (Vector2(v[i].x, v[i].z) - RECT.position) / RECT.size
				assert_vector(_uvs(a)[i]).is_equal_approx(want, Vector2.ONE * EPS)
				checked += 1
		assert_int(checked).is_greater(6)  # more than the floor


func test_wall_uv_samples_a_twentieth_of_a_cell_inside_the_edge() -> void:
	var m := _map("square", SQ_ONE)
	var a := TerraceBuilder.build(m, null, RECT)
	var v := _verts(a)
	var idx := _wall_idx(a)
	var seen := 0
	for i in idx:
		var p := Vector2(v[i].x, v[i].z)
		# the cell is (1,1) .. (2,2), centre (1.5, 1.5); the UV's xz is inset 0.05 towards it
		var inset := (Vector2(1.5, 1.5) - p).normalized() * 0.05
		var want := ((p + inset) - RECT.position) / RECT.size
		assert_vector(_uvs(a)[i]).is_equal_approx(want, Vector2.ONE * EPS)
		seen += 1
	assert_int(seen).is_equal(4 * 6)  # four walls, six vertices each


func test_wall_shade_is_062_at_the_lip_and_038_at_the_foot() -> void:
	for sc in [["square", SQ_ONE, false], ["hex", HEX_ROWS, true]]:
		var m := _map(sc[0], sc[1])
		var look: CellLook = CellLook.for_map(m) if sc[2] else null
		var a := TerraceBuilder.build(m, look, RECT)
		var idx := _wall_idx(a)
		assert_int(idx.size()).is_greater(0)
		for i in idx:
			var c := _cols(a)[i]
			var want := 0.62 if absf(_verts(a)[i].y - H) < EPS else 0.38
			assert_float(c.r).is_equal_approx(want, EPS)
			assert_float(c.g).is_equal_approx(want, EPS)
			assert_float(c.b).is_equal_approx(want, EPS)
			assert_float(_verts(a)[i].y).is_equal_approx(H if want > 0.5 else 0.0, EPS)


# --- hex maps (jittered look) ------------------------------------------------------------

func test_hex_counts_follow_the_look_polygons_and_edge_neighbours() -> void:
	var m := _map("hex", HEX_ROWS)
	var look := CellLook.for_map(m)
	var land := 0
	var drops := 0  # grid edges whose far side is lower or off the map
	for c in m.grid.cells():
		if m.kind_at(c) != MapDef.Kind.BUILDABLE:
			continue
		land += 1
		for e in 6:
			var nb := look.edge_neighbour(c, e)
			if not m.grid.contains(nb) or m.kind_at(nb) != MapDef.Kind.BUILDABLE:
				drops += 1
	assert_int(land).is_greater(0)
	assert_int(drops).is_greater(0)
	var a := TerraceBuilder.build(m, look, RECT)
	# a 12-gon fan per land cell, two wall segments (2 triangles each) per drop edge, floor 2
	assert_int(TerraceBuilder.triangle_count(a)).is_equal(land * 12 + drops * 4 + 2)
	assert_bool(_has_dupes(_wall_keys(a))).is_false()


func test_hex_tops_sit_at_height_and_follow_the_look_polygon() -> void:
	var m := _map("hex", HEX_ROWS)
	var look := CellLook.for_map(m)
	var a := TerraceBuilder.build(m, look, RECT)
	var v := _verts(a)
	var tops := {}
	for i in v.size():
		if _cols(a)[i].is_equal_approx(Color.WHITE) and absf(v[i].y - H) < EPS:
			tops["%.4f,%.4f" % [v[i].x, v[i].z]] = true
	for c in m.grid.cells():
		if m.kind_at(c) == MapDef.Kind.BUILDABLE:
			for p in look.polygon(c):
				assert_bool(tops.has("%.4f,%.4f" % [p.x, p.y])).is_true()
