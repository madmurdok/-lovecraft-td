# LT-223: Base screen (lighthouse cross-section, build list, people)

LT-211 §11 task 4, plus the LT-220 carry-overs. Spec: `docs/design/LT-211-base-building.md`
§7 (the screen), §3.1 (rooms, same-day refund), §4 (people), §0 (owner decisions). Branch
`feat/LT-223-base-screen` off `release-0.31.0` (tip `195da03`; LT-220 rooms core is in it).
Line numbers below are on that tip. g-mesh does not index GDScript, so every caller/reference
here comes from `grep -n` (named per row where it matters).

Acceptance (as given): a window screenshot at 1280x720 (`-- --mute`) shows the base screen
with a built Library, an empty floor "+", two locked floors and the Watch gallery greyed
"No free floor". **That state cannot exist under the rules** (Q3): see §7.

## 0. What exists today (read before designing)

- **Rooms are off in the shipped game.** `data/rooms.json` does not exist; LT-220 tests load
  `tests/fixtures/rooms_full.json` (the LT-211 §3.1 table). `GameConfig.rooms_on()`
  (`sim/config.gd:227`) is false, so nothing is locked and no room UI may show. A window run
  with rooms on needs `-- --config-dir=<dir>` (`scenes/main.gd:19`) pointing at a copy of
  `data/` plus the fixture as `rooms.json` (Q4).
- **No room UI exists.** The read model already has `rooms_on`, `room_locked`,
  `can_build_room`, `room_slot`, `rooms_built`, `can_hire_kind`, `would_drive_mad_room`
  (`sim/view/sim_reader.gd:148-175`) and `SimSnapshot.rooms` (`sim/view/sim_snapshot.gd:37`).
  `UiContext` has no `build_room` (`ui/ui_context.gd:52-66`).
- **Command path** (the one to follow): `CommandTable.COMMANDS` (`sim/api/command_table.gd:11-38`)
  -> `Simulation.issue` -> `GameCommands.issue(name, args)` (`scenes/game_commands.gd:20`, then
  `after` = `Game._after_command`) -> `GameUiContext` forwarder (`scenes/game_ui_context.gd`)
  -> abstract on `UiContext`. `build_room` is in the table (36-37) but has no UI forwarder yet.
- **Layout base is 1200x675**, not 1280x720 (`project.godot:13-17`, `canvas_items`, keep
  aspect). 1280x720 is exactly x1.0667 of it, so the screenshot is the base layout scaled.
  HUD bar 0-48, footer 608-675 (`screen/screen_frame.gd:7-8`), side panel 304 wide
  (`ui/side_panel.gd:17`).
- **Lighthouse click** already opens the lighthouse panel (beam level, oil;
  `scenes/game.gd:344-345`, `ui/lighthouse_panel.gd`). LT-211 §7 says a lighthouse click opens
  the base screen *and* that the beam and oil stay on the lighthouse panel: both cannot own
  the click (Q1).
- **Day countdown:** LT-221 (parallel) removes it from the HUD (`ui/hud.gd` `_refresh_phase`
  325). This task adds nothing to the HUD bar and touches `hud.gd` only at the footer
  (`_ready` 126-129), so the two branches do not edit the same lines.

## 1. Opening and closing; the board meanwhile

- **Open** (by day only, rooms on, no outcome):
  - a footer button **"Base"** next to the crew button (`hud.gd` 126-129, `CREW_X`); built only
    when `rooms_on()`, like the crew button with crew off;
  - key **B** (unused: the only game keys are N, arrows/WASD, +/-);
  - a **"Base..."** button on the lighthouse panel (the lighthouse click keeps opening the panel;
    Q1 recommended option);
  - the footer **crew button** opens the base screen at People when rooms are on (LT-211 §7);
    with rooms off it opens today's crew panel unchanged.
- By night the Base button is disabled ("by day") and B does nothing: rooms are built by day
  only (`RoomSystem.can_build_room` ends with `day_only`), and the screen would cover the fight.
