# LT-211: Day-phase base building (lighthouse rooms, unlocks, people)

Owner vision (2026-12-07, epic "Lighthouse base and story"): by day the player builds rooms
inside the lighthouse and annexes on the rock around it. Rooms unlock towers and upgrades. People
arrive as rooms grow and are a resource for towers. This is revision 3, with every owner answer
of 2026-12-07 and 2026-12-08 applied (§0). No open questions remain.

What exists and is extended, not replaced:

- **Crew (LT-32, `data/crew.json`, `CrewSystem`).** Four mundane towers need men of their own
  kind (riflemen 2, harpooners 2, sappers 2, gunners 3). Men are hired by day for gold ($20-30)
  into a reserve per kind; a build takes its men from the reserve and hires the rest on the spot.
  At night the reserve stands as temporary posts that leave at dawn. No wage, no losses.
- **Day phase (LT-5, LT-27).** `Phase.BUILD` with a 40 s timer (`waves.json build_phase_seconds`);
  calling the night early sets the night luck `1 + 0.02 x whole seconds left` (max 1.8), which
  multiplies the drop weight of every relic except the cheapest. All purchases are day-only.
- **Economy.** Start 1000 gold, dawn bonus 50 + 10 x wave, relic sales; the lighthouse beam has
  levels 1-3 ($120, $250); the barricade cap grows with the beam level.
- **Towers.** 10 towers, each L1, L2 and two L3 branches `a` / `b`. Occult towers pay with the
  sanity cap (`sanity_reserve`, 5-12 of 100), not with crew.
- **Waves.** 10 waves today; LT-218 (0.25.0) doubles them to 20 with very easy first waves (§5).

Out of scope: the map (LT-210, final footprint taken from it in §2), the 3D look (LT-217),
story progression (LT-212), the 20-wave data (LT-218), any code change now. The tasks in §11 go to
a later batch, after 0.25.0.

## 0. Decisions (owner)

2026-12-07, first round:

- Q1: "Старт с 4 башен". **Superseded the same day** by the owner's update, verbatim: "по идее у
  нас изначально должна быть открыта лишь одна башня - самая базовая, с райфлменом. А все
  остальные будут раскрываться после построек. Количество волн надо удвоить и первые волны
  сделать - очень простыми, с минимальным количеством врагов." Applied: only the rifleman is open
  at the start; rooms open the other 9 towers (§3); the wave doubling became LT-218 (§5).
- Q2: "Надо сделать правила для карты. Маяк будет большой и занимать сразу 4 клети, с каждой
  стороны должна быть по одной тропинке к маяку. Вокруг маяка - ближайшие 2 ряда гексов - это
  скалы, на которых можно строить только строения днем для апгрейда". Applied in §2 with
  LT-210's final cells.
- Q3: "Найм только при своей комнате". Applied in §4.
- Q4: "Пусть тир открывает \"гангстеров\", а для открытия снайперов - надо продумать другую
  комнату". Applied: the Shooting range opens Gangsters; the Watch gallery opens Marksman (NQ5).
- Q5: "«Посвящённые» для Круга призыва". Applied: Initiates («Посвящённые») crew the existing
  Summoning Circle; no new tower.
- Q6: "Убрать таймер дня". Applied in §6.

2026-12-08, second round:

- NQ1: "Встроенные «Покои смотрителя» (Recommended)". Applied: Keeper's quarters come with the
  lighthouse (§3).
- NQ2: "$300 (Recommended)". Applied: starting gold $300.
- NQ3: "Часть комнат сюжетные, часть сразу за деньги. Сперва делаем просто за деньги и дерево
  открытий, а потом добавим сюжет и отбалансим". Applied: v1 is money plus the unlock tree only;
  §3.1 marks the story-gating candidates for LT-212.
