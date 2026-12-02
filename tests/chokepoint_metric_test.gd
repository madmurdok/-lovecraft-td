class_name ChokepointMetricTest
extends GdUnitTestSuite
## LT-130 §8 (docs/design/LT-130-p1-generator.md §4, §8, §9 Q2, §10; LT-18 §8): the chokepoint
## metric on hand-made fixtures (GenMap.from_rows). Expected numbers are worked out from the
## geometry in the comments, not read from the code.
##
## Hex lane fixture (`_lane`): 3 text rows, the route along row 1 from S (x = 27) to L (x = 0),
## islands only in rows 0 and 2. Row 1 text (x, 1) is axial (x, 1); rows 0 and 2 text (x, y)
## sit half a cell left of it, one row pitch away, so 4 d^2 = (2 (xi - xc) - 1)^2 + 3 and
## "within R = 3" means xi - xc in [-2, 3]: a route cell xc sees islands xi in [xc - 2, xc + 3],
## an island xi sees route cells xc in [xi - 3, xi + 2] (exposure 6 away from the ends).
##
## Controls (code revert -> failing test), described for the verify slice:
##  T4: chokepoints() counts a cell without the K test (every CHANNEL route cell)
##      -> test_c1_removing_one_cluster_fails_c1_only fails (26 chokepoint cells, not 5).
##  T5: c2_max_blind returns 0 -> test_c2_nine_blind_cells_fail_eight_pass fails.
##  T6: c3_convergence skips the same-cell check
##      -> test_c3_different_last_chokepoints_fail fails.
##  T7: c5_detours builds the field without blocking the chokepoint (RouteField.build(m))
##      -> test_c5_detour_two_and_six fails (deltas 0, 0).
##  S20 integer disc: disc() back to LightRules.in_cast_radius(grid.centre(b), r,
##      grid.centre(cell)) -> test_hex_disc_r3_is_37_on_every_interior_cell fails
##      (rows with 33 / 35).
##  LT-201 C1: c9_rift_sites back to `steps(c, q) <= 2` -> test_two_front_c9_counts_spaced_west_
##      band_cells (gap 2 gives 2) and test_c9_fork_branches_count_separately_when_spaced fail.
##  LT-201 C2: `<= p.rift_gap` instead of `< p.rift_gap` -> the same two fail (off by one).
##  LT-201 C3: evaluate runs C9 outside `if m.two_front` -> test_one_front_ignores_rift_gap and
##      test_one_front_metric_has_no_side_rules fail.
##  LT-201 C4: C9 detail without the gap -> test_two_front_c9_counts_spaced_west_band_cells fails.

const LANE_W := 28


func _at(m: GenMap, x: int, y: int) -> Vector2i:
	return m.grid.cell_of_text(x, y)


## The hex lane: islands in rows 0 and 2 at the text x listed, rock elsewhere.
func _lane(islands: Array) -> GenMap:
	var side := ""
	for x in LANE_W:
		side += "." if islands.has(x) else "^"
	return GenMap.from_rows("hex", [side, "L" + "#".repeat(LANE_W - 2) + "S", side])


func _range(from: int, to: int) -> Array:
	return range(from, to + 1)


func _ints(a: Array) -> Array[int]:
	var out: Array[int] = []
	out.assign(a)
	return out


## Default thresholds except C2 (the C1 fixture has long blind stretches by design).
func _c1_params() -> MapGenParams:
	var p := MapGenParams.p1_small()
	p.c2_g = 1000
	return p


# --- R disc (S20: integer range test) ---------------------------------------------------------

## Hex cells within 3 steps: 1 + 6 + 12 + 18 = 37; the ring-3 corners lie exactly 3 apart and
## no ring-4 cell is within sqrt(12) > 3, so the R = 3 disc is the 3-step ball on every row.
func test_hex_disc_r3_is_37_on_every_interior_cell() -> void:
	var m := GenMap.blank("hex", 32, 18)
	var bad: Array[String] = []
	var checked := 0
	for c in m.grid.cells():
		var t := m.grid.text_of(c)
		if t.x < 3 or t.x > 28 or t.y < 3 or t.y > 14:
			continue
		checked += 1
		var n := ChokepointMetric.disc(m, c, 3.0).size()
		if n != 37:
			bad.append("(%d,%d)=%d" % [t.x, t.y, n])
	assert_int(checked).is_equal(26 * 12)
	assert_array(bad).override_failure_message("R=3 disc not 37 at " + ", ".join(bad)).is_empty()


func test_hex_disc_matches_the_step_ball() -> void:
	var m := GenMap.blank("hex", 32, 18)
	for t: Vector2i in [Vector2i(10, 6), Vector2i(10, 7), Vector2i(15, 9)]:
		var c := _at(m, t.x, t.y)
		for r: int in [2, 3]:
			var ball := 0
			for b in m.grid.cells():
				if m.grid.steps(b, c) <= r:
					ball += 1
			assert_int(ChokepointMetric.disc(m, c, float(r)).size()).is_equal(ball)
		assert_int(ChokepointMetric.disc(m, c, 2.0).size()).is_equal(19)


