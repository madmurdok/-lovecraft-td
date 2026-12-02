class_name FloodRulesTest
extends FloodTestBase
## LT-181 (docs/design/LT-179-flood.md §1, LT-18 §6.1-6.3, §7): FloodRules, pure. Every
## expectation is hand-computed from the note on the fixture maps (see FloodTestBase).
##
## Behaviour (LT-179/S2 list) -> tests:
##   4  test_sources_are_sea_cells_beside_a_passable_cell_in_index_order,
##      test_passable_is_reached_channel_outside_the_floor_never_l_island_rock_or_sea,
##      test_a_channel_on_the_map_edge_without_sea_gets_no_water
##   5  test_volume_takes_exactly_v_cells_nearest_the_sea_first
##   6  test_equal_branches_take_in_cost_then_index_order
##   7  test_barricade_cell_is_passed_never_taken_and_pushes_the_cells_behind
##   9  test_pocket_cells_have_capacity_two_and_use_two_volume,
##      test_a_capacity_two_cell_with_one_left_is_still_taken,
##      test_channel_ending_at_the_floor_or_an_entry_is_no_pocket
##   10 test_floor_cells_are_walls_never_taken_and_water_does_not_pass,
##      test_floor_cells_parameter_moves_the_wall
##   11 test_channel_not_connected_to_l_is_never_flooded
##   12 test_split_linear_ten_over_three_bands_is_5_3_2, test_split_ties_go_nearer_the_sea,
##      test_split_front_puts_all_in_the_last_band, test_split_empty_band_weighs_zero,
##      test_split_zero_and_no_cells
##   13 test_bands_are_two_cells_of_water_cost_deep


# --- 4: sources and the passable mask ---------------------------------------------------------

## (2,0) has a channel below it (a rock beside it does not matter); (4..6,0) and (0,1) too.
## (0,0) touches only an island and sea, (7,0) only the floor cell (7,1), (8,0) only L.
const SOURCES := [
	"~.~^~~~~~",
	"~S######L",
	".........",
]


func test_sources_are_sea_cells_beside_a_passable_cell_in_index_order() -> void:
	var m := map_of(SOURCES)
	var src := FloodRules.sources(m, mask_of(m, 2))
	assert_array(src).is_equal(cells_of([Vector2i(2, 0), Vector2i(4, 0), Vector2i(5, 0),
		Vector2i(6, 0), Vector2i(0, 1)]))


func test_passable_is_reached_channel_outside_the_floor_never_l_island_rock_or_sea() -> void:
	var m := map_of(SOURCES)
	var mask := mask_of(m, 2)
	var passable: Array[Vector2i] = []
	for c in m.grid.cells():
		if mask[m.grid.index(c)] == 1:
			passable.append(c)
	# base cost of (x, 1) is 8 - x cells; floor 2 leaves (7, 1) out; L never water.
	assert_array(passable).is_equal(row_cells([1, 2, 3, 4, 5, 6], 1))


func test_a_channel_on_the_map_edge_without_sea_gets_no_water() -> void:
	var m := map_of(["S########L"])  # the off-grid cell left of S is no source
	var mask := mask_of(m, 2)
	assert_array(FloodRules.sources(m, mask)).is_empty()
	assert_array(flood_of(m, 2, 50).cells).is_empty()


# --- 5, 10, 13: one straight channel ----------------------------------------------------------

func test_volume_takes_exactly_v_cells_nearest_the_sea_first() -> void:
	var m := map_of(STRAIGHT)
	var r := flood_of(m, 2, 3)
	assert_array(r.cells).is_equal(row_cells([1, 2, 3], 1))
	assert_array(Array(r.cost)).is_equal([U, 2 * U, 3 * U])
	assert_array(flood_of(m, 2, 1).cells).is_equal(row_cells([1], 1))
	assert_array(flood_of(m, 2, 6).cells).is_equal(row_cells([1, 2, 3, 4, 5, 6], 1))


func test_floor_cells_are_walls_never_taken_and_water_does_not_pass() -> void:
	# Straight: the volume runs out of cells at the floor (8, 1); L is never water.
	assert_array(flood_of(map_of(STRAIGHT), 2, 100).cells) \
		.is_equal(row_cells([1, 2, 3, 4, 5, 6, 7], 1))
	# A channel goes on past L (x 7..10). Floor 3: x 4, 5 and 7, 8 are in the floor; the
	# passable x 9, 10 lie behind it and have no sea of their own: never reached.
	var m := map_of(["~S####L####."])
	var mask := mask_of(m, 3)
	assert_int(mask[m.grid.index(Vector2i(9, 0))]).is_equal(1)
	assert_int(mask[m.grid.index(Vector2i(10, 0))]).is_equal(1)
	assert_array(flood_of(m, 3, 100).cells).is_equal(row_cells([1, 2, 3], 0))


