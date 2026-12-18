# LT-216: the bot and the balance lab build lighthouse rooms

Design slice S1. Spec: `LT-211-base-building.md` §8 (bot and lab), §3 (rooms, tree), §4
(people), §0 (owner). Line numbers are on `release-0.32.0` (42417c2).

## 0. What exists (read before designing)

- **Rooms are off in the shipped game** (LT-223 Q4 "Пока выключены"): no `data/rooms.json`;
  `GameConfig.rooms_on()` (`sim/config.gd:227`) is false. The LT-211 table lives only in
  `tests/fixtures/rooms_full.json`; the Initiates row only in `tests/fixtures/crew_rooms.json`
  (shipped `data/crew.json` has no `summoning_circle` kind, and `_check_rooms`
  `sim/config.gd:438` rejects a people kind that crew.json lacks, so rooms need both files).
- **Sim API is complete** (LT-220..223): `build_room` command, `ROOM_BUILT {room, cost,
  floor|cell}`, `GOLD_CHANGED "room"`, `CREW_CHANGED "arrive" {kind, delta}`, `LOCKED` on a
  locked build/branch, `upgrade_branches` hides a locked L3 branch (`simulation.gd:288-299`).
  `SimReader` has `rooms_on`, `room_locked`, `can_build_room`, `rooms_built`, `can_hire_kind`
  (`sim/view/sim_reader.gd:148-175`), but **`SimDriver` does not forward them**
  (`sim/view/sim_driver.gd`, last forwarder `crew_reserve` 169).
- **The bot today on rooms data** builds the first locked tower, gets `LOCKED` and `break`s
  every day (`act`, `bot_strategies.gd:139`); at L2 a rifleman has no open branch, so
  `next_upgrade` (494) silently skips it. Nothing buys a room.
- **Crewed builds need nothing new**: `CrewSystem.build_price` (`crew_system.gd:55`) hires the
  missing crew on the spot once the kind's room stands (the circle: $100 frame + 2 Initiates x
  $30 = today's $160). Dawn arrivals only make later builds cheaper. `hire_reserve` is a no-op
  in the shipped table (`crew_reserve` 0).
- **Variants cannot add a data file**: `_check_files` (`balance.py:196`) and `materialize`
  (223) require the key to exist in `data/`. Patches only change existing keys.
- **Non-saturating metrics exist already** on every map: `waves_table` (mean waves survived,
  losses per wave, `balance.py:351`) and `hp_table` (lighthouse HP left, 403); `wave reached`
  in `front_table` (462) on two-front maps (the shipped spit map is one). Data has 20 waves.

## 1. The bot's room strategy (one rule for every strategy, deterministic, no RNG)

**Rule R (LT-211 §8): a room is bought only because something the strategy wants is locked.**
No per-strategy room list, no gold split percentage: a room replaces the locked purchase in
the existing day loop (oil -> lighthouse -> upgrades -> next build), so it is paid for with
exactly the gold that purchase would have used.

`room_to_buy(target) -> String` (new): the next unbuilt room on the way to opening `target`
(`"tower:<id>"` or `"branch:<tower>.<a|b>"`). Opener = the first of
`cfg.rooms.openers_of(target)` in rooms.json order; its chain = its `needs` depth-first in the
listed order, prerequisites first; the first unbuilt one is returned ("" when open).

`try_room(sim, strat, room) -> int` (new), one step, returns BOUGHT / SAVE / SKIP:
1. Cap guard: rows with a `cap_floor` treat a room whose `sanity_reserve` fails `cap_allows`
   like a blocked occult item of that row (`skip` row: SKIP; `fallback` row: the fallback
   tower while under `fallback_max`, else SAVE).
   Accepted deviation (verify F2, S15): a `fallback` row out of fallback towers sets the
   build item to "" = "an upgrade that passes the cap guard if there is one, else SAVE", the
   same as `order()`'s blocked occult item, not a plain SAVE.
