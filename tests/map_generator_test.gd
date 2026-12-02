class_name MapGeneratorTest
extends GdUnitTestSuite
## LT-130 §8 (docs/design/LT-130-p1-generator.md §2, §3, §8, §9 Q1, §10): the P1 generator,
## its RNG, its output struct and its params. Digest pins were computed by running the code once
## (LT-130/S21 probe), never typed from a report. No timing here (the report tool measures it).
##
## Controls (code revert -> failing test), described for the verify slice:
##  T1: MapRng seeds its RandomNumberGenerator from a static call counter instead of the seed
##      -> test_digests_are_pinned fails.
##  T2: MapRng.attempt_seed ignores map_seed (returns `attempt`)
##      -> test_seed_matters fails (one digest for all 20 seeds).
##  T8: generate returns the last attempt's map when the cap is hit
##      -> test_impossible_params_hit_the_cap fails (map not null).
##  LT-201 C5: "rift_gap" dropped from MapGenParams.KEYS -> test_rift_gap_round_trips_and_is_at_
##      least_1 fails (unknown key).
##  LT-201 C6: the `rift_gap < 1` check removed -> the same test fails (gap 0 accepted).

## sha256 of canonical(), p1_small, computed by running the code (LT-141/S22, rules R1-R5 of
## §8.2 and the Q-C3 / Q-C4 thresholds), never typed. GENERATE seed 2 passes on attempt 0 (its
## generate digest is its attempt-0 digest); seeds 12 and 24 need retries, so the retry path
## stays pinned.
const ATTEMPT0_DIGESTS := {
	1: "fa4f7398f383f84a4e91ae1cf03c8d5c93090bcae3f8003f92503d6ea164141d",
	2: "d0a8eeb7c26972796f7d95bb36421f6da8b896adf55262da432a7980d2cbf57e",
	3: "97daf2384f19e95f514a9b1674ad0986406cfd6a128f8791c38c0c7ceeed2ab7",
}
const GENERATE_DIGESTS := {
	2: "d0a8eeb7c26972796f7d95bb36421f6da8b896adf55262da432a7980d2cbf57e",
	12: "c7e21133b5ae5a6ad9472b1008df2e1f1cbff6465856e0892c7ca9d9b7dd2d22",
	24: "5ae05525baedfc51b5856287cecd3322bb76ac4416baa01c2a5e9180076b2b1d",
}
## Attempts generate needed for the GENERATE seeds (same run). A metric-only change (e.g.
## choke_e) can keep the accepted map's digest but move the attempt count (LT-130/S26 F2).
const GENERATE_ATTEMPTS := {2: 1, 12: 3, 24: 4}
## Chokepoint segments per route of the accepted map (same run; LT-141 §2.1). The metric
## thresholds (choke_k, choke_e) change these even when the map and the attempt count stay the same.
const GENERATE_CHOKES := {2: [4], 12: [5], 24: [4]}
const T := GenMap.Terrain
## Structure test: attempt 0 of seeds 1..STRUCT_SEEDS, for p1_small and p1_large each.
const STRUCT_SEEDS := 25


# --- T1 / T2 determinism ---------------------------------------------------------------------

func test_same_seed_same_map() -> void:
	var p := MapGenParams.p1_small()
	var a := MapGenerator.generate(4, p)
	var b := MapGenerator.generate(4, p)
	assert_object(a.map).is_not_null()
	assert_str(a.map.digest()).is_equal(b.map.digest())
	assert_int(a.attempts).is_equal(b.attempts)


func test_digests_are_pinned() -> void:
	var p := MapGenParams.p1_small()
	for s: int in ATTEMPT0_DIGESTS:
		var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
		assert_str(m.digest()).override_failure_message("attempt 0 of seed %d" % s) \
			.is_equal(ATTEMPT0_DIGESTS[s])
	for s: int in GENERATE_DIGESTS:
		var res := MapGenerator.generate(s, p)
		assert_object(res.map).is_not_null()
		assert_str(res.map.digest()).override_failure_message("generate seed %d" % s) \
			.is_equal(GENERATE_DIGESTS[s])
		assert_bool(res.report.passed).is_true()
		assert_int(res.attempts).override_failure_message("attempts of seed %d" % s) \
			.is_equal(GENERATE_ATTEMPTS[s])
		var chokes := []
		for c in res.report.chokepoints:
			chokes.append(c.size())
		assert_array(chokes).override_failure_message("chokepoints of seed %d: %s" % [s, chokes]) \
			.is_equal(GENERATE_CHOKES[s])
		assert_int(res.rejects.size()).is_equal(res.attempts - 1)
		# an accepted map: every entry reaches L (no S1)
		var f := RouteField.build(res.map)
		for e in res.map.entries:
			assert_bool(f.reaches(e)).is_true()


func test_seed_matters() -> void:
	var p := MapGenParams.p1_small()
	var seen := {}
	for s in range(1, 21):
		seen[MapGenerator.attempt(MapRng.attempt_seed(s, 0), p).digest()] = true
	assert_int(seen.size()).is_greater_equal(19)


func test_attempt_seed_formula() -> void:
	assert_int(MapRng.attempt_seed(7, 3)).is_equal(7003)
	assert_int(MapRng.attempt_seed(0, 0)).is_equal(0)


## A choice with one candidate draws nothing (§3), so it does not shift the next draw.
func test_pick_of_one_draws_nothing() -> void:
	var a := MapRng.new(42)
	var b := MapRng.new(42)
	assert_int(a.pick(1)).is_equal(0)
	assert_int(a.pick(0)).is_equal(0)
	assert_int(a.randi_range(0, 1 << 30)).is_equal(b.randi_range(0, 1 << 30))


# --- T8 reject path ----------------------------------------------------------------------------

func test_impossible_params_hit_the_cap() -> void:
	var parsed := MapGenParams.from_dict({"c1_m": 99, "attempt_cap": 5})
	assert_array(parsed["errors"]).is_empty()
	var res := MapGenerator.generate(1, parsed["params"])
	assert_object(res.map).is_null()
	assert_int(res.attempts).is_equal(5)
	assert_int(res.rejects.size()).is_equal(5)
	var with_c1 := 0
	for r in res.rejects:
		# a metric reject lists C1 (M = 99 is unreachable); a structural one (S1-S6) skips the metric
		assert_bool(r.has("C1") or r[0].begins_with("S")) \
			.override_failure_message("reject %s" % r).is_true()
		if r.has("C1"):
			with_c1 += 1
	assert_int(with_c1).is_greater(0)
	assert_str(res.error).starts_with("attempt cap 5 reached (seed 1)")
	assert_object(res.report).is_not_null()


func test_params_failing_check_are_refused() -> void:
	var p := MapGenParams.p1_small()
	p.attempt_cap = 5000
	var res := MapGenerator.generate(1, p)
	assert_object(res.map).is_null()
	assert_int(res.attempts).is_equal(0)
	assert_str(res.error).starts_with("params:")


# --- structure ---------------------------------------------------------------------------------

func test_structure_of_attempts() -> void:
	var problems: Array[String] = []
	var pockets := 0
	var complete := 0
	for p: MapGenParams in [MapGenParams.p1_small(), MapGenParams.p1_large()]:
		for s in range(1, STRUCT_SEEDS + 1):
			var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
			pockets += m.pockets.size()
			if m.layout_error == "" and m.entries.size() == m.entries_drawn:
				complete += 1
			var tag := "%dx%d seed %d: " % [p.width, p.height, s]
			for msg in _structure_problems(m, p):
				problems.append(tag + msg)
	# the pocket checks saw real pockets: a completed layout has >= pockets_min (1) of them
	assert_int(complete).is_greater(0)
	assert_int(pockets).is_greater_equal(complete)
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()


