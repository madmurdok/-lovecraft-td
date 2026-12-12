# LT-244: Innsmouth as part of the board (town cells west of column 0)

## Кратко (для владельца)

**Что делаем.** Вместо декоративной полосы с домиками (LT-240, не влита) город Иннсмут
становится продолжением поля: к западу от левого края карты добавляются ещё несколько
столбцов тех же «гексов-вороной» (та же неровная сетка, что и у поля), на них стоят домики,
церковь, есть улицы. Улицы продолжают три сухопутные дороги, по которым идут враги, так что
враги выходят на поле прямо из городских улиц. Город остаётся неиграбельным: в нём нельзя
строить, по нему нельзя кликнуть.

**Почему переход плавный.** Углы каждого гекса на поле сдвинуты случайно, но сдвиг зависит
только от положения угла. Город строится из тех же гексов, поэтому общие углы на границе
совпадают точно, шва нет. Город стоит на той же высоте, что и западный край поля (там плато
на уровне 4), поэтому на границе нет обрыва. Улицы окрашены как дороги поля, участки под
домами как суша поля. Прототип это подтверждает: снимки `LT-244/close_transition.png`,
`LT-244/close_north.png`.

**Рекомендация (коротко):**
- Город: **3 столбца гексов с домами + 1 столбец пустоши** за ними, на всех 14 рядах, где
  западный край карты не море. Это около 56 гексов, примерно 40 домиков и церковь.
- Улицы: каждая из трёх дорог врагов продолжается по своему ряду через весь город, плюс одна
  поперечная улица с севера на юг.
- Враги: **вариант Б, «проход через город»**. Враг появляется в дальнем конце улицы и 3
  клетки идёт по городу (по времени от 2 до 6 секунд, в зависимости от скорости врага), а потом
  выходит на поле в той же клетке, что и сейчас. В городе башни его не достают. Маршрут на
  поле, его длина и все башни не меняются. Ночь с сухопутной волной становится на несколько
  секунд длиннее, и это нужно один раз проверить в балансной лаборатории.
- Камера: при обычном масштабе видна **1,5 клетки города** (выходы улиц и первый ряд домов),
  клетки поля становятся на 4,5% мельче. Остальной город открывается прокруткой влево.
  Скачок при щипке тачпадом (найден в LT-240) убираем: город входит в границы прокрутки при
  любом масштабе.

**Решения владельца (4 вопроса, подробнее в §10):**
1. Как враги выходят из города: Б «проход через город» (рекомендую) / А «только картинка» /
   В «город как часть поля».
2. Сколько города видно при обычном масштабе: 1,5 клетки (рекомендую) / весь город / ничего.
3. Глубина города: 3 столбца домов + пустошь (рекомендую) / 4 столбца / 2 столбца.
4. Строить ли город прямо в текстуре поля (рекомендую) или отдельной сеткой, как в прототипе.

---

## 0. Context

- LT-210 §1.3 planned "a non-playable backdrop strip west of column 0". LT-240 built it
  (branch `feat/LT-240-innsmouth-backdrop`, `scenes/board/innsmouth_strip.gd`, unmerged).
  Its verify found two camera costs: the zoom-1 land fit grown 3 cells west made cells 7.1%
  smaller (26.2 -> 24.3 px), and a trackpad pinch from zoom 1 jumped 2.7 cells east, because
  the town was inside the pan bounds only at zoom >= 1 (`BoardCamera._clamp_at` passed
  `zoom >= 1.0`).
- Owner, 2026-12-10, after LT-240 verify: "Нужно размещать домики на гексах-вороной, чтобы был
  плавный переход, пусть враги будут выходить из городских улиц." LT-240 cancelled.
- Acceptance of LT-244: an owner-approved note with screenshots; the town cells blend with the
  board; enemies visibly leave the town streets onto the land routes; the camera framing is
  approved; no board cell is covered.

## 1. What exists (the model the town has to fit)

