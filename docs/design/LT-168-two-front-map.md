# LT-168: Two-front map (lighthouse in the centre, land west, sinking islands east)

Design note (LT-168/S1), docs only. Branch `docs/LT-168-two-front-map` from `release-0.18.0`
(4a5d5a0). Code goes in a later release, after the owner approves this note.

Owner idea (2026-11-30): a longer map with the lighthouse in the centre. West: the mainland, with
water above and below it. East: a chain of islands sinking into the sea. Deep Ones and floods come
from the sea (east); land creatures come from the land (west). One attack (wave) uses only one
side. The land side gets a mechanic analogous to the flood; its lore is open. One option: creatures
climb out of rifts in reality closer to the lighthouse, not from the map edge.

Builds on LT-18 (§3 route field, §6 flood, §8 metric, §9 generator, §13 decisions), LT-141 (the
island-first generator in `sim/mapgen/`, its determinism contract §1.6), LT-109 (route ids, the
group `"route"` key, `route_next` / `route_now` plans), LT-128 / LT-163 / LT-166 (b2 view,
terraces, camera 35/20).

**State of the code this note starts from (read, release-0.18.0).**

- The game still plays the v1 text map `data/map.json` (24x14 square, one route `main`). The
  LT-141 generator (`sim/mapgen/`) is a prototype used only by `tools/mapgen` and
  `tools/proto/map_viewer.gd`.
- LT-18's flood, barricades, `FieldRouteProvider` and MapDef v2 kinds are **not built**, and the
  tracker has no pending task for them. The land mechanic below is designed against LT-18 §6 as
  approved, not against running code. See Q7.
- `data/waves.json` has 10 waves; Deep Ones appear in waves 2, 3, 6, 8, 9, 10 (GDD §8's table is
  older). Group `"route"` exists (LT-109); `"any"` is reserved and rejected until Map v2
  (`sim/config.gd` `_check_routes`).

## 1. Layout and generator

### 1.1 Shape

```
x:  0 ............................ Lx ........................... W-1
    ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ^ . # . . # . .   ~ . # ~ ~ ~ ~ ~   north: coast water (west)
    E . # . . # . . # . . # . . # ^ # . . # . . # . . # . # ~ . ~ ~   east: islands, then sea
    E # # . . # # # # . . # # # # L # # # # . . # # . . # # # S ~ ~
    E . # . . . . # . . . . # . . ^ . . # . . . # . . ~ ~ # . ~ ~ ~   drowned islands -> SEA
    ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ^ ~ . # . . # ~ ~ ~ ~ # ~ ~ ~ ~ ~   south: coast water (west)
    |<------- land side -------->| |<------------ sea side ------------->|
```

(`E` = land entry on the west edge, `S` = sea entry, `^` = the ROCK spine; a sketch, not a
generated map.)

- **Size (Q1).** Proposed `57 x 18` hex: two `p1_large` halves (32 columns each, minus the L zone
  and the sea band they no longer need on the inner side) around a centre column `Lx = 28`. Each
  side then has about today's route lengths, so LT-141's measured thresholds (C4 20-52 hex) and
  reject rates stay meaningful per side. Alternative `45 x 18` (sides of 22): shorter waves, but
  routes near C4's `Lmin` 20.
- **Lighthouse.** Fixed column `Lx = W / 2`, row drawn in the middle half (as today's L zone,
  with `l_zone_x` replaced by the fixed column).
- **Spine.** Every cell of column `Lx` except `L` is ROCK. The two channel networks therefore meet
  **only at `L`**: a land wave never walks the sea side and the reverse, flood water never crosses
  (L is not floodable, LT-18 §6.1), and a barricade on one side never changes the other side's
  routes. Benefit: two independent LT-141 problems; each side keeps its own funnel `F`, trunk and
  C3. Risk: the cells next to `L` see both trunks; see "centre dominance" in §4.4.
- **Side of a cell** = sign of `text_x - Lx` (west = land, east = sea). Derived, never stored, so
  `GenMap` and the map dict gain no field for it (only the `"two_front"` flag, §2.1).

### 1.2 West: the mainland

- **Coast water**: per text column `x < Lx`, a north depth and a south depth are drawn in
  `[coast_min, coast_max]` (default 1..3) and those cells become SEA. The mainland is the band
  between. The west edge (`x = 0`) has no water: it is the land edge.
