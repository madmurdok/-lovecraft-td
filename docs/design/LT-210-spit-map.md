# LT-210: The spit map (oval headland, heights, flood as a sea level, saved maps)

Design note (LT-210/S1), docs only. Branch `docs/LT-210-spit-map-design` from `release-0.25.0`
(cb1a178). Status: **ready for owner review**; questions in §12. No production code changes here.

Owner vision (2026-12-07, after seeing the shipped `two_front_s1` map): the lighthouse stands on
a rocky spit reaching into the sea. West: paths between rocks lead to the town of Innsmouth (the
west map edge). East: the spit gradually descends into the sea, so the land outline is oval, not
rectangular. The flood simply raises the sea level so the water fills the passages between the
rocks. Leave room around the lighthouse for rooms built partly outside it.

Owner decision added during this slice (2026-12-07), verbatim: "Мы будем делать готовые карты и
тюнинговать и сохранять их, для игры используем только готовые карты." The game, the bot and the
lab play only saved, hand-approved maps; the generator becomes an authoring tool (§2). Islands
will later be painted in brushwork (§9); this note prepares the hooks only.

Builds on LT-168 (two-front layout, spine, sinking, Q6), LT-179 (flood rule), LT-190/LT-198 (sides,
shipped two-front data, starting gold 1000), LT-162/LT-163 (terraces, picking by level planes),
LT-128 (b2 view), LT-153 (brushwork). Parallel notes: LT-211 (rooms), LT-217 (lighthouse 3D).

**State of the code this note starts from (read, release-0.25.0).**

- The game plays `data/map.json` = `two_front_s1` (57x18 hex, odd-r rows, L at text (28, 6),
  844 land cells, 456 buildable, 187 path). Kinds: `.` BUILDABLE, `#`/`S` PATH, `~` WATER,
  `^` ROCK, `L`. The map is already a saved file; the generator (`sim/mapgen/`) is used only by
  `tools/mapgen/export_map.gd`, `mapgen_report.gd` and the map viewer.
- Generator, two-front (`map_generator.gd:attempt`): `_spine` (ROCK column `Lx = 28`, L row drawn
  in `[4, 13]`), east sea band, `_coast` (west coast water 1-3 deep), mesh, `_jetties`, fit, keep
  per side, thin, `_terminals_two`, `_required`, `_close`, `_sink` (random drowning of east
  islands), `_c7` (ISLAND within `c7_l_cover = 1` of L -> ROCK).
- Flood (`sim/rules/flood_rules.gd`): `volume` cells of capacity spread from WATER cells east of
  the spine along passable PATH cells (not L, reached from L, outside the floor of 6 route cells)
  in water-cost order; a barricade adds water cost and is passed, not taken; pockets hold 2. Its
  only game effect is where the wave's `deep_ones` appear (LT-179 §5). Shipped floods: wave 3
  (`volume` 20, 5 Deep Ones), wave 5 (`volume` 20, 12).
- b2 view: `TerraceBuilder.height_of(kind)`: BUILDABLE 0.2, ROCK 0.3, PATH/WATER/L 0.
  `BoardView.cell_h/surface_h/top_h/flight_h` and `cell_at_screen` (planes `LEVELS = [0.3, 0.2,
  0]`) are the only readers of heights. `FloodLayer` draws the forecast outline by day and the
  water in take order by night, flat on the ground texture.

## 1. Layout: the oval spit

### 1.1 Shape

The sketch below is computed from the §1.1-§3.1 formulas (no jitter) (L fixed at (28, 8);
digits = ground level, §3; `^` spine; `G` gates; `r`/`o` reserved footprint cells; `#` the
two approach cells). The channel/island mesh is not drawn: it is generated inside this outline.

```
   000000000011111111112222222222333333333344444444445555555
   012345678901234567890123456789012345678901234567890123456
 0 ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
 1  ~~~~~44444444444444444444444^44~~~~~~~~~~~~~~~~~~~~~~~~~~
 2 4444444444444444444444444444^44443333322~~~~~~~~~~~~~~~~~
 3  4444444444444444444444444444^4444333332222211~~~~~~~~~~~~
 4 4444444444444444444444444444^44443333322222111110~~~~~~~~
 5  4444444444444444444444444444^4444333332222211111000~~~~~~
 6 444444444444444444444444444oo4444333332222211111000000~~~
 7  44444444444444444444444444orr4444333332222211111000000~~
 8 44444444444444444444444444#GLG#443333322222111110000000~~
 9  44444444444444444444444444orr44443333322222111110000000~~
10 444444444444444444444444444oo44443333322222111110000000~~
11  4444444444444444444444444444^444433333222221111100000~~~~
12 4444444444444444444444444444^44443333322222111110000~~~~~
13  4444444444444444444444444444^44443333322222111110~~~~~~~~
14 4444444444444444444444444444^4444333332222211~~~~~~~~~~~~
15  4444444444444444444444444444^44443333322~~~~~~~~~~~~~~~~~
16 ~~~~~~4444444444444444444444^44~~~~~~~~~~~~~~~~~~~~~~~~~~
17  ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
```

- **Size**: stays 57 x 18 (LT-168 Q1); the oval holds 748 land cells against 844 today (-11%)
  before drowning (§1.4). See Q5 for a larger board.
