class_name MapGenerator
extends RefCounted
## LT-141 (LT-18 §9 option a, island-first): islands -> 1-cell channel mesh -> required network
## -> share close -> metric -> retry. Pure: one MapRng per attempt, seeded map_seed * 1000 +
## attempt; draws in the pinned order of docs/design/LT-141-island-generator.md §1.2; candidates
## in ascending grid.index or node / segment number; Dictionaries for lookups only, never
## iterated. Everything goes through GridTopology (G10), grids via GridFactory.

const T := GenMap.Terrain
## Reject codes in report order: structural, then the §8 rules.
const REASON_ORDER: PackedStringArray = ["S1", "S2", "S3", "S4", "S5", "S6", "S7", "C1", "C2",
	"C3", "C4", "C5", "C6", "C7", "C8", "C9", "C10", "C11", "C12"]
const NONE := SegmentGraph.NONE
## R3: at most this many segments join the D-zone per corridor (a guard; S21 never needed it).
const D_ZONE_ROUNDS := 40


## What generate() hands back. Never a failing map: `map` is null when the cap was hit.
class GenResult extends RefCounted:
	var map: GenMap  ## the accepted map, or null at the attempt cap
	var report: ChokepointMetric.MetricReport  ## of the accepted map (of the last attempt on failure)
	var attempts := 0  ## 1 + rejected attempts (attempt_cap on failure)
	var rejects: Array[PackedStringArray] = []  ## reason codes per rejected attempt, in order
	var error := ""  ## "" or "attempt cap 50 reached (seed 17): C1 x41, C5 x9"


## Attempts 0, 1, ... of `map_seed` until one passes the metric or attempt_cap ran. Params
## failing MapGenParams.check() give map null, attempts 0 and error "params: ...".
static func generate(map_seed: int, params: MapGenParams = null) -> GenResult:
	var p: MapGenParams = params if params != null else MapGenParams.default_preset()
	var res := GenResult.new()
	var bad := p.check()
	if not bad.is_empty():
		res.error = "params: " + "; ".join(bad)
		return res
	for a in p.attempt_cap:
		var m := attempt(MapRng.attempt_seed(map_seed, a), p)
		var rep := check(m, p)
		res.attempts = a + 1
		res.report = rep
		if rep.passed:
			res.map = m
			return res
		res.rejects.append(rep.reasons)
	res.error = cap_error(res, p, map_seed)
	return res


## The error of a run that hit the cap: "attempt cap N reached (seed S): C1 x41, C5 x9".
static func cap_error(res: GenResult, p: MapGenParams, map_seed: int) -> String:
	var hist := PackedStringArray()
	for code in REASON_ORDER:
		var n := 0
		for r in res.rejects:
			if r.has(code):
				n += 1
		if n > 0:
			hist.append("%s x%d" % [code, n])
	return "attempt cap %d reached (seed %d): %s" % [p.attempt_cap, map_seed, ", ".join(hist)]


## The structural checks, then the §8 metric (§1.2 step 12): S4 (no L), S2 (fewer entries placed
## than drawn), S1 / S5 / S6 / S7 from the layout (GenMap.layout_error), S3 (not thin), then the field
## and the metric (S1 there: an entry does not reach L). A structural reject skips the metric.
static func check(m: GenMap, p: MapGenParams) -> ChokepointMetric.MetricReport:
	var code := m.layout_error.substr(0, 2)
	if code != "S4" and (m.entries.is_empty() or m.entries.size() < m.entries_drawn):
		var rep := ChokepointMetric.MetricReport.new()
		rep.fail("S2", "%d of %d entries placed" % [m.entries.size(), m.entries_drawn])
		return rep
	if m.layout_error != "":
		var rep := ChokepointMetric.MetricReport.new()
		rep.fail(code, m.layout_error.substr(4))
		return rep
	var thick := SegmentGraph.thin_violations(m)
	if not thick.is_empty():
		var rep := ChokepointMetric.MetricReport.new()
		rep.fail("S3", "%d cells not thin, first %s" % [thick.size(), m.grid.text_of(thick[0])])
		return rep
	return ChokepointMetric.evaluate(m, p, RouteField.build(m))


## One attempt, no metric (§1.2 steps 1-11, LT-141 §8.2 R1-R5). A layout that cannot go on
## stops early with GenMap.layout_error set (or with too few entries placed: S2); steps 7-9
## are retried on the same mesh up to terminal_tries times first (R4). With fronts 2 the LT-168
## §1.4 steps join in draw order: the spine and L row (1), the coast water (2, after the sea
## band), the jetties (after 5a), per-side 5c, _terminals_two (7), per-side Rq (9) and the
## sinking (11, before C7). The one-front path draws and changes exactly what it did before.
## LT-229 (LT-210 §1.2), shape spit: step 1 writes the fixed lighthouse footprint (no L-row
## draw), step 2 is the oval (_oval) instead of the sea band and the coast, the jetties start
## at the outer path cells, sea entries lie at x >= Lx + sea_entry_from, step 11 is _heights
## instead of _sink. The rect shape draws and changes exactly what it did before.
static func attempt(attempt_seed_value: int, p: MapGenParams) -> GenMap:
	var rng := MapRng.new(attempt_seed_value)
	var m := GenMap.blank(p.grid_kind, p.width, p.height)  # 1. all ISLAND
	var g := m.grid
	var adj := SegmentGraph.neighbour_table(g)
	var l_cell := GenMap.NO_CELL
	if p.is_spit():
		l_cell = _spit_spine(m)  # 1. LT-210: ROCK spine, fixed footprint
		_oval(m, rng, p)  # 2. LT-210: the oval outline
	else:
		if p.fronts == 2:
			l_cell = _spine(m, rng, p)  # 1. LT-168: ROCK spine, L row drawn
		# 2. sea band: per text row (cells() is row-major), depth cells from the east edge
		var depth := PackedInt64Array()
		depth.resize(p.height)
		for c in g.cells():
			var t := g.text_of(c)
			if t.x == 0:
				depth[t.y] = rng.randi_range(p.sea_min, p.sea_max)
			if t.x >= p.width - depth[t.y]:
				m.set_kind(c, T.SEA)
		if m.two_front:
			_coast(m, rng, p)  # 2. LT-168: west coast water
	var seeds := _island_seeds(m, rng, p, adj)  # 3.
	var region := _regions(m, adj, seeds)  # 4.
	var touch := _touch_table(adj)
	_mesh(m, touch, region)  # 5a.
	if m.two_front:
		_jetties(m, adj, p)  # 5a. LT-168: L joins the mesh on each side
	_fit_island_sizes(m, p, adj, touch)  # 5b.
	_keep_main_channel(m, adj)  # 5c. (per side on a two-front map)
	var all_channel := PackedInt64Array()
	for i in g.cell_count():
		if m.terrain[i] == T.CHANNEL:
			all_channel.append(i)
	_thin(m, adj, all_channel)  # 6.
	_prune_spurs(m, p, adj)  # 6b.
	# 7-9 up to terminal_tries times on the same mesh (R4): the RNG continues, the terrain and
	# the GenMap extras are restored between tries; the last try's error counts. S4 stops at
	# once (no L candidate: a retry cannot help).
	var saved := m.terrain.duplicate()
	var sg: SegmentGraph
	var req: Dictionary
	for tri in p.terminal_tries:
		if tri > 0:
			_restore(m, saved)
		var placed := _terminals_two(m, rng, p, adj, touch, l_cell) if m.two_front \
			else _terminals(m, rng, p, adj, touch)
		if not placed:  # 7.
			if m.layout_error.begins_with("S4"):
				return m
			continue
		sg = SegmentGraph.build(m)  # 8.
		var weights := PackedInt64Array()
		for s in sg.segments:
			weights.append(s.cells.size() * (100 + rng.randi_range(0, p.route_jitter_pct)))
		req = _required(m, rng, p, sg, weights)  # 9.
		if m.layout_error == "":
			break
	if m.layout_error != "" or m.entries.size() < m.entries_drawn:
		return m
	_close(m, rng, p, sg, req)  # 10.
	if p.is_spit():
		_heights(m, rng, p, touch)  # 11. LT-210 §3: ground levels, level-0 islands drown
	elif m.two_front:
		_sink(m, rng, p, touch)  # 11. LT-168 §1.3, east only
	_c7(m, p, touch)  # 11. (12. on a two-front map)
	return m


## Step 11, the C7 zone (P1 proxy): ISLAND cells in it become ROCK; then every piece the cut
## leaves under island_min (an ISLAND component, by touch, touching a cut cell) dissolves into
## ROCK too. Step 5b runs before L exists, so it never sees these pieces (review F3: square large
## seed 5 left a 1-cell piece meeting the cut at a corner). ROCK, not CHANNEL: the network is
## final here, and a merge would need walkable bridge cells.
static func _c7(m: GenMap, p: MapGenParams, touch: Array[PackedInt64Array]) -> void:
	var g := m.grid
	var cut := _bytes(g.cell_count())
	var any_cut := false
	for c in g.cells():
		if m.kind_at(c) == T.ISLAND and (g.text_of(c).y < p.c7_hud_rows
				or g.steps(c, m.lighthouse) <= p.c7_l_cover):
			m.set_kind(c, T.ROCK)
			cut[g.index(c)] = 1
			any_cut = true
	if not any_cut:
		return
	for comp in _land_components(m, touch):
		if comp.size() >= p.island_min:
			continue
		var cut_piece := false
		for i in comp:
			for j in touch[i]:
				if cut[j] == 1:
					cut_piece = true
					break
			if cut_piece:
				break
		if cut_piece:
			for i in comp:
				m.terrain[i] = T.ROCK


# --- LT-168 two-front steps (MapGenParams.fronts == 2; docs/design/LT-168-two-front-map.md §1) ---

## Step 1: sets GenMap.two_front; every cell of the spine column Lx = width / 2 becomes ROCK but
## L, at row randi_range(height / 4, height - 1 - height / 4) (the first draw of the attempt),
## which becomes LIGHTHOUSE. Returns L.
@warning_ignore("integer_division")
static func _spine(m: GenMap, rng: MapRng, p: MapGenParams) -> Vector2i:
	var g := m.grid
	var h := p.height
	m.two_front = true
	var lx := m.spine_x()
	var ly := rng.randi_range(h / 4, h - 1 - h / 4)
	for c in g.cells():
		if g.text_of(c).x == lx:
			m.set_kind(c, T.ROCK)
	var l_cell := g.cell_of_text(lx, ly)
	m.set_kind(l_cell, T.LIGHTHOUSE)
	m.lighthouse = l_cell
	return l_cell