- **Close:** "Back to map" button (top-left of the screen), Esc, B again. It also closes itself
  on `WAVE_STARTED` (Call night pressed in the HUD bar, or a timer fixture's day running out)
  and on `OUTCOME`.
- **HUD bar stays** (gold, phase, Call night, sanity, speed). Call night works from the base
  screen: the screen closes and the map shows the night.
- **Board meanwhile:** not drawn, not clickable. `Game.open_base()` closes the side panel views,
  sets `board.visible`, `board_3d.visible`, `side_panel.visible` false and turns off the
  board's `_unhandled_input` / `_unhandled_key_input` (`scenes/board.gd:190, 309`) so WASD does
  not pan a hidden camera; `close_base()` restores them and calls `side_panel.sync_visible()`.
  The board still receives events (views are called directly, `Game._register_views`), so it
  is current when shown again. The sim keeps ticking (by day nothing moves without a timer).
- The base screen is a full-width `Control` on the UI canvas layer at rect (0, 48)-(1200, 675):
  it covers the footer and the side panel, never the HUD bar. `MOUSE_FILTER_STOP` on its
  background keeps clicks off the board.

## 2. Layout (base 1200x675; the screenshot is this x1.0667)

```
y=0  +--------------------------------------------------------------------------------------------+
     | HUD bar (unchanged): Gold 820 · relics | Day 3 [Call night] luck | sanity | x1 ||            |
y=48 +--------------------------------------------------------------+-----------------------------+
     | [< Back to map]  BASE   Floors 2 of 3 used                   | BUILD           [Show all]  |
     |                          _____                               | Watch gallery  $100  FLOOR  |
     |                         / lamp\                              |  opens Rifleman L3 Marksman |
     |                        |-------|                             |  Needs: Shooting range      |
     |                        |  [5]  |  locked: beam L3            | Lamp shed       $60  ANNEX  |
     |                        |  [4]  |  locked: beam L2            |  opens Searchlight          |
     |                        |   +   |  empty floor                | Shooting range  $80  LAND   |
     |                        |Library|  opens Necronomicon Reader  |  opens Rifleman L3 Gangsters|
     |                        | Sigil |  opens Elder Sign           | Ritual chamber $150  FLOOR  |
     |                        | Keeper|  Keeper's quarters          |  Needs: Library             |
     |  LAND  [ + ]           |_______|           [Boat] [ + ]  SEA |  ... (scrolls)              |
     |  ~~~~~~~~~~~~~ rock band ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ +-----------------------------+
     |                                                              | PEOPLE                      |
     | Library: opens Necronomicon Reader. Built today.             | Riflemen 3 res, 4 on duty   |
     |                                     [ Sell (+$100) ]         |  beds 4, +1 at dawn [Hire 1]|
y=675+--------------------------------------------------------------+-----------------------------+
     x=0                                                       x=860                       x=1200
```

- **Left, cut-away (0-860 x 48-675).** Header line (32 px): Back to map, title, "Floors N of M
  used". Tower drawn centred (x about 330-530), floor rows 56 px each:
  - Ground row: built-in rooms (Keeper's quarters), not a floor slot.
  - Floor rows 1..`max_floors` (= `floors_base + floors_per_beam_level x (beam levels - 1)`,
    5 with the fixture), bottom-up. Rows above `floor_slots()` are **locked**: "[k]" plus
    "locked: beam L<n>" (the beam level whose upgrade opens that row). Unlocked rows show the
    built floor rooms (non-gallery rooms bottom-up in build order, the **Watch gallery in the
    top unlocked row**, LT-211 §3.1), then **"+"** for each free slot. A built row shows the
    room name, the line "opens X" to its right.
  - Annexes on the rock strip at the foot (one row of 64x44 boxes per side): land annexes left
    of the tower, sea annexes right, each with its short name (full name on hover). A
    centre-column annex (`band_side` = "", only "any" rooms) is drawn on the side with fewer
    boxes. Each side ends with a "+" while `annex_cell(side)` has a free cell.
  - Clicking "+" filters the build list (floor "+" -> floor rooms; land "+" -> land and "any"
    annexes; sea likewise); "Show all" clears it. Clicking a built room selects it: the info
    strip at the bottom (60 px) shows its effect, "Built today" / "Permanent", and **Sell (+$N)**,
    greyed with the reason when refused (§3.1). Built-in rooms show no Sell.
- **Right top, build list (860-1200, about 48-430, scrolls).** One two-line row per room not
  yet built, in `rooms.json` order (the tier order): line 1 name, price, slot tag (FLOOR /
  LAND / SEA / ANNEX for "any"); line 2 the effect ("opens Harpooner", "opens Rifleman L3
  Marksman", "night luck x1.8", "+ harpooners: 4 beds, +1 at dawn", "sanity cap -5"), or, when
  refused, the refusal greyed in its place. Click = `build_room(id)`. A sanity reserve that
  would drive the player mad gets the tower picker's madness mark (`would_drive_mad_room`).
- **Refusal texts** (new `ui/text/room_text.gd`, from `can_build_room`'s result and the room):
  `ROOM_NEEDS` -> "Needs: <first missing room's name>"; `NO_FREE_SLOT` on a floor room -> "No
  free floor: upgrade the beam" (just "No free floor" at the top beam level); on an annex ->
  "No free <land|sea> rock"; `NOT_ENOUGH_GOLD` -> "Not enough gold"; `NOT_BUILD_PHASE` -> "By
  day only"; anything else -> `CommandText.reason`.
- **Right bottom, People (860-1200, about 430-675).** Today's `CrewPanel` rows (a second
  instance; `ui/crew_panel.gd` `_rebuild` 101) with one more line per kind: "beds B, +A at
  dawn" summed over the built rooms whose `people.kind` is that kind, or "no room: cannot
  hire" when none is built (the hire button already shows `NO_HIRE` through `can_hire`).
- Grey-box only: `ColorRect` + `Label` + `Button`; LT-217's art later (LT-211 §11 task 8).

## 3. Carry-overs from LT-220 (in scope)

### 3.1 `sell_room`: same-day full refund (LT-211 §3.1)

New player command, same shape as `sell` for towers:

- **State:** `SimState.rooms_today: Dictionary[String, bool]` (rooms built this day). Owner row
  in `G4B_OWNERS` (`tests/architecture_guard_test.gd:1032`): `room_system.gd`. `build_room`
  sets it; `RoomSystem.on_dawn` clears it first (every room is permanent after dawn).
- **`can_sell_room(id)`**, first failing reason in this order: `OUTCOME_REACHED`,
  `UNKNOWN_ROOM` (rooms off / no such id), `NOT_BUILT` (new), `ROOM_PERMANENT` (new: built
  before today, built-in rooms included), `ROOM_IN_USE` (new, see below), `NOT_BUILD_PHASE`.
- **`ROOM_IN_USE`** (Q2): refused while selling would strand something. A room is in use when
  (a) another built room lists it in `needs`, or (b) a standing tower depends on it: a tower
  whose `tower:<def>` it opens, or an L3 tower on a `branch:<def>.<b>` it opens, with no other
  built room opening the same target. New query `room_users(id) -> PackedStringArray` returns
  the user names for the text ("In use: Harpoon tower", "Needed by: Library").
- **`sell_room(id)`:** erases `state.rooms[id]` and `rooms_today[id]`; logs
  `[tick, "sell_room", id]`; emits `ROOM_SOLD {room, floor | cell, refund}` (id 0); then
  `GOLD_CHANGED` "sell_room" via `EconomySystem.add_gold(refund, "sell_room", 0)`; then
  `SanitySystem.change_room_reserve(-room.sanity_reserve, "sell_room")` (the cap returns).
  Refund = `roundi(cost x economy.same_day_refund_ratio)`: 1.0 in `data/economy.json:5`, the
  LT-169 rule towers use, so "full" stays one tunable number.
- Men hired while the room stood stay in the reserve (their hire is not refunded, as today);
  without the room no more can be hired. The Shrine's luck is read at `call_wave`, so a
  Shrine sold the same day simply gives no luck that night.
- **Floor index fix (found here):** `RoomSystem.room_slot` gives a new floor room
  `floors_used() + 1` (`room_system.gd:145-148`). After selling floor 1 of 2, the next build
  gets index 2 again: two rooms on one index. Change it to the lowest free index >= 1. The UI
  draws by the §2 rule, not by index, so no visible effect; ROOM_BUILT's `floor` stays unique.
- **API:** `CommandTable.COMMANDS` `"sell_room": {"args": [TYPE_STRING], "can":
  &"can_sell_room", "apply": &"sell_room", "text": ""}` appended last; results `NOT_BUILT`,
  `ROOM_PERMANENT`, `ROOM_IN_USE` appended after `NO_HIRE` (values never shift); `ROOM_SOLD`
  appended after `ROOM_BUILT`; one `CommandText.TEXT` line each.
- **UI:** the info strip's Sell button (§2) -> `ctx.sell_room(id)`.

### 3.2 Tower panel shows "Max level" for a locked L2 rifleman

`ui/tower_panel.gd:207-208`: `max_label.visible = branches.is_empty() and not t.post`. With
both L3 branches locked, `upgrade_branches_of` is empty (`simulation.gd:288-298` hides locked
branches), so an L2 rifleman reads "Max level". Fix: max only when `t.level >=
TowerDef.LEVEL_COUNT`; at L2 every branch the sim hides because it is locked
(`reader.room_locked(RoomsConfig.branch_target(def, b))`) shows as a **disabled** upgrade
button "Marksman · $X (Needs: Watch gallery)", target from `t.def.branches[b]` (the reader's
`upgrade_target_of` returns null for a hidden branch). The opener name comes from
`config.rooms.openers_of(target)` (`sim/defs/rooms_config.gd:156`); ui may name `sim/defs` (G17,
`architecture_guard_test.gd:568`).

### 3.3 Tower picker: locked rows

- `ui/tower_picker.gd` `refresh` 375-440: a locked row's tooltip says "Needs: <room>" (same
  helper as 3.2) instead of the generic "locked: build its room".
- **Bug found here:** `shared` (389) takes the first non-gold refusal of *any* row, and the
  title shows it whenever it is not OK (435-437). With rooms on, the Harpooner row is
  `LOCKED`, so the picker title reads "Locked: build its room" while the rifleman is buildable.
  Fix: `LOCKED` and `NO_HIRE` never set `shared` (they are per-row, like gold).

### 3.4 Built-in room `sanity_reserve` is parsed but never applied

`RoomsConfig._parse_room` reads `sanity_reserve` for every slot (`rooms_config.gd:97`), but a
built-in room is placed by `RoomSystem._init` (`room_system.gd:29-32`), which may not emit
(construction changes no output), so the reserve never reaches the cap: a data trap.
**Recommendation: fix it in this task's sim slice** by refusing it at parse time: a
`built_in` room with `sanity_reserve > 0` (or `cost > 0`) is a config error ("a built-in room
has no cost or reserve"). Five lines and one config test, in a file the sim slice already
opens; a separate task would cost more in tracker overhead than the fix. Applying the reserve
instead would need an emit at construction, which the golden-replay rule forbids.

## 4. Sim/UI boundary

- The sim adds only sim types: `sell_room`, `can_sell_room`, `room_users`, `rooms_today`,
  `floor_slots`, `floors_used` (forwarders on `Simulation`, one-line queries on `SimReader`).
  `RoomsConfig.floor_slots_at(level) -> int` (static math on the config, in `sim/defs`) is the
  one place for "slots at beam level L", used by `RoomSystem.floor_slots` and by the UI to
  label locked rows.
- UI never writes state: every action goes `UiContext.build_room / sell_room` ->
  `GameUiContext` -> `GameCommands.issue("build_room"|"sell_room", [id])`. Opening and closing
  the screen are view actions on `Game` (`UiContext.open_base(at_people := false)`,
  `close_base()`), not sim commands, so replays and the command log do not change.
- Guards to run in every code slice: `tests/sim_boundary_test.gd`,
  `tests/sim_boundary_api_test.gd`, `tests/architecture_guard_test.gd`, `tests/ui_context_test.gd`,
  `tests/command_text_test.gd`.

## 5. Edit map (on `release-0.31.0` `195da03`)

### Sim (slice S2)

| site | file:line | change |
|---|---|---|
| `SimState.rooms` | `sim/core/sim_state.gd:89` | add `rooms_today: Dictionary[String, bool]` |
| `G4B_OWNERS` | `tests/architecture_guard_test.gd:1032` | `"rooms_today": ["core/systems/room_system.gd"]` |
| `RoomSystem.room_slot` | `sim/core/systems/room_system.gd:138-149` | floor: lowest free index >= 1 |
| `RoomSystem.floor_slots` | `room_system.gd:76-80` | call `RoomsConfig.floor_slots_at(level)` |
| `RoomSystem.build_room` | `room_system.gd:185-200` | set `rooms_today[id]` |
| new `RoomSystem.can_sell_room` / `sell_room` / `room_users` | after `would_drive_mad_room` 203 | §3.1 |
| `RoomSystem.on_dawn` | `room_system.gd:211` | clear `rooms_today` first |
| new `RoomsConfig.floor_slots_at` | `sim/defs/rooms_config.gd` after 156 | static helper |
| `RoomsConfig._parse_room` | `rooms_config.gd:86-121` (97) | built-in: no cost, no reserve (§3.4) |
| facade forwarders | `sim/core/simulation.gd:858-890` | `can_sell_room`, `sell_room`, `room_users`, `floor_slots`, `floors_used` |
| `CommandTable.COMMANDS` | `sim/api/command_table.gd:36-37` | `sell_room` row last |
| `CommandResult` | `sim/api/command_result.gd:50-58` | `NOT_BUILT`, `ROOM_PERMANENT`, `ROOM_IN_USE` after `NO_HIRE` |
| `SimEvent.Type` | `sim/api/sim_event.gd:62-64` | `ROOM_SOLD` after `ROOM_BUILT` (doc line) |
| `SimReader` rooms block | `sim/view/sim_reader.gd:148-175` | five forwarders |
| `CommandText.TEXT` | `ui/text/command_text.gd:45-51` | three texts ("not built", "permanent after dawn", "in use") |
| pinned counts | `tests/command_text_test.gd:102`, `tests/sim_boundary_api_test.gd:549, 717, 766, 916`, `tests/ui_context_test.gd:37` | 18 -> 19 commands; reader query list; malformed-entry rows for `sell_room` |

Read for context: `RoomSystem` whole (221 lines), `Simulation.sell_tower` 245-267 (pattern),
`EconomySystem.sell_refund` / `end_same_day_refunds` (`economy_system.gd:105-117`),
`SanitySystem.change_room_reserve` 164-180, `tests/rooms_core_test.gd` helpers 17-80.

### UI (slice S3)

| site | file:line | change |
|---|---|---|
| new `ui/base_screen.gd` (`class_name BaseScreen extends Control`) | - | §2 layout; `open(at_people)`, `close()`, `refresh()`, `on_event`, `flush` (LT-78 dirty-group pattern of `crew_panel.gd:57-101`); `REFRESH_ON` = ROOM_BUILT, ROOM_SOLD, GOLD_CHANGED, CREW_CHANGED, SANITY_CAP_CHANGED, BUILD_STARTED, WAVE_STARTED, TOWER_BUILT, TOWER_SOLD, TOWER_UPGRADED |
| new `ui/text/room_text.gd` | - | effect line, refusal text, "Needs: <room>" for a target, beds line |
| `UiContext` | `ui/ui_context.gd:52-66, 81` | `build_room(id)`, `sell_room(id)`; views: `open_base(at_people := false)`, `close_base()`, `base_open()` |
| `GameUiContext` | `scenes/game_ui_context.gd:23, 123` | forwarders |
| `GameCommands` | `scenes/game_commands.gd:102-123` | `build_room`, `sell_room` one-liners over `issue` |
| `Game._ready` | `scenes/game.gd:120-141` | create `BaseScreen` on the UI layer (only when `rooms_on()`) |
| `Game._register_views` | `game.gd:153-166` | `register_view(base_screen, EVENTS \| FLUSH \| CLOSE)` |
| new `Game.open_base` / `close_base` | after `open_crew_panel` 334-337 | §1 board hide/show, input off/on; auto-close on WAVE_STARTED / OUTCOME (in `_consume_events` 294 or the screen's `on_event`) |
| `Game.open_crew_panel` | `game.gd:334-337` | rooms on: `open_base(true)` |
| `Game._unhandled_key_input` | `game.gd:208-213` | B toggles the base screen by day |
| `Hud._ready` footer | `ui/hud.gd:126-129` | "Base" button right of the crew button (rooms on only); disabled by night in `_refresh_crew` 311 |
| `LighthousePanel._ready` | `ui/lighthouse_panel.gd:37-50` | "Base..." button (rooms on only) -> `ctx.open_base()` |
| `SidePanel._input` | `ui/side_panel.gd:244-247` | no change: BaseScreen handles `ui_cancel` in its own `_input` first while open |
| `TowerPanel._rebuild` G_UPGRADE | `ui/tower_panel.gd:205-216` | §3.2 |
| `TowerPicker.refresh` | `ui/tower_picker.gd:384-410, 389` | §3.3 |
| `CrewPanel` | `ui/crew_panel.gd:101-118` | optional beds line when rooms on (`show_beds` flag set by BaseScreen) |

Read for context: `ui/side_panel.gd` 71-145 (panel construction helpers `make_label` /
`make_button`), `ui/crew_panel.gd` 38-56, `ui/hud.gd` `_button` 589, `scenes/game.gd`
`close_panels` 328, `tests/` GameFixture users of `crew_panel` (grep `crew_panel` in tests) for
the widget test pattern.

## 6. Proposed slices

| slice | kind | exit criterion |
|---|---|---|
| S2 sim | code | A sim test (rooms fixture) builds the Boathouse and sells it the same day: gold back to the start, Harpooner `LOCKED` again, its band cell free; after a dawn `sell_room` is `ROOM_PERMANENT`; with a harpoon tower standing it is `ROOM_IN_USE`; selling floor 1 of 2 then building gives a unique floor index; a built-in room with a reserve is a config error. Guards and pinned-count tests pass. |
| S3 UI | code | The acceptance screenshot (as settled by Q3) at 1280x720 `-- --mute` with `--config-dir` (data copy + fixture rooms.json), taken by a scratchpad probe that issues `build_room` through `GameCommands` and opens the base screen; plus a second shot of an L2 rifleman's tower panel showing both branches "Needs: ...". |
| S4 tests | tests | Widget tests on GameFixture: base screen rows/refusals, floor states, sell button, open/close and board hidden, auto-close on WAVE_STARTED, tower panel locked branches, picker title; 6-8 controls (sell refund, rooms_today clear at dawn, ROOM_IN_USE, floor index, picker `shared`, tower panel max label, built-in reserve check). |
| S5 verify | verify | Touched suites + guards, controls in a throwaway worktree each fail when reverted. |

S2 and S3 can run in parallel only if S3 stubs `sell_room`; recommended order S2 -> S3.

## 7. Owner questions

**Q1. What does a click on the lighthouse open?** Today a click on the lighthouse on the map
opens a small panel with the beam upgrade and lamp oil. The plan (LT-211 §7) says the same
click should also open the new full-screen base view, while the beam and oil stay in the
small panel; one click cannot do both.
- (a) **(Recommended)** The click keeps opening the small panel, which gets a "Base..." button;
  the base view also opens from a "Base" button at the bottom of the screen and the B key.
  Benefit: nothing the player knows moves. Risk: the base is one click further from the map.
- (b) The click opens the base view directly; the beam upgrade and oil move into it. Benefit:
  one place for everything about the lighthouse. Risk: buying oil, a frequent action, now
  needs a full screen switch, and the lighthouse panel is re-laid out.
- (c) Base only from the bottom button and B; the click is unchanged. Benefit: least work.
  Risk: players who click the building expecting the base find no way in from there.

**Q2. Can a room be sold back the same day when something already depends on it?** Rooms bought
today can be sold back for the full price (as towers). Example: buy the Boathouse ($60), build a
harpoon tower (the Boathouse is what allows it), then sell the Boathouse: the $60 comes back
and the harpoon tower stays, so the room was free.
- (a) **(Recommended)** Refuse the sale while something depends on it: a tower it unlocked, or
  another room that needs it ("In use: Harpoon tower"). Benefit: no free rooms. Risk: the
  player must sell the tower first, one more click.
- (b) Allow it; the tower stays. Benefit: simplest. Risk: every room becomes free for anyone
  who builds its tower the same day.
- (c) Allow it and sell the dependent towers/rooms with it, all refunded. Benefit: one click
  undoes the whole purchase. Risk: easy to lose towers by accident; more code and tests.

**Q3. The acceptance picture asks for a state the rules do not allow.** It wants an empty floor
"+" and, at the same time, the Watch gallery greyed "No free floor". With an empty floor there
*is* a free floor, so the gallery would show "Needs: Shooting range" (or be buildable).
- (a) **(Recommended)** Two screenshots: (1) Library built, one empty "+", two locked floors,
  Watch gallery greyed "Needs: Shooting range"; (2) after a third floor room, the "+" gone and
  the Watch gallery greyed "No free floor: upgrade the beam". Benefit: shows every floor state
  and both refusals truthfully. Risk: one more screenshot in the check.
- (b) One screenshot with the floors full (Sigil room, Library, Ritual chamber), two locked
  floors and "No free floor"; drop the "+" from the criterion. Benefit: one picture. Risk: the
  empty-floor look is never checked.
- (c) Reserve the top floor for the Watch gallery only, so it can be "full" while another
  floor is empty. Benefit: the picture as written. Risk: a rule change: the player then gets
  only 2 free floors for the other four floor rooms at the start.

**Q4. Should rooms be switched on in the game shipped with this release?** Today the room rules
exist but are off: the game has no `rooms.json`, every tower is open, and the base screen
would not appear at all. Switching them on means the game starts with only the rifleman and
everything else bought through rooms.
- (a) **(Recommended)** Keep rooms off in the shipped game until the rooms balance pass (LT-211
  §11 task 7); the base screen is checked with a test config. Benefit: the current game and
  its balance stay as they are. Risk: players do not see the new screen in this release.
- (b) Ship `data/rooms.json` now (the LT-211 table). Benefit: players get rooms at once.
  Risk: untuned prices (start gold is still $1000, LT-211 wants $300), and the bot/lab lack
  room support (task 6), so the balance lab cannot measure it yet.

## 8. Owner decisions (2026-12-17)

- **Q1: "Клик открывает базу"** (option b, not the recommended one). A click on the lighthouse
  opens the base screen directly. The beam upgrade and lamp oil move into the base screen
  (e.g. a lighthouse strip in the cut-away: beam level + Upgrade, oil + Buy); the small
  lighthouse panel is no longer opened by the click. Footer "Base" button and key B stay.
  With rooms off (shipped game) the click keeps opening today's lighthouse panel, since the
  base screen does not exist then. §1 and the UI edit map are superseded where they disagree.
- **Q2: "Запретить (Recommended)"**. `sell_room` is refused (`ROOM_IN_USE`, "In use: <name>")
  while a tower it unlocked or a room that needs it stands.
- **Q3: "Два скриншота (Recommended)"**. Acceptance = two screenshots: (1) Library built, one
  empty "+", two locked floors, Watch gallery greyed "Needs: Shooting range"; (2) after a
  third floor room, no "+", Watch gallery greyed "No free floor: upgrade the beam".
- **Q4: "Пока выключены (Recommended)"**. No data/rooms.json ships in this release; the base
  screen is checked with a test config.