2. `can_build_room`: OK -> `build_room` -> BOUGHT. `NOT_ENOUGH_GOLD` -> SAVE.
   `NO_FREE_SLOT` on a floor room -> the next beam level (`upgrade_lighthouse`, when the
   `lighthouse` flag is on and a level is left): OK -> BOUGHT, refused for gold -> SAVE,
   no level left / flag off -> SKIP. `NO_FREE_SLOT` on an annex, any other refusal -> SKIP.
3. SAVE ends the day's purchases (`break`) and adds 1 to `locked_waits` (once per day).
   SKIP marks the target unreachable for the run (`unreachable[target] = true`,
   reset per run like `barricades_skip`) and the loop moves on.

Where R applies in `act` (`bot_strategies.gd:86-151`), only when `sim.rooms_on()`:
- **Build path**: before placement, if `room_locked("tower:"+id)` -> `try_room`; BOUGHT ->
  `continue` (the build is tried again), SKIP -> `idx += 1`, SAVE -> `break`.
- **Upgrade path**: `next_upgrade` also considers an L2 tower whose row pick is locked
  (cost = `cfg.towers[def].branches[pick].upgrade_cost`, unless `unreachable`) and returns
  `[tower_id, branch, room]`, `room` = `room_to_buy(branch target)` or "". In `act` a non-empty
  `room` goes through `try_room` first. `lighthouse_next` ignores the third element.
- **Early fill (owner Q2, recommended a)**: while fewer than `build_first` towers stand
  (`fronts_ready` false), a locked build item becomes the row's open tower (`post_tower`,
  the rifleman) instead of starting a room chain; the order index still advances. Rooms start
  once the first `build_first` towers stand.
- **Shrine (owner Q1, recommended a)**: new tunable `shrine_night` (default 3; 0 = never).
  From day `shrine_night` (day d = the build phase before wave d = `wave_index + 1`), once
  `fronts_ready`, right after the oil top-up: `try_room(room_to_buy` of the Shrine`)` until
  the Shrine stands; SAVE saves for it (ahead of upgrades and builds).
- **Hiring**: `hire_reserve` (370) picks the cheapest kind among kinds with
  `can_hire_kind(kind)` (crew.json order on ties). Initiates are hired by the circle's own
  build price; `night_posts` already skips `post: false` kinds.

What today's rows then buy (fixture table, rifleman pick `a` in every row):

| strategy | rooms, in the order rule R reaches them | first room ~day (60 % split, §3.3) |
|---|---|---|
| mundane | Boathouse, Shooting range, Watch gallery (+ Shrine chain day 3) | 1-2 |
| light | Lamp shed, Boathouse, Shooting range, Watch gallery | 1-2 |
| occult, mixed, madness | Sigil room, Library (+ range, gallery for rifleman a) | 1-3 |
| demolition / battery | Shooting range, Powder store (/ Gun yard), Watch gallery | 2-9 |
| circle / gate / resonator | Sigil, Library, Ritual chamber / Observatory / Lamp shed + Tillinghast lab | 3-6 |

Floors: resonator needs 4 floor rooms (Sigil, Library, Tillinghast, Watch gallery): beam
level 2 is bought by step 2. With the Shrine every other row fits in 3 floors. A variant may
pick rifleman `b` (`bot.strategies.<row>.branches.rifleman = "b"`, Shooting range only).

## 2. What rooms unlock, and how the bot uses it

- Towers: the row's `cycle`/`prefix` items, built through rule R. No new strategy rows.
- Upgrades: L2 picks via `next_upgrade` + rule R (rifleman `a` -> Watch gallery).
- People: crewed builds hire on the spot (room stands); dawn arrivals fill the reserve, so
  riflemen from the Keeper's quarters (+1/dawn, 4 beds) stand as night posts through the
  existing `night_posts` (LT-32) even with `crew_reserve` 0. That is the game rule, not a bot
  choice; `posts` in the RUN lines shows it.

## 3. RUN line keys (tools/bot_runs.gd) and lab report

New keys, **only when `_cfg.rooms_on()`** (like the two-front keys; rooms-off RUN lines and
the golden runs stay byte-identical):