- **Network**: the same island-first mesh (LT-141 §1.2 steps 3-6) on the west cells. ISLAND here
  reads as high ground (hills, walls, farm plots), CHANNEL as roads and ravines. Kinds and rules
  are unchanged (towers on ISLAND, enemies on CHANNEL, barricades on CHANNEL); only the look
  differs by side (§4.5).
- **Land entries**: `k_land` in `[entries_min, entries_max]`, one per row band of the mainland,
  each a mesh cell on text column 0 (the land edge), not next to the coast water. Same S2 rule
  as today when a band has no candidate.
- **Pockets** on the land side are drawn near the land edge (the LT-141 rule with
  "within `pocket_sea_steps` of the sea" read as "of the side's spawn edge"). They matter for the
  land mechanic only if it spawns there (§3).
- The coast water is **not** a flood source and has no entries (the sea front is east only).
  Flyers of a land wave start at the land entries.

### 1.3 East: the sinking island chain

- **Sea band** on the east edge as today (`sea_min..sea_max` per row), sea entries next to it,
  pockets near it: the LT-141 east half, unchanged in rule.
- **Sinking** (new step after the share draw, before C7): in the outer band
  `text_x >= Lx + sink_from` (default 12), each island gets one draw `v = randi_range(1, 100)`
  in ascending first-cell order and drowns (all its cells ISLAND -> SEA) when
  `v <= sink_pct * (text_x_mean - Lx - sink_from + 1) / (W - 1 - Lx - sink_from + 1)`, so the
  chance rises toward the east edge (default `sink_pct` 60).
  - **Drowning never changes the walk graph**: ISLAND and SEA are both not walkable, so segments,
    routes, thinness and the route field are identical before and after. It removes buildable
    cells (C1/C2 re-checked after) and adds flood sources (SEA next to CHANNEL) in the outer band
    only, which pulls the flood front a little east-to-west but never past `sink_from`.
  - The ring channels around a drowned island read as causeways over shoals: "the chain sinks".
- **Height (Q6)**: optionally, outer islands also draw lower in b2 (`h` 0.1 instead of 0.2).
  Not proposed for the first cut (one more picking plane in `TerraceBuilder.LEVELS`).

### 1.4 Generator steps (one attempt)

LT-141 §1.2 with these changes, in draw order:

1. Grid `W x H`, all ISLAND; spine column ROCK; `L` row drawn.
2. East sea band (per row, as today), then west coast water (per column, north then south).
3-6. Seeds, regions, mesh, island fit, thin: unchanged code on the whole grid (the spine already
   separates the sides). **Change**: step 5c keeps the largest CHANNEL component **per side**
   (today it keeps one, which would erase a side).
7. Terminals: `L` is already placed; land entries (west edge bands), then sea entries (east sea
   bands). Terminal retries (R4) per attempt as today.
8-10. Segment graph, required network, share draw: run **per side**, west first; each side has
   its own `F`, trunk (`L -> F_side`), corridors, loops, pockets; the funnel zone is per side.
   Optional segments of both sides take one share draw each in ascending id (one global order).
11. Sinking (§1.3), east only.
12. C7 zone, then the checks of §4.2 per side.

### 1.5 Determinism

The LT-141 §1.6 contract is unchanged: one `MapRng` per attempt (`map_seed * 1000 + attempt`),
`randi_range` / `pick` only, draws in the order of §1.4, candidates in ascending `grid.index` or
id, integer heaps. The new draws (coast depths, sink draws) are unconditional for their cells or
islands, so the sequence does not depend on `sink_pct`. A two-front map is a different preset
(`two_front()` in `MapGenParams`), so the existing presets' digests do not move; the new preset
gets its own pinned digests (computed by running the code).

## 2. Per-wave side rule and data shape

### 2.1 Map

- `data/map.json` (and `GenMap.to_map_dict()`) gain an optional `"two_front": true`. With it,
  `MapDef` sorts entries into fronts by §1.1's side rule and names routes `land_1..k`,
  `sea_1..k` (ascending `grid.index` per side). Without it (every v1 and fixture map) there is one
  implicit front and nothing changes.
- Until per-run generation is wired (LT-18 §9 "map seed per run"), the game can ship a fixed
  two-front map exported from one seed into `data/map.json`.