- **Grid** (`sim/grid/hex_grid.gd`): pointy-top hex, axial ids, odd-r text rows. `centre`,
  `polygon`, `cell_at`, `text_of`, `cell_of_text` are formulas with no bounds check, so an id
  with a negative text column (west of column 0) has a well-defined centre and hexagon.
  `contains` is false for it, so `MapDef`, picking (`BoardView.cell_at_ground`), routes and
  every sim rule ignore it.
- **Voronoi look** (`scenes/board/cell_look.gd`): each hex corner is moved by a hash of its
  unjittered lattice key and the map seed (`_corner`), each edge midpoint likewise
  (`_build`). Two cells that share a corner get the same point. `polygon`, `tint` and
  `edge_neighbour` work on any id. **So an off-map town cell built with the map's own
  CellLook shares exact corners with column 0: no seam work at all.**
- **Heights** (`scenes/board/terrace_builder.gd`, LT-235): surface = ground level x STEP (0.08)
  + kind terrace (land H 0.2, rock 0.3, path 0). On `maps/spit_01` column 0 is at level 4
  (the west plateau), so tops are 0.32 (paths) to 0.62 (rock). Off the map the height is 0, so
  today column 0 ends in a cliff on the west. A town at height 0 would sit under a 0.3-0.6
  cell cliff, so **the town must stand on the plateau**: each town cell takes the level of
  column 0 on its row.
- **Ground texture**: `Board.MapLayer.build_tris` draws every cell's tinted fill and the seams
  into GroundRoot, which `Board3D` renders into a SubViewport covering the map bounds + 1 cell
  (`SUB_MARGIN`); the terrace mesh samples it by UV (`TerraceBuilder.uv_at`). Lights, fog,
  rings and night tint are drawn into that texture too. The 1-cell margin west of column 0 is
  water, and column 0's west edges get a firm COAST seam (`CellLook.seam_of(a, -1)`).
- **Land entries** of `spit_01` (`maps/spit_01/map.json`): text (0, 3), (0, 8), (0, 10); the
  14 rows 2-15 of column 0 are land. Land routes are 39, 37 and 37 steps
  (`maps/spit_01/report.txt`).
- **Spawning** (`sim/core/systems/spawn_system.gd`): `spawn_enemy` -> `_enter` puts the enemy at
  distance 0 of its route (the entry centre). Pack members wait in `_pack_queue` with a due
  tick and enter later (`release_pack_members`, tick slots 7 and 8b); a wave is not cleared
  while a real member is queued (`has_queued_real_members`).
- **Camera** (`board_camera.gd`, `board_view.gd`, `board_projection.gd`, `front_view.gd`): zoom 1
  fits `FrontView.fit_rect(map, side)` (land side: x 0..29.5); pan bounds are
  `grid.bounds()` (+ `PAN_MARGIN`); the overview (`zoom_min`) fits the whole map.

## 2. Q1: town cells, how many and how they are made

### 2.1 Rule (TownPlan, presentation)

A pure function of the map, no random draw (a map always draws the same town):

- **Shown when** `TownRules.fits(m)`: a two-front hex map with at least one land entry in text
  column 0 (today: `spit_01` only; every other map shows nothing and is unchanged).
- **Rows**: every text row whose column-0 cell is not water (spit_01: rows 2-15).
- **Columns**: text columns `-DEPTH .. -1` (houses, DEPTH = 3 recommended) and
  `-DEPTH - HEATH .. -DEPTH - 1` (bare heath, HEATH = 1). Beyond the heath: the sea plane,
  seen only past the pan bound.
- **Roles** per cell:
  - STREET: the row of each land entry (the street continues the route, §3), and one
    north-south lane in text column -2 (with DEPTH 3; an odd-r column is a connected zigzag);
  - CHURCH: one fixed lot near the middle row, column -2 or further west (the spire is the
    tallest thing; keeping it off column -1 keeps it from leaning over the board, §2.3);
  - YARD: every odd-row column -1 lot (it straddles x = 0, §2.3) and about 1 lot in 7 by a
    hash of the id; flat garden, no house;
  - LOT: the rest, one house each;
  - HEATH: the outskirts column, no house.
