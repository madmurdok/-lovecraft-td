# LT-141: Map v2 island-first generator, 1-cell channels, segment chokepoints

Design note (LT-141/S1, third revision: the owner's hybrid of §4). Replaces the LT-130 P1 skeleton
generator's layout (LT-130 §3 steps 4-9) with an island-first layout: islands are laid out first,
every gap between two islands starts as a one-cell-wide channel (the *mesh*), a guaranteed network
(trunk, corridors, loops, pockets) is kept open, and **a tunable share of the remaining mesh
segments becomes ROCK** (`rock_share_pct`, §1.5). The §8 chokepoint unit moves from a cell to a
channel segment. Builds on LT-18 §2/§5/§7/§8, LT-130 (§3 determinism, §10 deviations, §11
measurements), LT-109 §2.2 (the map-dict seam). The generator stays in `sim/mapgen/` (owner,
LT-130 §10 item 14). Paths follow the post-LT-134 layout (§5).

Owner idea (2026-11-27): islands separated by 1-cell channels, so a barricade fully blocks
wherever it stands (2-wide channels let enemies walk around one). Loops stay required (LT-130 Q2).
Chokepoint = channel segment between junctions, not a cell.

**Correction to the task premise (measured, §2.4).** LT-130 §11 blamed the p1_large time on C5.
A probe on the current code: C5 already stops after **1.3 field builds per map** (~3 % of
`evaluate`); **91 % of `evaluate` is `disc_table`**, and `attempt()` costs about as much as
`evaluate`. The fixes that cut the time (ball-enumerated discs, worklist thinning) are in this task
(owner, §4).

## 1. Algorithm

### 1.1 Terms

- **Walkable** = CHANNEL, ENTRY, LIGHTHOUSE (`GenMap.is_walkable`, unchanged).
- **Thin network**: every walkable cell with exactly 2 walkable neighbours (a *chain cell*) has two
  neighbours that are not adjacent and share no walkable neighbour other than it (no walkable cycle
  of length <= 4 through it: hex triangle, square 2x2). Any walk through a chain cell must use it,
  so a barricade there cannot be walked around locally. Tested only through `grid.neighbours` /
  `grid.steps` (G10), on hex and square alike.
- **Node**: a walkable cell that is not a chain cell (degree 1, 3 or more; ENTRY and L always).
  Adjacent node cells form one node (a hex junction can be a triangle of three degree-3 cells; a
  barricade on one still cuts its own branch). Node id = lowest `grid.index` among its cells.
- **Segment**: a maximal run of chain CHANNEL cells between two nodes (*through*), or between a
  node and a degree-1 end (*stub*, a dead end). Segment id = lowest `grid.index` of its cells.
- **Mesh**: all channel cells after thinning, before anything is closed: every island ringed.
- **Required network** `Rq`: trunk + corridors + required loops + pockets (§1.2 step 9). Never
  closed.
- **Funnel zone**: mesh segments other than the trunk with a cell within `funnel_steps - 1` steps
  of `L`, or with an end at a trunk node other than `F` (S12: without this, open segments joined
  long trunks below `F`: routes doing so on the accepted maps of seeds 1-40, small / large, hex
  12 / 21, square 3 / 4). Always closed (§1.3, C3).
- **Optional segments**: every other mesh segment. Each is closed (ROCK) or open by the share draw.

### 1.2 Steps of one attempt (draw order as listed)

1. Grid via `GridFactory.make`; every cell ISLAND (unchanged).
2. Sea band, east edge, depth drawn per text row (unchanged, LT-130 §3 step 2).
3. **Island seeds** (dart throwing): pool = land cells in ascending `grid.index`; repeat: draw one
   (`rng.pick`), append it, drop pool cells within `island_spacing - 1` steps of it; until empty.
4. **Regions**: multi-source BFS over land from the seeds in draw order (FIFO, neighbours in
   `neighbours()` order); region id = the seed's draw index.
5. **Mesh and island sizes** (no draws). An *island* is an ISLAND component (BFS over
   `neighbours()`); islands are fitted on themselves, never by relabelling whole regions (S12: a
   region can hold several islands, and relabelling it for one tiny fragment merged big islands:
   207 of 462 out of `[4, 12]`, max 45).
   - **5a mesh**: a land cell that *touches* a lower-numbered region is CHANNEL (the LT-130
     `_split_islands` boundary rule, now walkable), else ISLAND. *Touch* = a neighbour, or a cell
     meeting it at a corner only (it shares two neighbours with it that are not adjacent to each
     other: the 4 diagonals on square, none on hex, so hex is unchanged). With neighbours only, a
     square boundary had diagonal-only steps and the square mesh was not 4-connected (0 of 40
     valid p1_large layouts, S1 x26 / S2 x14).
   - **5b fit**, at most `size_rounds` rounds (default 4), stopping early when a round changes
     nothing; a round: (1) every island under `island_min`, ascending first cell, **merges** into
     a neighbouring island, smallest first (ties by lowest first cell), by turning ISLAND its
     *bridge* cells (CHANNEL cells adjacent to both whose touching ISLAND cells all belong to the
     two, so no third island joins); with no merge possible it **dissolves** into CHANNEL (step 6
     thins the blob to ROCK; no ring is left around it); (2) then every island over `island_max`,
     ascending first cell, is **split**: `a` = its cell farthest (steps inside it, ties lowest
     index) from its lowest cell, `b` = farthest from `a`, a two-source BFS inside it (FIFO, `a`
     first) gives two sides, and the larger side's cells touching the smaller side become CHANNEL
     (the cut; else the smaller side's). After the rounds a final pass fits the islands still under
     `island_min` with merges capped at `island_max` cells, else dissolve (so a split piece never
     merges back over the cap: without it the two traded every round). Any merge, dissolve or cut
     that would raise the number of CHANNEL components is undone (the next target is tried).
   - **5c**: every CHANNEL component but the largest (ties: lowest first cell) becomes ROCK: the
     initial mesh leaves 1-5-cell bits in map corners on ~1 map in 10; 5b never adds one.
   - Measured (probe after 5c, attempt 0 of seeds 1-40): every island in `[4, 12]` on hex and
     square, p1_small and p1_large (hex 1098 + 1617 islands, median 7, p10 5, p90 11; square 806
     + 1212, median 7, p10 4, p90 11); 0 maps with a split mesh. Two fallbacks can leave an island
     out of range (a small island with no CHANNEL neighbour; a big one whose every cut would
     split the network); measured 0 of 4733, so the tolerance is "all in range on the probe
     seeds"; the report counts left-overs. Step 11 (C7, `c7_l_cover`) can still turn island cells
     next to `L` into ROCK. Before S12 (probe at spacing 4, before this step): median 9, p10 2,
     p90 23 cells.
6. **Thin** (`_thin`): a CHANNEL cell with >= 2 walkable neighbours becomes ROCK when its walkable
   neighbours stay linked without it (adjacent, or sharing a walkable neighbour other than it). On
   hex this equals the classic simple-point test, so thinning never joins two islands or opens a
   loop. Worklist: start with every CHANNEL cell, pop the lowest index (binary heap of indexes, as in
   `RouteField`), after a removal push the removed cell's walkable neighbours. ENTRY and L are never
   removed. (Probe: 0 chain-cell violations on 60 hex maps.)
7. **Terminals**: `L` = a drawn mesh cell with text x in `[1, l_zone_x]` (default 3), y in the
   middle half (none -> reject `S4`). Entries: `k = randi_range(entries_min, entries_max)`, rows in
   `k` bands as today, per band one drawn mesh cell next to SEA (none, or next to a placed entry
   -> nothing placed -> `S2`, LT-130 §10 item 5). `_thin` again around the terminals.
8. **Segment graph** of the mesh (`SegmentGraph.build(m)`). Weights: segment length in cells times
   `(100 + j) / 100`, `j = randi_range(0, route_jitter_pct)` drawn once per segment in ascending id.
   Shortest paths: Dijkstra over nodes, ties by (cost, node id).
9. **Required network** (what LT-130's skeleton built, now chosen on the mesh):
   - **Trunk**: target = text `(L.x + funnel_steps, mean entry row)`; `F` = the node nearest the
     target (steps, then id) at shortest distance `>= floor_cells + 1` cells from `L`; trunk = the
     shortest path `L -> F`.
   - **Corridors**: per entry, the shortest path `entry -> F` avoiding funnel-zone segments and trunk
     nodes other than `F`. None -> `S1`.
   - **Required loops**, one per corridor in entry order, then extra up to a drawn total in
     `[loops_min, loops_max]` (at least one per corridor): candidates = for each pair of nodes
     `a, b` on the corridor outside the funnel zone (ascending ids), the shortest path between them
     through segments not in `Rq` and outside the funnel zone, kept when
     `path - corridor(a, b) >= c5_d` cells and `path <= loop_len_max`; draw one; add it to `Rq`,
     record `(a, b)` in `GenMap.links`. A corridor with no candidate -> reject `S5`.
   - **Pockets**: `randi_range(pockets_min, pockets_max)`; candidates = stub segments of the mesh
     (coast lines not drawn as entries, lines into the N/S/W edges) and segments with one end on
     `Rq`, length in `[pocket_len_min, pocket_len_max]`, first cell within `pocket_sea_steps` of the
     sea, ascending id; draw one per pocket; a non-stub pocket's far node is marked to close.
     Fewer candidates than `pockets_min` -> reject `S6`.
10. **Share draw and close** (the hybrid): for **every** optional segment in ascending id, one draw
    `v = randi_range(1, 100)`; the segment closes when `v <= rock_share_pct`. The draw happens for
    every optional segment whatever the share, so for one seed the closed set grows monotonically
    with the share (25 % closes a subset of what 50 % closes). Then: funnel-zone segments close;
    a node with no open incident segment closes; **stub pruning**: repeatedly close an open stub
    that is not a pocket (dead ends exist only where pockets were drawn); `_thin` once more
    (node-cluster corners). Closed cells become ROCK seams. The trim is not monotone in the open
    set (a cluster cell with more open neighbours is easier to remove), so R3's third clause
    (§8.2) closes the optional branches of every route node cluster where the trim could pick
    between two equal-length cells; routes then match their corridors at every share (S30).
11. **C7 zone**: ISLAND cells in the zone become ROCK (LT-130 §10 item 4); every piece the cut
    leaves under `island_min` (by touch) dissolves into ROCK too (S27: step 5b runs before `L`
    exists, so square large seed 5 kept a 1-cell piece meeting the cut at a corner).
12. **Structural checks** in `MapGenerator.check`: `S2`, `S4`, `S5`, `S6`, `S7`, then **`S3` thin**
    (`SegmentGraph.thin_violations(m)` empty: a bug catcher, never tuning), then `RouteField.build`,
    `S1`, the metric.

The square grid uses the same steps; its junctions can have 4 branches, its thin test catches
2x2 blocks, and the mesh rule's corner touch (step 5a) keeps its mesh 4-connected. Tests run both kinds (§6).

### 1.3 Guarantees at every share (0 .. 100)

- **Connected**: `Rq` connects every entry to `L` and is never closed; closing only removes
  optional segments.
- **Thin**: steps 9-11 add no walkable cell to the thin mesh; step 12's S3 proves it per map.
- **Every route has a finite detour (Q2)**: suppose every segment of route `r` (entry to `F`)
  were a bridge of the open network `O`. Then `r` would be the only entry-to-`F` path in `O`, so it
  would equal the corridor (the corridor is such a path and `Rq` is inside `O`); but the corridor
  has a required loop, whose segments lie on a cycle of `Rq`, so they are not bridges.
  Contradiction. The loop's own delta is `>= c5_d` in `Rq`; open optional segments can only offer
  shorter detours, so `>= D` is checked by C5, not guaranteed (island rings give ~5-10 cells at
  spacing 4; step 5 removes the tiny rings).
- **Pockets**: `pockets_min..pockets_max` drawn ones always exist (S6 otherwise); pruning removes
  all other dead ends, so the count is exact at every share.
- **Shared final approach (C3)**: the funnel zone is always closed, and it holds every non-trunk
  segment at a trunk node other than `F`, so every route enters the trunk at `F` and shares the
  trunk. `GenMap.funnel` is the cell of `F` next to the trunk (a node can be a cluster of several
  cells, up to 6 seen; its lowest cell, the old marker, could lie off every route, viewer seed 6).
  Probe (accepted maps, seeds 1-40, share 50): 0 routes enter the trunk elsewhere, on hex and
  square, both presets.
- **Islands**: no two islands touch (step 5 bridges only between two islands; a cut turns the
  touching cells CHANNEL); sizes per step 5's measured distribution.

### 1.4 What the share does

| `rock_share_pct` | Open network | Barricade on an off-funnel segment | Matches |
|---|---|---|---|
| 0 | the whole mesh except the funnel zone and unpicked stubs | always on an island ring: detour ~5-10 cells | owner's earlier choice (Q1 c), minus funnel and stubs |
| 50 (default) | `Rq` + about half the optional segments | on corridors outside the loop stretches: a cut with a probability that rises with the share; elsewhere a detour | hybrid |
| 100 | `Rq` only | corridor stretches outside the loops are cuts (breach), loop stretches detour `>= D` | the note's first draft (Q1 a) |

On the trunk and the entry stub a barricade cuts at every share. Non-saturating metrics for the lab
(§6, S6): **cut share** = cut segments / route segments outside the trunk and entry stub, the
**median qualifying detour**, and **segments per route**; all three move monotonically with the
share (nested closures), and none sticks at 0 or 100 % inside the range.

### 1.5 Params (`MapGenParams`)

| Param | Default | Note |
|---|---|---|
| `rock_share_pct` (new) | 50 | 0..100; share of optional segments closed to ROCK; 0 = all optional open, 100 = only `Rq` open; the lab starts at 50, then 25 and 100 (double/halve), then bisects |
| `island_spacing` (new) | 4 | probe: 3 gives median island 3 cells, 5 median 15 |
| `size_rounds` (new) | 4 | step 5b rounds (merge then split; a capped merge pass follows) |
| `l_zone_x` (new) | 3 | `L` text x range |
| `route_jitter_pct` (new) | 40 | per-segment weight jitter |
| `loop_len_max` (new) | 16 | longest required loop path, cells (the minimum follows from the delta rule) |
| `terminal_tries` (new, §8.2 R4) | 8 | steps 7-9 tried this many times per mesh |
| `c4_lmax_square` (new, §8.4 Q-C4) | 60 | `c4_lmax` on a square grid (`MapGenParams.lmax()`); `c4_lmax` 52, `c4_ratio_pct` 200, `c3_share_pct` 100 |
| kept | | `funnel_steps`, `loops_min/max`, `pockets_*`, `pocket_*`, `entries_*`, `sea_*`, `island_min/max`, `attempt_cap`, every §8 threshold |
| dropped | | `wide_pct`, `waypoint_jitter`, `island_seed_div` |

`from_dict` rejects dropped keys as unknown, so an old `--params` file fails loudly.

### 1.6 Determinism (unchanged contract, LT-130 §3)

One `MapRng` per attempt (`map_seed * 1000 + attempt`), draws only `randi_range` / `pick`, in the
order of §1.2; the share draw is unconditional (one per optional segment), so the draw sequence
does not depend on `rock_share_pct`; candidates in ascending `grid.index` or node/segment id;
integer-keyed heaps; Dictionaries for lookups only. `SimRng` (`sim/kernel/`) is not used. Digest
format unchanged.

### 1.7 Degenerate corners (findings, with proposals)

- **D1, share 0 is not literally "every gap open".** The funnel zone and unpicked stubs close at
  every share; without that, C3 (shared final approach) holds only by luck (routes reach `L` by
  different segments) and pockets are uncontrolled. Proposal: keep both rules; the owner sees share
  0 in the S6 screenshots.
- **D2, at low shares C1/C2 are automatic and C5 is weakly selective**: every channel cell borders
  islands, and island rings give detours above D. Not a defect; the share is the knob that makes
  them bite. S6 reports the reject share per code across the sweep.
- **D3, at high shares barricades cut corridors**: with few optional segments open, corridor
  stretches outside the loops are bridges, so a barricade there forces a breach (LT-18 §5 stall,
  bounded by HP). That is the (a) end the owner moved away from; the default 50 sits between.
- **D4, required loops need room**: a corridor squeezed against the map edge may have no loop
  candidate (`S5`). If S5 rises above a few percent, S6 doubles `loop_len_max` first.

## 2. Segment chokepoints

### 2.1 Definition

The cell-level test stays (a CHANNEL route cell with >= K buildable cells within R whose exposure to
the route is >= E). A **chokepoint segment** of route `r` = a segment that `r` passes through and
that holds at least one such cell. Its **representative** = its chokepoint cell nearest the entry.
Node cells are never chokepoints (LT-130 §10 item 1 excludes ENTRY and L; junction cells join).

- **C1**: `>= M` chokepoint segments per route, representatives spaced `>= S` route cells apart
  (greedy from the entry, `c1_spaced` unchanged on representative positions).
- **C3**: per route, the chokepoint segment nearest `L` with a chokepoint cell at field cost
  `>= floor_cells`; all routes must name the same segment id. By §1.3 this is the trunk segment
  whenever the trunk holds a chokepoint cell past the floor. Share rule unchanged (cells).
- **C5**: one field per segment, blocking its representative. In a thin network every cell of a
  segment gives the same field for every entry (a walk through a chain cell traverses the whole
  segment), so one build is exact. **Pass rule (owner Q2): some segment of the route has a finite
  detour `>= D`; cuts are allowed but do not count.** Scan from the `L` end, stop at the first
  qualifying segment, cache keyed by segment id.
- C2, C4, C6, C7: unchanged (cells).

`MetricReport` gains `segments: Array` (segment ids per route), keeps `chokepoints` as the
representative cells (so the report's `chokes` is a segment count), adds `choke_cells: Array[int]`
(cell-level count, to compare with LT-130), `cut_share_pct: Array[int]` (§1.4) and `c5_builds`.

### 2.2 Expected counts per route

Probe at spacing 4: 187 mesh cells per map, 81 of them node cells, so in the full mesh segments are
1-2 cells long. Closing segments turns nodes into chain cells and lengthens segments:

| share | segments per route (est.) | chokepoint segments | C5 builds per map |
|---|---|---|---|
| 0 | 10-15 | nearly all | 1-2 |
| 50 (default) | 6-10 | nearly all | 1-3 |
| 100 | 3-7 | 2-6 | 2-7 (the scan passes the trunk cut to the loop) |

against ~29 chokepoint cells per route today (probe). S6 measures the real values.

### 2.3 Rules across the share

| Rule | share 0 | share 100 |
|---|---|---|
| C1, C2 | automatic (D2) | selective (corridors may pass bare coast) |
| C3 | by construction (funnel zone) | by construction |
| C4 | lengths near shortest paths | longer, jittered corridors |
| C5 (Q2) | weakly selective, island rings | selective through the required loops' delta |
| C6, C7 | unchanged | unchanged |

### 2.4 Time: what actually costs, and the fixes (owner: in this task)

Probe on the current code (p1_large, seeds 1-30, 37 attempts; load 146-215, so only shares count;
`user` 41 s vs `real` 89 s):

| Part (per attempt) | ms under load | share |
|---|---|---|
| `attempt()` (layout) | 417 | ~46 % of the total |
| `evaluate()` | 483 | ~54 % |
| of which `disc_table` | 438 | 91 % of evaluate |
| of which C5 field builds (1.3 per map) | 14 | 3 % |
| of which exposures + chokepoints, C2, C3 | 6 | 1 % |

1. **`disc` by ball enumeration**: BFS from the cell over `neighbours()` up to `floor(1.5 * r)`
   steps (hex needs <= 1.16 R, square <= 1.42 R), keep ISLAND cells passing `_within`, sort indexes.
   Same output, ~37-50 candidates instead of 576. The existing disc tests pin the output.
2. **Layout**: the naive prototype (full-pass thinning, Dictionary sets) cost 190-280 ms under the
   same load; hence the worklist and `Packed*Array` flags. Budget: `attempt()` mean <= 30 ms unloaded
   on p1_large.
3. **C5 per segment**: <= ~7 builds per map at share 100, fewer below (§2.2).

Target: p1_large p95 < 200 ms on a quiet machine (LT-130 §5 bar; S26 measured 241.6 ms).

## 3. What changes elsewhere

- **Barricades** (LT-18 §5, not built; only the `extra_cost` seam in `RouteProvider`,
  `sim/grid/route_provider.gd`): placement rules unchanged. On a thin network a barricade blocks
  its whole segment and stops flood water along it. What it does to the route depends on the
  segment (§1.4): trunk and entry stub cut at every share; corridor stretches cut with a
  probability rising with the share; loop stretches and island rings detour. A junction barricade
  blocks up to 3 segments; a balance note for the barricade task. LT-18 §2's "Channels are 1-2
  cells wide" becomes "1 cell"; the code slice updates that line.
- **Route source (LT-109)**: no change. `FieldRouteProvider` (LT-18) reads MapDef v2 from the map
  dict; `GenMap.to_map_dict()` and the legend `~#.^SL` are unchanged; `RouteField` unchanged.
- **Bots** (`tools/bot_runs.gd`, `tools/bot/*`): they play `data/map.json`; no change.
- **Mapgen report** (`tools/mapgen/mapgen_report.gd`, `scripts/mapgen-report.sh`): per-map line
  adds `share=`, `segs=[..]`, `chokes=[..]` (segments), `cells=[..]`, `cut=[..]` (cut share %),
  `detour=[..]`, `c5=`, `islands=<n> <min>/<med>/<max>`; summary adds medians of these, mean ms of
  `attempt()` vs `evaluate()`, reject share per code (S1-S6, C1-C7). A `--share N` option
  overrides `rock_share_pct` for the sweep. Bar unchanged (reject < 30 %, p95 < 200 ms, no cap
  failure).
- **Viewer** (`tools/proto/map_viewer.gd`): closed seams in rock colour, `Rq` a shade lighter than
  optional open segments, links dashed, `F` marked, chokepoint rings on representatives; `--share
  N`; title "LT-141".
- **Golden replays**: **no regen.** They run `data/map.json` and `tests/fixtures/golden_data/`;
  nothing outside `sim/mapgen/`, `tools/mapgen`, `tools/proto` and three test files references the
  generator. What re-pins: `tests/map_generator_test.gd` `ATTEMPT0_DIGESTS`, `GENERATE_DIGESTS`,
  `GENERATE_ATTEMPTS`, `GENERATE_CHOKES` (computed by running the code, never typed).

## 4. Owner decisions

2026-11-28:
- **Q1** unused mesh segments, after the finding that with all gaps open a barricade blocks only on
  entry dead ends: "Гибрид: часть сегментов камнем" (a share of the mesh segments becomes ROCK;
  the share is a parameter tuned in the lab; a smooth range between (a) and (c)). Implemented as
  `rock_share_pct` (§1.2 step 10, §1.4). Supersedes the earlier answer "Оставить все открытыми".
- **Q2** C5 with 1-cell channels: "Нужен конечный обход >= D (Recommended)" (§2.1).
- **Q3** the LT-130 skeleton layout: "Заменить (Recommended)": replaced in place.
- **Perf fixes** (ball-enumerated `disc_table`, worklist thinning): "В этой задаче (Recommended)".

Options as first offered: Q1 (a) ROCK seams, (b) merge into islands, (c) keep every gap open;
Q2 (a) finite detour `>= D`, (b) cut or `>= D` plus a generator loop check; Q3 (a) replace,
(b) keep both behind `MapGenParams.layout`.

## 5. Edit map for the code slice

Post-LT-134 layout (merged at `94e922b`): `GridTopology`, `HexGrid`, `SquareGrid`, `GridFactory`,
`RouteProvider`, `FixedRouteProvider` in `sim/grid/`; `SimRng`, `SimTime` in `sim/kernel/`;
`SimEnums` in `sim/api/`. `sim/mapgen/` did not move; its line ranges below are at `94e922b`
(unchanged since `ec6f7be`).

**Change**:

| File | Symbol | Lines | Change |
|---|---|---|---|
| `sim/mapgen/map_generator.gd` (`MapGenerator`) | `REASON_ORDER` | 10 | add S3-S6 after S2 |
| | `check` | 54-60 | S4-S6 from `GenMap.layout_error`; S3 via `SegmentGraph.thin_violations` |
| | `attempt` | 64-156 | rewrite to §1.2 |
| | `_walk`, `_carve`, `_middle_third`, `_pockets`, `_spur_cell_ok` | 158-276 | delete (no carving) |
| | `_sea_distance` | 279-301 | keep (pocket candidates) |
| | `_land_components` | 304-330 | keep (step 5) |
| | `_split_islands` | 333-371 | delete; its boundary rule moves into `_mesh` |
| | new: `_island_seeds`, `_regions`, `_touch_table` (S12), `_mesh`, `_fit_island_sizes` (S12: `_fit_small`, `_merge_small`, `_split_big`, `_farthest`, `_channel_parts`), `_keep_main_channel` (S12), `_thin`, `_terminals`, `_required` (trunk, corridors, loops, pockets), `_close` (share draw, funnel zone, stub pruning) | | §1.2 steps 3-10 |
| `sim/mapgen/chokepoint_metric.gd` (`ChokepointMetric`) | `MetricReport` | 17-35 | add `segments`, `choke_cells`, `cut_share_pct`, `c5_builds` |
| | `evaluate` | 38-96 | build `SegmentGraph` once; segment chokepoints; C1 on representatives; cut share |
| | `disc` | 109-118 | ball enumeration (§2.4) |
| | new `choke_segments(graph, route, positions)` | | one representative per segment |
| | `c3_convergence` | 206-249 | compare segment ids |
| | `c5_detours` | 267-288 | one build per segment, cache keyed by segment id |
| | `c5_passes` | 291-296 | Q2: finite `>= D` only |
| `sim/mapgen/map_gen_params.gd` (`MapGenParams`) | `KEYS`, `NON_NEGATIVE`, vars, presets | 9-85 | §1.5 |
| | `check` | 138-171 | `0 <= rock_share_pct <= 100`, `island_spacing >= 2`, `size_rounds >= 0`, `l_zone_x < width`, `loop_len_max >= c5_d`; drop the removed keys |
| `sim/mapgen/gen_map.gd` (`GenMap`) | extras | 20-27 | drop `waypoints`; keep `pockets`, `links`, `funnel`; add `trunk`, `required: PackedByteArray` (viewer), `layout_error: String` |
| `tools/mapgen/mapgen_report.gd` | `_main`, `map_line` | 18-118, 122-145 | §3, `--share` |
| `tools/proto/map_viewer.gd` | `_ready` options, `_draw_tile` | 37-63, 108-156 | §3, `--share` |
| `docs/design/LT-18-map-v2.md` | §2 | 67 | "1-2 cells wide" -> "1 cell wide (LT-141)" |

**New**: `sim/mapgen/segment_graph.gd` (`SegmentGraph`, RefCounted, pure; no "grid" in the file
name, so G10, whose home is now `sim/grid/`, treats it as ordinary sim code): `static build(m)`
over walkable cells; `seg_of(cell)` (-1 on nodes), `node_of(cell)`, `segments` (cells in order, end
node ids, `stub`), `shortest(from_node, to_node, weights: PackedInt64Array, allowed:
PackedByteArray) -> PackedInt64Array` (segment ids), `bridges(open: PackedByteArray)` (cut
segments, for the cut share); `static thin_violations(m) -> Array[Vector2i]`.

**Read for context**: `GridTopology` (`sim/grid/grid_topology.gd`), `HexGrid` / `SquareGrid`
`neighbours/steps` (`sim/grid/`), `GridFactory.make` (`sim/grid/grid_factory.gd`),
`RouteField.build` / `_push` / `_pop` (`sim/mapgen/route_field.gd` 20-56, 112-148: heap pattern),
`MapRng.pick`, `MapGenerator._split_islands` (boundary rule, before deleting it),
`SimTime.UNITS_PER_CELL` (`sim/kernel/sim_time.gd`), `tests/sim_boundary_test.gd` (engine
allowlist; no new RNG home), `tests/architecture_guard_test.gd` G10 (362-400, home `sim/grid/`).

## 6. Proposed slices (one kind of work each)

| Slice | Kind | Model | Scope |
|---|---|---|---|
| S2 | code | opus (real logic: thinning, segment graph, required network, share close) | §5 edit map; targeted runs of the three mapgen suites only; re-pin digests by running the code |
| S3 | review | opus, fresh | diff vs this note: determinism (unconditional share draw, no Dictionary iteration), G10/G15, the §1.3 arguments, C5 exactness |
| S4 | tests | sonnet with this list | `tests/segment_graph_test.gd` (new: thin fixtures hex/square, segments, bridges); `map_generator_test.gd` structure test on hex and square at shares 0, 50, 100 (thin; islands never adjacent; every route enters the trunk at `F`; pocket count exact; every corridor has a loop; nesting across shares); C1/C3/C5 fixtures in `chokepoint_metric_test.gd` |
| S5 | verify | opus, fresh | mapgen suites + guards; the 8 controls below in one throwaway worktree, one background script |
| S6 | measure | sonnet | `scripts/mapgen-report.sh` 1000 seeds, p1_large and p1_small, `--share` 50 then 25 and 100 (double/halve), then bisect toward the owner's target; `uptime` and `time -p` per run; per share: cut share, median detour, segments and chokepoint segments per route (non-saturating), reject rate (< 30 %) per code, ms p95 (target < 200 large), `attempt()`/`evaluate()` split; viewer screenshots seeds 1-20 at shares 0, 50, 100 (`-- --mute`) next to `docs/design/LT-130/p1-*.png`; the owner picks the shipped share |

Controls (revert in code, the named test must fail), 8:

1. `_thin` returns without removing anything -> structure test fails (thin violations, hex).
2. `_thin`'s link test checks adjacency only -> the square 2x2 fixture in `segment_graph_test.gd`
   keeps the block and fails.
3. **Share pinned**: `_close` reads a constant 50 instead of `rock_share_pct` -> test "share 0
   closes no optional segment (no ROCK seam between islands outside the funnel zone and pruned
   stubs); share 100 leaves exactly `Rq` open" fails.
4. **Nesting**: the share draw happens only for segments still open after earlier closes (a
   conditional draw) -> test "closed set at 25 is a subset of the closed set at 50, same seed" fails.
   Nesting holds **per segment** (the set of closed segment ids), not per cell: `_trim_corners`
   may keep a different node-corner cell when a different segment set is closed (S13 review: hex
   p1_small seed 1 attempt 1, 1 of 288 share pairs), so the test compares segment ids only.
5. Required loops skipped -> structure test "every corridor has a loop; at share 100 every route has
   a non-cut segment" fails.
6. Funnel zone left open -> structure test "every route enters the trunk at `F`" fails at share 0.
7. `c5_passes` lets CUT pass again (pre-Q2 rule) -> fixture "cut entry stub, every loop detour < D"
   expects C5; fails.
8. `disc` enumerates `floor(1.0 * r)` steps instead of `1.5 * r` -> the square disc count test fails
   (cells at Manhattan 4 within R 3 dropped).

Segment grouping (`choke_segments`) and C3 by segment id are pinned by S4 fixtures without a control
(one-line rules; the C1/C3 fixtures fail on any grouping change). LT-130's T1, T2, T8 stay valid
and are re-run only if their code changes.

## 7. Measurements (S33, rewritten generator)

Tip eb38948 (the §8 rules in `sim/mapgen/`), `scripts/mapgen-report.sh --preset <p> --seeds 1000 --from 1 --share <n>`,
attempt cap 50, no code changes. Square via `--params` with `{"grid_kind":"square"}`. The S16 numbers (pre-§8, tip f247961:
reject 89-91 %, large p95 540-1400 ms) are in git at 282f07b; they are not comparable with this table.

Targets: reject (attempts) < 30 %, large p95 < 200 ms per accepted map. All 12 rows meet both, no cap failure (every row 1000/1000 seeds accepted).

| Grid | Preset | Share | Reject (attempts) | First-attempt pass | Top codes (attempts) | segs / chokes per route (median) | cut (median) | attempt() / check() ms | ms p95 (mean, max) | Load at start | real / user / sys s | Targets |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| hex | large | 25 | 9.3 % | 90.7 % | C5 6.4, S7 1.6 | 6 / 6 | 0 | 59.7 / 25.9 | 169 (94, 372) | 4.7 | 113.0 / 110.5 / 0.5 | met (p95 margin 31 ms) |
| hex | large | 50 | 8.6 % | 91.2 % | C5 5.8, S7 1.6 | 6 / 6 | 20 | 62.8 / 26.0 | 175 (97, 381) | 4.2 | 116.8 / 113.8 / 0.6 | met (25 ms) |
| hex | large | 100 | 8.6 % | 91.2 % | C5 5.0, S7 1.6, C1 0.9 | 5 / 5 | 25 | 56.9 / 22.9 | 156 (87, 325) | 6.2 | 105.2 / 102.6 / 0.5 | met (44 ms) |
| hex | small | 25 | 17.6 % | 82.9 % | C5 6.4, S5 4.9, C1 3.4 | 4 / 4 | 0 | 41.1 / 15.6 | 139 (69, 303) | 3.9 | 81.7 / 79.2 / 0.4 | met |
| hex | small | 50 | 17.5 % | 82.9 % | C5 6.0, S5 4.9, C1 3.9 | 4 / 4 | 0 | 37.1 / 14.0 | 126 (62, 308) | 6.1 | 73.5 / 71.9 / 0.3 | met |
| hex | small | 100 | 18.0 % | 82.4 % | C5 5.7, S5 5.0, C1 4.8 | 4 / 4 | 0 | 44.8 / 16.6 | 164 (75, 411) | 7.2 (*) | 89.3 / 87.1 / 0.4 | met |
| square | large | 25 | 3.1 % | 97.1 % | C5 2.3 | 7 / 7 | 14 | 58.6 / 22.7 | 187 (84, 479) | 4.8 | 98.1 / 94.5 / 0.8 | met (13 ms) |
| square | large | 50 | 3.8 % | 96.3 % | C5 2.9 | 6 / 6 | 20 | 38.4 / 14.7 | 94 (55, 268) | 5.7 | 65.6 / 63.6 / 0.4 | met |
| square | large | 100 | 4.3 % | 95.9 % | C5 2.9, C1 0.6 | 6 / 6 | 25 | 35.4 / 13.1 | 78 (51, 170) | 4.9 | 59.8 / 58.3 / 0.3 | met |
| square | small | 25 | 5.8 % | 94.1 % | C5 2.4, S5 1.5, C1 1.0 | 5 / 5 | 0 | 22.5 / 8.6 | 60 (33, 175) | 3.8 | 39.1 / 38.0 / 0.3 | met |
| square | small | 50 | 6.5 % | 93.3 % | C5 2.7, S5 1.5, C1 1.5 | 5 / 5 | 0 | 22.8 / 8.5 | 60 (34, 121) | 3.7 | 39.8 / 38.6 / 0.3 | met |
| square | small | 100 | 7.1 % | 92.6 % | C5 3.1, C1 1.7, S5 1.5 | 4 / 4 | 0 | 25.7 / 9.7 | 69 (38, 248) | 3.5 | 45.0 / 43.7 / 0.3 | met |

"ms" is per accepted map including rejected attempts. "Top codes" is the share of attempts failing a code (codes co-occur).
The report's per-route medians: detour 6 in every row, C5 2 per map.

Machine: load average (first `uptime` line of each log) 3.5-7.2 for all rows above; `real` ~= `user` in every row (sys under 1 s), so the runs were
CPU-bound, not waiting. (*) hex small 100 came from the first batch: its 1-minute load was 7.2 but the 5-minute load was 82
(another job had just ended), so its ms (p95 164 vs 126 at share 50) are indicative, not exact. A first batch of hex large 25/50/100
and hex small 25/50 ran at load 200-320 (real 570-730 s vs user 450-490 s for large: waiting, p95 1269 ms at large 50); those were discarded and
re-run after the load fell (logs kept in scratchpad `s33/loaded/`).

Reading:
1. Both targets are met on all 12 rows. Hex large (the slowest board) p95 is 156-175 ms: under 200 ms with a margin of 25-44 ms,
   so noise at a busier load could cross it; max single map 325-381 ms. Reject rate is 8.6-9.3 % hex large, 17.5-18.0 % hex small,
   3-7 % square. The worst reject rate is hex small, still 12 points under the target.
2. Share barely moves reject or time (hex large 9.3 / 8.6 / 8.6 %); it moves structure: segments per route 6 -> 5 and median cut 0 -> 20 -> 25 on large.
   Remaining rejects are `C5` (about 5-6 % hex large), `S5` and `C1` on small, `S7` 1.6 % on hex large.
3. Cost per attempt on hex large is 57-63 ms `attempt()` + 23-26 ms `check()`, with 1.09-1.10 attempts per map.

Screenshots (`docs/design/LT-141/`, seeds 1-20 each, regenerated at eb38948 with `tools/proto/map_viewer.tscn -- --mute --preset <p> --from 1 --share <n> --screenshot <png>`;
next to LT-130's `docs/design/LT-130/p1-*.png`):
[large 0](LT-141/p1-large-s1-20-share0.png), [large 50](LT-141/p1-large-s1-20-share50.png), [large 100](LT-141/p1-large-s1-20-share100.png),
[small 0](LT-141/p1-small-s1-20-share0.png), [small 50](LT-141/p1-small-s1-20-share50.png), [small 100](LT-141/p1-small-s1-20-share100.png).

## 8. Rule redesign (S21)

Owner (after S17): "Новый дизайн правил в этой же задаче". Every §4 decision holds below: hybrid
`rock_share_pct` (draw unconditional, closes nested), Q2 (a finite detour `>= D`, cuts do not
count), Q3 (replaced in place), islands `[4, 12]`, 1-cell channels. What changes are generator
rules (R1-R5) and two LT-18 §8 thresholds that LT-18 leaves to the lab (C3 share, C4 bounds).

### 8.1 Why it rejects (diagnosis, S17 + S21)

1. **S2, empty row band** (92-95 % of S2): a band of `h / k` text rows where no mesh cell meets
   the sea. Island-first boundaries reach the coast every ~4-5 rows; with `k = 4` on 18 rows a
   band is 4 rows.
2. **S5, node clusters.** The raw boundary mesh (`_mesh`, before fitting) already holds clusters of
   12-28 adjacent junction cells on hex (combs: a boundary with a branch on every cell; probe hex
   small seed 5: clusters of 28, 14, 12; after fit + thin 18, 8, 8). A cluster is one node, so a
   corridor through two clusters has 2-3 nodes, and a loop must leave and re-enter it at different
   nodes. Spurs (dead ends left by merges) make most of those junctions.
3. **S5, the loop rule itself**: the shortest path between two corridor nodes runs around one
   small island next to the corridor (delta 2-3 < `D`), and paths stop at any other `Rq` node.
4. **C5 at share < 100**: open optional segments give each route short bypasses (< `D`) around the
   loop stretch; and the segment-level delta (cluster = 1 step) overestimates the cell delta (probe:
   ears accepted at segment level gave cell detours of 2).
5. **C3 share and C4 length are structural, not tuning noise**: once S2/S5 are fixed the routes
   follow the corridors, and corridors of 3-4 entries reach `F` (degree 3 on hex) over shared
   approach segments. Measured (200 seeds x attempts 0-1, after R1-R5): shared share p50 72 % hex
   (p10 48-57, p90 88-89), 58-62 % square; route length p50 / p90 / max: hex large 39 / 45 / 53,
   hex small 28 / 33 / 46, square large 44 / 49 / 61, square small 32 / 38 / 55. With C3 <= 50 % no
   rule set gets below 50-63 % reject on any board (threshold grid over the same raw data).

### 8.2 Rules

- **R1 entries, inlet fallback.** Per row band as today; candidates are mesh cells next to SEA not
  next to a placed entry (today the cell is drawn first and a cell next to an entry places
  nothing). When a band has none, an **inlet**: an ISLAND cell next to SEA and to a mesh cell, on an
  island of more than `island_min` cells whose removal does not split it (articulation check: in
  the design, not in the probe), becomes the ENTRY. Islands stay in range (the probe's out-of-range
  counts rise only through C7, pre-existing, §1.2 step 5). Inlets must keep S3 thin (square probe:
  S3 0.2-0.5 % of attempts, so the code slice runs `thin_violations` on the inlet's neighbourhood
  and skips a candidate that fails).
- **R2 ears (the S5 loop rule).** A required loop is an **ear** on `Rq`: a simple path through
  segments not in `Rq` and outside the funnel zone, from a corridor node `a` outside the zone to the
  first `Rq` node `b != a` it meets (its own corridor, another corridor, an earlier loop, or `F`;
  never a trunk node other than `F`, since those segments are funnel zone), at most
  `loop_len_max` walked cells. Kept when, in the `Rq` cells plus the ear, (i) the ear is no
  shortcut for the corridor's entry, and (ii) blocking the corridor segment leaving `a` toward
  `F` (its **protected segment**) makes that entry walk `>= D` more cells, finite. Lengths and
  (i)/(ii) are **cell-level**: walked cells including steps across node clusters, BFS over `Rq`
  cells from the entry and from `L` with and without the protected segment. Search: DFS from
  every `a`, `(node, length)` labels pruned (bounded by `nodes * (loop_len_max + 1)` visits),
  shortest qualifying ear per `(a, b)`; candidates ascending `(a, b)`; one draw as today.
  Gameplay: a loop can cross-link two lanes (a barricade on lane 1 can send its enemies onto
  lane 2), Q-R2.
- **R3 D-zone (C5 at every share).** Share-independent, like the funnel zone: with every optional
  segment open, per corridor (entry order), while blocking its protected segment leaves a detour
  `< D` (or a shortest walk avoids it), the first optional segment on the shortest walk avoiding
  it joins the zone; the zone is closed at every share. No draw, computed before the share draw,
  so the draw sequence and the nesting of closed sets hold. Second clause (S27): with every
  optional segment open but the zone, while a route (RouteField's tie rule, after step 10's
  pruning and trim) differs from its Rq-only route, the first optional segment on it from the
  first differing cell, else the lowest optional segment touching that cell, joins the zone
  (equal-length walks moved routes on hex small 9 and square small 15). Third clause (S30): equal
  routes at shares 0 and 100 do not give equal routes between them, because the node-cluster trim
  is not monotone in the open set. So when routes agree, a route step `a -> c -> b` through a
  node-cluster cell `c` with a twin `x` (a walkable share-0 cell next to both `a` and `b`: a square
  2x2 block, a hex triangle pair) is an equal-length walk whose winner the trim picks by
  which cluster branches are open (square large seeds 36, 53, 58 at shares 50-60); every optional
  segment of `c`'s node, and of `x`'s node or segment, joins the zone, and the rounds go on. A
  trim can drop a route cell, or open an equal tie, only through such a twin (S30 probe: 0 diffs over shares
  0-100 step 10, 60 seeds x 2 attempts, all 4 presets; before: hex large 2/119, square large
  3/119). No segment to add while a route differs, or `D_ZONE_ROUNDS` rounds used up: reject `S7`
  (never silent). Effect: routes follow their corridors
  at every share (probe: the same route cells at share 50 with R3 as at share 100), so C3/C4 no
  longer move with the share; share 0 keeps ~90 % of its open cells (hex large median 139 -> 125
  channel cells; share 50: 98 -> 93). Without R3, C5 alone rejects 34-40 % on hex (§8.3 row R-noZ).
- **R4 terminal retries.** Steps 7-9 (terminals, segment graph, weights, required network) run up
  to `terminal_tries` (8) times on the same mesh, the RNG continuing, terrain restored between
  tries; S1/S2/S5/S6 count only when all tries fail; S4 stops at once (no candidate cell, a retry
  cannot help). Deterministic (fixed draw order); no gameplay change. The mesh (steps 1-6) is the
  costly part, so a retry is cheaper than an attempt.
- **R5 spur pruning** (S17's `_prune_spurs`, step 6b): dead-end runs with no cell next to SEA that
  cannot be pockets (shorter than `pocket_len_min`, or mouth beyond `pocket_sea_steps`) become ROCK,
  then thinning around the freed junctions; this splits comb clusters. Finding: it removes L-zone
  cells, S4 0.4 % hex / 2.6-4.1 % square; rule fix (not yet probed): keep runs with a cell in the
  L zone (or prune after step 7 outside the terminals).
- **Thresholds (owner Q-C3, Q-C4).** C3 keeps "all routes share the last chokepoint segment before
  the floor" (the fairness guarantee, LT-18 §4a) and drops or raises the shared-share cap; C4
  bounds per board: `c4_lmax` 52 hex / 60 square (p1_large and p1_small alike in the probe),
  `c4_ratio_pct` 200.
- Rejected: corridor penalty on earlier corridors' segments (k200: C3 -10..-25 points, but S5
  +10 and C4 up; reject 21-39 % at the loosest thresholds vs 10-33 % without), and longer
  `loop_len_max` alone (24, 32: no change on hex small).

### 8.3 Probes (200 seeds per preset, hex and square, share 50)

Probe code: scratchpad `s21/probe/` (`s21-probe.patch` on 282f07b, `run.gd`, `summ.py`, `grid.py`;
raw `big1/all.tsv`, `big2/gen.txt`), throwaway worktree, nothing committed. "Attempts" = every
attempt 0-1 of seeds 1-200 checked (400 per board; reject = 1 - pass probability); "generate" =
the real loop to the cap (reject over attempts, ms per map including rejected attempts).

Attempts 0-1, default thresholds (C3 50 %, C4 20-40, ratio 140), share of attempts per code
(codes co-occur); load 4.8-8.3 for the first four rows, 12-41 for the last three (shares valid,
their ms not):

| Rules | hex large | hex small | square large | square small |
|---|---|---|---|---|
| base | 89.8: S2 22.5 S5 35.2 C3 12.0 C4 11.2 C5 12.5 | 90.0: S2 13.5 S5 61.8 C5 6.8 | 96.0: S2 13.0 S5 33.2 C3 19.0 C4 40.8 | 76.8: S2 8.8 S5 50.2 C3 7.0 |
| R1 | 89.2: S2 3.0 S5 50.0 C3 13.5 C4 12.2 | 90.0: S2 1.8 S5 70.2 | 96.0: S2 1.2 S5 42.8 C4 42.5 | 76.2: S2 1.0 S5 57.0 |
| R1 R2 | 85.2: S5 16.5 C3 37.2 C4 25.5 C5 24.8 | 84.8: S5 48.0 C3 16.8 C5 13.2 | 96.2: S5 11.8 S6 12.0 C3 32.8 C4 67.0 C5 10.0 | 72.8: S5 34.5 C3 20.0 C5 7.2 |
| R1 R2 R3 | 84.8: S5 16.5 C3 40.0 C4 31.5 C5 4.5 | 80.8: S5 48.0 C3 17.5 C5 3.2 | 95.5: S5 11.8 C3 33.8 C4 67.0 C5 2.0 | 69.8: S5 34.5 C3 20.2 C5 1.5 |
| R1-R3, R4 (4 tries) | 75.5: S5 1.0 C3 56.8 C4 45.2 C5 6.2 | 59.0: S5 18.5 C3 30.8 C5 4.8 | 93.2: S5 1.2 C3 43.8 C4 87.5 C5 3.2 | 52.2: S5 9.5 C3 35.0 C4 6.2 |
| R1-R4 + R5 | 76.0: S5 0.8 C3 60.2 C4 33.5 C5 6.0 | 56.8: S5 12.0 C3 37.0 C5 7.2 | 89.8: S4 2.0 C3 51.0 C4 81.2 | 52.8: S4 4.5 S5 9.0 C3 34.0 |

The same raw rows (R1-R5, 4 tries) under other thresholds (offline, C3/C4 are pure thresholds on
recorded share, sameness and lengths): best reject per board with C3 cap 50 / 70 / 80 / none:
65 / 44 / 36 / 27 % (worst board). So the C3 cap of 50 % cannot be kept: no generator rule tried
gets a board below 50 % with it.

`generate()` (to the cap 50), 200 seeds per board, `uptime` at each start (load 6.2, 9.7, 6.1,
4.5; `real` ~= `user` in every run, e.g. 45.2 s / 44.1 s, so CPU-bound, not waiting; the 9.7 start
is above 8: ms are indicative, shares are exact):

| Rules, thresholds | hex large | hex small | square large | square small |
|---|---|---|---|---|
| base, C3 50 C4 40 / 140 (load 5.3) | 89.1 %, p95 1408 ms | 90.1 %, 652 | 95.4 %, 2230 (20 seeds no map) | 78.3 %, 312 |
| **R1-R5, 8 tries; C3 no cap, C4 52/60, ratio 200** | **6.1 %, p95 142** (C5 5.6) | **20.6 %, 129** (C5 8.3, S5 5.2, C1 4.4) | **4.8 %, 65** (S4 2.9) | **11.9 %, 68** (S5 4.4, S4 4.0) |
| same, 4 tries | 8.7 %, 364 (outlier, load 6.2) | 28.1 %, 146 | 5.2 %, 62 | 19.0 %, 62 |
| R1-R5, 8 tries; C3 80, C4 52/60, ratio 180 | 28.1 %, 210 (C3 21.9) | 30.1 %, 168 | 20.6 %, 162 | 17.4 %, 90 |
| R1, R2, R4, R5 without R3 (no D-zone), loose thresholds | 40.5 %, 324 (C5 40.5) | 44.6 %, 210 (C5 33.8) | 13.0 %, 141 | 19.4 %, 86 |

**Best option (proposed)**: R1-R5 with 8 tries, C3 convergence without a share cap, C4 52 hex /
60 square, ratio 200: reject 4.8-20.6 %, p95 65-142 ms on all four boards; both targets met. Cost
per attempt rises (hex small 28 -> ~48 ms `attempt()`, `check()` 3 -> ~22 ms because far more
attempts reach the metric), but attempts per map fall from ~10 to ~1.1. The probe's
`_ear_candidates_cells` allocates per call (Dictionaries for lookup, `g.cells()`); the code slice
keeps the §1.6 rules (Packed arrays, no Dictionary iteration). If the owner keeps a C3 cap of 80,
hex large and hex small sit at 28-30 % and hex large p95 at 210 ms: on the line, not under it.

### 8.4 Owner questions (gameplay)

- **Q-R2, what a loop may join.** (1) **Any part of the required network: own corridor, another
  corridor, an earlier loop, `F` (Recommended)**: S5 35 -> 1 % hex large; risk: loops cross-link
  lanes, so a barricade can push one entry's wave onto another lane (more interesting routing,
  harder to read). (2) Own corridor only (the §1.2 rule, with R2's cell-level search): lanes stay
  separate; risk: S5 stays ~16-48 % before retries, hex small likely above 30 % after. (3) Own
  corridor or `F`: a middle ground; risk: unmeasured.
- **Q-R3, the D-zone.** (1) **Close, at every share, the optional segments that would let a route
  bypass its protected segment by less than `D` (Recommended)**: C5 34-40 -> 1-8 %, routes equal
  corridors at every share (C3/C4 predictable); risk: share 0 is ~10 % less open, and the share
  only changes the off-route network (barricade side-detours), not the routes. (2) No zone: the
  share also reshapes routes; risk: C5 rejects 34-40 % on hex, targets missed.
- **Q-C3, the shared-share cap** (LT-18 §8 "<= 50 %"). (1) **Drop the cap, keep "all routes share
  the last chokepoint segment before the floor" (Recommended)**: reject 5-21 %; risk: median shared
  share ~72 % (hex), so most maps play closer to "one lane near the end" (LT-18 §4a's turtle-the-
  funnel risk), bounded only by the funnel geometry. (2) Cap 80 %: limits the worst one-lane maps
  (p90 is 88-89 %); risk: hex 28-30 % reject and p95 ~210 ms on hex large, at the bar. (3) Keep
  50 %: risk: >= 50 % reject on every board (no rule tried gets lower).
- **Q-C4, route length bounds.** (1) **`c4_lmax` 52 hex / 60 square, ratio 200 (Recommended)**:
  covers the measured p90 + spread (square walks Manhattan); risk: waves from the far entry arrive
  up to 2x later, timing spread doubles. (2) lmax 52 / 60, ratio 160-180: tighter wave timing;
  risk: +5-15 points of C4 on large boards. (3) Keep 40 / 1.4: risk: C4 alone rejects 42-84 % on
  large boards.

Not gameplay, no question: R1 (inlets only when a band has no mesh coast cell), R4 (retries), R5
(spurs). `D` stays 4 (Q2).

**Decided (owner, S21 -> S22):** Q-R2 "К любой части сети (Recommended)": loops may end on any
part of the required network. Q-R3 "Добавить зону (Recommended)": the D-zone closes bypass
segments at every share. Q-C3 "Убрать потолок (Recommended)": the shared last chokepoint stays,
no shared-share cap (`c3_share_pct` 100). Q-C4 "lmax 52/60, отношение 200 % (Recommended)":
`c4_lmax` 52 hex, `c4_lmax_square` 60, `c4_ratio_pct` 200. R1, R4 (8 tries), R5 go in as
proposed; R5 keeps runs with a cell in the L zone and undoes the pruning when the L zone would
end empty (S22, the S4 finding).

### 8.5 Edit map (code slice, line ranges at 282f07b)

| File | Symbol | Lines | Change |
|---|---|---|---|
| `sim/mapgen/map_generator.gd` | `attempt` | 83-125 | R4 loop over steps 7-9 (restore terrain, reset `GenMap` extras), R5 call after step 6 |
| | `_terminals` | 545-602 | R1: skip cells next to entries before the draw; inlet fallback (size > `island_min`, no split, thin) |
| | `_required` | 604-781 | loops via R2; return `protect` (protected segment per corridor) |
| | `_loop_candidates` | 784-822 | replace by `_ear_candidates` (cell-level, DFS with labels) + `_ear_dfs` |
| | `_close` | 825-907 | close the R3 zone after the funnel zone, before pruning |
| | new | | `_prune_spurs` + `_walk_degree` (S17 patch, plus the L-zone keep), `_bfs(adj, mask, src, parent)`, `_end_cell`, `_d_zone` |
| `sim/mapgen/map_gen_params.gd` | `KEYS`, vars, `check` | | `terminal_tries` (8, `>= 1`); defaults `c4_lmax` 52 and `c4_ratio_pct` 200, square 60 (a grid-kind default in `p1_*`/`from_dict` or a `c4_lmax_square` key: code slice picks the smaller change); C3 cap per Q-C3 (`c3_share_pct` 100 = no cap) |
| `sim/mapgen/chokepoint_metric.gd` | none | | unchanged (C3/C4 read the params) |
| `tests/map_generator_test.gd` | `ATTEMPT0_DIGESTS`, `GENERATE_*` | | re-pin by running the code |
| `docs/design/LT-18-map-v2.md` | §8 table | 270-271 | C3/C4 defaults per the owner's answers (LT-141) |

### 8.6 Slicing and controls

| Slice | Kind | Model | Scope |
|---|---|---|---|
| S22 | code | opus | §8.5; targeted runs of the three mapgen suites; `mapgen-report.sh` 200 seeds hex once as a smoke check (`uptime` recorded) |
| S23 | tests | sonnet with this list | the fixtures and structure tests below, hex and square, shares 0 / 50 / 100 |
| S24 | verify | opus, fresh | mapgen suites + guards; the 7 controls below in one throwaway worktree, one background script |
| S25 | measure | sonnet | the §6 S6 sweep again (1000 seeds, both kinds via `--params grid_kind`), quiet machine (load < 8 or rerun), screenshots `-- --mute` |

Controls (revert in code, the named test must fail), 7:

1. **R1 skip-before-draw removed** (draw first, then refuse a cell next to an entry): a fixture
   map whose band holds one free coast cell and one next to a placed entry places 0 entries for
   that band -> test "every drawn entry is placed when a free coast cell exists" fails.
2. **R1 inlet size rule dropped** (inlets on islands of `island_min` cells): fixture with a
   4-cell coastal island as the only option -> test "islands stay in [4, 12] after inlets" fails.
3. **R2 ends restricted to the own corridor**: fixture where the only ear ends on another corridor
   -> test "a corridor whose only ear joins another corridor gets a loop" fails (S5 instead).
4. **R2 delta at segment level** (a node cluster = 1 step): fixture with a 3-cell cluster on the
   corridor where the segment delta is 4 and the cell delta 2 -> test "an accepted ear blocks to a
   cell detour >= D in Rq" fails.
5. **R3 zone not closed** (computed but ignored): structure test "at share 0 and 50 every route
   has a finite detour >= D on its protected segment" fails on hex (C5 would be 34-40 %).
6. **R3 zone computed after the share draw** (share-dependent): test "closed segment ids nest
   across shares 25 / 50 / 100" fails.
7. **R4 restore missing** (retry without restoring terrain): test "a retried attempt equals a
   fresh run of its last try" (same terrain digest as replaying the draws on a restored mesh)
   fails, or the thin S3 check fires.

R5 is pinned by its fixture (a short inland spur removed, a coast line and an L-zone run kept)
without a control (one rule, the fixture fails on any change). Controls 1-4 are fixtures in
`tests/map_generator_test.gd` / `tests/segment_graph_test.gd` and build in one group; 5-7 are
structure tests over seeds and run in a second group.
