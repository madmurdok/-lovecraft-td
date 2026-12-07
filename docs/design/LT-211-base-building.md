# LT-211: Day-phase base building (lighthouse rooms, unlocks, people)

Owner vision (2026-12-07, epic "Lighthouse base and story"): by day the player builds rooms
inside the lighthouse and partly outside it. Rooms unlock new tower types and upgrades. People
arrive as rooms grow and are a resource for towers.

This note extends what exists, it does not replace it:

- **Crew (LT-32, `data/crew.json`, `CrewSystem`).** Four mundane towers need men of their own
  kind (riflemen 2, harpooners 2, sappers 2, gunners 3). Men are hired by day for gold into a
  reserve per kind (`hire`, $20-30 a man); a build takes its men from the reserve and hires the
  rest on the spot, so with an empty reserve a tower costs exactly its old price. At night the
  reserve can stand as temporary posts that leave at dawn. No wage, no losses (LT-32 Q5, Q7).
  The owner already pointed here in LT-32 §11: "for reservists/crew we will build separate rooms
  in the lighthouse, maybe with upgrades, like training rooms or alchemist workshops".
- **Day phase (LT-5, LT-27).** `Phase.BUILD`, a 40 s timer (`waves.json build_phase_seconds`);
  calling the night early gives night luck. Every purchase is day-only through
  `SimContext.day_only()`; building and selling already work while the game is paused
  (`build_phase_test.gd: test_building_and_selling_still_apply_while_paused`).
- **Economy.** Gold only for purchases (start 1000, dawn bonus 50 + 10 x wave, relic sales);
  oil is bought with gold for flares; the lighthouse has 3 beam levels ($120, $250), and the
  barricade cap already grows with the lighthouse level (`barricades.json per_lighthouse_level`).
- **Towers.** 10 towers, each with L1, L2 and two L3 branches `a` / `b` (`TowerDef.BRANCH_IDS`).
  Occult towers pay with the sanity cap (`sanity_reserve`, e.g. Elder Sign 5, Summoning Circle 12
  of 100), not with crew.

Out of scope: the map shape (LT-210), the 3D look of the lighthouse (LT-217), story progression
(LT-212), any code change now. Everything below goes to a later batch, not 0.25.0.

## 1. Model in one paragraph

A **room** is a one-off day purchase that sits in a **slot**: an inside slot (a floor of the
lighthouse) or an outside slot (a map cell next to the lighthouse). A room can do three things,
each a data field: **attract people** of one crew kind (a few arrive every dawn, up to the room's
beds), **unlock** a tower or an L3 branch, and **reserve sanity** (occult rooms, like occult
towers). People are the existing crew reserve, so towers, posts and hiring keep working as today;
rooms make them come for free and add new kinds. With no `data/rooms.json` (or `enabled: false`)
the game plays byte-identically to today.

## 2. Lighthouse footprint and anchors

Shared default (common brief): lighthouse on its one cell `L` in the fixed centre column `Lx`
(LT-168 §1); the radius-1 ring reserved; radius-2 landward ring optional. LT-210 owns the cells,
LT-217 the 3D anchors, this note which rooms use which.

**A conflict in the default, and a proposal.** On the LT-168 map every cell of column `Lx`
except `L` is ROCK (the spine), and enemies end their walk on `L` from a neighbour. So of the six
radius-1 cells:

- 2 are spine rock: directly above and below `L` in column `Lx`;
- at least 2 are trunk ends (the last route cell of the land side and of the sea side): enemies
  must step onto them to reach `L`, so they can never be "not on an enemy route";
- at most 2 are free, and they are today's best tower cells (they see both trunks, LT-168 §4.4).

Proposal (owner question Q2): **outside rooms stand on the spine.** Anchor names used in this note:

| anchor | cell | ring | notes |
|---|---|---|---|
| `L` | the lighthouse | 0 | inside rooms live in the building, not in cells |
| `N1` / `S1` | `(Lx, row(L) - 1)` / `(Lx, row(L) + 1)` in text coords | 1 | spine ROCK: never a route (LT-168 §1.1), not a tower cell today |
| `N2` / `S2` | `(Lx, row(L) - 2)` / `(Lx, row(L) + 2)` | 2 | spine ROCK; optional extra slots (data) |
| `W1` / `E1` | free radius-1 cells on the land / sea side, if any | 1 | not used by rooms in this proposal: they stay tower cells |