- **Height**: `level(row) * STEP` for STREET and HEATH (like a road), `+ H` for LOT, YARD,
  CHURCH (like land), where `level(row)` is `MapDef.height_at` of column 0 on that row. Walls
  only where the town plateau ends (west edge of the heath, north and south ends), the same
  rule as TerraceBuilder (the higher side builds the wall).
- **Colours**: STREET = `BoardPalette.COLOR_CHANNEL_LAND` (the land road colour), LOT and YARD =
  `Board.COLOR_BUILDABLE` (lots one shade darker), HEATH a dull grey-green, each tinted by
  `CellLook.tint` like a board cell.

With DEPTH 3, HEATH 1 on spit_01: 14 rows x 4 columns = 56 cells, about 40 houses.
The prototype used DEPTH 4, HEATH 2 (84 cells, 2282 triangles, one draw call).

### 2.2 Houses

LT-240's procedural houses (gable/gambrel boxes, a church with a spire, lit windows that the
night brightens), scaled into a hex lot: width 0.50-0.66, depth 0.40-0.55, wall 0.28-0.48,
standing on the lot top. One `MeshInstance3D` with one surface (one draw call), vertex
colours multiplied by Lighting's ambient (LT-240's shader and `set_light`). The house code can
be lifted from `feat/LT-240-innsmouth-backdrop:scenes/board/innsmouth_strip.gd`
(`_house`, `_church`, `_box`, `_roof`, `_window`, `_quad`, `_tri`).

### 2.3 Never covering a board cell

- Plan view: column 0's jittered polygons reach west of x = 0 by up to `CORNER_AMP` +
  `MID_AMP` (0.15 + 0.08). Let `x_lim(m)` be the minimum x over column 0's drawn polygons.
  **Every house and church vertex has x <= x_lim - HOUSE_GAP (0.05).**
- Screen: the camera never yaws, so a tall object covers ground *north* of it on screen, at
  about the same x. With every vertex west of `x_lim`, that ground is town. The perspective
  lean is about h * dx / depth (0.6 x 3 / 27 = 0.07 cells at zoom 2.5 with the target 3 cells
  away), smaller than HOUSE_GAP + the margin for ordinary houses; the church stays in
  column -2 or further west.
- Odd-row column -1 cells straddle x = 0 (centre x 0, span -0.5..0.5): they are YARDs.
- Picking is unchanged: `cell_at_ground` returns OFF_BOARD for town ids, so a click on the
  town selects nothing.

## 3. Q2: streets continue the land routes

Yes. For each land entry (text (0, y)), text cells (-DEPTH-HEATH .. -1, y) are STREET (a
pointy-top row is a straight horizontal line of cells, so each street is straight and ends at
the entry). Two more touches make the street read as the start of the route:

- by day `RouteLayer` draws the planned land route's line on through the street to its west
  end (today it starts with a dot on the entry cell);
- with option B (§4) the enemies themselves walk that street.

## 4. Q3: view-only or sim

| | A. View only ("картинка") | **B. Walk through the town (recommended)** | C. Town as board cells |
|---|---|---|---|
| What the player sees | Town, streets lead to the entries; an enemy appears on the entry cell as today (a short fade-in) | An enemy appears at the street's west end, walks DEPTH cells through the town, steps onto the entry | Same as B, and towers can shoot into the town |
| Sim change | none | spawn delay + a snapshot list of walkers; routes, lengths, targeting unchanged | map grows by DEPTH columns: every coordinate shifts, map re-saved and re-approved, generator and checks C1-C12 updated |
| Route on the board | unchanged | unchanged (39/37/37 steps) | +3 steps (+8%), and 3 more cells under fire |
| Balance | none | each land enemy reaches the board 3 / speed seconds later: 1.9 s (speed 1.6), 3.0 s (1.0), 3.3 s (0.9), 6 s (boss, 0.5); spacing inside a wave unchanged; land nights a few seconds longer | land side easier (more time under fire); needs a balance pass |
| Acceptance "enemies visibly leave the streets" | weak: they appear at the street mouth | yes | yes |
| Cost | small (view) | medium (sim spawn queue + view walker drawing) | large (maps, tests with literal cells, footprint, lab) |