- **Outline**: an ellipse centred west of L, cut by the west edge. Centre `(cx, cy) = (18, 8.5)`,
  semi-axes `a = 37` columns, `b = 8` rows, in text coordinates with odd rows shifted by 0.5
  (hex centres). A cell is land when `((x + odd/2 - cx) / a)^2 + ((y - cy) / b)^2 <= 1` after
  the §1.2 jitter. The west edge (column 0) is land on rows 2-15 (14 rows: Innsmouth); north and
  south coasts are sea everywhere; the tip ends near column 55.
- **Lighthouse**: fixed at text **(28, 8)** (centre column, the even row nearest the middle), no
  longer drawn. A fixed L makes the footprint cells (§5) the same on every map.
- **Spine** (LT-168 §1.1): column 28 stays non-walkable, so the land and sea networks still meet
  only at L. Change: the four spine cells next to L (rows 6, 7, 9, 10) are BUILDABLE footprint
  cells instead of ROCK (§5); BUILDABLE is not walkable, so the separation holds.

### 1.2 Generator steps (preset `spit()` in `MapGenParams`)

LT-168 §1.4 with these changes, in draw order:

1. Grid all ISLAND; spine ROCK; L at the fixed cell; footprint (§5) written (gates PATH, reserved
   cells BUILDABLE). No L-row draw.
2. **Oval** replaces the east sea band and `_coast`: per text row `y` one east-end jitter
   `randi_range(-oval_jitter, oval_jitter)` (default 1, added to `a` for that row), then per text
   column `x >= 1` one north and one south jitter (added to `b`); cells outside become SEA.
   All draws unconditional (one per row, two per column), so the RNG sequence does not depend
   on the shape keys.
3-6. Seeds, regions, mesh, jetties, fit, keep per side, thin, prune: unchanged code on the land.
   `_jetties` starts from the two gates instead of L (the jetty must leave L through a gate).
7. Terminals: land entries as today (column 0, not next to SEA). Sea entries: a mesh cell next
   to SEA with `x >= Lx + sea_entry_from` (default 14: the descending tip, so no sea entry sits
   on the north/south coast beside the lighthouse), banded over rows as today.
8-10. Segment graph, required network, close: unchanged, per side.
11. **Heights** (§3) replace `_sink`: ground levels are computed; every ISLAND component whose
   cells are all at level 0 becomes SEA (the tip frays into drowned rocks, the old "sinking chain"
   without a random draw).
12. `_c7` with `c7_l_cover = 0` on this preset (the footprint, not ROCK, surrounds L), then the
   checks of §6.

The output is a **candidate**, not a game map (§2): the owner tunes and approves it.

### 1.3 West: paths between rocks to Innsmouth

- No rule change: the west mesh already reads as "paths between rocks". Look change only
  (`CellLook`/palette, presentation): west ISLAND = granite outcrops (towers stand on the rocks),
  CHANNEL = stony lanes, scattered ROCK = boulders.
- **Innsmouth edge**: a non-playable backdrop strip drawn west of column 0 in the b2 view
  (roofs, chimneys, a church spire; one sprite strip), the land entries read as streets leaving
  the town. Presentation only, no sim cell. Separate art task (T-ART in §13), not needed for play.

### 1.4 East: the slope into the sea

- The crest descends from level 4 at L to 0 at the tip (§3 ramp). Level-0 islands drown (step
  11); level-0 channels stay walkable as shoals (wet sand). The sea front (entries, floods) is on
  the tip and its flanks, as today in spirit.
- North/south flanks east of L are rocky: the ramp follows the x axis, so the sides meet the sea
  at their crest level (a short cliff). The flood never enters there unless a passage is below
  the sea level (§4).

## 2. Saved maps: the game plays only approved maps

### 2.1 Workflow

1. **Generate candidates**: `export_map.gd --preset spit --seed N --out maps/_candidates/`
   (existing tool, new preset) writes the map file, the island outlines SVG (§9) and the metric
   report (`mapgen_report.gd`).
2. **Tune**: the owner edits the map file (the `rows` / `heights` text is a readable grid) and
   previews it in the map viewer (`tools/proto/map_viewer.gd`, gains a `--map <file>` mode) or
   the game (`-- --mute --map <dir>`, §2.4). An interactive editor is a later task (Q6).
3. **Check**: `tools/mapgen/check_map.gd --map maps/<name>` (new, §2.5). Exit 0 = valid.
4. **Approve and save**: the folder moves to `maps/<name>/` with `meta.json` filled (who, when,
   provenance). Approved maps are never regenerated; the generator's later changes cannot move
   them.
5. **Promote** (pick the played map): `tools/mapgen/promote_map.gd --name <name>` runs the check,
   copies `maps/<name>/map.json` to `data/map.json` and `maps/<name>/map_art/` to
   `data/map_art/`, and writes `maps/current.txt`. A test pins `data/map.json` byte-equal to
   `maps/<current>/map.json`.

### 2.2 Where it lives

```
maps/                         # the library of approved maps (res://maps/, not data/: Config never scans it)
  current.txt                 # the name of the map in data/ (one line)
  _candidates/                # generator output, not committed (.gitignore)
  spit_01/
    map.json                  # §2.3, the only file the game needs
    meta.json                 # provenance: preset, seed, params, approved_by, approved_on, notes
    report.txt                # check_map output at approval (metric, flood per level, routes)
    map_art/
      islands.svg             # island outlines (§9), written by the generator / check_map
      island_<id>.png         # optional painted tops (§9), from brushwork
data/
  map.json                    # the played map (a copy of maps/<current>/map.json)
  map_art/                    # a copy of maps/<current>/map_art/ (may be absent)
```