### 2.2 Waves

```json
{"side": "land", "groups": [{"type": "cultist", "count": 8, "interval": 2.2}],
 "rift": {"...": "land mechanic block, §3"}}
{"side": "sea",  "groups": [{"type": "hybrid", "count": 6, "interval": 2.0}],
 "flood": {"volume": 40, "deep_ones": 6, "at_s": 12}}
```

- `"side"`: optional, `"land"` or `"sea"`. Absent = all routes of the map (today's behaviour, so
  `tests/fixtures/golden_data/` and the v1 map replay byte-identical). On a two-front map a wave
  without `side` is a load error (one direction per wave is the owner's rule).
- **Groups without `"route"`**: round-robin over the side's routes by group index
  (`side_routes[j % k]`), deterministic, no RNG. A group `"route"` naming a route of the other
  side is a load error (`_check_routes`, reported at `waves[i].groups[j].route`).
- **`"flood"`** (LT-18 §6.6) is allowed only on `side: "sea"`; the land block (§3) only on
  `side: "land"`.
- **Enemy fronts**: `enemies.json` gains an optional `"fronts"` list (default both). Proposed:
  `deep_one` (and Dagon later) `["sea"]`; a `deep_one` group in a land wave is a load error.
  Flyers start at their side's entries (`SimRoute.straight` from the side's entry cell).
- **Telegraph**: at dawn `route_next` (LT-109) already plans only the next wave's groups, so the
  highlighted routes show one side. Added: a side marker in the HUD ("from the sea" / "from the
  land") and the camera pan of §4.5.

### 2.3 Which side each wave takes (Q3)

Proposed: fixed in data (balance reproducible, lab-tunable). Mechanical first cut from today's
waves: sea if the wave lists Deep Ones, else land.

| Wave | Content today | Side |
|---|---|---|
| 1 | 12 cultists | land |
| 2 | 12 cultists, 2 Deep Ones | sea |
| 3 | 3 Deep Ones, 6 hybrids | sea |
| 4 | 12 hybrids, 10 gaunts | land |
| 5 | 20 hybrids, 16 gaunts | land |
| 6 | 30 cultists, 5 Deep Ones, 14 hybrids | sea |
| 7 | shoggoth, 30 cultists, 16 hybrids, 8 gaunts | land |
| 8 | 28 hybrids, 22 gaunts, 5 Deep Ones | sea |
| 9 | shoggoth, 46 cultists, 18 hybrids, 6 Deep Ones, 10 gaunts | sea |
| 10 | 2 shoggoths, 46 cultists, 18 hybrids, 6 Deep Ones, 16 gaunts | sea |

That is 4 land / 6 sea with the last three at sea; moving wave 9's Deep Ones into the land block
(as rift creatures, §3) would make it land. The owner picks; the lab checks.

## 3. Land-side flood analogue (proposals; the owner picks)

What the flood does (LT-18 §6), as the template: a per-wave strength (`V`) that grows with the wave
and difficulty; a front that creeps toward `L` and stops at the floor (`floor_cells` 6); a day
telegraph that the player can change with barricades; spawns on cells with routes from there.

### 3.1 Option A: Rifts (Разрывы) — owner's idea

- **Lore.** The lighthouse's light is a ward; where it fails, the moor's old stones remember
  what stood beyond them. On land nights reality tears close to the lighthouse and things climb
  through. Light keeps reality whole.
- **Spread rule (the analogue of `V`).** The block
  `"rift": {"count": 3, "near": 12, "spread": 4, "spawns": [{"type": "...", "count": 6}],
  "at_s": 10, "open_s": 8}`. Rift sites are land-side CHANNEL cells (pockets included) with
  route-field cost in `[near', near' + spread]`, where `near' = max(floor_cells, near / difficulty
  mult)`, so harder waves tear closer to `L` and stop at the floor, as the flood does. Sites are
  drawn on a new `RIFT` stream (appended last in `SimRng`, LT-109 §2.7 rule), spaced `>= 3` steps
  apart, never on a barricade. Spawn counts are split over the sites by largest remainder (no RNG).
- **Counterplay (the analogue of barricades shaping water).** A candidate cell inside any
  tower's light radius at plan time (`LightRules.covers`, LT-70) is excluded; lit cells are
  used only when unlit candidates run out (lowest index first). Building or selling a lit tower by
  day moves the rift band, shown live.
- **Telegraph.** Day: the candidate band as a faint violet hatch (`rift_preview()`, like
  `flood_preview()`), updated as towers change. Freeze at wave start; the drawn sites pulse for
  `at_s`, open (`RIFT_OPEN` event), spawn during `open_s`, close (`RIFT_CLOSE`).
- **Towers.** No effect (recommended, as LT-18 §6.5 (a)). Option: each open rift is a horror
  source (sanity drain 0.2/s, the existing `horror_drain` path).
- **Routes.** Each creature takes the route from its cell via the field (LT-18 §3), like flood
  Deep Ones; barricades between a rift and `L` still stop it; creatures in a pocket walk out.
  Entry groups of the same wave still come from the land edge.
- **Benefit**: owner's own idea; distinct from the flood (point sources near `L`, not a front from
  the edge); no spreading sim (a band filter on the route field); uses light, which the player
  already manages. **Risk**: spawns near `L` skip the land chokepoints, so towers near the centre
  matter more (§4.4); light exclusion can be gamed by lighting the whole band (fallback keeps
  it bounded); a new creature type may be wanted (Q4).

