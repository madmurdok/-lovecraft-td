class_name TwoFrontLayoutTest
extends GdUnitTestSuite
## LT-168 §1 / §4.6 (docs/design/LT-168-two-front-map.md) and LT-185 option C
## (docs/design/LT-185-land-entries.md): the two_front() generator preset. Digests, seed lists
## and counts were computed by running the code (LT-187/S1 probe over seeds 1..30, attempt 0),
## never typed from a report. Each attempt costs ~0.6 s, so the tests use attempt() on a few
## fixed seeds and one generate().
##
## Controls (code revert -> failing test) are described in the LT-187 controls file for the
## verify slice; the main ones:
##  - drop the spine (no ROCK column) -> test_spine_is_rock_except_l,
##    test_networks_meet_only_at_l, test_digests_are_pinned fail.
##  - per-side 5c keep reverted to one global keep -> test_complete_seeds_are_pinned,
##    test_each_side_has_its_own_funnel_and_trunk fail (one side's mesh vanishes: S2).
##  - LT-201: c9_rift_sites back to `steps(c, q) <= 2` (ignores rift_gap) -> test_digests_are_pinned
##    (seed 3 accepted at attempt 5 again), test_rift_gap_moves_the_accept_point_of_seed_3,
##    test_metric_per_side_on_a_generated_map (rift_sites 3) fail.

const T := GenMap.Terrain
const LX := 28
## sha256 of canonical(), attempt 0 (LT-187/S1 probe).
const ATTEMPT0_DIGESTS := {
	2: "8943ed46da59bb5faa55071a0ebb6268d03b3c78afb024763b650970d812ce77",
	3: "26f8895a2c32c7ae4527e488e3b48766d43b817678586233eb3b05e37bfb0991",
	4: "ff7183819bb780dc4286ff68f5a97a539b2b2b97616da029137c84b6e98aa15f",
}
## generate(3): accepted on its first attempt (attempt 0), so its digest is ATTEMPT0_DIGESTS[3]
## (LT-201 rift_gap 2, computed by running the code; before LT-201 it took 5 attempts: C9).
const GENERATE_SEED := 3
const GENERATE_ATTEMPTS := 1
const GENERATE_DIGEST := "26f8895a2c32c7ae4527e488e3b48766d43b817678586233eb3b05e37bfb0991"
## Attempt 0 of seeds 1..10 that lay out completely (no layout error, every drawn entry placed):
## 1 places 3 of 4 entries (S2), 5 stops at S7, 9 at S6.
const COMPLETE_SEEDS: Array[int] = [2, 3, 4, 6, 7, 8, 10]
## Complete attempt-0 layouts the structural tests walk (both sides, 2-7 entries).
const LAYOUT_SEEDS: Array[int] = [2, 3, 12, 20]
## Attempt 0 of seed 20: 3 land entries at text rows 5, 7, 9; the mainland rows are 4..14, so
## the mainland row bands [4, 6], [7, 9], [10, 14] leave the last one without an entry. Row bands
## place one entry per band, so only the candidate-row bands of LT-185 C can give this layout.
## The map also passes the whole metric (LT-186).
const BAND_SEED := 20


func _attempt(s: int, p: MapGenParams = null) -> GenMap:
	return MapGenerator.attempt(MapRng.attempt_seed(s, 0),
		p if p != null else MapGenParams.two_front())


func _complete(m: GenMap) -> bool:
	return m.layout_error == "" and m.entries.size() == m.entries_drawn


func _next_to(m: GenMap, c: Vector2i, kind: int) -> bool:
	for nb in m.grid.neighbours(c):
		if m.kind_at(nb) == kind:
			return true
	return false


# --- digests and determinism (§1.5) ------------------------------------------------------------