## Step 2, after the east sea band: per text column x in 1..Lx - 1 (ascending), a north depth
## then a south depth in [coast_min, coast_max]; the rows y < north and y >= height - south of
## that column become SEA. Column 0 is the land edge and stays dry.
static func _coast(m: GenMap, rng: MapRng, p: MapGenParams) -> void:
	var g := m.grid
	var lx := m.spine_x()
	var north := PackedInt64Array()
	var south := PackedInt64Array()
	north.resize(lx)
	south.resize(lx)
	for x in range(1, lx):  # draws first, column by column (north, then south)
		north[x] = rng.randi_range(p.coast_min, p.coast_max)
		south[x] = rng.randi_range(p.coast_min, p.coast_max)
	for c in g.cells():
		var t := g.text_of(c)
		if t.x >= 1 and t.x < lx and (t.y < north[t.x] or t.y >= p.height - south[t.x]):
			m.set_kind(c, T.SEA)


# --- LT-229 spit steps (MapGenParams.shape spit; docs/design/LT-210-spit-map.md §1-§3, §5) ---

## Step 1 on the spit (no draws): sets GenMap.two_front; the spine column Lx = width / 2 becomes
## ROCK, then the fixed footprint (LighthouseFootprint.of around the anchor (Lx, (height - 1) /
## 2), (28, 8) on 57 x 18) is written: the 4 diamond cells LIGHTHOUSE, the band ROCK, the 4 path
## cells CHANNEL. Returns the anchor, also GenMap.lighthouse.
@warning_ignore("integer_division")
static func _spit_spine(m: GenMap) -> Vector2i:
	var g := m.grid
	m.two_front = true
	var lx := m.spine_x()
	for c in g.cells():
		if g.text_of(c).x == lx:
			m.set_kind(c, T.ROCK)
	var anchor := g.cell_of_text(lx, (m.height - 1) / 2)
	var fp := LighthouseFootprint.of(g, anchor)
	for c: Vector2i in fp["band"]:
		m.set_kind(c, T.ROCK)
	for c: Vector2i in fp["paths"]:
		m.set_kind(c, T.CHANNEL)
	for c: Vector2i in fp["lighthouse"]:
		m.set_kind(c, T.LIGHTHOUSE)
	m.lighthouse = anchor
	return anchor


## Step 2 on the spit (LT-210 §1.1, §1.2): draws per text row y (ascending) one east-end jitter
## ja[y], then per text column x in 1..width - 1 (ascending) one north jitter then one south
## jitter, each randi_range(-oval_jitter, oval_jitter), all unconditionally. A cell is outside
## when (dx / A)^2 + (dy / B)^2 > 1, dx = x + (y odd ? 0.5 : 0) - oval_cx, dy = y - oval_cy,
## A = oval_a + ja[y], B = oval_b + the column's north jitter (dy < 0) or south jitter (dy >= 0;
## column 0 has none); outside cells become SEA but on the spine, which stays ROCK end to end
## (MapDef's two-front spine rule). Compared without division (the terms are multiples of
## 0.25, exact in floats).
static func _oval(m: GenMap, rng: MapRng, p: MapGenParams) -> void:
	var g := m.grid
	var j := p.oval_jitter
	var east := PackedInt64Array()
	east.resize(p.height)
	for y in range(p.height):
		east[y] = rng.randi_range(-j, j)
	var north := PackedInt64Array()
	var south := PackedInt64Array()
	north.resize(p.width)
	south.resize(p.width)
	for x in range(1, p.width):
		north[x] = rng.randi_range(-j, j)
		south[x] = rng.randi_range(-j, j)
	var lx := m.spine_x()
	for c in g.cells():
		var t := g.text_of(c)
		if t.x == lx:
			continue
		var row_shift := 0.5 * (t.y % 2)  # odd rows sit half a cell east (odd-r text layout)
		var dx := t.x + row_shift - p.oval_cx
		var dy := t.y - p.oval_cy
		var a := float(p.oval_a + east[t.y])
		var b := float(p.oval_b + (north[t.x] if dy < 0.0 else south[t.x]))
		if dx * dx * b * b + dy * dy * a * a > a * a * b * b:
			m.set_kind(c, T.SEA)


## Step 11 on the spit (LT-210 §3.1), replacing _sink: draws per text row y (ascending) one
## ramp shift s[y] = randi_range(-1, 1), all unconditionally; then GenMap.levels: SEA 0; west of
## the spine, the spine and the footprint height_top; east of the spine ramp_level(x + s[y]).
## Then every ISLAND cell at level 0 becomes SEA (LT-229 owner decision on review F2: a level-0
## island surface 0.2 lies under the TOP - 1 flood at 0.24, §3.3), and every ISLAND piece left
## under island_min (by `touch`, _land_components) that touches a drowned cell drowns too, at
## level 0, so no fragment below the island size survives (no draw).
static func _heights(m: GenMap, rng: MapRng, p: MapGenParams,
		touch: Array[PackedInt64Array]) -> void:
	var g := m.grid
	var cells := g.cells()
	var shift := PackedInt64Array()
	shift.resize(p.height)
	for y in range(p.height):
		shift[y] = rng.randi_range(-1, 1)
	var plateau := _bytes(g.cell_count())
	var fp := LighthouseFootprint.of(g, m.lighthouse)
	for key in LighthouseFootprint.KEYS:
		for c: Vector2i in fp[key]:
			plateau[g.index(c)] = 1
	m.levels = _bytes(g.cell_count())
	for i in g.cell_count():
		var t := g.text_of(cells[i])
		if m.terrain[i] == T.SEA:
			m.levels[i] = 0
		elif t.x <= m.spine_x() or plateau[i] == 1:
			m.levels[i] = p.height_top
		else:
			m.levels[i] = ramp_level(p, t.x + shift[t.y])
	var drowned := _bytes(g.cell_count())
	var any_drowned := false
	for i in g.cell_count():
		if m.terrain[i] == T.ISLAND and m.levels[i] == 0:
			m.terrain[i] = T.SEA
			drowned[i] = 1
			any_drowned = true
	if not any_drowned:
		return
	for comp in _land_components(m, touch):
		if comp.size() >= p.island_min:
			continue
		var frayed := false
		for i in comp:
			for j in touch[i]:
				if drowned[j] == 1:
					frayed = true
					break
			if frayed:
				break
		if frayed:
			for i in comp:
				m.terrain[i] = T.SEA
				m.levels[i] = 0


## LT-210 §3.1: the ramp's ground level at (shifted) text column `x` of a spit map: height_top up
## to Lx + ramp_flat, then one level lower every ramp_step columns, never below 0 (defaults:
## 29-32 -> 4, 33-37 -> 3, 38-42 -> 2, 43-47 -> 1, 48+ -> 0).
@warning_ignore("integer_division")
static func ramp_level(p: MapGenParams, x: int) -> int:
	var edge := p.spine_x() + p.ramp_flat
	if x <= edge:
		return p.height_top
	return maxi(0, p.height_top - 1 - (x - edge - 1) / p.ramp_step)


## After step 5a (no draws): L joins the mesh on each side, west first. A BFS from L over that
## side's ISLAND and CHANNEL cells (neighbours() order) stops at the first CHANNEL cell; the
## ISLAND cells on the path become CHANNEL (none when a neighbour of L is CHANNEL already). A
## side with no CHANNEL cell gets nothing (the attempt is rejected later: S1). Steps 5b-6 then
## fit the islands the jetty cut and thin it; 5b never cuts L off (_channel_parts counts L).
## LT-229 (LT-210 §1.2 step 6): on the spit the BFS starts at the side's outer footprint path
## cell ((26, 8) west, (31, 8) east) and never enters a footprint path cell: the band is ROCK,
## so those two paths are the mesh's only way to L.
static func _jetties(m: GenMap, adj: Array[PackedInt64Array], p: MapGenParams) -> void:
	var g := m.grid
	var cells := g.cells()
	var li := g.index(m.lighthouse)
	var fixed := _bytes(g.cell_count())  # footprint path cells (spit only)
	var starts := PackedInt64Array([li, li])
	if p.is_spit():
		var paths: Array = LighthouseFootprint.of(g, m.lighthouse)["paths"]
		for c: Vector2i in paths:
			fixed[g.index(c)] = 1
		starts = PackedInt64Array([g.index(paths[0]), g.index(paths[3])])
	for si in 2:
		var side: int = [-1, 1][si]
		var start := starts[si]
		var parent := PackedInt64Array()
		parent.resize(g.cell_count())
		parent.fill(-1)
		parent[start] = start
		var queue := PackedInt64Array([start])
		var head := 0
		var hit := -1
		while head < queue.size():
			var u := queue[head]
			head += 1
			if u != start and m.terrain[u] == T.CHANNEL:
				hit = u
				break
			for j in adj[u]:
				var k := m.terrain[j]
				if parent[j] < 0 and fixed[j] == 0 and (k == T.ISLAND or k == T.CHANNEL) \
						and m.side_of(cells[j]) == side:
					parent[j] = u
					queue.append(j)
		if hit < 0:
			continue
		var c := parent[hit]
		while c != start:
			m.terrain[c] = T.CHANNEL
			c = parent[c]


