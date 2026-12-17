# LT-220 edit map: rooms core (LT-211 §11 task 1)

Refresh of `docs/design/LT-211-base-building.md` §10 for task 1 only, on branch
`feat/LT-220-rooms-core` (from `release-0.30.0`, tip `7a02bce`). The §10 line numbers were taken
on `release-0.25.0`; every site below was re-located here (file:line now). Docs only.

Task 1 scope (from §11): `data/rooms.json` parser, `RoomSystem`, `build_room` for floors and
annexes (the §2 cell rule), dawn arrivals, tower and branch locks, hiring only with the room.
Exit: with rooms.json absent the golden replay and trace are byte-identical, and a sim test sees
the Harpooner refused (`LOCKED`) before the Boathouse and built after it, with the Boathouse on
the nearest free sea-side band cell.

Not task 1 (left in §10 for later tasks): day timer and Shrine luck (`call_wave`,
`EconomySystem.early_night_luck`, `WaveDirector.tick` / `_begin_build`: task 2), Initiates and
`post: false` (`CrewConfig._parse_kind`, `CrewSystem.can_deploy`: task 3), every UI file
(task 4), bot and lab (task 6), `data/economy.json` start gold (task 7).

## 1. What changed since 0.25.0 in the task-1 files

`git log v0.25.0..HEAD` per file:

| file | commits since v0.25.0 | effect on task 1 |
|---|---|---|
| `sim/config.gd` | none | lines moved only relative to the old note's numbers (see §2) |
| `sim/core/sim_state.gd` | none | now 84 lines; fields end with the `rift_*` block (79-83) |
| `sim/core/simulation.gd` | LT-244 (986b363, 794feb2), LT-247 (339638c) | +4 to +11 lines shift; new `spawn_enemy(..., walk)`, `flood_preview_if_barricade`, `_add_town_walkers`. No behaviour change in build / upgrade / hire / dawn |
| `sim/core/systems/crew_system.gd` | none | same lines as 0.25.0 |
| `sim/core/systems/sanity_system.gd` | LT-209 (e0f1a52) | horror drain radius only; `change_reserve` unchanged at 153 |
| `sim/defs/crew_config.gd` | none | (task 3) |
| `sim/api/command_table.gd`, `sim_event.gd`, `command_result.gd` | none | |
| `sim/view/sim_reader.gd` | LT-247 | +`flood_preview_if_barricade` query |
| `sim/view/sim_snapshot.gd` | LT-244 | +`town_walkers` |
| `sim/core/wave_director.gd` | LT-244 | not task 1; LT-218 did **not** touch the day timer (confirmed: no LT-218 commit on this file) |

LT-210 band cells: already on `v0.25.0` (e17bc37 map format v3, 63d9596 spit preset,
0d2cfce ships `spit_01` as `data/map.json`); the old note was written before they merged.
LT-213/LT-252 (painted buildings) and LT-251 (post halo) touched only view/art files: nothing in
`sim/`.

## 2. Edit sites, re-located

### Config

| site | 0.25.0 (§10) | now | change |
|---|---|---|---|
| `sim/config.gd` file consts | 22-36 | consts 16-23, vars 25-36 | `const ROOMS_FILE := "rooms.json"` (optional), `var rooms: RoomsConfig` |
| `GameConfig._sections` | near 148 | 108-118 | append `[ROOMS_FILE, _parse_rooms, false]` **last** (after barricades, so older files keep their error order); `io/config_loader.gd:19` and every test helper iterate `section_files()`, so the row is picked up with no other edit |
| `_parse_crew` (pattern to copy) | - | 186-191 | `_parse_rooms` parses, then cross-checks against towers (via `ctx["towers_reader"]`, set in `_parse_towers` 150) and crew |
| `crew_on` | 197-206 | 205-208 | add `rooms_on()` = `rooms != null and rooms.enabled` next to it (`barricades_on` 201 is the same shape) |
| `_check_crew` (pattern) | - | 396-410 | `_check_rooms`: `people.kind` is a crew kind (only when crew is on? see §5 note c), `opens` targets name a tower / an existing branch (`TowerDef.BRANCH_IDS` = `["a","b"]`, `sim/defs/tower_def.gd:12`), no `needs` cycle, every tower open at start or opened by some room |
| new `sim/defs/rooms_config.gd` | - | - | schema as §10. G17 (`tests/architecture_guard_test.gd:553`): `sim/defs` may import only `sim/kernel`, `sim/grid`, `sim/core/traits` |

