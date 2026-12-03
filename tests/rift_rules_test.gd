class_name RiftRulesTest
extends FloodTestBase
## LT-193 (docs/design/LT-192-rifts.md §2-§5, LT-168 §3; owner Q1, Q2): RiftRules, pure
## static. Written from the note: expected cells and counts are hand-computed on the maps
## below, never read back from the code.
##
## STRAIGHT (FloodTestBase, 10 x 3, v2, one front): S (1, 1), channel (2..8, 1), L (9, 1);
##   base cost of (x, 1) = (9 - x) cells.
## POCKET: STRAIGHT plus a dead-end channel cell (5, 0) above the channel. Rows 0 and 1 of
##   a v2 (hex) map have cell x = text x; the pocket's base cost is 5 or 6 cells.
## LONG (31 x 3, v2, two_front, spine x = 15): land S (0, 1), west channel (1..14, 1), L
##   (15, 1), east channel (16..29, 1), sea S (30, 1). Base cost of (x, 1) = |15 - x| cells,
##   so the band window hits the same costs on both sides; only the west half may be in it.
##
## Behaviour (§11) -> tests:
##   3  test_band_is_the_cost_window_on_a_one_front_map,
##      test_band_takes_pockets_and_leaves_out_l_and_the_entries,
##      test_band_on_a_two_front_map_is_west_of_the_spine_only
##   4  test_floor_clamp_starts_the_band_at_the_floor, test_near_above_the_floor_is_kept,
##      test_no_band_cell_is_below_the_floor
##   5  test_gap_is_pinned_to_the_generator_rift_gap, test_spaced_keeps_greedily_in_order
##   11 test_split_is_largest_remainder_ties_to_the_lower_site
##   12 test_halve_rounds_up_when_lit_and_keeps_unlit

const LONG := [
	"...............^~~~~~~~~~~~~~~~",
	"S##############L##############S",
	"...............^~~~~~~~~~~~~~~~",
]
const POCKET := [
	".....#....",
	"~S#######L",
	"..........",
]


func _long_map() -> MapDef:
	var r := ConfigReader.new("map.json")
	var root := {"version": 2, "two_front": true, "width": String(LONG[0]).length(),
		"height": LONG.size(), "rows": LONG}
	var m := MapDef.parse(r, root)
	assert_array(r.errors).override_failure_message("map rejected: %s" % str(r.errors)) \
		.is_empty()
	return m


func _band(map: MapDef, floor_cells: int, near: int, spread: int) -> Array[Vector2i]:
	return RiftRules.band(map, base_of(map), floor_cells, near, spread)


# --- 3: band ------------------------------------------------------------------------------------

func test_band_is_the_cost_window_on_a_one_front_map() -> void:
	var m := map_of(STRAIGHT)
	# floor 2, near 0 -> near' 2; cost in [2, 6] cells -> x = 3 .. 7
	assert_array(_band(m, 2, 0, 4)).is_equal(row_cells([3, 4, 5, 6, 7], 1))
	# spread 0: one cost only (inclusive both ends)
	assert_array(_band(m, 2, 3, 0)).is_equal(row_cells([6], 1))


func test_band_takes_pockets_and_leaves_out_l_and_the_entries() -> void:
	var m := map_of(POCKET)
	# a window wide enough for every reached cell: all PATH cells but L (9, 1) and S (1, 1),
	# in grid.cells() order (row 0 first)
	var all := _band(m, 0, 0, 50)
	var want: Array[Vector2i] = [Vector2i(5, 0)]
	want.append_array(row_cells([2, 3, 4, 5, 6, 7, 8], 1))
	assert_array(all).is_equal(want)
	# [2, 7] cells: channel x 2 .. 7 and the pocket (cost 5 or 6)
	want = [Vector2i(5, 0)]
	want.append_array(row_cells([2, 3, 4, 5, 6, 7], 1))
	assert_array(_band(m, 2, 0, 5)).is_equal(want)


func test_band_on_a_two_front_map_is_west_of_the_spine_only() -> void:
	var m := _long_map()
	# cost [2, 10] cells: west x = 5 .. 13; the east cells 17 .. 25 have the same costs
	assert_array(_band(m, 2, 0, 8)).is_equal(row_cells([5, 6, 7, 8, 9, 10, 11, 12, 13], 1))
	# the whole west channel without the land entry (0, 1) and L; nothing east
	assert_array(_band(m, 0, 0, 100)).is_equal(row_cells(range(1, 15), 1))


