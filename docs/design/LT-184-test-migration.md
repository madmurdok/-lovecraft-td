# LT-184: test migration to the shipped small_s1 map (design, S4)

Commit 726043c replaced `data/map.json` (v1 square 24x14, one `S ... L` path) with the
generated `small_s1` map (v2, hex, 24x16, three entries `S`, rock `^`) and added flood
blocks to `data/waves.json` (waves 2, 3, 5; the entry Deep Ones of waves 2-3 removed).
Owner decision 2026-12-06: rewrite the suites for the new map. LT-198 will swap the map
again (two-front), so a test that can read its cells / route / numbers from the loaded map
does so ("read" style below); a literal stays only where the test pins shipped data on
purpose ("pin" style) or tests code that only exists for an old map type ("fixture" style).

## 0. Facts about the new map (read from `data/map.json`, computed)

- Coordinates are **axial** on hex: offset column `x` of row `y` is cell `(x - y/2, y)`.
  So the three `S` (offset columns 22/21/21 of rows 2/6/13) are cells `(21, 2)`, `(18, 6)`,
  `(15, 13)`, and `L` (row 8, column 2) is `(-2, 8)`. Every `for y in height: for x in width:
  Vector2i(x, y)` loop in a test walks a skewed set on hex; use `map.grid.cells()`.
- `map.path` and `map.routes` are empty on a v2 map; routes come from
  `map.route_provider()` / `sim.planned_routes()` (`entry_1..3`).
- `data/waves.json` names no `route`, so every group walks `entry_1` (see bug B1).
- Kinds: 197 buildable `.`, 58 `#` + 3 `S` + `L` path, 103 rock `^`, 22 water `~`.
  GDD says "~120 buildable"; the old map had 121.

## 1. Failing list (measured)

Each of the 180 suites run alone (`TEST_TIMEOUT=300`, one background script,
2026-12-07 00:23-01:03, load 13.9 -> 4.0, real 2416 s / user 1675 s):
**47 suites fail, 133 pass.** Per-suite table: scratchpad `LT-184/s4/summary.tsv`, failure
digest `LT-184/s4/digest.md`.

### Root cause 1 (24 of 47 suites): test maps inherit `version`/`grid` from the shipped file

Most suites build their own small map by editing a copy of `res://data`: they overwrite
`width`/`height`/`rows` and keep every other key. The old shipped map had no `version` and no
`grid`, so a test map was v1 square. Now it inherits `"version": 2, "grid": "hex"`: a square
fixture like `S##L` is parsed as a v2 hex map (other coordinates, other neighbours, no
"exactly one S" rule, route ids `entry_1` not `main`).

Experiment (throwaway worktree, not committed): erase `version`, `grid`, `two_front` after
writing the rows in the 11 helper sites below, then rerun all 180 suites (01:05-01:33, real
1683 s / user 1255 s). Result: **47 -> 23 failing, no newly failing suite.** Fixed by it
alone: barricade_board, barricade_commands, barricade_route, barricade_view, beam,
bot_barricade_policy, bot_exposure, bot_two_front, branch_effects, coast_battery,
flood_layer, hallucination, harpoon, occult_tower, resonator, sanity, searchlight,
silver_key, sim_combat, sim_rule_queries, summoning_circle, target_priority,
tower_targeting, upgrade_test. Results: scratchpad `LT-184/s4exp/`.

**Step 0 (one commit, before the three groups start; no group owns these files):** add to
`tests/config_test_base.gd`

```gdscript
## A test map owns every key of map.json: clears `root` (the shipped map's version, grid,
## two_front ...) and writes `rows` with their width/height, plus `extra` keys.
func own_map(root: Dictionary, rows: Array, extra := {}) -> void:
	root.clear()
	root.merge({"width": String(rows[0]).length(), "height": rows.size(), "rows": rows})
	root.merge(extra, true)
```

and call it at the 12 sites that replace rows:
`sim_test_base.gd` `_apply_edits`; `barricade_test_base.gd` `bconfig` (`extra`
`{"version": 2}` when `v2`); `flood_test_base.gd` `fload` (`{"version": 2}`);
`wave_test_base.gd`; `beam_test.gd`; `miss_test.gd`; `relic_test.gd`; `sanity_test.gd`;
`wave_mult_test.gd`; `map_def_test.gd` `_load_map` (only `width`/`height` overrides kept);
`board_v2_route_game_test.gd` (`{"version": 2}`); `route_plan_v2_test.gd` `_cfg`
(`{"version": 2}`; this site was not in the experiment, the suite still failed for exactly
this reason: its square fixture came out hex). Verify: the 24 suites above +
route_plan_v2 + the 11 edited files' other users pass. Effort: small (~40 lines).