`two_front_s1` and `small_s1` move into `maps/` as approved entries (their files unchanged), so
the lab and tests can still name them.

### 2.3 Map file format (version 3)

Version 2 keys stay, with the same meaning; version 3 adds authored data only. Derived data
(routes, the route field, pockets, sides) is never stored: it is recomputed on load, so a hand
edit cannot leave a stale copy.

| key | type | meaning |
|---|---|---|
| `version` | 3 | |
| `width`, `height`, `grid` | int, int, `"hex"` | as v2 |
| `two_front` | bool | as v2 |
| `rows` | `height` strings | terrain kinds as v2: `.` `#` `~` `^` `S` `L` |
| `heights` | `height` strings of digits `0-9` | ground level per cell (§3); `~` cells must be `0` |
| `footprint` | object | `{"gates": [[x, y], ...], "reserved": [[x, y], ...]}` text coords, §5 |
| `rift_cells` | array of `[x, y]`, optional | hand-placed rift candidates; absent = today's band rule (LT-192) |
| `islands` | absent | island ids are derived (§9.1), not stored |

- Loader (`MapDef.parse`): v1/v2 parse as today; v3 needs `heights` (same size as `rows`, digits,
  `~` at 0, `max - min <= 9`), and `footprint` (gates are PATH neighbours of L, reserved cells are
  BUILDABLE, within 2 of L). `rift_cells` must be land PATH cells on the land side.
- `MapDef.height_at(c) -> int` (0 on v1/v2), `MapDef.max_height()`, `MapDef.reserved_cells()`,
  `MapDef.gates()`. Routes still come from the field (LT-172); `rift_cells` replaces the band only
  when present.
- Waves keep living in `data/waves.json` (one file per game, not per map). A map whose waves need
  different numbers is a lab variant first; if the owner later ships several maps, a
  `maps/<name>/waves.json` override is the natural extension (not proposed now).

### 2.4 How the game picks the map

Unchanged mechanism: Config reads `<data_dir>/map.json`. The game's data dir is `data/`, so the
played map is whatever `promote_map` put there. Debug: `--map <dir>` on the game command line
(after `--`) loads `map.json` and `map_art/` from that folder instead (for previewing a
candidate; still `-- --mute` for agents). No in-game map choice (one shipped map).

### 2.5 Re-validating a tweak

`check_map.gd --map <dir>` (headless, no RNG) on any edited map:

1. `MapDef.parse` errors (format, footprint, connectivity, spine).
2. Chokepoint metric C1-C9 per side (`ChokepointMetric.evaluate` on `GenMap.from_rows` +
   heights) and the new C10-C12 (§6).
3. Flood table: cells flooded per sea level 1..max on the sea side, with barricades none, and the
   nearest flooded route cost from L.
4. Island outlines: rewrites `map_art/islands.svg`; for every `island_<id>.png` whose island
   outline changed (hash, §9.1), prints a warning: that painting no longer fits and the view
   falls back to the procedural look for it.
5. Prints the report; exit 1 on any 1-3 failure.

A tweak that passes the check goes to the lab before promotion only when it changes routes or
flood cells (the check prints "routes changed" / "flood changed" against the approved
`report.txt`): one `lt210_<name>` arm against the current shipped arm (§8). A purely cosmetic
change (heights of islands away from routes, art) needs no lab run.

### 2.6 Tests and lab after the switch

- **Game, sim, board, UI tests** keep reading `data/map.json` (now a saved map) or their own
  fixture maps, never the generator. No test generates a map to play on.
- **Generator tests** (`map_generator_test`, `two_front_layout_test`, `export_map_test`) stay:
  they pin the authoring tool (determinism, presets, checks). Their pinned digests do not gate the
  game any more.
- **Lab**: variants name saved maps only (`files` -> `maps/<name>/map.json`); `balance.py` gets
  one change: a `files` source may be a `maps/` path (today only `tools/balance/maps/`). The
  existing `tools/balance/maps/` files stay for the old variants' reproducibility.
- **New pins**: `data/map.json` equals `maps/<current.txt>/map.json`; every `maps/*/map.json`
  passes `check_map` (one test iterates the library).

## 3. Terrain heights (revisits LT-168 Q6, owner question Q1)

### 3.1 Rule

- Each cell has an integer **ground level** 0..`TOP` (default `TOP = 4`). It is the level of the
  passage floor; an ISLAND or ROCK cell stands its usual terrace above its ground (§3.3).
- **West of the spine, the spine, L and the footprint: `TOP`** (the Innsmouth headland is a
  plateau; its north/south coasts are cliffs).
- **East of the spine: a ramp along x.** `level(x) = TOP` for `x <= Lx + ramp_flat` (default 4),
  then one level lower every `ramp_step` columns (default 5): with the defaults, columns 29-32 are
  4, 33-37 are 3, 38-42 are 2, 43-47 are 1, 48+ are 0. A per-row draw `randi_range(-1, 1)`
  shifts that row's ramp by a column, so the contour lines are ragged, not stripes.
- **Slope guarantee**: two neighbour cells differ by at most 1 level (the ramp drops 1 per 5
  columns; the row shift is 1 column). Pinned by C11 (§6).
- In a saved map the levels are plain data (`heights`): the owner may hand-edit any cell; C11
  and the flood table re-check the edit.

### 3.2 What heights change in the game

- **Flood** (§4): the only sim rule that reads heights.
- **Nothing else in the sim**: walking speed, tower range, line of sight and targeting ignore
  height (a possible later idea, not proposed: "+range from high ground").