func _structure_problems(m: GenMap, p: MapGenParams) -> Array[String]:
	var out: Array[String] = []
	var g := m.grid
	var lights := 0
	var entry_cells := 0
	for row in m.rows():
		lights += row.count("L")
		entry_cells += row.count("S")
	if lights != 1 or m.kind_at(m.lighthouse) != T.LIGHTHOUSE:
		out.append("%d lighthouses" % lights)
	if entry_cells != m.entries.size() or m.entries.size() > m.entries_drawn \
			or m.entries_drawn < p.entries_min or m.entries_drawn > p.entries_max:
		out.append("entries %d of %d drawn, %d S cells" % [m.entries.size(), m.entries_drawn,
			entry_cells])
	for e in m.entries:
		var by_sea := false
		for n in g.neighbours(e):
			by_sea = by_sea or m.kind_at(n) == T.SEA
		if not by_sea:
			out.append("entry %s not next to the sea" % g.text_of(e))
	var in_pocket := {}
	for pocket: Array in m.pockets:
		for c: Vector2i in pocket:
			in_pocket[c] = true
	for pocket: Array in m.pockets:
		out.append_array(_pocket_problems(m, p, pocket, in_pocket))
	return out


## A pocket is a dead-end spur: 2-6 CHANNEL cells in a chain; cell i > 0 touches only its chain
## neighbours; the first cell opens on the network through a mouth whose walkable non-pocket
## cells are pairwise adjacent (S20: touching both flanks would make it a through cell).
func _pocket_problems(m: GenMap, p: MapGenParams, pocket: Array, in_pocket: Dictionary) \
		-> Array[String]:
	var out: Array[String] = []
	var g := m.grid
	var name := "pocket at %s" % g.text_of(pocket[0])
	if pocket.size() < p.pocket_len_min or pocket.size() > p.pocket_len_max:
		out.append("%s has %d cells" % [name, pocket.size()])
	for i in pocket.size():
		var c: Vector2i = pocket[i]
		if m.kind_at(c) != T.CHANNEL:
			out.append("%s cell %d not CHANNEL" % [name, i])
		var walk: Array[Vector2i] = []
		for n in g.neighbours(c):
			if m.is_walkable(n):
				walk.append(n)
		if i == 0:
			var mouth: Array[Vector2i] = []
			for n in walk:
				if not in_pocket.has(n):
					mouth.append(n)
			if mouth.is_empty():
				out.append("%s has no mouth" % name)
			for a in mouth:
				for b in mouth:
					if g.steps(a, b) > 1:
						out.append("%s bridges %s and %s" % [name, g.text_of(a), g.text_of(b)])
			continue
		var want: Array[Vector2i] = [pocket[i - 1]]
		if i + 1 < pocket.size():
			want.append(pocket[i + 1])
		if walk.size() != want.size() or not want.all(func(x: Vector2i) -> bool: return walk.has(x)):
			out.append("%s cell %d touches %s" % [name, i, walk])
	return out


# --- island generator structure (LT-141 §1.3, §6) ----------------------------------------------

## Attempt 0 of seeds 1..STRUCT_SEEDS_ISLAND of p1_small that lay out completely (no layout
## error, every drawn entry placed), found by running the code (LT-141/S22; seeds 7 hex and 5
## square stop at S5). The layout is the
## same at every share (the draw sequence does not depend on it up to step 10). Pinning the
## list also pins the square corner-touch rule: without it the square mesh splits and the
## layouts reject S1 / S2.
const COMPLETE_SEEDS := {
	"hex": [1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20],
	"square": [1, 2, 3, 4, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20],
}
const STRUCT_SEEDS_ISLAND := 20
const SHARES := [0, 50, 100]


func _island_params(kind: String, share: int) -> MapGenParams:
	var p := MapGenParams.p1_small()
	p.grid_kind = kind
	p.rock_share_pct = share
	return p


func _island_attempt(kind: String, seed_value: int, share: int) -> GenMap:
	return MapGenerator.attempt(MapRng.attempt_seed(seed_value, 0), _island_params(kind, share))


func _complete(m: GenMap) -> bool:
	return m.layout_error == "" and m.entries.size() == m.entries_drawn


## Which seeds of 1..STRUCT_SEEDS_ISLAND lay out completely, per grid kind.
func test_complete_layouts_are_pinned() -> void:
	for kind: String in COMPLETE_SEEDS:
		var got: Array[int] = []
		for s in range(1, STRUCT_SEEDS_ISLAND + 1):
			if _complete(_island_attempt(kind, s, 50)):
				got.append(s)
		assert_array(got).override_failure_message(kind).is_equal(COMPLETE_SEEDS[kind])


## Hex touch = the 6 neighbours; square touch = the 4 neighbours plus the 4 diagonal (corner)
## cells, so two islands can never meet at a corner (S12, step 5a).
func test_touch_table_adds_square_corners_only() -> void:
	for kind: String in ["hex", "square"]:
		var g := GridFactory.make(kind, 8, 8)
		var adj := SegmentGraph.neighbour_table(g)
		var touch := MapGenerator._touch_table(adj)
		var c := g.index(g.cell_of_text(3, 4))
		assert_int(touch[c].size()).override_failure_message(kind) \
			.is_equal(8 if kind == "square" else 6)
		for j in adj[c]:
			assert_bool(touch[c].has(j)).is_true()
	var sq := GridFactory.make("square", 8, 8)
	var sq_touch := MapGenerator._touch_table(SegmentGraph.neighbour_table(sq))
	var diag := sq.index(sq.cell_of_text(4, 5))
	assert_bool(sq_touch[sq.index(sq.cell_of_text(3, 4))].has(diag)).is_true()


## Thin, one connected network, islands never adjacent and sized [island_min, island_max], every
## route entering the trunk at F, at every share on hex and square.
func test_island_structure_hex_and_square_at_shares() -> void:
	var problems: Array[String] = []
	for kind: String in COMPLETE_SEEDS:
		for s: int in COMPLETE_SEEDS[kind]:
			for share: int in SHARES:
				var p := _island_params(kind, share)
				var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
				var tag := "%s seed %d share %d: " % [kind, s, share]
				if not _complete(m):
					problems.append(tag + "layout incomplete: " + m.layout_error)
					continue
				for msg in _island_problems(m, p):
					problems.append(tag + msg)
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()


func _island_problems(m: GenMap, p: MapGenParams) -> Array[String]:
	var out: Array[String] = []
	var g := m.grid
	# thin: no walkable cell with two linked neighbours
	var thick := SegmentGraph.thin_violations(m)
	if not thick.is_empty():
		out.append("%d thin violations, first %s" % [thick.size(), g.text_of(thick[0])])
	# one connected network: every walkable cell reaches L
	var field := RouteField.build(m)
	var cut_off := 0
	for c in g.cells():
		if m.is_walkable(c) and not field.reaches(c):
			cut_off += 1
	if cut_off > 0:
		out.append("%d walkable cells cannot reach L" % cut_off)
	out.append_array(_island_shape_problems(m, p))
	out.append_array(_trunk_problems(m, field))
	return out


