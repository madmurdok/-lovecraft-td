# LT-141: Map v2 island-first generator, 1-cell channels, segment chokepoints

Design note (LT-141/S1, revised for the owner decisions of §4). Replaces the LT-130 P1 skeleton
generator's layout (LT-130 §3 steps 4-9) with an island-first layout: islands are laid out first,
**every gap between two islands is an open, one-cell-wide channel** (owner Q1 (c)), and the §8
chokepoint unit moves from a cell to a channel segment. Builds on LT-18 §2/§5/§7/§8, LT-130 (§3
determinism, §10 deviations, §11 measurements), LT-109 §2.2 (the map-dict seam). The generator
stays in `sim/mapgen/` (owner, LT-130 §10 item 14).

Owner idea (2026-11-27): islands always separated by 1-cell channels, so a barricade fully blocks
wherever it stands (2-wide channels let enemies walk around one). Loops stay required (LT-130 Q2).
Chokepoint = channel segment between junctions, not a cell.

**Correction to the task premise (measured, §2.4).** LT-130 §11 blamed the p1_large time on C5
("one route field per chokepoint"). A probe on the current code says otherwise: C5 already stops
after **1.3 field builds per map**, about 3 % of `evaluate`. **91 % of `evaluate` is
`disc_table`** (each route cell's disc scans all 576 cells), and `attempt()` costs about as much
as `evaluate`. The two fixes that do cut the time (ball-enumerated discs, worklist thinning) are in
this task (owner, §4).

**Findings from Q1 (c), stated up front** (details in §2.3):

- F1. **The generator no longer designs a network; it designs islands.** With every gap open there
  is nothing to choose between islands: no trunk, no corridors, no placed loops, no placed pockets.
  Routes are the route field's shortest paths across a uniform island mesh. The knobs that still
  shape play are island size (`island_spacing`, `island_min/max`) and where `L` and the entries
  sit. LT-130's `funnel_steps`, `loops_*`, `pockets_*`, `wide_pct`, `waypoint_jitter` go.
- F2. **C1 and C2 become automatic.** Every channel cell borders islands, so nearly every segment
  is a chokepoint segment and no route stretch is blind. They stay as cheap guards, not as shaping
  rules.
- F3. **C5 under Q2 (a) stays true but barely selective.** Every segment off the entry stubs lies
  on a cycle; blocking it costs the detour around one island (about half its ring minus the
  segment, ~5-10 cells for a 9-cell island), so ">= D (4)" passes almost always. The rule still
  bites on the one real risk of an all-open mesh, a tiny loop around a small island; §1.2 step 5
  removes those by construction, so a C5 reject rate near 0 is expected, not a bug.
- F4. **C3 (shared final approach) is the rule at risk.** Without a built trunk, routes share a
  tail only where the field's shortest-path tree merges them; near `L` they may still arrive by
  different segments. §1.2 step 7 offers one lever (`L` at a dead-end stub, A/B in the measure
  slice); if C3 still dominates rejects, that is an owner decision (loosen C3 or a placed trunk),
  reported by S6.
- F5. **Barricades become route lengtheners, not walls.** Outside the entry stubs no barricade
  cuts a route; each one adds the island detour, and enemies re-route rather than breach (§3).

## 1. Algorithm

### 1.1 Terms

- **Walkable** = CHANNEL, ENTRY, LIGHTHOUSE (`GenMap.is_walkable`, unchanged).
- **Thin network**: every walkable cell with exactly 2 walkable neighbours (a *chain cell*) has two
  neighbours that are not adjacent and share no walkable neighbour other than it. Equivalently: no
  walkable cycle of length <= 4 passes through a chain cell (hex: no triangle; square: no 2x2).
  Then any walk through a chain cell must use it: a barricade there cannot be walked around
  locally. Tested only through `grid.neighbours` / `grid.steps` (G10), on hex and square alike.
- **Node**: a walkable cell that is not a chain cell (degree 1, 3 or more; ENTRY and L always).
  Adjacent node cells form one node (a hex junction can be a triangle of three degree-3 cells; a
  barricade on one of them still cuts its own branch completely). Node id = lowest `grid.index`
  among its cells.
- **Segment**: a maximal run of chain CHANNEL cells; it joins two nodes (a *through* segment) or a
  node and a degree-1 node (a *stub*: a dead end). Segment id = lowest `grid.index` among its
  cells.
- **Mesh**: the channel cells after step 6: the whole walkable network (Q1 (c): nothing is closed).

### 1.2 Steps of one attempt (draw order as listed)

1. Grid via `GridFactory.make`; every cell ISLAND (unchanged).
2. Sea band, east edge, depth drawn per text row (unchanged, LT-130 §3 step 2).
3. **Island seeds** (dart throwing): pool = land cells in ascending `grid.index`; repeat: draw one
   (`rng.pick`), append it to the seeds, drop pool cells within `island_spacing - 1` steps of it;
   until the pool is empty.
4. **Regions**: multi-source BFS over land from the seeds in draw order (FIFO queue, neighbours in
   `neighbours()` order). Every land cell gets a region id = its seed's draw index.
5. **Mesh and island sizes** (no draws; at most `size_rounds` rounds, default 4):
   - mesh: a land cell next to a lower-numbered region is CHANNEL, the others ISLAND (the LT-130
     `_split_islands` boundary rule, now walkable instead of ROCK, so two islands never touch);
   - island too small (`< island_min` cells): its region is relabelled to its neighbouring region
     with the lowest id (merge), so no tiny island is left ringed by a short loop (F3);
   - island too large (`> island_max`): a new region is seeded at its cell farthest (steps) from
     its seed, ties by lowest index, and the region is re-split by BFS from both seeds (split by a
     channel, not a rock seam);
   - recompute the mesh; stop when no island is out of range or the rounds ran out. What is left
     out of range is kept as is and counted by the report (probe: spacing 4 gives median 9, p10 2,
     p90 23 cells before this step).
6. **Thin** (`_thin`): a CHANNEL cell with >= 2 walkable neighbours becomes ROCK when its walkable
   neighbours stay linked without it (two neighbours are linked when adjacent or when they share a
   walkable neighbour other than the cell). On hex this is exactly the classic simple-point test
   (the walkable ring cells form one run), so thinning never joins two islands and never opens a
   loop. Worklist, not full passes: start with every CHANNEL cell, pop the lowest index (a binary
   heap of indexes, as in `RouteField`), after a removal push the removed cell's walkable
   neighbours. ENTRY and L are never removed. (Probe: 0 chain-cell violations on 60 hex maps.)
7. **Terminals**:
   - `L`: candidates = mesh cells with text x in `[1, l_zone_x]` (default 3) and y in the middle
     half, ascending index; with `l_on_stub` (default false; the C3 lever of F4) only stub-end
     cells (degree 1) count; draw one; it becomes LIGHTHOUSE. None -> reject `S4`.
   - Entries: `k = randi_range(entries_min, entries_max)`; rows split into `k` bands as today; per
     band, candidates = mesh cells next to SEA in the band's rows, ascending index; draw one;
     ENTRY. A band without a candidate, or a candidate next to a placed entry, places nothing
     (-> `S2`, LT-130 §10 item 5).
   - `_thin` again on the cells around the terminals.
8. **No network selection.** Every mesh cell stays CHANNEL (Q1 (c)). Loops are the rings around
   interior islands; pockets are the stubs (step 9).
9. **Pockets, derived**: `GenMap.pockets` = the stub segments of `SegmentGraph.build(m)`, mouth
   side first, ordered by segment id. They come from mesh lines that run into the sea (coast stubs
   not drawn as entries: near the sea, LT-18 §7's flood pockets) or into the north, south or west
   map edge. Their number and length follow from the layout and are reported, not drawn.
10. **C7 zone**: ISLAND cells in the zone (top `c7_hud_rows` rows, within `c7_l_cover` steps of
    `L`) become ROCK (LT-130 §10 item 4). Their ring channels stay open.
11. **Structural checks** in `MapGenerator.check`: `S2` entries, `S4` no L cell, then **`S3`
    thin**: `SegmentGraph.thin_violations(m)` must be empty (a bug catcher: the construction
    should never fail it; any S3 in the report is a defect, not tuning). Then
    `RouteField.build`, `S1`, the metric.

The square grid uses the same steps (only `neighbours/steps/index/text_of`); its junctions can
have 4 branches and its thin test catches 2x2 blocks. Tests run both kinds (§6).

### 1.3 Why loops and connections are guaranteed

- **Connected**: the mesh is the boundary of a region partition of one connected land area, so it
  is connected; thinning removes only cells whose neighbours stay linked. `L` and the entries are
  chosen *on* the mesh, so every entry reaches `L` and `S1` should never fire (a bug catcher too).
- **Loops**: every island not touching the sea or the map edge is ringed by a cycle; probe at
  spacing 4: ~33 islands per 32 x 18 map, so tens of independent cycles. Loops are no longer a
  generator step that can fail (LT-130's loop step and the S5 code of the first draft go).
- **Thin**: the mesh is thin after step 6 (hex: simple-point thinning; square: the link test
  removes 2x2 blocks); steps 7-10 add no walkable cells; step 11's S3 proves it per map.
- **No short loops**: step 5 merges islands below `island_min`, so no ring encloses a tiny island.
  Step 10 turns only island *cells* to ROCK; the ring around that island keeps its length, so it
  adds no shorter loop.

### 1.4 Determinism (unchanged contract, LT-130 §3)

One `MapRng` per attempt (`map_seed * 1000 + attempt`), draws only `randi_range` / `pick`, in the
order of §1.2 (seeds, sea, L, entries: fewer draws than LT-130); candidates in ascending
`grid.index` or ascending node/segment id; the thinning worklist keyed by integers; Dictionaries
for lookups only. `SimRng` is not used. Digest format unchanged (`GenMap.canonical`, pockets now
the derived stubs).

### 1.5 Params (`MapGenParams`)

| Param | Default | Note |
|---|---|---|
| `island_spacing` (new) | 4 | probe: 3 gives median island 3 cells, 5 median 15 |
| `size_rounds` (new) | 4 | step 5 merge/split rounds |
| `l_zone_x` (new) | 3 | L candidates' text x range `[1, l_zone_x]` |
| `l_on_stub` (new, bool) | false | F4 lever; A/B in S6 |
| kept | | `grid_kind`, `width`, `height`, `entries_*`, `sea_*`, `island_min`, `island_max`, `attempt_cap`, every §8 threshold |
| dropped | | `funnel_steps`, `waypoint_jitter`, `wide_pct`, `loops_min/max`, `pockets_min/max`, `pocket_len_min/max`, `pocket_sea_steps`, `island_seed_div` |

The measure slice tunes the defaults (double/halve first). `from_dict` rejects the dropped keys as
unknown (LT-130 §10 item 8 behaviour), so an old `--params` file fails loudly.

## 2. Segment chokepoints

### 2.1 Definition

The cell-level test stays (a CHANNEL route cell with >= K buildable cells within R whose exposure
to the route is >= E). A **chokepoint segment** of route `r` = a segment that `r` passes through
and that holds at least one such cell. Its **representative** = its chokepoint cell nearest the
entry (route position). Node cells are never chokepoints (LT-130 §10 item 1 excludes ENTRY and L;
junction cells join them).

Rules that change (the others keep their definitions):

- **C1**: `>= M` chokepoint *segments* per route, representatives spaced `>= S` route cells apart
  (greedy from the entry, `c1_spaced` unchanged on representative positions).
- **C3**: per route, the chokepoint segment nearest `L` that has a chokepoint cell at field cost
  `>= floor_cells`; all routes must name the same segment id (was: the same cell). Share rule
  unchanged (cells).
- **C5**: one field per segment: block the representative cell. In a thin network every cell of a
  segment gives the same field for every entry (a walk through any chain cell enters the segment
  at one end and leaves at the other), so one build per segment is exact. **Pass rule (owner Q2):
  the route has a segment whose detour is finite and `>= D`; cuts are allowed but do not count.**
  The scan runs from the `L` end, stops at the first qualifying segment, cache keyed by segment id.
- C2, C4, C6, C7: unchanged (cells).

`MetricReport` gains `segments: Array` (segment ids per route, route order), keeps `chokepoints`
as the representative cells (so the report's `chokes` count is a segment count), adds
`choke_cells: Array[int]` (cell-level count per route, to compare with LT-130) and
`c5_builds: int`.

### 2.2 Expected counts per route

Probe (layout only, spacing 4, before step 5): 187 channel cells per map, 81 of them node cells.
Segments are therefore short, about 1-2 cells between junctions, and a 25-35-cell route crosses
**about 10-15 segments, nearly all of them chokepoint segments** (every channel cell borders
islands), against ~29 chokepoint cells per route today. C5 builds: the first segment from the `L`
end is usually on a cycle around an island with a detour `>= D`, so **1-2 builds per map**. S6
reports the real medians.

### 2.3 What the metric measures under Q1 (c)

| Rule | Selective? | What it measures now |
|---|---|---|
| C1 chokepoints | no (F2) | guard: a route that leaves island cover (C7 zone, a long coast run) |
| C2 blind stretch | no (F2) | same guard |
| C3 shared approach | **yes** (F4) | whether the field tree merges routes before the floor; the main reject source expected |
| C4 lengths | yes | route length and balance across entries; island size and `L`/entry rows drive it |
| C5 detour (Q2 a) | weakly (F3) | that a barricade near `L` costs at least D cells of walking; catches short rings |
| C6 floor room | no (LT-130 §10 item 10) | unchanged |
| C7 clickable | yes (by construction ROCK) | unchanged |

Proposal (no decision needed now): keep all rules; S6 reports reject share per code and the
detour distribution (min / median of the qualifying detour per route). If C3 rejects push the rate
over 30 %, S6 runs the `l_on_stub` A/B; if that is not enough, S6 hands the owner the choice
between loosening C3 and a placed trunk (which would close gaps, against Q1 (c)).

### 2.4 Time: what actually costs, and the fixes (owner: in this task)

Probe on the current code (p1_large, seeds 1-30, 37 attempts; machine at load 146-215, so only the
shares are meaningful; `user` 41 s vs `real` 89 s):

| Part (per attempt) | ms under load | share |
|---|---|---|
| `attempt()` (layout) | 417 | ~46 % of the total |
| `evaluate()` | 483 | ~54 % |
| of which `disc_table` | 438 | 91 % of evaluate |
| of which C5 field builds (1.3 per map) | 14 | 3 % |
| of which exposures + chokepoints, C2, C3 | 6 | 1 % |

1. **`disc` by ball enumeration**: today it tests every grid cell per route cell. Instead BFS from
   the cell over `neighbours()` up to `floor(1.5 * r)` steps (covers hex, steps <= 1.16 R, and
   square, steps <= 1.42 R), keep ISLAND cells passing `_within`, sort indexes ascending. Same
   output, ~37-50 candidates instead of 576 (~12x less). The existing disc tests (37 on every
   interior hex cell, step-ball match, square counts) pin that the output is unchanged.
2. **Layout**: the naive island-first prototype (full-pass thinning, Dictionary sets) cost
   190-280 ms under the same load, too slow; hence step 6's worklist and `Packed*Array` flags, and
   step 5's rounds recompute only the mesh. Budget: `attempt()` mean <= 30 ms unloaded on p1_large.
3. **C5 per segment**: 1-2 builds per map (§2.2), no regression.

Target: p1_large p95 < 200 ms on a quiet machine (LT-130 §5 bar; S26 measured 241.6 ms).

## 3. What changes elsewhere

- **Barricades** (LT-18 §5, not built; only the `extra_cost` seam in `RouteProvider`): placement
  rules unchanged. On a thin network a barricade blocks its whole segment and fully stops flood
  water along it. Under Q1 (c) it cuts a route only on an entry stub (or on `L`'s stub with
  `l_on_stub`); everywhere else the field re-routes around the island for ~5-10 cells (F5). With
  the breach weight of LT-18 §3, enemies breach only when that detour costs more than breaking
  through, so barricades mostly lengthen routes and steer them. The barricade task should weigh
  this (a junction barricade blocks up to 3 segments: stronger than a chain one); not decided here.
  LT-18 §2's "Channels are 1-2 cells wide" becomes "1 cell"; the code slice updates that line.
- **Route source (LT-109)**: no change. `FieldRouteProvider` (LT-18) reads MapDef v2 from the map
  dict; `GenMap.to_map_dict()` and the legend `~#.^SL` are unchanged. `RouteField` is unchanged.
  An all-open mesh makes the per-wave route plans (LT-109 §2.6) more sensitive to barricades:
  every barricade can change the planned route.
- **Bots** (`tools/bot_runs.gd`, `tools/bot/*`): they play `data/map.json`; no change.
- **Mapgen report** (`tools/mapgen/mapgen_report.gd`, `scripts/mapgen-report.sh`): per-map line
  `chokes=[..]` becomes chokepoint segments, plus `cells=[..]` (cell-level count),
  `detour=[..]` (qualifying C5 detour per route), `c5=<builds>`, `islands=<n> <min>/<med>/<max>`,
  `stubs=<n>`; summary adds medians of those, mean ms of `attempt()` vs `evaluate()`, and reject
  share per code. Reject codes: S1-S4 (S5 dropped). Bar unchanged (reject < 30 %, p95 < 200 ms,
  no cap failure).
- **Viewer** (`tools/proto/map_viewer.gd`): no links, no `F`; chokepoint rings on representatives;
  stubs hatched as pockets; title "LT-141".
- **Golden replays**: **no regen.** `golden_replay_test.gd` / `golden_trace_test.gd` run
  `data/map.json` and `tests/fixtures/golden_data/`; nothing outside `sim/mapgen/`, `tools/mapgen`,
  `tools/proto` and three test files references the generator. What re-pins:
  `tests/map_generator_test.gd` `ATTEMPT0_DIGESTS`, `GENERATE_DIGESTS`, `GENERATE_ATTEMPTS`,
  `GENERATE_CHOKES` (computed by running the code, never typed).

## 4. Owner decisions (2026-11-28)

- **Q1** unused mesh segments: "Оставить все открытыми" (option (c), not the note's
  recommendation): every gap between islands is an open channel; every island is ringed. Reworked
  in §1-§3, §5, §6; findings F1-F5 above.
- **Q2** C5 with 1-cell channels: "Нужен конечный обход >= D (Recommended)": a route needs a
  segment with a finite detour `>= D`; cuts do not count (§2.1).
- **Q3** the LT-130 skeleton layout: "Заменить (Recommended)": replaced in place, no layout switch.
- **Perf fixes** (ball-enumerated `disc_table`, worklist thinning): "В этой задаче (Recommended)".

The options as offered, for the record:

- Q1: (a) ROCK seams (recommended); (b) merge into neighbouring islands; (c) keep every gap open.
- Q2: (a) finite detour `>= D` required (recommended); (b) keep "cut or `>= D`" plus a generator
  loop check.
- Q3: (a) replace in place (recommended); (b) keep both behind `MapGenParams.layout`.

## 5. Edit map for the code slice

The code slice runs on the post-LT-134 layout: `GridTopology`, `HexGrid`, `SquareGrid`,
`GridFactory`, `RouteProvider`, `FixedRouteProvider` in `sim/grid/`; `SimRng` (and `SimTime`) in
`sim/kernel/`; class names unchanged. `sim/mapgen/` does not move. Line ranges below are at
`ec6f7be` for `sim/mapgen/` and `tools/`; re-find by symbol after LT-134 merges.

**Change**:

| File | Symbol | Lines | Change |
|---|---|---|---|
| `sim/mapgen/map_generator.gd` (`MapGenerator`) | `REASON_ORDER` | 10 | add S3, S4 after S2 |
| | `check` | 54-60 | S4 from `GenMap.layout_error`; S3 via `SegmentGraph.thin_violations` |
| | `attempt` | 64-156 | rewrite to §1.2 |
| | `_walk`, `_carve`, `_middle_third`, `_pockets`, `_spur_cell_ok`, `_sea_distance` | 158-301 | delete (no carving, pockets derived) |
| | `_land_components` | 304-330 | keep (island sizes in step 5) |
| | `_split_islands` | 333-371 | delete; its boundary rule moves into `_mesh` |
| | new: `_island_seeds`, `_regions`, `_mesh`, `_fit_island_sizes`, `_thin`, `_terminals` | | §1.2 steps 3-7 |
| `sim/mapgen/chokepoint_metric.gd` (`ChokepointMetric`) | `MetricReport` | 17-35 | add `segments`, `choke_cells`, `c5_builds` |
| | `evaluate` | 38-96 | build `SegmentGraph` once; segment chokepoints; C1 on representatives |
| | `disc` | 109-118 | ball enumeration (§2.4) |
| | new `choke_segments(graph, route, positions)` | | cell positions -> one representative per segment |
| | `c3_convergence` | 206-249 | compare segment ids |
| | `c5_detours` | 267-288 | one build per segment, cache keyed by segment id |
| | `c5_passes` | 291-296 | Q2: finite `>= D` only; CUT no longer passes |
| `sim/mapgen/map_gen_params.gd` (`MapGenParams`) | `KEYS`, `NON_NEGATIVE`, vars, presets | 9-85 | §1.5 |
| | `check` | 138-171 | bounds: `island_spacing >= 2`, `size_rounds >= 0`, `l_zone_x < width`; drop the removed keys' bounds |
| `sim/mapgen/gen_map.gd` (`GenMap`) | extras | 20-27 | drop `links`, `funnel`, `waypoints`; keep `pockets` (derived); add `layout_error: String` |
| `tools/mapgen/mapgen_report.gd` | `_main` summary, `map_line` | 18-118, 122-145 | §3 |
| `tools/proto/map_viewer.gd` | `_draw_tile` | 108-156 | §3 |
| `docs/design/LT-18-map-v2.md` | §2 | 67 | "1-2 cells wide" -> "1 cell wide, every gap open (LT-141)" |

**New**: `sim/mapgen/segment_graph.gd` (`SegmentGraph`, RefCounted, pure; no "grid" in the file
name, so G10 treats it as ordinary sim code): `static build(m) -> SegmentGraph` over walkable
cells; `seg_of(cell) -> int` (-1 for node cells), `node_of(cell) -> int`, `segments` (cells in
order, end node ids, `stub: bool`); `static thin_violations(m) -> Array[Vector2i]`. The metric and
step 9 use it; no shortest-path method is needed any more (no network selection).

**Read for context**: `GridTopology` abstract API (`sim/grid/grid_topology.gd`),
`HexGrid.neighbours/steps`, `SquareGrid.neighbours/steps` (`sim/grid/`), `GridFactory.make`
(`sim/grid/`), `RouteField.build` / `_push` / `_pop` (`sim/mapgen/route_field.gd` 20-56, 112-148:
the heap pattern for the thinning worklist), `MapRng.pick`, `MapGenerator._split_islands` (the
boundary rule `_mesh` reuses, before deleting it), `SimTime.UNITS_PER_CELL` (`sim/kernel/`),
`tests/sim_boundary_test.gd` (engine allowlist; no new RNG home), `tests/architecture_guard_test.gd`
G10 (its home dir follows LT-134 to `sim/grid/`).

## 6. Proposed slices (one kind of work each)

| Slice | Kind | Model | Scope |
|---|---|---|---|
| S2 | code | opus (real logic: thinning, size rounds, segment graph) | §5 edit map, after LT-134 merges; targeted runs of the three mapgen suites only; re-pin digests by running the code |
| S3 | review | opus, fresh | diff vs this note: determinism (no Dictionary iteration, draw order), G10/G15, thin and no-merge arguments, C5 exactness, Q2 pass rule |
| S4 | tests | sonnet with this list | `tests/segment_graph_test.gd` (new); rewrite `map_generator_test.gd` structure test on hex and square (thin; islands never adjacent; no ROCK outside the thinning corners and the C7 zone touching two islands; island sizes; stubs are dead ends; entries on the sea; L in its zone); C1/C3/C5 fixtures in `chokepoint_metric_test.gd` |
| S5 | verify | opus, fresh | mapgen suites + guards; the 8 controls below in one throwaway worktree, one background script |
| S6 | measure | sonnet | `scripts/mapgen-report.sh` 1000 seeds both presets with `uptime` and `time -p`: ms p95 (target < 200 large), `attempt()`/`evaluate()` split, chokepoint segments per route, C5 builds and detour distribution, island sizes, stubs, reject rate (< 30 %) per code; `l_on_stub` A/B if C3 dominates; viewer screenshots seeds 1-20 both presets (`-- --mute`) next to `docs/design/LT-130/p1-*.png`; tune `island_spacing` by double/halve |

Controls (revert in code, the named test must fail), 8:

1. `_thin` returns without removing anything -> structure test fails (thin violations on hex).
2. `_thin`'s link test checks adjacency only (no shared-neighbour link) -> the square 2x2 fixture
   in `segment_graph_test.gd` keeps the block and fails.
3. `_mesh` makes the boundary ROCK instead of CHANNEL for splits made in step 5 (the old
   `_split_islands` seam) -> structure test "no ROCK cell touches two islands" fails (Q1 (c):
   every gap open). Replaces the first draft's "cycles <= loops_max", which no longer holds.
4. Step 5 skips the small-island merge -> structure test "every island >= `island_min` (or counted
   as left over by the rounds cap)" fails on the pinned seeds.
5. `c5_detours` blocks the segment's end node instead of its representative -> a fixture where
   that node joins three segments gives a different delta; `test_c5_segment_detour` fails.
6. `choke_segments` returns every chokepoint cell (no grouping) -> fixture with two chokepoint
   cells in one segment expects 1 chokepoint segment; fails.
7. `c5_passes` lets CUT pass again (the pre-Q2 rule) -> fixture "one cut entry stub, every loop
   detour < D" expects C5; fails.
8. `disc` enumerates `floor(1.0 * r)` steps instead of `1.5 * r` -> the square disc count test
   fails (cells at Manhattan 4 within R 3 dropped).

The first draft's control "C3 compares cells, not segment ids" is folded into S4's C3 fixtures
without a control (the segment id comparison is one line, and control 6 already breaks segment
grouping). LT-130's T1, T2, T8 (`map_generator_test.gd` header) stay valid and are re-run only if
their code changes.