- NQ4: "Удачу даёт комната". Applied: the Shrine gives the night luck (§3, §6).
- NQ5: "«Смотровая галерея» после Тира (Recommended)". Applied (§3).
- From the LT-217 note: "Высота постоянная, будем смотреть на отдельном \"увеличенном экране\",
  маяк в разрезе и там заполнять помещения + делаать пристройки". Applied: §7 is a separate
  zoomed-in cross-section screen; the side-panel tabs of revision 2 are gone.
- Coordinator relay: the footprint is final (LT-210, §2); the 20-wave curve is LT-218 in 0.25.0,
  before rooms; §5 is its input.

## 1. Model in one paragraph

A **room** is a one-off day purchase: a **floor** inside the lighthouse or an **annex** on a
rock-band cell. A room can do up to four things, each a data field: **unlock** towers or L3
branches, **bring people** of one crew kind (a few arrive every dawn, up to its beds, and that
kind can be hired for gold while the room stands), **reserve sanity** (occult rooms, like occult
towers), and **set the night luck** (the Shrine). People are the existing crew reserve. With no
`data/rooms.json` (or `enabled: false`) every tower is open and hiring works as today: that is
the lab's control arm and the fixture for most tests.

## 2. Lighthouse footprint and annex cells (final, LT-210)

- The lighthouse covers 4 cells in a diamond: **(28,7), (28,8), (29,8), (28,9)**.
- The 2 rings of hexes around it are rock: **22 rock-band cells** for annexes (LT-210 lists them;
  the path cells below are not among them). No tower, post or barricade stands on the band.
- **Land path** from the west: (26,8) -> (27,8). **Sea path** from the east: (31,8) -> (30,8).
  Annexes never stand on a path cell, so they never change a route or a flood.
- The player does not pick an annex cell. Each annex has a side (`land`, `sea`, or `any`) and
  takes the free band cell of that side nearest the lighthouse (ties: lower row, then lower
  column); the board shows it there and LT-217 draws it against the building. The 7 annexes in
  §3 use 7 of the 22 cells.
- Effect on today's play: the cells next to the lighthouse, today the strongest tower spots
  (LT-168 §4.4), are rock; the nearest tower cells are 3 steps out. LT-210's own lab run measures
  that.

## 3. Rooms, unlock tree and pacing

### 3.1 Room list (starting numbers for the lab)

`floor` = inside; `annex` = on the rock band (side in brackets). "Story later" marks the rooms
that LT-212 may gate behind a story beat (NQ3); in v1 every room is bought with money.

| tier | room | slot | cost | opens / does | people (hire + dawn arrivals) | needs | story later |
|---|---|---|---|---|---|---|---|
| 0 | Keeper's quarters | built in | free | Rifleman | riflemen, +1 / dawn, 4 beds | - | - |
| 1 | Boathouse | annex (sea) | $60 | Harpooner | harpooners, +1 / dawn, 4 beds | - | - |
| 1 | Shooting range | annex (land) | $80 | Rifleman L3 b Gangsters | - | - | - |
| 1 | Lamp shed | annex (any) | $60 | Searchlight | - | - | - |
| 1 | Sigil room | floor | $80, sanity cap -5 | Elder Sign | - | - | yes |
| 2 | Shrine | annex (land) | $120 | night luck x1.8 (§6) | - | Sigil room | yes |
| 2 | Powder store | annex (land) | $100 | Dynamite crew | sappers, +1 / dawn, 4 beds | Shooting range | - |
| 2 | Watch gallery | floor (top) | $100 | Rifleman L3 a Marksman | - | Shooting range | - |
| 2 | Library | floor | $100 | Necronomicon Reader | - | Sigil room | yes |
| 3 | Ritual chamber | floor | $150, sanity cap -10 | Summoning Circle | initiates, +1 / dawn, 4 beds | Library | yes |
| 3 | Gun yard | annex (sea) | $150 | Coast battery | gunners, +1 / dawn, 3 beds | Powder store | - |
| 3 | Tillinghast's laboratory | floor | $150 | Tillinghast Resonator | - | Library, Lamp shed | yes |
| 3 | Observatory | annex (any) | $180 | Silver Key Gate | - | Library | yes |

