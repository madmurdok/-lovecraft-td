# LT-141: Map v2 island-first generator, 1-cell channels, segment chokepoints

Design note (LT-141/S1). Replaces the LT-130 P1 skeleton generator's layout step (LT-130 §3 steps
4-9) with an island-first layout whose walkable network is one cell wide everywhere, and moves the
§8 chokepoint unit from a cell to a channel segment. Builds on LT-18 §2/§5/§8, LT-130 (§3
determinism, §10 deviations, §11 measurements), LT-109 §2.2 (the map-dict seam). The generator
stays in `sim/mapgen/` (owner, LT-130 §10 item 14).

Owner idea (2026-11-27): islands always separated by 1-cell channels, so a barricade fully blocks
wherever it stands (2-wide channels let enemies walk around one). Loops stay required (LT-130 Q2).
Chokepoint = channel segment between junctions, not a cell.

**Correction to the task premise (measured here, §2.3).** LT-130 §11 blamed the p1_large time on
C5 ("one route field per chokepoint"). A probe on the current code says otherwise: C5 already
stops after **1.3 field builds per map** (its early exit fires on the trunk), about 3 % of
`evaluate`. **90 % of `evaluate` is `disc_table`** (each route cell's disc scans all 576 cells),
and `attempt()` itself costs about as much as `evaluate`. Segment chokepoints are still the right
unit for 1-cell channels, but they do not fix the time on their own; §2.3 adds the two fixes that
do (ball-enumerated discs, a worklist thinning), both in this task's code slice.

## 1. Algorithm

### 1.1 Terms

- **Walkable** = CHANNEL, ENTRY, LIGHTHOUSE (`GenMap.is_walkable`, unchanged).
- **Thin network**: every walkable cell with exactly 2 walkable neighbours (a *chain cell*) has two
  neighbours that are not adjacent and share no walkable neighbour other than it. Equivalently: no
  walkable cycle of length <= 4 passes through a chain cell (hex: no triangle; square: no 2x2).
  Then any walk through a chain cell must use it: a barricade there cannot be walked around
  locally. Tested only through `grid.neighbours` / `grid.steps` (G10), so it holds on hex and
  square alike.
- **Node**: a walkable cell that is not a chain cell (degree 1, 3 or more; ENTRY and L always).
  Adjacent node cells form one node (a hex junction can be a triangle of three degree-3 cells; a
  barricade on one of them still cuts its own branch completely). Node id = lowest
  `grid.index` among its cells.
- **Segment**: a maximal run of chain CHANNEL cells; it joins two nodes (a *through* segment) or a
  node and a degree-1 node (a dead end = a pocket). Segment id = lowest `grid.index` among its
  cells.
- **Mesh**: all channel cells before the network is chosen (every island fully ringed).

### 1.2 Steps of one attempt (draw order as listed)

1. Grid via `GridFactory.make`; every cell ISLAND (unchanged).
2. Sea band, east edge, depth drawn per text row (unchanged, LT-130 §3 step 2).
3. **Island seeds** (dart throwing): pool = land cells in ascending `grid.index`; repeat: draw one
   (`rng.pick`), append it to the seeds, drop pool cells within `island_spacing - 1` steps of it;
   until the pool is empty.
4. **Regions**: multi-source BFS over land from the seeds in draw order (FIFO queue, neighbours
   in `neighbours()` order). Every land cell gets a region id = its seed's draw index.
5. **Mesh**: a land cell next to a lower-numbered region becomes CHANNEL (the LT-130
   `_split_islands` boundary rule, now walkable instead of ROCK). Every region is then ringed by
   channel or sea or the map edge.
6. **Thin** (`_thin`): a CHANNEL cell with >= 2 walkable neighbours becomes ROCK when its walkable
   neighbours stay linked without it (two neighbours are linked when adjacent or when they share a
   walkable neighbour other than the cell). Worklist, not full passes: start with every CHANNEL
   cell in ascending index; after a removal, push the removed cell's walkable neighbours; pop the
   lowest index first (a binary heap of indexes, as in `RouteField`). Connectivity is preserved by
   construction; the result is thin (probe, §2.3: 0 chain-cell violations on 60 maps, hex).
   ENTRY and L are never removed.
7. **Terminals**:
   - `L`: candidates = mesh cells with text x in `[1, l_zone_x]` (default 3) and y in the middle
     half, ascending index; draw one; it becomes LIGHTHOUSE. None -> reject `S4`.
   - Entries: `k = randi_range(entries_min, entries_max)`; rows split into `k` bands as today;
     per band, candidates = mesh cells next to SEA in the band's rows, ascending index; draw one;
     ENTRY. A band without a candidate, or a candidate next to a placed entry, places nothing
     (-> `S2`, as LT-130 §10 item 5).
   - Re-run `_thin` on the cells around the terminals (a terminal may turn a triangle corner into
     a redundant cell).
8. **Segment graph** of the mesh: `SegmentGraph.build(m)` (new, §5), nodes and segments as §1.1.
9. **Open network** on the segment graph. Weights: segment length in cells, times
   `(100 + j) / 100` with `j = randi_range(0, route_jitter_pct)` drawn once per segment in
   ascending segment id (variety without a walk). Shortest paths: Dijkstra over nodes, ties by
   (cost, node id); no Dictionary iteration.
   - **Trunk**: target cell = text `(L.x + funnel_steps, mean entry row)` as today; `F` = the
     node nearest the target (steps, then id) whose shortest open distance from `L` is at least
     `floor_cells + 1` cells; trunk = the shortest path `L -> F`. Trunk nodes other than `F` are
     forbidden to everything below (so every route enters the trunk at `F`: C3 by construction).
   - **Corridors**: per entry in entry order, the shortest path `entry -> F` avoiding the trunk.
     No path -> reject `S1`.
   - **Loops** (`loops_min..loops_max`, drawn): per loop, candidates = for each open node `a` not
     on the trunk (ascending id), the shortest path through *closed* segments and closed nodes
     only to another open non-trunk node `b`, with length in `[loop_len_min, loop_len_max]` cells;
     draw one candidate; open it; record `(a, b)` in `GenMap.links`. One entry works the same way
     (the loop bypasses a stretch of the single corridor). Fewer loops placed than `loops_min` ->
     reject `S5` (loops are required; the metric's C5 then checks they matter per route, §2).
   - **Pockets** (`pockets_min..pockets_max`, drawn): candidates = closed segments with exactly
     one end at an open non-trunk node, the other end node closed, length in
     `[pocket_len_min, pocket_len_max]`, and their first cell within `pocket_sea_steps` of the sea;
     draw one per pocket; open its cells (not the far node) -> a dead end.
10. **Close**: every mesh cell not opened becomes ROCK (closed segments are rock seams between
    islands; owner Q1). Then `_thin` again on the cells next to closed ones (a node cluster cell
    whose branch closed is now redundant).
11. **Islands**: ISLAND components (`_land_components`, unchanged); larger than `island_max` ->
    `_split_islands` (unchanged, rock seams); the C7 zone -> ROCK (LT-130 §10 item 4); smaller
    than `island_min` -> ROCK.
12. **Structural checks** in `MapGenerator.check`: `S2` entries, `S4` no L cell, `S5` loops,
    then **`S3` thin**: `SegmentGraph.thin_violations(m)` must be empty (a bug catcher: the
    construction should never fail it; a rise in S3 in the report is a defect, not tuning). Then
    `RouteField.build`, `S1`, the metric.

The square grid uses the same steps (only `neighbours/steps/index/text_of`); its junctions can
have 4 branches and its thin test catches 2x2 blocks. Tests run both kinds (§6, S4).

### 1.3 Why loops and connections are guaranteed

- Every region is ringed by mesh, so the mesh is connected and has one cycle per interior island:
  the loop step always has closed paths to choose from; `S5` catches the rare map where none fits
  the length window.
- Entries and `L` are chosen *on* the mesh, so they connect without carving; corridors are graph
  paths, so `S1` only fires when the trunk cut every path (a corridor then has no route) and the
  attempt is retried.
- Opening only removes walkable cells from a thin mesh, and removing walkable cells cannot create a
  short cycle, so the network stays thin; step 10's `_thin` handles node clusters; step 12's S3
  proves it per map.

### 1.4 Determinism (unchanged contract, LT-130 §3)

One `MapRng` per attempt (`map_seed * 1000 + attempt`), draws only `randi_range` / `pick`, in the
fixed order of §1.2; candidates in ascending `grid.index` or ascending node/segment id; Dijkstra
and the thinning worklist keyed by integers (`cost * count + id`); Dictionaries for lookups only.
`SimRng` is not used. Digest format unchanged (`GenMap.canonical`), so a digest still identifies
a map.

### 1.5 New and dropped params (`MapGenParams`)

| Param | Default | Note |
|---|---|---|
| `island_spacing` | 4 | probe: 3 gives median island 3 cells, 5 median 15; 4 gives median 9 (p10 2, p90 23), so `island_max` splits and `island_min` rocks the tails |
| `l_zone_x` | 3 | L candidates' text x range `[1, l_zone_x]` |
| `route_jitter_pct` | 40 | per-segment weight jitter for trunk/corridors |
| `loop_len_min` / `loop_len_max` | 4 / 16 | loop path length window in cells |
| dropped | | `wide_pct` (no 2-wide steps), `waypoint_jitter` (no waypoints). `island_seed_div` stays for `_split_islands`. |

`pocket_*`, `loops_*`, `funnel_steps`, `island_min/max`, `entries_*`, `sea_*` and every §8
threshold keep their names. The measure slice tunes the defaults (double/halve first).

## 2. Segment chokepoints

### 2.1 Definition

The cell-level test stays (a CHANNEL route cell with >= K buildable cells within R whose exposure
to the route is >= E). A **chokepoint segment** of route `r` = a segment of the final network
that `r` passes through and that holds at least one such cell. Its **representative** = its
chokepoint cell nearest the entry (route position). Node cells are never chokepoints (LT-130 §10
item 1 already excludes ENTRY and L; junction cells join it).

Rules that change (the others keep their definitions):

- **C1**: `>= M` chokepoint *segments* per route, their representatives spaced `>= S` route cells
  apart (greedy from the entry, `c1_spaced` unchanged on representative positions).
- **C3**: per route, the chokepoint segment nearest `L` that has a chokepoint cell at field cost
  `>= floor_cells`; all routes must name the same segment id (was: the same cell). The share rule
  is unchanged (cells).
- **C5**: one field per segment: block the segment's representative cell. In a thin network every
  cell of a segment gives the same field for every entry (a walk through any chain cell enters the
  segment at one end and leaves at the other), so one build per segment is exact, not an
  approximation. The pass rule is owner Q2. The early exit and the per-map cache keyed by segment
  id stay.
- C2, C4, C6, C7: unchanged (cells).

`MetricReport` gains `segments: Array` (segment ids per route, in route order), keeps
`chokepoints` as the representative cells (one per chokepoint segment, so the report's `chokes`
count becomes a segment count) and adds `choke_cells: Array[int]` (cell-level count per route,
for comparison with LT-130) and `c5_builds: int`.

### 2.2 Expected count per route

A route breaks into segments only where open branches meet: its entry, the loop ends on it (2 per
loop touching it), the pocket mouths on it, the corridor merges and `F`. With 1-2 loops and 1-3
pockets: **about 3-7 segments per route, of which 2-6 chokepoint segments**, against ~30
chokepoint cells per route today (p1_large; 28.9 in the probe). The measure slice reports the
real median (S6).

### 2.3 Time: what actually costs, and the fixes

Probe on the current code (p1_large, seeds 1-30, 37 attempts; machine at load 146-215, so only the
shares are meaningful, `user` 41 s vs `real` 89 s):

| Part (per attempt) | ms under load | share |
|---|---|---|
| `attempt()` (layout) | 417 | ~46 % of the total |
| `evaluate()` | 483 | ~54 % |
| of which `disc_table` | 438 | 91 % of evaluate |
| of which C5 field builds (1.3 per map) | 14 | 3 % |
| of which exposures + chokepoints, C2, C3 | 6 | 1 % |

So:

1. **`disc_table` by ball enumeration** (the fix for evaluate): `disc(m, cell, r)` today tests every
   grid cell (576) per route cell. Instead BFS from `cell` over `neighbours()` up to
   `floor(1.5 * r)` steps (covers hex, where steps <= 1.16 R, and square, steps <= 1.42 R), keep
   ISLAND cells passing `_within`, sort the indexes ascending. Same output set and order, ~37-50
   candidates instead of 576: about 12x less work. The existing disc tests (37 on every interior
   hex cell, step-ball match, square counts) pin that the output is unchanged.
2. **Layout cost**: the island-first layout must stay well under today's. The probe's naive
   prototype (full-pass thinning with Dictionary sets) cost 190-280 ms under the same load, too
   slow; hence §1.2 step 6's worklist and `Packed*Array` flags. Budget for the measure slice:
   `attempt()` mean <= 30 ms unloaded on p1_large.
3. **C5 per segment** cuts builds from "per chokepoint cell" to "per segment"; today's early exit
   already keeps it at 1.3, so this matters for correctness under Q2 (a), where cuts no longer
   stop the scan and the scan walks to the first loop segment: <= ~7 builds per map.

Target: p1_large p95 < 200 ms on a quiet machine (LT-130 §5 bar; S26 measured 241.6 ms).

## 3. What changes elsewhere

- **Barricades** (LT-18 §5, not built yet; only the `extra_cost` seam exists in
  `sim/rules/route_provider.gd`): rules unchanged (CHANNEL cell, not entry/L/floor). On a thin
  network one barricade blocks its whole segment, so routing under the breach weight switches
  whole segments, and a barricade also fully stops flood water along its segment (LT-18 §6.1). A
  barricade on a junction cell blocks one branch (cluster) or all its branches (single-cell
  junction): a balance note for LT-18's barricade task, not decided here. LT-18 §2's "Channels
  are 1-2 cells wide" becomes "1 cell"; the code slice updates that line.
- **Route source (LT-109)**: no change. `FieldRouteProvider` reads MapDef v2 from the map dict;
  `GenMap.to_map_dict()` and the legend `~#.^SL` are unchanged, so both generators feed it alike
  (LT-109 §2.2 already says so). `RouteField` is unchanged.
- **Bots** (`tools/bot_runs.gd`, `tools/bot/*`): they play `data/map.json`; the generator does not
  reach them. No change.
- **Mapgen report** (`tools/mapgen/mapgen_report.gd`, `scripts/mapgen-report.sh`): per-map line
  `chokes=[..]` becomes chokepoint segments, plus `cells=[..]` (cell-level count) and
  `c5=<builds>`; summary adds median chokepoint segments per route, mean C5 builds per map and
  mean ms of `attempt()` vs `evaluate()` (to keep §2.3 honest). Reject codes gain S3, S4, S5.
  Bar unchanged (reject < 30 %, p95 < 200 ms, no cap failure).
- **Viewer** (`tools/proto/map_viewer.gd`): chokepoint rings on representatives, chokepoint
  segments drawn as a thicker route stroke; `F`, links and pockets as today; title "LT-141".
- **Golden replays**: **no regen.** `golden_replay_test.gd` / `golden_trace_test.gd` run
  `data/map.json` and `tests/fixtures/golden_data/`; nothing in `sim/` outside `sim/mapgen/`
  references the generator (grep: only `tools/mapgen`, `tools/proto` and three test files). What
  re-pins: `tests/map_generator_test.gd` `ATTEMPT0_DIGESTS`, `GENERATE_DIGESTS`,
  `GENERATE_ATTEMPTS`, `GENERATE_CHOKES` (computed by running the code, never typed).

## 4. Owner questions

**Q1. What happens to mesh segments the network does not use?**
- (a) They become ROCK seams **(Recommended)**. Benefit: islands stay 4-12 cells, the map reads
  like LT-130 (dark seams between grey islands), the walkable network is exactly the chosen
  trunk, corridors, loops and pockets. Risk: less buildable land; seams may read as walls.
- (b) They merge into the neighbouring islands (become ISLAND). Benefit: more build land, fewer
  lines. Risk: islands of 20-40 cells; a tower on a big island sees several channels, so
  chokepoints get dense and C1/C3 tuning restarts.
- (c) Keep every gap open (every island ringed by water). Benefit: the most literal reading of
  "always separated by channels", most route choice. Risk: a maze; every segment lies on a cycle,
  so a barricade only ever detours by a few cells; routes hard to read; C3's shared approach
  rarely holds.

**Q2. C5 with 1-cell channels (the trunk is now always a cut).** Today's rule (LT-130 Q2:
"cut or detour >= D") passes every route at its trunk segment, so a route with no loop on it
passes.
- (a) Every route needs a segment with a finite detour `>= D` (a real loop); cuts are allowed but
  do not count **(Recommended)**. Benefit: matches the task's "loops still required per Q2(a)";
  every route offers a barricade choice. Risk: more rejects (tuned by loops and
  `loop_len_*`); C5 scans past the trunk, ~3-7 builds per map.
- (b) Keep "cut or `>= D`" and rely on the generator's S5 (at least `loops_min` loops per map).
  Benefit: no metric change. Risk: a loop may sit off some route; that route's barricades are pure
  stall walls.

**Q3. The LT-130 skeleton layout after this task.**
- (a) Replace it in place **(Recommended)**. Benefit: one generator, same API, ~200 fewer lines;
  LT-130's screenshots and report numbers (LT-130 §11) are the comparison. Risk: no A/B against the
  old layout once merged (git history only).
- (b) Keep both behind `MapGenParams.layout = "islands" | "skeleton"`. Benefit: A/B in the lab
  any time. Risk: two layouts to test and maintain, and the skeleton's 2-wide steps keep its old
  time cost.

## 5. Edit map for the code slice

LT-134 moves files out of `sim/rules/` and `sim/core/` (class names unchanged); paths marked
**(may move)** must be looked up by `class_name` after it merges. `sim/mapgen/` itself does not
move (owner decision); check after LT-134.

**Change** (line ranges at `ec6f7be`):

| File | Symbol | Lines | Change |
|---|---|---|---|
| `sim/mapgen/map_generator.gd` (`MapGenerator`) | `REASON_ORDER` | 10 | add S3, S4, S5 after S2 |
| | `check` | 54-60 | S4/S5 from `GenMap.layout_error`, S3 via `SegmentGraph.thin_violations` |
| | `attempt` | 64-156 | rewrite to §1.2 |
| | `_walk`, `_carve`, `_middle_third`, `_pockets`, `_spur_cell_ok` | 158-276 | delete (Q3 a) |
| | `_sea_distance`, `_land_components`, `_split_islands` | 279-371 | keep |
| | new: `_island_seeds`, `_regions`, `_mesh`, `_thin`, `_terminals`, `_open_network` (trunk, corridors, loops, pockets), `_close` | | §1.2 steps 3-10 |
| `sim/mapgen/chokepoint_metric.gd` (`ChokepointMetric`) | `MetricReport` | 17-35 | add `segments`, `choke_cells`, `c5_builds` |
| | `evaluate` | 38-96 | build `SegmentGraph` once; segment chokepoints; C1 on representatives |
| | `disc` | 109-118 | ball enumeration (§2.3) |
| | new `choke_segments(graph, route, positions)` | | positions -> representative positions per segment |
| | `c3_convergence` | 206-249 | compare segment ids |
| | `c5_detours` | 267-288 | one build per segment, cache keyed by segment id |
| | `c5_passes` | 291-296 | per Q2 |
| `sim/mapgen/map_gen_params.gd` (`MapGenParams`) | `KEYS`, `NON_NEGATIVE`, vars | 9-65 | §1.5 |
| | `check` | 138-171 | bounds: `island_spacing >= 2`, `loop_len_min <= loop_len_max`, `l_zone_x < width` |
| `sim/mapgen/gen_map.gd` (`GenMap`) | extras | 20-27 | drop `waypoints`; add `layout_error: String`, `trunk: Array[Vector2i]` (viewer) |
| `tools/mapgen/mapgen_report.gd` | `_main` summary, `map_line` | 18-118, 122-145 | §3 |
| `tools/proto/map_viewer.gd` | `_draw_tile` | 108-156 | §3 |
| `docs/design/LT-18-map-v2.md` | §2 | 67 | "1-2 cells wide" -> "1 cell wide (LT-141)" |

**New**: `sim/mapgen/segment_graph.gd` (`SegmentGraph`, RefCounted, pure; no "grid" in the file
name, so G10 treats it as ordinary sim code): `static build(m) -> SegmentGraph` over walkable
cells; `seg_of(cell) -> int` (-1 for node cells), `node_of(cell) -> int`, `segments` (cells in
order, end node ids, length), `shortest(from_node, to_node, weights: PackedInt64Array,
forbidden: PackedByteArray) -> PackedInt64Array` (segment ids); `static thin_violations(m) ->
Array[Vector2i]`. The generator calls it on the mesh, the metric on the final map.

**Read for context**: `GridTopology` (abstract API; `sim/rules/grid_topology.gd`, may move),
`HexGrid.neighbours/steps` and `SquareGrid.neighbours/steps` (`sim/rules/hex_grid.gd`,
`square_grid.gd`, may move), `GridFactory.make` (may move), `RouteField.build` / `_push` / `_pop`
(`sim/mapgen/route_field.gd` 20-56, 112-148: the heap pattern to copy), `MapRng.pick`,
`MapGenerator._split_islands` (the boundary rule step 5 reuses), `tests/sim_boundary_test.gd`
(engine allowlist; no new RNG home needed), `tests/architecture_guard_test.gd` G10 (362-400).

## 6. Proposed slices (one kind of work each)

| Slice | Kind | Model | Scope |
|---|---|---|---|
| S2 | code | opus (real logic: thinning, graph paths) | §5 edit map; new `SegmentGraph`; targeted runs of the three mapgen suites only; re-pin digests by running the code |
| S3 | review | opus, fresh | diff vs this note: determinism (no Dictionary iteration, draw order), G10/G15, thin proof, C5 exactness |
| S4 | tests | sonnet with this list | `tests/segment_graph_test.gd` (new); rewrite `map_generator_test.gd` structure test (thin, islands 4-12, pockets dead ends, >= `loops_min` cycles, entries on the sea, L in its zone) on hex and square; C1/C3/C5 fixtures in `chokepoint_metric_test.gd` |
| S5 | verify | opus, fresh | mapgen suites + guards; the controls below in one throwaway worktree, one background script |
| S6 | measure | sonnet | `scripts/mapgen-report.sh` 1000 seeds both presets with `uptime` and `time -p`; ms p95 (target < 200 large), `attempt()`/`evaluate()` split, chokepoint segments per route (median), C5 builds per map, reject rate (< 30 %) by code; viewer screenshots seeds 1-20 both presets (`-- --mute`) next to `docs/design/LT-130/p1-*.png`; tune `island_spacing`, `loop_len_*`, `route_jitter_pct` by double/halve |

Controls for S4/S5 (revert in code, the named test must fail), 8:

1. `_thin` returns without removing anything -> structure test fails (thin violations on hex).
2. `_thin`'s link test checks adjacency only (no shared-neighbour link) -> square 2x2 fixture in
   `segment_graph_test.gd` keeps a 2x2 block and fails.
3. Step 10 leaves unused mesh cells as CHANNEL -> structure test "cycles <= loops_max per map"
   (cyclomatic number of the walkable graph) fails.
4. The loop step opens nothing -> structure test ">= loops_min cycles" fails (and S5 is never
   raised: a separate assertion that `attempt` of a no-loop fixture param sets S5).
5. `c5_detours` blocks the segment's end node instead of its representative -> a fixture where
   the node is shared by two branches gives a different delta; `test_c5_segment_detour` fails.
6. `choke_segments` returns every chokepoint cell (no grouping) -> fixture with two chokepoint
   cells in one segment expects 1 chokepoint segment; fails.
7. `c3_convergence` compares representative cells, not segment ids -> fixture where two routes
   enter the shared trunk segment at different chokepoint cells must pass; fails.
8. `disc` enumerates `floor(1.0 * r)` steps instead of `1.5 * r` -> the square disc count test
   fails (corner cells at Manhattan 4 within R 3 dropped).

The LT-130 controls T1, T2, T8 (`map_generator_test.gd` header) stay valid and are not re-run
unless their code changes.