## Islands: an island is a component of ISLAND cells under the touch relation (neighbours; on
## square also corner cells), so two islands that touched would merge into one oversized
## component. Those clear of the C7 zone (step 11 turns island cells there to ROCK) have
## island_min..island_max cells.
func _island_shape_problems(m: GenMap, p: MapGenParams) -> Array[String]:
	var out: Array[String] = []
	var g := m.grid
	var square := p.grid_kind == "square"
	var seen := {}  # lookup only
	for c in g.cells():
		if m.kind_at(c) != T.ISLAND or seen.has(c):
			continue
		var queue: Array[Vector2i] = [c]
		seen[c] = true
		var head := 0
		var is_clear := true
		while head < queue.size():
			var cur := queue[head]
			head += 1
			var t := g.text_of(cur)
			is_clear = is_clear and t.y > p.c7_hud_rows \
				and g.steps(cur, m.lighthouse) > p.c7_l_cover + 1
			var near: Array[Vector2i] = g.neighbours(cur).duplicate()
			if square:
				for d: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1),
						Vector2i(1, 1)]:
					var o := g.cell_of_text(t.x + d.x, t.y + d.y)
					if g.contains(o):
						near.append(o)
			for nb in near:
				if m.kind_at(nb) == T.ISLAND and not seen.has(nb):
					seen[nb] = true
					queue.append(nb)
		if is_clear and (queue.size() < p.island_min or queue.size() > p.island_max):
			out.append("island of %d cells at %s outside [%d, %d]" % [queue.size(),
				g.text_of(c), p.island_min, p.island_max])
	return out


## Every route enters the trunk at F: its first trunk cell is the trunk's last cell, entered
## from a cell next to F's marker cell.
func _trunk_problems(m: GenMap, field: RouteField) -> Array[String]:
	var out: Array[String] = []
	var g := m.grid
	if m.trunk.is_empty() or m.funnel == GenMap.NO_CELL or not m.is_walkable(m.funnel) \
			or g.steps(m.funnel, m.trunk.back()) != 1:
		out.append("no trunk, or funnel %s not next to its end" % [m.funnel])
		return out
	for e in m.entries:
		var r := field.route(e)
		var at := -1
		for i in r.size():
			if m.trunk.has(r[i]):
				at = i
				break
		if at < 1 or r[at] != m.trunk.back() or g.steps(r[at - 1], m.funnel) > 1:
			out.append("route from %s does not enter the trunk at F" % g.text_of(e))
	return out


## Pockets: the drawn count is exact at every share (pruning removes every other dead end), the
## pocket cells are the same at every share, and the dead-end segments of the final network are
## exactly the pockets. Loops: every corridor has one (>= one required loop per entry) and at
## every share each route has a segment that is not a bridge (a finite detour, Q2).
@warning_ignore("integer_division")
func test_pockets_exact_and_every_route_has_a_loop() -> void:
	var problems: Array[String] = []
	for kind: String in COMPLETE_SEEDS:
		for s: int in COMPLETE_SEEDS[kind]:
			var base: GenMap = null
			for share: int in SHARES:
				var p := _island_params(kind, share)
				var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
				var tag := "%s seed %d share %d: " % [kind, s, share]
				if base == null:
					base = m
				if m.pockets.size() < p.pockets_min or m.pockets.size() > p.pockets_max:
					problems.append(tag + "%d pockets" % m.pockets.size())
				if m.pockets != base.pockets:
					problems.append(tag + "pocket cells differ from share 0")
				var sg := SegmentGraph.build(m)
				var open := PackedByteArray()
				open.resize(sg.segments.size())
				open.fill(1)
				var bridge := sg.bridges(open)
				var stubs := 0
				for k in sg.segments.size():
					stubs += 1 if sg.segments[k].stub else 0
				if stubs != m.pockets.size():
					problems.append(tag + "%d dead-end segments for %d pockets" % [stubs,
						m.pockets.size()])
				if m.links.size() % 2 != 0 or m.links.size() / 2 < m.entries.size():
					problems.append(tag + "%d required loops for %d entries"
						% [m.links.size() / 2, m.entries.size()])
				var field := RouteField.build(m)
				for e in m.entries:
					var free := 0
					for k in ChokepointMetric.route_segments(sg, field.route(e)):
						free += 1 - bridge[k]
					if free == 0:
						problems.append(tag + "route from %s is a chain of bridges"
							% m.grid.text_of(e))
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()


## Segment ids of the share-0 network that are not fully walkable in `m`. The share-0 map has
## the whole optional network except the funnel zone and pruned stubs, so its segments are the
## ids the share closes from. Segment cells are closed whole, so the id set (not the cell set:
## `_trim_corners` may keep a different node-corner cell) is what nests (design note §6 control 4).
func _closed_ids(graph0: SegmentGraph, m: GenMap) -> Dictionary:
	var out := {}
	for s in graph0.segments:
		for c in s.cells:
			if not m.is_walkable(c):
				out[s.id] = true
				break
	return out


## The share draw is one `randi_range(1, 100)` per optional segment whatever the share, so the
## closed ids at a lower share are a subset of those at a higher share, per seed. Share 0 closes
## no optional segment (the share-0 network is the reference: nothing of it is closed) and
## share 100 leaves exactly Rq open; in between, more closes as the share grows.
func test_closed_segments_nest_across_shares() -> void:
	var problems: Array[String] = []
	var closed_at := {0: 0, 25: 0, 50: 0, 75: 0, 100: 0}
	for kind: String in COMPLETE_SEEDS:
		for s: int in COMPLETE_SEEDS[kind]:
			var m0 := _island_attempt(kind, s, 0)
			var graph0 := SegmentGraph.build(m0)
			var previous := {}
			var prev_share := 0
			for share: int in [0, 25, 50, 75, 100]:
				var m := m0 if share == 0 else _island_attempt(kind, s, share)
				var ids := _closed_ids(graph0, m)
				closed_at[share] += ids.size()
				for id: int in previous:
					if not ids.has(id):
						problems.append("%s seed %d: segment %d closed at share %d, open at %d"
							% [kind, s, id, prev_share, share])
				previous = ids
				prev_share = share
				if share == 100:
					problems.append_array(_exactly_rq(kind, s, graph0, m))
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()
	assert_int(closed_at[0]).is_equal(0)
	assert_int(closed_at[25]).is_greater(0)
	assert_int(closed_at[50]).is_greater(closed_at[25])
	assert_int(closed_at[100]).is_greater(closed_at[50])


## Share 100 leaves exactly Rq open: every walkable cell is on Rq (GenMap.required), a share-0
## segment is closed iff some cell of it is off Rq (node-corner cells are trimmed after closing,
## so cells are not compared, only whole segments).
func _exactly_rq(kind: String, s: int, graph0: SegmentGraph, m: GenMap) -> Array[String]:
	var out: Array[String] = []
	var g := m.grid
	for c in g.cells():
		if m.is_walkable(c) and m.required[g.index(c)] != 1:
			out.append("%s seed %d: walkable %s outside Rq at share 100" % [kind, s, g.text_of(c)])
	var closed := _closed_ids(graph0, m)
	for seg in graph0.segments:
		var on_rq := seg.cells.all(func(c: Vector2i) -> bool: return m.required[g.index(c)] == 1)
		if on_rq == closed.has(seg.id):
			out.append("%s seed %d: segment %d %s at share 100" % [kind, s, seg.id,
				"closed but on Rq" if on_rq else "open but off Rq"])
	return out


# --- params (§9 Q1, §10 items 8 and 13) --------------------------------------------------------