| key | value | source in `_play` |
|---|---|---|
| `rooms` | room id -> day built (int, `wave_index + 1`), built-in rooms left out | `ROOM_BUILT` |
| `room_gold` | $ paid for rooms | `-event_deltas["GOLD_CHANGED:room"]` |
| `arrivals` | crew kind -> men arrived at dawn | `CREW_CHANGED` reason `arrive` by `kind` |
| `unlocks_used` | `"tower:<id>"` -> builds, `"branch:<t>.<b>"` -> L3 upgrades, only targets some room opens | `TOWER_BUILT` / `TOWER_UPGRADED` + `cfg.rooms.openers_of` |
| `locked_waits` | days the purchases ended saving for a room or its beam | policy counter |
| `rooms_unreachable` | sorted list of targets SKIPped | policy `unreachable` |

Lab (`balance.py`): new `rooms_table(variants, strategies, results)` after `hp_table`, empty
when no run carries `rooms`:
- one row per variant x room built in any of its runs (rooms.json order is not known to the
  lab: sort by median day, then id): cell `k/N dM` (runs that built it of N, median day M);
- per variant: `rooms built` (mean count), `room gold` (mean), `locked waits` (mean),
  `gold left` (mean `gold`), `wave reached` (`wave_reached_cell`, so it shows on one-front
  maps too), and one row per `unlocks_used` key: mean per run.
HP left and waves survived stay in `hp_table` / `waves_table` (the non-saturating metrics).

## 4. Room data and room-cost variants

Rooms stay out of `data/` (owner Q3, recommended a). The lab gets its own copy:
- `tools/balance/maps/rooms_v1.rooms.json` = `tests/fixtures/rooms_full.json`;
  `tools/balance/maps/rooms_v1.crew.json` = `tests/fixtures/crew_rooms.json` (copied once;
  README says a copy does not follow later edits, as for waves files).
- `balance.py`: `OPTIONAL_DATA_FILES = {"rooms.json"}`: `files` may name it although
  `data/` lacks it; `materialize` checks a patched file in `dest`, not in `DATA` (a
  `rooms.json` patch without `files` stays an error). `BOT_OPTIONAL_KEYS` gets
  `("tunables",): {"shrine_night": 0}`.
- Variants (each a full copy of the keys; there is no variant inheritance):

```json
{"description": "LT-216 rooms on, start $300 (LT-211 §8 arm 2)",
 "files": {"rooms.json": "rooms_v1.rooms.json", "crew.json": "rooms_v1.crew.json"},
 "patch": {"economy.json": {"starting_gold": 300}}}
```
  `rooms_v1`; `rooms_cost_x2` / `rooms_cost_d2` = the same plus
  `"rooms.json": {"rooms": {"boathouse": {"cost": 120}, ...}}` for all 12 bought rooms
  (halves: 30/40/30/40/60/50/50/50/75/75/75/90); `rooms_shrine_free` = cost 0, `needs` [],
  `bot.tunables.shrine_night` 1. The arm-1 reference is the existing `baseline` (rooms off).
  Per-tier and Shrine-only arms are later variants of the same shape (measure slice).

## 5. Edit map (two code slices, no common file)

**S2a bot (GDScript)** - read first: `sim/view/sim_reader.gd:148-190`,
`sim/core/systems/room_system.gd` `locked` 43, `can_build_room` 181, `build_room` 205;
`sim/defs/rooms_config.gd` `openers_of` 163; `simulation.gd` `upgrade_branches` 288-299.
- `sim/view/sim_driver.gd` after 169: forwarders `rooms_on`, `room_locked`, `can_build_room`,
  `rooms_built`, `can_hire_kind` (through `_reader`, as `upgrade_branches_of` 140).
- `tools/bot/bot_strategies.gd`: per-run state near 25-40 (`locked_waits`, `unreachable`,
  `_waited_today`); `act` 86-151 (build path, upgrade path, early fill, Shrine step);
  `lighthouse_next` 154-162 (third element); `hire_reserve` 367-391; `next_upgrade` 490-520
  (locked picks, `[id, branch, room]`); new `room_to_buy`, `try_room`, `day_of` after 520.