- **View**: every cell is raised by its ground level (§4.4).

### 3.3 Heights in the b2 view

- `STEP = 0.08` cells per level. A cell's surface = `level * STEP + terrace(kind)`, terrace =
  0.2 BUILDABLE, 0.3 ROCK, 0 PATH/L (today's `height_of`). Highest surface: `4 * 0.08 + 0.3 =
  0.62` cells (0.3 today).
- **Invariant**: water never rises over an island top. The highest flood a wave may ask is
  `TOP - 1` (passages at levels below it fill), drawn at `(TOP - 1) * STEP = 0.24`; the lowest
  island that survives drowning stands at `1 * 0.08 + 0.2 = 0.28 > 0.24`. Pinned by a test
  (`(TOP - 2) * STEP < H`).
- `TerraceBuilder.height_of(kind)` becomes `height_at(map, cell)`; walls form wherever a cell is
  higher than its neighbour (passage steps get 0.08 walls too). `LEVELS` becomes the sorted set of
  distinct surfaces of the map (at most `(TOP + 1) x 3` planes, 15) for `cell_at_screen`.
  `flight_h` = top surface. `top_h` feeds the camera fit, so the far-row tap check of LT-128 §6
  is re-run with 0.62 (task V1 exit criterion).

## 4. The flood as a sea level

### 4.1 Sim rule

A wave's flood block names a **sea level** instead of a volume:

```json
"flood": { "level": 2, "deep_ones": 12, "at_s": 8 }
```

- **Flooded cells** = the passable cells (today's mask: PATH, not L, reached from L, outside the
  floor of 6 route cells) whose ground level is **below** `level`, and that the water reaches from
  a source (WATER east of the spine, as today) through such cells. A multi-source search, no
  volume: every connected low passage fills.
- Example on the §1.1 ramp: `level 1` fills the level-0 shoals (columns 48+), `level 2` also the
  level-1 passages (43+), `level 3` reaches column 38. A passage at level 1 behind a level-2 sill
  stays dry at `level 2` (the water cannot get there).
- **Bands and the Deep One split**: unchanged. The same Dijkstra in water cost from the sources
  gives each flooded cell its band (`BAND_CELLS = 2`), and `split` spreads `deep_ones` over the
  bands (`linear` / `front`). Take order = pop order, as today, so the view and the snapshot keep
  their arrays.
- **Barricades** (Q3, recommended (a)): an intact barricade raises its cell by `dam_levels`
  (default 1) for the water: at `level 2` a barricade on a level-1 passage (1 + 1 = 2, not below 2)
  holds the water back; at `level 3` the sea goes over it. The barricade cell itself is never
  flooded (LT-18 §6.1). The old `water_extra` cost has no meaning without a volume and is not used
  by level floods.
- **Pockets**: capacity is a volume idea; level floods ignore it.
- **Floor and the footprint**: unchanged floor (6 route cells), so gates, ring and the cells next
  to L never flood. Reserved cells are BUILDABLE and never flood anyway.
- **Backward compatibility**: `volume` stays valid (old maps, golden fixtures, flood tests).
  A block has exactly one of `volume` / `level`; `level` needs a v3 map with heights and `1 <=
  level <= max_height() - 1` (load errors otherwise).
- **No spawnable cell** (all low passages behind barricades): as today, the Deep Ones enter at
  the start of the side's default route (LT-179 Q5).
- Preview equals actual by construction (LT-179 §4): the same plan code, frozen at wave start.

### 4.2 Shipped numbers to re-measure

The flooded count per level depends on the approved map. On the shipped `two_front_s1` cut by the
§1.1 oval with the §3.1 ramp (a rough overlay, its sea routes are cut, so only an order of
magnitude): level 1 ~31 cells, level 2 ~61, level 3 ~73; today's waves flood 20 cells. Proposal
before the lab: wave 3 `level 1`, wave 5 `level 2`, `deep_ones` unchanged (5, 12); the lab
measures and the owner picks (§8).

### 4.3 Telegraph (warning by day)

- **Forecast outline** (exists, LT-180): the cells the next wave floods, rebuilt after every
  barricade command. Unchanged.
- **Tide line** (new, view): by day, a faint translucent water sheet at the forecast height
  `level * STEP` over those cells, so the player sees how high the sea will come, and the
  barricade "dam" effect shows live as the sheet stops at it.
- **Wave card / HUD**: "Flood: the sea rises N steps" instead of no number (one string).
- **Tide gauge** (optional art): a post with notches 1..`TOP` on the east flank near the east
  gate, the forecast notch lit. Presentation only.

### 4.4 The look during the wave (b2 3D view)

- **Water as a level**: a new `WaterSurface` mesh in `Board3D` (not the 2D ground texture):
  per flooded cell a translucent quad at the current water height, plus the same quad over every
  SEA cell, so the open sea and the flooded passages rise together. While RISING the height goes
  from 0 to `level * STEP` over `rise_s`; a flooded cell shows water once the surface passes its
  ground (lower passages first), so the take order is no longer the animation key. FALLING
  reverses it. Band tint (deep near the sea) stays.
- The 2D `FloodLayer` keeps the forecast outline and the peak pulse; its water fill is replaced
  by the 3D surface (it would be draped at ground height, under the rising sheet).
- Figures on flooded cells stand in water (their foot under the sheet); no sim effect.
- Drowned islands (level 0, SEA) sit under the sheet from the start: the "chain sinks".

## 5. Lighthouse footprint and anchors (final cell list)

Shared default (common brief): the radius-1 ring reserved, off-route, unflooded; radius-2 west
half optional. **Finding** (also LT-211's): an enemy must stand on a ring cell to reach L (hex:
L's only neighbours are the ring), so the whole ring cannot be off-route. Proposal: two **gates**
are the only ring cells enemies use; everything else around L is reserved.

L = text **(28, 8)** (axial (24, 8)). Ring (distance 1) and the distance-2 cells:

| cell (text x, y) | ring | role | kind | height | enemies | flood |
|---|---|---|---|---|---|---|
| (27, 8) | 1 | **West gate**: last cell of every land route | PATH | TOP | yes | never (floor) |
| (29, 8) | 1 | **East gate**: last cell of every sea route | PATH | TOP | yes | never (floor) |
| (28, 7) | 1 | **N1**, reserved (spine, LT-211's north room) | BUILDABLE | TOP | no | never |
| (28, 9) | 1 | **S1**, reserved (spine, LT-211's south room) | BUILDABLE | TOP | no | never |
| (27, 7) | 1 | **NW1**, reserved (rooms first) | BUILDABLE | TOP | no | never |
| (27, 9) | 1 | **SW1**, reserved (rooms first) | BUILDABLE | TOP | no | never |
| (28, 6) | 2 | **N2**, reserved, optional (spine) | BUILDABLE | TOP | no | never |
| (28, 10) | 2 | **S2**, reserved, optional (spine) | BUILDABLE | TOP | no | never |
| (27, 6) | 2 | **NW2**, reserved, optional (landward) | BUILDABLE | TOP | no | never |
| (26, 7) | 2 | **W2n**, reserved, optional (landward) | BUILDABLE | TOP | no | never |
| (26, 9) | 2 | **W2s**, reserved, optional (landward) | BUILDABLE | TOP | no | never |
| (27, 10) | 2 | **SW2**, reserved, optional (landward) | BUILDABLE | TOP | no | never |
| (26, 8) | 2 | west approach: the only way into the west gate | PATH | TOP | yes | never |
| (30, 8) | 2 | east approach (one of the east gate's ways in) | PATH | TOP | yes | never |
| (29, 6), (29, 7), (29, 9), (29, 10) | 2 | ordinary sea-side terrain (not reserved) | generated | TOP | maybe | never (floor) |

- **Enemies reach L only through the two gates.** The west gate's other neighbours are reserved,
  so every land route ends `(26, 8) -> (27, 8) -> L`; sea routes end `... -> (29, 8) -> L` and may
  enter the east gate from (30, 8), (29, 7) or (29, 9).
- **Spine N/S of L stays buildable for rooms** (LT-211's N1/S1, N2/S2), as LT-211 asked. The rest
  of column 28 stays ROCK; BUILDABLE is not walkable, so "the networks meet only at L" holds.
- Reserved = 4 ring cells + 6 distance-2 cells. Whether a tower may stand on a reserved cell
  while no room uses it is LT-211's call (this note only keeps them free of routes, floods and
  blocking terrain). The bot and the chokepoint metric treat them as not buildable for towers
  until LT-211 says otherwise.
- LT-217 owns the 3D anchor points; the anchors face N1, S1, NW1, SW1 (ring) and N2, S2 (outer).
  The gates face due west and due east; a room drawn on the building's west/east face would sit
  over a road.
- Stored in the map file (`footprint`, §2.3), checked on load, the same on every map (L fixed).

## 6. Routes and the chokepoint metric

- **Routes**: one reverse field from L, as today; the fixed gates make every land route share its
  last 2 cells and every sea route its last 1-2. Route lengths: land ~28 columns as today; sea
  routes start at `x >= 42` (the tip) instead of ~54, so they are shorter (C4 `lmin = 20` may
  reject more seeds; the generator measure task reports the reject rate per check).
- **C1-C9**: unchanged in rule; the reserved cells are excluded from the buildable counts (K of
  C1, exposure, centre overlap) so the metric does not count room cells as tower cells.
- **C10 flood room (new)**: for each level `1..TOP-1`, the flooded set (no barricades) on the
  sea side is not empty and its nearest cell is at route cost `>= floor_cells + c10_margin`
  (default 2) from L; reported per level with its count.
- **C11 slope (new)**: neighbour ground levels differ by at most 1 on walkable cells; every SEA
  cell is level 0; west of the spine, the spine and the footprint are at `TOP`.
- **C12 footprint (new)**: gates are PATH, reserved cells BUILDABLE, no route uses a reserved
  cell, the west approach (26, 8) is PATH.
- Report (`mapgen_report.gd`, `check_map.gd`): the flood table and C10-C12 lines; the viewer draws
  levels as contour shading and the footprint.

## 7. Bot

- `bot_placement.gd`: skip reserved cells (until LT-211 rules otherwise). No other change: the
  bot ignores floods today and the look-ahead over sides (LT-204) is map-independent.
- Rifts: unchanged (band from the dawn field; `rift_cells` when the map has them).

## 8. Balance lab re-measure

Everything LT-198 measured was on `two_front_s1`: starting gold 1000 (owner pick, interpolated
~6.1 waves reached, never run directly), waves 3/5 floods, wave 10 = 30 hybrids. All of it is
re-measured on the approved spit map. 20 seeds x 10 strategies = 200 runs per arm; report wave
reached mean/median and distribution, HP left, towers built, lit-rift share, flood Deep Ones
spawned and their **route cost from L at spawn** (new: the old lab only saw that the peak fired),
share of kills by towers within R of L; `uptime` and `/usr/bin/time -p` with every run.

| arm | what | why |
|---|---|---|
| A0 | `two_front_s1`, shipped data, gold 1000 | the reference never run directly |
| A1 | spit map, levels 1 (w3) / 2 (w5), gold 1000 | the candidate |
| A2 / A3 | A1 with gold 500 / 2000 | halve/double (owner rule), the control that gold moves |
| A4 / A5 | A1 with wave 5 at level 1 / 3 | flood level is a threshold: the neighbours instead of x2 |
| A6 | A1 with no barricade dam (`dam_levels` 0) | tells the dam on/off arms apart (Q3) |

Target: A1 near A0 (or ~6.1 if A0 differs). If A1 is off by more than ~0.5 waves, bisect gold
between the A2/A3 side that brackets it (2-3 steps). A null result in A4/A5 (same wave reached)
means the flood level does not matter at this gold; say so, do not tune it. The owner picks the
shipped gold and levels.

## 9. Islands as painted shapes (prepared now, built later)

Today each island is a group of 12-gon hex tiles with procedural Voronoi-look jitter
(`CellLook`). Later each island is painted in brushwork as one solid shape. This note only fixes
the contract.

### 9.1 Island outlines (generator / check_map output)

- **Island** = a connected component of BUILDABLE cells (by touch, as `_land_components`),
  reserved cells excluded. **Id** = `isl_<x>_<y>`, the text coords of its lowest-`grid.index`
  cell: stable while that island keeps that cell.
- `map_art/islands.svg`: one `<path id="isl_x_y" data-hash="<sha1 of the sorted cell list>"
  data-level="<ground level>">` per island, the union outline of its `CellLook` polygons, in board
  coordinates (1 unit = 1 cell, `viewBox` = `grid.bounds()`), plus a `<g id="context">` layer with
  the channels, sea and L for reference (not for painting). Written by `export_map` and
  `check_map`.

### 9.2 View: optional painted tops

- `Board3D` / `TerraceBuilder`: when `map_art/island_<id>.png` exists and its `data-hash` matches
  the current island, the island's top tiles use that texture (UV = board coords over the
  island's bounding box) instead of the BoardViewport ground texture; otherwise today's look.
- **Limits**: the texture covers the **tops only**; walls/slopes, passages and the sea stay
  procedural. Flood water (§4.4) is drawn **over** it; ground marks (range rings, plates,
  forecast outline) still come from the SubViewport and must stay visible: the painted top is
  blended under a second pass of the SubViewport overlay layers (a design detail for the task).
- A hash mismatch (the island was edited after painting) falls back to the procedural look and
  `check_map` warns (§2.5).

### 9.3 Brushwork contract (future BRU task, separate project)

- **Input**: `islands.svg` (one outline path per island, board units, with id, hash, level) and
  a style reference; per island the path is the mask.
- **Output**: per island `island_<id>.png`, transparent outside the outline, sized to the outline
  bbox at a fixed `px_per_cell` (default 64), with the same `data-hash` written into a sidecar
  `island_<id>.json` `{hash, px_per_cell, bbox}` so the game can check the fit.
- Brushwork-side mode (tile/pattern mode of LT-153 §9 item 3) is its own task in the brushwork
  project; this repo only produces the input and reads the output.

## 10. Test fallout

Golden replay/trace use `tests/fixtures/golden_data` (a v1 map, `volume`-free): **byte-identical,
no regen**. Expected impact by file (to confirm in the tests slice; counts are from a grep of the
shipped-map references, not a run):

| suite | why it moves | when |
|---|---|---|
| `map_def_test` | v3 keys, footprint checks, `height_at`; shipped-map pins | T2 / promote |
| `config_valid_test` (14 shipped refs) | shipped `waves.json` floods become `level` | promote |
| `flood_rules_test`, `flood_sim_test`, `flood_test_base`, `flood_config_test` | new level rule and its errors (old `volume` tests stay) | T3 |
| `flood_layer_test` | water fill moves to the 3D surface | V2 |
| `terrace_builder_test`, `board_height_view_test`, `board_height_game_test` | `height_at`, LEVELS from the map | V1 |
| `board_b2_game_test` (18 cells), `board_two_front_test`, `board_v2_look_test`, `board_v2_route_game_test`, `sim_snapshot_test`, `two_front_waves_test` | cells/L of the shipped map | promote |
| `lab_two_front_test`, `architecture_guard_test` | lab file paths, new files in guard lists | lab / every code task |
| `map_generator_test`, `two_front_layout_test`, `export_map_test` | new `spit` preset (old presets' digests stay) | T1 |

The "promote" row is the LT-198 kind of migration (40-70 tests last time): it happens once, in
the task that ships the approved map, using the LT-198 helpers (`one_front_in`, `own_map_in`).

## 11. Out of scope

Lighthouse building look (LT-217), room gameplay and which room uses which cell (LT-211), the
brushwork mode (BRU), an interactive map editor (Q6), height effects on combat.

## 12. Owner questions (plain words)

Context: the game's map becomes a rocky spit. Towns and roads in the west, the lighthouse in the
middle, the land sloping into the sea in the east. On "sea nights" the sea rises and Deep Ones
climb out of the flooded lanes.

**Q1. Should the land have heights (steps up and down)?** In November you chose "drowned islands
only, no lower terrace". Your new picture (the spit slopes into the sea, the flood is the sea
rising) needs heights: without them the game cannot know which lanes are low enough to flood.
- *Heights on the sea side only, the west a flat plateau (Recommended).* The land is at step 4
  around the lighthouse and in the west, and drops one step every 5 columns toward the eastern
  tip (step 0 = wet sand at the sea). Benefit: the flood becomes readable ("tonight the sea comes
  up 2 steps, to about column 43"); the west, where land enemies walk, never floods. Risk: the
  board looks taller (the highest point 0.62 cells instead of 0.3), the camera and tapping must be
  re-checked.
- *Heights everywhere, west hills too.* Benefit: a more natural landscape. Risk: the west lanes
  could sit below the sea level on its coasts, so we would need extra rules to stop floods there;
  more work for little gameplay.
- *No heights, keep today's "flood spreads N cells from the sea".* Benefit: no new rule, nothing
  to re-tune in the flood. Risk: the flood does not look like the sea rising, which is what you
  described.

**Q2. How a night's flood is set.** Today each flood night says "20 cells of water spread from
the sea". With heights it can instead say "the sea rises 2 steps".
- *Sea level (Recommended).* Every lane lower than the sea level that the sea can reach fills,
  e.g. level 1 = only the wet sand at the tip (~30 cells), level 2 = also the next step (~60).
  Benefit: what you see is what happens, and the day preview shows the waterline. Risk: coarse,
  each step adds tens of cells, so tuning has only 3 settings per night.
- *Keep "N cells of water" but fill the lowest lanes first.* Benefit: fine tuning (any number
  of cells), keeps today's measured numbers closer. Risk: the water stops in the middle of a step,
  which does not look like a sea level.

**Q3. Barricades against the rising sea.** Today water flows past a barricade, it just costs
extra water. With a sea level there is no "amount" of water.
- *A barricade is a dam one step high (Recommended).* At "sea rises 2" a barricade on a step-1
  lane holds the water behind it; at "sea rises 3" the sea goes over. Benefit: barricades keep a
  role on flood nights and the player sees it in the day preview. Risk: a single barricade at a
  narrow lane can keep a whole low area dry, so floods may get easier (the lab compares on/off).
- *A barricade always stops the water.* Benefit: simplest to understand. Risk: one barricade
  can cancel a flood night completely (the Deep Ones then come from the sea entrance instead).
- *Barricades do not affect water.* Benefit: floods stay as strong as designed. Risk: barricades
  lose their flood role from LT-176.

**Q4. The space around the lighthouse.** Enemies must step onto one of the 6 cells touching the
lighthouse to attack it, so not all 6 can be free for rooms.
- *2 road "gates" (west for land, east for sea), 4 touching cells + 6 cells one step further
  reserved for rooms (Recommended).* Includes the cells straight north and south of the
  lighthouse that the rooms note asked for. Benefit: rooms have up to 10 cells that never see an
  enemy or water; every map has the same layout. Risk: enemies always arrive from due west and due
  east, so the last stretch to the lighthouse is predictable; 10 cells near the centre are not
  available for towers (if the rooms note forbids towers there).
- *Same gates, reserve only the 4 touching cells.* Benefit: 6 more strong tower cells next to the
  lighthouse. Risk: less room for rooms; later rooms cannot grow outward.

**Q5. Map size.** The oval loses about 11% of land against today's rectangle (748 vs 844 cells,
before the eastern tip drowns), so fewer tower spots.
- *Keep 57 x 18 (Recommended).* Benefit: route lengths and camera stay as measured; the lab
  re-tunes gold anyway. Risk: a tighter board; the eastern side's routes get shorter.
- *Grow to 61 x 20.* Benefit: about today's land area. Risk: longer walks and a wider camera; every
  LT-141/LT-168 length threshold needs re-measuring.

**Q6. How you tune a saved map.** You chose to play only hand-approved maps.
- *Edit the map file as text, preview it in the game and the map viewer, an editor later
  (Recommended).* The map file is a grid of characters (`.` rock you can build on, `#` lane,
  `~` sea) plus a grid of height digits; a check tool says at once if a change breaks a rule.
  Benefit: available right away. Risk: fiddly for big changes.