### 3.2 Option B: Moor fog (Мгла с пустоши)

- **Lore.** A grey fog rolls off the moor; when it thins, the things that walked inside it
  are already on the roads.
- **Spread rule.** LT-18 §6.1 exactly, with the land edge as the source instead of the sea:
  volume `V` in cells, priority flood over land CHANNEL/ENTRY, barricades' `water_weight_cells`
  push it to detours, pockets soak it up, floor stops it. Spawn gradient §6.3 (falloff from the
  edge). Block `"fog": {"volume", "spawns", "at_s"}`.
- **Telegraph.** As the flood: day forecast outline, rise, peak spawns, recede.
- **Towers.** None (as the flood). Option: towers in or next to fog lose their light radius while
  it stands (a light-system modifier; LT-18 §6.5 (c) rejected the analogue for water).
- **Routes.** As flood Deep Ones.
- **Benefit**: one `flood_rules` with a source-set parameter serves both sides; symmetric and
  already understood. **Risk**: reads as a re-skin of the flood, not a second idea; nothing near
  `L` changes.

### 3.3 Option C: Ghoul burrows (Норы гулей)

- **Lore.** Ghouls dig under the moor (Pickman, the Dream-Quest); the ground cracks where they
  will come up.
- **Spread rule.** A burrow takes a land entry route and skips `depth` cells underground: its exit
  is the route cell at cost `entry_cost - depth`, clamped at the floor; `depth` grows per wave and
  with difficulty. Creatures spawn at the entry, travel underground (untargetable, not drawn,
  counted for wave end) at their speed, and surface at the exit.
- **Telegraph.** Day: cracked ground on the exit cell. A barricade on the exit cell collapses
  the burrow: they surface at the nearest earlier route cell instead.
- **Towers.** None. **Routes.** Barricades between the entry and the exit are bypassed.
- **Benefit**: a genuinely different threat (bypass, not spawn); strong lore. **Risk**: a new
  enemy state (underground) in movement, targeting, the view and the bot; it bypasses the
  chokepoints the player built, which tends to feel unfair; most code of the three.

### 3.4 Recommendation

**Option A (rifts)**, no tower effect, light exclusion as the counter-lever, spawning an
existing land type in the first cut (Q4 decides whether a new creature follows). It is the
owner's idea, the cheapest in code (a band filter plus one RNG stream), and it gives the land side a
different shape of threat from the sea side. B is the fallback if the owner wants symmetry with the
least new concept; C is not proposed for the first cut.

## 4. Impact

### 4.1 Routes

- One reverse Dijkstra from `L` (LT-18 §3) still serves both sides; the spine makes the two
  halves of the field independent. `planned_routes()` / `route_next` hold only the next wave's
  side routes, so the telegraph and the frozen plan need no change beyond the side filter (§2.2).
- `RouteProvider.ids()`: `land_*` then `sea_*`; `ids()[0]` is the default only on maps without
  `two_front`.

### 4.2 Chokepoint metric (`sim/mapgen/chokepoint_metric.gd`)

