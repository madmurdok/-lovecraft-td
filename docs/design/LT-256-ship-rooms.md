# LT-256: ship rooms in the real game (design)

Owner decisions this task carries out (do not re-ask): LT-225 §7 Q1 (ship rooms in this batch),
Q2 (`build_phase_seconds` 0 together with rooms), Q3 (Watch gallery pinned to the top floor by a
data field), LT-225 §10 price pick "×0.35: 20-60, все за $490 (Recommended)". LT-226 (cut-away
art) is out of scope.

Acceptance: the shipped game starts with rooms on at the picked prices, no day timer, the Watch
gallery drawn on the top floor; full gdUnit suite green; a screenshot of the base screen in the
real game (window launched with `-- --mute`).

## 1. The data switch

Exactly `tools/balance/variants/lt225_cost_35.json` applied over
`tools/balance/maps/rooms_v1.rooms.json` / `rooms_v1.crew.json` (the probe in §2 built it that
way), plus the gallery pin of §4.

| File | Change |
|---|---|
| `data/rooms.json` (new) | `tools/balance/maps/rooms_v1.rooms.json` (= `tests/fixtures/rooms_full.json`, `diff` empty) with costs: boathouse 20, shooting_range 30, lamp_shed 20, sigil_room 30, shrine 40, powder_store 40, watch_gallery 40, library 40, ritual_chamber 50, gun_yard 50, tillinghast_lab 50, observatory 60; keepers_quarters stays 0 (built in). `enabled: true`, `floors_base` 3, `floors_per_beam_level` 1 unchanged. Plus `"pin": "top"` on `watch_gallery` (§4). |
| `data/crew.json` | add the Initiates row after `coast_battery`: `"summoning_circle": { "name": "Initiates", "per_tower": 2, "hire": 30, "post": false }` (the only difference from `rooms_v1.crew.json`; without it the load fails "unknown crew kind"). |
| `data/economy.json` | `starting_gold` 1000 -> 300. |
| `data/waves.json` | `build_phase_seconds` 40 -> 0 (key kept, value 0 = no timer, LT-211 §6; keeps the file self-describing). |

Sum of bought rooms: 470 (code slice 2: the per-room prices above, which are the measured arm
`lt225_cost_35`, add up to 470; the "$490" in LT-225 §9/§10 and in the owner's option label is
an addition slip, the prices themselves are what was picked). Every tower is opened by some room (the loader's
`GameConfig._check_rooms`, `sim/config.gd:438`, already enforces it; the probe loaded clean).

## 2. Test inventory (probe, 2026-12-19)