### The 23 suites left after step 0

| suite | failing tests | what breaks | group |
|---|---|---|---|
| map_def | 9 | real-map v1 facts (24x14, 41-cell path, spawn (0,1)), v1 behaviours run on the real map, `grid` absent = square | A |
| square_grid | 2 | release 0.5.0 route numbers on the real map | A |
| route_source | 4 (+cascade) | real map has no `main` route; edits `waves[2].groups[1]` (wave 3 now has 1 group) | A |
| route_field_provider | 2 | "v1 square real map" | A |
| two_front_waves | 1 | "no-side wave on the v1 map plans main" uses the real map | A |
| board_v2_look | 1 | "v1 real map keeps the v1 colours, one spawn" | A |
| board_v2_route_game | 1 | "v1 game never has routes" uses the real map | A |
| route_plan_v2 | 6 | root cause 1 (fixed by step 0, verify only) | step 0 |
| sim_movement | 3 | leak ticks 1210 / 760, flyer length from the 40-cell path | B |
| bot_upgrade | 4 | `_cells` offset loop, `_window_score` reads `map.path` (empty), Euclid `_dist`; occult run (bug B1) | B |
| crew_bot | 1 | mundane bot run on the real data now ends in wave 3-4 | B |
| sim_determinism | 1 | `CIRCLE_CELL (4, 3)` no longer next to the route: no ally kill | B |
| flood_sim | 1 | `test_real_data_run_has_no_flood`: real data floods now | B |
| config_valid | 1 | `test_waves` pins `waves[1].groups[1]` = deep_one at 8 s (removed) | B |
| config_reject | 1 | edits `waves[1].groups[1].delay` (wave 2 has 1 group) | B |
| export_map | 2 | exporter base is `res://data/waves.json` (changed); two-front sides (bug B2) | B |
| board_view | 3 | square tile corners `Vector2(c) + 0.5`, square polygon of L | C |
| lighting | 1 | light at `Vector2(c) + (0.5, 0.5)` | C |
| lighthouse_ui | 1 | flare cover: lighthouse centre `Vector2(L) + 0.5`, corners `(0,0)..(w,h)` | C |
| overlay_panel | 3 | water cell `(0, 0)` is buildable now; `_cell_under_overlay` offset loop, x..x+1 extent | C |
| scene_game | 1 | water cell `(0, 0)` | C |
| side_panel | 2 | water `(0, 0)`; footer test: offset loop, `cell + 0.5` centre | C |
| map_mesh | 1 | `_square_map()` copies the real map's grid (now hex); 52 629 failure lines make the suite hit the 300 s timeout | C |

## 2. Per-suite rewrite

Sources: "data" = computed from `data/*.json` or the loaded config at test time;
"measure" = run the code once and pin the printed value (say so in a comment).

### Group A: old-map code paths and map loading (needs the v1 fixture)

Create `tests/support/v1_map.gd` (`class_name V1Map`): `const ROWS` = the old shipped rows
(`git show 726043c^:data/map.json`), `const W := 24, H := 14`, and
`static func write(dir)` / `static func root() -> Dictionary` that write / return that map
with no `version`/`grid`. Only group A uses it. This is the "fixture" style: these tests are
about the v1 square format, which the golden replay data (`tests/fixtures/golden_data`, a
v1 map) still exercises, not about the shipped map (owner question Q1).

- **map_def**: split. (a) `test_real_map_*` (loads, path walk, buildable cells): rewrite to
  the shipped v2 map, read style: version 2, grid hex, `entries.size()` = count of `S` in
  the rows, every entry reaches L (`route_provider().cells(id, [])` non-empty, ends at L),
  no route cell is buildable, `is_buildable` agrees with the row character for every
  `grid.cells()` cell. Drop the "GDD ~120 buildable" range (197 now; see §0) or replace it
  by "equals the count of `.`". (b) `test_grid_key_absent_loads_as_square`,
  `test_grid_key_square_loads`, `test_v1_real_map_state_is_unchanged_from_before_map_v2`,
  `test_v1_explicit_version_1_*`, `test_v1_entries_are_the_spawn_and_version_is_1`: run
  on `V1Map` (fixture style); `V1_PATH`, `V1_KIND_ROWS`, `V1_STATE_SHA` keep their values.
  The rejection tests (`test_rejects_*`, `test_v1_rejects_rock`, ...) pass after step 0.