func test_digests_are_pinned() -> void:
	for s: int in ATTEMPT0_DIGESTS:
		var m := _attempt(s)
		assert_bool(m.two_front).is_true()
		assert_str(m.digest()).override_failure_message("attempt 0 of seed %d" % s) \
			.is_equal(ATTEMPT0_DIGESTS[s])
	var res := MapGenerator.generate(GENERATE_SEED, MapGenParams.two_front())
	assert_object(res.map).override_failure_message(res.error).is_not_null()
	assert_int(res.attempts).is_equal(GENERATE_ATTEMPTS)
	assert_str(res.map.digest()).is_equal(GENERATE_DIGEST)
	assert_bool(res.report.passed).is_true()
	# One attempt: the accepted map is attempt 0, the same layout ATTEMPT0_DIGESTS pins.
	assert_str(GENERATE_DIGEST).is_equal(ATTEMPT0_DIGESTS[GENERATE_SEED])


## LT-201 §2 A: the accept point of seed 3 moved, not its layout. Attempt 0 fails C9 at the
## pre-LT-201 spacing (rift_gap 3 = the old `steps <= 2` drop) and passes at the default gap 2.
func test_rift_gap_moves_the_accept_point_of_seed_3() -> void:
	var m := _attempt(GENERATE_SEED)
	var p := MapGenParams.two_front()
	assert_int(p.rift_gap).is_equal(2)
	var rep := MapGenerator.check(m, p)
	assert_bool(rep.passed).override_failure_message(str(rep.details)).is_true()
	assert_int(rep.rift_sites).is_greater_equal(p.rift_count_max)
	p.rift_gap = 3
	rep = MapGenerator.check(m, p)
	assert_bool(rep.reasons.has("C9")).override_failure_message(str(rep.details)).is_true()
	assert_int(rep.rift_sites).is_less(p.rift_count_max)


## Same seed -> same map, trunks, funnels and layout error; on a complete layout (20) and on one
## that stops at S7 (5).
func test_same_seed_same_layout() -> void:
	for s: int in [20, 5]:
		var a := _attempt(s)
		var b := _attempt(s)
		assert_str(a.canonical()).is_equal(b.canonical())
		assert_str(a.layout_error).is_equal(b.layout_error)
		assert_array(a.trunk).is_equal(b.trunk)
		assert_str(str(a.trunks)).is_equal(str(b.trunks))
		assert_array(a.funnels).is_equal(b.funnels)
	assert_str(_attempt(5).layout_error).starts_with("S7")


func test_complete_seeds_are_pinned() -> void:
	var got: Array[int] = []
	for s in range(1, 11):
		if _complete(_attempt(s)):
			got.append(s)
	assert_array(got).is_equal(COMPLETE_SEEDS)


# --- §1.1 spine, §1.2 coast water ------------------------------------------------------------

## Every cell of text column Lx = 28 is ROCK except L; L's row is in the middle half
## [h / 4, h - 1 - h / 4] = [4, 13]. Also on an attempt that stopped early (S7, seed 5).
func test_spine_is_rock_except_l() -> void:
	for s: int in LAYOUT_SEEDS + [5]:
		var m := _attempt(s)
		var g := m.grid
		assert_int(m.spine_x()).is_equal(LX)
		var lt := g.text_of(m.lighthouse)
		assert_int(lt.x).override_failure_message("seed %d" % s).is_equal(LX)
		assert_int(lt.y).override_failure_message("seed %d" % s).is_between(4, 13)
		var bad: Array[Vector2i] = []
		for y in m.height:
			var c := g.cell_of_text(LX, y)
			if c != m.lighthouse and m.kind_at(c) != T.ROCK:
				bad.append(Vector2i(LX, y))
		assert_array(bad).override_failure_message("seed %d: spine cells not ROCK" % s).is_empty()


## West of the spine: column 0 has no water; every column 1..27 has a north run and a south run
## of SEA, each 1..3 deep (coast_min..coast_max), and no SEA between them.
func test_coast_water_west_of_the_spine() -> void:
	for s: int in LAYOUT_SEEDS:
		var m := _attempt(s)
		var g := m.grid
		var problems: Array[String] = []
		for x in LX:
			var north := 0
			while m.kind_at(g.cell_of_text(x, north)) == T.SEA:
				north += 1
			var south := 0
			while m.kind_at(g.cell_of_text(x, m.height - 1 - south)) == T.SEA:
				south += 1
			for y in range(north, m.height - south):
				if m.kind_at(g.cell_of_text(x, y)) == T.SEA:
					problems.append("seed %d: SEA inside column %d at row %d" % [s, x, y])
			if x == 0 and north + south > 0:
				problems.append("seed %d: water on the land edge" % s)
			if x > 0 and (north < 1 or north > 3 or south < 1 or south > 3):
				problems.append("seed %d column %d: depths %d / %d" % [s, x, north, south])
		assert_array(problems).is_empty()