Tower ids (for `opens`): `rifleman, harpooner, elder_sign, necronomicon_reader, dynamite_crew,
coast_battery, searchlight, resonator, silver_key, summoning_circle` (`data/towers.json`).

### State and the new system

| site | 0.25.0 | now | change |
|---|---|---|---|
| `sim/core/sim_state.gd` | 32-66 | 5-83 (crew at 32) | append `var rooms: Dictionary[String, Variant]` (id -> floor index int or annex Vector2i); empty when rooms are off. **Every** SimState field must have a row in `G4B_OWNERS` (`tests/architecture_guard_test.gd:981`, size check at 1201): add `"rooms": ["core/systems/room_system.gd"]` |
| new `sim/core/systems/room_system.gd` | - | - | `can_build_room` / `build_room`, `locked(target)`, `can_hire_kind(kind)`, `on_dawn()` (arrivals), slot rule. Created in `Simulation._init` (38-67) only (G4a bans `new()` of a system outside `simulation.gd`, guard 1082). Constructor must emit, draw and take ids nothing (the `_init` comment at 44-45: construction changes no output) |

One-writer rule (G4b) shapes the calls:

- gold: `EconomySystem.add_gold` (29-33), reason `"room"`.
- crew reserve: only `CrewSystem` writes `state.crew`. Arrivals go through a new
  `CrewSystem.arrive(kind, n)` that calls `_change(kind, n, "arrive")` (187-190).
- sanity cap: only `SanitySystem` writes `sanity_cap`. See the `change_reserve` row below.

### Simulation facade (`sim/core/simulation.gd`)

| function | 0.25.0 | now | change |
|---|---|---|---|
| `_init` | - | 38-67 | `_rooms = RoomSystem.new(_ctx, _economy, _crew, _sanity)` after `_sanity` (49); `_crew` needs the lock query (`set_room_hooks` or a Callable, like `_combat.set_ally_hooks` 62) |
| `can_build` | 168-189 | 172-184 | `LOCKED` when `_rooms.locked("tower:<def_id>")`. Order: see §4 a |
| `build_tower` | - | 195-216 | no change (it calls `can_build`) |
| `upgrade_branches` | 272-279 | 276-281 | drop a branch whose `branch:<tower>.<b>` is locked (UI and bot read this) |
| `can_upgrade` | 312-338 | 316-336 | `LOCKED` for a locked branch. Must be tested **before** the `upgrade_target == null -> BAD_BRANCH` test (329-331), because the hidden branch makes `upgrade_target` null (§4 b) |
| `would_drive_mad_build` (pattern) | - | 367-371 | optional `would_drive_mad_room(id)` for the Sigil room / Ritual chamber reserve preview (task 4 reads it) |
| `issue` / `can_issue` / `replay_command` | - | 566-601 | nothing: they dispatch through `CommandTable.COMMANDS` |
| `on_dawn` | 640-652 | 644-655 | `_rooms.on_dawn()` right after `_crew.on_dawn()` (649: posts return first, §4 of LT-211). Called from `WaveDirector._clear_wave` (`sim/core/wave_director.gd:160`) before `WAVE_CLEARED`, also after the last wave |
| crew facade | 786-810 | 797-836 | add `can_build_room` / `build_room` / `room_slot(id)` / `rooms_built()` forwarders here (the barricade forwarders at 838-886 are the pattern) |
| `snapshot` | near 1010 | 1002-1057 | `snap.rooms = state.rooms.duplicate()` |

### Crew system (`sim/core/systems/crew_system.gd`, unchanged since 0.25.0)

