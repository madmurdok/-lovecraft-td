class_name SegmentGraphTest
extends GdUnitTestSuite
## LT-141 §1.1, §6 (docs/design/LT-141-island-generator.md): the segment graph and the thin test
## on hand-made fixtures (GenMap.from_rows). Expected node and segment numbers are worked out
## from the text in the comments (ids = lowest grid.index of the cells, row-major, so on a
## fixture w cells wide the cell (x, y) has index y * w + x), not read from the code.
##
## Controls (code revert -> failing test), described for the verify slice:
##  C2: MapGenerator._stays_linked tests adjacency only (`adj[w[a]].has(w[b])` instead of
##      SegmentGraph.linked) -> test_thin_breaks_the_square_two_by_two_block fails (the block
##      stays; the hex bump test still passes: its two neighbours are adjacent).

const T := GenMap.Terrain
const NONE := SegmentGraph.NONE


func _at(m: GenMap, x: int, y: int) -> Vector2i:
	return m.grid.cell_of_text(x, y)


func _all_open(sg: SegmentGraph) -> PackedByteArray:
	var open := PackedByteArray()
	open.resize(sg.segments.size())
	open.fill(1)
	return open


## Square T: L (0,0), junction (2,0) (3 walkable neighbours), S (6,0), S (2,2). Width 7.
func _tee() -> GenMap:
	return GenMap.from_rows("square", ["L#####S", "^^#^^^^", "^^S^^^^"])


## Square theta: two parallel lanes between the junctions (2,1) and (4,1); rock at (3,1). Width 7.
func _theta() -> GenMap:
	return GenMap.from_rows("square", ["^^###^^", "L##^##S", "^^###^^"])


# --- nodes and segments ------------------------------------------------------------------------

func test_lane_is_one_segment_between_two_nodes() -> void:
	var m := GenMap.from_rows("hex", ["L####S"])
	var sg := SegmentGraph.build(m)
	assert_int(sg.node_ids.size()).is_equal(2)
	assert_int(sg.segments.size()).is_equal(1)
	var s := sg.segments[0]
	assert_int(s.id).is_equal(1)
	assert_int(s.cells.size()).is_equal(4)
	assert_bool(s.stub).is_false()
	assert_array([s.a, s.b]).is_equal([sg.node_of(m.lighthouse), sg.node_of(_at(m, 5, 0))])
	assert_array(s.cells).is_equal([_at(m, 1, 0), _at(m, 2, 0), _at(m, 3, 0), _at(m, 4, 0)])


## Nodes by lowest index: L (0,0) = 0, (2,0) = 2, S (6,0) = 6, S (2,2) = 16 -> numbers 0..3.
## Segments by lowest index: (1,0) = 1, (3,0) = 3, (2,1) = 9 -> numbers 0..2.
func test_tee_numbers_nodes_and_segments_by_lowest_index() -> void:
	var m := _tee()
	var sg := SegmentGraph.build(m)
	assert_array(sg.node_ids).is_equal(PackedInt64Array([0, 2, 6, 16]))
	assert_int(sg.node_of(_at(m, 2, 0))).is_equal(1)
	assert_int(sg.node_of(_at(m, 2, 2))).is_equal(3)
	assert_array(sg.segments.map(func(s: SegmentGraph.Segment) -> int: return s.id)) \
		.is_equal([1, 3, 9])
	assert_array(sg.node_segs[1]).is_equal(PackedInt64Array([0, 1, 2]))
	assert_int(sg.seg_of(_at(m, 1, 0))).is_equal(0)
	assert_int(sg.seg_of(_at(m, 4, 0))).is_equal(1)
	assert_int(sg.seg_of(_at(m, 2, 1))).is_equal(2)
	assert_int(sg.other_end(1, 1)).is_equal(2)
	assert_int(sg.other_end(1, 2)).is_equal(1)


func test_seg_of_and_node_of_are_none_off_their_kind() -> void:
	var m := _tee()
	var sg := SegmentGraph.build(m)
	assert_int(sg.seg_of(_at(m, 2, 0))).is_equal(NONE)  # a node cell
	assert_int(sg.node_of(_at(m, 1, 0))).is_equal(NONE)  # a chain cell
	assert_int(sg.seg_of(_at(m, 0, 1))).is_equal(NONE)  # rock
	assert_int(sg.node_of(_at(m, 0, 1))).is_equal(NONE)
	assert_int(sg.seg_of(Vector2i(99, 99))).is_equal(NONE)  # off the board
	assert_int(sg.node_of(Vector2i(99, 99))).is_equal(NONE)