- C1, C2, C5, C6 are per route already; C3 and C4 become **per side** (each side has its own
  shared trunk and its own length bounds).
- New **C8 side balance**: the longest route of one side over the shortest of the other
  `<= c4_ratio_pct` (default 200), so neither front is a sprint.
- Reported, not constrained: the **centre overlap** = buildable cells within `R` of both trunks.
- The report (`tools/mapgen/mapgen_report.gd`) prints every per-route field with a side tag and
  per-side medians; the viewer (`tools/proto/map_viewer.gd`) colours the sides' networks and drowned
  islands.

### 4.3 Bot (`tools/bot/`)

`bot_placement.gd` already scores cells against `planned_route_cells()` (LT-109 §2.8), so it
builds for the next wave's side with no change. That is also its weakness: it never builds for
the other side in advance. Proposed: no new strategy in the first cut; the lab shows whether a
"both sides" scorer is needed.

### 4.4 Balance lab (`tools/balance/`)

- The lab plays `data/map.json`; it gets a two-front map by a variant that replaces the map file
  (or a `--map-seed` option once maps are generated per run). Lab maps come from fixed seeds.
- **Centre dominance** is the main risk: towers next to `L` see both trunks and the rifts, so the
  best play may be "build only at the centre". Non-saturating metrics added to the report:
  share of kills by towers within `R` of `L`, wave reached, lighthouse HP left (local rule).
- First sweeps (double/halve): `near` (12 -> 24 / 6), rift `count` (3 -> 6 / 1 or 2), `sink_pct`
  (60 -> 100 / 30), and the side table of §2.3 against an all-sea control.
- Per-side idle towers halve the effective defence per wave, so economy (`economy.json`) is
  likely re-tuned after; LT-169 (full refund by day) interacts and is measured with it.

### 4.5 b2 view (`scenes/board/`)