| function | 0.25.0 | now | change |
|---|---|---|---|
| `build_price` | 45-56 | 45-53 | with the kind not hireable, `missing` men cannot be bought: the build needs the full crew in the reserve; price = frame. `can_build` returns `NO_HIRE` when the reserve is short |
| `can_hire` | 73-84 | 73-81 | `NO_HIRE` when `not _rooms.can_hire_kind(kind)` (after `NO_CREW`) |
| `_kind` | - | 181-184 | unchanged (crew-on gate) |
| `_change` | 187-190 | 187-190 | reason `"arrive"`; update the CREW_CHANGED reason list in `sim/api/sim_event.gd:29` |
| `on_dawn` | - | 153-165 | unchanged; returns early with crew off |

Where hiring happens today (every path the lock must cover):

1. The `hire` command: `CrewSystem.hire` (87-94), via `Simulation.hire` (814), called by
   `scenes/game_commands.gd:103` (UI `ui/crew_panel.gd:109,122` through
   `scenes/game_ui_context.gd:24`) and the bot (`tools/bot/bot_strategies.gd:378`).
2. **Implicit hire inside a build:** `build_price` (45-53) charges `missing x hire` and
   `take_for_build` (59-67) takes only what the reserve has, so a build hires the shortfall on
   the spot. This is the path `NO_HIRE` must close; the old note mentions it only in passing.

Crew kinds are keyed by the tower id (`rifleman`, `harpooner`, `dynamite_crew`,
`coast_battery` in `data/crew.json`), so `people.kind` in rooms.json is a tower id.

### Sanity (`sim/core/systems/sanity_system.gd`)

| function | 0.25.0 | now | change |
|---|---|---|---|
| `change_reserve(t: SimTower, ...)` | 153 | 153-171 | it **recomputes** the cap from towers only (158-161). A room reserve added beside it would be wiped by the next tower build. Change the recompute to towers + `RoomSystem` reserved total (or a `_room_reserve` member the room system sets through a new `change_room_reserve(delta, reason)`); event id 0, reason `"room"` |
| `reserve_drives_mad` | - | 30-32 | reuse for the room preview |

### API and view

| file | now | change |
|---|---|---|
| `sim/api/command_table.gd` | COMMANDS 11-37 | `"build_room": {"args": [TYPE_STRING], "can": &"can_build_room", "apply": &"build_room", "text": ""}` appended last |
| `sim/api/command_result.gd` | enum 8-47 | append `UNKNOWN_ROOM, ALREADY_BUILT, ROOM_NEEDS, NO_FREE_SLOT, LOCKED, NO_HIRE` after `RIFT_SITE` (values never shift). Note: `NOT_AVAILABLE` (12) is a reserved "locked" slot unused since LT-11; §4 a |
| `ui/text/command_text.gd` | `TEXT` 9-45 | one text per new result: `tests/command_text_test.gd:12` fails on a result without text (this is a UI file but the test makes it part of task 1) |
| `sim/api/sim_event.gd` | Type 6-61 | append `ROOM_BUILT {room, floor | cell, cost}` at the end (after `RIFT_CLOSED`); traces print `Type.keys()`, so appending moves nothing |
| `sim/view/sim_reader.gd` | crew queries 124-145 | `can_build_room(id)`, `room_slot(id)`, `rooms_built()`: the reader exposes any public facade method (`_init` 26-41), a one-line forwarder each |
| `sim/view/sim_snapshot.gd` | vars 9-54 | `var rooms: Dictionary` (a copy) |

### Map: how band cells are exposed

- `MapDef.band_cells()` (`sim/defs/map_def.gd:519`): the 22 band cells, axial ids, ascending
  index; **empty on v1/v2 maps** (the golden fixture map and the 15x3 test strip are v1).
- `MapDef.lighthouse_cells()` (501), `lighthouse_centre()` (510, the mean of the 4 cell centres,
  board x 29.0 on spit_01), `band_paths()` (525). Geometry: `sim/grid/lighthouse_footprint.gd`
  (`BAND_STEPS := 2`), `GridTopology.steps` / `centre` (`sim/grid/hex_grid.gd:63, 36`).