Story candidates are the occult and lore rooms (a stranger brings the book, the cult finds the
crypt, Tillinghast arrives); the mundane rooms stay bought with money in every mode.

Rules:

- **Floors.** 3 at beam level 1, +1 per beam upgrade (3 / 4 / 5). The Keeper's quarters are the
  ground floor and take none. There are exactly 5 floor rooms, so **every tower is reachable**,
  but the fourth and fifth floor rooms need both beam upgrades ($120 + $250); until then the
  player picks 3 of them. The Watch gallery is always drawn at the top (the lamp gallery); other
  floor rooms fill from the bottom.
- One of each room. Built by day, instantly, for gold (plus the sanity reserve where listed,
  applied like an occult tower's: a cap taken to 0 starts madness). Built today: full refund the
  same day (the LT-169 rule for towers); after dawn a room is permanent. Rooms have no HP.
- Only the rifleman's L3 branches are locked; every other tower's L2 and L3 branches come with it.
- Later ideas, not v1: training room (posts +25 % damage), alchemist workshop (oil), infirmary.

### 3.2 Unlock tree

```
Keeper's quarters (built in) -> Rifleman, riflemen hire
Shooting range -> Gangsters --+-> Powder store -> Dynamite crew, sappers -> Gun yard -> Coast battery, gunners
                              +-> Watch gallery (floor) -> Marksman
Boathouse -> Harpooner, harpooners
Lamp shed -> Searchlight ---------------------------------------------+
Sigil room (floor) -> Elder Sign --+-> Shrine -> night luck x1.8       |
                                   +-> Library (floor) -> Necronomicon -+-> Tillinghast's laboratory (floor) -> Resonator
                                                     +-> Ritual chamber (floor) -> Summoning Circle, initiates
                                                     +-> Observatory -> Silver Key Gate
Beam level 2 / 3 -> 4th / 5th floor
```

### 3.3 When each room becomes affordable (sketch)

Income model: start $300, dawn bonus 50 + 10 x wave, relics ignored (they only add). Cumulative
gold after night n: 0: 300, 4: 600, 8: 1060, 12: 1680, 16: 2460, 20: 3400. All rooms plus both
beam upgrades cost $1700. Night after which the whole chain up to a room is paid, in one
plausible order (computed, not tuned):

| room (in order) | chain total | all gold to rooms | 60 % of gold to rooms |
|---|---|---|---|
| Boathouse | $60 | day 1 | day 1 |
| Shooting range | $140 | day 1 | day 1 |
| Lamp shed | $200 | day 1 | night 1 |
| Sigil room | $280 | day 1 | night 3 |
| Shrine | $400 | night 2 | night 5 |
| Powder store | $500 | night 3 | night 7 |
| Watch gallery | $600 | night 4 | night 8 |
| Library | $700 | night 5 | night 9 |
| beam level 2 | $820 | night 7 | night 11 |
| Ritual chamber | $970 | night 8 | night 12 |
| Gun yard | $1120 | night 9 | night 14 |
| beam level 3 | $1370 | night 11 | night 16 |
| Tillinghast's laboratory | $1520 | night 12 | night 17 |
| Observatory | $1700 | night 13 | night 18 |

A player who splits the gold reaches the full roster around night 17-18 of 20, tier 1 in the
first nights.

## 4. People (owner Q3, Q5, NQ1)

- **People are the crew reserve.** Kinds: riflemen, harpooners, sappers, gunners (today) and
  **Initiates** («Посвящённые», new), the crew of the Summoning Circle: 2 per circle, hire $30, so
  its build is $100 frame + 2 x $30 = $160 as today with an empty reserve. Initiates do not stand
  as night posts in v1 (a post is plain riflemen).
- **Hiring only with the room.** A kind can be hired for gold only while its room stands
  (riflemen: the Keeper's quarters, always). A build of a crewed tower whose kind cannot be hired
  takes men from the reserve only and is refused when they are short (`NO_HIRE`). Every room that
  opens a crewed tower is also that kind's people room, so for an open tower this never bites; it
  matters for story mode (people without a room, LT-212).
- **Arrival at dawn** (after posts return): for each people room, if the men of its kind (reserve
  + on towers) are below its beds, `min(arrive, beds - men)` join the reserve (event reason
  `"arrive"`). No RNG. Example: Boathouse built on day 2 with no harpooners: dawn 2 -> 1, dawn 3
  -> 2; a harpoon tower takes both; dawn 4 -> 1. Hired men count against the beds, so hiring and
  arrivals never stack past them; hiring itself has no bed limit.
- **Upkeep: none** (LT-32 Q7 kept). **Assignment** stays automatic (a build takes men, a sale
  returns them, free men stand as posts at night).

## 5. The 20-wave run: input for LT-218

LT-218 (0.25.0, before rooms) doubles the run and owns the data. This curve is its input, written
for a rifleman-only start; the later batch (§11 task 7) re-tunes waves 1-10 on top of LT-218 once
rooms exist. Proposal: **waves 11-20 are today's waves 1-10 unchanged** (renumbered; fronts,
rifts and floods kept) and **waves 1-10 are new**, one new thing per night (`hp_mult` 1):

| wave | front | enemies | new thing | opens around then (60 % pace) |
|---|---|---|---|---|
| 1 | land | 3 cultists | - | rifleman, 2-3 tier-1 rooms |
| 2 | sea | 3 cultists | the sea front | |
| 3 | land | 5 cultists | | Elder Sign |
| 4 | sea | 4 cultists, 2 deep ones | fast pack | |
| 5 | land | 8 cultists | | Shrine |
| 6 | sea | 4 cultists, 2 hybrids | armour 2 | |
| 7 | land | 8 cultists; rift: 1 site, 2 cultists | rifts | Dynamite crew |
| 8 | sea | 4 hybrids; flood volume 10, 2 deep ones | floods | Marksman |
| 9 | land | 10 cultists, 3 hybrids, 3 night-gaunts | flyers | Necronomicon |
| 10 | sea | 6 hybrids, 4 deep ones, 3 night-gaunts | | |
| 11-20 | as today | today's waves 1-10 | shoggoth at 17 and 19 | Circle 12, Coast battery 14, Resonator 17, Silver Key 18 |

The rifleman hits every enemy, flyers too, so a rifleman-only player always has an answer.
Data that counts waves shifts by 10: night-gaunt `tower_lift.from_wave` 6 -> 16, and any
`from_wave` in rift or flood rules. The dawn bonus reaches $250 on the last dawn (50 + 10 x 20);
LT-218's lab watches it (variant `per_wave` 5). Suggested LT-218 target: a rifleman-only bot
loses 0 of 20 seeds before wave 10.

## 6. No day timer, luck from the Shrine (owner Q6, NQ4)

- The day lasts until the player presses **Call night**. `build_phase_seconds` becomes optional:
  absent or 0 = no timer (shipped); a positive value keeps today's timer and early-call luck
  (test fixtures and old lab variants keep working).
- **Night luck = 1.0 without the Shrine, 1.8 with it** (`rooms.json` field `night_luck` on the
  Shrine; 1.8 is today's maximum). Example: before the Shrine, rare relics drop with base weight;
  after it, as often as for a player who calls the night at once today. Fallout: without the
  Shrine relic income is lower than today's for everyone, the bot included; the lab measures it
  (§8) and may move the Shrine to tier 1 or lower its price.

## 7. Day mode: the base screen (1280x720)

The rooms are built on a separate zoomed-in **base screen**: the lighthouse in cross-section,
floors stacked inside and annexes at its foot on the rock, land side left and sea side right. It
replaces the board while open (the board view is not drawn); the lighthouse height is fixed
(LT-217). Opened by day with the HUD button "Base" or a click on the lighthouse; closed with
"Back to map" or Esc. The beam and oil stay on the map's lighthouse panel.

```
+--------------------------------------------------------------------------------------------------+
| Day 5   Gold 212   Oil 4/16   Sanity 78   Luck x1.0          [ Back to map ]   [ Call night ]   |
+-------------------------------------------------------------------+------------------------------+
|                          ___                                      | BUILD                        |
|                         /   \   lamp                              |  Floors 3 of 3 used          |
|                        |=====|                                    |  Watch gallery  $100  FLOOR  |
|                        | [5] |  locked: beam level 3              |   opens Marksman             |
|                        | [4] |  locked: beam level 2              |   no free floor: upgrade beam|
|                        | Lib |  Library (Necronomicon)            |  Shrine         $120  ANNEX  |
|                        | Sig |  Sigil room (Elder Sign)           |   night luck x1.8            |
|                        | [+] |  empty floor: click to build       |  Powder store   $100  ANNEX  |
|   LAND                 | KQ  |  Keeper's quarters                 |   opens Dynamite crew        |
|  [Range][Lamp] [+]  ___|_____|___  [+]  [Boat]               SEA  |  Ritual chamber $150  FLOOR  |
|  ~~~~~ rock ~~~~~~~~~~~ path ~~~~~~~ path ~~~~~~~~~~~ rock ~~~~~~ |   no free floor              |
|                                                                   | --- People ---------------   |
|  hover a room: what it opens, its people, beds, +N at dawn        |  Riflemen  3 free, 4 on duty |
|                                                                   |   beds 4, +1 at dawn  [Hire] |
|                                                                   |  Harpooners 1 free, 2 on duty|
|                                                                   |   beds 4, +1 at dawn  [Hire] |
+-------------------------------------------------------------------+------------------------------+
```

- **Left, the cut-away (about 900 x 610 px):** each floor slot is a button: a built room shows its
  name and what it opened; an empty floor shows "+" (click: the build list filters to floor
  rooms); locked floors show the beam level they need. Annexes sit on the rock at the foot, land
  annexes left of the base, sea annexes right; "+" on either side filters the list to that side.
- **Right, the build list and People (about 340 px):** every room not built yet, with price, slot
  kind, effect line, and the refusal greyed ("Needs: Library", "No free floor: upgrade the beam",
  "Not enough gold"). People is today's crew panel plus beds and "+N at dawn"; the footer "Crew"
  button opens the base screen at People.
- **On the map**: the tower picker shows locked towers greyed with "Needs: <room>"; the tower panel
  greys a locked L3 branch the same way; the HUD has no day countdown.
- Grey-box first (rectangles and labels); LT-217 supplies the cut-away art later.

## 8. Bot and balance lab (LT-216)

- **Bot room rule (automatic, no per-strategy list):** when a build or upgrade the strategy wants
  (its `cycle` and `branches`) hits a locked target, the bot buys the room that opens it,
  prerequisites first; if that room needs a floor and none is free, it buys the next beam level
  first (its existing lighthouse policy); otherwise it saves, as for towers today. A tunable
  `shrine_night` (default 3): from that night on the bot buys the Shrine when it can.
  What today's strategies then need: `mundane` Boathouse, Shooting range, Watch gallery (branch
  a); `occult`, `madness` Sigil room, Library; `circle`, `gate`, `resonator` a tier-3 room after
  the Library (resonator also the Lamp shed); `demolition`, `battery` the range / powder store /
  gun yard chain; `light` Lamp shed and Boathouse. A lab variant may give the bot rifleman branch
  b (open after the range only) instead of a.
- `hire_reserve` picks the cheapest kind among kinds whose room stands.
- RUN lines add `rooms` (id -> night built), `room_gold`, `arrivals` (men per kind),
  `locked_waits` (days the bot saved for a room); `wave reached` is out of 20.
- **No past lab result compares directly** (rooms, $300, 20 waves, new map). Arms of the first
  rooms run, in order:
  1. LT-218's 20-wave data, rooms off (all towers open, today's hiring, luck 1.8): the reference;
  2. + rooms on, start $300: the new baseline `rooms_v1`;
  3. `rooms_v1` with the Shrine free from day 1: the luck effect.
  Then the local rules: room costs x2 and /2 (all at once, then per tier), start gold x2 and /2,
  Shrine price x2 and /2. Metrics: losses, wave reached, lighthouse HP left, the night each room
  was bought, gold left at the end.