- *Build a click-to-paint map editor first.* Benefit: comfortable tuning. Risk: a separate tool
  task before the first map can be approved.

## 13. Edit map

Change (file: function, current lines):

- `sim/mapgen/map_gen_params.gd`: new keys (`shape`, `oval_cx/cy/a/b`, `oval_jitter`,
  `sea_entry_from`, `height_top`, `ramp_flat`, `ramp_step`, `c10_margin`), `KEYS`, new `spit()`
  next to `two_front()` (104-109).
- `sim/mapgen/map_generator.gd`: `attempt` (89-155: branch steps 1, 2, 11, 12), `_spine`
  (192-207: fixed L + footprint), `_coast` (210-225: replaced by `_oval` on `spit`), `_jetties`
  (231-271: start at gates), `_terminals_two` (275-352: `sea_entry_from`), `_sink` (385-407:
  replaced by `_heights` on `spit`), `_c7` (158-188: skip reserved cells).
- `sim/mapgen/gen_map.gd`: `levels` array, `to_map_dict` (120-128: v3 keys), `canonical` (157-161:
  heights appended only when the preset has them, so old digests stay), `from_rows` (58-84).
- `sim/mapgen/chokepoint_metric.gd`: `evaluate` (56-147: C10-C12), `disc`/`exposure` (243-292:
  reserved cells not buildable).
