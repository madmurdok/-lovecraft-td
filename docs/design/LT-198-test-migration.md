# LT-198: test migration to the shipped two-front map (design, S9)

Commit ff4bf5f shipped `two_front_s1` as `data/map.json` (57x18 hex, `two_front: true`, routes
`land_1, land_2, sea_1, sea_2`, L on the rock spine at column 28), waves with `side` on every
wave (`L L S L S S L S L S`), rifts on the five land waves (hybrids 3/3/6/14/22), floods on
waves 3 and 5 (wave 2's flood removed), wave 10 = 30 hybrids, no group `route` keys,
`fronts` on `deep_one` (sea) and `shoggoth` (land), and `starting_gold` 600 (provisional: the
lab is measuring it; the owner may pick another number). The same commit added
`own_map_in` (§5 T1 of the design note): a test map's waves lose `side` and `rift`.

Method as LT-184 (`docs/design/LT-184-test-migration.md`): read every failing test and its
first error, sort by the real cause, rewrite in "read" style (numbers, cells, routes from
the loaded data) unless the test pins shipped data on purpose ("pin" style, owner-decided
values only) or its subject is one-front behaviour (then it runs on a one-front map).

## 1. Failing list (measured, S8)

180 suites each run alone at ff4bf5f: **18 suites, 39 tests fail**, no timeouts. Logs:
scratchpad `LT-198/s8/logs/`, list `LT-198/s8/failing.md`.

S8 sorted 12 tests as "gold 300 -> 600". Only 3 are. The other 9 (bot_upgrade 7,
strategy_table 2) fail because the bot plays a two-front map differently by design (LT-205,
`tools/bot/bot_strategies.gd:fronts_ready`: on a two-front map *each* side needs
`build_first` towers before oil, lighthouse and upgrades), not because of gold: every one of
those tests sets `sim.state.gold` itself.

## 2. Causes

| # | cause | tests | fix style |
|---|---|---|---|
| C1 | shipped-number pin: `starting_gold` 300 | 3 | read from `data/economy.json` |
| C2 | bot unit tests assume a one-front map (LT-205 per-front `build_first`; the two-front RUN line adds the six front keys) | 9 | run on a one-front map (step 0) |
| C3 | shipped data shape: sides, rifts, no routes, fronts, flood moved from wave 2 to 3 | 12 | read from data / rewrite the assumption |
| C4 | test-owned map built by `load_json_edit(MAP, merge ...)`, which keeps the shipped `two_front: true` and the shipped `side`s | 6 | `own_map_in` |
| C5 | test-owned rift spawns a `deep_one` on a land wave; `deep_one` now has `fronts: ["sea"]` | 1 | the test clears that enemy's `fronts` in its own copy |
| C6 | hard-coded cells on the shipped map | 1 | test-owned map (`tconfig`) |
| C7 | view tests assume zoom 1 shows the whole map; on a two-front map zoom 1 fits one front (LT-194 `FrontView.fit_rect`), so cells picked by grid order or offset loops can be off screen | 6 | pick on-screen cells / one-front config / tolerance |
| C8 | **real HUD bug**: the top bar overflows at 1280x720 (§4 P1) | 1 | production fix, test unchanged |

C1 3 + C2 9 + C3 12 + C4 6 + C5 1 + C6 1 + C7 6 + C8 1 = 39.

Every "on a base object of type Nil" error in the list is a config the loader **correctly**
rejected (the reason is printed just above it in the log: "shoggoth has no front sea",
"spine column 2 must be ^", "the map has one front; remove side", "deep_one has no front
land"). None is a sim crash.

## 3. Per-test rewrite

### Step 0 (one commit, lands before the groups; no group edits it)

Add to `tests/config_test_base.gd`:

```gdscript
const ONE_FRONT_MAP := "res://tools/balance/maps/small_s1.map.json"

## A one-front config dir: the LT-184 lab map small_s1 (24x16 hex, entries entry_1..3)
## over `dir`'s data, waves without side/rift (own_map_in) and without routes (load_edited),
## so every group walks entry_1. For tests whose subject is one-front behaviour.
func one_front_in(dir: String) -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ONE_FRONT_MAP))
	own_map_in(dir, m["rows"], {"version": 2, "grid": "hex"})
```

Users: bot_upgrade, strategy_table, bot_exposure, lab_two_front (group B), board_two_front
(group C). Only the map file is read, so it does not depend on Q1 (small_s1.waves.json).
Verify: one suite that uses it passes; no existing caller changes.

### Group A: loader, data and sim suites (7 suites, 13 tests)

| suite / test | cause | first error | fix |
|---|---|---|---|
| config_valid `test_economy_fields` | C1 | 300 vs 600 (:34) | compare `starting_gold` with `parsed_roots()["economy.json"]["starting_gold"]`; keep the other literals (unchanged data) |
| config_valid `test_custom_dir_is_read_via_user_and_absolute_paths` | C1 | 300 vs 600 (:340) | "real data untouched": equals the raw JSON value and is not 999 |
| config_valid `test_waves` | C3 | route "entry_1" vs "" (:236); wave 2 flood Nil (:247) | rewrite as a pin of the owner's decisions (LT-198 §8): `side` of the 10 waves = `L L S L S S L S L S`; every group `route` empty; `rift != null` exactly on land waves, wave 9 rift hybrids 22; `flood` only on waves 3 and 5 (keep the wave 3 flood numbers 20/5/8 s); wave 2 = 12 cultists, no flood; wave 10 group 0 = hybrid x30 interval 2 |
| tower_placement `test_starting_gold_is_the_gdd_value_and_comes_from_config` | C1 | 300 vs 600 (:26) | drop the literal; `starting_gold` equals the raw `data/economy.json` value and `state.gold` equals it. Rename without "gdd_value" (GDD sync is step G of the design note) |
| map_def `test_v1_rejects_rock` | C4 | expected "^" error, got two_front errors | `load_edited(own_map_in(dir, ["S#^L"], {"version": 1}))` |
| map_def `test_v2_map_loads_through_the_config_loader` | C4 | spine errors, config Nil (:346) | `own_map_in(dir, rows, {"version": 2})` instead of `merge` |
| map_def `test_v2_route_ids_are_accepted_as_wave_group_routes`, `test_v2_map_has_no_main_route_for_wave_groups` | C4 | spine errors | same, in `_load_v2_with_group_route` (route edit after `own_map_in`) |
| two_front_waves `test_side_parses_and_absent_side_is_empty` | C3 | side "land" vs "" (:298) | the "absent side" config is a test map with a side-less wave (`fload(STRAIGHT, [wave(...)])`), not the shipped data |
| two_front_waves `test_x3_side_on_the_v1_map` | C4 | config loaded (:383) | `own_map_in(dir, <v1 rows>)` then write `side` on wave 0 |
| flood_sim `test_real_data_wave_2_floods_as_configured` | C3 | `at_s` on Nil (:406) | read the first wave with a `flood` from the config (today wave 3), end the earlier nights with `debug_end_night`, assert that wave's flood events and number; assert waves before it have no flood. Rename "first_flood_wave" |
| rift_spawn `test_timeline_open_spawns_and_close` | C5 | "deep_one has no front land" | `_cfg`'s `fn` also erases `fronts` of `deep_one` in the copy (the test needs a pack type in a rift; the fronts rule is tested in two_front_waves) |
| tower_targeting `test_same_seed_and_commands_give_identical_event_logs_with_towers` | C6 | no SHOT (:256) | `_scenario` on `tconfig()` (the suite's own map), towers on `TOWER` and one more buildable cell next to the route; keep the scripted spawns |

### Group B: bots, lab harness, exporter (5 suites, 19 tests)

| suite / test | cause | first error | fix |
|---|---|---|---|
| bot_upgrade `after_five_towers_the_cheapest_upgrade_is_bought` | C2 | idx 7 vs 5 (:368) | one-front config (`one_front_in`) for `_sim`, `_strat`, `_bot`, `_oil_topup` in the failing tests only (a `_one()` config held by the suite; the passing tests keep `real_config()`) |
| bot_upgrade `upgrades_off_keeps_building_and_never_upgrades` | C2 | 9 vs 7 entries | same |
| bot_upgrade `run_lines_carry_upgrade_keys_only_with_upgrades_on` | C2 | extra key `centre_kills` | same (`_bot` with the one-front config); the front keys are lab_two_front's subject |
| bot_upgrade `day_tops_the_oil_up_after_the_first_towers` | C2 | 10 builds vs 5 (:630) | same |
| bot_upgrade `bot_buys_lighthouse_levels_when_no_tower_upgrade_is_cheaper` | C2 | level 0 vs 2 (:738) | same (`_five_l3_rifles` on the one-front config) |
| bot_upgrade `a_refused_lighthouse_buy_is_not_retried_the_same_day`, `the_lighthouse_is_tried_again_the_next_day` | C2 | 0 lighthouse calls | same (`_counting_five_l3` on the one-front config; the day-2 night must still end in BUILD on that map, check it) |
| strategy_table `build_first_from_the_table_decides_when_upgrades_start` | C2 | `[0,0,0,0]` vs `[1,0]` | one-front config for `_sim`/`_strat` in this test |
| strategy_table `bot_strategies_flag_plays_the_file_and_its_tunables` | C2 | same | same for its behaviour part (`_sim`, and `_cfg` of the harness objects) |
| bot_exposure `one_route_map_score_equals_the_union_count_per_cell`, `one_route_map_best_cell_is_the_union_rules_cell_for_every_tower` | C3 | 2 planned routes vs 1 (:133) | `_one_route_sim` on `one_front_in` (route-less waves: one planned route) |
| bot_exposure `two_routes_count_a_shared_trunk_once_per_route` | C3 | "the map has one front; remove side" | `_two_route_waves` erases `side` and `rift` from its raw copy (it writes the waves after `own_map_in`, so the strip did not reach it) |
| lab_two_front `rift_base_sums_the_config_spawns_of_the_wave`, `is_centre_includes_exactly_r_and_reads_r_once`, `tower_centre_reads_the_snapshot`, `two_front_run_has_the_six_keys` | C3 | lab file rejected: "shoggoth has no front sea" | `_two_front()` = `real_config()` (the shipped map *is* two_front_s1, byte-identical); `_rift_base` expectations read `res://data/waves.json` |
| lab_two_front `one_front_runs_have_no_front_key` | C3 | v1 arm (= real data) has the keys | the "v1 data" arm goes (the v1 map format is not shipped; owner LT-184 Q1 deleted v1-format tests); the one-front arm uses `one_front_in` (or `_map_config("small_s1")`, unchanged) |
| export_map `exporter_reproduces_the_shipped_files` | C3 + P2 | small_s1.waves.json differs (:116) | fix P2 in the exporter, then per Q1 |
| export_map `two_front_export_reproduces_shipped_files_and_loads` | C3 | lab file differs; all-sea export rejected (`map` on Nil :284) | per Q1 |

### Group C: board and UI (6 suites, 7 tests)

| suite / test | cause | first error | fix |
|---|---|---|---|
| board_two_front `front_button_is_hidden_on_a_one_front_map` | C7 | front_side -1 vs 0 (:466) | not a bug: the shipped map is two-front, so the button shows. Start on `load_edited(one_front_in)` |
| board_view `world_rect_is_the_same_in_a_1200x675_and_a_1920x1080_viewport` | C7 | camera does not enclose the map (:176) | the subject (same world rect at both sizes) stays; the enclose check becomes "visible rect encloses the projected `FrontView.fit_rect` of the active side" (zoom 1 fits one front by design) |
| picker_overlay `picker_sits_inside_the_overlay_rect` | C7 | picker not open at (21, 17) (:97) | `_buildable(y)` is an offset x/y loop (§5 cause 4 of the design note) and its cell is off screen on the 57-wide map: pick per row the free buildable cell (from `grid.cells()`) whose centre is in the play area left of the panel and picks back to itself (the `_water_cell` rule of side_panel); skip rows with none, assert at least a few rows were tried |
| side_panel `elder_sign_hides_the_switch_at_every_level` | C7 | switch title hidden (:542) for the 4th tower | `_buildable_cell` takes `grid.cells()` order; the 4th cell is off screen, the click opens nothing. Same on-screen rule as above |
| side_panel `the_footer_covers_the_strip_below_the_board` | C7 | panel not open (:757), ring bottom 492 < 608 (:762) | candidate cells restricted to on-screen ones (same rule); then measure whether the best ring still reaches the footer at zoom 1 on the land front. If no cell's ring reaches it, say so in the report (do not weaken the assertion silently) |
| board_b2_game `the_live_board_subviewport_has_no_more_px_than_the_flat_board` | C7 / P4 | 2940x884 vs 2 596 793 px at 1600x900 (:113) | measure first (P4): print `logical_px` and the exact logical size; if the excess (~0.01%) is the `ceili` in `logical_px`, the bound in the test includes that rounding (one px of `logical` per side times `s`); else report P4 as a bug |
| ui_polish `hud_groups_fit_1280x720_with_buyout_and_luck_shown` | C8 | bar end 1249 (base) vs 1191..1200; 1332 > 1280 screen px (:70, :73) | test unchanged; fix P1 (Q2) |

## 4. Suspected real problems (not test assumptions)

- **P1. The HUD bar overflows at 1280x720 on the shipped map.** `ui/hud.gd` (`front_button`
  built in the bar at line 151, shown in `refresh` at line 316, LT-194): on a two-front map
  the front button is always visible. With the madness buyout button and the night luck
  label also shown (the widest bar, which ui_polish checks), the bar ends at 1249 base px of
  1200; on a 1280x720 window the buyout button's right part is 52 px off screen. Before
  LT-198 the shipped map was one-front, so the widest state never included the front
  button. Not a test assumption: the test checks exactly the shipped game's worst case.
- **P2. The one-front exporter writes an invalid waves file from today's data.**
  `tools/mapgen/export_map.gd:_main` (one-front branch) calls `cycle_routes`, which adds
  `route` but keeps the base waves' `side` and `rift`. The base is `res://data/waves.json`,
  which now has both, so `--preset small` writes a file the loader rejects ("the map has one
  front; remove side"). Fix: `cycle_routes` erases `side` and `rift` of each wave (one line
  each). Control: revert it, export_map's small test fails.
- **P3. Every two-front lab waves file is now rejected.** All 7
  `tools/balance/maps/two_front_s1*.waves.json` put a shoggoth on a sea wave (waves 9/10,
  and 7 in all-sea) or a Deep One on a land wave (`_late`, wave 2); with the shipped
  `fronts` (D6) the loader rejects them. So the LT-196/197 lab variants that name them
  (`lt196_two_front*`, `lt197_*`) can no longer run. The current gold lab (`lt198_*`) uses
  `data/` and is not affected. Q1.
- **P4 (minor, measure first).** `scenes/board/board_3d.gd:_resize` sizes the SubViewport
  from `logical_px` (rounded up with `ceili`) times a scale computed from the unrounded map
  size, so on the wide map it may shade ~0.01% more pixels than the flat board. Not visible
  to the player; group C decides from the printed numbers.

Not bugs: tower_targeting's empty event log (towers on hard-coded cells of the old map, no
enemy in range); board_two_front's visible front button (the shipped map is two-front);
every "Nil" read (§2).

## 5. Owner questions (plain words, for the form)

- **Q1. Old two-front lab files.** The balance lab keeps saved maps and wave lists of past
  experiments (LT-196/197: the two-front map with all waves from the sea, with late sea
  waves, with other rift sizes). The new rule "a shoggoth only comes by land, a Deep One
  only by sea" makes all 7 of those wave lists invalid: the game refuses to load them, so
  those old experiments cannot be re-run. One test also checks that the map exporter
  reproduces these saved files byte for byte. Options:
  - Rebuild the main lab files from the new waves, keep the rest as history (Recommended):
    `two_front_s1.waves.json` and `small_s1.waves.json` are regenerated from today's
    waves (as decided for LT-184 Q3), the exporter test checks those two, and drops its
    "all waves from the sea" step (that variant cannot be valid any more: waves 7 and 9
    carry a shoggoth). The other 6 old files stay untouched as a record. Benefit: the test
    matches what ships, the record of past runs is kept. Risk: the 6 old experiments fail
    with a clear load error if someone re-runs them.
  - Rebuild all of them: every old file is regenerated under the new rule (shoggoths moved
    or removed). Benefit: every lab variant runs. Risk: their numbers no longer match the
    LT-196/197 reports, so the record is lost anyway; more work.
  - Delete the 6 invalid old files and their lab variants. Benefit: nothing broken lies
    around. Risk: the past experiments' inputs are gone.
- **Q2. The top bar does not fit at 1280x720 (P1).** On the new map the "◀ Land front"
  button is always in the top bar. In the widest case (a madness night with the "buy your
  way out" button and the luck label) the bar is about 50 px wider than a 1280x720 window,
  so the right end of the buyout button is cut off. Options:
  - Fix it in LT-198 (Recommended): a small layout change in the HUD (e.g. a shorter front
    label such as "◀ Land", or the front button moved next to the phase label), checked by
    the existing test. Benefit: the release ships without a cut-off button. Risk: one
    more small UI change in this task; the label wording changes.
  - Backlog task: ship as is and fix later. Benefit: LT-198 stays tests-only. Risk: the
    release gate has one failing test (or it is skipped with a note), and players on
    small windows see the buyout button cut off during madness.

## 6. Work split (no file in common; step 0 lands first)

| group | suites | files touched | brief |
|---|---|---|---|
| step 0 | none failing (helper) | `tests/config_test_base.gd` | add `one_front_in(dir)` (§3); verify with one user suite |
| A: loader, data, sim | config_valid, tower_placement, map_def, two_front_waves, flood_sim, rift_spawn, tower_targeting | those 7 `tests/*_test.gd` | 13 tests, mechanical; gold read from `data/economy.json`, never 600; `test_waves` pins the owner's §8 decisions |
| B: bots, lab, exporter | bot_upgrade, strategy_table, bot_exposure, lab_two_front, export_map | those 5 suite files, `tools/mapgen/export_map.gd` (P2), `tools/balance/maps/{small_s1,two_front_s1}.waves.json` (Q1; plus deletions if Q1 = delete) | 19 tests; one-front config for the one-front bot tests; P2 fix with its control; do not touch `data/` or `tools/balance/variants/lt198_*` (the gold lab may be running) |
| C: board and UI | board_two_front, board_view, picker_overlay, side_panel, ui_polish, board_b2_game | those 6 suite files, `ui/hud.gd` (only if Q2 = fix) | 7 tests; on-screen cell pickers; P4 measured before deciding; P1 fix with its control (revert it, ui_polish fails) |

Shared-helper rule: no group edits `config_test_base.gd`, `sim_test_base.gd` or any other
`*_test_base.gd`; a helper a group needs (on-screen cell, one-front `_one()` config) lives in
its own suite file. Groups A and C wait only on step 0; B waits on step 0 and Q1, C's
ui_polish on Q2.

Run per group: only its suites (`scripts/test.sh tests/<file>_test.gd ...`), in one
background script; bot_upgrade alone took 680 s under load in S8. Any game window opened
for a check: `-- --mute`. The full suite runs once at batch end.

Out of scope (follow-up, as LT-184 §5): the offset-cell loops (`for y in height: for x in
width`) in suites that still pass; picker_overlay lines 218-219 is one of them, untouched by
its failing test.

## 7. Owner decisions (2026-12-07)

- Q1 lab files: "Пересобрать все" - regenerate every `tools/balance/maps/two_front_s1*.waves.json` (and `small_s1.waves.json`) under the fronts rule (shoggoth land only, Deep One sea only: move the shoggoth/Deep One groups to a valid side or remove them, saying which in the commit), so every lab variant loads again. The exporter test checks the regenerated files; the "all from the sea" variant is rebuilt valid, not dropped. Their numbers no longer match the LT-196/197 reports; say so in a one-line note next to them.
- Q2 HUD: "Починить в LT-198 (Recommended)" - group C fixes P1 in `ui/hud.gd`, control: revert it, ui_polish fails.