- `tools/bot/strategy_table.gd`: `OPTIONAL_TUNABLES` 30-32 `shrine_night: 3`; var near 67.
  `strategies.json` unchanged (optional tunable stays out of the file).
- `tools/bot_runs.gd`: header docs 80-96 (new keys); policy reset 257-262; event `match`
  301-345 (`ROOM_BUILT`, `CREW_CHANGED` arrive, `TOWER_BUILT` and `TOWER_UPGRADED` 331
  unlocks); run dict tail 382-387 (keys under `if _cfg.rooms_on()`).

**S2b lab (Python + data)** - read first: `balance.py` `apply_patch` 115, `load_variant` 158.
- `tools/balance/balance.py`: constants 42-58 (`OPTIONAL_DATA_FILES`, `BOT_OPTIONAL_KEYS`);
  `_check_files` 196-220; `materialize` 223-243 (patch target check on `dest`); new
  `rooms_table` after `hp_table` 403-420; `report` 571-622 (call it after `hp_table`).
- New `tools/balance/maps/rooms_v1.rooms.json`, `rooms_v1.crew.json`; new variants
  `rooms_v1`, `rooms_cost_x2`, `rooms_cost_d2`, `rooms_shrine_free`.
- `tools/balance/README.md`: `files` section 110-135 (optional `rooms.json`), "Read the
  table" 211 (rooms table and RUN keys).

The RUN key contract in §3 is the only interface between them; S2b tests use fake runs.

## 6. Behaviours the tests slice pins

1. Rooms off (data/): no `build_room` issued, no room RUN key, golden unchanged - `act`, `_play`.
2. A locked build item after `build_first` buys its opener room, then the tower the same day - `act`/`try_room`.
3. A chain is bought prerequisites first (gate: Sigil, Library, Observatory) - `room_to_buy`.
4. A room it cannot afford saves: nothing else bought that day, `locked_waits` +1 once - `try_room`.
5. Floors full: the beam level is bought before the floor room - `try_room`.
6. Floor room with no beam level left / `--lighthouse=0`: item skipped, in `rooms_unreachable` - `try_room`.
7. Before `build_first` towers stand, a locked item becomes a rifleman - `act` (early fill).
8. Locked rifleman `a` pick at L2 buys the Watch gallery, then upgrades - `next_upgrade`, `act`.
9. Shrine: none before day `shrine_night`, bought from it; 0 = never - `act`.
10. Cap guard: an occult row whose Sigil room breaks `cap_floor` takes its fallback - `try_room`.
11. `hire_reserve` hires only kinds whose room stands - `hire_reserve`.
12. RUN keys `rooms` (day), `room_gold`, `arrivals`, `unlocks_used` match the events - `_play`.
13. `shrine_night` optional, default 3, negative rejected - `StrategyTable._read_tunables`.
14. `files` may add `rooms.json`; any other name missing from data/ still errors - `_check_files`.
15. A `rooms.json` patch edits the copied file; without `files` it errors - `materialize`.
16. `rooms_cost_x2`/`_d2` costs are exactly x2 / //2 of `rooms_v1.rooms.json` (computed in the test) - variants.
17. `rooms_table`: `k/N dM`, unlock rows, empty without `rooms` - `rooms_table`, `report`.

## 7. Owner questions (answered 2026-12-18: Q1 "Копить с 3-го дня (Recommended)", Q2 "Стрелки до 5 башен (Recommended)", Q3 "Копия в лаборатории (Recommended)")

**Q1. Should the bot save money for the Shrine?** The Shrine is the room that gives night
luck: rare relics (sold for gold) drop about as often as for today's player who calls the
night at once (luck 1.8 instead of 1.0). With the Sigil room it needs, it costs $200. Spec
says "from night 3 the bot buys the Shrine when it can", which can be read two ways, and the
lab numbers depend on it.
- (a) **(Recommended)** From day 3 the bot saves for it before any other purchase, so every
  run has the Shrine by about day 4-5. Benefit: the luck effect is really measured. Risk:
  2-3 days without new towers or upgrades around waves 3-5.