func test_floor_cells_parameter_moves_the_wall() -> void:
	var m := map_of(STRAIGHT)
	# passable while 9 - x >= floor_cells
	assert_array(flood_of(m, 4, 100).cells).is_equal(row_cells([1, 2, 3, 4, 5], 1))
	assert_array(flood_of(m, 6, 100).cells).is_equal(row_cells([1, 2, 3], 1))
	assert_array(flood_of(m, 0, 100).cells).is_equal(row_cells([1, 2, 3, 4, 5, 6, 7, 8], 1))


func test_bands_are_two_cells_of_water_cost_deep() -> void:
	var r := flood_of(map_of(STRAIGHT), 0, 8)
	assert_array(Array(r.cost)).is_equal([U, 2 * U, 3 * U, 4 * U, 5 * U, 6 * U, 7 * U, 8 * U])
	assert_array(Array(r.bands)).is_equal([0, 0, 1, 1, 2, 2, 3, 3])


# --- 11: unconnected channels -----------------------------------------------------------------

func test_channel_not_connected_to_l_is_never_flooded() -> void:
	var m := map_of([
		"~S#####L",
		"........",
		"~###....",  # beside the sea, but no channel joins it to L
	])
	var mask := mask_of(m, 2)
	for x in [1, 2, 3]:
		assert_int(mask[m.grid.index(Vector2i(x, 2))]).is_equal(0)
	assert_array(FloodRules.sources(m, mask)).is_equal(cells_of([Vector2i(0, 0)]))
	assert_array(flood_of(m, 2, 100).cells).is_equal(row_cells([1, 2, 3, 4, 5], 0))


# --- 6: equal branches --------------------------------------------------------------------------

func test_equal_branches_take_in_cost_then_index_order() -> void:
	var m := map_of(FORK)
	# costs S 1, (1,0) (1,2) 2, (2,0) (2,2) 3: (k, 0) has the lower index at equal cost.
	var r5 := flood_of(m, 2, 5)
	assert_array(r5.cells).is_equal(cells_of([Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2),
		Vector2i(2, 0), Vector2i(2, 2)]))
	assert_array(Array(r5.cost)).is_equal([U, 2 * U, 2 * U, 3 * U, 3 * U])
	assert_array(Array(r5.bands)).is_equal([0, 0, 0, 1, 1])
	# a cost prefix: the last cost level is cut by index
	assert_array(flood_of(m, 2, 4).cells).is_equal(cells_of([Vector2i(1, 1), Vector2i(1, 0),
		Vector2i(1, 2), Vector2i(2, 0)]))


# --- 7: barricade -------------------------------------------------------------------------------

func test_barricade_cell_is_passed_never_taken_and_pushes_the_cells_behind() -> void:
	var m := map_of(FORK)
	var b := Vector2i(2, 0)
	var extra := PackedInt64Array()
	extra.resize(m.grid.cell_count())
	extra.fill(0)
	extra[m.grid.index(b)] = 4 * U  # water weight 4 cells
	var at := {b: 1}
	# (2,0) costs 2 + 1 + 4 = 7 (passed, not taken); (3,0) 8 (4 without it); the bottom
	# branch (k, 2) keeps k + 1 and takes the volume first. At cost 8 (3,0) has the lower index.
	var r := flood_of(m, 2, 9, extra, at)
	assert_array(r.cells).is_equal(cells_of([Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2),
		Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2),
		Vector2i(3, 0)]))
	assert_int(r.cost[8]).is_equal(8 * U)
	var all := flood_of(m, 2, 100, extra, at)
	assert_bool(all.cells.has(b)).is_false()
	assert_int(all.cells.size()).is_equal(14)  # every passable cell but the barricade's
	assert_bool(all.cells.has(Vector2i(7, 0))).is_true()  # reached past the barricade


# --- 9: pockets ---------------------------------------------------------------------------------

