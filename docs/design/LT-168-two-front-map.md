# LT-168: Two-front map (lighthouse in the centre, land west, sinking islands east)

Design note (LT-168/S1), docs only. Branch `docs/LT-168-two-front-map` from `release-0.18.0`
(4a5d5a0). Status: owner answered all questions 2026-11-30 (§5); code goes in a later release,
after LT-18's game integration (§6, Q7).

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

- **Size (Q1, decided).** `57 x 18` hex: two `p1_large` halves (32 columns each, minus the L zone
  and the sea band they no longer need on the inner side) around a centre column `Lx = 28`. Each
  side then has about today's route lengths, so LT-141's measured thresholds (C4 20-52 hex) and
  reject rates stay meaningful per side.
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
- **Land entries**: `k_land` in `[entries_min, entries_max]`, each a mesh cell on text column 0
  (the land edge), not next to the coast water. The bands split the candidate rows (the `n`
  column-0 rows whose cell can hold an entry: a mesh cell, or an inlet passing the R1 check),
  not all mainland rows: band `b` covers candidate rows `[b*n/k, (b+1)*n/k)` (LT-185 C), so two
  entries can sit closer than a mainland row band, never next to each other. With `n < k_land`
  the bands fall back to row bands of the mainland. Same S2 rule as today when a band has no
  candidate.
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
- **Height (Q6, decided)**: drowned islands only; no lower terrace level for outer islands.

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
- **Enemy fronts**: `enemies.json` gains an optional `"fronts"` list (default both). Decided (Q4):
  `deep_one` (and Dagon later) `["sea"]`, `shoggoth` `["land"]`, cultists, hybrids and
  night-gaunts both; a group whose type lacks the wave's side is a load error.
  Flyers start at their side's entries (`SimRoute.straight` from the side's entry cell).