## Step 7 on a two-front map: L is placed already (step 1). Land entries first: k_land =
## randi_range(entries_min, entries_max) bands over the candidate rows (§1.2, LT-185 C: the
## n text-column-0 rows whose cell may hold an entry, see _land_rows; band b covers candidate
## rows [b*n/k, (b+1)*n/k); with n < k, row bands over the mainland rows as before: the rows
## from the first to the last whose column-0 cell is not next to SEA; no draws), per band one
## drawn mesh cell on text column 0 not next to SEA (the coast water) nor to a placed entry;
## when the band has none, one drawn inlet (an ISLAND cell there next to the mesh passing
## _inlet_ok). Then the sea entries: k_sea bands over the
## whole height, per band as _terminals but only east of the spine. Any
## band with neither: S2 (false). GenMap.entries end in ascending grid.index; entries_drawn =
## k_land + k_sea. Then thinning around the terminals, as _terminals.
@warning_ignore("integer_division")
static func _terminals_two(m: GenMap, rng: MapRng, p: MapGenParams,
		adj: Array[PackedInt64Array], touch: Array[PackedInt64Array], l_cell: Vector2i) -> bool:
	var g := m.grid
	var cells := g.cells()
	var h := p.height
	var lx := m.spine_x()
	# sea entries east of the spine; on the spit only on the tip (LT-210 §1.2 step 7)
	var sea_x0 := lx + (p.sea_entry_from if p.is_spit() else 1)
	m.lighthouse = l_cell
	var li := g.index(l_cell)
	# Mainland rows on the land edge: column-0 cells not next to the coast water.
	var top := h
	var bottom := -1
	for y in h:
		var at_sea := false
		for j in adj[g.index(g.cell_of_text(0, y))]:
			at_sea = at_sea or m.terrain[j] == T.SEA
		if not at_sea:
			top = mini(top, y)
			bottom = y
	var land_rows := _land_rows(m, p, adj, touch)
	for side in [-1, 1]:
		var k := rng.randi_range(p.entries_min, p.entries_max)
		m.entries_drawn += k
		var y0 := top if side < 0 else 0
		var rows := maxi(0, bottom - top + 1) if side < 0 else h
		var n := land_rows.size()
		for band in k:
			var lo := y0 + band * rows / k
			var hi := y0 + (band + 1) * rows / k - 1
			if side < 0 and n >= k:
				lo = land_rows[band * n / k]
				hi = land_rows[(band + 1) * n / k - 1]
			var ec := PackedInt64Array()
			var inlets := PackedInt64Array()
			for i in g.cell_count():
				var t := g.text_of(cells[i])
				if t.y < lo or t.y > hi or (m.terrain[i] != T.CHANNEL and m.terrain[i] != T.ISLAND):
					continue
				if (side < 0 and t.x != 0) or (side > 0 and t.x < sea_x0):
					continue
				var at_sea := false
				var at_mesh := false
				var at_entry := false
				for j in adj[i]:
					at_sea = at_sea or m.terrain[j] == T.SEA
					at_mesh = at_mesh or m.terrain[j] == T.CHANNEL
					at_entry = at_entry or m.terrain[j] == T.ENTRY
				if at_entry or (at_sea if side < 0 else not at_sea):
					continue
				if m.terrain[i] == T.CHANNEL:
					ec.append(i)
				elif at_mesh:
					inlets.append(i)
			if ec.is_empty():
				for i in inlets:
					if _inlet_ok(m, p, adj, touch, i):
						ec.append(i)
			if ec.is_empty():
				continue
			var e := ec[rng.pick(ec.size())]
			m.terrain[e] = T.ENTRY
			m.entries.append(cells[e])
	m.entries.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return g.index(a) < g.index(b))
	if m.entries.size() < m.entries_drawn:
		return false  # S2
	var around := PackedInt64Array()
	for j in adj[li]:
		if m.terrain[j] == T.CHANNEL:
			around.append(j)
	for e in m.entries:
		for j in adj[g.index(e)]:
			if m.terrain[j] == T.CHANNEL:
				around.append(j)
	_thin(m, adj, around)
	return true


## LT-185 C: the text-column-0 rows (ascending y) whose cell may hold a land entry before any
## is placed, by the band filter of _terminals_two: a CHANNEL cell, or an ISLAND cell next to
## the mesh passing _inlet_ok; either not next to SEA (the coast water). No draws.
static func _land_rows(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array]) -> PackedInt64Array:
	var g := m.grid
	var out := PackedInt64Array()
	for c in g.cells():  # row-major: column 0 comes in ascending y
		var t := g.text_of(c)
		if t.x != 0:
			continue
		var i := g.index(c)
		if m.terrain[i] != T.CHANNEL and m.terrain[i] != T.ISLAND:
			continue
		var at_sea := false
		var at_mesh := false
		var at_entry := false
		for j in adj[i]:
			at_sea = at_sea or m.terrain[j] == T.SEA
			at_mesh = at_mesh or m.terrain[j] == T.CHANNEL
			at_entry = at_entry or m.terrain[j] == T.ENTRY
		if at_sea or at_entry:
			continue
		if m.terrain[i] == T.CHANNEL or (at_mesh and _inlet_ok(m, p, adj, touch, i)):
			out.append(t.y)
	return out


## Step 11 on a two-front map (§1.3), after the share draw and before C7: every island (ISLAND
## component under `touch`, ascending first cell) lying wholly at text x >= b = Lx + sink_from
## gets one draw v = randi_range(1, 100), whatever sink_pct, and drowns (ISLAND -> SEA) when
## v <= sink_pct * (mean text x - b + 1) / (width - b), in integers:
## v * (width - b) * n <= sink_pct * (sum x - n * (b - 1)). ISLAND and SEA are both not
## walkable, so the walk graph and the route field do not change.
static func _sink(m: GenMap, rng: MapRng, p: MapGenParams, touch: Array[PackedInt64Array]) -> void:
	var g := m.grid
	var cells := g.cells()
	var b := m.spine_x() + p.sink_from
	var span := p.width - b
	for comp in _land_components(m, touch):
		var sum_x := 0
		var inside := true
		for i in comp:
			var x := g.text_of(cells[i]).x
			if x < b:
				inside = false
				break
			sum_x += x
		if not inside:
			continue
		var v := rng.randi_range(1, 100)
		if v * span * comp.size() <= p.sink_pct * (sum_x - comp.size() * (b - 1)):
			for i in comp:
				m.terrain[i] = T.SEA


## Per grid.index, 1 on a spawn-edge source: every SEA cell on a one-front map; on a two-front
## map the SEA east of the spine (the coast water is no spawn edge) and every cell of text
## column 0 (the land edge).
static func _spawn_edge(m: GenMap) -> PackedByteArray:
	var g := m.grid
	var cells := g.cells()
	var out := _bytes(g.cell_count())
	for i in g.cell_count():
		if m.two_front:
			var t := g.text_of(cells[i])
			if t.x == 0 or (m.terrain[i] == T.SEA and t.x > m.spine_x()):
				out[i] = 1
		elif m.terrain[i] == T.SEA:
			out[i] = 1
	return out


## Steps from every cell to the nearest spawn-edge cell (_spawn_edge; BFS over all cells, sources
## in ascending index): _sea_distance on a one-front map.
static func _spawn_distance(m: GenMap, adj: Array[PackedInt64Array]) -> PackedInt64Array:
	if not m.two_front:
		return _sea_distance(m, adj)
	var edge := _spawn_edge(m)
	var dist := PackedInt64Array()
	dist.resize(edge.size())
	dist.fill(-1)
	var queue := PackedInt64Array()
	for i in edge.size():
		if edge[i] == 1:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for j in adj[i]:
			if dist[j] < 0:
				dist[j] = dist[i] + 1
				queue.append(j)
	return dist


## R4: the terrain back to `saved` (the mesh after step 6b) and the GenMap extras of steps 7-9
## cleared, before the next terminal try.
static func _restore(m: GenMap, saved: PackedByteArray) -> void:
	m.terrain = saved.duplicate()
	m.entries.clear()
	m.lighthouse = GenMap.NO_CELL
	m.pockets.clear()
	m.links.clear()
	m.funnel = GenMap.NO_CELL
	m.trunk.clear()
	m.required = PackedByteArray()
	m.entries_drawn = 0
	m.layout_error = ""
	m.funnels.clear()
	m.trunks.clear()


## Step 3, dart throwing: the pool is the land cells in ascending index; draw one, append it,
## drop the pool cells within island_spacing - 1 steps of it; until the pool is empty. Returns
## the seed cells (grid indexes) in draw order.
static func _island_seeds(m: GenMap, rng: MapRng, p: MapGenParams,
		adj: Array[PackedInt64Array]) -> PackedInt64Array:
	var pool := PackedInt64Array()
	for i in m.grid.cell_count():
		if m.terrain[i] == T.ISLAND:
			pool.append(i)
	var seeds := PackedInt64Array()
	while not pool.is_empty():
		var s := pool[rng.pick(pool.size())]
		seeds.append(s)
		for c in _ball(adj, s, p.island_spacing - 1):
			var at := pool.bsearch(c)
			if at < pool.size() and pool[at] == c:
				pool.remove_at(at)
	return seeds


## The cells within `radius` steps of `start` (BFS over neighbours), as grid indexes.
static func _ball(adj: Array[PackedInt64Array], start: int, radius: int) -> PackedInt64Array:
	var out := PackedInt64Array([start])
	var dist := {start: 0}  # lookup only
	var head := 0
	while head < out.size():
		var cur := out[head]
		head += 1
		var d: int = dist[cur]
		if d >= radius:
			continue
		for j in adj[cur]:
			if not dist.has(j):
				dist[j] = d + 1
				out.append(j)
	return out


## Step 4: multi-source BFS over land from the seeds in draw order (FIFO, neighbours() order);
## region id = the seed's draw index, -1 off ISLAND (SEA; on a two-front map also the spine and L).
static func _regions(m: GenMap, adj: Array[PackedInt64Array], seeds: PackedInt64Array) \
		-> PackedInt64Array:
	var region := PackedInt64Array()
	region.resize(m.grid.cell_count())
	region.fill(-1)
	var queue := PackedInt64Array()
	for r in seeds.size():
		region[seeds[r]] = r
		queue.append(seeds[r])
	_flood(m, adj, region, queue)
	return region


## BFS from `queue` (cells already labelled) into unlabelled (-1) ISLAND cells, FIFO.
static func _flood(m: GenMap, adj: Array[PackedInt64Array], region: PackedInt64Array,
		queue: PackedInt64Array) -> void:
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for j in adj[cur]:
			if region[j] < 0 and m.terrain[j] == T.ISLAND:
				region[j] = region[cur]
				queue.append(j)


## The cells each cell touches for the mesh rule: its neighbours, then (in neighbours() order of
## the pair) every cell that meets it at a corner only, i.e. shares with it two neighbours that
## are not adjacent to each other. Square: the 4 diagonals; hex: none (two neighbours of a hex
## cell sharing another cell are adjacent). Without the corner cells a square boundary has
## diagonal-only steps and the mesh is not 4-connected.
static func _touch_table(adj: Array[PackedInt64Array]) -> Array[PackedInt64Array]:
	var out: Array[PackedInt64Array] = []
	for i in adj.size():
		var row := adj[i].duplicate()
		for a in adj[i]:
			for b in adj[i]:
				if b <= a or adj[a].has(b):
					continue
				for x in adj[a]:
					if x != i and adj[b].has(x) and not row.has(x):
						row.append(x)
		out.append(row)
	return out


## Step 5a, the mesh rule (the LT-130 boundary rule, now walkable): a land cell touching (see
## _touch_table) a lower-numbered region is CHANNEL, every other land cell ISLAND. Only ISLAND
## cells are relabelled: the two-front spine (ROCK) and L stay.
static func _mesh(m: GenMap, touch: Array[PackedInt64Array], region: PackedInt64Array) -> void:
	for i in m.grid.cell_count():
		if m.terrain[i] != T.ISLAND:
			continue
		var k := T.ISLAND
		for j in touch[i]:
			if region[j] >= 0 and region[j] < region[i]:
				k = T.CHANNEL
				break
		m.terrain[i] = k