func test_presets() -> void:
	var small := MapGenParams.p1_small()
	assert_str(small.grid_kind).is_equal("hex")
	assert_int(small.width).is_equal(24)
	assert_int(small.height).is_equal(16)
	assert_int(small.entries_min).is_equal(1)
	assert_int(small.entries_max).is_equal(3)
	assert_array(small.check()).is_empty()
	var large := MapGenParams.p1_large()
	assert_str(large.grid_kind).is_equal("hex")
	assert_int(large.width).is_equal(32)
	assert_int(large.height).is_equal(18)
	assert_int(large.entries_min).is_equal(1)
	assert_int(large.entries_max).is_equal(4)
	assert_array(large.check()).is_empty()


## Owner: "p1_large 32x18" is the default preset (LT-130 §10). generate() without params must
## build the same map as generate() with p1_large (LT-130/S26 F1).
func test_default_preset_is_p1_large() -> void:
	var d := MapGenParams.default_preset()
	assert_int(d.width).is_equal(32)
	assert_int(d.height).is_equal(18)
	assert_int(d.entries_max).is_equal(4)
	var implicit := MapGenerator.generate(1)
	var explicit := MapGenerator.generate(1, MapGenParams.p1_large())
	assert_object(implicit.map).is_not_null()
	assert_str(implicit.map.digest()).is_equal(explicit.map.digest())


func test_from_dict_applies_keys_over_the_base() -> void:
	var parsed := MapGenParams.from_dict({"loops_max": 1, "tower_range": 2, "c5_d": 5.0},
		MapGenParams.p1_large())
	assert_array(parsed["errors"]).is_empty()
	var p: MapGenParams = parsed["params"]
	assert_int(p.width).is_equal(32)  # from the base
	assert_int(p.loops_max).is_equal(1)
	assert_float(p.tower_range).is_equal(2.0)  # JSON int for a float knob
	assert_int(p.c5_d).is_equal(5)  # JSON int-valued float for an int knob
	assert_array(p.to_dict().keys()).is_equal(Array(MapGenParams.KEYS))


func test_from_dict_rejects_unknown_keys_and_wrong_types() -> void:
	for d: Dictionary in [{"nope": 1}, {"width": "wide"}, {"grid_kind": 3}, {"c1_m": 2.5},
			{"tower_range": "far"}]:
		var parsed := MapGenParams.from_dict(d)
		assert_object(parsed["params"]).override_failure_message(str(d)).is_null()
		assert_array(parsed["errors"]).override_failure_message(str(d)).is_not_empty()
	var unknown: PackedStringArray = MapGenParams.from_dict({"nope": 1})["errors"]
	assert_str(unknown[0]).contains("nope")


## One violation per check() rule (S20 F4 / F5); each names the knob it rejects.
func test_check_bounds() -> void:
	var cases := {
		"attempt_cap": {"attempt_cap": 1001},
		"sea_max": {"sea_max": 19},
		"route_jitter_pct": {"route_jitter_pct": -1},
		"c4_lmin": {"c4_lmin": 53},
		"c7_hud_rows": {"c7_hud_rows": 16},
		"choke_k": {"choke_k": -1},
		"grid_kind": {"grid_kind": "tri"},
		"entries": {"entries_min": 3, "entries_max": 2},
	}
	for knob: String in cases:
		var parsed := MapGenParams.from_dict(cases[knob])
		var errors: PackedStringArray = parsed["errors"]
		assert_object(parsed["params"]).override_failure_message(knob).is_null()
		assert_str("; ".join(errors)).override_failure_message(knob + ": " + str(errors)) \
			.contains(knob)


func test_check_edges_are_accepted() -> void:
	for d: Dictionary in [{"attempt_cap": 1000}, {"sea_max": 18}, {"route_jitter_pct": 0},
			{"c4_lmin": 52}, {"c7_hud_rows": 15}, {"choke_k": 0}]:
		var parsed := MapGenParams.from_dict(d)
		assert_array(parsed["errors"]).override_failure_message(str(d)).is_empty()


## LT-201: rift_gap (default 2 on every preset) is a KEYS knob: from_dict sets it, to_dict
## lists it, and the dict of one params object rebuilds it. check() refuses a gap below 1 (0 would
## let two sites share a cell); a negative one also hits the NON_NEGATIVE rule.
func test_rift_gap_round_trips_and_is_at_least_1() -> void:
	for p: MapGenParams in [MapGenParams.new(), MapGenParams.p1_small(), MapGenParams.p1_large(),
			MapGenParams.two_front()]:
		assert_int(p.rift_gap).is_equal(2)
	var parsed := MapGenParams.from_dict({"rift_gap": 5}, MapGenParams.two_front())
	assert_array(parsed["errors"]).is_empty()
	var p: MapGenParams = parsed["params"]
	assert_int(p.rift_gap).is_equal(5)
	assert_int(p.to_dict()["rift_gap"]).is_equal(5)
	var again: MapGenParams = MapGenParams.from_dict(p.to_dict())["params"]
	assert_int(again.rift_gap).is_equal(5)
	assert_array(MapGenParams.from_dict({"rift_gap": 1})["errors"]).is_empty()
	for bad: int in [0, -1, -7]:
		var r := MapGenParams.from_dict({"rift_gap": bad})
		var errors: PackedStringArray = r["errors"]
		assert_object(r["params"]).override_failure_message(str(bad)).is_null()
		assert_bool(errors.has("rift_gap: at least 1")).override_failure_message(str(errors)).is_true()
		assert_bool(errors.has("rift_gap: at least 0")).override_failure_message(str(errors)) \
			.is_equal(bad < 0)
	var direct := MapGenParams.new()
	direct.rift_gap = 0
	assert_array(direct.check()).is_equal(PackedStringArray(["rift_gap: at least 1"]))


# --- GenMap ------------------------------------------------------------------------------------

func test_from_rows_rejects_bad_fixtures() -> void:
	assert_object(GenMap.from_rows("tri", ["L#S"])).is_null()
	assert_object(GenMap.from_rows("hex", ["L#S", "##"])).is_null()  # ragged
	assert_object(GenMap.from_rows("hex", ["L#X"])).is_null()  # not in the legend
	assert_object(GenMap.from_rows("hex", ["##S"])).is_null()  # no L
	assert_object(GenMap.from_rows("hex", ["L#L"])).is_null()  # two L
	assert_object(GenMap.from_rows("hex", [])).is_null()


func test_from_rows_round_trip() -> void:
	var rows := ["~.#S", "L^#S"]
	var m := GenMap.from_rows("hex", rows)
	assert_array(Array(m.rows())).is_equal(rows)
	assert_array(m.entries).is_equal([m.grid.cell_of_text(3, 0), m.grid.cell_of_text(3, 1)])
	assert_that(m.lighthouse).is_equal(m.grid.cell_of_text(0, 1))
	assert_int(m.kind_at(m.grid.cell_of_text(0, 0))).is_equal(T.SEA)
	assert_int(m.kind_at(m.grid.cell_of_text(1, 0))).is_equal(T.ISLAND)
	assert_int(m.kind_at(m.grid.cell_of_text(1, 1))).is_equal(T.ROCK)
	assert_dict(m.to_map_dict()).is_equal(
		{"version": 2, "width": 4, "height": 2, "grid": "hex", "rows": rows})


## §3: digest = sha256 of "mapv2|<kind>|<w>x<h>|" + rows + "|E:" + entries + "|P:" + pockets,
## coords as text "x,y" in ascending index.
func test_digest_hashes_the_canonical_text() -> void:
	var m := GenMap.from_rows("hex", ["~.#S", "L^#S"])
	var got := m.canonical()
	assert_str(got).starts_with("mapv2|hex|4x2|~.#S\nL^#S|E:")
	assert_bool(got.find("3,0") > 0 and got.find("3,0") < got.find("3,1")).is_true()
	assert_str(got).ends_with("|P:")
	assert_str(m.digest()).is_equal(got.sha256_text())
	assert_str(GenMap.from_rows("hex", ["~^#S", "L^#S"]).digest()).is_not_equal(m.digest())