- **Telegraph**: at dawn `route_next` (LT-109) already plans only the next wave's groups, so the
  highlighted routes show one side. Added: a side marker in the HUD ("from the sea" / "from the
  land") and the camera pan of §4.5.

### 2.3 Which side each wave takes (Q3, decided: fixed in data)

Fixed in `waves.json` (balance reproducible, lab-tunable). Mechanical first cut from today's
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
| 9 | shoggoth, 46 cultists, 18 hybrids, 6 Deep Ones, 10 gaunts | sea (conflict) |
| 10 | 2 shoggoths, 46 cultists, 18 hybrids, 6 Deep Ones, 16 gaunts | sea (conflict) |

**Conflict with Q4**: waves 9 and 10 list both shoggoths (land only) and Deep Ones (sea only), so
neither side loads as written. Task T14 (data) has to split them; the simplest cut is wave 9 land
(its Deep Ones become rift spawns of an existing land type) and wave 10 sea (its shoggoths become
hybrids of equal HP budget), for the owner to confirm with the lab numbers.

Before that fix the table is 4 land / 6 sea with the last three at sea; moving wave 9's Deep Ones into the land block
(as rift creatures, §3) would make it land. The owner sets the shipped table (task T14); the lab
checks.

## 3. Land-side mechanic: rifts (Разрывы, owner Q2)

The flood (LT-18 §6) is the template: a per-wave strength that grows with the wave and difficulty,
a front that creeps toward `L` and stops at the floor (`floor_cells` 6), a day telegraph the player
can answer, spawns on cells that then walk the route field.

### 3.1 Rule

- **Lore.** The lighthouse's light is a ward; where it fails, the moor's old stones remember
  what stood beyond them. On land nights reality tears close to the lighthouse and things climb
  through. Light does not close a tear, but it thins what comes through it.
- **Data** (land waves only):
  `"rift": {"count": 3, "near": 12, "spread": 4, "spawns": [{"type": "hybrid", "count": 6}],
  "at_s": 10, "open_s": 8}`. `spawns` uses existing land types (Q4).
- **Band.** Candidate cells: land-side CHANNEL cells (pockets included, ENTRY and `L` excluded)
  with route-field cost in `[near', near' + spread]`, `near' = max(floor_cells,
  floor(near / difficulty_mult))`, so harder waves tear closer to `L` and stop at the floor.
- **Sites, drawn at dawn.** At `_begin_build` of the day before a land wave (the moment
  `route_next` is planned, LT-109 §2.6), on the dawn field (no barricades placed yet that day),
  `count` sites are drawn on a new `RIFT` stream (appended last in `SimRng`): repeatedly
  `pick` from the band's spaced set, built the way C9 builds its own (§4.2): the band's candidates
  taken greedily in ascending `grid.index`, each dropping the candidates fewer than `rift_gap`
  (default 2) steps from it (LT-201). On the hardest band (`near' = floor_cells`) this is exactly
  C9's set, so C9 >= `rift_count_max` guarantees the sites. Fewer candidates than `count` gives
  fewer sites (logged, no crash). The sites are then
  fixed for that day and night: later barricades do not move them, and a barricade may not be
  placed on a site cell (placement check, like the floor ban).
- **Light never touches the draw.** Sites are drawn before and independently of any light test,
  so the `RIFT` stream makes exactly the same draws whatever the player builds; light changes only
  counts. The golden-style determinism pins rest on this.
- **Base counts.** Each `spawns` entry's `count` is split over the sites by largest remainder
  (ties to the lower site index), no RNG: `n[i][t]` per site `i` and type `t`.
- **Halving (owner Q8: "Свет режет спавн вдвое").** A site is *lit* when any tower's light covers
  it (`LightRules.covers(grid, site, tower_light_radius, tower_pos)`, LT-70; the rotating
  lighthouse beam does not count, it would make the result depend on the beam angle at one tick).
  The lit test runs once, **at wave start** (`freeze`), on the towers standing then; towers built
  during the night do not change it (as the flood set is frozen at rise). A lit site spawns
  `ceil(n[i][t] / 2)` = `(n + 1) / 2` in integers of each type; an unlit one spawns `n[i][t]`.
  - **Per rift, per type**: halving is applied to each site's own share, so lighting one of three
    sites removes about a sixth of the wave's rift spawns, not half. The removed creatures are
    not moved to other sites.
  - **Round up** so a lit rift always yields at least one creature of each type it had: a lit
    1-creature rift is weakened, never closed (closing would be the exclusion the owner rejected).
- **Timeline.** `at_s` after wave start the sites open (`RIFT_OPEN`, with the lit flag); each spawns
  its count evenly over `open_s` (first at open, interval `open_s / count`); then `RIFT_CLOSE`.
  Each creature takes the route field route from its site (LT-18 §3), like flood Deep Ones;
  barricades between a site and `L` still stop it; creatures in a pocket walk out. The wave's entry
  groups still come from the land edge.
- **Towers.** No effect on towers.

### 3.2 Telegraph

- **Day**: each drawn site is a dark violet crack with a count badge (`6`). When a tower's light
  covers it, the crack is drawn half-closed with the light's tint and the badge shows the halved
  count (`3`); this updates live as towers are built, sold or upgraded (light radius), through a
  `rift_preview()` query returning `{cell, counts, lit}` per site. The day preview uses the same
  lit test as the freeze, so the number shown at the end of the day is the number spawned.
- **Night**: at wave start the badges freeze; at `at_s` the cracks open (lit ones smaller, with a
  light rim), and close after `open_s`.

## 4. Impact

### 4.1 Routes

- One reverse Dijkstra from `L` (LT-18 §3) still serves both sides; the spine makes the two
  halves of the field independent. `planned_routes()` / `route_next` hold only the next wave's
  side routes, so the telegraph and the frozen plan need no change beyond the side filter (§2.2).
- `RouteProvider.ids()`: `land_*` then `sea_*`; `ids()[0]` is the default only on maps without
  `two_front`.
- Rift sites use the dawn field for the band; their creatures use the frozen wave field for
  routes (a barricade built by day can lengthen their walk, never move the site).

### 4.2 Chokepoint metric (`sim/mapgen/chokepoint_metric.gd`)

- C1, C2, C5, C6 are per route already; C3 and C4 become **per side** (each side has its own
  shared trunk and its own length bounds).
- New **C8 side balance**: the longest route of one side over the shortest of the other
  `<= c4_ratio_pct` (default 200), so neither front is a sprint.
- New **C9 rift room**: the land side has at least `rift_count_max` cells (default 3) in the
  band `[floor_cells, floor_cells + spread]` spaced at least `rift_gap` (default 2) steps apart, built greedily in ascending
  `grid.index` (LT-201), so the hardest band still holds every site; the §3.1 draw picks from this set.
- Reported, not constrained: the **centre overlap** = buildable cells within `R` of both trunks.
- The report (`tools/mapgen/mapgen_report.gd`) prints every per-route field with a side tag and
  per-side medians; the viewer (`tools/proto/map_viewer.gd`) colours the sides' networks and
  drowned islands.

### 4.3 Bot (`tools/bot/`)

`bot_placement.gd` scored cells against `planned_route_cells()` (LT-109 §2.8), so it built for
the next wave's side with no change. LT-204 replaces that on two-front maps with a look-ahead
over the side table: a day build scores against the next `front_lookahead` waves (default 3,
weights 4/2/1, `Simulation.upcoming_routes`), so a side that comes soon again pulls towers
toward the centre (`docs/design/LT-204-bot-two-fronts.md`). It does not know about rifts: a tower next to a site scores
only for the route cells it sees. Proposed: none in the first cut; the lab reports the share of
lit sites per run, and if it stays near 0 a scorer term "covers a rift site" (worth `n/2`
creatures) is added.

### 4.4 Balance lab (`tools/balance/`)

- The lab plays `data/map.json`; it gets a two-front map by a variant that replaces the map file.
  Lab maps come from fixed seeds.
- **Centre dominance** is the main risk: towers next to `L` see both trunks, and rifts tear close
  to `L` too. Non-saturating metrics added to the report: share of kills by towers within `R` of
  `L`, **share of lit rift sites**, rift creatures spawned vs base, wave reached, lighthouse HP
  left.
- First sweeps (double/halve): `near` (12 -> 24 / 6), rift `count` (3 -> 6 / 1 or 2), `sink_pct`
  (60 -> 100 / 30), and the side table of §2.3 against an all-sea control. The halving factor is
  the owner's rule, not a lab knob.
- Per-side idle towers halve the effective defence per wave, so `economy.json` is likely re-tuned
  after; LT-169 (full refund by day) interacts and is measured with it.

### 4.5 b2 view (`scenes/board/`)

- Camera (Q5, decided: the active side): **zoom 1 fits the active side plus `L`** (about 31
  columns, near today's 32, so LT-128 §6's far-row tap height holds); at dawn the camera eases to
  the next wave's side; pan covers the whole map; a zoom-out step below 1 shows the whole map as an
  overview (picking works at any zoom, so building there is allowed).
- Terraces (LT-162): mainland ISLAND at `H` 0.2, east islands at `H`, ROCK spine 0.3. Drowned
  islands are SEA (Q6, decided), so the chain thins eastward with no new level.
- Looks per side: CHANNEL as road/mud on land, as wet sand/shoal at sea; ISLAND as moor/fields vs
  rock; `CellLook` picks by the §1.1 side rule (presentation only).
- Rift layer: ground-level cracks and badges (§3.2) in the board SubViewport, the creatures as
  ordinary upright figures.

### 4.6 Tests and golden replays

- **Golden: no regen.** Golden data and the v1 map have no `two_front` and no `side`, so every
  path is today's; a test pins that a wave without `side` on a v1 map plans exactly today's routes.
- New pins: generator digests of the `two_front` preset (computed, never typed); spine and the
  "networks meet only at L" property; per-side C3/C4/C8/C9; sinking leaves the route field
  identical; waves `side` parsing and its load errors (missing side on a two-front map, a route
  or flood of the wrong side, a type without the wave's front); round-robin group routes; rift
  band and floor clamp; largest-remainder split; halving rounds up per site and type (1 -> 1,
  5 -> 3, 6 -> 3); the `RIFT` draws are identical with and without a lit site; a tower built at
  night does not change the frozen counts; `rift_preview()` counts equal spawned counts.
- Controls (6-8 per task): drop the per-side 5c keep (one side vanishes); drop the spine (a land
  route crosses to the sea side); round down instead of up (a lit 1-rift spawns 0); test light at
  open instead of at freeze (a night tower halves); let light reorder the draw (the stream test
  fails); drop the floor clamp (a site below `floor_cells`).

## 5. Owner decisions (2026-11-30)

- Q1 map size: "57x18 (Recommended)".
- Q2 land mechanic: "Разрывы (Recommended)" (rifts near the lighthouse; fog and ghoul burrows
  dropped).
- Q3 side per wave: "Фикс. в waves.json (Recommended)".
- Q4 roster: "Ростер + старый тип (Recommended)" (Deep Ones sea only, shoggoth land only,
  cultists, hybrids and night-gaunts both; rifts spawn an existing type). Finding: waves 9-10
  conflict, §2.3.
- Q5 camera: "Активная сторона (Recommended)".
- Q6 sinking look: "Только утонувшие (Recommended)".
- Q7 order: "Сначала LT-18 (Recommended)": LT-18's game integration ships first (§6.1).
- Q8 rifts and light: "Свет режет спавн вдвое" (not the recommended exclusion): a lit cell does
  not exclude a rift, it halves that rift's spawns (§3.1).

## 6. Implementation tasks (one kind of work each)

### 6.1 LT-18 game integration (first, Q7)

The fixed map in `data/map.json` stays the game's map until per-run generation (LT-18 §9) is
asked for; a generated map is exported into it.

| # | Kind | Task | Depends on | Files (rough) |
|---|---|---|---|---|
| I1 | code | MapDef v2: kinds `~#.^SL`, entries and a route id per entry, connectivity check; v1 maps parse to today's state | - | `sim/defs/map_def.gd`, `sim/config.gd` |
| I2 | tests | MapDef v2 parsing, errors, v1 byte-identical | I1 | `tests/map_def_test.gd` |
| I3 | code | Field routes in the game: `FieldRouteProvider` over `RouteField`, per-entry routes, plan at dawn / freeze at wave start, `planned_routes()`, `ROUTE_PLANNED` | I1 | `sim/grid/`, `sim/mapgen/route_field.gd`, `sim/core/systems/route_system.gd`, `spawn_system.gd`, `simulation.gd` |
| I4 | tests | Field ties, a one-path map gives today's cells, golden unchanged | I3 | `tests/route_*` |
| I5 | code | Board for map v2: ROCK at `ROCK_H`, channel/island looks, route highlight layer | I1, I3 | `scenes/board/terrace_builder.gd`, `board.gd`, `cell_look.gd` |
| I6 | tests | View pins for I5 | I5 | `tests/board_*` |
| I7 | code | Barricades in the sim: `data/barricades.json`, build/repair/remove + `can_*`, breach weight into `extra_cost`, stop and breach in `move()`, cap, floor ban | I3 | `sim/defs/`, `sim/core/sim_state.gd`, `spawn_system.gd`, `simulation.gd`, `data/barricades.json` |
| I8 | code | Barricades in the view: sprite with HP, picker entry | I5, I7 | `scenes/board/`, `scenes/ui/` |
| I9 | tests | Barricades: weights switch routes, breach, cap, floor ban, view | I7, I8 | `tests/barricade_*` |
| I10 | code | Flood in the sim: priority flood with volume, floor, gradient, wave `"flood"` block, `FLOOD` stream, `flood_preview()`, `FLOOD_*` events | I3, I7 | new `sim/rules/flood_rules.gd`, `wave_director.gd`, `waves_config.gd`, `sim_rng.gd` |
| I11 | code | Flood in the view: forecast outline, rise/peak/fall layer | I5, I10 | `scenes/board/fx_layer.gd`, new flood layer |
| I12 | tests | Flood: volume, pockets, floor, gradient counts, stream order, view | I10, I11 | new `tests/flood_*` |
| I13 | code | Bot and lab for map v2: exposure scoring, barricade policy, map variant | I3, I7 | `tools/bot/`, `tools/bot_runs.gd`, `tools/balance/` |
| I14 | measure | Lab on an exported generated map, wave 2 flood check (LT-18 Q12) | I10, I13 | `docs/design/LT-18/` |
| I15 | data | Export the shipped map, flood blocks with the owner's numbers | I14 | `data/map.json`, `data/waves.json` |

### 6.2 Two-front map (after 6.1)

| # | Kind | Task | Depends on | Files (rough) |
|---|---|---|---|---|
| T1 | code | Two-front generator preset: spine, coast water, per-side 5c and steps 7-10, sinking | - (generator is standalone) | `sim/mapgen/map_generator.gd`, `map_gen_params.gd`, `gen_map.gd` |
| T2 | code | Metric per side (C3, C4, C8, C9, centre overlap) | T1 | `sim/mapgen/chokepoint_metric.gd` |
| T3 | tests | Generator and metric pins and controls | T1, T2 | `tests/map_generator_test.gd`, new `tests/two_front_layout_test.gd` |
| T4 | code | Mapgen report and viewer per side | T2 | `tools/mapgen/mapgen_report.gd`, `tools/proto/map_viewer.gd` |
| T5 | measure | Reject rate, p95 time, per-side medians over 200 seeds; viewer screenshots | T4 | `docs/design/LT-168/` |
| T6 | code | Fronts and wave `side`: map flag, parse, round-robin routes, cross-checks, enemy `fronts`, flyers per side | I3, I10, T1 | `sim/defs/map_def.gd`, `waves_config.gd`, `enemy_def.gd`, `sim/config.gd`, `route_system.gd`, `spawn_system.gd` |
| T7 | tests | Side parsing, load errors, round-robin, golden byte-identical | T6 | new `tests/two_front_waves_test.gd` |
| T8 | code | Rifts in the sim: band, dawn draw on `RIFT`, split, halving at freeze, open/close, `rift_preview()`, events, snapshot | T6, I7 | new `sim/rules/rift_rules.gd`, `wave_director.gd`, `spawn_system.gd`, `sim_rng.gd`, `simulation.gd`, `sim/view/*` |
| T9 | tests | Rift rules and spawns (§4.6 list) | T8 | new `tests/rift_rules_test.gd`, `tests/rift_spawn_test.gd` |
| T10 | code | View: side fit, dawn ease, overview zoom, side HUD marker, per-side looks, rift layer | T6, T8, I5, I11 | `scenes/board/board_camera.gd`, `board_projection.gd`, `board.gd`, `cell_look.gd`, `scenes/ui/*` |
| T11 | tests | View pins (fit rect per side, ease target, looks by side, rift badges) | T10 | new `tests/board_two_front_test.gd` |
| T12 | code | Lab: two-front variant, centre-kill share, lit-rift share, wave reached | T8, I13 | `tools/balance/balance.py`, `tools/bot_runs.gd`, `tools/balance/variants/` |
| T13 | measure | Lab sweeps of §4.4, side table vs an all-sea control | T12, T5 | `docs/design/LT-168/` |
| T14 | data | Waves `side` and rift blocks (incl. the wave 9-10 split, §2.3), enemy fronts, shipped two-front map | T13 | `data/waves.json`, `data/enemies.json`, `data/map.json` |