## Step 5b (no draws), on the islands themselves (ISLAND components under the touch relation,
## _touch_table: on square two cells meeting at a corner are one island, LT-141 S22), never on
## whole regions: at
## most size_rounds rounds; a round first fits every island under island_min (ascending first
## cell; _merge_small, uncapped), then splits every island over island_max (ascending first cell,
## on the islands after the merges; _split_big); it stops early when a round changes nothing.
## A final pass fits the islands still under island_min with merges capped at island_max (else
## they dissolve), so a split piece never merges back into an island over the cap. A change that
## would split the channel network (more CHANNEL components than before) is undone.
static func _fit_island_sizes(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array]) -> void:
	for rnd in p.size_rounds:
		var changed := _fit_small(m, p, adj, touch, 0)
		var parts := _channel_parts(m, adj)
		for comp in _land_components(m, touch):
			if comp.size() > p.island_max:
				var r := _split_big(m, adj, touch, comp, parts)
				if r >= 0:
					parts = r
					changed = true
		if not changed:
			break
	_fit_small(m, p, adj, touch, p.island_max)


## One pass of _merge_small over every island under island_min, ascending first cell, with merges
## capped at `cap` cells (0: no cap). True when anything changed.
static func _fit_small(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array], cap: int) -> bool:
	var changed := false
	var comps := _land_components(m, touch)
	var label := PackedInt64Array()
	label.resize(m.grid.cell_count())
	label.fill(-1)
	for k in comps.size():
		for i in comps[k]:
			label[i] = k
	var alive := _bytes(comps.size(), 1)
	var parts := _channel_parts(m, adj)
	for k in comps.size():
		if alive[k] == 1 and comps[k].size() < p.island_min:
			var r := _merge_small(m, adj, touch, comps, label, alive, k, parts, cap)
			if r >= 0:
				parts = r
				changed = true
	return changed


## Fits the small island `k`: merges it into a neighbouring island `d`, smallest first (ties by
## the lowest first cell), by turning ISLAND every bridge cell: a CHANNEL cell adjacent to both
## islands whose touching ISLAND cells all belong to `k` or `d` (so no third island joins). A
## merge that splits the channel network, or (cap > 0) gives more than `cap` cells, is skipped and
## the next `d` is tried. With no merge left,
## the island dissolves into CHANNEL when it is adjacent to the channel network (step 6 thins the
## blob to ROCK; no ring is left around it). Returns the new CHANNEL component count, or -1 when
## nothing changed.
static func _merge_small(m: GenMap, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array], comps: Array[PackedInt64Array], label: PackedInt64Array,
		alive: PackedByteArray, k: int, parts: int, cap: int) -> int:
	# bridges per neighbouring island, cells in ascending index
	var targets := PackedInt64Array()
	var bridges: Array[PackedInt64Array] = []
	var near_channel := false
	var cand := PackedInt64Array()
	for i in comps[k]:
		for x in adj[i]:
			if m.terrain[x] == T.CHANNEL and not cand.has(x):
				cand.append(x)
	cand.sort()
	near_channel = not cand.is_empty()
	for x in cand:
		var d := -1
		var ok := true
		for y in touch[x]:
			if m.terrain[y] != T.ISLAND or label[y] == k:
				continue
			if d < 0:
				d = label[y]
			elif label[y] != d:
				ok = false
				break
		if not ok or d < 0:
			continue
		var adj_d := false
		for y in adj[x]:
			if m.terrain[y] == T.ISLAND and label[y] == d:
				adj_d = true
				break
		if not adj_d:
			continue
		var at := targets.find(d)
		if at < 0:
			targets.append(d)
			bridges.append(PackedInt64Array([x]))
		else:
			bridges[at].append(x)
	# try targets smallest first, ties by the lowest first cell (comps are in that order)
	var order := range(targets.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var sa := comps[targets[a]].size()
		var sb := comps[targets[b]].size()
		return sa < sb or (sa == sb and targets[a] < targets[b]))
	for o: int in order:
		var d := targets[o]
		if cap > 0 and comps[d].size() + comps[k].size() + bridges[o].size() > cap:
			continue
		for x in bridges[o]:
			m.terrain[x] = T.ISLAND
		var after := _channel_parts(m, adj)
		if after > parts:
			for x in bridges[o]:
				m.terrain[x] = T.CHANNEL
			continue
		var merged := comps[d]
		merged.append_array(comps[k])
		merged.append_array(bridges[o])
		comps[d] = merged
		for i in merged:
			label[i] = d
		alive[k] = 0
		return after
	if not near_channel:
		return -1
	for i in comps[k]:
		m.terrain[i] = T.CHANNEL
		label[i] = -1
	alive[k] = 0
	return _channel_parts(m, adj)


## Splits the big island `comp`: `a` = its cell farthest (steps inside the island, ties by lowest
## index) from its lowest cell, `b` = the one farthest from `a`; a two-source BFS inside the
## island from a then b (FIFO) gives two sides; the larger side's cells touching the smaller side
## become CHANNEL (the cut); when that cut touches no CHANNEL cell or splits the channel network
## it is undone and the smaller side's cut is tried (ties: side b's first). A piece under
## island_min is fitted by the next round or the final pass. Returns the new CHANNEL component
## count, or -1 when nothing changed.
static func _split_big(m: GenMap, adj: Array[PackedInt64Array], touch: Array[PackedInt64Array],
		comp: PackedInt64Array, parts: int) -> int:
	var a := _farthest(m, touch, comp[0])
	var b := _farthest(m, touch, a)
	var side := {a: 0, b: 1}  # lookup only
	var queue := PackedInt64Array([a, b])
	var count := PackedInt64Array([1, 1])
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for j in touch[cur]:
			if m.terrain[j] == T.ISLAND and not side.has(j):
				side[j] = side[cur]
				count[side[cur]] += 1
				queue.append(j)
	var big := 1 if count[1] >= count[0] else 0
	for cut_side in [big, 1 - big]:
		var cut := PackedInt64Array()
		for i in comp:
			if side[i] != cut_side:
				continue
			for j in touch[i]:
				if side.get(j, cut_side) != cut_side:
					cut.append(i)
					break
		var joins := false
		for i in cut:
			for j in adj[i]:
				if m.terrain[j] == T.CHANNEL:
					joins = true
		if cut.is_empty() or not joins:
			continue
		for i in cut:
			m.terrain[i] = T.CHANNEL
		var after := _channel_parts(m, adj)
		if after <= parts:
			return after
		for i in cut:
			m.terrain[i] = T.ISLAND
	return -1


## The ISLAND cell of `start`'s island farthest from it in steps inside the island (BFS), ties
## by the lowest index.
static func _farthest(m: GenMap, adj: Array[PackedInt64Array], start: int) -> int:
	var dist := {start: 0}  # lookup only
	var queue := PackedInt64Array([start])
	var best := start
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var d: int = dist[cur]
		if d > dist[best] or (d == dist[best] and cur < best):
			best = cur
		for j in adj[cur]:
			if m.terrain[j] == T.ISLAND and not dist.has(j):
				dist[j] = d + 1
				queue.append(j)
	return best


## Step 5c: every CHANNEL component but the largest (ties: the one with the lowest first cell)
## becomes ROCK, so the mesh is one connected network. The initial mesh leaves such bits (1-5
## cells) in map corners on about 1 map in 10; step 5b never adds one. On a two-front map the
## largest component is kept per side (GenMap.side_of its first cell; L is not CHANNEL and the
## spine separates the sides, so no component spans both), else one side would be erased.
static func _keep_main_channel(m: GenMap, adj: Array[PackedInt64Array]) -> void:
	var n := m.grid.cell_count()
	var comp := PackedInt64Array()
	comp.resize(n)
	comp.fill(-1)
	var sizes := PackedInt64Array()
	var comp_side := PackedInt64Array()  # GenMap.side_of the component's first cell (0 one-front)
	var cells := m.grid.cells()
	var stack := PackedInt64Array()
	for i in n:
		if comp[i] >= 0 or m.terrain[i] != T.CHANNEL:
			continue
		var k := sizes.size()
		sizes.append(0)
		comp_side.append(m.side_of(cells[i]))
		comp[i] = k
		stack.append(i)
		while not stack.is_empty():
			var cur := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			sizes[k] += 1
			for j in adj[cur]:
				if comp[j] < 0 and m.terrain[j] == T.CHANNEL:
					comp[j] = k
					stack.append(j)
	if sizes.size() < 2:
		return
	var main := PackedInt64Array([-1, -1, -1])  # by side + 1
	for k in sizes.size():
		var sd := comp_side[k] + 1
		if main[sd] < 0 or sizes[k] > sizes[main[sd]]:
			main[sd] = k
	for i in n:
		if comp[i] >= 0 and comp[i] != main[comp_side[comp[i]] + 1]:
			m.terrain[i] = T.ROCK


## The number of CHANNEL components (BFS over neighbours). L counts as CHANNEL: on a two-front
## map it is placed before step 5b and joins the two sides, so a 5b change that cuts L off from
## a side is undone like any other split (one-front maps have no L before step 7).
static func _channel_parts(m: GenMap, adj: Array[PackedInt64Array]) -> int:
	var n := m.grid.cell_count()
	var seen := _bytes(n)
	var parts := 0
	var stack := PackedInt64Array()
	for i in n:
		if seen[i] == 1 or (m.terrain[i] != T.CHANNEL and m.terrain[i] != T.LIGHTHOUSE):
			continue
		parts += 1
		seen[i] = 1
		stack.append(i)
		while not stack.is_empty():
			var cur := stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			for j in adj[cur]:
				if seen[j] == 0 and (m.terrain[j] == T.CHANNEL or m.terrain[j] == T.LIGHTHOUSE):
					seen[j] = 1
					stack.append(j)
	return parts


## Step 6 (and after steps 7 and 10): worklist thinning. A CHANNEL cell with >= 2 walkable
## neighbours becomes ROCK when its walkable neighbours stay linked without it (adjacent, or
## sharing a walkable neighbour other than it). The worklist pops the lowest index (binary
## heap); a removal pushes the removed cell's CHANNEL neighbours. ENTRY and L are never removed.
static func _thin(m: GenMap, adj: Array[PackedInt64Array], start: PackedInt64Array) -> void:
	var walk := _walk_flags(m)
	var heap := PackedInt64Array()
	for i in start:
		SegmentGraph.heap_push(heap, i)
	var last := -1
	while not heap.is_empty():
		var i := SegmentGraph.heap_pop(heap)
		if i == last or m.terrain[i] != T.CHANNEL:
			continue
		last = i
		var w := PackedInt64Array()
		for j in adj[i]:
			if walk[j] == 1:
				w.append(j)
		if w.size() < 2 or not _stays_linked(adj, walk, i, w):
			continue
		m.terrain[i] = T.ROCK
		walk[i] = 0
		last = -1
		for j in w:
			if m.terrain[j] == T.CHANNEL:
				SegmentGraph.heap_push(heap, j)


