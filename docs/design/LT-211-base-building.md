# LT-211: Day-phase base building (lighthouse rooms, unlocks, people)

Owner vision (2026-12-07, epic "Lighthouse base and story"): by day the player builds rooms
inside the lighthouse and on the rock around it. Rooms unlock towers and upgrades. People arrive
as rooms grow and are a resource for towers. Revision 2 applies the owner's answers of
2026-12-07 (§0): the game starts with the rifleman only, the run has 20 waves with a very easy
start, the day has no timer.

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
- **Waves.** 10 waves, alternating land / sea fronts, with rifts (land) and floods (sea).

Out of scope: the exact map cells (LT-210), the 3D look (LT-217), story progression (LT-212),
any code change now. Everything below goes to a later batch, not 0.25.0.

## 0. Decisions (owner, 2026-12-07)

- Q1 (answer): "Старт с 4 башен". **Superseded the same day** by the owner's update, verbatim:
  "по идее у нас изначально должна быть открыта лишь одна башня - самая базовая, с райфлменом. А
  все остальные будут раскрываться после построек. Количество волн надо удвоить и первые волны
  сделать - очень простыми, с минимальным количеством врагов." Applied: only the rifleman is open
  at the start; rooms open the other 9 towers (§3); 20 waves, the first ones very easy (§5).
- Q2, verbatim: "Надо сделать правила для карты. Маяк будет большой и занимать сразу 4 клети, с
  каждой стороны должна быть по одной тропинке к маяку. Вокруг маяка - ближайшие 2 ряда гексов -
  это скалы, на которых можно строить только строения днем для апгрейда". Applied in §2.
- Q3, verbatim: "Найм только при своей комнате". Applied in §4: a crew kind can be hired for
  gold only while its room stands.
- Q4, verbatim: "Пусть тир открывает \"гангстеров\", а для открытия снайперов - надо продумать
  другую комнату". Applied: the Shooting range opens the existing Gangsters branch (no new
  branch); the Watch gallery is proposed for Marksman (§3, question NQ5).
- Q5, verbatim: "«Посвящённые» для Круга призыва". Applied: friendly cultists are Initiates
  («Посвящённые»), the crew of the existing Summoning Circle; no new tower.
- Q6, verbatim: "Убрать таймер дня". Applied in §6: the night starts only on "Call night"; the
  replacement for the early-call luck is question NQ4.

## 1. Model in one paragraph

A **room** is a one-off day purchase that stands in a **slot**: an inside floor of the
lighthouse or a rock cell of the band around it. A room can do three things, each a data field:
**unlock** towers or L3 branches, **bring people** of one crew kind (a few arrive every dawn, up
to the room's beds, and that kind can be hired for gold while the room stands), and **reserve
sanity** (occult rooms, like occult towers). People are the existing crew reserve. With no
`data/rooms.json` (or `enabled: false`) every tower is open and hiring works as today: that is
the lab's control arm and the fixture for most tests.

## 2. Lighthouse footprint and anchors (owner Q2)

The owner's rule, as read here (LT-210 owns the exact cells, LT-217 the 3D anchors):

- The lighthouse covers **4 cells** (`L1..L4`, a compact block in the centre column band).
- Around it, the **2 nearest rings of hexes are rock** (the "rock band": about 20-26 cells for a
  4-cell block; LT-210 computes the list). On the rock band only **day-built rooms** stand: no
  tower, no post, no barricade.
- **One path per front** reaches the lighthouse: one from the land (west), one from the sea
  (east), read as the two existing fronts. Each path crosses the band (2 cells per path); a room
  never stands on a path cell, so rooms never change a route or a flood.
- This note needs **at least 7 free band cells** (6 band rooms in §3 plus one spare). Inside rooms
  are not cells: they are floors of the building.

Effect on today's play: the cells next to the lighthouse, today the strongest tower spots (they
see both trunks, LT-168 §4.4), become rock; the nearest tower cells move 3 steps out. The lab
measures that with LT-210's map alone first (§8).

## 3. Rooms, unlock tree and pacing

### 3.1 Room list (starting numbers for the lab)

`floor` = inside room; `band` = outside room on a rock cell the player picks.