A view-only walk without a sim change (draw each enemy walking the street *before* it
spawns) would need the view to predict spawns ahead of time. Wave groups are deterministic,
but an early "call the wave", pack members and fakes are not predictable from the view: rejected.

**Recommendation: B.** It is the honest version of "enemies come out of the streets" and
keeps everything that is balanced (the board, routes, towers) as is.

### 4.1 B in the sim (rule)

- `TownRules` (new, `sim/rules/town_rules.gd`, pure): `fits(m)`, `walk_cells(config)`
  (default 3 = DEPTH; `0` turns the walk off), `is_town_route(m, route_id)` (a land route
  whose entry is in text column 0), `street_points(m, route_id)` (west end -> entry centre, in
  cells, for the view).
- `SpawnSystem._enter` for a ground enemy on a town route while `walk_cells > 0`: the enemy is
  not appended to `state.enemies`; it goes into a town queue `[due_tick, def, is_fake,
  pack_of, route_id, start_tick]` with `due_tick = tick + ceil(walk_units /
  base_units_per_tick)` (the wave's speed multiplier applies, no slows: it is untouchable).
  It enters (today's `_enter` body: id, SPAWNED, on_spawn hooks) when due, in slot 7 with the
  pack members (real), fakes in slot 8b. RNG: the pack roll and every other draw stay at the
  same point of the enemy's life (entry), only later in time.
- Pack members queued by a leader that entered keep today's rule (they enter at the entry
  after `spacing_s`); they do not walk the town. (Alternative left to the code slice only if
  it is a one-line change: add the walk time to their due tick and show them as walkers too.)
- Flyers, flood and rift spawns (`spawn_on_cells`) do not walk the town.
- The wave is not cleared and the run not won while a real town walker is queued
  (`has_queued_real_members` covers both queues). `debug_end_night`/`clear_pack_queue` and the
  dawn fake drop clear the town queue too.
- Snapshot: `SimSnapshot.town_walkers` = one record per queued walker: `def`, `route_id`,
  `start_tick`, `due_tick`, `is_fake`/revealed as an `EnemyRecord` shows it. The view places it
  at `street_points` lerped by `(tick + alpha - start) / (due - start)`.
- Data: optional `"town_walk_cells"` in `data/waves.json` (default 3 on maps where
  `TownRules.fits`, ignored elsewhere). The lab's control arm sets it to 0.
- Lab: one run, `baseline` (walk 0) next to `town` (walk 3), 20 seeds; report losses and the
  wave reached / lighthouse HP (not saturating). Expected: no change in losses within noise.
  If it moves, the owner picks walk 2 or keeps 3.

## 5. Q4: camera framing

Measured by the prototype probe at 1920x1080 (land fit, px per cell at (14.5, 8.5); full log
`LT-244/probe.txt`):

| Zoom-1 land fit grown west by | px / cell | change |
|---|---|---|
| 0 (today) | 28.25 | 0 |
| 1.0 | 27.39 | -3.1% |
| **1.5 (recommended)** | 26.97 | **-4.5%** |
| 2.0 | 26.57 | -5.9% |
| 3.0 | 25.81 | -8.6% |
| 4.0 | 25.09 | -11.2% |

Recommended framing:
- **Zoom 1, land side**: `FrontView.fit_rect` grows west by `TownRules.FIT_CELLS = 1.5`: the
  street mouths and the first ring of houses are in view, so a walker is seen for its last
  ~1.5 cells (1-3 s) before it steps on the board (`fit_town_1_5.png`). The sea side is
  unchanged.
- **Pan bounds**: `BoardView.clamp_target` grows west by the whole town (DEPTH + HEATH cells,
  minus half a cell so the sea past the heath barely shows) **at every zoom**. LT-240's
  pinch jump came from bounds that changed with the zoom; constant bounds remove it.
- **Overview** (`zoom_min`, the whole map): the whole map plus the town
  (`overview_with_town.png`), so the overview has no pan either.
- One-front, square and any map where `TownRules.fits` is false: all three unchanged.

## 6. How it is drawn (production path)

Two ways to draw the town ground; the prototype used the second, the note recommends the first:

1. **Into the board texture (recommended).** `MapLayer.build_tris` adds the town cells' fills
   (TownPlan colour x `CellLook.tint`) and seams (`CellLook.seam_of` with the town cell's kind:
   street = PATH, lot = BUILDABLE, heath = BUILDABLE), and column 0's west seams look up the
   town cell instead of "off the map" (no coast line along column 0). `Board3D` grows the
   SubViewport and the plane rect west by the town width; `TerraceBuilder.build` takes the town
   cells as extra raised cells. Benefit: night tint, tower light, fog and seams are the
   board's own, so the join is invisible by night too. Risk: the SubViewport grows by about
   10% in width (57.5 + 2 -> 61.5 + 2 cells), `logical_px`/`scale_policy`/the GroundRoot offset
   and their tests change.
2. **A separate vertex-coloured mesh** (prototype `tools/proto/lt244_town_proto.gd`). Benefit:
   nothing in the board texture changes. Risk: by night the town darkens by its own shader,
   not the board's CanvasModulate, and tower light and fog stop at x = 0; column 0 keeps its
   coast seam (visible as a thin dark line in `close_transition.png`).

Houses are a separate mesh either way (`TownHouses`, one draw call).

## 7. Edit map (code slice)

Line ranges are on `release-0.26.0` at 442dba7 (approximate ends).

New files:
- `sim/rules/town_rules.gd`: `fits`, `walk_cells`, `is_town_route`, `street_points`,
  `DEPTH`, `HEATH`, `FIT_CELLS` (§4.1, §5). Pure, sim side (the view may read it).
- `scenes/board/town_plan.gd`: `TownPlan.of(m) -> Dictionary[Vector2i, Role]`, `top_h(m, cell)`,
  `x_limit(m)`, `kind_of(role)` (§2.1). Pure, presentation.
- `scenes/board/town_houses.gd`: `TownHouses extends MeshInstance3D`, `show_for(m, look)`,
  `set_light(amb, night)`, static `build(...)` (§2.2), lifted from LT-240's strip.

Change:
| File | Function (lines) | Change |
|---|---|---|
| `sim/core/systems/spawn_system.gd` | `_enter` (143-180), `release_pack_members` (116-131), `has_queued_real_members` (105-115), `clear_pack_queue` (132-142), `dissolve_fakes` (307-317) | town queue (§4.1); `_enter` split into "queue or enter" + today's body |
| `sim/core/simulation.gd` | tick slots 7/8b (~125-147), `snapshot` (987-1045) | release due town walkers with the pack members; fill `town_walkers` |
| `sim/view/sim_snapshot.gd` | vars (9-58) | `town_walkers` (new record type `sim/view/town_walker_record.gd`) |
| `sim/defs/waves_config.gd` | `FIELDS` (5), parse (13-28) | optional `town_walk_cells` |
| `scenes/board.gd` | `MapLayer.set_map` (408-418), `build_tris` (437-460), `_add_seams` (475-494), `_draw` (495-507) | town fills and seams; sea rect grown west |
| `scenes/board/board_3d.gd` | `_ready` (72-137), `_sync_terrace` (147-157), `_build_terrace` (158-175), `logical_px` (59-62), `scale_policy` (49-56), `_resize` (203-224) | plane rect / SubViewport grown west by the town; TownHouses node; town cells into the terrace |
| `scenes/board/terrace_builder.gd` | `build` (71-109), `levels` (50-63) | extra town cells with their heights (walls by the same rule) |
| `scenes/board/board_view.gd` | `cell_h` (167-174), `surface_h` (187-193), `clamp_target` (78-91) | town heights for figures on town ground (walkers stand on the street, not at y 0); bounds grown west at every zoom |
| `scenes/board/front_view.gd` | `fit_rect` (39-57) | land side grown west by `FIT_CELLS` when the town fits |
| `scenes/board/board_camera.gd` | `_refit` (187-205), `_clamp_at` (211-221) | overview fits map + town; no zoom-dependent bounds |
| `scenes/board/entity_layer.gd` | `_draw_figures` (194-247), `_draw_enemy` (534-) | draw `town_walkers` with the enemy look at their street position (not clickable, no HP bar) |
| `scenes/board/route_layer.gd` | `_draw` (31-45) | land routes start at the street's west end |
| `scenes/lighting.gd` | `_apply_night` (179-199) | `board_3d.town_houses.set_light(amb, night)` |

Read for context (do not change): `scenes/board/cell_look.gd` (all, 125 lines),
`sim/grid/hex_grid.gd` (`centre`, `polygon`, `text_of`, `cell_of_text`),
`scenes/board/board_projection.gd` (`fit` 112-140, `clamp_target` 142-180),
`sim/core/wave_director.gd` (`end_tick` 55-69, `_spawn_due` 130-147),
`sim/view/enemy_record.gd` (`_init`, `position`), LT-240's `innsmouth_strip.gd` and
`tests/innsmouth_strip_test.gd` on `feat/LT-240-innsmouth-backdrop`.

Cross-file questions answered by grep (g-mesh indexes only Python here): callers of
`has_queued_real_members` (wave_director.gd:59, simulation.gd:158, :1212),
`release_pack_members` (simulation.gd:134, :146), `EnemyRecord.from_enemy` and the snapshot
build (simulation.gd:987), users of `COLOR_CHANNEL_LAND` (board.gd only), tests naming
`fit_rect(` (board_two_front_test, board_view_test, board_heights_v3_test) and
`logical_px`/`plane_rect`/`SUB_MARGIN` (board_projection_test, board_b2_game_test).

## 8. Behaviours the tests must pin

1. TownPlan is pure and per map: same map -> same cells/roles; `fits` false on one-front,
   square, and a map whose column 0 is all water -> no town, no change anywhere.
2. Town cells: exactly the rows with land in column 0, columns -DEPTH-HEATH..-1; a STREET row
   per land entry, ending next to the entry cell.
3. Seamless join: for every town cell next to column 0, the shared polygon corners equal
   column 0's (CellLook), and its top height equals the column-0 plateau of the row plus its
   role terrace; no wall between a town lot and a land cell of equal height.
4. No cover: every house/church vertex x <= `x_limit(m) - HOUSE_GAP`; at the zoom-1 fit and at
   ZOOM_MAX with the target on the west pan bound, no projected house vertex lies inside a
   board cell's screen polygon.
5. Picking: `cell_at_screen` over a town cell returns OFF_BOARD.
6. Sim walk: a land enemy on a town map enters `state.enemies` exactly
   `ceil(walk_units / units_per_tick)` ticks after its spawn event; meanwhile it is in
   `town_walkers`, takes no damage, is not a target, the wave is not cleared; `walk_cells = 0`
   restores today's spawn tick exactly; sea enemies, flyers, flood and rift spawns are
   unaffected; a game with the same seed is deterministic.
7. Camera: land zoom-1 fit = land rect grown west by FIT_CELLS; pan bounds the same at zoom 1
   and below (a pinch from zoom 1 to 0.99 moves the target by less than 0.01 cell); one-front
   maps unchanged.
8. Night: the houses' ambient follows Lighting (LT-240's `set_light` test, ported).

