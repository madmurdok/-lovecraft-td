class_name RouteFieldProviderTest
extends SimTestBase
## LT-173 (docs/design/LT-172-field-routes.md §6, behaviours 1-7): FieldRouteProvider and the
## WalkField under it, pure (no Simulation). Written from the note, not from the code.
## Expected routes come from a reference walk written here: a breadth-first distance to L over
## the map's PATH cells (every step costs the same without extra_cost), then from each cell the
## FIRST neighbour in grid.neighbours() order one step closer (the note's tie rule).
##
## Behaviour -> tests:
##   1  test_field_on_a_v1_square_map_is_its_path, test_field_on_a_v1_hex_map_is_its_path
##   2  test_v1_map_provider_is_still_the_fixed_one (the _v1_state digest: map_def_test, run)
##   3  test_v2_routes_start_at_their_entries_in_grid_index_order,
##      test_v2_routes_follow_entries_not_reading_order, test_v2_hex_routes_end_at_l,
##      test_v2_routes_equal_the_generators_route_field
##   4  test_tie_takes_the_first_neighbour_in_order_every_build
##   5  test_extra_cost_above_the_detour_switches_the_route,
##      test_extra_cost_equal_to_the_detour_keeps_the_tie_choice
##   6  test_all_cells_equals_cells_per_id_on_the_field_provider,
##      test_all_cells_equals_cells_per_id_on_the_fixed_provider
##   7  test_walk_field_costs_equal_route_field_costs (and route_field_test, two_front_layout_test,
##      map_generator_test, chokepoint_metric_test run unchanged)
## Controls: scratchpad LT-173/controls.md (C1, C3, C4, C8 fail here).

const U := SimTime.UNITS_PER_CELL
const E1 := "entry_1"
const E2 := "entry_2"
const E3 := "entry_3"


# --- helpers ---------------------------------------------------------------------------------

## The walk mask the note defines for MapDef: 1 per Kind.PATH cell (S, L, '#'), built here
## from kind_at, not from MapDef._walk_mask.
func _mask(m: MapDef) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(m.grid.cell_count())
	for c in m.grid.cells():
		out[m.grid.index(c)] = 1 if m.kind_at(c) == MapDef.Kind.PATH else 0
	return out


## Steps to `goal` per grid.index over `walk` (-1 unreached): plain breadth-first search.
func _bfs(grid: GridTopology, goal: Vector2i, walk: PackedByteArray) -> PackedInt64Array:
	var d := PackedInt64Array()
	d.resize(grid.cell_count())
	d.fill(-1)
	d[grid.index(goal)] = 0
	var queue: Array[Vector2i] = [goal]
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		for nb in grid.neighbours(c):
			var j := grid.index(nb)
			if walk[j] == 1 and d[j] < 0:
				d[j] = d[grid.index(c)] + 1
				queue.append(nb)
	return d


## Reference route `from` ... goal: the first (or, with `last`, the last) neighbour in
## neighbours() order one step closer, per step.
func _ref_route(grid: GridTopology, goal: Vector2i, walk: PackedByteArray, from: Vector2i,
		last := false) -> Array[Vector2i]:
	var d := _bfs(grid, goal, walk)
	var out: Array[Vector2i] = [from]
	var cur := from
	while cur != goal:
		var nbs := grid.neighbours(cur)
		if last:
			nbs.reverse()
		var nxt := cur
		for nb in nbs:
			var j := grid.index(nb)
			if walk[j] == 1 and d[j] == d[grid.index(cur)] - 1:
				nxt = nb
				break
		assert_bool(nxt != cur).override_failure_message("reference walk stuck").is_true()
		if nxt == cur:
			break
		cur = nxt
		out.append(cur)
	return out


func _v2(rows: Array, grid := "") -> MapDef:
	var root := {"version": 2, "width": String(rows[0]).length(), "height": rows.size(),
		"rows": rows}
	if not grid.is_empty():
		root["grid"] = grid
	var r := ConfigReader.new("map.json")
	var m := MapDef.parse(r, root)
	assert_array(r.errors).is_empty()
	return m


func _field_of(m: MapDef, start: Vector2i, id: String) -> FieldRouteProvider:
	var starts: Array[Vector2i] = [start]
	return FieldRouteProvider.new(m.grid, m.lighthouse, _mask(m), starts,
		PackedStringArray([id]), U)