- `sim/defs/map_def.gd`: `FIELDS`, `MAX_VERSION` (28-31), `parse` (73-100), `_read_rows`
  (102-150), `_check_spine` (207-220: footprint cells allowed), new `height_at`, `max_height`,
  `gates`, `reserved_cells`.
- `sim/defs/waves_config.gd`: class `Flood` (from line 87: `level` xor `volume`, range check against the
  map in `sim/config.gd`).
- `sim/rules/flood_rules.gd`: new `level_mask(map, mask, level, barricades, dam_levels)`;
  `compute` (111-155) called with an unbounded volume for level floods.
- `sim/core/systems/flood_system.gd`: `plan_preview` / `on_wave_start` pick the mask by block kind;
  snapshot gains `flood_level`.
- Rifts: `sim/rules/rift_rules.gd` candidate set from `map.rift_cells` when present.
- `scenes/board/terrace_builder.gd`: `height_of` (29-37) -> `height_at(map, cell)`, `LEVELS`
  (20) -> per-map list, `build` (47-83); painted tops (§9.2).
- `scenes/board/board_view.gd`: `cell_at_screen` (93-104), `cell_h` (143-148), `flight_h`
  (169-172).
- `scenes/board/board_3d.gd`: `WaterSurface` (§4.4); `scenes/board/flood_layer.gd`: water fill
  off, tide line on.