Controls (one per behaviour group, revert the code, the test must fail): TownPlan street rule;
house x limit; `walk_cells` delay; zoom-independent bounds; town seams in `_add_seams`.

## 9. Prototype (throwaway) and screenshots

Prototype files on this branch, **not production, delete or ignore in the code slice**:
- `tools/proto/lt244_town_proto.gd`: plan + one vertex-coloured mesh (tiles, walls, houses,
  church, mock walkers = teal stand-ins for enemies);
- `tools/proto/lt244_probe.gd`: boots the game, adds the mesh, fits the camera variants,
  saves screenshots. Run:
  `godot --path . --resolution 1920x1080 -s tools/proto/lt244_probe.gd -- --mute --out=<dir>`.

The prototype differs from the recommendation: DEPTH 4 + HEATH 2, the cross lane at column -3,
houses only kept west of x = -0.05 (not `x_limit`), a separate mesh (§6 way 2), no route line
into the streets, walkers are static boxes, day only.

Screenshots (`docs/design/LT-244/`, day 1, paused, spit_01):
- `fit_town_0_0.png`: today's zoom-1 land fit; the town is only a sliver on the left.
- `fit_town_1_5.png`: fit grown 1.5 cells (recommended): street mouths and first houses.
- `fit_town_4_0.png`: whole town in the fit (-11.2% cell size).
- `overview_with_town.png`: the whole map plus the town.
- `close_transition.png`: zoom ~2.2 at the middle entries (rows 8 and 10): streets, mock
  walkers, lots, the church, the join with column 0.