## A dead-end branch (3,1)-(3,2) under (3,0). Floor 2 keeps x <= 6 of the top row.
const POCKET := [
	"~S######L",
	"...#.....",
	"...#.....",
]


func test_pocket_cells_have_capacity_two_and_use_two_volume() -> void:
	var m := map_of(POCKET)
	var cap := FloodRules.capacities(m, mask_of(m, 2))
	for c in m.grid.cells():
		var want := 2 if c in [Vector2i(3, 1), Vector2i(3, 2)] else 1
		assert_int(cap[m.grid.index(c)]).override_failure_message("cap of %s" % c) \
			.is_equal(want)
	# costs: S 1, (2,0) 2, (3,0) 3, (4,0) 4, (3,1) 4, (5,0) 5, (3,2) 5. Volume 6 ends on (3,1),
	# which uses 2: S + (2,0) + (3,0) + (4,0) + (3,1) = 6.
	var r := flood_of(m, 2, 6)
	assert_array(r.cells).is_equal(cells_of([Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
		Vector2i(4, 0), Vector2i(3, 1)]))
	assert_array(flood_of(m, 2, 7).cells).is_equal(cells_of([Vector2i(1, 0), Vector2i(2, 0),
		Vector2i(3, 0), Vector2i(4, 0), Vector2i(3, 1), Vector2i(5, 0)]))


func test_a_capacity_two_cell_with_one_left_is_still_taken() -> void:
	var m := map_of(POCKET)
	# volume 5: one left when (3,1) (capacity 2) comes up; taken anyway
	assert_array(flood_of(m, 2, 5).cells).is_equal(cells_of([Vector2i(1, 0), Vector2i(2, 0),
		Vector2i(3, 0), Vector2i(4, 0), Vector2i(3, 1)]))
	# volume 8: (5,0) leaves 1, (3,2) is taken with it
	var r8 := flood_of(m, 2, 8)
	assert_int(r8.cells.size()).is_equal(7)
	assert_object(r8.cells[6]).is_equal(Vector2i(3, 2))


func test_channel_ending_at_the_floor_or_an_entry_is_no_pocket() -> void:
	# STRAIGHT ends at S (an entry) and runs into the floor: no pocket anywhere.
	var m := map_of(STRAIGHT)
	for v in FloodRules.capacities(m, mask_of(m, 2)):
		assert_int(v).is_equal(1)
	# A v1 map (ends S and L) peels nothing either.
	var m1 := map_of(["~S#####L"], 1)
	for v in FloodRules.capacities(m1, mask_of(m1, 2)):
		assert_int(v).is_equal(1)


# --- 12: split ----------------------------------------------------------------------------------

func test_split_linear_ten_over_three_bands_is_5_3_2() -> void:
	# weights 3, 2, 1 (W 6): 5 r0, 3 r2, 1 r4 -> the leftover to band 2
	var bands := PackedInt64Array([0, 0, 1, 1, 2, 2])
	assert_array(Array(FloodRules.split(10, bands, "linear"))).is_equal([5, 3, 2])
	# 5: 2 r3, 1 r4, 0 r5 -> leftovers to bands 2 and 1
	assert_array(Array(FloodRules.split(5, bands, "linear"))).is_equal([2, 2, 1])


func test_split_ties_go_nearer_the_sea() -> void:
	# 3 over weights 3, 2, 1: 1 r3, 1 r0, 0 r3 -> the tie between bands 0 and 2 goes to 0
	assert_array(Array(FloodRules.split(3, PackedInt64Array([0, 1, 2]), "linear"))) \
		.is_equal([2, 1, 0])


func test_split_front_puts_all_in_the_last_band() -> void:
	assert_array(Array(FloodRules.split(7, PackedInt64Array([0, 0, 1, 2, 2]), "front"))) \
		.is_equal([0, 0, 7])


func test_split_empty_band_weighs_zero() -> void:
	# no band 1 (a barricade jump): weights 3, 0, 1 (W 4): 4 r2, 0, 1 r2 -> tie to band 0
	assert_array(Array(FloodRules.split(6, PackedInt64Array([0, 0, 2, 2]), "linear"))) \
		.is_equal([5, 0, 1])


func test_split_zero_and_no_cells() -> void:
	assert_array(Array(FloodRules.split(0, PackedInt64Array([0, 1, 1]), "linear"))) \
		.is_equal([0, 0])
	assert_array(Array(FloodRules.split(5, PackedInt64Array(), "linear"))).is_empty()