- `tools/mapgen/export_map.gd`: `_main` (38-148: `spit` preset, writes `map_art/islands.svg`);
  new `tools/mapgen/check_map.gd`, `tools/mapgen/promote_map.gd`; `tools/proto/map_viewer.gd`
  `--map` mode; `tools/bot/bot_placement.gd` (skip reserved); `tools/balance/balance.py`
  (`files` from `maps/`).

Read for context: `map_generator.gd:_land_components` (1881-1903), `_spawn_edge` (410-424),
`flood_rules.gd:passable`/`sources` (32-67), `board_view.gd:surface_h`/`top_h` (149-164),
`cell_look.gd:polygon` (49-54), `export_map.gd:route_ids`/`set_sides` (151-306).

## 14. Implementation tasks (one kind of work each, one exit criterion each)

Order: S0 -> T1 -> T2 -> (T3, V1) -> M1 -> A (owner approves a map) -> P -> L -> V2/V3 -> X.

| id | kind | task | exit criterion |
|---|---|---|---|
| S0 | code | Saved-map library: `maps/`, move `two_front_s1`/`small_s1` in, `current.txt`, `promote_map.gd`, `balance.py` `files` from `maps/` | `promote_map --name two_front_s1` leaves `data/map.json` byte-identical and a test pins it to `maps/current.txt`'s file |
| T1 | code | Generator `spit` preset: oval, fixed L + footprint, gate jetties, sea entries on the tip, `_heights`, drowning by level, C10-C12 | 20 seeds generate within the attempt cap; every output passes C11/C12; old presets' digests unchanged |
| T2 | code | Map format v3 (`heights`, `footprint`, `rift_cells`) in `MapDef` + `GenMap.to_map_dict`, `check_map.gd` | `check_map` exits 0 on a T1 candidate and 1 on each of 5 hand-broken copies (bad height, cliff, gate not PATH, route through a reserved cell, flood in the floor) |
| T3 | code | Flood `level` block, level mask, barricade dam, snapshot `flood_level` | a level-2 flood on a fixture map floods exactly the hand-listed cells, and a barricade on a level-1 lane keeps the cells behind it dry |
| T3t | tests | Tests for T1-T3 with 6-8 controls (drop the slope clamp; drop the gate start; ignore heights in the mask; dam off; wrong `canonical` for old presets; `level` accepted on a v2 map) | every control fails its named test in a throwaway worktree |
| V1 | code | Heights in the b2 view: `height_at`, per-map LEVELS, walls on passage steps, camera fit | picking hits the right cell on all levels (test) and the LT-128 §6 far-row tap check passes at top 0.62 (screenshot `-- --mute` in `docs/design/LT-210/`) |
| V2 | code | `WaterSurface` rising sea + tide line + HUD "sea rises N" | in a `-- --mute` run of a level-2 wave, screenshots at forecast, mid-rise and peak show water over exactly the forecast cells |
| V3 | code | Island outlines SVG (`map_art/islands.svg`) + optional painted tops with hash fallback | with a dummy `island_<id>.png` the island top shows it; after editing that island the procedural look returns and `check_map` warns |
| M1 | measure | Generate 20 `spit` candidates, report per-check reject rates, flood table per level, route lengths per side | a table in `docs/design/LT-210/` with the 3 best seeds and why |
| A | owner | Owner tunes and approves one map (`maps/spit_01/`) | `maps/spit_01/` committed with `meta.json` approved fields and a passing `report.txt` |
| P | code+tests | Promote `spit_01`, convert shipped floods to `level`, migrate the shipped-map tests (§10) | the full suite passes on CI of the release branch with `data/map.json` = `spit_01` |
| L | lab | Arms A0-A6 (§8), proposal of gold and flood levels | a results note with the A0-A6 table and a gold/level proposal; the owner picks |
| X | art | Innsmouth backdrop strip west of column 0 | visible in a `-- --mute` screenshot at zoom 1 without covering any cell |
| BRU | brushwork (other project) | Island tile mode per §9.3 | given `islands.svg`, writes `island_<id>.png` + `.json` that V3 accepts |