## Step 6b: dead-end runs of the mesh that can never be a pocket close to ROCK: a run from a
## dead-end cell along chain cells to a node, with no cell next to SEA (coast lines stay: entry
## candidates), shorter than pocket_len_min or with its mouth (the cell at the node) farther
## than pocket_sea_steps from the sea. Their spurs made the run's node a junction, and
## adjacent junctions merged into node clusters that left too few corridor nodes for a loop
## (LT-141 S17). Then thinning around the freed nodes; repeated until nothing changes. Runs
## with a cell in the L zone stay (L is drawn there, step 7); when the L zone still ends with
## no mesh cell, the mesh goes back to how it was before the pruning (no S4 from pruning).
## Two-front (LT-168 §1.2): "the sea" is the side's spawn edge (_spawn_edge: the east SEA, and
## text column 0 on the land side); no L zone (L is fixed), so no restore.
static func _prune_spurs(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array]) -> void:
	var before := m.terrain.duplicate()
	var cells := m.grid.cells()
	var sea := _spawn_distance(m, adj)
	var edge := _spawn_edge(m)
	var changed := true
	while changed:
		changed = false
		var walk := _walk_flags(m)
		var freed := PackedInt64Array()
		for i in m.grid.cell_count():
			if m.terrain[i] != T.CHANNEL or _walk_degree(adj, walk, i) != 1:
				continue
			var run := PackedInt64Array([i])
			var prev := -1
			var cur := i
			var node := -1
			var coast := false
			while true:
				for j in adj[cur]:
					coast = coast or edge[j] == 1
				var nxt := -1
				for j in adj[cur]:
					if walk[j] == 1 and j != prev:
						nxt = j
						break
				if nxt < 0:
					break
				if _walk_degree(adj, walk, nxt) != 2 or m.terrain[nxt] != T.CHANNEL:
					node = nxt
					break
				prev = cur
				cur = nxt
				run.append(cur)
			if node < 0 or coast or _walk_degree(adj, walk, node) < 3:
				continue
			var l_zone := false
			for c in run:
				l_zone = l_zone or _in_l_zone(m, p, cells, c)
			if l_zone:
				continue
			if run.size() >= p.pocket_len_min and sea[run[run.size() - 1]] <= p.pocket_sea_steps:
				continue
			for c in run:
				m.terrain[c] = T.ROCK
				walk[c] = 0
			freed.append(node)
			changed = true
		_thin(m, adj, freed)
	if m.two_front:
		return  # L is placed already (step 1): no L zone to keep
	for i in m.grid.cell_count():
		if m.terrain[i] == T.CHANNEL and _in_l_zone(m, p, cells, i):
			return
	m.terrain = before


## Whether grid index `i` lies in the L zone: text x in [1, l_zone_x], y in the middle half.
## Never on a two-front map.
@warning_ignore("integer_division")
static func _in_l_zone(m: GenMap, p: MapGenParams, cells: Array[Vector2i], i: int) -> bool:
	if m.two_front:
		return false  # L is fixed on the spine (LT-168 §1.1)
	var t := m.grid.text_of(cells[i])
	var h := p.height
	return t.x >= 1 and t.x <= p.l_zone_x and t.y >= h / 4 and t.y <= h - 1 - h / 4


## The walkable neighbours of `c` under `walk`.
static func _walk_degree(adj: Array[PackedInt64Array], walk: PackedByteArray, c: int) -> int:
	var n := 0
	for j in adj[c]:
		n += walk[j]
	return n


## Whether the cells `w` (walkable neighbours of `c`) form one group under SegmentGraph.linked.
static func _stays_linked(adj: Array[PackedInt64Array], walk: PackedByteArray, c: int,
		w: PackedInt64Array) -> bool:
	var group := PackedInt64Array()
	group.resize(w.size())
	for a in w.size():
		group[a] = a
	for a in w.size():
		for b in range(a + 1, w.size()):
			if group[a] != group[b] and SegmentGraph.linked(adj, walk, c, w[a], w[b]):
				var from := group[b]
				var to := group[a]
				for x in w.size():
					if group[x] == from:
						group[x] = to
	for a in w.size():
		if group[a] != group[0]:
			return false
	return true


static func _walk_flags(m: GenMap) -> PackedByteArray:
	var walk := PackedByteArray()
	walk.resize(m.grid.cell_count())
	for i in walk.size():
		var k := m.terrain[i]
		walk[i] = 1 if k == T.CHANNEL or k == T.ENTRY or k == T.LIGHTHOUSE else 0
	return walk


## Step 7: L = a drawn mesh cell with text x in [1, l_zone_x], y in the middle half (none: S4);
## k = randi_range(entries_min, entries_max) row bands, per band one drawn mesh cell next to SEA
## and not next to a placed entry; when the band has none, one drawn inlet (R1, _inlet_ok: an
## ISLAND cell next to SEA and to the mesh); none of either: nothing placed, S2. Then thinning
## around the terminals.
## False when the attempt cannot go on.
@warning_ignore("integer_division")
static func _terminals(m: GenMap, rng: MapRng, p: MapGenParams,
		adj: Array[PackedInt64Array], touch: Array[PackedInt64Array]) -> bool:
	var g := m.grid
	var cells := g.cells()
	var h := p.height
	var lc := PackedInt64Array()
	for i in g.cell_count():
		if m.terrain[i] == T.CHANNEL and _in_l_zone(m, p, cells, i):
			lc.append(i)
	if lc.is_empty():
		m.layout_error = "S4: no mesh cell in the L zone"
		return false
	var li := lc[rng.pick(lc.size())]
	m.lighthouse = cells[li]
	m.terrain[li] = T.LIGHTHOUSE
	var k := rng.randi_range(p.entries_min, p.entries_max)
	m.entries_drawn = k
	for band in k:
		var lo := band * h / k
		var hi := (band + 1) * h / k - 1
		var ec := PackedInt64Array()
		var inlets := PackedInt64Array()
		for i in g.cell_count():
			var y := g.text_of(cells[i]).y
			if y < lo or y > hi or (m.terrain[i] != T.CHANNEL and m.terrain[i] != T.ISLAND):
				continue
			var at_sea := false
			var at_mesh := false
			var at_entry := false
			for j in adj[i]:
				at_sea = at_sea or m.terrain[j] == T.SEA
				at_mesh = at_mesh or m.terrain[j] == T.CHANNEL
				at_entry = at_entry or m.terrain[j] == T.ENTRY
			if not at_sea or at_entry:
				continue
			if m.terrain[i] == T.CHANNEL:
				ec.append(i)
			elif at_mesh:
				inlets.append(i)
		if ec.is_empty():
			for i in inlets:
				if _inlet_ok(m, p, adj, touch, i):
					ec.append(i)
		if ec.is_empty():
			continue
		var e := ec[rng.pick(ec.size())]
		m.terrain[e] = T.ENTRY
		m.entries.append(cells[e])
	if m.entries.size() < k:
		return false  # S2
	var around := PackedInt64Array()
	for j in adj[li]:
		if m.terrain[j] == T.CHANNEL:
			around.append(j)
	for e in m.entries:
		for j in adj[g.index(e)]:
			if m.terrain[j] == T.CHANNEL:
				around.append(j)
	_thin(m, adj, around)
	return true


## R1: whether ISLAND cell `i` can become an ENTRY inlet: its island (under `touch`, as step 5b)
## has more than island_min cells and stays one piece without it (so islands stay in range and none splits), and the
## mesh around it stays thin with it walkable (no chain cell within 2 steps fails §1.1).
static func _inlet_ok(m: GenMap, p: MapGenParams, adj: Array[PackedInt64Array],
		touch: Array[PackedInt64Array], i: int) -> bool:
	var n := m.grid.cell_count()
	var seen := _bytes(n)
	var comp := PackedInt64Array([i])
	seen[i] = 1
	var head := 0
	while head < comp.size():
		var cur := comp[head]
		head += 1
		for j in touch[cur]:
			if seen[j] == 0 and m.terrain[j] == T.ISLAND:
				seen[j] = 1
				comp.append(j)
	if comp.size() <= p.island_min:
		return false
	var rest := _bytes(n)  # the island without i, from i's first island neighbour
	rest[i] = 1
	var part := PackedInt64Array()
	for j in touch[i]:
		if m.terrain[j] == T.ISLAND:
			part.append(j)
			rest[j] = 1
			break
	head = 0
	while head < part.size():
		var cur := part[head]
		head += 1
		for j in touch[cur]:
			if rest[j] == 0 and m.terrain[j] == T.ISLAND:
				rest[j] = 1
				part.append(j)
	if part.size() != comp.size() - 1:
		return false
	var was := m.terrain[i]
	m.terrain[i] = T.ENTRY
	var walk := _walk_flags(m)
	var ok := true
	var near := PackedInt64Array()
	for j in adj[i]:
		near.append(j)
		near.append_array(adj[j])
	for c in near:
		if not ok or m.terrain[c] != T.CHANNEL:
			continue
		var w := PackedInt64Array()
		for j in adj[c]:
			if walk[j] == 1:
				w.append(j)
		ok = not (w.size() == 2 and SegmentGraph.linked(adj, walk, c, w[0], w[1]))
	m.terrain[i] = was
	return ok


## Step 9: trunk, corridors, required loops, pockets on the mesh graph. Sets GenMap.funnel,
## trunk, links, pockets, required; S1 / S5 / S6 go to layout_error. Returns what step 10
## needs: "rq", "funnel", "pocket" (PackedByteArray by segment number), "close_node",
## "terminal" (PackedByteArray by node number), "protect" (PackedInt64Array: per corridor in
## entry order, the corridor segment its required loop protects, R2), "rq_node". A two-front map
## (LT-168 §1.4 steps 8-10) runs it per side, west first, each with its own F, trunk, corridors,
## loops and pockets, and merges the outputs (OR; "protect" by global entry index).
static func _required(m: GenMap, rng: MapRng, p: MapGenParams, sg: SegmentGraph,
		weights: PackedInt64Array) -> Dictionary:
	if not m.two_front:
		return _required_side(m, rng, p, sg, weights, 0)
	var g := m.grid
	var ns := sg.segments.size()
	var nn := sg.node_ids.size()
	var out := {"rq": _bytes(ns), "funnel": _bytes(ns), "pocket": _bytes(ns),
		"close_node": _bytes(nn), "terminal": _bytes(nn), "protect": PackedInt64Array(),
		"rq_node": _bytes(nn)}
	var protect := PackedInt64Array()
	protect.resize(m.entries.size())
	protect.fill(NONE)
	for side in [-1, 1]:
		var at := m.trunk.size()
		var r := _required_side(m, rng, p, sg, weights, side)
		if m.layout_error != "":
			return out
		m.funnels.append(m.funnel)
		m.trunks.append(m.trunk.slice(at))
		for key in ["rq", "funnel", "pocket", "close_node", "terminal", "rq_node"]:
			var dst: PackedByteArray = out[key]
			var src: PackedByteArray = r[key]
			for i in dst.size():
				dst[i] = dst[i] | src[i]
			out[key] = dst
		var side_protect: PackedInt64Array = r["protect"]
		var j := 0
		for ei in m.entries.size():
			if m.side_of(m.entries[ei]) == side:
				protect[ei] = side_protect[j]
				j += 1
	out["protect"] = protect
	var rq: PackedByteArray = out["rq"]
	var rq_node: PackedByteArray = out["rq_node"]
	m.required = _bytes(g.cell_count())
	for k in ns:
		if rq[k] == 1:
			for c in sg.segments[k].cells:
				m.required[g.index(c)] = 1
	for v in nn:
		if rq_node[v] == 1:
			for c: Vector2i in sg.node_cells[v]:
				m.required[g.index(c)] = 1
	return out