- **Tests.** 86 test files load data; tests that build non-rifleman towers on live data would hit
  `LOCKED`. Rule: fixtures run with rooms off (no rooms.json in the fixture, or a helper that
  disables it), plus dedicated rooms tests. Golden replay/trace must use fixture data, not
  `data/`, or be regenerated once in the code slice (check first).

## 9. Owner questions

None open. All answers are in §0.

## 10. Edit map (later batch)

Functions to change (line ranges on `release-0.25.0`; LT-210 and LT-218 land first and may move
them):

- `sim/defs/crew_config.gd` `_parse_kind`: optional `post: false`; `data/crew.json` gets a
  `summoning_circle` row "Initiates" (2 per tower, hire $30). Tower branches stay a/b
  (`sim/defs/tower_def.gd` unchanged); locks live in rooms.json.
- New `sim/defs/rooms_config.gd`: `{enabled, floors_base, floors_per_beam_level, rooms: {id: {name,
  slot: "floor"|"annex"|"built_in", side?: "land"|"sea"|"any", cost, sanity_reserve?, night_luck?,
  needs?, opens?: ["tower:<id>", "branch:<tower>.<a|b>"], people?: {kind, arrive, beds},
  story?: bool}}}` (`story` is a marker only in v1). Cross-checks: kinds exist, targets exist, no
  `needs` cycle, every tower is open at the start or opened by some room. `sim/config.gd` 22-36,
  loading near 148, `crew_on` 197-206 -> `rooms_on`.
