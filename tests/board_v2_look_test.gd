class_name BoardV2LookTest
extends GdUnitTestSuite
## LT-175 (LT-168 §6.1 I6, view pins for I5 / LT-174; LT-168 §4.5; LT-18 §2 cell model): the v2
## board without a Game. ROCK stands at TerraceBuilder.ROCK_H (height_of, the terrace tops and
## the rock -> island wall, BoardView.cell_h / top_h under b2, 0 in flat mode, a pick on a rock
## top picks that rock); rock seams; the tile colours (v2 CHANNEL as shoal, ROCK grey, ISLAND
## the land colour, a v1 PATH unchanged); the start inset on every v2 entry and on the spawn
## only on v1 (data/map.json and a hex v1 fixture keep the v1 colour rule).
## No frames, no timers: plain calls only.
##
## Controls (revert production code, never the test; each named test must fail):
## - terrace_builder.gd height_of: drop the ROCK -> ROCK_H arm (rock at 0): every ROCK height
##   test but test_flat_view_keeps_rock_at_zero (test_b2_a_click_on_a_rock_top_picks_that_rock
##   included).
## - cell_look.gd _raised: BUILDABLE only (rock not raised): the rock seams test.
## - board.gd MapLayer.fill_color: PATH always Board.COLOR_PATH (no v2 channel colour):
##   test_fill_colour_per_kind_and_version and
##   test_v2_tiles_draw_shoal_channels_grey_rock_and_land_islands.
## - board.gd MapLayer.fill_color: drop the ROCK -> COLOR_ROCK arm: the same two tests.
## - board.gd MapLayer.build_tris: starts stay [m.spawn] on v2:
##   test_v2_draws_a_start_inset_on_every_entry.
## - board.gd MapLayer.fill_color: PATH always COLOR_CHANNEL (a v1 path gets the channel
##   colour): test_fill_colour_per_kind_and_version and both v1 ..._one_spawn_inset tests.

const EPS := 1e-5
const B := MapDef.Kind.BUILDABLE
const P := MapDef.Kind.PATH
const W := MapDef.Kind.WATER
const R := MapDef.Kind.ROCK

## Two entries, a channel network to L, rock blocks, islands.
const V2_ROWS: Array = [
	"S####^^...",
	"~...#^^.~~",
	"~...#####L",
	"~...#^^..~",
	"S####^^..~",
	"~~~~~~~~~~",
]
## One rock cell (1, 1) with land on its left, a channel above and water right and below.
const V2_ONE_ROCK: Array = ["S#L", ".^~", "~~~"]
const HEX_V1_ROWS: Array = [".S..", "#..~", "L..."]


func _map(kind: String, rows: Array, version := 1) -> MapDef:
	var m := MapDef.new()
	m.version = version
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	var r := ConfigReader.new("map.json")
	m._read_rows(r, rows)
	assert_array(r.errors).is_empty()
	return m