## _required on one side: 0 = the whole map (one-front), -1 west, 1 east (only that side's
## entries, segments and nodes; the funnel target lies funnel_steps from L toward the side's
## spawn edge; pocket mouths are measured from the side's spawn edge, _spawn_distance).
@warning_ignore("integer_division")
static func _required_side(m: GenMap, rng: MapRng, p: MapGenParams, sg: SegmentGraph,
		weights: PackedInt64Array, side: int) -> Dictionary:
	var g := m.grid
	var ns := sg.segments.size()
	var nn := sg.node_ids.size()
	var on_side := _bytes(ns, 1)  # segment k lies on this side
	var entries: Array[Vector2i] = []
	for e in m.entries:
		if side == 0 or m.side_of(e) == side:
			entries.append(e)
	if side != 0:
		for k in ns:
			if m.side_of(sg.segments[k].cells[0]) != side:
				on_side[k] = 0
	var rq := _bytes(ns)
	var funnel := _bytes(ns)
	var pocket := _bytes(ns)
	var rq_node := _bytes(nn)
	var close_node := _bytes(nn)
	var terminal := _bytes(nn)
	var out := {"rq": rq, "funnel": funnel, "pocket": pocket, "close_node": close_node,
		"terminal": terminal, "protect": PackedInt64Array(), "rq_node": rq_node}
	var cellw := PackedInt64Array()  # a segment walked = its cells + the step into the next node
	for s in sg.segments:
		cellw.append(s.cells.size() + 1)
	var ln := sg.node_of(m.lighthouse)
	terminal[ln] = 1
	var entry_nodes := PackedInt64Array()
	var sum_y := 0
	for e in entries:
		entry_nodes.append(sg.node_of(e))
		terminal[sg.node_of(e)] = 1
		sum_y += g.text_of(e).y
	# trunk: F = the node nearest the target at >= floor_cells + 1 cells from L, then L -> F
	var allowed := on_side.duplicate()
	for k in ns:
		var s := sg.segments[k]
		if (s.a != NONE and s.a != ln and terminal[s.a] == 1) \
				or (s.b != NONE and s.b != ln and terminal[s.b] == 1):
			allowed[k] = 0
	var lt := g.text_of(m.lighthouse)
	var tx := maxi(lt.x - p.funnel_steps, 0) if side < 0 \
		else mini(lt.x + p.funnel_steps, p.width - 1)
	var target := g.cell_of_text(tx, sum_y / entries.size())
	var dl: PackedInt64Array = sg.dijkstra(ln, cellw, allowed)["dist"]
	var f := NONE
	var f_d := -1
	for v in nn:
		if terminal[v] == 1 or dl[v] < p.floor_cells + 1:
			continue
		var d := g.steps(sg.node_cells[v][0], target)
		if f == NONE or d < f_d:
			f = v
			f_d = d
	if f == NONE:
		m.layout_error = "S1: no funnel node at %d cells from L" % (p.floor_cells + 1)
		return out
	var trunk := sg.shortest(ln, f, weights, allowed)
	rq_node[ln] = 1
	var at := ln
	for k in trunk:
		rq[k] = 1
		var s := sg.segments[k]
		var seg_cells: Array[Vector2i] = s.cells.duplicate()
		if s.a != at:
			seg_cells.reverse()
		m.trunk.append_array(seg_cells)
		at = sg.other_end(k, at)
		rq_node[at] = 1
	# GenMap.funnel: the cell of F the trunk leaves from (a node can be a cluster of several
	# cells; its lowest cell may lie away from every route), ties by the lowest index
	var g_end: Vector2i = m.trunk[m.trunk.size() - 1]
	for c: Vector2i in sg.node_cells[f]:
		if g.steps(c, g_end) == 1:
			m.funnel = c
			break
	var trunk_node := rq_node.duplicate()
	# funnel zone: non-trunk segments with a cell within funnel_steps - 1 steps of L, or with an
	# end at a trunk node other than F (else a route could join the trunk below F, LT-141 S12)
	for k in ns:
		if rq[k] == 1 or on_side[k] == 0:
			continue
		var s := sg.segments[k]
		if (s.a != NONE and s.a != f and trunk_node[s.a] == 1) \
				or (s.b != NONE and s.b != f and trunk_node[s.b] == 1):
			funnel[k] = 1
			continue
		for c in s.cells:
			if g.steps(c, m.lighthouse) <= p.funnel_steps - 1:
				funnel[k] = 1
				break
	# corridors: entry -> F avoiding the funnel zone and trunk nodes other than F
	var c_allowed := on_side.duplicate()
	for k in ns:
		var s := sg.segments[k]
		if funnel[k] == 1 or rq[k] == 1 or (s.a != NONE and s.a != f and trunk_node[s.a] == 1) \
				or (s.b != NONE and s.b != f and trunk_node[s.b] == 1):
			c_allowed[k] = 0
	var corridors: Array[PackedInt64Array] = []
	var corridor_nodes: Array[PackedInt64Array] = []
	for ei in entry_nodes.size():
		var path := sg.shortest(entry_nodes[ei], f, weights, c_allowed)
		if path.is_empty():
			m.layout_error = "S1: entry %d has no corridor to F" % ei
			return out
		var nodes := PackedInt64Array([entry_nodes[ei]])
		for k in path:
			rq[k] = 1
			nodes.append(sg.other_end(k, nodes[nodes.size() - 1]))
		for v in nodes:
			rq_node[v] = 1
		corridors.append(path)
		corridor_nodes.append(nodes)
	# required loops: one per corridor in entry order, then extra up to the drawn total
	var in_zone := _bytes(nn)
	for v in nn:
		for c: Vector2i in sg.node_cells[v]:
			if g.steps(c, m.lighthouse) <= p.funnel_steps - 1:
				in_zone[v] = 1
	var total := maxi(rng.randi_range(p.loops_min, p.loops_max), corridors.size())
	var protect := PackedInt64Array()  # per corridor: the segment its loop protects (R2, R3)
	for li in total:
		var ci := li % corridors.size()
		var loops := _ear_candidates(m, sg, corridors[ci], corridor_nodes[ci],
			g.index(entries[ci]), rq, rq_node, funnel, in_zone, f, p)
		if loops.is_empty():
			if li < corridors.size():
				m.layout_error = "S5: corridor %d has no loop candidate" % ci
				return out
			continue
		var chosen: Array = loops[rng.pick(loops.size())]
		if li < corridors.size():
			protect.append(chosen[3])
		for k: int in chosen[2]:
			rq[k] = 1
			rq_node[sg.segments[k].a] = 1
			rq_node[sg.segments[k].b] = 1
		m.links.append_array([sg.node_cells[chosen[0]][0], sg.node_cells[chosen[1]][0]])
	# pockets: stubs and one-end-on-Rq segments, length in range, mouth near the sea
	var count := rng.randi_range(p.pockets_min, p.pockets_max)
	var sea := _spawn_distance(m, sg.adj)
	var cands: Array = []  # of [segment number, far node or NONE, cells mouth first]
	for k in ns:
		var s := sg.segments[k]
		if on_side[k] == 0 or rq[k] == 1 or funnel[k] == 1 or s.cells.size() < p.pocket_len_min \
				or s.cells.size() > p.pocket_len_max or s.a == s.b:
			continue
		var seg_cells: Array[Vector2i] = s.cells.duplicate()
		var far := NONE
		if s.stub:
			if s.a == NONE or rq_node[s.a] == 0:
				continue
		elif rq_node[s.a] == 1 and rq_node[s.b] == 0:
			far = s.b
		elif rq_node[s.b] == 1 and rq_node[s.a] == 0:
			far = s.a
			seg_cells.reverse()
		else:
			continue
		var d := sea[g.index(seg_cells[0])]
		if d >= 0 and d <= p.pocket_sea_steps:
			cands.append([k, far, seg_cells])
	if cands.size() < p.pockets_min:
		m.layout_error = "S6: %d pocket candidates (need %d)" % [cands.size(), p.pockets_min]
		return out
	for q in count:
		if cands.is_empty():
			break
		var i := rng.pick(cands.size())
		var drawn: Array = cands[i]
		cands.remove_at(i)
		rq[drawn[0]] = 1
		pocket[drawn[0]] = 1
		if drawn[1] != NONE:
			close_node[drawn[1]] = 1
		m.pockets.append(drawn[2])
	out["protect"] = protect
	# the viewer's Rq shade
	m.required = _bytes(g.cell_count())
	for k in ns:
		if rq[k] == 1:
			for c in sg.segments[k].cells:
				m.required[g.index(c)] = 1
	for v in nn:
		if rq_node[v] == 1:
			for c: Vector2i in sg.node_cells[v]:
				m.required[g.index(c)] = 1
	return out


## Cells walkable by BFS over `mask` (1 = open) from `src` grid indexes; -1 unreached.
static func _bfs(adj: Array[PackedInt64Array], mask: PackedByteArray, src: PackedInt64Array,
		parent: PackedInt64Array = PackedInt64Array()) -> PackedInt64Array:
	var dist := PackedInt64Array()
	dist.resize(mask.size())
	dist.fill(-1)
	var want_parent := parent.size() == mask.size()
	var q := PackedInt64Array()
	for s in src:
		if mask[s] == 1 and dist[s] < 0:
			dist[s] = 0
			q.append(s)
	var head := 0
	while head < q.size():
		var u := q[head]
		head += 1
		for v in adj[u]:
			if mask[v] == 1 and dist[v] < 0:
				dist[v] = dist[u] + 1
				if want_parent:
					parent[v] = u
				q.append(v)
	return dist