# --- LT-141 §8.2 rules R1-R5, step 5b (S24) -----------------------------------------------------
# Fixtures are text rows (`~` SEA, `#` CHANNEL, `.` ISLAND, `^` ROCK, S, L); seeds were found by
# running the code. The expected cells are worked out from the geometry in the comments.

## A mesh fixture for steps 6b / 7: L is read as a mesh cell (step 7 draws L itself) unless
## `keep_l`; no entries are placed.
func _mesh_map(rows: Array, keep_l := false) -> GenMap:
	var m := GenMap.from_rows("square", rows)
	if not keep_l:
		m.set_kind(m.lighthouse, T.CHANNEL)
		m.lighthouse = GenMap.NO_CELL
	m.entries.clear()
	m.entries_drawn = 0
	return m


func _mesh_params(m: GenMap, k: int) -> MapGenParams:
	var p := MapGenParams.p1_small()
	p.grid_kind = "square"
	p.width = m.width
	p.height = m.height
	p.entries_min = k
	p.entries_max = k
	return p


func _terminals_on(m: GenMap, p: MapGenParams, seed_value: int) -> bool:
	var adj := SegmentGraph.neighbour_table(m.grid)
	return MapGenerator._terminals(m, MapRng.new(seed_value), p, adj, MapGenerator._touch_table(adj))


## 13 x 8. Two bands (rows 0-3 and 4-7). SEA only at (11,3), (11,4), (11,6); the mesh reaches it
## through the column x = 10 (rows 3-6) and the row y = 3 (L zone at x 1-3).
## Band 0: coast mesh cells next to SEA: (10,3) only. Band 1: (10,4) (next to the entry at
## (10,3): skipped before the draw) and (10,6); the ISLAND cell (11,5) is next to SEA and to the
## mesh and sits on one big island, so it would be a valid inlet, but the band has a mesh coast
## cell, so inlets are not used (R1).
const R1_ROWS := [
	".............",
	".............",
	".............",
	".L#########~.",
	"..........#~.",
	"..........#..",
	"..........#~.",
	".............",
]


func test_r1_coast_cell_beats_inlet_and_skips_cells_next_to_an_entry() -> void:
	for seed_value in range(1, 21):
		var m := _mesh_map(R1_ROWS)
		var ok := _terminals_on(m, _mesh_params(m, 2), seed_value)
		var tag := "seed %d: %s" % [seed_value, m.layout_error]
		assert_bool(ok).override_failure_message(tag).is_true()
		assert_array(m.entries).override_failure_message(tag) \
			.is_equal([m.grid.cell_of_text(10, 3), m.grid.cell_of_text(10, 6)])
		assert_int(m.kind_at(m.grid.cell_of_text(11, 5))).override_failure_message(tag) \
			.is_equal(T.ISLAND)


## 13 x 8, one band. The only SEA cell is (12,3); the mesh row ends at (10,3), (11,3) is ISLAND
## (next to SEA and to the mesh) on one island that stays whole without it. No mesh coast cell:
## the inlet is the entry.
const R1_INLET_ROWS := [
	".............",
	".............",
	".............",
	".L#########.~",
	".............",
	".............",
	".............",
	".............",
]


func test_r1_inlet_is_the_entry_when_the_band_has_no_mesh_coast_cell() -> void:
	for seed_value in range(1, 6):
		var m := _mesh_map(R1_INLET_ROWS)
		var ok := _terminals_on(m, _mesh_params(m, 1), seed_value)
		assert_bool(ok).is_true()
		assert_array(m.entries).is_equal([m.grid.cell_of_text(11, 3)])
		assert_int(m.kind_at(m.grid.cell_of_text(11, 3))).is_equal(T.ENTRY)


## An island of island_min (4) cells cannot give an inlet (it would drop below the minimum): S2.
const R1_SMALL_ISLAND_ROWS := [
	"^^^^^^^^^^^.^",
	"^^^^^^^^^^^.^",
	"^^^^^^^^^^^.^",
	"^L#########.~",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
]
## The same with a fifth cell (10,2) that keeps the rest in one piece: an inlet is allowed.
const R1_FIVE_CELL_ROWS := [
	"^^^^^^^^^^^.^",
	"^^^^^^^^^^^.^",
	"^^^^^^^^^^..^",
	"^L#########.~",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
]


func test_r1_inlet_needs_an_island_over_island_min() -> void:
	var small := _mesh_map(R1_SMALL_ISLAND_ROWS)
	assert_bool(_terminals_on(small, _mesh_params(small, 1), 1)).is_false()
	assert_array(small.entries).is_empty()
	assert_int(small.entries_drawn).is_equal(1)  # S2: fewer entries than drawn
	var five := _mesh_map(R1_FIVE_CELL_ROWS)
	assert_bool(_terminals_on(five, _mesh_params(five, 1), 1)).is_true()
	assert_array(five.entries).is_equal([five.grid.cell_of_text(11, 3)])


## Review F1: the inlet (11,3) joins two parts of one square touch island only at a corner: A =
## (11,0..2) + (10,0) by its edge, B = (7..10,4) by the corner (10,4). Without the inlet the
## island splits (touch components 4 and 4), so no inlet. Counting by edge adjacency would see
## the inlet plus A (5 cells), A alone left (4), and accept it.
const R1_TOUCH_ROWS := [
	"^^^^^^^^^^..^",
	"^^^^^^^^^^^.^",
	"^^^^^^^^^^^.^",
	"^L#########.~",
	"^^^^^^^....^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
	"^^^^^^^^^^^^^",
]


func test_inlet_ok_counts_the_island_by_touch() -> void:
	var m := _mesh_map(R1_TOUCH_ROWS)
	var p := _mesh_params(m, 1)
	var adj := SegmentGraph.neighbour_table(m.grid)
	var touch := MapGenerator._touch_table(adj)
	var inlet := m.grid.index(m.grid.cell_of_text(11, 3))
	assert_bool(MapGenerator._inlet_ok(m, p, adj, touch, inlet)).is_false()
	# and the whole step: no entry, S2
	assert_bool(_terminals_on(m, p, 1)).is_false()
	assert_array(m.entries).is_empty()


## 14 x 8, L zone x 1-3, y 2-5, pocket_len_min 2, pocket_sea_steps 4, SEA at (13,3).
## Main row y = 3, x 1-12 (L at (1,3)). Spurs: (11,2) inland, 1 cell (short): pruned; (6,2)+(6,1)
## inland, mouth 8 steps from the sea: pruned; (12,3) next to SEA: coast, kept; (11,4)+(11,5): 2
## cells, mouth (11,4) 3 steps from the sea, a pocket: kept; (2,4) in the L zone: kept.
const R5_ROWS := [
	"..............",
	"......#.......",
	"......#....#..",
	".L###########~",
	"..#........#..",
	"...........#..",
	"..............",
	"..............",
]