- **square_grid** `test_ground_route_matches_the_release_0_5_0_numbers`,
  `test_flyer_route_..._0_5_0_numbers`: build the MapDef from `V1Map.root()`; numbers
  unchanged (fixture style; they pin square geometry).
- **route_source**: `test_v1_map_has_the_one_main_route`,
  `test_fixed_provider_returns_the_path_...`, the `alt`/`main` spawn tests and
  `test_unknown_route_id_falls_back_to_the_default_route`: load `V1Map` (plus their authored
  `alt` route) instead of the real map. `test_waves_route_known_id_loads`: read style, use
  `cfg.map.route_ids[0]`. `test_waves_route_error_names_the_wave_and_group`: pick the first
  wave with >= 2 groups from the parsed waves.json (data) instead of `[2]`.
- **route_field_provider** `test_field_on_a_v1_square_map_is_its_path`,
  `test_v1_map_provider_is_still_the_fixed_one`: `V1Map` instead of `real_config().map`.
- **two_front_waves** `test_no_side_wave_on_the_v1_map_plans_main`: write `V1Map` in the
  `load_edited` callback.
- **board_v2_look** `test_v1_real_map_keeps_the_v1_colours_and_the_one_spawn_inset`: load a
  dir with `V1Map`; rename "v1 map" (not "real").
- **board_v2_route_game** `test_v1_game_never_has_routes_by_day_or_night`: `_v1_config()`
  writes `V1Map`.

### Group B: simulation, bots and data on the shipped map

- **sim_movement** (read style): `test_cultist_on_real_map_leaks_...`: route =
  `cfg.map.route_provider().cells(cfg.map.route_ids[0], [])`, length
  `ground_length(cells.size())`, expected tick `expected_leak_tick(10, length, upt)`;
  assert `e.route.length == length` and the leak on exactly that tick, not before. Rename
  without "1210". `test_deep_one_pack_on_real_map_...`: same length; drop the literal
  `10 + 750`. `test_flyer_takes_straight_route_from_s_to_l`: `a = grid.centre(entry)`,
  `b = grid.centre(L)`, `length = roundi(a.distance_to(b) * UNITS_PER_CELL)` (the hex
  centre is not `cell + 0.5`; measured route length 619 919), compare with the ground
  route length from the provider, not `m.path`.
- **bot_upgrade**: `_cells` -> iterate `m.grid.cells()`; `_window_score` -> count
  `sim.planned_route_cells()` (or the provider's cells) instead of `cfg.map.path`;
  `_dist` -> `grid.centre(a).distance_to(grid.centre(b))`, or whatever distance
  `Placement` uses (check `tools/bot/bot_placement.gd`, match it). Then
  `test_best_cell_scores_only_path_cells_outside_the_dead_zone`, `test_an_elder_sign_...`
  should hold (measure). `test_the_lighthouse_is_tried_again_the_next_day`: the wave-1
  night now ends in a loss path or a different phase on the shipped data; measure once and
  give the sim enough lighthouse HP (edit economy in a `_fresh()` copy) so day 2 comes.
  `test_occult_run_line_metrics_are_consistent`: blocked by bug B1 (the occult bot builds
  nothing on the shipped waves); after B1's decision re-measure; if the shipped data stays
  route-less, run the bot on a copy with routes or with raised lighthouse HP.
- **crew_bot** `test_a_crew_reserve_hires_...`: the mundane bot now loses in wave 3-4
  (measured: seeds 1000-1002 survive 3 waves, HP lost 0/4/7/9), so no crew is ever hired;
  raise lighthouse HP in `_fresh()` (data edit, the test's subject is crew metrics, not
  balance). Measure that hires/posts/shots become > 0.
- **sim_determinism** `test_same_seed_with_a_summoning_circle_...`: replace
  `CIRCLE_CELL (4, 3)` by a buildable cell next to the `entry_1` route, read style: the
  free buildable `grid.cells()` cell with the most route cells within the circle's range
  (data); keep the assertions (>= 3 summons, an ally kill, identical runs).
- **flood_sim** `test_real_data_run_has_no_flood`: invert to
  `test_real_data_wave_2_floods_as_configured`: read wave 2's `flood` block from
  `cfg.waves` (volume 20, deep_ones 6, at_s 8 today) and assert the flood events of wave 2
  (risen cells count = volume, Deep Ones spawned = deep_ones, at tick `at_s` after the wave
  start) and that wave 1 has none. Read style.
- **config_valid** `test_waves` (pin style, it pins shipped data): wave 1 group 0 stays;
  replace the `groups[1]` deep_one check by wave 2: 1 group (cultist x12 / 2.2 s) and
  `flood {volume 20, deep_ones 6, at_s 8}`; wave 3: hybrid x6 + flood `{20, 5, 8}`
  (values from `data/waves.json`).
- **config_reject** `test_range_must_not_be_negative`: `waves[1].groups[1].delay` ->
  `waves[0].groups[1].delay` (wave 1 has two groups; data).
- **export_map**: `test_exporter_reproduces_the_shipped_files` and
  `test_two_front_export_reproduces_shipped_files_and_loads`: pending Q3 (recommended: pass
  `--waves` = a frozen copy of the pre-LT-184 `data/waves.json` in
  `tests/fixtures/export_base_waves.json`, so the lab map files stay byte-identical);
  the two-front half also needs bug B2 fixed or the test's base fixed as above (with the old
  base it loads).