# --- §1.1 networks meet only at L ----------------------------------------------------------------

## A walk from a side's entries over walkable cells, never stepping on L, stays on that side:
## the two channel networks meet only at L. Every entry still reaches L.
func test_networks_meet_only_at_l() -> void:
	for s: int in LAYOUT_SEEDS:
		var m := _attempt(s)
		var field := RouteField.build(m)
		for side: int in [-1, 1]:
			var seen := {}
			var stack: Array[Vector2i] = []
			for e in m.entries:
				if m.side_of(e) == side:
					seen[e] = true
					stack.append(e)
			assert_array(stack).override_failure_message("seed %d side %d: no entry" % [s, side]) \
				.is_not_empty()
			var crossed: Array[Vector2i] = []
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				if m.side_of(c) != side:
					crossed.append(m.grid.text_of(c))
				for nb in m.grid.neighbours(c):
					if not seen.has(nb) and nb != m.lighthouse and m.is_walkable(nb):
						seen[nb] = true
						stack.append(nb)
			assert_array(crossed).override_failure_message("seed %d side %d crosses" % [s, side]) \
				.is_empty()
		for e in m.entries:
			assert_bool(field.reaches(e)).override_failure_message("seed %d entry %s" % [s, e]) \
				.is_true()


# --- §1.2 / §1.4 step 7: terminals -------------------------------------------------------------

## Land entries on text column 0, not next to the coast water; sea entries east of the spine next
## to SEA; 1..4 per side; entries in ascending grid.index; entries_drawn = all of them.
func test_entries_per_side() -> void:
	for s: int in LAYOUT_SEEDS:
		var m := _attempt(s)
		var g := m.grid
		var count := {-1: 0, 1: 0}
		for i in m.entries.size():
			var e := m.entries[i]
			var t := g.text_of(e)
			var tag := "seed %d entry %s" % [s, t]
			count[m.side_of(e)] += 1
			if m.side_of(e) < 0:
				assert_int(t.x).override_failure_message(tag).is_equal(0)
				assert_bool(_next_to(m, e, T.SEA)).override_failure_message(tag).is_false()
			else:
				assert_int(t.x).override_failure_message(tag).is_greater(LX)
				assert_bool(_next_to(m, e, T.SEA)).override_failure_message(tag).is_true()
			if i > 0:
				assert_int(g.index(e)).override_failure_message(tag) \
					.is_greater(g.index(m.entries[i - 1]))
		assert_int(m.entries.size()).is_equal(m.entries_drawn)
		for side: int in [-1, 1]:
			assert_int(count[side]).override_failure_message("seed %d side %d" % [s, side]) \
				.is_between(1, 4)


## LT-185 C: the land bands split the candidate rows, not the mainland rows. Seed 20 places all 3
## drawn land entries, yet the mainland row band [10, 14] holds none of them (see BAND_SEED).
func test_land_entries_band_over_candidate_rows() -> void:
	var m := _attempt(BAND_SEED)
	var g := m.grid
	assert_bool(_complete(m)).is_true()
	var top := m.height
	var bottom := -1
	for y in m.height:
		if not _next_to(m, g.cell_of_text(0, y), T.SEA):
			top = mini(top, y)
			bottom = y
	assert_int(top).is_equal(4)
	assert_int(bottom).is_equal(14)
	var land_rows: Array[int] = []
	for e in m.entries:
		if m.side_of(e) < 0:
			land_rows.append(g.text_of(e).y)
	assert_array(land_rows).is_equal([5, 7, 9])
	var k := land_rows.size()
	var rows := bottom - top + 1
	var empty_bands := 0
	for b in k:
		@warning_ignore("integer_division")
		var lo := top + b * rows / k
		@warning_ignore("integer_division")
		var hi := top + (b + 1) * rows / k - 1
		if land_rows.filter(func(y: int) -> bool: return y >= lo and y <= hi).is_empty():
			empty_bands += 1
	assert_int(empty_bands).is_equal(1)