| tier | room | slot | cost | opens | people (hire + dawn arrivals) | needs |
|---|---|---|---|---|---|---|
| 0 | Keeper's quarters | built in (no slot) | free | Rifleman | riflemen, +1 / dawn, 4 beds | - |
| 1 | Boathouse | band | $60 | Harpooner | harpooners, +1 / dawn, 4 beds | - |
| 1 | Shooting range | band | $80 | Rifleman L3 b Gangsters | - | - |
| 1 | Lamp shed | band | $60 | Searchlight | - | - |
| 1 | Sigil room | floor | $80, sanity cap -5 | Elder Sign | - | - |
| 2 | Powder store | band | $100 | Dynamite crew | sappers, +1 / dawn, 4 beds | Shooting range |
| 2 | Watch gallery | floor | $100 | Rifleman L3 a Marksman | - | Shooting range |
| 2 | Library | floor | $100 | Necronomicon Reader | - | Sigil room |
| 3 | Ritual chamber | floor | $150, sanity cap -10 | Summoning Circle | initiates, +1 / dawn, 4 beds | Library |
| 3 | Gun yard | band | $150 | Coast battery | gunners, +1 / dawn, 3 beds | Powder store |
| 3 | Tillinghast's laboratory | floor | $150 | Tillinghast Resonator | - | Library, Lamp shed |
| 3 | Observatory | band | $180 | Silver Key Gate | - | Library |

Rules:

- **Floors.** 3 at beam level 1, +1 per beam upgrade (3 / 4 / 5). There are exactly 5 floor
  rooms, so **every tower is reachable**, but the fourth and fifth floor rooms need both beam
  upgrades ($120 + $250); until then the player chooses 3 of them. Band rooms are limited only by
  free rock cells (enough for all).