- **route_plan_v2**: after step 0, verify; if anything is left (its `waves.json` edit
  indexes groups), fix it here.

### Group C: board, lighting and UI on hex

All read style: use `map.grid.centre(c)`, `grid.cells()`, `grid.bounds()`,
`view.cell_polygon(c)`; find a water cell as the first `grid.cells()` cell with
`kind_at == WATER` (there are 22, on the right edge).

- **board_view**: `test_the_inverse_holds_...`: instead of `Vector2(c) + (1e-3, 1e-3)` /
  `+ (0.999, 0.999)`, test the centre and points 90% of the way from the centre to each
  vertex of the cell's polygon in grid units (works for square and hex).
  `test_tower_lights_and_the_lighthouse_glow_sit_at_cell_centres_in_world`: expected
  `view.cell_to_world(grid.centre(c))` (hex centre y differs: measured 23.094 vs 20).
  `test_a_standalone_map_layer_draws_with_its_own_view`: expected
  `layer.view.cell_polygon(L)` against the grid's own corner list scaled by TILE, or drop
  the literal square and assert vertex count / centroid at the cell centre.
- **lighting** `test_one_light_per_tower_added_and_removed_with_it`: `grid.centre(c)`.
- **lighthouse_ui** `test_flare_cover_reaches_every_board_corner`: `c = grid.centre(L)`,
  corners from `grid.bounds()` (the code already does this; the test was square-only). The
  alt lighthouses: pick `grid.cells()` first / last cell, not `(0,0)` / `(w-1, h-1)`.
- **overlay_panel**: water from the map (above). `_cell_under_overlay`: iterate
  `grid.cells()`; the cell's screen x-extent is the min/max x of its polygon, not
  `x .. x+1`.
- **scene_game** `test_clicking_water_closes_open_panels_and_opens_nothing`: water from the map.
- **side_panel**: water from the map; footer test: lowest buildable cell = max
  `grid.centre(c).y` over buildable `grid.cells()`; ring bottom at
  `grid.centre(cell) + (0, range_cells)`.
- **map_mesh** `test_map_triangles_cover_the_old_per_polygon_path_on_square`:
  `_square_map()` must build a square map itself (`MapDef.parse` of a small square rows
  fixture, or `GridFactory` square with the real width/height), not copy `_config.map.grid`.
  Fix this suite first in the group: its 52 629 failure lines take > 300 s to report and
  were most of why the first full run timed out.

## 3. Suspected real problems (not test assumptions)

- **B1. Shipped waves use one of the three entries; the occult bot cannot play them.**
  `data/waves.json` has no `route` keys, so every group spawns at `entry_1`. The LT-184 lab
  measured `tools/balance/maps/small_s1*.waves.json`, whose groups alternate
  `entry_1/2/3`. A/B on the shipped data, bot defaults, 3 seeds (measured 01:35, load 3.4):
  occult on shipped waves: 1 wave survived, 10 HP lost in wave 1, 1 rifleman built,
  320 gold unspent, `reserve_peak` 0, every seed; the same data with routes added
  (`entry_<gi mod 3 + 1>`): 6 waves, 0 HP lost in waves 1-6, 2 elder signs + 2 readers.
  Mundane: 3 waves in both arms. So (a) the shipped game differs from what the owner's
  flood numbers were tuned on, and (b) something in the occult strategy fails when the
  whole wave walks one route (it calls the wave without building); needs a diagnosis task.
  Side note: mundane survives 7 waves in the lab but 3 here; the lab variants set the bot's
  `barricade_max` to 3, the shipped bot table has 0. Lab numbers are not default-bot
  numbers.