- `close_north.png`: zoom ~2.2 at the north entry (row 3).

Not measured: frame time. The FPS counter in the shots (75 at the fit, 24 later) came from a
machine at load 4-5 with the game paused and is not a measurement; the town adds about 2300
triangles in one draw call. The code slice's verify compares frame time with the town on
and off.

## 10. Owner decisions (open)

1. **Как враги выходят из города?** Сейчас враг появляется прямо на краю поля.
   - **Б. Проход через город (Recommended)**: враг появляется в конце улицы и 3 клетки идёт
     по городу (2-6 секунд), башни его там не достают, потом выходит на поле там же, где сейчас.
     Плюс: видно, как враги выходят из улиц, и видно заранее, кто идёт. Поле и маршруты не
     меняются. Риск: ночь с сухопутной волной длиннее на несколько секунд, нужен один прогон
     в балансной лаборатории.
   - А. Только картинка: город и улицы нарисованы, враг по-прежнему возникает у входа на поле.
     Плюс: дёшево, баланс не трогаем. Риск: «выходят из улиц» видно слабо, враг просто
     появляется у края.
   - В. Город как часть поля: клетки города настоящие, башни стреляют по врагам в городе.
     Плюс: больше игрового пространства. Риск: дорого (карта переделывается и заново
     утверждается), сухопутная сторона становится легче (+8% пути под огнём), нужен новый баланс.