## Square: dx^2 + dy^2 <= 9 -> 7 + 2 * 5 + 2 * 5 + 2 * 1 = 29; <= 6.25 -> 5 + 2 * 5 + 2 * 3 = 21.
func test_square_disc_counts() -> void:
	var m := GenMap.blank("square", 24, 16)
	var c := Vector2i(10, 8)
	assert_int(ChokepointMetric.disc(m, c, 3.0).size()).is_equal(29)
	assert_int(ChokepointMetric.disc(m, c, 2.5).size()).is_equal(21)


func test_disc_counts_only_islands() -> void:
	var m := _lane([5, 6])
	# route cell x = 4 sees islands x in [2, 7] of rows 0 and 2: 5 and 6, twice
	assert_int(ChokepointMetric.disc(m, _at(m, 4, 1), 3.0).size()).is_equal(4)


# --- T4 / C1 -----------------------------------------------------------------------------------

## Two clusters of 2 islands per side row (x 5-6 and 18-19). A route cell xc has >= K = 3 islands
## of exposure >= E = 4 in its disc iff it sees both cells of a cluster: xc in [a - 2, a + 2], so
## chokepoints are x 3..7 and 16..20. Route positions are 27 - x: 7..11 and 20..24; greedy
## spacing S = 6 from the entry takes 7 and 20 -> 2 cells. LT-141 §2.1: the lane is one segment
## (L ... S), so it is one chokepoint segment, representative x = 20 (nearest the entry): C1
## fails (1 < M = 2), and C5 fails too (the one barricade cuts; a cut does not count, Q2); C3 is
## n/a; length 27 fits C4; C6 needs cost >= 9 (S is at 27); no island is near L or in a HUD row.
func test_c1_two_spaced_clusters_pass() -> void:
	var m := _lane([5, 6, 18, 19])
	var p := _c1_params()
	var rep := ChokepointMetric.evaluate(m, p)
	var r: Array[Vector2i] = rep.routes[0]
	var discs := ChokepointMetric.disc_table(m, rep.routes, 3.0)
	var pos := ChokepointMetric.chokepoints(m, r, discs, ChokepointMetric.exposures(m, r, discs), p)
	var want: Array[Vector2i] = []
	for x in [20, 19, 18, 17, 16, 7, 6, 5, 4, 3]:
		want.append(_at(m, x, 1))
	var cells: Array[Vector2i] = []
	for i in pos:
		cells.append(r[i])
	assert_array(cells).is_equal(want)
	assert_int(ChokepointMetric.c1_spaced(pos, p.c1_s)).is_equal(2)
	assert_int(rep.choke_cells[0]).is_equal(10)
	assert_array(rep.chokepoints[0]).is_equal([_at(m, 20, 1)])
	assert_int(rep.spaced[0]).is_equal(1)
	assert_array(rep.reasons).is_equal(PackedStringArray(["C1", "C5"]))
	assert_int(ChokepointMetric.exposure(m.grid, _at(m, 5, 0), rep.routes[0], 3.0)).is_equal(6)


func test_c1_removing_one_cluster_fails_c1_only() -> void:
	var m := _lane([5, 6])
	var rep := ChokepointMetric.evaluate(m, _c1_params())
	assert_int(rep.choke_cells[0]).is_equal(5)
	assert_int(rep.chokepoints[0].size()).is_equal(1)
	assert_int(rep.spaced[0]).is_equal(1)
	assert_array(rep.reasons).is_equal(PackedStringArray(["C1", "C5"]))
	assert_bool(rep.passed).is_false()


func test_c1_spaced_is_greedy_from_the_entry() -> void:
	assert_int(ChokepointMetric.c1_spaced(PackedInt64Array([1, 2, 7, 8, 13]), 6)).is_equal(3)
	assert_int(ChokepointMetric.c1_spaced(PackedInt64Array([1, 6]), 6)).is_equal(1)
	assert_int(ChokepointMetric.c1_spaced(PackedInt64Array(), 6)).is_equal(0)


func test_entry_and_lighthouse_are_never_chokepoints() -> void:
	var p := _c1_params()
	p.choke_k = 0
	p.choke_e = 0
	var rep := ChokepointMetric.evaluate(_lane([]), p)
	assert_int(rep.choke_cells[0]).is_equal(LANE_W - 2)
	# one segment: its representative is the cell after the entry, never S or L
	assert_array(rep.chokepoints[0]).is_equal([rep.routes[0][1]])


# --- LT-141 segment grouping ---------------------------------------------------------------------