## The node cell of `v` next to segment k's end at v (grid index).
static func _end_cell(sg: SegmentGraph, k: int, v: int) -> int:
	var s := sg.segments[k]
	var c: Vector2i = s.cells[0] if s.a == v else s.cells[s.cells.size() - 1]
	for x: Vector2i in sg.node_cells[v]:
		if sg.grid.steps(x, c) == 1:
			return sg.grid.index(x)
	return sg.grid.index(sg.node_cells[v][0])


## R2, the loop candidates of one corridor (ears): from each corridor node a outside the funnel
## zone, simple paths (DFS, (node, length) labels pruned) through segments not in Rq and not in
## the funnel zone, interior nodes off Rq, ending at the first Rq node b != a (any part of Rq:
## its own corridor, another corridor, an earlier loop, F; never another funnel-zone node), at
## most loop_len_max walked cells (node clusters crossed by grid steps). Kept when, over the Rq
## cells plus the ear (BFS from the entry and from L), the ear is no shortcut for the entry and
## blocking the corridor segment leaving a toward F (the protected segment) makes the entry
## walk >= c5_d more cells, finite. The shortest kept ear per (a, b) (the first found on a
## tie); a ascending along the corridor, then b ascending. [a, b, segment path, protected
## segment] each.
static func _ear_candidates(m: GenMap, sg: SegmentGraph, corridor: PackedInt64Array,
		nodes: PackedInt64Array, entry_cell: int, rq: PackedByteArray, rq_node: PackedByteArray,
		funnel: PackedByteArray, in_zone: PackedByteArray, f: int, p: MapGenParams) -> Array:
	var g := m.grid
	var nn := sg.node_ids.size()
	var ns := rq.size()
	var allowed := _bytes(ns, 1)
	var mask := _bytes(g.cell_count())
	for k in ns:
		if rq[k] == 1 or funnel[k] == 1:
			allowed[k] = 0
		if rq[k] == 1:
			for c in sg.segments[k].cells:
				mask[g.index(c)] = 1
	for v in nn:
		if rq_node[v] == 1:
			for c: Vector2i in sg.node_cells[v]:
				mask[g.index(c)] = 1
	var lc := g.index(m.lighthouse)
	var d_e := _bfs(sg.adj, mask, PackedInt64Array([entry_cell]))
	var d_l := _bfs(sg.adj, mask, PackedInt64Array([lc]))
	var x0 := d_e[lc]
	var lmax := p.loop_len_max
	var cells := g.cells()
	var out: Array = []
	for idx in corridor.size():
		var a := nodes[idx]
		if in_zone[a] == 1:
			continue
		var raw: Array = []  # [b, plen, ca, cb, path], in DFS order
		var seen := _bytes(nn)
		var label := _bytes(nn * (lmax + 1))
		seen[a] = 1
		var ctx := {"f": f, "allowed": allowed, "rq_node": rq_node, "in_zone": in_zone,
			"seen": seen, "label": label, "lmax": lmax, "raw": raw, "cells": cells}
		for k in sg.node_segs[a]:
			if allowed[k] == 0:
				continue
			var v := sg.other_end(k, a)
			if v == NONE or v == a or seen[v] == 1:
				continue
			var nl := sg.segments[k].cells.size() + 1
			if nl > lmax:
				continue
			seen[v] = 1
			_ear_dfs(sg, ctx, v, _end_cell(sg, k, v), nl, PackedInt64Array([k]),
				_end_cell(sg, k, a))
			seen[v] = 0
		if raw.is_empty():
			continue
		var minus := mask.duplicate()
		for c in sg.segments[corridor[idx]].cells:
			minus[g.index(c)] = 0
		var e_m := _bfs(sg.adj, minus, PackedInt64Array([entry_cell]))
		var l_m := _bfs(sg.adj, minus, PackedInt64Array([lc]))
		var best_len := PackedInt64Array()  # per node b: the shortest kept ear, -1 none
		best_len.resize(nn)
		best_len.fill(-1)
		var best_path: Array[PackedInt64Array] = []
		best_path.resize(nn)
		for r: Array in raw:
			var b: int = r[0]
			var plen: int = r[1]
			var ca: int = r[2]
			var cb: int = r[3]
			var x := _min_pos(x0, _min_pos(_sum3(d_e[ca], plen, d_l[cb]), _sum3(d_e[cb], plen, d_l[ca])))
			if x != x0:
				continue
			var y := _min_pos(e_m[lc], _min_pos(_sum3(e_m[ca], plen, l_m[cb]),
				_sum3(e_m[cb], plen, l_m[ca])))
			if y < 0 or y - x < p.c5_d:
				continue
			if best_len[b] < 0 or plen < best_len[b]:
				best_len[b] = plen
				best_path[b] = r[4]
		for b in nn:
			if best_len[b] >= 0:
				out.append([a, b, best_path[b], corridor[idx]])
	return out


## R2 DFS step: at node u, entered at cell cin after plen walked cells; an Rq node ends the
## ear (recorded in ctx "raw" unless it is a funnel-zone node other than F), else every allowed
## segment to an unseen node within loop_len_max, each (node, length) label once.
static func _ear_dfs(sg: SegmentGraph, ctx: Dictionary, u: int, cin: int, plen: int,
		path: PackedInt64Array, ca: int) -> void:
	var rq_node: PackedByteArray = ctx["rq_node"]
	if rq_node[u] == 1:
		var in_zone: PackedByteArray = ctx["in_zone"]
		if in_zone[u] == 1 and u != ctx["f"]:
			return
		var raw: Array = ctx["raw"]
		raw.append([u, plen, ca, cin, path.duplicate()])
		return
	var allowed: PackedByteArray = ctx["allowed"]
	var seen: PackedByteArray = ctx["seen"]
	var label: PackedByteArray = ctx["label"]
	var lmax: int = ctx["lmax"]
	var cells: Array[Vector2i] = ctx["cells"]
	for k in sg.node_segs[u]:
		if allowed[k] == 0:
			continue
		var v := sg.other_end(k, u)
		if v == NONE or v == u or seen[v] == 1:
			continue
		var cout := _end_cell(sg, k, u)
		var nl := plen + sg.grid.steps(cells[cin], cells[cout]) + sg.segments[k].cells.size() + 1
		if nl > lmax:
			continue
		var li := v * (lmax + 1) + nl
		if label[li] == 1:
			continue
		label[li] = 1
		seen[v] = 1
		path.append(k)
		_ear_dfs(sg, ctx, v, _end_cell(sg, k, v), nl, path, ca)
		path.resize(path.size() - 1)
		seen[v] = 0


static func _sum3(x: int, y: int, z: int) -> int:
	return -1 if x < 0 or y < 0 or z < 0 else x + y + z


static func _min_pos(x: int, y: int) -> int:
	if x < 0:
		return y
	if y < 0:
		return x
	return mini(x, y)


## R3, the D-zone, share-independent: with every optional segment open (funnel zone closed),
## per corridor in entry order, while blocking its protected segment leaves the entry a detour
## < c5_d (or a shortest walk avoids it), the first optional segment on the shortest walk
## avoiding it (BFS parents) joins the zone; at most D_ZONE_ROUNDS per corridor. Returns
## PackedByteArray by segment number, 1 = in the zone (closed at every share).
static func _d_zone(m: GenMap, p: MapGenParams, sg: SegmentGraph, rq: PackedByteArray,
		funnel: PackedByteArray, protect: PackedInt64Array) -> PackedByteArray:
	var g := m.grid
	var zone := _bytes(rq.size())
	var mask := _bytes(g.cell_count())
	for i in g.cell_count():
		if m.terrain[i] == T.CHANNEL or m.terrain[i] == T.ENTRY or m.terrain[i] == T.LIGHTHOUSE:
			mask[i] = 1
	for k in rq.size():
		if funnel[k] == 1:
			for c in sg.segments[k].cells:
				mask[g.index(c)] = 0
	var lc := g.index(m.lighthouse)
	var all_cells := g.cells()
	for ci in protect.size():
		if ci >= m.entries.size():
			break
		var ec := g.index(m.entries[ci])
		var sk := protect[ci]
		for _r in D_ZONE_ROUNDS:
			var base := _bfs(sg.adj, mask, PackedInt64Array([ec]))
			var minus := mask.duplicate()
			for c in sg.segments[sk].cells:
				minus[g.index(c)] = 0
			var parent := PackedInt64Array()
			parent.resize(mask.size())
			parent.fill(-1)
			var bd := _bfs(sg.adj, minus, PackedInt64Array([ec]), parent)
			if base[lc] < 0 or bd[lc] < 0 or bd[lc] - base[lc] >= p.c5_d:
				break
			var walk := PackedInt64Array()
			var cur := lc
			while cur != -1:
				walk.append(cur)
				cur = parent[cur]
			walk.reverse()
			var hit := -1
			for c in walk:
				var k := sg.seg_of(all_cells[c])
				if k != NONE and rq[k] == 0 and funnel[k] == 0 and zone[k] == 0:
					hit = k
					break
			if hit < 0:
				break
			zone[hit] = 1
			for c in sg.segments[hit].cells:
				mask[g.index(c)] = 0
	return zone


## R3, second clause: with every optional segment open but the zone, every route (RouteField,
## the game's tie rule) must equal its route with Rq only (share 100); else an equal or shorter
## walk through optional cells moves the route at low shares (S27: square small seed 15 took a
## 2-cell optional link onto another corridor, hex small seed 9 a node-cluster cell that an open
## optional branch keeps from the trim). Per round the first route that differs adds one segment
## to `zone`: the first optional one on it from the first differing cell on, else the lowest
## optional one with a cell touching that cell (the branch keeping it). When none differs, the
## third clause (_close_corner_twins) may add segments and the rounds go on: share 0 and 100
## alone do not pin the trim at the shares between (S30). Both ends are settled with _settle on
## m.terrain, restored after. No segment to add while a route differs, or D_ZONE_ROUNDS rounds
## used up: S7 (never silent).
static func _route_zone(m: GenMap, sg: SegmentGraph, req: Dictionary,
		zone: PackedByteArray) -> void:
	var g := m.grid
	var ns := sg.segments.size()
	var rq: PackedByteArray = req["rq"]
	var funnel: PackedByteArray = req["funnel"]
	var saved := m.terrain.duplicate()
	var rq_only := _bytes(ns)
	for k in ns:
		if rq[k] == 1 or funnel[k] == 1:
			rq_only[k] = 1
	var all_cells := g.cells()
	_settle(m, sg, req, rq_only, zone)
	var base := _routes(m)
	m.terrain = saved.duplicate()
	for _r in D_ZONE_ROUNDS:
		_settle(m, sg, req, _bytes(ns, 1), zone)
		var now := _routes(m)
		var walk0 := _walk_flags(m)
		m.terrain = saved.duplicate()
		var walk := PackedInt64Array()
		var first := -1
		var moved := -1
		for e in base.size():
			var a: PackedInt64Array = base[e]
			var b: PackedInt64Array = now[e]
			if a == b:
				continue
			walk = b
			moved = e
			first = 0
			while first < a.size() and first < b.size() and a[first] == b[first]:
				first += 1
			break
		if first < 0:
			if not _close_corner_twins(sg, req, zone, now, walk0):
				return
			continue
		var hit := -1
		for j in range(first, walk.size()):
			var k := sg.seg_of(all_cells[walk[j]])
			if k != NONE and rq[k] == 0 and funnel[k] == 0 and zone[k] == 0:
				hit = k
				break
		if hit < 0 and first < walk.size():
			var adj := sg.adj
			var c := walk[first]
			for k in ns:
				if rq[k] == 1 or funnel[k] == 1 or zone[k] == 1:
					continue
				for sc in sg.segments[k].cells:
					var i := g.index(sc)
					if i == c or adj[c].has(i):
						hit = k
						break
				if hit >= 0:
					break
		if hit < 0:
			m.layout_error = "S7: route from entry %d moves at share 0, no segment to close" % moved
			return
		zone[hit] = 1
	m.layout_error = "S7: routes still move after %d route-zone rounds" % D_ZONE_ROUNDS