func test_r5_prune_removes_short_and_far_inland_spurs_only() -> void:
	var m := _mesh_map(R5_ROWS, true)
	var p := _mesh_params(m, 1)
	var adj := SegmentGraph.neighbour_table(m.grid)
	MapGenerator._prune_spurs(m, p, adj)
	var gone: Array[Vector2i] = [Vector2i(11, 2), Vector2i(6, 2), Vector2i(6, 1)]
	var kept: Array[Vector2i] = [Vector2i(12, 3), Vector2i(11, 4), Vector2i(11, 5),
		Vector2i(2, 4), Vector2i(3, 3), Vector2i(7, 3)]
	for c in gone:
		assert_int(m.kind_at(m.grid.cell_of_text(c.x, c.y))).override_failure_message(str(c)) \
			.is_equal(T.ROCK)
	for c in kept:
		assert_int(m.kind_at(m.grid.cell_of_text(c.x, c.y))).override_failure_message(str(c)) \
			.is_equal(T.CHANNEL)
	# the L zone still holds mesh cells (the guard keeps it from ending empty)
	var cells := m.grid.cells()
	var in_zone := 0
	for i in m.grid.cell_count():
		if m.terrain[i] == T.CHANNEL and MapGenerator._in_l_zone(m, p, cells, i):
			in_zone += 1
	assert_int(in_zone).is_greater(0)


## Step 6b never leaves the L zone without a mesh cell, so step 7 never ends in S4 (S21: 0.4 % hex
## and 2.6-4.1 % square before the guard). Seeds 1-40 small, 1-20 large, both grid kinds.
func test_no_s4_on_pinned_seeds() -> void:
	var bad: Array[String] = []
	for kind: String in ["hex", "square"]:
		for preset: String in ["small", "large"]:
			for s in range(1, 41 if preset == "small" else 21):
				var p := MapGenParams.p1_small() if preset == "small" else MapGenParams.p1_large()
				p.grid_kind = kind
				var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
				if m.layout_error.begins_with("S4"):
					bad.append("%s %s seed %d: %s" % [kind, preset, s, m.layout_error])
	assert_array(bad).override_failure_message("\n".join(bad)).is_empty()


## R2 (Q-R2: any part of Rq). Square 12 x 7. Corridor 0: S (0,0) along y = 0 to (9,0), down x = 9
## to F (9,3). Corridor 1 mirrors it from S (0,6). Trunk (10,3), L (11,3). The column x = 4
## (rows 1-5) joins the nodes (4,0) and (4,6): the only ear of corridor 0, and it ends on the
## OTHER corridor. Protected segment: (5,0)..(9,2), 8 cells. Entry 0 walks 14 cells to L; with the
## segment blocked it goes 4 + 6 (ear) + 10 = 20, so 6 more (>= D = 4); the ear is no shortcut.
const R2_ROWS := [
	"S#########^^",
	"^^^^#^^^^#^^",
	"^^^^#^^^^#^^",
	"^^^^#^^^^##L",
	"^^^^#^^^^#^^",
	"^^^^#^^^^#^^",
	"S#########^^",
]


func test_r2_an_ear_may_end_on_another_corridor() -> void:
	var m := GenMap.from_rows("square", R2_ROWS)
	var sg := SegmentGraph.build(m)
	var p := MapGenParams.p1_small()
	var seg := func(x: int, y: int) -> int: return sg.seg_of(m.grid.cell_of_text(x, y))
	var node := func(x: int, y: int) -> int: return sg.node_of(m.grid.cell_of_text(x, y))
	var rq := PackedByteArray()
	rq.resize(sg.segments.size())
	for c: Vector2i in [Vector2i(1, 0), Vector2i(5, 0), Vector2i(1, 6), Vector2i(5, 6),
			Vector2i(10, 3)]:
		rq[seg.call(c.x, c.y)] = 1
	var rq_node := PackedByteArray()
	rq_node.resize(sg.node_ids.size())
	for c: Vector2i in [Vector2i(0, 0), Vector2i(4, 0), Vector2i(9, 3), Vector2i(0, 6),
			Vector2i(4, 6), Vector2i(11, 3)]:
		rq_node[node.call(c.x, c.y)] = 1
	var in_zone := PackedByteArray()
	in_zone.resize(sg.node_ids.size())
	in_zone[node.call(9, 3)] = 1
	in_zone[node.call(11, 3)] = 1
	var funnel := PackedByteArray()
	funnel.resize(sg.segments.size())
	var corridor := PackedInt64Array([seg.call(1, 0), seg.call(5, 0)])
	var nodes := PackedInt64Array([node.call(0, 0), node.call(4, 0), node.call(9, 3)])
	var got := MapGenerator._ear_candidates(m, sg, corridor, nodes,
		m.grid.index(m.entries[0]), rq, rq_node, funnel, in_zone, node.call(9, 3), p)
	assert_int(got.size()).is_equal(1)
	var ear: Array = got[0]
	assert_int(ear[0]).is_equal(node.call(4, 0))
	assert_int(ear[1]).is_equal(node.call(4, 6))
	assert_array(ear[2]).is_equal(PackedInt64Array([seg.call(4, 3)]))
	assert_int(ear[3]).is_equal(seg.call(5, 0))


## R3 (Q-R3: the D-zone). Square 11 x 4: lane y = 2 from L (0,2) to S (10,2) with a bypass
## (4,1), (4,0)..(6,0), (6,1) around the single lane cell (5,2). Blocking (5,2) costs the entry
## 14 - 10 = 4 more cells. With D = 6 that is under D: the bypass segment joins the zone; with D = 4
## it is not (the detour is already >= D).
const R3_ROWS := [
	"^^^^###^^^^",
	"^^^^#^#^^^^",
	"L#########S",
	"^^^^^^^^^^^",
]


func test_r3_d_zone_closes_a_short_bypass_of_the_protected_segment() -> void:
	var m := GenMap.from_rows("square", R3_ROWS)
	var sg := SegmentGraph.build(m)
	var rq := PackedByteArray()
	rq.resize(sg.segments.size())
	for x in [2, 5, 8]:
		rq[sg.seg_of(m.grid.cell_of_text(x, 2))] = 1
	var funnel := PackedByteArray()
	funnel.resize(sg.segments.size())
	var protect := PackedInt64Array([sg.seg_of(m.grid.cell_of_text(5, 2))])
	var bypass := sg.seg_of(m.grid.cell_of_text(4, 0))
	var p := MapGenParams.p1_small()
	p.c5_d = 6
	var zone := MapGenerator._d_zone(m, p, sg, rq, funnel, protect)
	for k in zone.size():
		assert_int(zone[k]).override_failure_message("segment %d" % k) \
			.is_equal(1 if k == bypass else 0)
	p.c5_d = 4
	zone = MapGenerator._d_zone(m, p, sg, rq, funnel, protect)
	for k in zone.size():
		assert_int(zone[k]).override_failure_message("D = 4, segment %d" % k).is_equal(0)


## Seeds (small, attempt 0, complete layouts that also pass the metric at share 100) for the R3
## structure test. Hex 9 and square 15 pin the route clause (S27): an open optional segment gave
## an equal-length walk that the route's tie rule took at shares 0 / 50.
const R3_SEEDS := {
	"hex": [1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 13, 14, 15, 16, 17, 18, 20],
	"square": [1, 2, 3, 4, 6, 7, 8, 9, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20],
}


