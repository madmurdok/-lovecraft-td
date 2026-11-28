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
    (node-cluster corners). Closed cells become ROCK seams.
11. **C7 zone**: ISLAND cells in the zone become ROCK (LT-130 §10 item 4).
12. **Structural checks** in `MapGenerator.check`: `S2`, `S4`, `S5`, `S6`, then **`S3` thin**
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

## 7. Measurements (S16)

Tip f247961, hex only (`mapgen-report.sh` has no grid switch; `--params` could set `grid_kind`, not run). 1000 seeds from 1,
attempt cap 50, no code changes. Each screenshot is one window with seeds 1-20 side by side.

| Preset | Share | Reject (attempts) | Seeds w/o map | Top codes (share of attempts) | segs / chokes per route (median) | cut (median) | detour (median) | C5 per map | attempt() / check() ms | ms p95 (mean) |
|---|---|---|---|---|---|---|---|---|---|---|
| large | 25 | 90.1 % | 1.0 % | S5 36, S2 22, C5 16 | 6 / 6 | 0 | 6 | 2 | 33.3 / 10.2 | 1232 (435) |
| large | 50 | 89.4 % | 0.5 % | S5 36, S2 22, C3 12, C5 13 | 5 / 5 | 0 | 6 | 2 | 37.0 / 10.8 | 1392 (447) |
| large | 100 | 89.0 % | 0.1 % | S5 36, S2 22, C4 15, C3 13 | 4 / 4 | 33 | 7 | 2 | 30.0 / 7.7 | 989 (342) |
| small | 25 | 90.9 % | 0.7 % | S5 57, S2 14, S1 9 | 4 / 4 | 0 | 6 | 2 | 18.9 / 2.9 | 672 (237) |
| small | 50 | 89.9 % | 0.3 % | S5 57, S2 14, S1 9 | 4 / 4 | 0 | 7 | 2 | 20.1 / 3.0 | 686 (229) |
| small | 100 | 88.6 % | 0.1 % | S5 57, S2 14, S1 9 | 3 / 3 | 0 | 7 | 2 | 19.0 / 2.7 | 542 (191) |

"cut" is the report's median cut figure per route; "ms" is per accepted map including rejected attempts.
Raw: C1 stays under 1.5 %, C3/C4 vary with share (large C4 9 -> 15 % from 25 to 100).

Machine: load average 6.3 at the start (large 50), falling to 3.6-3.9 for the later runs (`uptime` is the first line of each log);
`real` ~= `user` (e.g. 460.5 s / 446.3 s), so the runs were CPU-bound, not waiting; sys ~1-2 s. The load was
moderate, so treat ms as indicative (the earlier runs may be inflated), not exact.

Reading:
1. Targets fail at every share: reject rate ~89-91 % (target < 30 %) and large p95 540-1400 ms (target < 200 ms); first-attempt pass 9-12 %.
   Share barely moves either; the lever is `S5` (36 % large, 57 % small) and `S2` (22 % / 14 %), not the share.
2. Share changes the structure only at the top: chokepoint segments per route fall 6 -> 5 -> 4 (large) as share rises, and the median cut
   is 0 at 25 and 50, 33 at 100 on large; on small it stays 0. Detour is flat (6-7). No 25/50/100 value brackets a sensible spot on
   the reject/time targets, so the bisect step was not run.
3. Fewest cap failures and fastest at 100 (large 1 cap failure, p95 989 vs 1392 at 50), but that is the cheapest, not a verified-best, share; the owner picks.

Screenshots (`docs/design/LT-141/`, seeds 1-20 each; next to LT-130's `docs/design/LT-130/p1-*.png`):
[large 0](LT-141/p1-large-s1-20-share0.png), [large 50](LT-141/p1-large-s1-20-share50.png), [large 100](LT-141/p1-large-s1-20-share100.png),
[small 0](LT-141/p1-small-s1-20-share0.png), [small 50](LT-141/p1-small-s1-20-share50.png), [small 100](LT-141/p1-small-s1-20-share100.png).