- New `sim/core/systems/room_system.gd`: `can_build_room(id)` / `build_room(id)` (annex cell
  chosen by the §2 rule from the map's band cells), dawn arrivals, `locked(target)`,
  `can_hire_kind(kind)`, `night_luck()`; `sim/core/sim_state.gd` 32-66 (`rooms`: id -> floor
  index or cell).
- `sim/core/simulation.gd`: `can_build` 168-189 (`LOCKED`), `upgrade_branches` 272-279 (hide a
  locked branch), `can_upgrade` 312-338 (`LOCKED`), `call_wave` 443-460 (luck from rooms when no
  timer), `on_dawn` 640-652 (arrivals after `_crew.on_dawn`), crew facade 786-810, snapshot near
  1010.
- `sim/core/systems/crew_system.gd`: `build_price` 45-56 and `can_hire` 73-84 (hire only with the
  room, `NO_HIRE`), `can_deploy` 100-118 (`post: false`), `_change` 187-190 (`"arrive"`).
- `sim/core/systems/economy_system.gd` `early_night_luck` 92-101 (no timer: luck from
  `RoomSystem.night_luck()`, 1.0 without the Shrine).
- `sim/core/wave_director.gd` `tick` 44-52 and `_begin_build` (no countdown when
  `build_phase_seconds` is 0 or absent); the waves parser (optional field). Check first whether
  LT-218 already did this.
- `sim/core/systems/sanity_system.gd` `change_reserve` 153 takes a SimTower: add a non-tower entry
  point for room reserves.
- Map: read the band cells and their side from LT-210's map data (no generator change here).
- `sim/api/command_table.gd` 11-27 (`build_room` [String]), `sim/api/sim_event.gd` (`ROOM_BUILT
  {room, floor | cell, cost}`), `sim/api/command_result.gd` (`UNKNOWN_ROOM`, `ALREADY_BUILT`,
  `ROOM_NEEDS`, `NO_FREE_SLOT`, `LOCKED`, `NO_HIRE`), `sim/view/sim_reader.gd`, `sim_snapshot.gd`.
- UI: new `ui/base_screen.gd` (+ scene: cut-away, build list, People), opened from `ui/hud.gd`
  (a "Base" button; crew button 122-127 opens it at People; no day countdown) and from a
  lighthouse click (`ui/side_panel.gd` view wiring); `ui/crew_panel.gd` reused as the People
  section; `ui/tower_picker.gd` `_row` 263 / `refresh` 375 (locked rows greyed);
  `ui/tower_panel.gd` 100 (locked branch); `ui/ui_context.gd` 52-66 (`build_room`, `open_base`).
  The game scene hides the board view while the base screen is open.
- Bot/lab: `tools/bot/bot_strategies.gd` `act` 82, `lighthouse_next` 150, `hire_reserve` 364,
  `next_upgrade` 427 (room-first rule, floor -> beam, `shrine_night`);
  `tools/bot/strategy_table.gd`; `tools/bot_runs.gd` RUN keys (75-96 docs, 197 print);
  `tools/balance/README.md`.
- Data: new `data/rooms.json`; `data/crew.json`; `data/economy.json` (`starting_gold` 300).

Read for context: `docs/design/LT-32-crew.md` §2-§5, `LT-176-barricades.md` §1-§2,
`LT-210-spit-map.md` (band cells, sides), `LT-217-lighthouse-3d.md` (cut-away), LT-218's note,
`tests/build_phase_test.gd` (early-call tests move to a timer fixture).

## 11. Implementation tasks (later batch; one exit criterion each)

1. **Rooms core (code).** rooms.json, RoomSystem, `build_room` for floors and annexes (the §2 cell
   rule), dawn arrivals, locks for towers and branches, hiring only with the room. Exit: with
   rooms.json absent the golden replay and trace are byte-identical, and a sim test sees the
   Harpooner refused (`LOCKED`) before the Boathouse and built after it, with the Boathouse on the
   nearest free sea-side band cell.
2. **No day timer, Shrine luck (code).** Exit: with `build_phase_seconds` absent a sim test stays
   in day for 10 000 ticks and `call_wave` sets luck 1.0 without the Shrine and 1.8 with it; with
   40 the build-phase tests pass unchanged.
3. **Initiates for the Summoning Circle (code + data).** Exit: a sim test builds the Ritual
   chamber, gets 2 initiates over 2 dawns, and a circle built then takes both.
4. **Base screen (code).** Cut-away, build list, People, locked rows on the map, no countdown.
   Exit: a window screenshot at 1280x720 (`-- --mute`) shows the base screen with a built Library,
   an empty floor "+", two locked floors and the Watch gallery greyed "No free floor".
5. **Tests (tests slice).** Behaviours of 1-4, 6-8 controls. Exit: every control fails when its
   fix is reverted in a throwaway worktree.
6. **Bot and lab support (code, LT-216).** Room-first rule, `shrine_night`, RUN keys. Exit: a lab
   run of every strategy on `rooms_v1` prints `rooms` with the night each was built, and the
   rooms-off arm's RUN lines equal the same data run without the rule.
7. **First rooms balance pass (measure).** The three arms of §8, then x2 and /2 on room costs,
   start gold and the Shrine price; re-tune LT-218's waves 1-10 if rooms make them too hard.
   Exit: a table of losses, wave reached and lighthouse HP left per arm, with proposed numbers for
   the owner.
8. **Cut-away art and annexes (LT-217 follow-up).** Exit: a screenshot of the base screen with
   LT-217's cut-away art and a built Boathouse annex on the sea side.