func _none() -> PackedInt64Array:
	return PackedInt64Array()


func _extra(m: MapDef, cell: Vector2i, amount: int) -> PackedInt64Array:
	var out := PackedInt64Array()
	out.resize(m.grid.cell_count())
	out.fill(0)
	out[m.grid.index(cell)] = amount
	return out


func _assert_walk(m: MapDef, cells: Array[Vector2i], from: Vector2i) -> void:
	assert_that(cells[0]).is_equal(from)
	assert_that(cells[-1]).is_equal(m.lighthouse)
	for i in range(1, cells.size()):
		assert_bool(m.grid.neighbours(cells[i - 1]).has(cells[i])) \
			.override_failure_message("step %d: %s -> %s" % [i, cells[i - 1], cells[i]]).is_true()
		assert_int(m.kind_at(cells[i])).is_equal(MapDef.Kind.PATH)


# --- 1: a v1 map's single walk ---------------------------------------------------------------

func test_field_on_a_v1_square_map_is_its_path() -> void:
	var m := real_config().map
	assert_int(m.path.size()).is_greater(2)
	var p := _field_of(m, m.spawn, MapDef.DEFAULT_ROUTE)
	assert_array(Array(p.ids())).is_equal([MapDef.DEFAULT_ROUTE])
	assert_array(p.cells(MapDef.DEFAULT_ROUTE, _none())).is_equal(m.path)


func test_field_on_a_v1_hex_map_is_its_path() -> void:
	for rows: Array in [[".S..", "#..~", "L..."], ["L##..", "..#..", "...#S"]]:
		var root := {"width": String(rows[0]).length(), "height": rows.size(), "rows": rows,
			"grid": "hex"}
		var r := ConfigReader.new("map.json")
		var m := MapDef.parse(r, root)
		assert_array(r.errors).is_empty()
		assert_int(m.version).is_equal(1)
		assert_int(m.path.size()).is_greater(2)
		var p := _field_of(m, m.spawn, MapDef.DEFAULT_ROUTE)
		assert_array(p.cells(MapDef.DEFAULT_ROUTE, _none())).is_equal(m.path)


# --- 2: v1 keeps the fixed provider ----------------------------------------------------------

func test_v1_map_provider_is_still_the_fixed_one() -> void:
	var real := real_config().map
	assert_bool(real.route_provider() is FixedRouteProvider).is_true()
	assert_bool(real.route_provider() is FieldRouteProvider).is_false()
	var r := ConfigReader.new("map.json")
	var explicit := MapDef.parse(r, {"version": 1, "width": 4, "height": 1, "rows": ["S##L"]})
	assert_array(r.errors).is_empty()
	assert_bool(explicit.route_provider() is FixedRouteProvider).is_true()
	assert_array(explicit.route_provider().cells(MapDef.DEFAULT_ROUTE, _none())) \
		.is_equal(explicit.path)
	assert_bool(_v2(["S##L"]).route_provider() is FieldRouteProvider).is_true()


# --- 3: v2 entries -> routes -----------------------------------------------------------------

## Three entries: text (0,0) idx 0, (4,0) idx 4, (0,2) idx 10 (square index = reading order).
const THREE := [
	"S#.^S",
	".#..#",
	"S###L",
]


func test_v2_routes_start_at_their_entries_in_grid_index_order() -> void:
	var m := _v2(THREE)
	var p := m.route_provider()
	assert_array(Array(p.ids())).is_equal([E1, E2, E3])
	assert_array(m.entries).is_equal([Vector2i(0, 0), Vector2i(4, 0), Vector2i(0, 2)])
	var idx: Array[int] = []
	for e in m.entries:
		idx.append(m.grid.index(e))
	var sorted := idx.duplicate()
	sorted.sort()
	assert_array(idx).is_equal(sorted)
	var walk := _mask(m)
	var d := _bfs(m.grid, m.lighthouse, walk)
	for i in m.entries.size():
		var cells := p.cells(m.route_ids[i], _none())
		_assert_walk(m, cells, m.entries[i])
		assert_int(cells.size() - 1).is_equal(d[m.grid.index(m.entries[i])])
		assert_array(cells).is_equal(_ref_route(m.grid, m.lighthouse, walk, m.entries[i]))
	assert_array(p.cells("main", _none())).is_empty()
	assert_array(p.cells("entry_4", _none())).is_empty()