- **B2. The two-front exporter writes an invalid waves file from the current data.**
  `tools/mapgen/export_map.gd` auto-sides make a wave "sea" only when it has a deep_one
  group; waves 2, 3, 5 now carry a `flood` block and no deep_one group, so they become
  "land" and the loader rejects them ("a flood needs side \"sea\""). LT-198 exports from
  `data/waves.json`, so it would hit this. Rule fix: a wave with `flood` is sea.
- **B3 (harness, not game).** One failing suite (map_mesh) printing 52k failures runs over
  the 300 s per-run limit; in a full-suite run it eats the global timeout.

## 4. Owner questions (plain words, for the form)

- **Q1. Tests of the old map format.** About 20 tests check the old map format itself (the
  square map with one hand-drawn path: how it loads, its single route "main", its colours,
  the exact enemy positions from release 0.5.0). The game no longer ships such a map, but
  the frozen data of the replay safety test still is one, so that code still runs.
  Options: keep these tests on a copy of the old map stored inside the tests (Recommended:
  the old-format code stays checked; cost: one small fixture file) / delete them (less
  test code; risk: a later change breaks old-format loading and the replay test is the
  only, harder to read, alarm).
- **Q2. Where enemies come from (B1).** Today every enemy of every wave comes out of the
  same one of the three sea entrances; the lab that set the flood numbers spread groups over
  all three. Options: add entrances to the waves the way the lab did (Recommended: the game
  plays as measured; occult bot then survives ~6 waves, not 1) / keep one entrance (the
  other two are scenery; the flood numbers were tuned on a different game).
- **Q3. Lab map files vs the new waves.** A test checks that the map exporter reproduces
  the lab's saved map files byte for byte; those were made from the old wave list. Options:
  the test feeds the exporter a frozen copy of the old wave list (Recommended: lab files and
  past lab results stay comparable) / regenerate the lab files from the new waves (they then
  include the floods; older lab reports no longer match the files).

## 5. Work split (no file in common; step 0 lands first)

| group | suites | files touched | effort |
|---|---|---|---|
| A: old-format + loading | map_def, square_grid, route_source, route_field_provider, two_front_waves, board_v2_look, board_v2_route_game | those 7 `tests/*_test.gd` + new `tests/support/v1_map.gd` | ~20 tests, mostly mechanical once `V1Map` exists |
| B: sim, bots, data | sim_movement, bot_upgrade, crew_bot, sim_determinism, flood_sim, config_valid, config_reject, export_map (+ route_plan_v2 verify) | those 9 suite files + `tests/fixtures/export_base_waves.json` | ~14 tests; 3-4 need one measurement each; bot_upgrade occult and export_map wait on Q2/Q3/B1/B2 |
| C: board/UI on hex | board_view, lighting, lighthouse_ui, overlay_panel, scene_game, side_panel, map_mesh | those 7 suite files | ~12 tests, geometry; each needs a game window-free headless run only |

Shared-helper rule: no group edits `config_test_base.gd`, `sim_test_base.gd` or any
`*_test_base.gd` (step 0 owns them). A group that wants a "water cell" / "cells near the
route" helper writes it inside its own suite file.

Out of scope, follow-up for LT-198: 37 suites that pass today iterate
`for y in height: for x in width` (offset) cells and work on hex only because some of
those cells happen to be buildable; list: `grep -rlE "for y in (range\()?[a-z_.]*\.height" tests`.

## 6. Owner decisions (2026-12-07)

- Q2 / B1 routes: "Раскидать по 3 входам, как в лабе (Recommended)" -> shipped waves get the
  lab's `route` keys (entry_1..3, as in `tools/balance/maps/small_s1*.waves.json`).
- B1 occult bot: "Новая задача в бэклог (Recommended)" -> backlog task (bot does not spend
  when one route carries the whole wave).
- Q1 old-format tests: "Удалить их" -> delete the tests whose subject is the v1 map format
  (no `V1Map` fixture); group A only rewrites the real-map tests to v2.
- Q3 lab files: "Пересобрать файлы лаборатории" -> the exporter test reproduces lab files
  regenerated from the new waves; no frozen waves fixture.
- B2 exporter auto-side: fixed in LT-184 (a wave with `flood` is sea).