# --- 4: floor clamp -------------------------------------------------------------------------------

func test_floor_clamp_starts_the_band_at_the_floor() -> void:
	var m := map_of(STRAIGHT)
	# near 0 < floor 2: near' = 2, the same band as near 2 ([2, 6] -> x 3 .. 7), not [0, 4]
	assert_array(_band(m, 2, 0, 4)).is_equal(_band(m, 2, 2, 4))
	assert_array(_band(m, 2, 0, 4)).is_equal(row_cells([3, 4, 5, 6, 7], 1))
	# near 1 < floor 3, spread 0: cost exactly 3 -> x 6 (cost 1 would be x 8)
	assert_array(_band(m, 3, 1, 0)).is_equal(row_cells([6], 1))
	var long := _long_map()
	assert_array(_band(long, 4, 0, 2)).is_equal(row_cells([9, 10, 11], 1))


func test_near_above_the_floor_is_kept() -> void:
	var m := map_of(STRAIGHT)
	# near 4 > floor 2: cost [4, 5] -> x 4, 5
	assert_array(_band(m, 2, 4, 1)).is_equal(row_cells([4, 5], 1))


func test_no_band_cell_is_below_the_floor() -> void:
	var m := _long_map()
	var base := base_of(m)
	for floor_cells in [0, 2, 3, 6]:
		for near in [0, 1, 2, 5]:
			for c in RiftRules.band(m, base, floor_cells, near, 3):
				assert_int(base.cost_at(c)) \
					.override_failure_message("floor %d near %d cell %s" % [floor_cells, near, c]) \
					.is_greater_equal(maxi(floor_cells, near) * U)


# --- 5: spaced ------------------------------------------------------------------------------------

func test_gap_is_pinned_to_the_generator_rift_gap() -> void:
	assert_int(RiftRules.GAP).is_equal(2)
	assert_int(RiftRules.GAP).is_equal(MapGenParams.new().rift_gap)
	assert_str(RiftRules.ROUTE_ID).is_equal("rift")


func test_spaced_keeps_greedily_in_order() -> void:
	var grid := _long_map().grid
	var band := row_cells([5, 6, 7, 8, 9, 10, 11, 12, 13], 1)
	assert_array(RiftRules.spaced(grid, band, 2)).is_equal(row_cells([5, 7, 9, 11, 13], 1))
	assert_array(RiftRules.spaced(grid, band, 3)).is_equal(row_cells([5, 8, 11], 1))
	assert_array(RiftRules.spaced(grid, band, 1)).is_equal(band)
	# greedy in the given order, not sorted: from the far end
	var rev := row_cells([13, 12, 11, 10, 9], 1)
	assert_array(RiftRules.spaced(grid, rev, 2)).is_equal(row_cells([13, 11, 9], 1))
	var none: Array[Vector2i] = []
	assert_array(RiftRules.spaced(grid, none, 2)).is_empty()


# --- 11: split ------------------------------------------------------------------------------------

func test_split_is_largest_remainder_ties_to_the_lower_site() -> void:
	assert_array(Array(RiftRules.split(8, 3))).is_equal([3, 3, 2])
	assert_array(Array(RiftRules.split(2, 3))).is_equal([1, 1, 0])
	assert_array(Array(RiftRules.split(5, 4))).is_equal([2, 1, 1, 1])
	assert_array(Array(RiftRules.split(6, 3))).is_equal([2, 2, 2])
	assert_array(Array(RiftRules.split(7, 1))).is_equal([7])
	assert_array(Array(RiftRules.split(0, 2))).is_equal([0, 0])
	assert_int(RiftRules.split(4, 0).size()).is_equal(0)


# --- 12: halve ------------------------------------------------------------------------------------

func test_halve_rounds_up_when_lit_and_keeps_unlit() -> void:
	var lit := {0: 0, 1: 1, 2: 1, 5: 3, 6: 3, 7: 4}
	for n: int in lit:
		assert_int(RiftRules.halve(n, true)).override_failure_message("lit %d" % n) \
			.is_equal(lit[n])
		assert_int(RiftRules.halve(n, false)).override_failure_message("unlit %d" % n) \
			.is_equal(n)