- (b) It buys the Shrine only with gold left over after towers and upgrades. Benefit: towers
  are never delayed. Risk: the bot spends almost all its gold each day, so many runs may
  never build the Shrine and the lab cannot tell what it is worth.

**Q2. What does the bot do at the start when its strategy's tower is far away?** With $300
a "Silver Key Gate" strategy needs three rooms ($360) before its first gate ($140); the spec
says "save", so after two riflemen it would build nothing until about day 4.
- (a) **(Recommended)** Until the first 5 towers stand, a locked tower is replaced by a
  rifleman; rooms start after that. Benefit: the lab compares towers, not a bot that starved
  itself in wave 2. Risk: the expensive towers arrive 1-3 days later than a greedy player's.
- (b) Save strictly, as the spec says. Benefit: shows how risky a "rush the gate" plan is.
  Risk: gate, circle and resonator may look weak only because of the bot's opening.

**Q3. Where does the lab keep the rooms table while rooms are off in the game?**
- (a) **(Recommended)** A lab copy (`tools/balance/maps/`) that a variant switches on. The
  shipped game does not change at all. Risk: a third copy of the table (game tests, lab,
  later the real file); edits must be copied by hand.
- (b) Ship `data/rooms.json` with `"enabled": false`; a variant turns it on and changes
  prices. Benefit: one table that later just gets switched on. Risk: the game ships a room
  file this release (inert, but your "rooms off" decision said no file), and every test that
  reads the game data now also parses it.

## 8. Review S9 outcome (2026-12-18)

- F1 (bug): `tools/bot_runs.gd` ROOM_BUILT handler logs the room day one day late (`call_wave`
  runs in the same tick, so `wave_index` already moved). Fix: capture the act's day before
  `act()` and use it for ROOM_BUILT.
- Convergence (rooms on, two-front map): every strategy built 10 riflemen and no own tower, because
  early fill lasts until `fronts_ready` (~10 towers here), upgrades come before builds, and Shrine
  saving fills days 4-8. Owner decision: "Сначала своя башня (Recommended)" - once `fronts_ready`,
  the row's next build item (with its room chain through rule R) comes before tower upgrades until
  the row's own tower has stood once. Early fill still ends at `fronts_ready`.