# --- §1.4 steps 8-10: required network per side ------------------------------------------------

## Each side has its own funnel and trunk, west first: funnels[i] and trunks[i] lie on side
## [-1, 1][i] (L aside), and both sides keep their mesh (per-side 5c).
func test_each_side_has_its_own_funnel_and_trunk() -> void:
	for s: int in LAYOUT_SEEDS:
		var m := _attempt(s)
		assert_int(m.funnels.size()).override_failure_message("seed %d" % s).is_equal(2)
		assert_int(m.trunks.size()).override_failure_message("seed %d" % s).is_equal(2)
		for i in 2:
			var side: int = [-1, 1][i]
			assert_int(m.side_of(m.funnels[i])).override_failure_message("seed %d" % s) \
				.is_equal(side)
			var trunk: Array = m.trunks[i]
			assert_array(trunk).is_not_empty()
			for c: Vector2i in trunk:
				if c != m.lighthouse:
					assert_int(m.side_of(c)).override_failure_message("seed %d trunk %d %s"
						% [s, i, m.grid.text_of(c)]).is_equal(side)


# --- §1.3 sinking ------------------------------------------------------------------------------

## The sink draws are unconditional (one per eligible island, whatever sink_pct): at sink_pct 0,
## 60 and 100 the walkable cells, entries and the route field are identical; the only changes are
## ISLAND -> SEA at text x >= Lx + sink_from (L's x from the map, sink_from from the params), whole islands at a time, and what drowns at 60
## also drowns at 100. Something drowns at 100 on every seed here.
func test_sinking_keeps_the_route_field() -> void:
	for s: int in [2, 3]:
		var p0 := MapGenParams.two_front()
		p0.sink_pct = 0
		var p100 := MapGenParams.two_front()
		p100.sink_pct = 100
		var m0 := _attempt(s, p0)
		var m60 := _attempt(s)
		var m100 := _attempt(s, p100)
		var g := m0.grid
		var f0 := RouteField.build(m0)
		var drowned := {60: {}, 100: {}}
		var problems: Array[String] = []
		for pair: Array in [[60, m60], [100, m100]]:
			var mm: GenMap = pair[1]
			assert_array(mm.entries).is_equal(m0.entries)
			assert_bool(RouteField.build(mm).cost == f0.cost).override_failure_message(
				"seed %d pct %d: route field differs" % [s, pair[0]]).is_true()
			for c in g.cells():
				if mm.is_walkable(c) != m0.is_walkable(c):
					problems.append("seed %d pct %d: walkable differs at %s" % [s, pair[0], c])
				if mm.kind_at(c) == m0.kind_at(c):
					continue
				if m0.kind_at(c) != T.ISLAND or mm.kind_at(c) != T.SEA \
						or g.text_of(c).x < m0.spine_x() + p0.sink_from:
					problems.append("seed %d pct %d: %s %d -> %d" % [s, pair[0], g.text_of(c),
						m0.kind_at(c), mm.kind_at(c)])
				drowned[pair[0]][c] = true
		for c: Vector2i in drowned[60]:
			if not drowned[100].has(c):
				problems.append("seed %d: %s drowns at 60, not at 100" % [s, c])
		assert_int(drowned[100].size()).override_failure_message("seed %d" % s).is_greater(0)
		# whole islands: no drowned cell touches an ISLAND cell of the sink-0 map that stayed
		for c: Vector2i in drowned[100]:
			for nb in g.neighbours(c):
				if m0.kind_at(nb) == T.ISLAND and not drowned[100].has(nb):
					problems.append("seed %d: island at %s drowned in part" % [s, g.text_of(c)])
		assert_array(problems).is_empty()


# --- LT-186 metric on a generated map ---------------------------------------------------------