2. **Сколько города видно при обычном масштабе?**
   - **1,5 клетки (Recommended)**: видны выходы улиц и первый ряд домов, клетки поля мельче
     на 4,5%. Остальное прокруткой влево.
   - Весь город: виден целиком, но клетки поля мельче на 11%.
   - Ничего: клетки как сейчас, город видно только прокруткой влево; как враги выходят из
     улиц, при обычном масштабе не видно.
3. **Глубина города?**
   - **3 столбца домов + 1 столбец пустоши (Recommended)**: около 40 домов, путь по городу
     3 клетки (2-6 секунд).
   - 4 столбца (как на снимках прототипа): город солиднее, путь 4 клетки (2,5-8 секунд).
   - 2 столбца: путь короче (1-4 секунды), город скромнее, почти весь виден при 1,5 клетки.
4. **Как рисовать землю города?** (техническое, влияет на вид ночью)
   - **В текстуре поля (Recommended)**: ночью город темнеет так же, как поле, свет башен и
     туман переходят через границу, линия берега вдоль края поля исчезает. Риск: текстура поля
     больше примерно на 10%, правки в коде отрисовки поля.
   - Отдельной сеткой (как в прототипе): проще, текстура поля не меняется. Риск: ночью граница
     может стать заметной, остаётся тонкая тёмная линия вдоль края поля.

## 11. Out of scope

Town art beyond procedural houses (a painted town, Brushwork); townsfolk or ambient
animation; sea-side harbour; making the town playable (option C) unless the owner picks it;
balance changes other than the walk's lab check.