- **The map data has no side per band cell.** §10's "read the band cells and their side from
  LT-210's map data" has nothing to read. Rule for task 1: a band cell is `land` when its
  `grid.centre(c).x` < `lighthouse_centre().x`, `sea` when greater, neither when equal. On
  spit_01 this gives 10 land, 10 sea, and 2 centre-column cells (28,5), (28,11) that only `any`
  rooms take. Comparing hex steps to the inner path cells (27,8) / (30,8) gives exactly the same
  split (computed for all 22). No map file change.
- G10 (`tests/architecture_guard_test.gd:372`): no neighbour arithmetic or hand-written
  centre-to-centre length outside `sim/grid/`; use `grid.steps` / `grid.centre`, never a
  `Vector2(a - b).length()`.
- An annex on a map with no band cells (v1/v2) is refused `NO_FREE_SLOT`.
- Band cells are ROCK, so `MapDef.is_buildable` (603) already refuses towers there; rooms need
  no `tower_at` entry and never change a route or a flood.

### Golden replay and trace

- Files: `tests/golden_replay_test.gd`, `tests/golden_trace_test.gd`, helper
  `tests/golden_runs.gd`, pinned `tests/fixtures/golden_digests.json` and
  `tests/fixtures/golden_trace/` (manifest + 2 full traces).
- Run: `scripts/test.sh tests/golden_replay_test.gd tests/golden_trace_test.gd`.
  Regenerate only with `scripts/golden-regen.sh`, and task 1 must not need it.
- **They load `tests/fixtures/golden_data/`, not `data/`** (`GoldenRuns.GOLDEN_DATA`, line 20):
  a frozen 0.5.0 config with no crew.json, no barricades.json, no rooms.json, and a v1 map
  (no footprint). This answers LT-211 §8's "check first": no regen. It also means the golden
  check proves only "rooms off and crew off changes nothing"; it never runs the crew paths
  task 1 edits. Byte-identity holds if, with rooms off: no event, no RNG draw, no `next_id`
  use, no new value in `GoldenRuns.state_text` (283-310) / `trace_final` (265-274). Those dump
  named fields only, so a new `state.rooms` does not enter them.
- Recommended extra for the tests slice (not in the exit criterion): a crew-on run on `data/`
  with no rooms.json vs `rooms.json` `enabled: false` gives the same event list (crew_test's
  `_types` / `_rng_states` helpers, `tests/crew_test.gd:63,70`).

### The exit sim test

- Board: the spit map (`data/map.json`, v3 with the footprint) is the only shipped map whose
  band cells are the §2 cells. `TowerTestBase`'s 15x3 strip (used by `tests/crew_test.gd`) has
  no band, so a Boathouse there is `NO_FREE_SLOT`. `tests/fixtures/maps/v3_min` (27x9) and
  `v3_diamond` (57x17) have footprints but other coordinates.
- Config: `ConfigTestBase.make_dir` (`tests/config_test_base.gd:20`) copies a fixed `FILES`
  list (6-7) from `data/`, so a test adds rooms.json with `write_file` (as `crew_test.ccfg`,
  21-33, adds crew.json). Gold: set `sim.state.gold` as `crew_test.csim` does (35-38); shipped
  start gold is 1000 today, not the §3.3 $300 (task 7).
- Expected Boathouse cell on spit_01 under the two readings of "nearest": see Owner question 1.

## 3. What the old map lacks (added above)

1. The implicit hire inside `build_price` (the main `NO_HIRE` path).
2. The G4b one-writer table and "every field listed" check: `state.rooms`, arrivals through
   `CrewSystem`, room reserve through `SanitySystem`.
3. `change_reserve` recomputes the cap from towers only.
4. Band side is not in the map data; position rule given.
5. `ui/text/command_text.gd` + `tests/command_text_test.gd` force a text per new result.
6. Golden runs use frozen fixture data with crew off; no regen; the rooms-off check on live data
   is a separate test.