## R3, third clause (S30): a route step a -> c -> b through a node-cluster cell c with a "twin" x,
## a walkable share-0 cell other than c next to both a and b (a square 2x2 block, a hex
## triangle pair), gives an equal-length walk a -> x -> b. Which of c and x the trim
## keeps depends on which optional branches of the cluster are open (square large seeds 36, 53,
## 58 moved at shares 50-60), so every optional segment of c's node, and of x's node or x's own
## segment, joins `zone`: the cluster then looks the same at every share. True when one joined.
## `routes` and `walk0` are of the share-0 settle.
static func _close_corner_twins(sg: SegmentGraph, req: Dictionary, zone: PackedByteArray,
		routes: Array[PackedInt64Array], walk0: PackedByteArray) -> bool:
	var rq: PackedByteArray = req["rq"]
	var funnel: PackedByteArray = req["funnel"]
	var adj := sg.adj
	var all_cells := sg.grid.cells()
	var added := false
	for r in routes:
		for j in range(1, r.size() - 1):
			var c := r[j]
			var v := sg.node_of(all_cells[c])
			if v == NONE:
				continue
			var a := r[j - 1]
			var b := r[j + 1]
			for x in adj[a]:
				if x == c or walk0[x] == 0 or not adj[b].has(x):
					continue
				var segs := PackedInt64Array(sg.node_segs[v])
				var vx := sg.node_of(all_cells[x])
				if vx != NONE and vx != v:
					segs.append_array(sg.node_segs[vx])
				elif vx == NONE and sg.seg_of(all_cells[x]) != NONE:
					segs.append(sg.seg_of(all_cells[x]))
				for k in segs:
					if rq[k] == 0 and funnel[k] == 0 and zone[k] == 0:
						zone[k] = 1
						added = true
	return added


## The routes (grid indexes, entry order) of m as it stands (RouteField, the game's tie rule).
static func _routes(m: GenMap) -> Array[PackedInt64Array]:
	var g := m.grid
	var field := RouteField.build(m)
	var out: Array[PackedInt64Array] = []
	for e in m.entries:
		var r := PackedInt64Array()
		for c in field.route(e):
			r.append(g.index(c))
		out.append(r)
	return out


## Step 10, the share draw and close: one draw per optional segment (not Rq, not funnel zone)
## in ascending number, whatever the share, closing it when <= rock_share_pct; the funnel zone,
## the D-zone (R3, computed from the open mesh, so closed sets nest across shares) and the
## pockets' far nodes close; then, to a fixpoint, an open non-Rq segment with a dead
## end (no node, a closed node, or a non-terminal node where it is the only open segment)
## closes and a non-terminal node with no open segment closes; open pieces cut off from L close.
## Closed cells become ROCK; then the open node cells are trimmed (_trim_corners). S7 from
## _route_zone stops here.
static func _close(m: GenMap, rng: MapRng, p: MapGenParams, sg: SegmentGraph,
		req: Dictionary) -> void:
	var ns := sg.segments.size()
	var rq: PackedByteArray = req["rq"]
	var funnel: PackedByteArray = req["funnel"]
	var zone := _d_zone(m, p, sg, rq, funnel, req["protect"])  # R3, before the share draw
	_route_zone(m, sg, req, zone)
	if m.layout_error != "":
		return
	var open := _bytes(ns, 1)
	for k in ns:
		if rq[k] == 1 or funnel[k] == 1:
			continue
		if rng.randi_range(1, 100) <= p.rock_share_pct:
			open[k] = 0
	_settle(m, sg, req, open, zone)


## Step 10 after the draw: `open` (by segment number, 1 = open after the draw) loses the funnel
## zone and the D-zone, then pruning to a fixpoint, the pieces cut off from L, ROCK seams and the
## node-cluster trim (see _close). Changes only m.terrain (and `open`).
static func _settle(m: GenMap, sg: SegmentGraph, req: Dictionary, open: PackedByteArray,
		zone: PackedByteArray) -> void:
	var g := m.grid
	var ns := sg.segments.size()
	var nn := sg.node_ids.size()
	var rq: PackedByteArray = req["rq"]
	var funnel: PackedByteArray = req["funnel"]
	var terminal: PackedByteArray = req["terminal"]
	var close_node: PackedByteArray = req["close_node"]
	for k in ns:
		if funnel[k] == 1 or zone[k] == 1:
			open[k] = 0
	var node_open := _bytes(nn, 1)
	for v in nn:
		if close_node[v] == 1:
			node_open[v] = 0
	var changed := true
	while changed:
		changed = false
		var deg := PackedInt64Array()
		deg.resize(nn)
		for k in ns:
			if open[k] == 1:
				var s := sg.segments[k]
				if s.a != NONE:
					deg[s.a] += 1
				if s.b != NONE:
					deg[s.b] += 1
		for k in ns:
			if open[k] == 0 or rq[k] == 1:
				continue
			var s := sg.segments[k]
			if _dead_end(s.a, node_open, deg, terminal) or _dead_end(s.b, node_open, deg, terminal):
				open[k] = 0
				changed = true
		for v in nn:
			if node_open[v] == 1 and terminal[v] == 0 and deg[v] == 0:
				node_open[v] = 0
				changed = true
	# open pieces cut off from L (rings left by the share draw) close too
	var reach := _bytes(nn)
	var ln := sg.node_of(m.lighthouse)
	reach[ln] = 1
	var queue := PackedInt64Array([ln])
	var head := 0
	while head < queue.size():
		var u := queue[head]
		head += 1
		for k in sg.node_segs[u]:
			var v := sg.other_end(k, u)
			if open[k] == 1 and v != NONE and node_open[v] == 1 and reach[v] == 0:
				reach[v] = 1
				queue.append(v)
	for v in nn:
		if reach[v] == 0:
			node_open[v] = 0
	for k in ns:
		var s := sg.segments[k]
		if open[k] == 1 and rq[k] == 0 and not ((s.a != NONE and reach[s.a] == 1)
				or (s.b != NONE and reach[s.b] == 1)):
			open[k] = 0
	for k in ns:
		if open[k] == 0:
			for c in sg.segments[k].cells:
				m.set_kind(c, T.ROCK)
	var corners := PackedInt64Array()
	for v in nn:
		for c: Vector2i in sg.node_cells[v]:
			if node_open[v] == 1:
				corners.append(g.index(c))
			elif m.kind_at(c) == T.CHANNEL:
				m.set_kind(c, T.ROCK)
	_trim_corners(m, sg.adj, corners)


## The open node clusters after closing: a cluster cell whose branches all closed is a dead end
## of the cluster (stub pruning at cell level: a CHANNEL node cell with at most 1 walkable
## neighbour becomes ROCK) or a corner (thinning); repeated until neither changes anything.
## Segment cells (pocket tips among them) are never trimmed here.
static func _trim_corners(m: GenMap, adj: Array[PackedInt64Array], corners: PackedInt64Array) -> void:
	var changed := true
	while changed:
		changed = false
		var walk := _walk_flags(m)
		for i in corners:
			if m.terrain[i] != T.CHANNEL:
				continue
			var d := 0
			for j in adj[i]:
				d += walk[j]
			if d <= 1:
				m.terrain[i] = T.ROCK
				walk[i] = 0
				changed = true
		var before := m.terrain.duplicate()
		_thin(m, adj, corners)
		changed = changed or before != m.terrain


## Whether a segment end at node `v` is a dead end of the open network.
static func _dead_end(v: int, node_open: PackedByteArray, deg: PackedInt64Array,
		terminal: PackedByteArray) -> bool:
	if v == NONE or node_open[v] == 0:
		return true
	return terminal[v] == 0 and deg[v] <= 1


static func _bytes(n: int, value := 0) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n)
	out.fill(value)
	return out


## Steps from every cell to the nearest SEA cell (BFS over all cells, sources in ascending
## index); -1 when the map has no sea.
static func _sea_distance(m: GenMap, adj: Array[PackedInt64Array] = []) -> PackedInt64Array:
	var g := m.grid
	var nb := adj if not adj.is_empty() else SegmentGraph.neighbour_table(g)
	var dist := PackedInt64Array()
	dist.resize(g.cell_count())
	dist.fill(-1)
	var queue := PackedInt64Array()
	for i in g.cell_count():
		if m.terrain[i] == T.SEA:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i := queue[head]
		head += 1
		for j in nb[i]:
			if dist[j] < 0:
				dist[j] = dist[i] + 1
				queue.append(j)
	return dist


## ISLAND components (BFS over `adj`; by default the touch relation, _touch_table, so on square
## two cells meeting at a corner are one island, as step 5b counts them), each a
## PackedInt64Array of grid indexes in BFS order; components in ascending index of their first
## cell.
static func _land_components(m: GenMap, adj: Array[PackedInt64Array] = []) \
		-> Array[PackedInt64Array]:
	var g := m.grid
	var nb := adj if not adj.is_empty() else _touch_table(SegmentGraph.neighbour_table(g))
	var n := g.cell_count()
	var seen := PackedByteArray()
	seen.resize(n)
	var out: Array[PackedInt64Array] = []
	for i in n:
		if seen[i] == 1 or m.terrain[i] != T.ISLAND:
			continue
		var comp := PackedInt64Array([i])
		seen[i] = 1
		var head := 0
		while head < comp.size():
			var cur := comp[head]
			head += 1
			for j in nb[cur]:
				if seen[j] == 0 and m.terrain[j] == T.ISLAND:
					seen[j] = 1
					comp.append(j)
		out.append(comp)
	return out