## At shares 0 and 50 every route equals its share-100 route (the corridor, with Rq only) and no
## C5 appears: the D-zone is closed at every share, so each route keeps a detour >= D.
func test_r3_routes_equal_corridors_and_c5_holds_at_every_share() -> void:
	var problems: Array[String] = []
	for kind: String in R3_SEEDS:
		for s: int in R3_SEEDS[kind]:
			var base := []
			for share: int in [100, 50, 0]:
				var p := _island_params(kind, share)
				var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
				var f := RouteField.build(m)
				var routes := []
				for e in m.entries:
					routes.append(f.route(e))
				if share == 100:
					base = routes
				elif routes != base:
					problems.append("%s seed %d share %d: a route differs from share 100" % [kind, s, share])
				var rep := MapGenerator.check(m, p)
				if rep.reasons.has("C5"):
					problems.append("%s seed %d share %d: C5 %s" % [kind, s, share, rep.reasons])
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()


## R3 third clause (S30): equal routes at shares 0 and 100 do not give equal routes between them,
## because the node-cluster trim is not monotone in the open set. Square large seeds 36 and 53
## (share 60) and 58 (share 50) differed before `_close_corner_twins`; hex large 1 is a control
## on the other grid. Attempt 0, shares 0..100 step 10, every route against share 100.
const R3_TWIN_SEEDS := {"square": [36, 53, 58], "hex": [1]}


func test_r3_routes_equal_corridors_at_every_share_on_corner_twin_seeds() -> void:
	var problems: Array[String] = []
	for kind: String in R3_TWIN_SEEDS:
		for s: int in R3_TWIN_SEEDS[kind]:
			var base := []
			for share in range(100, -1, -10):
				var p := MapGenParams.p1_large()
				p.grid_kind = kind
				p.rock_share_pct = share
				var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
				if not _complete(m):
					problems.append("%s large seed %d share %d: incomplete: %s" % [kind, s, share, m.layout_error])
					break
				var f := RouteField.build(m)
				var routes := []
				for e in m.entries:
					routes.append(f.route(e))
				if share == 100:
					base = routes
				elif routes != base:
					problems.append("%s large seed %d share %d: a route differs from share 100" % [kind, s, share])
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()


## S7 is never silent: hex large seeds 12 and 32 (attempt 0) found no segment to close for a
## moving route; `_route_zone` rejects with a layout_error that starts with S7 (the 7dc918d zone
## exited silently and left routes that moved with the share). The reject is share-independent.
func test_route_zone_rejects_with_s7_instead_of_exiting_silently() -> void:
	for s: int in [12, 32]:
		for share in [100, 0]:
			var p := MapGenParams.p1_large()
			p.grid_kind = "hex"
			p.rock_share_pct = share
			var m := MapGenerator.attempt(MapRng.attempt_seed(s, 0), p)
			assert_bool(m.layout_error.begins_with("S7")) \
				.override_failure_message("hex large seed %d share %d: layout_error '%s'" % [s, share, m.layout_error]).is_true()


## R4 (steps 7-9 up to terminal_tries times). Seeds whose first terminal try fails and a later one
## completes: with terminal_tries 1 the layout is incomplete, with the default 8 it is complete, and
## the terrain holds exactly the entries and the one lighthouse of the last try (the terrain was
## restored between tries; a leftover ENTRY or L cell of an earlier try would show here).
const RETRY_SEEDS := {"hex": [3, 4, 5], "square": [4, 8, 12]}


func test_r4_retries_complete_the_layout_on_a_restored_mesh() -> void:
	assert_int(MapGenParams.new().terminal_tries).is_equal(8)
	for kind: String in RETRY_SEEDS:
		for s: int in RETRY_SEEDS[kind]:
			var tag := "%s seed %d" % [kind, s]
			var once := _island_params(kind, 50)
			once.terminal_tries = 1
			assert_bool(_complete(MapGenerator.attempt(MapRng.attempt_seed(s, 0), once))) \
				.override_failure_message(tag + " tries 1").is_false()
			var m := _island_attempt(kind, s, 50)
			assert_bool(_complete(m)).override_failure_message(tag + " tries 8: " + m.layout_error).is_true()
			var n_entry := 0
			var n_light := 0
			for i in m.terrain.size():
				n_entry += 1 if m.terrain[i] == T.ENTRY else 0
				n_light += 1 if m.terrain[i] == T.LIGHTHOUSE else 0
			assert_int(n_entry).override_failure_message(tag + " ENTRY cells").is_equal(m.entries.size())
			assert_int(n_light).override_failure_message(tag + " L cells").is_equal(1)
			assert_int(m.links.size() % 2).is_equal(0)


## Step 5b counts islands under touch: on square two 8-cell islands that meet at the corner
## (4,2) / (5,3) are one 16-cell island and get split (island_max 12); counting by edge adjacency
## would leave them alone.
const FIT_ROWS := [
	"L#########",
	"#....#####",
	"#....#####",
	"#####....#",
	"#####....#",
	"##########",
]


func test_step_5b_fits_corner_touching_islands_as_one() -> void:
	var m := GenMap.from_rows("square", FIT_ROWS)
	m.set_kind(m.lighthouse, T.CHANNEL)
	var p := MapGenParams.p1_small()
	var adj := SegmentGraph.neighbour_table(m.grid)
	var touch := MapGenerator._touch_table(adj)
	var before := MapGenerator._land_components(m, touch)
	assert_int(before.size()).is_equal(1)
	assert_int(before[0].size()).is_equal(16)
	MapGenerator._fit_island_sizes(m, p, adj, touch)
	var sizes: Array[int] = []
	for comp in MapGenerator._land_components(m, touch):
		sizes.append(comp.size())
	assert_array(sizes).override_failure_message(str(sizes)).is_not_empty()
	for n in sizes:
		assert_bool(n >= p.island_min and n <= p.island_max) \
			.override_failure_message("island sizes %s" % [sizes]).is_true()


## Square seed 18 (attempt 0, every share) used to leave a 20-cell touch island (two islands
## meeting at a corner); now every island clear of C7 has 4-12 cells.
func test_square_seed_18_has_no_corner_touching_oversized_island() -> void:
	for share: int in SHARES:
		var p := _island_params("square", share)
		var m := _island_attempt("square", 18, share)
		assert_bool(_complete(m)).override_failure_message("share %d: %s" % [share, m.layout_error]).is_true()
		var problems := _island_shape_problems(m, p)
		assert_array(problems).override_failure_message("share %d: %s" % [share, problems]).is_empty()


## Review F3 (the old C7 filter in _island_shape_problems let square fragments through): on
## square a fragment cut off by step 11 along a diagonal can sit 3 steps from L. Square large seed
## 5 (attempt 0) left a 1-cell piece at (2, 9); step 11 now dissolves such pieces, so every island
## clear of C7 is inside [4, 12] at every share.
func test_square_c7_cut_fragments_fail_on_large_seed_5() -> void:
	for share: int in SHARES:
		var p := MapGenParams.p1_large()
		p.grid_kind = "square"
		p.rock_share_pct = share
		var m := MapGenerator.attempt(MapRng.attempt_seed(5, 0), p)
		assert_bool(_complete(m)).override_failure_message(m.layout_error).is_true()
		var problems := _island_shape_problems(m, p)
		assert_array(problems).override_failure_message("share %d: %s" % [share, problems]).is_empty()


# --- params (S24: R4, C3, C4) ---------------------------------------------------------------------