## A CHANNEL cell with 3 walkable neighbours is a node cell, never a chain cell; adjacent node
## cells (here L and the junction) form one node.
func test_adjacent_node_cells_form_one_node() -> void:
	var m := GenMap.from_rows("square", ["^###^", "L#^#^", "^###^"])
	var sg := SegmentGraph.build(m)
	assert_int(sg.node_ids.size()).is_equal(1)
	assert_array(sg.node_cells[0]).is_equal([_at(m, 0, 1), _at(m, 1, 1)])


## A dead-end tip belongs to its stub; the stub's cells run from the node out (mouth first).
func test_stub_runs_from_the_node_out() -> void:
	var m := GenMap.from_rows("square", ["L#####S", "^^#^^^^", "^^#^^^^"])
	var sg := SegmentGraph.build(m)
	var k := sg.seg_of(_at(m, 2, 2))
	assert_int(k).is_greater_equal(0)
	var s := sg.segments[k]
	assert_bool(s.stub).is_true()
	assert_int(s.a).is_equal(sg.node_of(_at(m, 2, 0)))
	assert_int(s.b).is_equal(NONE)
	assert_array(s.cells).is_equal([_at(m, 2, 1), _at(m, 2, 2)])


# --- bridges -----------------------------------------------------------------------------------

func test_tree_segments_are_all_bridges() -> void:
	var sg := SegmentGraph.build(_tee())
	assert_array(sg.bridges(_all_open(sg))).is_equal(PackedByteArray([1, 1, 1]))


## Two parallel lanes between the same two junctions are not bridges; the lane ends are.
## Segment ids: (2,0) = 2 upper, (1,1) = 8 lead-in from L, (5,1) = 12 lead-out to S,
## (2,2) = 16 lower.
func test_parallel_segments_are_not_bridges() -> void:
	var m := _theta()
	var sg := SegmentGraph.build(m)
	assert_array(sg.segments.map(func(s: SegmentGraph.Segment) -> int: return s.id)) \
		.is_equal([2, 8, 12, 16])
	assert_array(sg.bridges(_all_open(sg))).is_equal(PackedByteArray([0, 1, 1, 0]))
	# closing one lane turns the other into a bridge
	var open := _all_open(sg)
	open[3] = 0
	assert_array(sg.bridges(open)).is_equal(PackedByteArray([1, 1, 1, 0]))


func test_dead_end_segments_are_always_bridges() -> void:
	var m := GenMap.from_rows("square", ["L#####S", "^^#^^^^", "^^#^^^^"])
	var sg := SegmentGraph.build(m)
	var bridges := sg.bridges(_all_open(sg))
	assert_int(bridges[sg.seg_of(_at(m, 2, 2))]).is_equal(1)


## A ring leaving a node and returning to it (a self-loop) is never a bridge.
func test_self_loop_is_not_a_bridge() -> void:
	var m := GenMap.from_rows("square", ["^###^", "L#^#^", "^###^"])
	var sg := SegmentGraph.build(m)
	assert_int(sg.segments.size()).is_equal(1)
	var s := sg.segments[0]
	assert_int(s.cells.size()).is_equal(7)
	assert_int(s.a).is_equal(s.b)
	assert_bool(s.stub).is_false()
	assert_array(sg.bridges(_all_open(sg))).is_equal(PackedByteArray([0]))


# --- dijkstra ----------------------------------------------------------------------------------

## _theta: nodes L = 0, (2,1) = 1, (4,1) = 2, S = 3; segments upper 0 (1-2), lead-in 1 (0-1),
## 2 (2-3), lower 3 (1-2).
func test_shortest_prefers_the_cheaper_lane_and_ties_go_to_the_lower_segment() -> void:
	var sg := SegmentGraph.build(_theta())
	var allowed := _all_open(sg)
	assert_array(sg.shortest(0, 3, PackedInt64Array([3, 1, 1, 10]), allowed)) \
		.is_equal(PackedInt64Array([1, 0, 2]))
	assert_array(sg.shortest(0, 3, PackedInt64Array([10, 1, 1, 3]), allowed)) \
		.is_equal(PackedInt64Array([1, 3, 2]))
	assert_array(sg.shortest(0, 3, PackedInt64Array([3, 1, 1, 3]), allowed)) \
		.is_equal(PackedInt64Array([1, 0, 2]))
	var r := sg.dijkstra(0, PackedInt64Array([3, 1, 1, 10]), allowed)
	assert_array(r["dist"]).is_equal(PackedInt64Array([0, 1, 4, 5]))
	assert_int(r["via"][0]).is_equal(-1)


