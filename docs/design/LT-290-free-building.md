# LT-290: free room building on the lighthouse screen (design, S1 2026-12-28)

Inputs: `docs/art/lighthouse-screen/kit-spec.md` (17 slots), `LT-226-cutaway-art.md` §3.1, §4,
§5, §6.4, `LT-211-base-building.md` §2, §7, `LT-225-rooms-balance.md` §9-10,
`LT-256-ship-rooms.md` §4, §8, `LT-216-bot-lab-rooms.md` §1-4, and the code at 9896def.
Picture: `docs/design/LT-290/scheme-b-day6.png` (made by `docs/design/LT-290/mock.py`).

## 0. Short answer

- **Slots live in the sim, defined in `data/rooms.json`.** A new `slots` block lists the 17
  places by the screen's ids (`tower_1`..`tower_6`, `big_1`..`big_4`, `lean_1`, `lean_2`,
  `lean_attic`, `under_1`..`under_3`, `hut`) with a display name, a building group, the beam
  level that opens it and a `sea` flag. A room has no `slot`/`side` any more: it is either a
  sea room (`"sea": true`, only in sea slots) or a regular room (any open non-sea slot);
  Keeper's quarters says `"built_in": "tower_1"`. The sim never names a slot id in code.
- **Command:** `build_room(id, slot)`. `slot = ""` means "the first free open slot that takes
  this room, in data order" (the bot and the tests use it); the command log always records the
  slot actually used. Four new refusals with readable texts: no such place, wrong place (sea
  versus regular), place not open yet ("Opens at beam L2"), place taken ("Taken: Boathouse").
- **Sticky slots:** `state.rooms` is room id -> slot id. A room stays where it was built; a
  same-day sale frees only its own slot. One sea slot (the hut) makes "one sea room at a time"
  fall out of the data; the cliff `yard` slot goes.
- **Board between LT-290 and LT-291:** the sim stops giving annexes a band cell, so the small
  stone huts on the band disappear until LT-291 draws the houses. The 22 band cells were rock
  before and stay rock: no tower place, path, flood or light changes (0 cells).
- **Opening rules (owner Q1, recommended scheme B):** the beam opens buildings: at L1 the tower
  floors 2-4 and the big house (7 regular places), L2 adds tower floor 5 and the lean-to (11),
  L3 tower floor 6 and the cellars (15). No new prices. Places limit only a player who wants
  an 8th regular room before buying beam L2; the bot almost never meets the limit.
- **Screen:** "+" on any open empty slot lists only the rooms that may go there; choosing a
  room first enters a place mode (click a lit "+", Esc cancels). The info strip moves off the
  cellar row onto a plate in the sky right of the tower; the cellars are drawn.
- **Owner questions (§13):** Q1 opening scheme, Q2 whether the sea room can be swapped later,
  Q3 the Watch gallery pin, Q4 whether places should differ in play.

## 1. What exists today (read at 9896def)

- `data/rooms.json`: 13 rooms. Keeper's quarters built in (floor 0). Floor rooms (5): Sigil
  room 30, Watch gallery 40 (`pin: top`), Library 40, Ritual chamber 50, Tillinghast's lab 50.
  Annexes (7): Boathouse 20 (sea), Gun yard 50 (sea, needs Powder store), Shooting range 30,
  Shrine 40, Powder store 40 (land), Lamp shed 20, Observatory 60 (any). Bought rooms: $470.
  Floor slots: `floors_base` 3 + 1 per beam level, so 3 / 4 / 5 at L1 / L2 / L3.
- `RoomSystem` (`sim/core/systems/room_system.gd`): `state.rooms` id -> floor index (int) or
  band cell (Vector2i). `room_slot` (:138) picks the lowest free floor index or, through
  `annex_cell` (:108), the free band cell of the room's side nearest the lighthouse.
  `can_build_room` (:181) refuses `NO_FREE_SLOT` when floors are full or no band cell is free.
  `sell_room` (:287): same-day only (`rooms_today`), full refund, refused while a built room
  needs it or a standing tower needs what only it opens (`room_users`, :234).
- **Who reads a room's band cell:** only `BandAnnexes.show_rooms`
  (`scenes/board/band_annexes.gd:55`, via `board_3d.rooms_source`, `scenes/game.gd:227`): a
  stone hut per Vector2i entry (no `assets/rooms/` card exists, so every annex is a hut). The
  band cells are map kind ROCK (`map_def.gd:403-405` asserts it) and never buildable since
  LT-210, whether or not an annex stands there. No sim system reads room cells: placement,
  routes, flood (`flood_system.gd` uses its own bands), rift, light (`lighting.gd:212` only lights
  the hut nodes), crew arrival (to the reserve, no cell) and relics are independent of them.