## _bypass(2): the route runs S (11,2) .. L (0,2) along row 2, index = 11 - x. The junctions
## (7,2) = index 4 and (3,2) = index 8 are node cells; the segments are x 8..10 (indexes 1..3),
## x 4..6 (5..7) and x 1..2 (9..10). One representative per segment: its first position (nearest
## the entry); a position on a node cell stands for nothing.
func test_choke_segments_group_positions_by_segment() -> void:
	var m := _bypass(2)
	var graph := SegmentGraph.build(m)
	var r := RouteField.build(m).route(m.entries[0])
	var all := PackedInt64Array([1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	assert_array(ChokepointMetric.choke_segments(graph, r, all)) \
		.is_equal(PackedInt64Array([1, 5, 9]))
	assert_array(ChokepointMetric.choke_segments(graph, r, PackedInt64Array([2, 3, 6, 10]))) \
		.is_equal(PackedInt64Array([2, 6, 10]))
	assert_array(ChokepointMetric.choke_segments(graph, r, PackedInt64Array([4, 8]))).is_empty()
	assert_array(ChokepointMetric.route_segments(graph, r)).is_equal(PackedInt64Array([
		graph.seg_of(_at(m, 10, 2)), graph.seg_of(_at(m, 5, 2)), graph.seg_of(_at(m, 1, 2))]))


## The report names the route's segments by id (lowest grid.index, width 12: (8,2) = 32, (4,2) = 28,
## (1,2) = 25), in route order; the cut share counts the bridges among the segments outside the
## entry stub (x 8..10) and the last one (no trunk on a fixture): x 4..6 only, which has the
## bypass beside it, so 0 %.
func test_report_lists_segment_ids_and_cut_share() -> void:
	var p := MapGenParams.p1_small()
	p.choke_k = 0
	p.choke_e = 0
	var rep := ChokepointMetric.evaluate(_bypass(2), p)
	assert_array(rep.segments[0]).is_equal([32, 28, 25])
	assert_array(rep.cut_share_pct).is_equal([0])
	# a plain lane has one segment: nothing outside the entry stub, so -1
	var lane := ChokepointMetric.evaluate(_lane([]), _c1_params())
	assert_array(lane.cut_share_pct).is_equal([-1])


# --- T5 / C2 -----------------------------------------------------------------------------------

## Islands at x <= A and x >= B: route cell xc is blind iff [xc - 2, xc + 3] misses both, i.e.
## xc in [A + 3, B - 4]: B - A - 6 cells. A = 4: B = 19 -> 9 blind, B = 18 -> 8 (G = 8).
func test_c2_nine_blind_cells_fail_eight_pass() -> void:
	var p := MapGenParams.p1_small()
	var nine := ChokepointMetric.evaluate(_lane(_range(0, 4) + _range(19, LANE_W - 1)), p)
	assert_int(nine.max_blind[0]).is_equal(9)
	assert_bool(nine.reasons.has("C2")).is_true()
	var eight := ChokepointMetric.evaluate(_lane(_range(0, 4) + _range(18, LANE_W - 1)), p)
	assert_int(eight.max_blind[0]).is_equal(8)
	assert_bool(eight.reasons.has("C2")).is_false()


# --- T6 / C3 -----------------------------------------------------------------------------------

## Square Y: entries at (9,0) and (9,6), branches down / up x = 4 to the trunk (0..4, 3), L at
## (0,3). Each route has 13 cells: index 3 = (6,0) or (6,6) (cost 9), 9 = (3,3) (cost 3),
## 11 = (1,3) (cost 1). Common cells: the trunk, 5 -> share 5 * 100 / 13 = 38 %.
func _y() -> GenMap:
	return GenMap.from_rows("square", [
		"^^^^#####S",
		"^^^^#^^^^^",
		"^^^^#^^^^^",
		"L####^^^^^",
		"^^^^#^^^^^",
		"^^^^#^^^^^",
		"^^^^#####S",
	])


func _c3(m: GenMap, chokes: Array, floor_cells: int, share_pct := 50) -> Dictionary:
	var p := MapGenParams.p1_small()
	p.floor_cells = floor_cells
	p.c3_share_pct = share_pct
	var f := RouteField.build(m)
	var routes := []
	for e in m.entries:
		routes.append(f.route(e))
	return ChokepointMetric.c3_convergence(m, routes, chokes, f, p)


func test_c3_shared_last_chokepoint_passes() -> void:
	var m := _y()
	var out := _c3(m, [PackedInt64Array([3, 9]), PackedInt64Array([3, 9])], 2)
	assert_bool(out["ok"]).is_true()
	assert_that(out["last_shared"]).is_equal(Vector2i(3, 3))
	assert_int(out["share_pct"]).is_equal(38)


func test_c3_different_last_chokepoints_fail() -> void:
	var m := _y()
	var out := _c3(m, [PackedInt64Array([3]), PackedInt64Array([3])], 2)
	assert_bool(out["ok"]).is_false()
	assert_that(out["last_shared"]).is_equal(GenMap.NO_CELL)


## LT-141 §2.1: C3 compares the SEGMENT of each route's last chokepoint, not the cell. The routes
## name different cells (3,3) and (2,3) of the one trunk segment: same segment, C3 holds, and
## last_shared is route 0's cell.
func test_c3_compares_segments_not_cells() -> void:
	var m := _y()
	var out := _c3(m, [PackedInt64Array([9]), PackedInt64Array([10])], 2)
	assert_bool(out["ok"]).is_true()
	assert_that(out["last_shared"]).is_equal(Vector2i(3, 3))


## A chokepoint position on a node cell never names a segment: the junction (4,3) is route
## index 8, so a route whose only chokepoint is there has no last segment and C3 fails.
func test_c3_ignores_chokepoints_on_node_cells() -> void:
	var m := _y()
	var out := _c3(m, [PackedInt64Array([8]), PackedInt64Array([8])], 2)
	assert_bool(out["ok"]).is_false()
	assert_that(out["last_shared"]).is_equal(GenMap.NO_CELL)


## A shared chokepoint inside the floor (cost 1 < floor 2) does not count: the last ones before
## the floor are the branch cells, which differ.
func test_c3_chokepoint_inside_the_floor_does_not_count() -> void:
	var m := _y()
	var out := _c3(m, [PackedInt64Array([3, 11]), PackedInt64Array([3, 11])], 2)
	assert_bool(out["ok"]).is_false()


func test_c3_share_over_the_limit_fails() -> void:
	var m := _y()
	var out := _c3(m, [PackedInt64Array([3, 9]), PackedInt64Array([3, 9])], 2, 30)
	assert_bool(out["ok"]).is_false()
	assert_int(out["share_pct"]).is_equal(38)


func test_c3_one_entry_is_not_applicable() -> void:
	var rep := ChokepointMetric.evaluate(_lane([5, 6, 18, 19]), _c1_params())
	assert_int(rep.shared_share_pct).is_equal(-1)
	assert_bool(rep.reasons.has("C3")).is_false()


# --- C4 ----------------------------------------------------------------------------------------

func test_c4_lengths_and_ratio() -> void:
	var p := MapGenParams.p1_small()  # hex 20..52, longest * 100 <= shortest * 200
	assert_bool(ChokepointMetric.c4_lengths(_ints([20, 40]), p)).is_true()
	assert_bool(ChokepointMetric.c4_lengths(_ints([20, 41]), p)).is_false()
	assert_bool(ChokepointMetric.c4_lengths(_ints([19]), p)).is_false()
	assert_bool(ChokepointMetric.c4_lengths(_ints([53]), p)).is_false()
	assert_bool(ChokepointMetric.c4_lengths(_ints([52]), p)).is_true()


# --- T7 / C5 -----------------------------------------------------------------------------------

## Square lane L (0,1) .. S (11,1) with a bypass over x 3..7, `up` rows above it: blocking (5,1)
## (route index 6) forces up, 4 across, down: +2 * up cells. (1,1) and (9,1) have no way around.
func _bypass(up: int) -> GenMap:
	var rows := ["^^^#####^^^^"]
	for i in up - 1:
		rows.append("^^^#^^^#^^^^")
	rows.append("L##########S")
	rows.append("^^^^^^^^^^^^")
	return GenMap.from_rows("square", rows)


func _detours(m: GenMap, positions: Array, stop_at_d := -1) -> Array[int]:
	var f := RouteField.build(m)
	var r := f.route(m.entries[0])
	return ChokepointMetric.c5_detours(m, f, r, PackedInt64Array(positions), {}, stop_at_d)


func test_c5_detour_two_and_six() -> void:
	assert_array(_detours(_bypass(1), [6])).is_equal([2])
	assert_array(_detours(_bypass(3), [6])).is_equal([6])


func test_c5_cut_cells_report_cut() -> void:
	var cut := ChokepointMetric.CUT
	assert_array(_detours(_bypass(1), [2, 6, 10])).is_equal([cut, 2, cut])


## stop_at_d walks from the L end and stops at the first finite detour >= D (LT-141 Q2: a cut
## does not stop it); the rest are SKIPPED.
func test_c5_early_exit_from_the_lighthouse_end() -> void:
	var sk := ChokepointMetric.SKIPPED
	var cut := ChokepointMetric.CUT
	assert_array(_detours(_bypass(1), [2, 6, 10], 4)).is_equal([cut, 2, cut])
	assert_array(_detours(_bypass(3), [2, 6], 4)).is_equal([sk, 6])


## Owner LT-141 Q2: a route passes with at least one chokepoint segment whose detour is finite
## and >= D; a cut does not count.
func test_c5_passes_needs_one_cut_or_long_detour() -> void:
	var cut := ChokepointMetric.CUT
	assert_bool(ChokepointMetric.c5_passes(_ints([2]), 4)).is_false()
	assert_bool(ChokepointMetric.c5_passes(_ints([6]), 4)).is_true()
	assert_bool(ChokepointMetric.c5_passes(_ints([4]), 4)).is_true()
	assert_bool(ChokepointMetric.c5_passes(_ints([cut]), 4)).is_false()
	assert_bool(ChokepointMetric.c5_passes(_ints([2, 2, 6]), 4)).is_true()
	assert_bool(ChokepointMetric.c5_passes(_ints([]), 4)).is_false()


## The thin bypass lane _bypass(2) (LT-141: chokepoints are segments; the old three-row fixture
## had no chain cells): with every CHANNEL route cell a chokepoint (K = E = 0) the route has three
## chokepoint segments, x 8..10, 4..6 and 1..2 of row 2 (nodes (3,2) and (7,2) are junctions).
## Their barricades cut, detour +4 (up 2, across, down 2) and cut, so the map fails C5 at D = 5
## (cuts do not count) and passes at D = 4; at D = 5 every segment was measured.
func test_c5_evaluate_two_cell_detours_everywhere() -> void:
	var m := _bypass(2)
	var p := MapGenParams.p1_small()
	p.choke_k = 0
	p.choke_e = 0
	p.c5_d = 5
	var rep := ChokepointMetric.evaluate(m, p)
	assert_array(rep.chokepoints[0]).is_equal([Vector2i(10, 2), Vector2i(6, 2), Vector2i(2, 2)])
	var cut := ChokepointMetric.CUT
	assert_array(rep.detour_deltas[0]).is_equal([cut, 4, cut])
	assert_int(rep.c5_builds).is_equal(3)
	assert_bool(rep.reasons.has("C5")).is_true()
	p.c5_d = 4
	assert_bool(ChokepointMetric.evaluate(m, p).reasons.has("C5")).is_false()


## LT-141 Q2(a): _bypass(3) with every cell a chokepoint has three segments, barricade deltas
## [cut, +6, cut]. At D = 7 the only finite detour (6) is short and the cuts do not count: C5
## fails. At D = 6 the finite detour qualifies: C5 holds. Three segments, so three fields.
func test_c5_cuts_do_not_count_toward_the_detour() -> void:
	var m := _bypass(3)
	var p := MapGenParams.p1_small()
	p.choke_k = 0
	p.choke_e = 0
	p.c5_d = 7
	var rep := ChokepointMetric.evaluate(m, p)
	var cut := ChokepointMetric.CUT
	assert_array(rep.detour_deltas[0]).is_equal([cut, 6, cut])
	assert_int(rep.c5_builds).is_equal(3)
	assert_bool(rep.reasons.has("C5")).is_true()
	p.c5_d = 6
	assert_bool(ChokepointMetric.evaluate(m, p).reasons.has("C5")).is_false()


# --- C6 ----------------------------------------------------------------------------------------

## floor_cells 6 + c6_extra 3: the route needs a cell at cost >= 9 cells (the entry is the
## farthest cell of a one-lane route).
func test_c6_floor_room() -> void:
	var p := MapGenParams.p1_small()
	for steps: int in [9, 8]:
		var m := GenMap.from_rows("hex", ["L" + "#".repeat(steps - 1) + "S"])
		var f := RouteField.build(m)
		assert_bool(ChokepointMetric.c6_floor_room(f.route(m.entries[0]), f, p)) \
			.override_failure_message("steps %d" % steps).is_equal(steps >= 9)


# --- C7 ----------------------------------------------------------------------------------------

## L at text (0,1) = axial (0,1). Islands: text (3,0) (3 steps from L, top row), text (0,2) =
## axial (-1,2) (its SW neighbour, 1 step) and text (3,2) (3 steps, bottom row).
func test_c7_hidden_cells() -> void:
	var m := GenMap.from_rows("hex", ["^^^.^", "L###S", ".^^.^"])
	var p := MapGenParams.p1_small()  # hud rows 0, L cover 1
	assert_array(ChokepointMetric.c7_clickable(m, p)).is_equal([_at(m, 0, 2)])
	assert_bool(ChokepointMetric.evaluate(m, p).reasons.has("C7")).is_true()
	p.c7_hud_rows = 1
	assert_array(ChokepointMetric.c7_clickable(m, p)).is_equal([_at(m, 3, 0), _at(m, 0, 2)])
	p.c7_hud_rows = 0
	p.c7_l_cover = 0
	assert_array(ChokepointMetric.c7_clickable(m, p)).is_empty()


# --- report ------------------------------------------------------------------------------------

func test_unreached_entry_is_s1_and_skips_the_rules() -> void:
	var rep := ChokepointMetric.evaluate(GenMap.from_rows("hex", ["L#^#S"]),
		MapGenParams.p1_small())
	assert_array(rep.reasons).is_equal(PackedStringArray(["S1"]))
	assert_bool(rep.passed).is_false()
	assert_array(rep.lengths).is_empty()


# --- LT-141 §8.2 (S24): C3 without a cap, C4 per grid kind ------------------------------------------

## Square Y with a long trunk: L (0,3), trunk y = 3 to the junction (9,3), branches up to S (9,0)
## and down to S (9,6). Each route has 13 cells; the 10 trunk cells are common: share 76 %.
func _y_long() -> GenMap:
	return GenMap.from_rows("square", [
		"^^^^^^^^^S",
		"^^^^^^^^^#",
		"^^^^^^^^^#",
		"L#########",
		"^^^^^^^^^#",
		"^^^^^^^^^#",
		"^^^^^^^^^S",
	])


func test_c3_has_no_share_cap_by_default() -> void:
	var m := _y_long()
	var default_cap := MapGenParams.new().c3_share_pct
	assert_int(default_cap).is_equal(100)
	# both routes name (4,3) on the trunk: route index 8
	var out := _c3(m, [PackedInt64Array([8]), PackedInt64Array([8])], 2, default_cap)
	assert_int(out["share_pct"]).is_equal(76)
	assert_bool(out["ok"]).is_true()
	assert_that(out["last_shared"]).is_equal(Vector2i(4, 3))
	# the cap still works when a test sets one
	assert_bool(_c3(m, [PackedInt64Array([8]), PackedInt64Array([8])], 2, 50)["ok"]).is_false()


## No cap does not drop the guarantee: routes whose last chokepoints sit on different segments
## (one on each branch) still fail C3 at the default share.
func test_c3_shared_last_chokepoint_is_still_required_without_a_cap() -> void:
	var m := _y_long()
	var out := _c3(m, [PackedInt64Array([1]), PackedInt64Array([1])], 2,
		MapGenParams.new().c3_share_pct)
	assert_bool(out["ok"]).is_false()
	assert_that(out["last_shared"]).is_equal(GenMap.NO_CELL)


func test_c4_square_uses_c4_lmax_square() -> void:
	var p := MapGenParams.p1_small()
	p.grid_kind = "square"  # 20..60, ratio 200
	assert_bool(ChokepointMetric.c4_lengths(_ints([60]), p)).is_true()
	assert_bool(ChokepointMetric.c4_lengths(_ints([61]), p)).is_false()
	assert_bool(ChokepointMetric.c4_lengths(_ints([30, 60]), p)).is_true()
	assert_bool(ChokepointMetric.c4_lengths(_ints([30, 61]), p)).is_false()
	p.grid_kind = "hex"  # the same 60 / 61 are over the hex bound
	assert_bool(ChokepointMetric.c4_lengths(_ints([53]), p)).is_false()
	p.grid_kind = "square"
	assert_bool(ChokepointMetric.c4_lengths(_ints([53]), p)).is_true()


# --- LT-168 §4.2: the metric on a two-front map (LT-187) ---------------------------------------
#
# Two-lane square fixture (`_two_lanes`): 3 text rows, rock rows 0 and 2, the spine column
# LX2 = width / 2 with L at (LX2, 1). Row 1 holds a straight west lane from a land entry at
# x = LX2 - west_len to L and a straight east lane from a sea entry at x = LX2 + east_len, sea
# east of it. No island anywhere, so no chokepoints (C1 / C2 / C5 fail by design; the tests
# look at C3 / C4 / C8 / C9 only). A lane of n steps has route length n; its cell at x has
# route-field cost |x - LX2| cells. The two routes share only L.

const LX2 := 51  ## the spine of the 103-wide fixture


func _two_lanes(west_len: int, east_len: int, two_front := true) -> GenMap:
	var w := 2 * LX2 + 1
	var row := ""
	for x in w:
		if x == LX2:
			row += "L"
		elif (west_len > 0 and x == LX2 - west_len) or (east_len > 0 and x == LX2 + east_len):
			row += "S"
		elif (west_len > 0 and x > LX2 - west_len and x < LX2) \
				or (east_len > 0 and x > LX2 and x < LX2 + east_len):
			row += "#"
		elif east_len > 0 and x > LX2 + east_len:
			row += "~"
		else:
			row += "^"
	var rock := "^".repeat(w)
	var m := GenMap.from_rows("square", [rock, row, rock])
	m.two_front = two_front
	return m


func _square_params() -> MapGenParams:
	var p := MapGenParams.p1_small()
	p.grid_kind = "square"  # C4 lengths in 20..60, ratio 200
	return p


func _details_with(rep: ChokepointMetric.MetricReport, prefix: String) -> PackedStringArray:
	var out := PackedStringArray()
	for d in rep.details:
		if d.begins_with(prefix):
			out.append(d)
	return out


func _sorted(a: PackedStringArray) -> PackedStringArray:
	var out := a.duplicate()
	out.sort()
	return out


## §4.2: C3 and C4 per side. West 25, east 51: each side alone is fine (one route: C3 n/a,
## C4 in bounds), so no C3 and no C4, although over both sides C3 has no common last segment
## and C4's ratio 51 / 25 is over 200 %. The scalar C3 fields stay n/a on a two-front map.
## C8: max(ceil(25 * 100 / 51), ceil(51 * 100 / 25)) = 204 > 200, so C8 fails.
func test_two_front_c3_c4_per_side_and_c8_fails_over_200() -> void:
	var m := _two_lanes(25, 51)
	var rep := ChokepointMetric.evaluate(m, _square_params())
	assert_array(rep.sides).is_equal([-1, 1])
	assert_array(rep.lengths).is_equal([25, 51])
	assert_bool(rep.reasons.has("C3")).override_failure_message(str(rep.details)).is_false()
	assert_bool(rep.reasons.has("C4")).override_failure_message(str(rep.details)).is_false()
	assert_array(rep.side_shared_share_pct).is_equal([-1, -1])
	assert_array(rep.side_last_shared).is_equal([GenMap.NO_CELL, GenMap.NO_CELL])
	assert_int(rep.shared_share_pct).is_equal(-1)
	assert_that(rep.last_shared).is_equal(GenMap.NO_CELL)
	assert_int(rep.c8_ratio_pct).is_equal(204)
	assert_bool(rep.reasons.has("C8")).is_true()
	assert_array(rep.reasons).is_equal(_sorted(rep.reasons))


## C8 at the bound: 25 and 50 -> exactly 200 %, passes.
func test_two_front_c8_at_the_ratio_bound_passes() -> void:
	var rep := ChokepointMetric.evaluate(_two_lanes(25, 50), _square_params())
	assert_int(rep.c8_ratio_pct).is_equal(200)
	assert_bool(rep.reasons.has("C8")).is_false()


## C4 per side: an east route of 15 (< c4_lmin 20) fails C4 for the east side only, named in
## the detail; the west (25) passes. C8 = max(ceil(2500 / 15), ceil(1500 / 25)) = 167: passes.
func test_two_front_c4_fails_for_the_short_side_only() -> void:
	var rep := ChokepointMetric.evaluate(_two_lanes(25, 15), _square_params())
	var c4 := _details_with(rep, "C4:")
	assert_int(c4.size()).override_failure_message(str(rep.details)).is_equal(1)
	assert_str(c4[0]).starts_with("C4: east lengths [15]")
	assert_int(rep.c8_ratio_pct).is_equal(167)
	assert_bool(rep.reasons.has("C8")).is_false()


## A side with no route fails C4 (named); C8 is n/a (-1) and does not fail.
func test_two_front_side_without_a_route_fails_c4_not_c8() -> void:
	var rep := ChokepointMetric.evaluate(_two_lanes(25, 0), _square_params())
	assert_array(rep.sides).is_equal([-1])
	var c4 := _details_with(rep, "C4:")
	assert_int(c4.size()).override_failure_message(str(rep.details)).is_equal(1)
	assert_str(c4[0]).starts_with("C4: east lengths []")
	assert_int(rep.c8_ratio_pct).is_equal(-1)
	assert_bool(rep.reasons.has("C8")).is_false()


## C9 band cells of the west lane (LT-168 §4.2): its CHANNEL cells (not L at cost 0, not the
## entry at cost west_len) at cost in [floor_cells, floor_cells + rift_spread] cells. Cell x of a
## lane has cost LX2 - x cells, so these are consecutive cells of one row, 1 step apart.
func _lane_band(west_len: int, p: MapGenParams) -> int:
	var n := 0
	for cost in range(p.floor_cells, p.floor_cells + p.rift_spread + 1):
		if cost > 0 and cost < west_len:
			n += 1
	return n


## Greedy sites on a row of n consecutive cells, each pick dropping the next gap - 1 cells:
## picks 0, gap, 2 gap, ..., so ceil(n / gap) (from either end).
@warning_ignore("integer_division")
func _row_sites(n: int, gap: int) -> int:
	return (n + gap - 1) / gap


## LT-201 §2 A: C9 on the west lane (floor 6, spread 4): band x = LX2 - 10 .. LX2 - 6, 5 cells.
## rift_gap 3 (the pre-LT-201 `steps <= 2` drop) picks - 10, - 7: 2 sites < 3, C9 fails and
## its detail names the band and the gap; the default gap 2 picks - 10, - 8, - 6: 3, passes.
## The east lane's band cells do not count (land side only: they would add 3 more). Spread 6
## at gap 3: 7 cells, picks - 12, - 9, - 6: 3 sites, passes.
func test_two_front_c9_counts_spaced_west_band_cells() -> void:
	var p := _square_params()
	assert_int(p.rift_gap).is_equal(2)  # the LT-201 default
	var n := _lane_band(25, p)
	assert_int(n).is_equal(5)
	p.rift_gap = 3
	var rep := ChokepointMetric.evaluate(_two_lanes(25, 25), p)
	assert_int(_row_sites(n, 3)).is_equal(2)
	assert_int(rep.rift_sites).is_equal(_row_sites(n, 3))
	assert_bool(rep.reasons.has("C9")).is_true()
	assert_str(_details_with(rep, "C9:")[0]) \
		.is_equal("C9: land side holds 2 rift sites at [6, 10] cells, spaced >= 3 (need 3)")
	p.rift_gap = 2
	rep = ChokepointMetric.evaluate(_two_lanes(25, 25), p)
	assert_int(_row_sites(n, 2)).is_equal(3)
	assert_int(rep.rift_sites).is_equal(_row_sites(n, 2))
	assert_bool(rep.reasons.has("C9")).override_failure_message(str(rep.details)).is_false()
	# Every gap on the same lane: gap 1 takes every band cell, gap >= 5 one site.
	var m := _two_lanes(25, 25)
	var f := RouteField.build(m)
	for gap in range(1, 7):
		p.rift_gap = gap
		assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).override_failure_message("gap %d" % gap) \
			.is_equal(_row_sites(n, gap))
	p.rift_gap = 3
	p.rift_spread = 6
	assert_int(_lane_band(25, p)).is_equal(7)
	rep = ChokepointMetric.evaluate(_two_lanes(25, 25), p)
	assert_int(rep.rift_sites).is_equal(_row_sites(7, 3))
	assert_bool(rep.reasons.has("C9")).is_false()


## A fork on the west side (square, spine x = 10): the trunk from S (0, 3) splits at column 3
## into branches along rows 1 and 5 that rejoin at column 8, then row 3 runs to L (10, 3).
## Branch cell (x, 1) or (x, 5) has cost (8 - x) + 2 + 2 cells (along the branch, down column 8,
## along row 3); column 8 costs at most 4, column 3 and the trunk west of it at least 9.
const FORK_ROWS: PackedStringArray = [
	"^^^^^^^^^^^^^^^^^^^^^",
	"^^^######^^^^^^^^^^^^",
	"^^^#^^^^#^^^^^^^^^^^^",
	"S###^^^^##L^^^^^^^^^^",
	"^^^#^^^^#^^^^^^^^^^^^",
	"^^^######^^^^^^^^^^^^",
	"^^^^^^^^^^^^^^^^^^^^^",
]
const FORK_GAP := 4  ## steps between the branch rows 1 and 5 at one x


func _fork() -> GenMap:
	var m := GenMap.from_rows("square", Array(FORK_ROWS))
	m.two_front = true
	return m


## LT-201 behaviour 2: the two branches count separately when their band cells are at least
## rift_gap steps apart. Floor 7, spread 0: the band is (5, 1) and (5, 5), FORK_GAP apart: 2
## sites up to gap FORK_GAP, 1 above it. Floor 5, spread 2: x = 5..7 on each branch (3 cells a
## row); the branches are >= FORK_GAP apart, so for gap <= FORK_GAP each row is its own
## ceil(3 / gap).
func test_c9_fork_branches_count_separately_when_spaced() -> void:
	var m := _fork()
	var f := RouteField.build(m)
	assert_int(m.spine_x()).is_equal(10)
	for x in range(3, 9):
		for y: int in [1, 5]:
			assert_int(f.cost_at(_at(m, x, y))).is_equal((8 - x + 4) * SimTime.UNITS_PER_CELL)
	var p := _square_params()
	p.floor_cells = 7
	p.rift_spread = 0
	assert_int(m.grid.steps(_at(m, 5, 1), _at(m, 5, 5))).is_equal(FORK_GAP)
	for gap in range(1, FORK_GAP + 3):
		p.rift_gap = gap
		assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).override_failure_message("gap %d" % gap) \
			.is_equal(2 if gap <= FORK_GAP else 1)
	p.floor_cells = 5
	p.rift_spread = 2
	for gap in range(1, FORK_GAP + 1):
		p.rift_gap = gap
		assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).override_failure_message("gap %d" % gap) \
			.is_equal(2 * _row_sites(3, gap))