The spine cells are rock no route touches, so a room there never changes a route, a flood or a
barricade plan, and takes no tower cell. LT-217's 3D anchors for outside rooms are then the north
and south faces of the building. If the generator ever puts `L` within 2 rows of the map edge
(LT-168: L's row is drawn in the middle half, so with 18 rows it is not), `N2`/`S2` may be missing;
a missing anchor is simply not a slot.

## 3. Rooms (v1 list and starting costs)

Starting numbers for the lab, not final (the owner picks shipped numbers). For scale: one tower
is $50-160, a man is $20-30, a dawn bonus is $60-150.

| id | name | where | cost | people | unlocks | needs |
|---|---|---|---|---|---|---|
| `barracks` | Barracks | inside | $100 | riflemen +1 / dawn, 4 beds | - | - |
| `shooting_range` | Shooting range | inside (basement gallery) | $150 | - | rifleman L3 branch `c` Machine gunners (LT-214) | `barracks` |
| `powder_store` | Powder store | inside | $120 | sappers +1 / dawn, 4 beds | - | - |
| `ritual_chamber` | Ritual chamber | inside (crypt) | $180, sanity cap -10 | initiates +1 / dawn, 4 beds | occult tower Ritual altar (LT-215) | - |
| `boathouse` | Boathouse | outside | $120 | harpooners +1 / dawn, 4 beds | - | - |
| `gun_yard` | Gun yard | outside | $140 | gunners +1 / dawn, 3 beds | - | - |

Rules:

- **Slots.** Inside: 3 floors at lighthouse level 0, +1 per lighthouse level (3 / 4 / 5), the
  same pattern as the barricade cap; outside: `N1`, `S1` (2 slots; `N2`/`S2` by data). With 4
  inside rooms and 3 floors at the start, the player must choose until the beam is upgraded.
- **One of each room** in v1. Built by day only, instantly, for gold (and the sanity reserve for
  the ritual chamber, applied like an occult tower's: a cap taken to 0 starts madness).
- **No selling after dawn.** Built today: full refund (the LT-169 same-day rule for towers); after
  dawn a room is permanent. No room has HP; nothing at night touches rooms in v1.
- **Prerequisites** (`needs`) are other rooms; the shooting range needs the barracks.
- Later ideas, not v1 (each a data row plus one effect): training room (posts +25 % damage),
  alchemist workshop (oil cheaper or a flare charge), infirmary, chart room.

### 3.1 Unlock graph

```
barracks ──> shooting_range ──> rifleman L3 "c" Machine gunners (+1 man, 3 on the tower)   LT-214
ritual_chamber ──────────────> tower "Ritual altar" (crew: 2 initiates)                     LT-215
                └─ people: initiates (new crew kind)
powder_store / boathouse / gun_yard ──> people only (sappers / harpooners / gunners)
lighthouse beam level ──> +1 inside floor each
```

**Additive by default (Q1).** Today's 10 towers and all their branches stay free; rooms only add
content. So every balance result so far still holds when no room is built, and the bot without a
room list plays as today. A story mode (LT-212) may start with a smaller roster by its own config.

### 3.2 LT-214: Machine gunners (rifleman branch `c`)

A third L3 branch next to Marksman (`a`, long range, crits) and Gangsters (`b`, 3 targets). It
must differ from Gangsters: sustained fire on one target with a short suppression slow. Start
values for the lab: range 3.5, damage 6, fire interval 0.12, slow 0.15 on hit for 0.5 s,
`upgrade_cost` $100, **`crew_add: 1`** (the gun needs a third man: taken from the rifle reserve,
else hired on the spot, the LT-32 Q2 rule for builds). Locked until the shooting range stands; the
tower panel shows the button greyed with "Needs: Shooting range".

### 3.3 LT-215: Ritual chamber, initiates and the Ritual altar

The enemy roster already has a `cultist`, so the friendly people are named **Initiates** (owner
question Q5). The chamber attracts initiates and unlocks a new occult tower, the **Ritual altar**:
crew 2 initiates, `sanity_reserve` 6, an area chant that marks foes in range so they take +X %
damage from occult towers and drains a little sanity per kill (numbers and effect set by LT-215's
design; LT-103 effect catalog first). It is the first occult tower with crew, so occult players
get people too (LT-32 Q1 left them without). Initiates do not deploy as night posts in v1
(`post: false` on the crew row): a post is plain riflemen.

## 4. People

- **People are the crew reserve.** Each crew kind is one people kind: riflemen, harpooners,
  sappers, gunners (today), initiates (new). Counts, CREW_CHANGED events, posts and the reserve
  panel stay as LT-32 built them.
- **Arrival (dawn, after posts return).** For each room that attracts kind K: if the men of K
  (reserve + on towers) are below the beds of K (sum over rooms), `min(arrive, beds - men)` join
  the reserve; CREW_CHANGED reason `"arrive"`. No RNG, so replays and golden runs keep their RNG
  streams. Example: barracks built on day 2 with 0 riflemen anywhere: dawn 2 -> 1 in reserve,
  dawn 3 -> 2; build two rifle towers (they take the 2) -> dawn 4 -> 1 (4 beds, 4 men = full after
  dawn 5).
- **Hiring stays** (Q3): `hire` for gold works for every kind that has a hire price, with no bed
  limit, so the game without rooms is unchanged. Initiates cannot be hired (no `hire` price):
  only the chamber brings them. Hired men count against beds, so hiring and arrivals do not stack
  past the beds.
- **Upkeep: none** (LT-32 Q7 kept). The limit is the beds, not a wage.
- **Assignment** is unchanged and automatic: a tower takes its men when built (and `crew_add`
  men when upgraded to a branch that has it); a sold tower returns them; at night free men stand
  as posts. No per-person assignment screen in v1.
- **Payback example.** Barracks $100, +1 rifleman a dawn, a hired rifleman is $20: it pays back
  after 5 dawns of a 10-wave run if the player keeps building rifle towers.

## 5. Day-mode UI (base viewport 1200x675, shown at 1280x720)

Grey-box first, on the existing overlay side panel (304 px wide, `ui/side_panel.gd`). A click on
the lighthouse opens the lighthouse view, which gets three tabs; the crew view (LT-32) becomes the
People tab, and the footer "Crew: 6" button opens it.

```
+------------------------------------------------------------------------------------------+
| Day 3  00:31  [Call night]   Gold 412   Oil 4/16   Sanity 78        x1 x2 ||            |
+-------------------------------------------------------------+----------------------------+
|                                                             | LIGHTHOUSE      [Light|    |
|                 board (two fronts)                          |    Rooms|People]          |
|                                                             | Inside floors (3 of 3)     |
|      land side            N1[Boathouse]        sea side     |  1 Barracks      riflemen  |
|      . # . .              ^                   . # ~ ~        |    2/4 beds, +1 at dawn    |
|      # # . . # # # # # #  L  # # # . . # # # S ~             |  2 Shooting range  unlocks |
|      . . # . .            ^                   ~ # ~ ~        |    Machine gunners         |
|                           S1[ empty ]                       |  3 [+ Build room]          |
|                                                             | Outside                    |
|                                                             |  N1 Boathouse   harpooners |
|                                                             |  S1 [+ Build room]         |
|                                                             | --- Build room ---------   |
|                                                             | Powder store  $120 inside  |
|                                                             |  sappers +1/dawn, 4 beds   |
|                                                             | Ritual chamber $180 -10 San|
|                                                             |  initiates; Ritual altar   |
|                                                             | Gun yard  $140 outside     |
|                                                             |  needs a free outside slot |
+-------------------------------------------------------------+----------------------------+
| FPS 60  Crew: 6                                                                          |
+------------------------------------------------------------------------------------------+
```

- **Rooms tab**: the slots (inside floors, then outside anchors) and, under them, the rooms not
  built yet with price, effect line, and the refusal reason greyed ("Needs: Barracks", "No free
  floor: upgrade the beam", "Not enough gold"). A room is built into the lowest free slot of its
  kind; outside rooms take `N1` first, then `S1`. The board shows outside rooms as a marker on
  their spine cell (LT-217 draws the real thing).
- **People tab**: today's crew panel plus two columns: beds, and "+N at dawn".
- **Light tab**: today's lighthouse panel (beam upgrade, oil).
- **Locked content**: the tower picker shows the Ritual altar row greyed with "Needs: Ritual
  chamber"; the tower panel shows branch `c` greyed the same way (3 branch buttons in a row fit
  the 288 px inner width as 3 x 92 px).
- **Day timer**: opening the lighthouse view pauses the game (speed 0) and closing it restores
  the speed (Q6). The pause is a view action, not a sim command, so replays are unaffected;
  purchases already apply while paused.

## 6. Sim model (for the edit map)

- `data/rooms.json` (optional; absent = rooms off, the LT-32 / LT-176 pattern):
  `{enabled, inside_slots, inside_per_lighthouse_level, outside_anchors: ["N1","S1"],
  rooms: {id: {name, where: "inside"|"outside", cost, sanity_reserve?, needs?: [room ids],
  people?: {kind, arrive, beds}, unlocks?: ["tower:<id>", "branch:<tower>.<branch>"]}}}`.
  Cross-checks: people kinds exist in crew.json; unlock targets exist in towers.json; `needs`
  has no cycle.
- `TowerDef`: an optional third branch id `c` (`a`/`b` stay required); `Level.crew_add` (>= 0,
  branches only). `CrewConfig.CrewKind`: `hire` optional (absent = cannot hire), optional `post`
  flag `false`.
- `SimState.rooms: Dictionary[String, String]` (slot -> room id), `room_built_today` set.
- `RoomSystem` (LT-80 system pattern): `can_build_room(room_id)` / `build_room(room_id)`
  (command `build_room` [String]; failing reasons in order: OUTCOME_REACHED, UNKNOWN_ROOM,
  ALREADY_BUILT, ROOM_NEEDS, NO_FREE_SLOT, NOT_ENOUGH_GOLD, NOT_BUILD_PHASE), `on_dawn()`
  arrivals, `locked(target) -> bool`, `beds(kind)`. Event `ROOM_BUILT {room, slot, cost}`
  appended last to `SimEvent.Type`.
- Gates: `can_build` -> new reason `LOCKED` for a locked tower; `upgrade_branches` hides a
  locked branch (so bots and the picker never see it) and `can_upgrade` answers `LOCKED` when
  asked for it; `upgrade_tower` takes `crew_add` men like `take_for_build`.
- Snapshot / reader: rooms by slot, free slots, locked set, beds and "+N at dawn" per kind.
- Golden safety: rooms.json absent -> byte-identical (no event, no state, no draw). rooms.json
  present and nothing built -> identical RUN lines (arrivals only from built rooms; locked
  content is new content).

## 7. Bot and balance lab (LT-216)

- `tools/bot/strategies.json`: per strategy an optional `rooms` list in build order (e.g. mundane
  `["barracks", "shooting_range"]`, occult `["ritual_chamber"]`), a tunable `room_gold_floor`
  (keep at least this much gold after a room, default 0), and `branches` may name `c`. The day
  step buys the next listed room after the tower purchases when affordable; the altar enters a
  strategy's `cycle` like any tower. Absent `rooms` = today's bot exactly.
- RUN lines add `rooms_built` (ids in order with the wave), `room_gold`, `arrivals` (men per
  kind), `crew_add_men`, and per unlock its use (`branch_c_towers`, `altars_built`).
- Lab: variants patch `rooms.json` like any data file (README "Add a variant"). First runs per
  the local rules: baseline vs each room cost x2 and /2, with "wave reached" and "lighthouse HP
  left" next to losses; a rooms-on baseline (the mundane and occult strategies with their room
  lists) against today's baseline.

## 8. Owner questions

**Q1. Do rooms only add new things, or does the game start with fewer towers?**
Problem: "rooms unlock towers" can mean new towers, or today's towers locked at the start.
- **(a) Recommended: rooms only add new things.** All 10 towers and their upgrades stay as now;
  the shooting range adds a new Machine gunners upgrade, the ritual chamber a new Ritual altar.
  Benefit: today's game and every balance result stay valid; a player who ignores rooms plays as
  now. Risk: rooms feel optional at first; the game does not get the "grow from little" feel
  (that comes with story mode, LT-212).
- (b) Start with 4 towers (rifleman, harpooner, elder sign, searchlight); rooms open the other 6.
  Example: no Coast battery until the Gun yard. Benefit: strong sense of growth from night 1.
  Risk: the whole early game changes, every lab result and bot table must be redone.
- (c) (a) in the normal game, (b) only in story mode. Benefit: both feels. Risk: two rule sets
  to balance and test.

**Q2. Where do outside rooms stand?**
Problem: the plan said "the 6 cells around the lighthouse", but on the two-front map 2 of them
are the rock spine and at least 2 are where enemies step onto the lighthouse, so at most 2 are
free, and those are the best tower spots in the game.
- **(a) Recommended: on the rock spine, directly north and south of the lighthouse (2 slots,
  2 more one step further by data).** Benefit: no tower spot is lost, no route or flood changes;
  the 3D lighthouse gets annexes on its north and south walls. Risk: outside rooms are always in
  the same two places, no placement choice.
- (b) On the free cells around the lighthouse. Example: a Boathouse on the cell east of the
  lighthouse that today holds the strongest rifleman. Benefit: a real trade-off (room or tower).
  Risk: 0-2 such cells per map, so some maps have no outside slot at all.
- (c) Anywhere on the land side within 2 steps. Benefit: more freedom. Risk: rooms compete with
  towers on the land front; the map generator (LT-210) must reserve those cells.

**Q3. Does hiring for gold stay once people arrive by themselves?**
- **(a) Recommended: hiring stays; rooms bring people for free up to their beds.** Example: a
  Barracks gives 1 rifleman each morning up to 4; you can still buy one for $20 any day.
  Benefit: nothing changes for a player without rooms. Risk: rooms are only a discount on
  hiring, a weaker feeling of "people come because the base grows".
- (b) No hiring: people only arrive with rooms (plus a small starting group). Example: 6 riflemen
  at the start; more only from the Barracks. Benefit: people become a real resource you plan
  around. Risk: rebalances every mundane tower; the bot needs a new plan; fits story mode better.
- (c) Hiring only for kinds that have their room. Example: no harpooners for hire until the
  Boathouse. Benefit: a middle ground. Risk: locks today's harpoon towers behind a room (see Q1).

**Q4. Machine gunners: a third upgrade or a replacement?**
Problem: the rifleman's second top upgrade, Gangsters, already fires tommy guns at 3 targets.
- **(a) Recommended: a third top upgrade "Machine gunners" next to Marksman and Gangsters,
  sustained fire on one target with a short slow, needs a third man.** Benefit: nothing is taken
  away; the third man makes people matter. Risk: the tower panel gets 3 upgrade buttons; Gangsters
  and Machine gunners must be told apart by the lab.
- (b) The range turns Gangsters into Machine gunners (Gangsters locked until the range). Benefit:
  no third button. Risk: takes away an upgrade players have today (against Q1 a).
- (c) A fourth level above any top upgrade. Benefit: a long-term goal. Risk: a new level breaks
  "two levels plus a branch" everywhere (panels, bots, tests).

**Q5. What do we call the friendly cultists, and what tower do they open?**
Problem: enemies already include "Cultist"; the same word for your own people confuses.
- **(a) Recommended: "Initiates", who crew a new tower, the Ritual altar (2 initiates each).**
  Benefit: clear names; occult players get people too. Risk: a new tower needs its effect, look
  and lab time (LT-215).
- (b) "Initiates" who crew the existing Summoning Circle instead of a new tower. Benefit: no new
  tower. Risk: the Circle today needs no people; this makes it harder to build (against Q1 a).
- (c) Keep "Cultists" for both, different colour. Benefit: matches the owner's words. Risk:
  players and logs mix them up.

**Q6. The 40-second day timer while building rooms.**
Problem: rooms add reading and choosing; 40 s is tight. You said earlier the day could become a
planning phase without a timer.
- **(a) Recommended: the game pauses while the lighthouse view is open.** Example: you open it at
  0:31, read and build for two minutes, close it, the timer goes on from 0:31. Benefit: no
  pressure while planning, early-call luck still works. Risk: the timer becomes optional for
  anyone who keeps the view open.
- (b) Keep the timer as is. Benefit: nothing changes. Risk: rooms are rushed or skipped.
- (c) Remove the day timer: the night starts only on "Call night". Benefit: the planning day you
  described. Risk: the early-call luck bonus loses its meaning and needs a new rule; the bot and
  lab runs change.

## 9. Edit map (later batch)

Functions to change (current line ranges on `release-0.25.0`):

- `sim/defs/tower_def.gd`: `BRANCH_IDS` (12), branches parse (60-75) -> optional `c`;
  `Level.parse` (227+) -> `crew_add`, `slow` on the branch is an existing effect.
- `sim/defs/crew_config.gd`: `CREW_FIELDS`, `_parse_kind` -> optional `hire`, `post: false`.
- New `sim/defs/rooms_config.gd`; `sim/config.gd` 22-36 (file constants, fields), the crew/
  barricade loading near 148, `crew_on` 197-206 -> `rooms_on`.
- New `sim/core/systems/room_system.gd`; `sim/core/sim_state.gd` (32-66: `crew`, `barricades`)
  -> `rooms`.
- `sim/core/simulation.gd`: `can_build` 168-189 (`LOCKED`), `build_tower` 191-216 (none),
  `upgrade_branches` 272-279, `upgrade_target` 282-289, `can_upgrade` 312-338, `upgrade_tower`
  341+ (`crew_add`), `on_dawn` 640-652 (arrivals after `_crew.on_dawn`), crew facade 786-810
  (room forwarders), snapshot near 1010.
- `sim/core/systems/crew_system.gd`: `can_hire` 73-84 (no hire price), `can_deploy` 100-118
  (`post: false`), `_change` 187-190 (reason `"arrive"`); a `take_extra(t, n)` next to
  `take_for_build` 59-70.
- `sim/api/command_table.gd` 11-27 (`build_room`), `sim/api/sim_event.gd` (`ROOM_BUILT`),
  `sim/api/command_result.gd` (`UNKNOWN_ROOM`, `ALREADY_BUILT`, `ROOM_NEEDS`, `NO_FREE_SLOT`,
  `LOCKED`), `sim/view/sim_reader.gd`, `sim/view/sim_snapshot.gd`.
- UI: `ui/lighthouse_panel.gd` (tabs), `ui/crew_panel.gd` (People tab: beds, arrivals),
  new `ui/rooms_panel.gd`, `ui/side_panel.gd` (view wiring), `ui/tower_panel.gd` 100 (branch
  loop over `BRANCH_IDS` + `c`), `ui/text/tower_text.gd` 363, `ui/tower_picker.gd` `_row` 263 /
  `refresh` 375 (locked rows), `ui/hud.gd` 122-127 (crew button opens People), `ui/ui_context.gd`
  52-66 (`build_room`).
- Bot/lab: `tools/bot/strategy_table.gd` 26-48 (`rooms`, `room_gold_floor`),
  `tools/bot/bot_strategies.gd` `hire_reserve` 364 / `day_barricades` 385 (a `day_rooms` next to
  them), `next_upgrade` 427 (`c`), `tools/bot/strategies.json`, `tools/bot_runs.gd` RUN keys
  (75-96 docs, 197 print), `tools/balance/README.md`.
- Data: new `data/rooms.json`; `data/crew.json` (`initiate`); `data/towers.json` (`ritual_altar`,
  rifleman branch `c`).
- Map (LT-210): keep `(Lx, row(L) +- 1)` and `+- 2` ROCK (already true on the spine); expose
  them as `room_anchors` in the map dict so the view and the sim name the same cells.

Read for context: `docs/design/LT-32-crew.md` §2-§5, `LT-176-barricades.md` §1-§2 (optional
file and cap per lighthouse level), `LT-169` same-day refund in `economy_system.gd`,
`sanity_system.gd` `change_reserve` 153 (takes a SimTower today: the chamber's reserve needs a non-tower entry point), `wave_director.gd` `tick` 44-52 (day timer).

## 10. Implementation tasks (later batch; one exit criterion each)

1. **Rooms core (code).** rooms.json, RoomsConfig, RoomSystem, `build_room`, dawn arrivals,
   snapshot. Exit: golden replay and trace byte-identical with rooms.json absent, and a sim test
   sees +1 rifleman in the reserve at the first dawn after the barracks is built.
2. **Locks and branch `c` (code, LT-214).** Optional branch `c`, `crew_add`, `LOCKED`, shooting
   range unlock. Exit: `can_upgrade(rifle, "c")` answers LOCKED before the range and OK after,
   and the upgrade takes a third rifleman.
3. **Initiates and Ritual altar (design + code, LT-215).** Crew kind without hire and posts, the
   altar's effect from the LT-103 catalog, chamber sanity reserve. Exit: a sim test builds the
   chamber, gets 2 initiates over 2 dawns, and builds an altar that takes both.
4. **Day-mode UI (code).** Lighthouse tabs, Rooms tab, People tab, locked rows and buttons, pause
   while the view is open. Exit: a window screenshot at 1280x720 (`-- --mute`) shows the three
   tabs with a built barracks and a greyed "Needs: Shooting range" branch button.
5. **Tests (tests slice).** Behaviours of 1-4, one control each (6-8 controls). Exit: every
   control fails when its fix is reverted in a throwaway worktree.
6. **Bot and lab support (code, LT-216).** `rooms` list, `room_gold_floor`, branch `c`, RUN keys.
   Exit: a lab run with a rooms-on variant prints `rooms_built` and `branch_c_towers`, and the
   default strategies' RUN lines equal today's.
7. **Room balance (measure).** Each room cost x2 and /2 against a rooms-on baseline, then bisect.
   Exit: a table of losses, wave reached and lighthouse HP left per variant, with proposed costs
   for the owner.
8. **3D annexes (LT-217 follow-up).** Inside floors and the N/S annexes on the building. Exit: a
   screenshot shows a built Boathouse at `N1` attached to the lighthouse.