- One of each room. Built by day, instantly, for gold (plus the sanity reserve where listed,
  applied like an occult tower's: a cap taken to 0 starts madness). Built today: full refund the
  same day (the LT-169 rule for towers); after dawn a room is permanent. Rooms have no HP.
- Only the rifleman's L3 branches are locked; every other tower's L2 and both L3 branches come
  with the tower.
- Later ideas, not v1: training room (posts +25 % damage), alchemist workshop (oil), infirmary.

### 3.2 Unlock tree

```
Keeper's quarters (built in) -> Rifleman, riflemen hire
Shooting range -> Gangsters --+-> Powder store -> Dynamite crew, sappers -> Gun yard -> Coast battery, gunners
                              +-> Watch gallery (floor) -> Marksman
Boathouse -> Harpooner, harpooners
Lamp shed -> Searchlight ------------------------------------------+
Sigil room (floor) -> Elder Sign -> Library (floor) -> Necronomicon -+-> Tillinghast's laboratory (floor) -> Resonator
                                              +-> Ritual chamber (floor) -> Summoning Circle, initiates
                                              +-> Observatory -> Silver Key Gate
Beam level 2 / 3 -> 4th / 5th floor
```

Two lines through the tree: the **mundane line** (range, powder store, gun yard) and the
**occult line** (sigil room, library, then three tier-3 rooms). Boathouse and Lamp shed are side
branches. The tier-3 occult floor rooms compete with the Watch gallery for floors until the beam
is upgraded twice.

### 3.3 When each room becomes affordable (sketch)

Income model: start gold $300 (NQ2), dawn bonus 50 + 10 x wave, relics ignored (they only add).
Cumulative gold after night n: 0: 300, 4: 600, 8: 1060, 12: 1680, 16: 2460, 20: 3400. All rooms
plus both beam upgrades cost $1580. Night by which the whole chain up to a room is paid, in one
plausible order (computed, not tuned):

| room (in order) | chain total | all gold to rooms | 60 % of gold to rooms |
|---|---|---|---|
| Boathouse | $60 | day 1 | day 1 |
| Shooting range | $140 | day 1 | day 1 |
| Lamp shed | $200 | day 1 | night 1 |
| Sigil room | $280 | day 1 | night 3 |
| Powder store | $380 | night 2 | night 5 |
| Watch gallery | $480 | night 3 | night 6 |
| Library | $580 | night 4 | night 8 |
| beam level 2 | $700 | night 5 | night 9 |
| Ritual chamber | $850 | night 7 | night 11 |
| Gun yard | $1000 | night 8 | night 12 |
| beam level 3 | $1250 | night 10 | night 15 |
| Tillinghast's laboratory | $1400 | night 11 | night 16 |
| Observatory | $1580 | night 12 | night 17 |

A player who splits the gold reaches the full roster around night 16-17 of 20, and tier 1 in the
first nights. Whether rooms also wait for a night number is NQ3.

## 4. People (owner Q3, Q5)

- **People are the crew reserve.** Kinds: riflemen, harpooners, sappers, gunners (today) and
  **Initiates** («Посвящённые», new), the crew of the Summoning Circle: 2 per circle, hire $30, so
  its build is $100 frame + 2 x $30 = $160 as today with an empty reserve. Initiates do not stand
  as night posts in v1 (a post is plain riflemen).
- **Hiring only with the room.** A kind can be hired for gold only while its room stands
  (riflemen: the Keeper's quarters, always). A build of a crewed tower whose kind cannot be hired
  takes men from the reserve only and is refused when they are short (`NO_HIRE`). Every room that
  opens a crewed tower is also that kind's people room, so for an open tower this never bites; the
  rule matters for story mode (people without a room, LT-212).
- **Arrival at dawn** (after posts return): for each people room, if the men of its kind (reserve
  + on towers) are below its beds, `min(arrive, beds - men)` join the reserve (event reason
  `"arrive"`). No RNG. Example: Boathouse built on day 2 with no harpooners: dawn 2 -> 1, dawn 3
  -> 2; a harpoon tower takes both; dawn 4 -> 1. Hired men count against the beds, so hiring and
  arrivals never stack past them; hiring itself has no bed limit.
- **Upkeep: none** (LT-32 Q7 kept). **Assignment** stays automatic (a build takes men, a sale
  returns them, free men stand as posts at night).

## 5. The 20-wave run (owner update)

Today's 10 waves were tuned for the full roster and $1000. Proposal: **waves 11-20 are today's
waves 1-10 unchanged** (renumbered; fronts, rifts and floods kept) and **waves 1-10 are new**, a
slow ramp that teaches one thing per night and gives the rooms time to open. Starting counts for
the lab (`hp_mult` 1 unless stated):

| wave | front | enemies | new thing | opens around then (60 % pace) |
|---|---|---|---|---|
| 1 | land | 3 cultists | - | rifleman, 2-3 tier-1 rooms |
| 2 | sea | 3 cultists | the sea front | |
| 3 | land | 5 cultists | | Elder Sign |
| 4 | sea | 4 cultists, 2 deep ones | fast pack | |
| 5 | land | 8 cultists | | Dynamite crew |
| 6 | sea | 4 cultists, 2 hybrids | armour 2 | Marksman |
| 7 | land | 8 cultists; rift: 1 site, 2 cultists | rifts | |
| 8 | sea | 4 hybrids; flood volume 10, 2 deep ones | floods | Necronomicon |
| 9 | land | 10 cultists, 3 hybrids, 3 night-gaunts | flyers | beam level 2 |
| 10 | sea | 6 hybrids, 4 deep ones, 3 night-gaunts | | |
| 11-20 | as today | today's waves 1-10 | shoggoth at 17 and 19 | Circle 11, Coast battery 12, Resonator 16, Silver Key 17 |

Every enemy has an answer among the open towers when it first appears: the rifleman hits all of
them (flyers too); the dynamite crew is ground only, so the wave-9 flyers need riflemen or the
occult line. The lab checks this with a "rifleman only" bot arm (§8).

Data that counts waves and must shift by 10: night-gaunt `tower_lift.from_wave` 6 -> 16; any
`from_wave` in rift or flood rules. The dawn bonus over 20 waves grows to $250 on the last dawn
(50 + 10 x 20) instead of $150; the lab watches it (variant: `per_wave` 5).

## 6. No day timer (owner Q6)

- The day lasts until the player presses **Call night**. `build_phase_seconds` becomes optional:
  absent or 0 = no timer (shipped); a positive value keeps today's timer (test fixtures and old
  lab variants keep working).
- The early-call luck has nothing to count any more. Proposal (NQ4 a): a fixed night luck of 1.8
  (today's maximum, new `economy.json night_luck`), so relic income stays what a fast player gets
  today. The bot already calls the night at once, so its relic numbers should carry over; the lab
  confirms with one paired run.
- Speed x1/x2 and pause still work by night; by day they no longer matter.

## 7. Day-mode UI (base viewport 1200x675, shown at 1280x720)

Grey-box on the existing side panel (304 px). Two entry points:

- **Click the lighthouse**: the lighthouse view with tabs Floors | People | Light. Floors lists the
  floor slots and floor rooms; People is today's crew panel plus beds and "+N at dawn"; Light is
  today's lighthouse panel (beam, oil).
- **Click a rock-band cell**: the build list shows the band rooms (like the tower picker on a
  normal cell); a locked or unaffordable one is greyed with its reason.

```
+------------------------------------------------------------------------------------------+
| Day 3   Gold 212   Oil 4/16   Sanity 78                    [ Call night ]                |
+-------------------------------------------------------------+----------------------------+
|                                                             | BUILD ON ROCK              |
|      land side                               sea side       |  Boathouse         $60     |
|      . # . .        r r r r r r              . # ~ ~        |   opens Harpooner;         |
|      # # . . # #  r r [B] L L r r  # # . . # # S ~          |   harpooners +1/dawn       |
|      = = = = = = = = = = L L = = = = = = = = = =  (paths)   |  Lamp shed          $60    |
|      . . # . .      r r [S] r r r            ~ # ~ ~        |   opens Searchlight        |
|                                                             |  Powder store      $100    |
|   r = rock band (rooms only)  [B] Boathouse  [S] selected   |   needs: Shooting range    |
|                                                             |  Observatory       $180    |
|                                                             |   needs: Library           |
+-------------------------------------------------------------+----------------------------+
| FPS 60  Crew: 6                                                                          |
+------------------------------------------------------------------------------------------+
```

- The tower picker shows locked towers greyed with "Needs: <room>", so the player sees the whole
  roster and what to build next; the tower panel greys a locked L3 branch the same way.
- The HUD loses the day countdown; "Call night" is the one way to start the night.

## 8. Bot and balance lab (LT-216)

- **Bot room rule (automatic, no per-strategy list):** when a build or upgrade the strategy wants
  (its `cycle` and `branches`) hits a locked target, the bot buys the room that opens it,
  prerequisites first; if that room needs a floor and none is free, it buys the next beam level
  first (its existing lighthouse policy); otherwise it saves, as it does for towers today.
  What today's strategies then need: `mundane` Boathouse, Shooting range, Watch gallery (branch
  a); `occult`, `madness` Sigil room, Library; `circle`, `gate`, `resonator` a tier-3 room after
  the Library (resonator also the Lamp shed); `demolition`, `battery` the range / powder store /
  gun yard chain; `light` Lamp shed and Boathouse. Every strategy's rifleman branch a needs the
  Watch gallery; a lab variant may give the bot branch b instead (open after the range only).
- `hire_reserve` picks the cheapest kind among kinds whose room stands.
- No timer: the bot already calls the night at once; nothing else changes there.
- RUN lines add `rooms` (id -> night built), `room_gold`, `arrivals` (men per kind),
  `locked_waits` (days the bot saved for a room); `wave reached` is now out of 20.
- **Every past lab result is pre-rooms and 10 waves; none compares directly.** Arms of the first
  run, in this order, to separate the causes:
  1. today's data on LT-210's new map (map effect only);
  2. + the 20-wave curve, rooms off (all towers open, today's hiring): the wave effect;
  3. + rooms on, start gold $300: the new baseline `rooms_v1`.
  Then the local rules: room costs x2 and /2 (all at once, then per tier), start gold x2 and /2,
  wave 1-10 counts x2 and /2. Metrics: losses, wave reached, lighthouse HP left, the night each
  room was bought, gold left at the end. Target for the owner's "very easy first waves": 0 losses
  before wave 10 for every strategy.
- **Tests.** 86 test files load data; tests that build non-rifleman towers on live data would hit
  `LOCKED`. Rule: fixtures run with rooms off (no rooms.json in the fixture, or a helper that
  disables it), plus dedicated rooms tests. Golden replay/trace must use fixture data, not
  `data/`, or be regenerated once in the code slice (check first).

## 9. Owner questions (new)

**NQ1. How does the run start with riflemen?** Only the rifleman is open, and hiring needs the
kind's room.
- **(a) Recommended: the lighthouse comes with "Keeper's quarters" (riflemen hire and +1 rifleman
  a dawn), free, taking no floor.** Example: day 1 with $300: three rifle towers at $50 each, men
  hired on the spot. Benefit: play starts at once, as today. Risk: the first room is not a choice.
- (b) Start with 6 riflemen and no hiring until a Barracks is built ($60). Benefit: people feel
  scarce from the start. Risk: at most 3 rifle towers until the Barracks; one more thing to learn
  on night 1.

**NQ2. Starting gold.** With one tower open, today's $1000 buys 20 rifle towers on day 1, or
most tier-1 and tier-2 rooms at once, and the opening ramp means nothing.
- **(a) Recommended: $300.** Example: 3 rifle towers and the Shooting range, or 2 towers and two
  tier-1 rooms. Benefit: each day's choice matters. Risk: a bad first day can lose the run early;
  the lab checks losses in waves 1-5.
- (b) $500. Benefit: more room for mistakes. Risk: tier 1 done on day 1.
- (c) Keep $1000. Benefit: no change. Risk: the unlock pacing of §3.3 collapses into 2 days.

**NQ3. Do rooms wait only for money, or also for a night number?**
- **(a) Recommended: money and the unlock tree only.** Example: a saver can have the Library on
  night 4. Benefit: one rule, the player sets the pace. Risk: a player who rushes rooms instead of
  towers may lose early; the lab checks it.
- (b) Each tier opens at a night: tier 2 from night 4, tier 3 from night 9. Benefit: a fixed
  rhythm, easier to balance. Risk: feels arbitrary; story mode may want its own gates.
- (c) Rooms open with story beats only. Benefit: fits story mode (LT-212). Risk: needs story mode
  first.

**NQ4. What replaces the bonus for calling the night early?** Without a timer, the luck bonus (up
to x1.8 on rare relic drops) has nothing to count.
- **(a) Recommended: fixed luck x1.8 every night.** Example: a rare relic drops as often as for a
  player who calls the night at once today. Benefit: relic income and the bot's numbers stay as
  now. Risk: a lever disappears from the game.
- (b) No luck bonus (x1.0). Benefit: simplest. Risk: less relic money; income must be re-tuned.
- (c) A room gives luck (e.g. a Shrine, $120, x1.4). Benefit: luck becomes a choice. Risk: one
  more room to balance.

**NQ5. Which room opens Marksman (the sniper upgrade)?**
- **(a) Recommended: "Watch gallery", a floor (the lamp gallery at the top), after the Shooting
  range.** Benefit: fits snipers on the gallery; it competes for the scarce floors. Risk: floors
  get crowded (5 floor rooms for 3-5 floors).
- (b) A "Sniper nest" on the rock band. Benefit: no floor pressure. Risk: band cells are never
  scarce, so it is just a price.
- (c) The second beam upgrade opens Marksman, no room. Benefit: one room less. Risk: ties two
  unrelated things together.

## 10. Edit map (later batch)

Functions to change (line ranges on `release-0.25.0`):

- `sim/defs/crew_config.gd` `_parse_kind`: optional `post: false`; `data/crew.json` gets a
  `summoning_circle` row "Initiates" (2 per tower, hire $30). Tower branches stay a/b
  (`sim/defs/tower_def.gd` unchanged); locks live in rooms.json.
- New `sim/defs/rooms_config.gd`: `{enabled, floors_base, floors_per_beam_level, rooms: {id: {name,
  slot: "floor"|"band"|"built_in", cost, sanity_reserve?, needs?, opens?: ["tower:<id>",
  "branch:<tower>.<a|b>"], people?: {kind, arrive, beds}}}}`; cross-checks: kinds exist, targets
  exist, no `needs` cycle, every tower is open at the start or opened by some room.
  `sim/config.gd` 22-36, loading near 148, `crew_on` 197-206 -> `rooms_on`.
- New `sim/core/systems/room_system.gd`: `can_build_room(id, cell)` / `build_room(id, cell)` (cell
  ignored for floors), dawn arrivals, `locked(target)`, `can_hire_kind(kind)`;
  `sim/core/sim_state.gd` 32-66 (`rooms`).
- `sim/core/simulation.gd`: `can_build` 168-189 (`LOCKED`), `upgrade_branches` 272-279 (hide a
  locked branch), `can_upgrade` 312-338 (`LOCKED`), `call_wave` 443-460 (fixed luck), `on_dawn`
  640-652 (arrivals after `_crew.on_dawn`), crew facade 786-810, snapshot near 1010.
- `sim/core/systems/crew_system.gd`: `build_price` 45-56 and `can_hire` 73-84 (hire only with the
  room, `NO_HIRE`), `can_deploy` 100-118 (`post: false`), `_change` 187-190 (`"arrive"`).
- `sim/core/systems/economy_system.gd` `early_night_luck` 92-101 (fixed `night_luck` without a
  timer).
- `sim/core/wave_director.gd` `tick` 44-52 and `_begin_build` (no countdown when
  `build_phase_seconds` is 0 or absent); the waves parser (optional field).
- `sim/core/systems/sanity_system.gd` `change_reserve` 153 takes a SimTower: add a non-tower entry
  point for room reserves.
- Map (LT-210): the rock band as its own cell kind (no towers, posts, barricades; band rooms
  only), the 4-cell lighthouse, one path per front; `sim/defs/map_def.gd` `is_buildable` 361.
- `sim/api/command_table.gd` 11-27 (`build_room` [String, Vector2i]), `sim/api/sim_event.gd`
  (`ROOM_BUILT`), `sim/api/command_result.gd` (`UNKNOWN_ROOM`, `ALREADY_BUILT`, `ROOM_NEEDS`,
  `NO_FREE_SLOT`, `NOT_ROCK`, `LOCKED`, `NO_HIRE`), `sim/view/sim_reader.gd`, `sim_snapshot.gd`.
- UI: `ui/lighthouse_panel.gd` (tabs), `ui/crew_panel.gd` (People tab), new `ui/rooms_panel.gd`
  (floors); band build list and locked rows in `ui/tower_picker.gd` (`open_for` 345, `_row` 263,
  `refresh` 375); `ui/tower_panel.gd` 100 (locked branch); `ui/side_panel.gd`; `ui/hud.gd` (no day
  countdown; crew button 122-127 opens People); `ui/ui_context.gd` 52-66 (`build_room`).
- Bot/lab: `tools/bot/bot_strategies.gd` `act` 82, `lighthouse_next` 150, `hire_reserve` 364,
  `next_upgrade` 427 (room-first rule, floor -> beam); `tools/bot/strategy_table.gd`;
  `tools/bot_runs.gd` RUN keys (75-96 docs, 197 print); `tools/balance/README.md`.
- Data: new `data/rooms.json`; `data/crew.json`; `data/waves.json` (20 waves, no
  `build_phase_seconds`); `data/economy.json` (`starting_gold`, `night_luck`); `data/enemies.json`
  (`tower_lift.from_wave` 16).

Read for context: `docs/design/LT-32-crew.md` §2-§5, `LT-176-barricades.md` §1-§2,
`LT-168-two-front-map.md` §1 and §4.4, `LT-198-wave-sides.md`, `tests/build_phase_test.gd`
(the early-call tests move to a timer fixture).

## 11. Implementation tasks (later batch; one exit criterion each)

1. **Rooms core (code).** rooms.json, RoomSystem, `build_room` on floors and band cells, dawn
   arrivals, locks for towers and branches, hiring only with the room. Exit: with rooms.json
   absent the golden replay and trace are byte-identical, and a sim test sees the Harpooner
   refused (`LOCKED`) before the Boathouse and built after it.
2. **No day timer, fixed luck (code).** Exit: with `build_phase_seconds` absent a sim test stays
   in day for 10 000 ticks and `call_wave` sets luck 1.8; with 40 the build-phase tests pass
   unchanged.
3. **Initiates for the Summoning Circle (code + data).** Exit: a sim test builds the Ritual
   chamber, gets 2 initiates over 2 dawns, and a circle built then takes both.
4. **20-wave curve (data).** New waves 1-10, today's as 11-20, shifted `from_wave`. Exit: the
   config loads with 20 waves and a "rifleman only" bot run reaches wave 10 with 0 losses on 20
   seeds.
5. **Day-mode UI (code).** Lighthouse tabs, band build list, locked rows, no countdown. Exit: a
   window screenshot at 1280x720 (`-- --mute`) shows the band build list on a rock cell and a
   greyed "Needs: Library" row.
6. **Tests (tests slice).** Behaviours of 1-5, 6-8 controls. Exit: every control fails when its
   fix is reverted in a throwaway worktree.
7. **Bot and lab support (code, LT-216).** Room-first rule, RUN keys. Exit: a lab run of every
   strategy on `rooms_v1` prints `rooms` with the night each was built, and the rooms-off arm's
   RUN lines equal the same data run without the rule.
8. **First balance pass (measure).** The three arms of §8, then x2 and /2 on room costs, start
   gold and waves 1-10. Exit: a table of losses, wave reached and lighthouse HP left per arm, with
   proposed numbers for the owner.
9. **3D floors and band rooms (LT-217 follow-up).** Exit: a screenshot shows a built Boathouse on
   a rock-band cell next to the 4-cell lighthouse.