Probe: throwaway worktree at 0984c3f with exactly the §1 switch (no pin), full suite once
(`scripts/test.sh`, `real 913 s, user 815 s, sys 37 s`, load 2.7). Result: 211 suites, 3262
cases, **126 failing cases in 25 suites** (gdUnit's "441 failures / 229 errors" counts
assertions). Golden replay/trace passed: they run on the frozen `tests/fixtures/golden_data/`,
not `data/` (LT-211 §8's "check first": no regen needed). The lab's Python tests
(`python3 -m unittest discover -s tools/balance/tests`) pass, 137/137: they use their own temp
data. Probe worktree removed.

Groups by cause (count = failing cases):

| Group | Cause | Cases | Suites (cases) |
|---|---|---|---|
| A | Towers / L3 branches locked behind rooms: `build`/`upgrade` returns LOCKED, the picker shows the lock instead of the tower price, bots save for rooms | 101 | tower_attack_visuals (23), bot_upgrade (23), side_panel (15), stats_panel (10), look_render (7), picker_overlay (6), sanity_tooltip (3), reserve_ui (3), visual_buildings (2), figure_order (2), strategy_table (2), sim_boundary `test_a_frame_driven_game_equals_direct_stepping` + `test_each_frame_pattern_equals_the_replay_of_its_own_command_log` (2), sim_determinism (1), tower_picker_groups (1), scene_game `test_picker_has_one_button_per_config_tower_with_name_and_cost` (1) |
| B | Hiring refused without the kind's room | 6 | crew_ui (3), crew_source_ui (3) |
| C | Rooms on reroutes the UI: a lighthouse click / the Crew button opens the base screen, not the old lighthouse / crew panel; the base screen exists | 6 | base_screen `test_the_screen_exists_only_with_rooms_on_and_starts_hidden`, `test_a_lighthouse_click_with_rooms_off_opens_the_old_panel` (2), lighthouse_ui (1), board_view (1), crew_ui `test_crew_view_hires_by_day_only...` (1), crew_source_ui `test_crew_panel_states_the_reserve_first_rule` (1) |
| D | No day timer: no countdown text, luck 1.0 on "Light the lamp", a loop that waits for the timer to start the night never gets one | 9 | scene_game 250/270/293/311 (4), relic `test_lamp_lit_at_once_on_the_real_day_gives_the_maximum_luck`, `test_the_real_day_lasts_forty_seconds` (2), sim_boundary `test_a_whole_game_runs_without_a_scene_tree` (1: `SimNoTreeLoop.run` on `res://data`, wave 0 at tick 40000), config_valid `test_waves`, `test_every_wave_is_well_formed` (2) |
| E | Pins of today's shipped values | 2 | config_valid `test_shipped_map_is_the_current_library_map_spit_01_and_gold_is_1000`, initiates `test_shipped_crew_json_is_unchanged` |
| F | Bot RUN lines change with rooms on (room keys, other gold) | 2 | crew_bot `test_crew_reserve_zero_run_lines_equal_crew_off`, lab_two_front `test_one_front_runs_have_no_front_key` |

Where they get their data (grep `load_dir|real_config()|v2_board_config` per suite):
`ConfigLoader.load_dir("res://data")` in their setup (tower_attack_visuals:16, look_render:19,
stats_panel:20, side_panel:19, picker_overlay:22, sanity_tooltip:17, reserve_ui:16,
figure_order:56, scene_game:15, crew_ui:30, crew_source_ui:32, lighthouse_ui:15,
board_view:23, tower_picker_groups:52, crew_bot:32, lab_two_front:289, base_screen:44);
`SimTestBase.real_config()` (`tests/sim_test_base.gd:21`, 26 files: bot_upgrade,
strategy_table, relic, sim_boundary, sim_determinism, lab_two_front, ... all passing today);
`GameFixture.v2_board_config()` (`tests/support/game_fixture.gd:51`, 4 files incl.
visual_buildings); `SimNoTreeLoop.run()` (`tests/sim_no_tree_loop.gd:15`).
`ConfigTestBase.make_dir()` copies only towers/enemies/waves/economy/sanity/map (no crew, no
rooms), so every config-loader suite built on it is already rooms off and passed.

## 3. Test rule

**Rule: a test whose subject is not rooms, the day timer or the shipped numbers runs on the
"open data" profile: `res://data` minus `rooms.json`, with `starting_gold` 1000,
`build_phase_seconds` 40 and no `summoning_circle` crew row, i.e. exactly the game as shipped
before LT-256.** Tests of rooms keep their fixtures (`rooms_full.json` + `crew_rooms.json`,
untouched). Tests that pin shipped values read `res://data` and are updated to the new values.

The profile is a static helper, `tests/support/open_data.gd` (`class_name OpenData`, extends
RefCounted, no gdUnit dependency so the `SimNoTreeLoop` MainLoop can use it):

- `static func roots() -> Dictionary`: every `GameConfig.section_files()` file of `res://data`
  parsed (optional files only when present), as `GameFixture.v2_board_config` does today, then
  `erase("rooms.json")`, `economy.json.starting_gold = 1000`,
  `waves.json.build_phase_seconds = 40`, `crew.json.crews.erase("summoning_circle")`.
  Patches by key, so every other balance edit of `data/` still reaches the tests, as today.
- `static func config() -> ConfigLoadResult`: `GameConfig.from_dicts(roots())`.
- `static func write_dir(dir: String) -> void`: the same files written into `dir`, for suites
  that copy then edit on disk (none of the failing ones need it; add only if one does).

Why this and not "unlock what you need":

| Option | Files touched | Risk |
|---|---|---|
| **Open-data profile (chosen)** | 1 new helper + 3 shared helpers (`real_config`, `v2_board_config`, `SimNoTreeLoop.run`) + ~17 suites with their own `load_dir("res://data")` line (one line each) + the D/E pins (config_valid, initiates, relic, scene_game) ≈ 22 files | Moved tests no longer exercise rooms; covered by the dedicated rooms suites and the new shipped-data smoke tests of §7. Zero behaviour change for the moved tests (the profile equals today's data), so slice 1 is provably safe. |
| Unlock in each test (buy rooms, call the night) | same ~22 files but ~110 tests each get a room-buying preamble, plus timer-driven loops rewritten | Visual / UI tests become coupled to the room graph and prices: every future price or `needs` change breaks unrelated tests; gold 300 runs out in setups that build 5 towers. |
| Move all ~100 files that load `res://data` | ~100 files | Large mechanical diff; leaves no passing test on the shipped data, so the shipped config is smoke-tested only by the new tests. |

Scope of the switch: the three shared helpers move all their users (26 + 4 + 1); suites with
their own loader move **only if they failed** in the probe. The ~60 other suites that load
`res://data` directly and passed stay on the shipped data: they are robust to rooms and act as
extra smoke of the shipped config.

Per group:
- A, B, C, F: switch the data source to `OpenData.config()` (shared helpers or the suite's own
  setup line). base_screen_test's `_start(rooms := false)` branch ("the shipped data (no
  rooms.json)", `tests/base_screen_test.gd:44`) becomes the open profile and its doc line says so.
- D: timer mechanics stay pinned on the profile (timer 40): scene_game 250/270/293/311 and
  relic 260/462 move to the profile; relic's two names say "a timed day" instead of "the real
  day". config_valid `test_waves` (242) and `test_every_wave_is_well_formed` (582) pin the
  shipped value: `build_phase_seconds` is 0 (no timer). `SimNoTreeLoop.run()` uses the profile
  (its loop has no `call_wave`, and builds a harpooner).
- E: config_valid 373 renamed `..._and_gold_is_300` and pins 300; initiates 195 renamed
  `test_shipped_crew_json_has_the_initiates_row` and pins the row (`post: false`, per_tower 2,
  hire 30), its doc line "Rooms off this release" removed.

Stale comments to update in the same pass (role: documentation only): "data/rooms.json is not
shipped" in `tests/room_sell_test.gd:4`, `rooms_core_test.gd:5`, `base_screen_test.gd:4`,
`initiates_test.gd:5`, `config_test_base.gd:137`, `sim/config.gd:24` ("optional; absent = rooms
off" stays true, add "shipped from LT-256"), `tools/balance/balance.py:53-55`,
`tools/balance/README.md:135-139`.

## 4. Watch gallery pin

**Data.** New optional room field `"pin"`, one value `"top"`; absent = no pin. Only a floor room
may have it. `data/rooms.json`: `"watch_gallery": {..., "pin": "top"}`. Fixtures and the lab copy
(`rooms_full.json`, `rooms_v1.rooms.json`) stay without it (the pin changes no number; tests add
it by edit).

**Parse** (`sim/defs/rooms_config.gd`): `ROOM_FIELDS` (:16) gains `"pin"`; consts
`PIN_TOP := "top"`, `PINS: PackedStringArray = [PIN_TOP]`; `Room.pin := ""` ("" = none,
presentation only, the sim never reads it); in `_parse_room` (:86-128): `opt_string` checked
against `PINS`; a pin on a non-floor room -> error at `rooms.<id>.pin` "only a floor room can be
pinned". The sim's floor index (`RoomSystem.room_slot`, lowest free index) is unchanged: the pin
is where the room is **drawn**, not a game rule (owner Q3: picture only).

**Base-screen ordering rule** (`ui/base_screen.gd`). Rows 1..`floor_slots()` are the unlocked
floors, bottom-up. Built rooms pinned `top` take the highest unlocked rows, from the top down,
in rooms.json order; every other built floor room fills rows from 1 upward in floor-index order
(today's rule); rows left between them show "+"; rows above `floor_slots()` stay locked
"locked: beam L<n>". Example, 4 slots, built Sigil room (index 1), Watch gallery (2), Library
(3): rows 1 Sigil, 2 Library, 3 "+", 4 Watch gallery. After a beam upgrade to 5 slots the
gallery moves to row 5 and row 4 becomes "+". `floors_used() <= floor_slots()` (sim invariant),
so pinned and unpinned rooms never collide.

Implementation: replace `_floor_rooms(built)` (:295-302) with `_floor_rows(built, slots) ->
PackedStringArray` of length `slots` ("" = free row); `_refresh_floors` (:305-343) reads
`rows[i]` for `i < slots` instead of `on_floors[i]`. `floor_ids` / `_on_floor_pressed`
(:490) keep working unchanged (they map row -> id). No room id literal in `ui/`.

## 5. Timer 0 effects

- **Luck.** `EconomySystem.early_night_luck` (`sim/core/systems/economy_system.gd:97`) already
  returns the room luck when `has_timer` is false (`simulation.gd:985` passes
  `director.has_timer()` and `_rooms.night_luck()`): 1.0 before the Shrine, 1.8 after. No code
  change; `no_day_timer_test` pins it on fixtures, §7 adds one shipped-data check.
- **Countdown UI.** `Hud.phase_text` (`ui/hud.gd:494-501`) already shows "Day N" without a
  countdown when `build_ticks_left` is 0 (LT-221); `_day_active` (:361) is false, so no per-second
  refresh. No change.
- **"Light the lamp" button** (`ui/hud.gd:353-355`): with no Shrine it would read "Light the lamp
  (luck ×1)". Change: the luck suffix only when `early_night_luck() > 1.0` (as `luck_label` at
  :356 already does). Design choice made here, copy only (§7 says why no owner question).
- **Call-night flow.** `WaveDirector` (`sim/core/wave_director.gd:36-59`): without a timer BUILD
  lasts until `call_wave`; unchanged. The base screen has no night button; the HUD's stays
  reachable (LT-223); the acceptance screenshot checks it.
- **Bot / lab.** The bot calls the night at once (`tools/bot/bot_strategies.gd:244`); unchanged.
  The lab's `baseline` (= `data/`) becomes rooms on, $300, no timer, i.e. what `lt225_cost_35`
  measured. Old variants without `files` now run rooms on too; their recorded results stay as
  history. Two lab edits: (1) new `tools/balance/maps/pre_rooms.crew.json` (today's
  `data/crew.json`) and variant `pre_rooms.json` = the 0.32 game (`files` crew.json ->
  pre_rooms.crew.json; patch `rooms.json.enabled` false, `starting_gold` 1000,
  `build_phase_seconds` 40), so a rooms-off reference stays one name away; (2) `lt225_ref300`
  ("rooms off, start $300, timer 40") gets the same crew file and `rooms.json.enabled` false and
  `build_phase_seconds` 40, else it silently measures rooms on. README rows updated.
  **Code slice 2 correction:** `enabled: false` with the old crew file does not load in Godot
  (`rooms.ritual_chamber.people.kind: unknown crew kind "summoning_circle"`: the loader
  validates a disabled rooms.json too; `balance.py --check` does not load in Godot, so it did
  not see it). Both variants instead drop the file: a `files` value `null` (new in
  `balance.py`: `_check_files` accepts it, `materialize` removes the file), i.e.
  `"rooms.json": null` + `crew.json` -> `pre_rooms.crew.json`, exactly the 0.32 data (checked:
  crew/economy/waves equal `9c29c9a:data/`, Godot loads rooms off, gold 1000/300, timer 40).

## 6. Edit map

**Slicing: two code slices, suite green after each.**

### Code slice 1: tests to the open profile (no behaviour change, `data/` untouched)

Mechanical (sonnet). On today's data the profile's patches are no-ops, so the full suite must
stay exactly as green as now.

1. New `tests/support/open_data.gd` (§3). Model: `GameFixture.v2_board_config`
   (`tests/support/game_fixture.gd:51-63`).
2. `tests/sim_test_base.gd:20-28` `real_config()`: load `OpenData.config()`; doc line "the open
   profile (res://data without rooms, LT-256)".
3. `tests/support/game_fixture.gd:51` `v2_board_config()`: start from `OpenData.roots()`.
4. `tests/sim_no_tree_loop.gd:15` `run()`: `OpenData.config()`. Check that
   `tests/golden_runs.gd` keeps passing `golden_data` (it calls `play`, not `run`).
5. Own loader line -> `OpenData.config()` in: tower_attack_visuals_test:16, look_render_test:19,
   stats_panel_test:20, side_panel_test:19, picker_overlay_test:22, sanity_tooltip_test:17,
   reserve_ui_test:16, figure_order_test:56, scene_game_test:15, crew_ui_test:30,
   crew_source_ui_test:32, lighthouse_ui_test:15, board_view_test:23,
   tower_picker_groups_test:52 (the 98 `load_dir(dir)` edits a copy: check its source dir too),
   crew_bot_test:32, lab_two_front_test:289, base_screen_test:44.
6. New pin test of the profile itself (§7 item 6).
7. Targeted runs: the touched suites only.

### Code slice 2: the switch

1. `data/rooms.json`, `data/crew.json`, `data/economy.json`, `data/waves.json` (§1).
2. `sim/defs/rooms_config.gd` pin field (§4).
3. `ui/base_screen.gd:295-343` floor rows (§4).
4. `ui/hud.gd:353-355` luck suffix (§5).
5. `tests/architecture_guard_test.gd:1739-1749` `_g19_ids`: add `["rooms.json", "rooms"]` so
   room ids join the G19 scan now that rooms ship (none in `scenes/`/`ui/` today, grep checked).
6. Pins: config_valid_test 240/373/580, initiates_test 195, relic_test 260/462 (rename to the
   profile), scene_game timer tests (already on the profile from slice 1, no edit unless names
   say "real").
7. Lab: `pre_rooms` variant + crew copy, `lt225_ref300`, README, balance.py comment (§5).
8. Stale comments (§3).
9. Screenshot of the base screen in the real game (`-- --mute`), Watch gallery on the top row.

Files to read for context: `docs/design/LT-211-base-building.md` §6-§8,
`docs/design/LT-225-rooms-balance.md` §0, §10, `sim/config.gd` `_check_rooms`/`rooms_on`,
`tests/no_day_timer_test.gd` (luck pins), `tests/base_screen_test.gd` (how rooms tests build a
Game).

Guards that apply: G19 (no content id literal in `scenes/`/`ui/`: the pin is data, ordering
reads `room.pin`); G16 / sim_boundary (presentation reads only the snapshot and config, writes
nothing); golden replay (must stay green without regen: `golden_data/` is frozen and the pin
adds no sim behaviour); `test_presentation_writes_no_sim_state_or_config`.

References checked and how (g-mesh does not index GDScript; all by grep): `rooms.json` /
`rooms_full` / `crew_rooms` users (grep over `*.gd`); `build_phase_seconds|has_timer|
build_ticks_left` in sim/ui/scenes/tools/io; `res://data|load_dir|real_config()|
v2_board_config` per failing suite; room-id literals in ui/scenes/sim/io (none);
`early_night_luck` (economy_system:97, simulation:985, hud:355); `rooms_on()` in ui/scenes
(hud:137, game.gd:144).

## 7. Behaviours the tests slice must pin

1. Shipped config (`res://data`): `rooms_on()` true; `starting_gold` 300;
   `build_phase_seconds` 0; each room's cost equals the §1 table and the bought rooms sum to
   470; Keeper's quarters is built in and free; crew has `summoning_circle` with `post` false.
2. Shipped-data game smoke (Game on `res://data`): the base screen exists; only the rifleman is
   buildable on day 1 (harpooner LOCKED); after buying the Boathouse ($20) the harpooner builds;
   the HUD phase line is "Day 1" with no countdown; "Light the lamp" starts the night with luck
   1.0 before the Shrine and 1.8 after Sigil room + Shrine; each annex side of the shipped map
   has a free band cell at the start.
3. Pin parse: `"pin": "top"` accepted on a floor room; rejected on an annex and a built-in room
   and for any other value (error path `rooms.<id>.pin`); `data/rooms.json`'s watch_gallery has
   it.
4. Base-screen rows: gallery built first still draws on the top unlocked row; other floors
   bottom-up in build order with "+" between; a beam upgrade moves the gallery to the new top
   row; with no pinned room the rows are exactly today's; clicking the gallery row selects it.
5. HUD: no "(luck ×1)" suffix at luck 1.0; suffix "×1.8" once the Shrine stands.
6. Open profile: `OpenData.config()` has `rooms_on()` false, gold 1000, timer 40, no
   summoning_circle crew, and every other file equal to `res://data` (e.g. towers.json costs).
7. G19 scans room ids (a planted `"watch_gallery"` literal in a ui file is caught, as the
   existing G19 self-test does for tower ids).
8. Lab: `pre_rooms` and `lt225_ref300` load and materialize rooms off (Python unittest).

Controls (6): revert the data switch (pins 1, 2 fail); revert `_floor_rows` to `_floor_rooms`
(4 fails); drop the pin parse check (3 fails); drop the HUD suffix condition (5 fails); remove
the rooms row from `_g19_ids` (7 fails); make `OpenData` keep rooms.json (6 fails).

## 8. Owner questions

None. The one new choice, hiding "(luck ×1)" on the night button when no luck applies, is copy
only, matches the existing luck label rule, and changes no number; recorded here.