- At fit zoom a 57-wide map would give far-row cells of roughly half today's 16-21 px tap height
  (LT-128 §6), under the tap bar. Proposed (Q5): **zoom 1 fits the active side plus `L`** (about 31
  columns, near today's 32) and the camera eases to the next wave's side at dawn; pan covers the
  whole map; a zoom-out step below 1 shows the whole map as an overview (picking works at any zoom,
  so building there is allowed).
- Terraces (LT-162): mainland ISLAND at `H` 0.2, east islands at `H`, ROCK spine 0.3. Drowned
  islands are SEA, so the chain visibly thins eastward with no new level. Q6 covers an extra lower
  level.
- Looks per side: CHANNEL as road/mud on land, as wet sand/shoal at sea; ISLAND as moor/fields vs
  rock; `CellLook` picks by the §1.1 side rule (presentation only).

### 4.6 Tests and golden replays

- **Golden: no regen.** Golden data and the v1 map have no `two_front` and no `side`, so every
  path is today's; a test pins that a wave without `side` on a v1 map plans exactly today's routes.
- New pins: generator digests of the `two_front` preset (computed, never typed); spine and the
  "networks meet only at L" property; per-side C3/C4/C8; sinking leaves the route field identical
  (field digest before vs after); waves `side` parsing and its load errors (missing side on a
  two-front map, a route or flood of the wrong side, a sea-only enemy on land); round-robin group
  routes; rift band, light exclusion, floor clamp and largest-remainder counts; RIFT stream
  appended last (existing streams' draws unchanged).
- Controls (6-8 per task, CLAUDE.md): e.g. drop the per-side 5c keep (one side vanishes), drop the
  spine (a land route crosses to the sea side), drop light exclusion (a rift opens on a lit cell),
  drop the floor clamp (a rift below `floor_cells`).

## 5. Owner questions

- **Q1 Map size.** (a) 57x18, two p1_large halves (recommended: per-side thresholds stay
  measured; risk: needs the side-fit camera, Q5). (b) 45x18 (fits better; routes near `Lmin`).
- **Q2 Land mechanic.** (a) Rifts near the lighthouse, light keeps them away (recommended).
  (b) Moor fog, the flood from the land edge. (c) Ghoul burrows that skip part of the route.
- **Q3 Side per wave.** (a) Fixed in `waves.json`, table §2.3 as the start (recommended:
  reproducible). (b) Drawn per run from a seeded stream (variety; harder to balance).
  (c) Strict alternation.
- **Q4 Roster per side.** Deep Ones sea only, cultists and hybrids both, night-gaunts both (from
  their side), shoggoth land (proposed). Rift creatures: reuse an existing type first
  (recommended) or a new land creature now.
- **Q5 Camera.** (a) Fit the active side plus `L`, ease to the next side at dawn, overview zoom-out
  (recommended). (b) Fit the whole map (tap targets too small at 57 wide).
- **Q6 Sinking look.** (a) Drowned islands only (recommended: no view change). (b) Also a lower
  terrace level for outer islands.
- **Q7 Order of work.** LT-18's game integration (MapDef v2 kinds, field routes, flood, barricades)
  has no tasks yet and this task depends on it. (a) Create and ship the integration first, then
  this (recommended: one change at a time). (b) Build the two-front layout into the integration.
- **Q8 Rifts and light (if Q2 a).** (a) Lit cells excluded (recommended). (b) No light rule.
  (c) Light halves a rift's spawns.

## 6. Proposed implementation tasks (one kind of work each)

Prerequisite (Q7): LT-18 integration tasks (MapDef v2, `FieldRouteProvider`, flood rules), not in
the tracker yet.

| # | Kind | Task | Files (rough) |
|---|---|---|---|
| 1 | code | Two-front generator preset: spine, coast water, per-side 5c and steps 7-10, sinking | `sim/mapgen/map_generator.gd`, `map_gen_params.gd`, `gen_map.gd` (side helper, `two_front` in the dict) |
| 2 | code | Metric per side (C3, C4, C8, centre overlap) | `sim/mapgen/chokepoint_metric.gd` |
| 3 | tests | Generator and metric pins and controls (§4.6) | `tests/map_generator_test.gd`, new `tests/two_front_layout_test.gd` |
| 4 | code | Mapgen report and viewer per side | `tools/mapgen/mapgen_report.gd`, `tools/proto/map_viewer.gd`, `scripts/mapgen-report.sh` |
| 5 | measure | Reject rate, p95 time, per-side metric medians over 200 seeds; viewer screenshots for the owner | `docs/design/LT-168/` |
| 6 | code | Map fronts and wave `side`: parse, round-robin routes, cross-checks, enemy `fronts`, flyers per side | `sim/defs/map_def.gd`, `waves_config.gd`, `enemy_def.gd`, `sim/config.gd`, `sim/core/systems/route_system.gd`, `spawn_system.gd` |
| 7 | tests | Side parsing, load errors, round-robin, golden byte-identical | `tests/waves_config_test.gd`, `tests/route_*`, new `tests/two_front_waves_test.gd` |
| 8 | code | Land mechanic (rifts if Q2 a): rules, RIFT stream, preview query, events, snapshot | new `sim/rules/rift_rules.gd`, `sim/core/wave_director.gd`, `spawn_system.gd`, `sim/kernel/sim_rng.gd`, `sim/core/simulation.gd`, `sim/view/*` |
| 9 | tests | Rift band, light exclusion, floor clamp, counts, stream order | new `tests/rift_rules_test.gd`, `tests/rift_spawn_test.gd` |
| 10 | code | View: side fit and dawn ease, overview zoom, side HUD marker, per-side looks, rift and side telegraph layers | `scenes/board/board_camera.gd`, `board_projection.gd`, `board.gd`, `cell_look.gd`, `fx_layer.gd`, `scenes/ui/*` |
| 11 | tests | View pins (fit rect per side, ease target, looks by side) | `tests/board_b2_game_test.gd`, new `tests/board_two_front_test.gd` |
| 12 | code | Lab: two-front map variant, centre-kill share and wave-reached metrics | `tools/balance/balance.py`, `tools/bot_runs.gd`, `tools/balance/variants/` |
| 13 | measure | Lab sweeps of §4.4 (double/halve), the side table vs an all-sea control | `docs/design/LT-168/` |
| 14 | data | Waves `side` column and land blocks with the owner's numbers | `data/waves.json`, `data/enemies.json`, `data/map.json` |

Order: 1-5 (the map, measurable alone in the viewer), then 6-7, 8-9, 10-11, 12-14. Tasks 1-5
need no game integration; 6 onward need the prerequisite.