- **Screen** (`ui/base_layout.gd`, `ui/base_screen.gd`): `BaseLayout.plan` turns the old rules
  into slot states (tower rows by floor index with the pin, houses in build order, the hut,
  the cliff `yard` for a second sea room, cellars hidden). The info strip sits on the cellar
  row (`base_screen.gd:335`, `INFO_H` 60). Esc closes the screen (`:424`).
- **Bot** (`tools/bot/bot_strategies.gd:715` `try_room`): issues `build_room [room]`;
  `NO_FREE_SLOT` on a floor room buys the next beam level; on an annex it skips. Strategies
  needing a sea room: mundane, mixed, light (Boathouse) and battery (Gun yard); **none needs
  both**, so "one sea room" never binds the bot.
- **Economy:** start $300, dawn bonus 50 + 10 x wave, no kill gold. Gold at the start of day d:
  1: 300, 2: 360, 3: 430, 4: 510, 5: 600, 6: 700, 7: 810, 8: 930, 10: 1200, 12: 1510,
  14: 1860, 17: 2460, 20: 3150. Beam L2 $120, L3 $250. The bot builds 4.5-5.4 rooms per run
  (LT-225 §9).
- **Golden runs:** `tests/fixtures/golden_data/` has no `rooms.json` (rooms off), so golden
  replay and trace digests do not change. No fixture or tool file holds a `build_room` log
  entry (grep). The game has no save files.

## 2. Decisions (settled here)

### 2.1 Data

```json
"slots": {
  "tower_1": {"name": "Ground floor", "group": "tower"},
  "tower_2": {"name": "Tower floor 2", "group": "tower"},
  "tower_3": {"name": "Tower floor 3", "group": "tower"},
  "tower_4": {"name": "Tower floor 4", "group": "tower"},
  "tower_5": {"name": "Tower floor 5", "group": "tower", "beam": 2},
  "tower_6": {"name": "Tower floor 6", "group": "tower", "beam": 3},
  "big_1": {"name": "Big house, lower left", "group": "big_house"},
  "big_2": {"name": "Big house, lower right", "group": "big_house"},
  "big_3": {"name": "Big house, upper left", "group": "big_house"},
  "big_4": {"name": "Big house, upper right", "group": "big_house"},
  "lean_1": {"name": "Lean-to, ground floor", "group": "lean_to", "beam": 2},
  "lean_2": {"name": "Lean-to, upper floor", "group": "lean_to", "beam": 2},
  "lean_attic": {"name": "Lean-to attic", "group": "lean_to", "beam": 2},
  "under_1": {"name": "Cellar under the tower", "group": "cellars", "beam": 3},
  "under_2": {"name": "Middle cellar", "group": "cellars", "beam": 3},
  "under_3": {"name": "West cellar", "group": "cellars", "beam": 3},
  "hut": {"name": "Water hut", "group": "water_hut", "sea": true}
}
```

(beam values shown for scheme B; Q1 picks them.) Rooms: `"slot"`, `"side"`, `"floors_base"`,
`"floors_per_beam_level"` go; `"sea": true` on Boathouse and Gun yard; `"built_in": "tower_1"`
on Keeper's quarters. Object order is the auto-pick order (tower bottom-up, big house lower
then upper, lean-to, cellars, hut), as rooms.json order is already relied on.

Parse (`RoomsConfig`): new `Slot` class {id, name, group, beam (1-based, default 1), sea};
`slots: Dictionary[String, Slot]` in file order. `Room.sea: bool`, `Room.built_in: String`.
Checks: slot ids pass `check_id`; `beam` 1..number of beam levels (cross-check in
`GameConfig._check_rooms`); `built_in` names an existing non-sea slot open at beam 1, one room
per slot, and a built-in room is not `sea`; a sea room with no sea slot is an error at
`rooms.<id>.sea` ("no slot takes sea rooms"); a regular room with no regular slot likewise.
Old keys get a readable error: "`slot` was replaced by the `slots` block (LT-290)". The group
is display and data only (the sim reads it only if Q1 picks scheme C).

### 2.2 Sim

