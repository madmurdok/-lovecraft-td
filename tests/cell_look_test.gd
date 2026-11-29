class_name CellLookTest
extends GdUnitTestSuite
## LT-160 (LT-149 §1 D1-D3, §7 F1): the jittered 12-gon look of hex cells. Pinned from the
## spec: shared corners and midpoints agree across neighbours, every point stays >= 0.20 cell
## from the centre, the jitter is deterministic per seed, seams follow the kind pair, the tint
## stays within +-5%, and square maps get no look.

const SEEDS: Array[int] = [0, 3, 123456789, -5]
const SIZES: Array[Vector2i] = [Vector2i(4, 3), Vector2i(24, 16), Vector2i(7, 20)]
const MIN_FROM_CENTRE := 0.20  ## midpoints (LT-149 §1 D2)
const MIN_CORNER_FROM_CENTRE := 0.36  ## corners (LT-149 §1 D2)
const EPS := 1e-5

const B := MapDef.Kind.BUILDABLE
const P := MapDef.Kind.PATH
const W := MapDef.Kind.WATER


func _hex(w: int, h: int) -> GridTopology:
	return GridFactory.make("hex", w, h)


func _map(kind: String, rows: Array) -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make(kind, m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


func _common(a: PackedVector2Array, b: PackedVector2Array) -> int:
	var n := 0
	for p in a:
		if b.has(p):
			n += 1
	return n


# --- polygon ---------------------------------------------------------------------------

func test_polygon_is_a_twelve_gon() -> void:
	var g := _hex(4, 3)
	var look := CellLook.new(g, 3)
	for c in g.cells():
		assert_int(look.polygon(c).size()).is_equal(12)


func test_neighbours_share_both_corners_and_the_midpoint_exactly() -> void:
	for size in SIZES:
		var g := _hex(size.x, size.y)
		for s in SEEDS:
			var look := CellLook.new(g, s)
			for c in g.cells():
				var p := look.polygon(c)
				for n in g.neighbours(c):
					assert_int(_common(p, look.polygon(n))) \
						.override_failure_message("%s -> %s seed %d" % [c, n, s]).is_equal(3)


func test_map_edge_cells_agree_with_the_same_cell_on_a_larger_map() -> void:
	# A point is hashed from its unjittered position and the seed only, so the border of a
	# small map and the interior of a bigger one place it identically.
	for s in SEEDS:
		var small := CellLook.new(_hex(4, 3), s)
		var big := CellLook.new(_hex(24, 16), s)
		for c: Vector2i in [Vector2i(0, 0), Vector2i(3, 0), Vector2i(0, 2), Vector2i(3, 2),
				Vector2i(1, 1)]:
			assert_array(small.polygon(c)).override_failure_message("%s seed %d" % [c, s]) \
				.is_equal(big.polygon(c))


func test_every_corner_and_midpoint_stays_at_least_a_fifth_of_a_cell_from_the_centre() -> void:
	for size in SIZES:
		var g := _hex(size.x, size.y)
		for s in SEEDS:
			var look := CellLook.new(g, s)
			var least_corner := INF
			var least_mid := INF
			for c in g.cells():
				var ctr := g.centre(c)
				var poly := look.polygon(c)
				for i in poly.size():  # corner i at even indices, midpoint of edge i after it
					var d := (poly[i] - ctr).length()
					if i % 2 == 0:
						least_corner = minf(least_corner, d)
					else:
						least_mid = minf(least_mid, d)
			assert_float(least_corner).override_failure_message("corner seed %d %s" % [s, size]) \
				.is_greater_equal(MIN_CORNER_FROM_CENTRE)
			assert_float(least_mid).override_failure_message("midpoint seed %d %s" % [s, size]) \
				.is_greater_equal(MIN_FROM_CENTRE)


func test_polygon_is_deterministic_per_seed_and_a_new_seed_moves_it() -> void:
	var g := _hex(6, 5)
	var a := CellLook.new(g, 7)
	var again := CellLook.new(g, 7)
	var other := CellLook.new(g, 8)
	var moved := 0
	for c in g.cells():
		assert_array(a.polygon(c)).is_equal(again.polygon(c))
		if a.polygon(c) != other.polygon(c):
			moved += 1
	assert_int(moved).is_equal(g.cell_count())


func test_polygon_returns_a_copy() -> void:
	var look := CellLook.new(_hex(3, 3), 1)
	var c := Vector2i(1, 1)
	var before := look.polygon(c)
	var p := look.polygon(c)
	p[0] = Vector2(99, 99)
	assert_array(look.polygon(c)).is_equal(before)


# --- for_map ---------------------------------------------------------------------------

func test_for_map_is_null_on_square_and_a_look_on_hex() -> void:
	var rows := [".S..", "#..~", "L..."]
	assert_object(CellLook.for_map(_map("square", rows))).is_null()
	var look := CellLook.for_map(_map("hex", rows))
	assert_object(look).is_not_null()
	assert_int(look.polygon(Vector2i(1, 1)).size()).is_equal(12)


func test_for_map_gives_one_map_one_look() -> void:
	var m := _map("hex", [".S..", "#..~", "L..."])
	var a := CellLook.for_map(m)
	var b := CellLook.for_map(m)
	for c in m.grid.cells():
		assert_array(a.polygon(c)).is_equal(b.polygon(c))


func test_square_tiles_are_the_plain_grid_polygon() -> void:
	var m := _map("square", [".S..", "#..~", "L..."])
	var layer: Board.MapLayer = auto_free(Board.MapLayer.new())
	add_child(layer)
	layer.set_map(m)
	assert_object(layer.view.look).is_null()
	for c in m.grid.cells():
		var expect := PackedVector2Array()
		for p in m.grid.polygon(c):
			expect.append(layer.view.ground(p))
		assert_array(layer.view.cell_polygon(c)).is_equal(expect)
	# plain fills in the exact kind colours, plus the grid lines the hex look replaces
	var grid_tris := 0
	for col in layer.tris.colors:
		if col == Board.COLOR_GRID:
			grid_tris += 1
		else:
			assert_bool([Board.COLOR_BUILDABLE, Board.COLOR_PATH, BoardPalette.COLOR_WATER,
				Board.COLOR_START, Board.COLOR_LIGHTHOUSE].has(col)).is_true()
	assert_int(grid_tris).is_greater(0)


# --- seams -----------------------------------------------------------------------------

func test_seam_between_land_cells_is_faint() -> void:
	assert_int(CellLook.seam_of(B, B)).is_equal(CellLook.Seam.FAINT)


func test_no_seam_inside_water_or_inside_a_channel() -> void:
	assert_int(CellLook.seam_of(W, W)).is_equal(CellLook.Seam.NONE)
	assert_int(CellLook.seam_of(P, P)).is_equal(CellLook.Seam.NONE)


func test_a_channel_against_open_water_is_faint_both_ways() -> void:
	assert_int(CellLook.seam_of(P, W)).is_equal(CellLook.Seam.FAINT)
	assert_int(CellLook.seam_of(W, P)).is_equal(CellLook.Seam.FAINT)


func test_land_against_channel_or_water_is_a_firm_coast_both_ways() -> void:
	for k in [P, W]:
		assert_int(CellLook.seam_of(B, k)).is_equal(CellLook.Seam.COAST)
		assert_int(CellLook.seam_of(k, B)).is_equal(CellLook.Seam.COAST)


func test_the_map_edge_is_a_coast_for_land_and_nothing_for_water() -> void:
	assert_int(CellLook.seam_of(B, -1)).is_equal(CellLook.Seam.COAST)
	assert_int(CellLook.seam_of(W, -1)).is_equal(CellLook.Seam.NONE)
	assert_int(CellLook.seam_of(P, -1)).is_equal(CellLook.Seam.NONE)


func test_a_coast_seam_is_firmer_than_a_faint_one() -> void:
	assert_float(CellLook.SEAM_COAST.a).is_greater(CellLook.SEAM_FAINT.a)
	assert_float(CellLook.SEAM_COAST_PX).is_greater_equal(CellLook.SEAM_FAINT_PX)


# --- tint ------------------------------------------------------------------------------

func test_tint_stays_within_five_percent_and_keeps_alpha() -> void:
	var g := _hex(24, 16)
	var base := Color(0.5, 0.4, 0.2, 0.7)
	for s in SEEDS:
		var look := CellLook.new(g, s)
		var seen := {}
		for c in g.cells():
			var t := look.tint(c, base)
			assert_float(t.a).is_equal_approx(base.a, EPS)
			var f := t.r / base.r
			assert_float(f).is_between(0.95 - EPS, 1.05 + EPS)
			assert_float(t.g / base.g).is_equal_approx(f, EPS)
			assert_float(t.b / base.b).is_equal_approx(f, EPS)
			assert_object(t).is_equal(look.tint(c, base))
			seen[snappedf(f, 1e-4)] = true
		assert_int(seen.size()).override_failure_message("tint never varies").is_greater(1)