func test_disallowed_segments_are_skipped_and_unreached_is_minus_one() -> void:
	var sg := SegmentGraph.build(_theta())
	var allowed := _all_open(sg)
	allowed[0] = 0
	assert_array(sg.shortest(0, 3, PackedInt64Array([3, 1, 1, 10]), allowed)) \
		.is_equal(PackedInt64Array([1, 3, 2]))
	allowed[3] = 0
	assert_array(sg.shortest(0, 3, PackedInt64Array([3, 1, 1, 10]), allowed)).is_empty()
	assert_int(sg.dijkstra(0, PackedInt64Array([3, 1, 1, 10]), allowed)["dist"][3]).is_equal(-1)
	assert_array(sg.shortest(2, 2, PackedInt64Array([3, 1, 1, 10]), _all_open(sg))).is_empty()


## A stop node is reached but not expanded; the source is exempt.
func test_stop_nodes_are_reached_but_not_expanded() -> void:
	var sg := SegmentGraph.build(_theta())
	var stop := PackedByteArray([0, 1, 0, 0])
	var r := sg.dijkstra(0, PackedInt64Array([3, 1, 1, 10]), _all_open(sg), stop)
	assert_array(r["dist"]).is_equal(PackedInt64Array([0, 1, -1, -1]))
	var from_stop := sg.dijkstra(1, PackedInt64Array([3, 1, 1, 10]), _all_open(sg), stop)
	assert_int(from_stop["dist"][3]).is_equal(4)


# --- thin test ---------------------------------------------------------------------------------

## Hex (2,0) touches (1,1) and (2,1), which are adjacent: a triangle bump on the lane.
func test_hex_triangle_bump_is_a_thin_violation() -> void:
	var bump := GenMap.from_rows("hex", ["^^#^^^", "L##S^^"])
	assert_array(SegmentGraph.thin_violations(bump)).is_equal([_at(bump, 2, 0)])
	var clean := GenMap.from_rows("hex", ["^^^^^^", "L##S^^"])
	assert_array(SegmentGraph.thin_violations(clean)).is_empty()


## L and ENTRY cells are always nodes: L with two adjacent walkable neighbours is no violation
## (its two neighbours are, being CHANNEL with two adjacent walkable neighbours each).
func test_lighthouse_is_never_a_thin_violation() -> void:
	var m := GenMap.from_rows("hex", ["##^", "L^^"])
	var bad := SegmentGraph.thin_violations(m)
	assert_bool(bad.has(m.lighthouse)).is_false()
	assert_array(bad).is_equal([_at(m, 0, 0), _at(m, 1, 0)])


## Square: a clean corner (rock on the inside) is thin; the corners of a 2x2 block are not
## (the two neighbours of (2,0) share (3,1)).
func test_square_block_corners_are_thin_violations() -> void:
	var corner := GenMap.from_rows("square", ["L#^^", "^##S"])
	assert_array(SegmentGraph.thin_violations(corner)).is_empty()
	var block := _block()
	assert_array(SegmentGraph.thin_violations(block)).is_equal([_at(block, 2, 0), _at(block, 3, 0)])


## Square 2x2 block in a lane: (2,0), (3,0), (2,1), (3,1).
func _block() -> GenMap:
	return GenMap.from_rows("square", ["^^##^", "L###S"])


## MapGenerator._thin breaks the block: (2,0), the lowest index, is removed because its two
## neighbours stay linked through (3,1); (3,0) is then a one-neighbour tip, never removed.
func test_thin_breaks_the_square_two_by_two_block() -> void:
	var m := _block()
	var adj := SegmentGraph.neighbour_table(m.grid)
	var start := PackedInt64Array()
	for i in m.grid.cell_count():
		if m.terrain[i] == T.CHANNEL:
			start.append(i)
	MapGenerator._thin(m, adj, start)
	assert_int(m.kind_at(_at(m, 2, 0))).is_equal(T.ROCK)
	assert_int(m.kind_at(_at(m, 3, 0))).is_equal(T.CHANNEL)
	assert_array(SegmentGraph.thin_violations(m)).is_empty()
	# the lane (1,1) .. S is still one walkable network
	var f := RouteField.build(m)
	assert_bool(f.reaches(m.entries[0])).is_true()


## A lane with no corner cells has nothing to thin: _thin leaves it alone, on both grids.
func test_thin_leaves_a_thin_lane_alone() -> void:
	for kind: String in ["hex", "square"]:
		var m := GenMap.from_rows(kind, ["L####S"])
		var before := m.digest()
		var adj := SegmentGraph.neighbour_table(m.grid)
		var start := PackedInt64Array()
		for i in m.grid.cell_count():
			if m.terrain[i] == T.CHANNEL:
				start.append(i)
		MapGenerator._thin(m, adj, start)
		assert_str(m.digest()).override_failure_message(kind).is_equal(before)