## C9 band membership by kind: L (cost 0) and an ENTRY (cost 8) are never sites, whatever the
## band; a CHANNEL cell at the same cost is.
func test_c9_excludes_l_and_entries() -> void:
	var m := _two_lanes(8, 25)
	var f := RouteField.build(m)
	var p := _square_params()
	p.floor_cells = 0
	p.rift_spread = 0
	assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).is_equal(0)  # only L at cost 0
	p.floor_cells = 8
	assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).is_equal(0)  # only the entry at 8
	p.floor_cells = 7
	assert_int(ChokepointMetric.c9_rift_sites(m, f, p)).is_equal(1)  # the CHANNEL cell at 7


## The same lanes on a one-front map get exactly the LT-141 rules: C3 and C4 over all routes
## (both fail: no common last segment, 51 / 25 over 200 %), no C8 / C9, the per-side fields empty
## or -1, every route on side 0.
func test_one_front_metric_has_no_side_rules() -> void:
	var rep := ChokepointMetric.evaluate(_two_lanes(25, 51, false), _square_params())
	assert_array(rep.sides).is_equal([0, 0])
	assert_bool(rep.reasons.has("C3")).is_true()
	assert_bool(rep.reasons.has("C4")).is_true()
	assert_bool(rep.reasons.has("C8")).is_false()
	assert_bool(rep.reasons.has("C9")).is_false()
	assert_array(rep.side_shared_share_pct).is_empty()
	assert_array(rep.side_last_shared).is_empty()
	assert_int(rep.c8_ratio_pct).is_equal(-1)
	assert_int(rep.rift_sites).is_equal(-1)
	assert_int(rep.centre_overlap).is_equal(-1)