- `state.rooms: Dictionary[String, String]` room id -> slot id; Keeper's quarters is
  `"tower_1"` from construction.
- `RoomSystem`: `slot_open(sid)` (beam level now >= slot beam), `slots_open()` (data order),
  `slot_room(sid)` ("" when empty), `room_slot(id)` (its slot, "" when not built: no longer
  "where it would go"), `auto_slot(id)` (first open, empty slot that takes the room; ""),
  `can_build_room(id, slot := "")`, `build_room(id, slot := "")`. Removed: `annex_cell`,
  `band_side`, `floor_slots`, `floors_used` (and their facade, reader, driver forwarders).
- **Check order** of `can_build_room`: OUTCOME_REACHED, UNKNOWN_ROOM, ALREADY_BUILT,
  ROOM_NEEDS, then the place: with `slot == ""` NO_FREE_SLOT when `auto_slot` is ""; else
  NO_SUCH_SLOT, WRONG_SLOT (sea flag differs), SLOT_CLOSED, SLOT_TAKEN; then NOT_ENOUGH_GOLD,
  NOT_BUILD_PHASE. "Needs: Library" comes before the place, because it is the more useful
  answer and does not depend on where the player clicked.
- New `CommandResult` values appended after ROOM_IN_USE (no renumbering): `NO_SUCH_SLOT`,
  `WRONG_SLOT`, `SLOT_CLOSED`, `SLOT_TAKEN`, each with a `CommandText` entry
  (`command_text_test` requires one per value).
- `build_room` logs `[tick, "build_room", id, slot]` with the **resolved** slot, so a replay
  never re-runs the auto-pick. `CommandTable` args `[TYPE_STRING, TYPE_STRING]`.
- Events: ROOM_BUILT {room, slot, cost}, ROOM_SOLD {room, slot, refund} (no `floor`/`cell`).
- Sell: rules unchanged (same day, full refund, not while in use); frees only its slot. A room
  sold and rebuilt the same day may go to another slot.
- Snapshot: `rooms` (id -> slot id) and new `slots_open: PackedStringArray`. The sim never
  reads `ui/` or `assets/`; a UI test checks that every rooms.json slot id has geometry in
  `assets/base/screen.json`.
- The Watch gallery `pin` (Q3): if dropped, the field and `BaseLayout.floor_rows` go; if kept
  as option (b), it becomes a sim rule (§4.1).

### 2.3 Readable refusals (`RoomText.build_refusal`)

