class_name CellPickTest
extends GdUnitTestSuite
## LT-161 (LT-149 §2 D4, §7 F2): on hex maps BoardView.cell_at_ground (the pick under
## cell_at_screen) picks the cell whose drawn jittered polygon (cell_polygon, from CellLook)
## holds the ground point; square is unchanged. Probe points are found by scanning each
## polygon's bounds (board-plane px), not hard-coded. LT-203: polygons are ground px, so the
## probes go through cell_at_ground(px / CELL); the screen path is pinned on cell centres.

const STEP := 1.0


func _hex_view(seed_value := 3) -> BoardView:
	var v := BoardView.new()
	v.grid = HexGrid.new(5, 4)
	v.look = CellLook.new(v.grid, seed_value)
	return v


## Board-plane px -> ground cell units (the inverse of BoardView.ground).
func _u(ground_px: Vector2) -> Vector2:
	return ground_px * BoardView.new().px_to_cells(1.0)


## Cells whose drawn polygon holds `pt`. Polygons do not overlap, but is_point_in_polygon counts points within ~1e-4 of a shared edge in both, so only a point with exactly
## one owner has a guaranteed pick.
func _owners(v: BoardView, pt: Vector2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in v.grid.cells():
		if Geometry2D.is_point_in_polygon(pt, v.cell_polygon(c)):
			out.append(c)
	return out


## Points (board-plane px) inside `cell`'s drawn polygon whose plain hex cell is `hex_pred`.
func _scan(v: BoardView, cell: Vector2i, hex_pred: Callable) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var poly := v.cell_polygon(cell)
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	var y := r.position.y
	while y <= r.end.y:
		var x := r.position.x
		while x <= r.end.x:
			var pt := Vector2(x, y)
			if Geometry2D.is_point_in_polygon(pt, poly) and _owners(v, pt).size() == 1 and hex_pred.call(v.grid.cell_at(_u(pt))):
				out.append(pt)
			x += STEP
		y += STEP
	return out


func test_a_point_in_a_bulge_picks_the_polygon_owner_not_the_hex_cell() -> void:
	var v := _hex_view()
	var found := 0
	for a in v.grid.cells():
		var pts := _scan(v, a, func(h: Vector2i) -> bool: return h != a and v.grid.contains(h))
		for pt in pts:
			found += 1
			assert_object(v.grid.cell_at(_u(pt))).is_not_equal(a)
			assert_object(v.cell_at_ground(_u(pt))).override_failure_message("%s at %s" % [a, pt]).is_equal(a)
	assert_int(found).override_failure_message("no bulge point found").is_greater(0)


func test_a_point_in_an_in_bounds_neighbours_polygon_but_an_out_of_bounds_hex_cell_picks_the_neighbour() -> void:
	var v := _hex_view()
	var found := 0
	for a in v.grid.cells():
		var pts := _scan(v, a, func(h: Vector2i) -> bool: return not v.grid.contains(h))
		for pt in pts:
			found += 1
			assert_bool(v.grid.contains(v.grid.cell_at(_u(pt)))).is_false()
			assert_object(v.cell_at_ground(_u(pt))).override_failure_message("%s at %s" % [a, pt]).is_equal(a)
	assert_int(found).override_failure_message("no out-of-bounds-hex point inside a polygon").is_greater(0)


func test_points_off_the_board_are_off_board() -> void:
	var v := _hex_view()
	for off in [Vector2(-500, -500), Vector2(5000, 5000), Vector2(-500, 5000), Vector2(5000, -500)]:
		assert_object(v.cell_at_ground(_u(off))).override_failure_message("%s" % off).is_equal(BoardView.OFF_BOARD)
		assert_object(v.cell_at_screen(v.cell_to_screen(_u(off)))).is_equal(BoardView.OFF_BOARD)


func test_a_cell_centre_picks_that_cell_on_hex() -> void:
	var v := _hex_view()
	for c in v.grid.cells():
		assert_object(v.cell_at_ground(v.grid.centre(c))).override_failure_message("%s" % c).is_equal(c)
		assert_object(v.cell_at_screen(v.cell_to_screen(v.grid.centre(c)))) \
			.override_failure_message("screen %s" % c).is_equal(c)


func test_square_without_a_look_picks_exactly_grid_cell_at() -> void:
	var v := BoardView.new()
	v.grid = SquareGrid.new(7, 5)
	assert_object(v.look).is_null()
	var n := 0
	var y := -60.0
	while y < 260.0:
		var x := -60.0
		while x < 360.0:
			var s := Vector2(x, y)
			var c := v.grid.cell_at(v.unproject(s))
			var want := c if v.grid.contains(c) else BoardView.OFF_BOARD
			assert_object(v.cell_at_screen(s)).override_failure_message("%s" % s).is_equal(want)
			n += 1
			x += 7.0
		y += 7.0
	assert_int(n).is_greater(100)