func test_new_defaults_and_lmax_per_grid_kind() -> void:
	var p := MapGenParams.new()
	assert_int(p.terminal_tries).is_equal(8)
	assert_int(p.c3_share_pct).is_equal(100)
	assert_int(p.c4_lmax).is_equal(52)
	assert_int(p.c4_lmax_square).is_equal(60)
	assert_int(p.c4_ratio_pct).is_equal(200)
	assert_int(p.lmax()).is_equal(52)
	p.grid_kind = "square"
	assert_int(p.lmax()).is_equal(60)
	for key in ["terminal_tries", "c4_lmax_square"]:
		assert_bool(MapGenParams.KEYS.has(key)).override_failure_message(key).is_true()
		assert_bool(MapGenParams.new().to_dict().has(key)).override_failure_message(key).is_true()
	var parsed := MapGenParams.from_dict({"terminal_tries": 3, "c4_lmax_square": 70})
	assert_array(parsed["errors"]).is_empty()
	var q: MapGenParams = parsed["params"]
	assert_int(q.terminal_tries).is_equal(3)
	assert_int(q.c4_lmax_square).is_equal(70)


func test_check_terminal_tries_and_lmax_square_bounds() -> void:
	for knob: String in ["terminal_tries", "c4_lmax_square"]:
		var bad := {"terminal_tries": 0, "c4_lmax_square": 19}  # c4_lmin is 20
		var parsed := MapGenParams.from_dict({knob: bad[knob]})
		var errors: PackedStringArray = parsed["errors"]
		assert_object(parsed["params"]).override_failure_message(knob).is_null()
		assert_str("; ".join(errors)).override_failure_message(knob + ": " + str(errors)).contains(knob)
	for d: Dictionary in [{"terminal_tries": 1}, {"c4_lmax_square": 20}]:
		assert_array(MapGenParams.from_dict(d)["errors"]).override_failure_message(str(d)).is_empty()


# --- LT-185: the one-front presets are unchanged by the two-front code (LT-187) ----------------

## Attempt-0 digests of seeds 1 and 2 for p1_small / p1_large x hex / square x share 0 / 50 / 100,
## "<preset> <kind> <share> <seed>". Computed by running the code at 8bef883 (before the
## two-front preset existed) and at release-0.19.0 (8212f8c): all 36 lines of the probe (seeds
## 1..3) were byte-identical (LT-187/S1). The one-front path must draw and change exactly what it
## did before LT-185 (_flood / _mesh / 5c / _channel_parts / _required now also serve two fronts).
const ONE_FRONT_DIGESTS := {
	"small hex 0 1": "30df697c2afa6fe36072de185724aec78d1b72bd39ea1cfa33913f78e3c47882",
	"small hex 0 2": "b70e2005b24a4b080272898d7478a70a623ab1cf6367bee6d44ec8d55f98dbe2",
	"small hex 50 1": "fa4f7398f383f84a4e91ae1cf03c8d5c93090bcae3f8003f92503d6ea164141d",
	"small hex 50 2": "d0a8eeb7c26972796f7d95bb36421f6da8b896adf55262da432a7980d2cbf57e",
	"small hex 100 1": "fa4f7398f383f84a4e91ae1cf03c8d5c93090bcae3f8003f92503d6ea164141d",
	"small hex 100 2": "d0a8eeb7c26972796f7d95bb36421f6da8b896adf55262da432a7980d2cbf57e",
	"small square 0 1": "dc32eae40e414fdbb61bcc0101085f2f47907f2be8e67275e079aae44b337b41",
	"small square 0 2": "b746485bdd4d020177ae7fc4bcb7a8d47909e2202328d790e3342f63d33736da",
	"small square 50 1": "6b4a0f49b6ebf74aae998ccb6f8899dba38b3ada48bd651cd2d6f2616cbcb727",
	"small square 50 2": "2978e070ca425cca0e6fcea256aedd6744db31ddaee56e6a196e03582428d7a1",
	"small square 100 1": "6b4a0f49b6ebf74aae998ccb6f8899dba38b3ada48bd651cd2d6f2616cbcb727",
	"small square 100 2": "2978e070ca425cca0e6fcea256aedd6744db31ddaee56e6a196e03582428d7a1",
	"large hex 0 1": "ee3194f10b5ea379a33f01ce1c383a60509d9d2b5c3110a0cd11deefb4d3df04",
	"large hex 0 2": "6c9c790fbc69b5a40438588050b38afa4b2b8d5054b312132e2bcd33b84e4447",
	"large hex 50 1": "1d627edd1998900f21c091187c6bd81e5a35f96fa430a17c7bde7cf12c5b3d0d",
	"large hex 50 2": "32e40a28b4bbdecbee0e6a4a07fdd5400ee8590ae8d2636f1adc4a723879c32c",
	"large hex 100 1": "1d627edd1998900f21c091187c6bd81e5a35f96fa430a17c7bde7cf12c5b3d0d",
	"large hex 100 2": "32e40a28b4bbdecbee0e6a4a07fdd5400ee8590ae8d2636f1adc4a723879c32c",
	"large square 0 1": "164ff688578baf90846778ddde3968a49d026b57ddb15cdf7a3ff66a445b407d",
	"large square 0 2": "3dcf2d72707f1c12a34dadff3764e0b78364498392f1b175bc50701cb6a7c073",
	"large square 50 1": "214c7d89ecf10575a6a88bba6050e76303d6e1f74a9b7b95f9a206c236e36a3a",
	"large square 50 2": "52bbf957323d073ba6ab7fd10abc22c09ed1000b5cd8c31cb7c36cf504e0d582",
	"large square 100 1": "62b43157c102d5defc29634a6ea7b53ded0c1f2f2c24d4d30a007ad0a11b10f0",
	"large square 100 2": "47f3a7bb9c9206c9362ba3143d9f3caad100b9d80bd2d39dbaf6b6d5337399ac",
}


func test_one_front_digests_are_unchanged_by_two_front() -> void:
	for key: String in ONE_FRONT_DIGESTS:
		var parts := key.split(" ")
		var p := MapGenParams.p1_small() if parts[0] == "small" else MapGenParams.p1_large()
		p.grid_kind = parts[1]
		p.rock_share_pct = int(parts[2])
		var m := MapGenerator.attempt(MapRng.attempt_seed(int(parts[3]), 0), p)
		assert_bool(m.two_front).is_false()
		assert_str(m.digest()).override_failure_message(key).is_equal(ONE_FRONT_DIGESTS[key])


## LT-168 §1.4 / LT-185: check() refuses two-front params that would break the layout, one rule
## each; the two_front() preset itself passes and puts the spine at Lx = 28.
func test_two_front_params_check() -> void:
	var tf := MapGenParams.two_front()
	assert_array(tf.check()).is_empty()
	assert_int(tf.width).is_equal(57)
	assert_int(tf.height).is_equal(18)
	assert_int(tf.fronts).is_equal(2)
	assert_int(tf.spine_x()).is_equal(28)
	assert_int(MapGenParams.p1_large().spine_x()).is_equal(-1)
	var cases := {
		"fronts": {"fronts": 3},
		"coast": {"coast_min": 3, "coast_max": 2},
		"sink_pct": {"sink_pct": 101},
		"sink_from": {"sink_from": 0},
		"coast_max": {"coast_max": 5},  # 4 * 5 > 18 - 2: the mainland would lose the middle half
	}
	for knob: String in cases:
		var parsed := MapGenParams.from_dict(cases[knob], MapGenParams.two_front())
		var errors: PackedStringArray = parsed["errors"]
		assert_object(parsed["params"]).override_failure_message(knob).is_null()
		assert_str("; ".join(errors)).override_failure_message(knob + ": " + str(errors)) \
			.contains(knob)
	for d: Dictionary in [{"sink_pct": 100}, {"sink_from": 28}, {"coast_max": 4}]:
		var parsed := MapGenParams.from_dict(d, MapGenParams.two_front())
		assert_array(parsed["errors"]).override_failure_message(str(d)).is_empty()