| Result | Text |
|---|---|
| SLOT_CLOSED | "Opens at beam L2" (the slot's beam) |
| SLOT_TAKEN | "Taken: Boathouse" |
| WRONG_SLOT, sea room in a regular slot | "Only in the water hut" (names of the sea slots) |
| WRONG_SLOT, regular room in the hut | "Only Boathouse or Gun yard here" (sea room names from data) |
| NO_FREE_SLOT, regular room | "No free place: upgrade the beam" when a higher beam opens one, else "No free place" |
| NO_FREE_SLOT, sea room | "Water hut taken: Boathouse" |
| NO_SUCH_SLOT | "No such place" (a program error; the screen never sends it) |

`RoomText.more_floors_later`, `max_floors`, `floor_opens_at` give way to one
`opens_at(config, sid)` (the slot's beam) and `more_places_later(config, level, room)`.
`slot_tag` shows "SEA" for sea rooms and nothing for the rest.

## 3. Opening rules and prices (owner Q1)

"Regular places" = non-sea slots except tower_1 (Keeper's quarters). There are 10 regular rooms
to buy and 1 sea slot for 2 sea rooms. All rooms with one sea room cost $420 (Boathouse) or
$450 (Gun yard). Tower floors 5 and 6 always open with the beam (the painted tower shows 4-6
open floors; LT-226).

| Scheme | Regular places at L1 / L2 / L3 | When places limit | Extra cost for all rooms | All rooms affordable (all gold / a third of gold to rooms) |
|---|---|---|---|---|
| Today, for reference | floors 3 / 4 / 5, annexes never | 4th floor room needs L2, 5th L3 | L3 $370 | $840 incl. both sea rooms: day 8 / day 18 |
| **A. Everything open** | 13 / 14 / 15 | never (13 > 10) | none | $420-450: day 3-4 / day 11 |
| **B. Beam opens buildings** (recommended) | 7 / 11 / 15 | 8th regular room needs L2 | L2 $120 | $540-570: day 5 / day 13-14 |
| **C. Buy the buildings** | 3 + bought | 4th regular room needs a house or L2 | big house $40 (+4), lean-to $30 (+3), cellars $60 (+3) | $550-580 with all houses: day 5 / day 13-14 |

Honest reading:

- **Where slots limit.** 17 slots, at most 12 rooms standing (13 rooms, one sea room at a time):
  5 slots stay empty in any finished base. Under A slots never limit; under B only a player who
  wants 8 regular rooms before $120 for beam L2 (the bot buys the beam for its own value
  anyway, LT-216: `act` buys lighthouse levels in its day loop); under C slots limit early and
  houses become a real purchase decision.
- **What makes the choice of slot matter.** In play, nothing: any room works the same in any
  place; only the number of open places matters. The choice is the player's arrangement of
  their lighthouse (the picture). Slot bonuses would change that; offered only as Q4, not
  recommended now.
- **What changes against today:** floor rooms no longer need the beam (today a 4th floor room
  needs L2: the bot's resonator row buys L2 for it, LT-216 §1). Under A and B a player can put
  all five occult floor rooms into the big house at L1. The lab measures whether this matters
  (§7).
- **Why B:** no new prices to tune, the padlock keeps its one meaning ("a beam upgrade opens
  this", LT-226 §4.1), the base visibly grows with the beam (lean-to at L2, cellars at L3), and
  the bot needs no new rule (its "no place -> buy the beam" step generalises). Risk: slots are
  almost never a real limit, so the slot choice is cosmetic.
- **Scheme C data** (only if picked): `"groups": {"lean_to": {"cost": 30}, ...}` in rooms.json,
  a new day command `open_building(group)` with its own refusals, `state.groups_open`, a bot
  rule "on NO_FREE_SLOT buy the cheapest closed building, else the beam", and a lab bisect of
  the three prices. About one more code slice.

## 4. Watch gallery, Gun yard chain, swapping the sea room

### 4.1 Watch gallery (owner Q3)

Today the pin is a picture rule only (LT-256 §4). With sticky sim slots there is no "drawn
elsewhere" any more, so the pin either goes or becomes a sim rule:
(a) no pin, the gallery is a regular room (recommended, no exception in the rules);
(b) the gallery may only be built on the highest open tower floor and moves up by itself when
a beam upgrade opens a higher floor (the one exception to sticky slots; refused "Top floor
taken" when that floor holds another room, so a player who filled tower floors 2-4 must wait
for L2 to get Marksman); (c) tower floors only, anywhere, no moving.

### 4.2 Gun yard chain and Harpooners

- Gun yard still needs the Powder store (which needs the Shooting range): unchanged.
- With the Boathouse in the hut, Gun yard is refused "Water hut taken: Boathouse" (and the
  reverse). The build list shows the reason; "Show all" lists both sea rooms.
- Swapping (owner Q2). Today's sale rule makes the sea room final after the first dawn. If Q2
  allows a later sale: a standing Harpooner tower blocks selling the Boathouse (existing
  ROOM_IN_USE: it is the only room opening the Harpooner); Harpooners already hired stay in the
  reserve and can still be posted, none can be hired, dawn arrivals stop (existing rules when a
  crew room is gone). The same for the Gun yard and Coast battery crews. Nothing new is needed
  in the sim except the later-sale rule itself and its refund.

## 5. The board between LT-290 and LT-291

- The sim tells the board only `snapshot.rooms` (id -> slot id) and `slots_open`. LT-291 draws
  the three houses from that (which slots of each group stand open or full).
- `BandAnnexes` stays untouched in this task: it receives no Vector2i entry and hides (its own
  tests feed dictionaries directly and keep passing). The stone huts on the band vanish until
  LT-291; the lighthouse stands alone on its rock ring.
- Band cells freed: 22 cells, all ROCK before and after; tower places 0 changed, path cells 0,
  flood cells 0, lit cells 0. Nothing else read an annex cell (§1).

## 6. The screen

- **Slots:** one flat button per slot from the plan. ROOM: furniture, caption, click selects.
  PLUS ("+"): open, empty, and some unbuilt room of the table may go there by the sea flag
  (needs and gold are shown in the list, not on the slot); click sets the slot filter. FREE:
  open, empty, nothing left that fits (no button). LOCKED (tower) / CLOSED (houses, cellars):
  closed wall or boards with a padlock; one caption per closed group ("Lean-to: beam L2",
  "Cellars: beam L3"), tower floors keep "locked: beam L3". The cliff `yard` and HIDDEN cellars
  go: the cellars are drawn (closed or open).
- **"+" then room:** the right panel title becomes "BUILD in <slot name>" and lists the
  unbuilt rooms that may go there (hut: the sea rooms only; regular slots: no sea rooms), each
  with price, effect, and the greyed refusal for that slot. A click builds there.
- **Room first then slot:** "Show all" lists every unbuilt room. A click on a buildable row
  enters place mode: the valid slots (open, empty, allowed) show "+" with the amber outline,
  the others are dimmed, the info plate says "Choose a place for Library ($40). Esc to
  cancel". One valid place (sea rooms: the hut) builds at once. A row refused for every place
  stays greyed with its reason.
- **Info strip -> info plate:** the strip leaves the cellar row and becomes a dark plate in the
  sky right of the tower, kit px x 690-925, y 336-446 (below the rift's 326, above the hut roof
  at 456, right of the rift crack at 661): selected room or slot name, effect, "Built today /
  Permanent / Built in", Sell. Checked in the mock: it covers only sky.
- **Header:** "Floors N of M used" becomes "Rooms N of M places" (standing rooms incl. built-in
  and sea / open slots).
- **Closed places' price:** under B the caption shows the beam level; under C "$40: build the
  big house" with a button on the boards.
- **Keyboard:** Esc leaves place mode, then clears the slot filter, then closes the screen.
  No other keys (the screen has no keyboard navigation today).
- Cellar pictures `underground_a`, `_b`, `_ladder` are imported (switched on in
  `tools/art/import_base_screen.py`); `yard` is dropped from `screen.json`.

## 7. Bot and lab

- **Slot pick:** `build_room(room, "")`, the data-order auto-pick: deterministic, independent
  of the strategy, and the same in every arm except for which slots are open. So arms differ
  only by the opening rules.
- **No place:** `try_room` on NO_FREE_SLOT for any regular room buys the next beam level (as
  floor rooms did); for a sea room it skips (hut taken). New counter `slot_beams` (beam levels
  bought because no place was free), RUN key and a lab table row.
- **Arms** (20 seeds x 10 strategies = 200 runs each, `--jobs=4`):
  1. `pre`: `baseline` at 9896def (today's rules) in a throwaway worktree;
  2. `post`: `baseline` with the picked scheme;
  3. `lt290_open_all`: every slot beam 1 (scheme A, the "loose" end);
  4. `lt290_tight`: big house upper floor at L2, lean-to and cellars at L3 (5 regular places at
     L1, the "tight" end). Thresholds cannot be doubled, so A and tight are the two halves
     around B (CLAUDE.local.md threshold rule). With scheme C instead: house prices x2 and /2.
- **Metrics:** wave reached mean / median per strategy (does not saturate), lighthouse HP left,
  losses of 20, rooms built, room day medians, beam L2 / L3 day median, `slot_beams`, gold left.
- **Observation that tells arms apart:** `slot_beams` (0 under A, > 0 under tight if places
  ever bind) and the resonator row's beam-L2 day (`pre` buys it for its 4th floor room). If
  `slot_beams` is 0 in every post arm, the result is "places never bind for the bot", which is
  a real finding because the resonator beam day does differ from `pre`.
- **Noise and time:** pooled wave mean +-0.5, one strategy median +-1 (LT-225 §9). LT-225 round 2
  arms took 617-1047 s real each (user/real 3.4, load 5): 4 arms about 45-70 min, one
  background script. Accept the scheme when `post` is within 0.5 wave of `pre`; else the owner
  picks.

## 8. Compatibility

- **Replays:** old 1-argument `build_room` log entries fail the command table's arg check;
  none exist in the repo (golden data is rooms-off; no fixture holds a room command).
- **Golden digests:** unchanged (rooms off in golden data).
- **Modded or old rooms.json** (no `slots`, old `slot`/`side`/`floors_*` keys): refused at load
  with the readable errors of §2.1. No silent conversion, because a default slot list would
  put slot ids into the sim. In-repo copies are migrated: `data/rooms.json`,
  `tests/fixtures/rooms_full.json`, `tools/balance/maps/rooms_v1.rooms.json` (the lt225
  variants patch only costs and keep working), inline room dictionaries in
  `tests/rooms_core_test.gd` and `tests/sim_boundary_api_test.gd`.
- **Tests that will break, and why:** `rooms_core` (floor index / band cell asserts,
  `annex_cell`), `room_sell` (event `floor`/`cell` keys, `floors_used`), `room_pin` (pin is
  gone; slice 1 renamed it `room_rows_test.gd`, keeping the row and old-key checks), `shipped_rooms` (slot/side fields), `sim_boundary_api` (`build_room`
  args, inline rooms), `ui_context` (`build_room` signature), `base_layout`, `base_screen`,
  `base_cutaway`, `painted_lighthouse` (plan signature, yard, hidden cellars, info strip place),
  `base_art` (yard slot, cellar pictures), `bot_rooms` (NO_FREE_SLOT generalised),
  `command_text` (new results need texts), `tools/balance/tests/test_rooms.py` (new RUN key).
  `band_annexes` keeps passing (feeds dictionaries directly).

## 9. Edit map

### Slice 1: sim, config, command, data, bot (one slice)

The room table's shape and its only readers change together; splitting would leave the build
broken in between. `BaseLayout.plan` is rewritten here too (pure, small), so `ui/` compiles;
the screen's interaction waits for slice 2.

| Site | Change |
|---|---|
| `data/rooms.json` | `slots` block (§2.1, Q1 values); `sea` / `built_in`; drop `slot`, `side`, `floors_*`, `pin` per Q3 |
| `sim/defs/rooms_config.gd:15-37` | FIELDS / ROOM_FIELDS, drop SLOT_* / SIDE_* / floors vars; `Slot` class, `slots` |
| `rooms_config.gd:69-140` | parse `slots`, `sea`, `built_in`; old-key errors; :185 `floor_slots_at` -> `slot_open_at(sid, level)`, `allows(room, sid)` |
| `sim/config.gd:438` `_check_rooms` | beam range, built-in slot rules, sea/regular slot existence |
| `sim/core/sim_state.gd:85-89` | `rooms: Dictionary[String, String]`, doc |
| `sim/core/systems/room_system.gd:21-34` | built-in into its slot |
| `room_system.gd:74-158` | drop `floor_slots`, `floors_used`, `band_side`, `annex_cell`; `room_slot` -> built slot; add `slot_open`, `slots_open`, `slot_room`, `auto_slot` |
| `room_system.gd:181-221` | `can_build_room(id, slot := "")`, `build_room(id, slot := "")`, check order §2.2, log resolved slot, event `slot` |
| `room_system.gd:287-303` | ROOM_SOLD `slot` key |
| `sim/api/command_result.gd:60` | append 4 results |
| `sim/api/command_table.gd:38` | `build_room` args `[TYPE_STRING, TYPE_STRING]` |
| `sim/core/simulation.gd:868-916, 1130` | forwarders; drop floor ones, add `slots_open`; snapshot `slots_open` |
| `sim/view/sim_snapshot.gd:35-37`, `sim_reader.gd:157-195`, `sim_driver.gd:182-187` | types, `slots_open`, `can_build_room(id, slot := "")` |
| `ui/ui_context.gd:67`, `scenes/game_ui_context.gd:139`, `scenes/game_commands.gd:126-128` | `build_room(id, slot)` |
| `ui/text/command_text.gd:48-53` | 4 texts |
| `ui/text/room_text.gd:8, 66-111` | refusals §2.3, `opens_at`, `more_places_later`; drop floor helpers |
| `ui/base_layout.gd` (whole) | `plan(config, built, slots_open)`; drop TOWER/HOUSES/SEA/UNDER fill lists, `floor_rows`, `_plan_annexes` |
| `ui/base_screen.gd:438-440, 476, 596-623, 725` | minimal: floors label, plan call, filter by slot, `build_room(id, filter)` (the "+" slot, "" when unfiltered) until slice 2 |
| `tools/bot/bot_strategies.gd:715-735` | `issue("build_room", [room, ""])`; NO_FREE_SLOT on any regular room -> beam; `slot_beams` |
| `tools/bot_runs.gd:108-113, 415-423` | RUN key `slot_beams` |
| `tools/balance/balance.py:480-482`, `tools/balance/tests/test_rooms.py` | table row |
| fixtures (§8) | migrate |

### Slice 2a: screen interaction (`ui/base_screen.gd`, `ui/cutaway_view.gd`)

`_make_tower`, `_refresh_floors`, `_refresh_annexes` (:183, :474, :528) -> one `_refresh_slots`
(a flat button per slot); `_on_plus_pressed` -> `_on_slot_plus(sid)`; place mode in
`_on_build_pressed` (:724); `_input` (:424) Esc order; info plate in `_make_info` (:335);
captions for closed groups in `_refresh_captions` (:582); header text. `cutaway_view.gd:46`:
no HIDDEN cellars.

### Slice 2b: cellar art (independent of 2a)

`tools/art/import_base_screen.py:17, 47-48` switch the 3 underground pictures on, drop `YARD`
(:52, :133-135); regenerate `assets/base/screen.json` and the new `.import` sidecars;
`ui/base_art.gd:25, 111, 187` drop `yard`; `tests/base_art_test.gd`.

## 10. Behaviours for tests

1. Keeper's quarters stands in `tower_1` from construction; `slots_open` at L1 matches the data.
2. `build_room(id, "big_3")` puts the room in `big_3`; the log entry is `[tick, "build_room", id, "big_3"]`.
3. `build_room(id, "")` takes the first open free slot in data order; the log holds that slot id.
4. A second room in a taken slot is refused SLOT_TAKEN and nothing changes (gold, state, events).
5. A regular room in `hut`, a sea room in `big_1`: WRONG_SLOT.
6. A slot whose beam is above the current level: SLOT_CLOSED; after `upgrade_lighthouse` the same build is OK.
7. Unknown slot id: NO_SUCH_SLOT. Check order: ROOM_NEEDS beats any slot refusal.
8. Boathouse in the hut, then Gun yard (chain built): refused (SLOT_TAKEN for "hut", NO_FREE_SLOT for "").
9. Same-day sale frees only that slot; the other rooms keep their slots; the room can be rebuilt elsewhere.
10. ROOM_BUILT / ROOM_SOLD carry `slot`, no `floor` / `cell`.
11. Replay of a log with rooms reproduces `state.rooms` exactly.
12. Config: missing `slots`, an old `slot` key, a bad `beam`, a built-in in a sea slot, a sea room with no sea slot: each a readable error at its path.
13. Snapshot `rooms` holds slot ids; `slots_open` grows with the beam.
14. Bot: NO_FREE_SLOT on a regular room buys the beam; on a sea room it skips; `slot_beams` counts.
15. Screen: "+" on the hut lists only sea rooms; on a regular slot no sea room; a click builds in that slot.
16. Screen: room-first enters place mode; a click on a lit slot builds there; Esc leaves place mode, a second Esc clears the filter, a third closes.
17. Screen: closed groups show one caption with their beam level; cellars are drawn; the info plate does not overlap any slot rect.
18. UI: every rooms.json slot id has geometry in `screen.json`.

## 11. Control candidates (verify reverts code, the test must fail)

1. `build_room` ignores the given slot and auto-picks -> behaviour 2 fails.
2. Drop the SLOT_TAKEN check -> 4 fails.
3. Drop the sea-flag comparison -> 5 fails.
4. `slot_open` always true -> 6 fails.
5. Log `slot` as passed ("") instead of resolved -> 3 fails.
6. `sell_room` compacts later rooms down (old shifting) -> 9 fails.
7. Bot: NO_FREE_SLOT on a regular room skips instead of buying the beam -> 14 fails.
8. Screen: "+" list without the slot filter -> 15 fails.

## 12. Risks

- **Slot choice is cosmetic** under A and B: players may not notice they choose anything.
- **Floor rooms lose their beam gate** (A, B): occult rows may get their rooms cheaper; lab §7.
- **Board looks emptier** between LT-290 and LT-291 (no band huts); LT-291 follows right after.
- **Old configs refused**: any outside rooms.json stops loading until migrated (none known).
- **Watch gallery (b)** would bring the one non-sticky rule and a "Top floor taken" dead end.
- **Sea room final after dawn** (Q2 a): a wrong pick on day 2 stays all run.
- **Info plate vs LT-292 visitors**: the Yith and rift end at y 326, the plate starts at 336;
  the messenger is left of the tower. A later visitor in that sky would need another place.
- **Long slot names** in the panel title wrap ("BUILD in Cellar under the tower").

## 13. Owner questions

### Q1. When do the houses open, and do they cost anything?

The lighthouse screen has 17 places: 6 tower floors, a big house with 4 rooms, a lean-to with
2 floors and an attic, 3 cellars and the water hut. There are 13 rooms; with one sea room at a
time, at most 12 stand, so 5 places always stay empty. What opens the places decides whether
places ever hold the player back. Today only the tower floors are limited (3, then 4 and 5 with
beam upgrades costing $120 and $250); outside rooms have no limit. The picture
`docs/design/LT-290/scheme-b-day6.png` shows option B on day 6.

- **A. Everything open from day 1** (except tower floors 5-6, which open with the beam as now).
  Places never limit: 13 free places for 10 rooms. All rooms by day 3-4 if a player spends
  everything. Benefit: simplest; risk: the beam no longer matters for rooms, the cellars and
  lean-to have no "opening" moment, and placement is purely decoration.
- **B. The beam opens buildings (Recommended).** Day 1: tower floors 2-4 and the big house
  (7 places). Beam L2 ($120): floor 5 and the lean-to (11). Beam L3 ($250): floor 6 and the
  cellars (15). Example: a player with 7 rooms who wants an 8th on day 6 must first buy beam L2.
  No new prices. Benefit: the base grows with the beam, padlocks keep meaning "beam opens this",
  no balance retune expected; risk: the limit rarely bites (the bot builds about 5 rooms), so
  choosing a place stays mostly cosmetic.
- **C. Buy each building.** Day 1: tower floors 2-4 only. Big house $40 (+4 places), lean-to
  $30 (+3), cellars $60 (+3). Example: the 4th room costs its price plus $40 for the big house.
  Benefit: a real choice between a house and a tower; risk: about $130 more in rooms (LT-225
  tuned rooms as a small tax, so a new balance round is needed) and one more code slice.

### Q2. Can the player swap the one sea room later?

Only one of Boathouse (opens Harpooners) and Gun yard (opens Coast battery) fits in the water
hut. Today a room can be sold only on the day it was built (full refund); after that night it is
permanent.

- **A. Final after the first night (Recommended).** Undo on the same day only, as for every room
  now. Example: Boathouse bought on day 2; on day 9 the Gun yard is out of reach for the run.
  Benefit: the pick is a real commitment, no new rule; risk: a wrong pick cannot be fixed.
- **B. Sea room can be sold later for 70%** (the tower resale ratio), only while no Harpooner (or
  Coast battery) tower stands. Hired crew stay in the reserve; no more hiring or dawn arrivals.
  Example: sell the Boathouse for $14, then build the Gun yard for $50. Benefit: room to change
  plans; risk: more to explain, players may flip every few nights.
- **C. Any room can be sold later for 70%** under the same "not in use" rule. Benefit: one rule
  for all; risk: rooms stop being commitments at all.

### Q3. Must the Watch gallery stay at the top of the tower?

Today the gallery (opens Marksman) is drawn on the top open floor wherever the game put it. With
free places, the player picks where every room stands, so "top" would become a real rule.

- **A. No, it is a room like any other (Recommended).** Benefit: one rule, no exceptions;
  risk: a player may put the brass binoculars in a cellar, which looks odd.
- **B. Only on the top open tower floor, and it moves up when the beam opens a higher floor.**
  Example: at L1 it must take floor 4; if floor 4 already holds the Library, Marksman waits for
  beam L2 ($120). Benefit: looks right; risk: the one room that moves, and a possible dead end.
- **C. Tower floors only, any floor, never moves.** Benefit: plausible look, no moving; risk:
  still an exception, and it competes with occult rooms for the 3 tower floors at L1.

### Q4. Should places differ in play?

Today any room works the same in any place (§3). The place could matter, for example: occult
rooms in a cellar hold half their sanity reserve (Ritual chamber 10 -> 5), or a room in the
tower gives its crew +1 bed.

- **A. No, places are only the picture (Recommended).** Benefit: nothing to learn or balance;
  risk: placing rooms is decoration.
- **B. Yes, one small bonus per building**, designed and measured in a later task. Benefit: the
  choice of place means something; risk: a balance round and screen text for each bonus; the
  "any room in any place" freedom then has a best answer players will look up.

## 14. Owner decisions (2026-12-28)

- Q1: "Дома открывает луч (Recommended)" (scheme B, the beam values of §2.1).
- Q2: "Нет, выбор окончательный (Recommended)" (option A: same-day undo only).
- Q3: "Нет, как все комнаты (Recommended)" (option A: the pin goes, field and picture rule).
- Q4 and the rest of the design: "Да, без бонусов мест (Recommended)" (option A).
- The mock leaves out the beam/oil strip; it stays at the top left as in LT-226 §5.