7. `can_upgrade`'s `BAD_BRANCH` test shadows `LOCKED` once `upgrade_branches` hides a branch.

## 4. Implementation decisions left to the code slice (not owner-level)

a. **Where `LOCKED` sits in `can_build`'s order.** The rule (comment at `simulation.gd:184`,
   LT-27 §3) is "first failing reason in CommandResult order", and appended values come last,
   which would put `LOCKED` after `NOT_BUILD_PHASE` and `NOT_ENOUGH_GOLD`: a poor player would
   read "not enough gold" for a locked tower. Options: reuse the reserved `NOT_AVAILABLE` (12,
   UI text "not available yet", right after `UNKNOWN_TOWER`) as the lock result, or append
   `LOCKED` and check it right after `UNKNOWN_TOWER`, documenting the exception. The exit
   criterion names `LOCKED`, so the second is the default.
b. `can_upgrade`: test the branch lock before `upgrade_target(...) == null`.
c. `people.kind` cross-check when crew.json is absent or disabled: skip it (rooms then only
   lock towers), or reject the config. Recommend skip: arrivals and hiring are no-ops with crew
   off.
d. Same-day undo. LT-211 §3.1 says a room built today is fully refunded the same day, but §10
   lists no `sell_room` command and §11 task 1's exit does not need one. Either add
   `sell_room [String]` here (day only, `built_today` rooms only, full refund, frees the slot)
   or carry it into task 4 with the base screen. Orchestrator's call; it does not change the
   design.
e. Shipping `data/rooms.json`. With it enabled, every non-rifleman tower is locked in the real
   game before the base screen (task 4) lets the player buy rooms, and the bot (task 6) cannot
   buy them either; 76 test files read `res://data`. So task 1 keeps rooms.json as a test
   fixture; the shipped file lands (enabled) only once tasks 4 and 6 are in.

## 5. Owner questions

**1. Which band cell counts as "nearest the lighthouse" for an annex.**

Problem: LT-211 §2 says an annex takes the free band cell of its side "nearest the lighthouse
(ties: lower row, then lower column)", but "nearest" has two readings that put buildings on
different faces of the lighthouse. It decides where the player sees each annex, and the exit
test pins the Boathouse cell.

- **A. Count hex steps to the nearest lighthouse cell (Recommended).** All 8 cells touching the
  building are equally near (1 step), so the tie rule decides: the north side fills first.
  Boathouse at (29,6), the north face; a second sea annex (Gun yard) at (29,7), north-east.
  Land: Shooting range (28,6) north, Shrine (27,7) north-west, Powder store (27,9) south-west.
  Benefit: whole numbers, matches LT-210's "ring 1 / ring 2" wording and the note's two-level
  tie rule. Risk: annexes bunch on the north side first; the south stays empty until late.
- **B. Straight-line distance to the building's centre.** The diagonal faces are nearest:
  Boathouse at (29,7), north-east, next to the sea door; Gun yard at (29,9), south-east. Land:
  Shooting range (27,7), Shrine (27,9), then north/south. Benefit: annexes sit symmetric around
  the two doors and the picture is balanced. Risk: needs an exact whole-number form of the
  distance (the square-root form can break symmetric ties by rounding), slightly more code.

What changes in the game: only where each annex is drawn; rooms have no HP and never block a
route, so play is the same either way.

## 6. Owner decisions (2026-12-17)

- Q1 "nearest the lighthouse": **"Шаги по гексам (Recommended)"** (option A). An annex takes
  the free band cell of its side with the fewest `grid.steps` to any lighthouse cell; ties by
  lower row, then lower column. On spit_01 the Boathouse lands on (29,6).
- §4d (same-day room refund, `sell_room`): orchestrator decision, carried into task 4 with the
  base screen; not in LT-220.
- §4a: append `LOCKED` and check it right after `UNKNOWN_TOWER` (the default above).
- §4c: skip the `people.kind` cross-check when crew is absent or disabled.
- §4e: `data/rooms.json` stays a test fixture in LT-220.