## Seed 20 attempt 0 passes the whole metric. Per side: route sides follow the entries, C3 has
## its own last shared segment per side (different cells, each on its own side, so one C3 over
## all routes would fail), the scalar C3 stays n/a, C8 is recomputed from the side lengths.
func test_metric_per_side_on_a_generated_map() -> void:
	var m := _attempt(BAND_SEED)
	var p := MapGenParams.two_front()
	var rep := MapGenerator.check(m, p)
	assert_bool(rep.passed).override_failure_message(str(rep.details)).is_true()
	var sides: Array[int] = []
	for e in m.entries:
		sides.append(m.side_of(e))
	assert_array(rep.sides).is_equal(sides)
	assert_int(rep.shared_share_pct).is_equal(-1)
	assert_int(rep.side_shared_share_pct.size()).is_equal(2)
	assert_int(rep.side_last_shared.size()).is_equal(2)
	for i in 2:
		assert_that(rep.side_last_shared[i]).is_not_equal(GenMap.NO_CELL)
		assert_int(m.side_of(rep.side_last_shared[i])).is_equal([-1, 1][i])
	# Pinned from the LT-187/S3 probe (route lengths, sides, C9, centre overlap of this map).
	assert_array(rep.lengths).is_equal([38, 36, 36, 37, 35])
	assert_array(rep.sides).is_equal([1, -1, -1, -1, 1])
	# C8 from its §4.2 definition, by hand: the longest route of one side over the shortest of
	# the other, rounded up, the larger of the two. West [36, 36, 37], east [38, 35]:
	# ceil(37 * 100 / 35) = 106, ceil(38 * 100 / 36) = 106.
	assert_int(rep.c8_ratio_pct).is_equal(106)
	assert_int(rep.c8_ratio_pct).is_less_equal(p.c4_ratio_pct)
	assert_int(rep.rift_sites).is_equal(4)  # LT-201 gap 2 (rerun of the code)
	assert_int(rep.centre_overlap).is_equal(7)
	# The pre-LT-201 spacing (rift_gap 3 = the old `steps <= 2` drop) gives the old pin, 3.
	p.rift_gap = 3
	assert_int(ChokepointMetric.c9_rift_sites(m, RouteField.build(m), p)).is_equal(3)


## §1.3 whole islands: only an island lying wholly at text x >= Lx + sink_from gets a draw and
## may drown; one straddling the band edge never does. Fixture (hex 57 x 18, L at x 28): eight
## straddling islands, text rows 1, 3 .. 15 from x = b - 1 to the east edge (mean b + 7.5, so
## without the whole-island rule each drowns at sink_pct 100 with ~50 %), and one single-cell
## island at the east edge of row 17 (row 16 is sea, so it is its own island, wholly inside: it
## drowns at 100 whatever the draw).
## Control: dropping the `x < b` check in MapGenerator._sink drowns straddlers on this rng
## seed: the straddlers of rows 7, 11, 13, 15 drown (LT-187/S3: checked by applying the revert).
func test_sinking_spares_islands_straddling_the_band_edge() -> void:
	var p := MapGenParams.two_front()
	p.sink_pct = 100
	var w := p.width
	var b := p.spine_x() + p.sink_from
	var rows: Array = []
	for y in 18:
		var row := ""
		for x in w:
			if y == 0 and x == p.spine_x():
				row += "L"
			elif y % 2 == 1 and y < 16 and x >= b - 1:
				row += "."
			elif y == 17 and x == w - 1:
				row += "."
			else:
				row += "~"
		rows.append(row)
	var m := GenMap.from_rows("hex", rows)
	m.two_front = true
	assert_int(m.spine_x() + p.sink_from).is_equal(b)
	var g := m.grid
	var touch := MapGenerator._touch_table(SegmentGraph.neighbour_table(g))
	MapGenerator._sink(m, MapRng.new(1), p, touch)
	var problems: Array[String] = []
	for c in g.cells():
		var t := g.text_of(c)
		var was_island := (t.y % 2 == 1 and t.y < 16 and t.x >= b - 1) or (t.y == 17 and t.x == w - 1)
		if not was_island:
			continue
		var want := T.SEA if t.y == 17 else T.ISLAND
		if m.kind_at(c) != want:
			problems.append("%s: %d, want %d" % [t, m.kind_at(c), want])
	assert_array(problems).is_empty()