## Column-major index (MapDefTest.ColumnMajorGrid): entry_1 is text (0,1), entry_2 text (2,0),
## the reverse of reading order, so route i must start at entries[i], not at the i-th S read.
func test_v2_routes_follow_entries_not_reading_order() -> void:
	var r := ConfigReader.new("map.json")
	var m := MapDef.new()
	m.version = 2
	m.width = 3
	m.height = 2
	m.grid = MapDefTest.ColumnMajorGrid.new(3, 2)
	m._read_rows(r, ["##S", "S#L"])
	assert_array(r.errors).is_empty()
	var p := m.route_provider()
	assert_array(Array(p.ids())).is_equal([E1, E2])
	var walk := _mask(m)
	for i in 2:
		var cells := p.cells(m.route_ids[i], _none())
		assert_that(cells[0]).is_equal(m.entries[i])
		assert_array(cells).is_equal(_ref_route(m.grid, m.lighthouse, walk, m.entries[i]))
	assert_that(p.cells(E1, _none())[0]).is_equal(Vector2i(0, 1))
	assert_that(p.cells(E2, _none())[0]).is_equal(Vector2i(2, 0))


func test_v2_hex_routes_end_at_l() -> void:
	var m := _v2(["S#.^S", "~#~.#", "S##L#"], "hex")
	var p := m.route_provider()
	assert_int(p.ids().size()).is_equal(m.entries.size())
	var walk := _mask(m)
	var d := _bfs(m.grid, m.lighthouse, walk)
	for i in m.entries.size():
		var cells := p.cells(m.route_ids[i], _none())
		_assert_walk(m, cells, m.entries[i])
		assert_int(cells.size() - 1).is_equal(d[m.grid.index(m.entries[i])])
		assert_array(cells).is_equal(_ref_route(m.grid, m.lighthouse, walk, m.entries[i]))


## The game walks the generator's routes (LT-172 §1): same rows read as a GenMap.
func test_v2_routes_equal_the_generators_route_field() -> void:
	for c: Array in [["square", THREE], ["hex", ["S#.^S", "~#~.#", "S##L#"]],
			["square", ["S##", "#.#", "##L"]]]:
		var m := _v2(c[1], c[0])
		var g := GenMap.from_rows(c[0], c[1])
		var f := RouteField.build(g)
		var p := m.route_provider()
		assert_array(g.entries).is_equal(m.entries)
		for i in m.entries.size():
			var cells := p.cells(m.route_ids[i], _none())
			assert_array(cells).is_equal(f.route(g.entries[i]))
			assert_int(cells.size() - 1).is_equal(f.cells_at(g.entries[i]))


# --- 4: tie rule -----------------------------------------------------------------------------

## Two equal branches S (0,0) -> L (2,2): along the top then down, or down then along the bottom.
const TIE := [
	"S##",
	"#.#",
	"##L",
]


func test_tie_takes_the_first_neighbour_in_order_every_build() -> void:
	var m := _v2(TIE)
	var walk := _mask(m)
	var s := m.entries[0]
	var first := _ref_route(m.grid, m.lighthouse, walk, s)
	var last := _ref_route(m.grid, m.lighthouse, walk, s, true)
	assert_array(first).is_not_equal(last)  # the fixture tells the two rules apart
	assert_int(first.size()).is_equal(last.size())
	var p := m.route_provider()
	for k in 3:
		assert_array(p.cells(E1, _none())).is_equal(first)
		assert_array(m.route_provider().cells(E1, _none())).is_equal(first)
		assert_array(p.all_cells(_none())[E1]).is_equal(first)


# --- 5: extra_cost ---------------------------------------------------------------------------

## S (0,0) to L (3,0): short top row (3 steps) or the long way round (7 steps), detour 4 cells.
## SquareGrid lists RIGHT before DOWN, so the tie choice at S is the short row (asserted).
const LOOP := [
	"S##L",
	"#..#",
	"####",
]
const SHORT: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]
const LONG: Array[Vector2i] = [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2),
	Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 1), Vector2i(3, 0)]