- Verify F1 (S15, fixed in S17): `own_first` could hold the lighthouse and upgrades for the
  whole run. Now it is also false (a) for the rest of a day on which a build it put first found
  no cell (`_own_no_cell_day`; retried the next day, since towers and barricades leave the board
  and free cells), and (b) while the next room on the own tower's way fails the row's cap guard
  (checked live like the tower's own reserve; any row kind). Nothing is added to `unreachable`,
  so the §1 rule that a cap-blocked room is not unreachable stays. Rooms off: unchanged.

## 9. Controls for verify (tests slice S14)

Eight controls, one per behaviour or fix. Each is a code revert (never a test edit) that must make
the named test fail. GD controls (G1-G5, G8-G10) go in one worktree build and run `--test` targets of
`tests/bot_rooms_test.gd` / `tests/strategy_table_test.gd`; Python controls (P1-P3) need no build
(`python3 -m unittest discover -s tools/balance/tests`). Revert, run, `git checkout -- .`, next.

| id | lang | behaviour | revert (file: function) | test that must fail |
|---|---|---|---|---|
| G1 | GD | 3 chain, prerequisites first | `tools/bot/bot_strategies.gd`: `_first_unbuilt` - return `id` before the `for n in needs` loop (the room before its prerequisites) | `bot_rooms_test.gd::test_room_to_buy_returns_prerequisites_first` (also `..._follows_the_listed_order_of_needs`, `test_a_chain_is_bought_in_order_through_act`) |
| G2 | GD | S13 own tower before upgrades | `tools/bot/bot_strategies.gd`: `act` - `var own_pending := rooms and own_first(...)` becomes `var own_pending := false` | `bot_rooms_test.gd::test_act_buys_the_own_tower_and_its_rooms_before_upgrades` |
| G3 | GD | S13 F1 room day is the buying day | `tools/bot_runs.gd`: `_play`, ROOM_BUILT handler - `rooms_day[ev.data["room"]] = act_day` becomes `= st.wave_index + 1` | `bot_rooms_test.gd::test_run_keys_match_the_events_and_the_room_day_is_the_buying_day` |
| G4 | GD | 5 floors full buys the beam level | `tools/bot/bot_strategies.gd`: `try_room` - delete the `if res == NO_FREE_SLOT and def.slot == SLOT_FLOOR ...` block (go straight to `_skip`) | `bot_rooms_test.gd::test_full_floors_buy_the_beam_level_before_the_floor_room` (also `..._no_gold_for_the_beam_level_save`) |
| G5 | GD | 9 Shrine from `shrine_night` | `tools/bot/bot_strategies.gd`: `shrine_step` - `day_of(sim) < table.shrine_night` becomes `<=` | `bot_rooms_test.gd::test_shrine_chain_is_bought_from_shrine_night` |
| G8 | GD | S17 F1 no-cell day (own tower retried next day, upgrades go on) | `tools/bot/bot_strategies.gd`: `act` - delete the `if cell == Placement.NO_CELL and own_pending:` block (the `_own_no_cell_day = day_of(sim)` / `continue` pair) | `bot_rooms_test.gd::test_own_first_is_false_on_the_no_cell_day_and_retries_the_next_day` (also `test_no_cell_day_goes_on_to_buy_an_upgrade`) |
| G9 | GD | S17 F1 cap-blocked room does not hold upgrades | `tools/bot/bot_strategies.gd`: `own_first` - delete the `if sim.room_locked(key):` block (the room's `cap_allows` check) | `bot_rooms_test.gd::test_own_first_is_false_while_the_next_room_is_cap_blocked` |
| G10 | GD | F3 exact RUN keys (`unlocks_used`) | `tools/bot_runs.gd`: `_play`, TOWER_UPGRADED handler - replace the `_count_unlock(RoomsConfig.branch_target(...))` line with `pass` (or in TOWER_BUILT the `tower_target` one; deleting it leaves an empty `if`, a parse error) | `bot_rooms_test.gd::test_run_unlocks_used_counts_an_unlocked_branch` (TOWER_BUILT variant: `test_run_unlocks_used_counts_the_own_tower_exactly`) |
| P1 | Py | 15 patch target is the copy | `tools/balance/balance.py`: `materialize` - `os.path.join(dest, f)` in the patch-target check back to `os.path.join(DATA, f)` | `test_rooms.py::PatchTargetTest::test_patch_edits_the_copied_file_and_not_the_source` (and `OptionalRoomsFileTest` stays green) |
| P2 | Py | 14 `rooms.json` optional in `files` | `tools/balance/balance.py`: `OPTIONAL_DATA_FILES = {"rooms.json"}` becomes `set()` | `test_rooms.py::OptionalRoomsFileTest::test_rooms_json_may_be_named_although_data_lacks_it` |
| P3 | Py | 17 rooms rows sorted by median day, then id | `tools/balance/balance.py`: `rooms_table` - `order = sorted(days, key=lambda k: (_median(days[k]), k))` becomes `sorted(days)` | `test_rooms.py::RoomsTableTest::test_rows_sort_by_median_day_then_room_id` |

Not controlled (pinned, but cheap to cover by the above): 11 `hire_reserve` (reverting its
`can_hire_kind` skip fails `test_hire_reserve_hires_only_kinds_whose_room_stands`; verify may add it
as G6), 13 `shrine_night` default (`OPTIONAL_TUNABLES` 3 -> 0 fails
`strategy_table_test.gd::test_shrine_night_is_optional_default_three_and_read_from_the_file`; G7),
16 variant costs (editing a number in a variant file fails `RoomVariantsTest`).