func _cells_of(m: MapDef, k: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in m.grid.cells():
		if m.kind_at(c) == k:
			out.append(c)
	return out


## A b2 view over `m` (a projection, as in board_height_view_test), centred on the map.
func _b2(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.proj = BoardProjection.new()
	v.proj.target = Vector2(m.width * 0.5, m.height * 0.5)
	v.proj.distance = 14.0
	return v


func _flat(m: MapDef) -> BoardView:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	return v


func _layer(m: MapDef) -> Board.MapLayer:
	var layer: Board.MapLayer = auto_free(Board.MapLayer.new())
	add_child(layer)
	layer.set_map(m)
	return layer


## The colours of the map layer's triangles that hold a point near `cell`'s centre, in draw
## order. The point is nudged off the centre (OFF, well inside the tile and its insets) so it
## never sits on a diagonal shared by two triangles of one polygon.
const OFF := Vector2(0.11, 0.07)


func _colours_at(layer: Board.MapLayer, m: MapDef, cell: Vector2i) -> Array[Color]:
	var p := layer.view.ground(m.grid.centre(cell) + OFF)
	var t := layer.tris
	var out: Array[Color] = []
	for i in range(0, t.verts.size(), 3):
		if Geometry2D.point_is_inside_triangle(p, t.verts[i], t.verts[i + 1], t.verts[i + 2]):
			out.append(t.colors[i])
	return out


## The cells whose centre lies under a triangle of colour `col`.
func _cells_marked(layer: Board.MapLayer, m: MapDef, col: Color) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in m.grid.cells():
		if _colours_at(layer, m, c).has(col):
			out.append(c)
	return out


## Spec colour of kind `k` (LT-18 §2, owner: colours stay): v1 path keeps Board.COLOR_PATH.
func _spec_colour(version: int, k: int) -> Color:
	match k:
		B:
			return Board.COLOR_BUILDABLE
		P:
			return BoardPalette.COLOR_CHANNEL if version >= 2 else Board.COLOR_PATH
		R:
			return BoardPalette.COLOR_ROCK
	return BoardPalette.COLOR_WATER


## Every cell's first triangle under its centre (its fill) has the spec colour (tinted on hex).
func _assert_fills(layer: Board.MapLayer, m: MapDef) -> void:
	for c in m.grid.cells():
		var cols := _colours_at(layer, m, c)
		assert_array(cols).override_failure_message("no fill under %s" % c).is_not_empty()
		var want := _spec_colour(m.version, m.kind_at(c))
		if layer.view.look != null:
			want = layer.view.look.tint(c, want)
		assert_that(cols[0]).override_failure_message("fill of %s (kind %d): %s, want %s"
			% [c, m.kind_at(c), cols[0], want]).is_equal(want)


# --- ROCK height ----------------------------------------------------------------------------

func test_rock_stands_at_rock_h_above_the_land() -> void:
	assert_float(TerraceBuilder.height_of(R)).is_equal(TerraceBuilder.ROCK_H)
	assert_float(TerraceBuilder.height_of(B)).is_equal(TerraceBuilder.H)
	assert_float(TerraceBuilder.ROCK_H).is_greater(TerraceBuilder.H)
	for k in [P, W, -1]:
		assert_float(TerraceBuilder.height_of(k)).is_equal(0.0)
	# the rock level is the top pick plane
	assert_float(TerraceBuilder.LEVELS[0]).is_equal(TerraceBuilder.ROCK_H)


func test_terraces_put_rock_tops_at_rock_h_and_one_wall_down_to_the_island() -> void:
	var m := _map("square", V2_ONE_ROCK, 2)
	var a := TerraceBuilder.build(m, null, Rect2(-1.0, -1.0, 5.0, 5.0))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var top := -INF
	var rock_tops := 0
	for i in v.size():
		top = maxf(top, v[i].y)
		if cols[i].is_equal_approx(Color.WHITE) and absf(v[i].y - TerraceBuilder.ROCK_H) < EPS:
			rock_tops += 1
	assert_float(top).is_equal_approx(TerraceBuilder.ROCK_H, EPS)
	assert_int(rock_tops).is_greater(0)
	# the rock|island edge x = 1, z in [1, 2]: one wall quad (two triangles), ROCK_H down to H
	var tris := 0
	var lo := INF
	var hi := -INF
	for i in range(0, v.size(), 3):
		var on_edge := true
		for j in 3:
			var q := v[i + j]
			if cols[i + j].is_equal_approx(Color.WHITE) or absf(q.x - 1.0) > EPS \
					or q.z < 1.0 - EPS or q.z > 2.0 + EPS:
				on_edge = false
		if on_edge:
			tris += 1
			for j in 3:
				lo = minf(lo, v[i + j].y)
				hi = maxf(hi, v[i + j].y)
	assert_int(tris).is_equal(2)
	assert_float(lo).is_equal_approx(TerraceBuilder.H, EPS)
	assert_float(hi).is_equal_approx(TerraceBuilder.ROCK_H, EPS)


func test_b2_view_gives_rock_its_height_and_the_map_top() -> void:
	var m := _map("square", V2_ROWS, 2)
	var v := _b2(m)
	var rocks := _cells_of(m, R)
	assert_array(rocks).is_not_empty()
	for c in rocks:
		assert_float(v.cell_h(c)).is_equal(TerraceBuilder.ROCK_H)
	for c in _cells_of(m, B):
		assert_float(v.cell_h(c)).is_equal(TerraceBuilder.H)
	for c in _cells_of(m, P) + _cells_of(m, W):
		assert_float(v.cell_h(c)).is_equal(0.0)
	assert_float(v.top_h()).is_equal(TerraceBuilder.ROCK_H)


func test_flat_view_keeps_rock_at_zero() -> void:
	var m := _map("square", V2_ROWS, 2)
	var v := _flat(m)
	for c in _cells_of(m, R):
		assert_float(v.cell_h(c)).is_equal(0.0)
		var p := m.grid.centre(c)
		assert_vector(Vector2(v.cell_at_screen(v.origin() + v.project(p)))).is_equal(Vector2(c))
	assert_float(v.top_h()).is_equal(0.0)


## The point aimed at is the rock top's far corner (the one the view ray runs toward, from the
## projection): at ROCK_H it lies inside the rock, but the same ray meets the ground (y = 0)
## in another cell. A flat rock (height 0) is never picked at a raised level, so the pick
## would be that ground cell or a land top there, never the rock: the test needs the lift.
func test_b2_a_click_on_a_rock_top_picks_that_rock() -> void:
	var m := _map("square", V2_ROWS, 2)
	var v := _b2(m)
	for c in _cells_of(m, R):
		var p := m.grid.centre(c)
		var d: Vector3 = v.proj.ray(v.proj.to_screen(Vector3(p.x, TerraceBuilder.ROCK_H, p.y)))[1]
		var far := p + Vector2(signf(d.x), signf(d.z)) * 0.45
		var s := v.proj.to_screen(Vector3(far.x, TerraceBuilder.ROCK_H, far.y))
		# the precondition: if the rock were flat, this ray picks some other cell
		assert_vector(Vector2(v.cell_at_ground(v.proj.plane_hit(s, 0.0)))) \
			.override_failure_message("rock %s: ground hit still in the rock" % c) \
			.is_not_equal(Vector2(c))
		assert_vector(Vector2(v.cell_at_screen(s))).override_failure_message("rock %s" % c) \
			.is_equal(Vector2(c))


# --- seams ----------------------------------------------------------------------------------

func test_rock_seams_faint_between_rocks_and_a_coast_against_everything_else() -> void:
	assert_int(CellLook.seam_of(R, R)).is_equal(CellLook.Seam.FAINT)
	for k in [B, P, W]:
		assert_int(CellLook.seam_of(R, k)).override_failure_message("rock|%d" % k) \
			.is_equal(CellLook.Seam.COAST)
		assert_int(CellLook.seam_of(k, R)).override_failure_message("%d|rock" % k) \
			.is_equal(CellLook.Seam.COAST)
	assert_int(CellLook.seam_of(R, -1)).is_equal(CellLook.Seam.COAST)


# --- tile colours and insets ----------------------------------------------------------------

func test_fill_colour_per_kind_and_version() -> void:
	var v1 := _map("square", ["S#L", "...", "~~~"])
	var v2 := _map("square", V2_ROWS, 2)
	# the pins below can tell the looks apart
	assert_that(BoardPalette.COLOR_CHANNEL).is_not_equal(Board.COLOR_PATH)
	assert_that(BoardPalette.COLOR_ROCK).is_not_equal(Board.COLOR_BUILDABLE)
	assert_that(BoardPalette.COLOR_ROCK).is_not_equal(BoardPalette.COLOR_CHANNEL)
	for m in [v1, v2]:
		assert_that(Board.MapLayer.fill_color(m, B)).is_equal(Board.COLOR_BUILDABLE)
		assert_that(Board.MapLayer.fill_color(m, W)).is_equal(BoardPalette.COLOR_WATER)
	assert_that(Board.MapLayer.fill_color(v1, P)).is_equal(Board.COLOR_PATH)
	assert_that(Board.MapLayer.fill_color(v2, P)).is_equal(BoardPalette.COLOR_CHANNEL)
	assert_that(Board.MapLayer.fill_color(v2, R)).is_equal(BoardPalette.COLOR_ROCK)


func test_v2_tiles_draw_shoal_channels_grey_rock_and_land_islands() -> void:
	var m := _map("square", V2_ROWS, 2)
	var layer := _layer(m)
	_assert_fills(layer, m)


func test_v2_draws_a_start_inset_on_every_entry() -> void:
	var m := _map("square", V2_ROWS, 2)
	assert_int(m.entries.size()).is_greater(1)
	var layer := _layer(m)
	assert_array(_cells_marked(layer, m, Board.COLOR_START)) \
		.contains_exactly_in_any_order(m.entries)
	assert_array(_cells_marked(layer, m, Board.COLOR_LIGHTHOUSE)).is_equal([m.lighthouse])


func test_v1_real_map_keeps_the_v1_colours_and_the_one_spawn_inset() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var m: MapDef = r.config.map
	assert_int(m.version).is_equal(1)
	var layer := _layer(m)
	_assert_fills(layer, m)
	assert_array(_cells_marked(layer, m, Board.COLOR_START)).is_equal([m.spawn])
	assert_array(_cells_marked(layer, m, Board.COLOR_LIGHTHOUSE)).is_equal([m.lighthouse])
	# a v1 map has no rock and draws no v2 look
	assert_array(_cells_of(m, R)).is_empty()
	for col in layer.tris.colors:
		assert_bool(col == BoardPalette.COLOR_CHANNEL or col == BoardPalette.COLOR_ROCK).is_false()


func test_v1_hex_map_keeps_the_v1_colours_and_the_one_spawn_inset() -> void:
	var m := _map("hex", HEX_V1_ROWS)
	var layer := _layer(m)
	assert_object(layer.view.look).is_not_null()
	_assert_fills(layer, m)
	assert_array(_cells_marked(layer, m, Board.COLOR_START)).is_equal([m.spawn])