func _detour() -> int:
	return (LONG.size() - SHORT.size()) * U


func test_extra_cost_above_the_detour_switches_the_route() -> void:
	var m := _v2(LOOP)
	var p := m.route_provider()
	assert_array(p.cells(E1, _none())).is_equal(SHORT)
	for amount in [_detour() + 1, 2 * _detour()]:
		var extra := _extra(m, Vector2i(1, 0), amount)
		assert_array(p.cells(E1, extra)).is_equal(LONG)
		assert_array(p.all_cells(extra)[E1]).is_equal(LONG)
	assert_array(p.cells(E1, _extra(m, Vector2i(1, 0), _detour() - 1))).is_equal(SHORT)
	assert_array(p.cells(E1, _none())).is_equal(SHORT)  # no state kept between calls


func test_extra_cost_equal_to_the_detour_keeps_the_tie_choice() -> void:
	var m := _v2(LOOP)
	var s := m.entries[0]
	var order := m.grid.neighbours(s)
	assert_bool(order.find(SHORT[1]) < order.find(LONG[1])).is_true()
	var p := m.route_provider()
	var extra := _extra(m, Vector2i(1, 0), _detour())
	for k in 3:
		assert_array(p.cells(E1, extra)).is_equal(SHORT)
		assert_array(p.all_cells(extra)[E1]).is_equal(SHORT)
	# a zero-sized extra on any cell is no extra
	assert_array(p.cells(E1, _extra(m, Vector2i(2, 2), 0))).is_equal(SHORT)


# --- 6: all_cells == cells per id ------------------------------------------------------------

func _assert_all_cells_match(p: RouteProvider, extra: PackedInt64Array) -> void:
	var all := p.all_cells(extra)
	assert_array(all.keys()).is_equal(Array(p.ids()))
	for id in p.ids():
		assert_array(all[id]).override_failure_message("id %s" % id).is_equal(p.cells(id, extra))


func test_all_cells_equals_cells_per_id_on_the_field_provider() -> void:
	var m := _v2(THREE)
	var p := m.route_provider()
	_assert_all_cells_match(p, _none())
	# a weight on (2, 2), a cell two of the routes share
	_assert_all_cells_match(p, _extra(m, Vector2i(2, 2), 5 * U))
	var loop := _v2(LOOP).route_provider()
	var extra := _extra(_v2(LOOP), Vector2i(1, 0), _detour() + 1)
	_assert_all_cells_match(loop, extra)
	assert_array(loop.all_cells(extra)[E1]).is_equal(LONG)


func test_all_cells_equals_cells_per_id_on_the_fixed_provider() -> void:
	var real := real_config().map.route_provider()
	_assert_all_cells_match(real, _none())
	var routes: Dictionary[String, Array] = {"main": SHORT, "alt": LONG}
	var p := FixedRouteProvider.new(routes, PackedStringArray(["main", "alt"]))
	_assert_all_cells_match(p, _none())
	var extra := PackedInt64Array([1, 2, 3])
	_assert_all_cells_match(p, extra)
	assert_array(p.all_cells(extra)["alt"]).is_equal(LONG)


# --- 7: RouteField = WalkField over the GenMap mask ------------------------------------------

func test_walk_field_costs_equal_route_field_costs() -> void:
	for c: Array in [["hex", ["L#^", "#S^"]], ["hex", ["L##^^", "^^#^^", "^^^#S"]],
			["square", ["S##L", "#..#", "####"]], ["hex", ["S#.^S", "~#~.#", "S##L#"]]]:
		var g := GenMap.from_rows(c[0], c[1])
		var walk := PackedByteArray()
		walk.resize(g.grid.cell_count())
		for cell in g.grid.cells():
			walk[g.grid.index(cell)] = 1 if g.is_walkable(cell) else 0
		var f := RouteField.build(g)
		var w := WalkField.over(g.grid, g.lighthouse, walk, U)
		assert_array(Array(f.cost)).is_equal(Array(w.cost))
		var d := _bfs(g.grid, g.lighthouse, walk)
		for i in d.size():
			var want := RouteField.UNREACHED if d[i] < 0 else d[i] * U
			assert_int(f.cost[i]).override_failure_message("%s cell %d" % [c[1], i]).is_equal(want)