## LT-201 §4: rift_gap changes nothing on a one-front map (C9 never runs there). The same lanes
## at every gap: no C9, rift_sites -1, the same reasons as at the default gap.
func test_one_front_ignores_rift_gap() -> void:
	var p := _square_params()
	var base := ChokepointMetric.evaluate(_two_lanes(25, 25, false), p)
	assert_int(base.rift_sites).is_equal(-1)
	for gap: int in [1, 3, 100]:
		p.rift_gap = gap
		var rep := ChokepointMetric.evaluate(_two_lanes(25, 25, false), p)
		assert_bool(rep.reasons.has("C9")).override_failure_message("gap %d" % gap).is_false()
		assert_int(rep.rift_sites).override_failure_message("gap %d" % gap).is_equal(-1)
		assert_array(rep.reasons).is_equal(base.reasons)


func test_side_lengths_and_c8_ratio() -> void:
	var by := ChokepointMetric.side_lengths(_ints([30, 20, 40, 25]), _ints([1, -1, 1, 0]))
	assert_str(str(by)).is_equal("[[20], [30, 40]]")  # SIDES order, route order, side 0 in neither
	# max(ceil(30 * 100 / 25), ceil(40 * 100 / 20)) = max(120, 200)
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([20, 30]), _ints([25, 40]))).is_equal(200)
	# west over east: 2100 / 20 = 105; east over west: ceil(2000 / 21) = 96
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([21]), _ints([20]))).is_equal(105)
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([20]), _ints([41]))).is_equal(205)  # 4100 / 20
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([3]), _ints([2]))).is_equal(150)
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([7]), _ints([3]))).is_equal(234)  # ceil(233.3): rounds up
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([]), _ints([20]))).is_equal(-1)
	assert_int(ChokepointMetric.c8_ratio_pct(_ints([20]), _ints([]))).is_equal(-1)


## Centre overlap (reported only): islands at (3, 0) and (5, 0) of a 9-wide square map, trunks
## along row 1 west (x 0..3) and east (x 5..8). At r = 1 each island sees only its own side's
## trunk; at r = 2.5 each sees both ((3,0)-(5,1): sqrt 5 < 2.5). Fewer than two trunks: -1.
func test_centre_overlap_counts_cells_near_both_trunks() -> void:
	var m := GenMap.from_rows("square", ["^^^.^.^^^", "S###L###S", "^^^^^^^^^"])
	m.two_front = true
	var west: Array[Vector2i] = []
	var east: Array[Vector2i] = []
	for x in range(0, 4):
		west.append(_at(m, x, 1))
	for x in range(5, 9):
		east.append(_at(m, x, 1))
	assert_int(ChokepointMetric.centre_overlap(m, 2.5)).is_equal(-1)
	m.trunks = [west]
	assert_int(ChokepointMetric.centre_overlap(m, 2.5)).is_equal(-1)
	m.trunks = [west, east]
	assert_int(ChokepointMetric.centre_overlap(m, 1.0)).is_equal(0)
	assert_int(ChokepointMetric.centre_overlap(m, 2.5)).is_equal(2)
