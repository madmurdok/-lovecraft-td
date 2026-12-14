# LT-247: flood-aware bot barricades and lab arm A6 (dams on vs off)

Status: approved by the owner 2026-12-14 ("Утверждаю (Recommended)"); Q1 = (a), Q2 = (a), see §6. Inputs: LT-245 finding
(`docs/design/LT-239/lab-spit-balance.md`, last section), LT-210 §3/§4.1/§8, LT-179 §5,
LT-182 §2 (bot barricade policy).

## 1. Problem

A barricade is also a dam: in a sea-level flood its cell counts `dam_levels` (default 1)
higher, so water that would flow past it stops there. The only thing a flood does in the game
is pick **where the Deep Ones come ashore** (LT-179 §5): any flooded cell can be a spawn cell.
Holding water back keeps them further from the lighthouse, so they walk longer under fire.

LT-245 added a lab switch (`barricades.json` `dam_levels` 1 vs 0) to measure what the dam is
worth (LT-210 §8 arm A6). Both arms played identically, because the lab bot places barricades
only where its towers fire on the next wave's route; it never looks at the water. A barricade
that dams nothing cannot show a dam effect.

**Measured on the shipped map `spit_01` (headless probe of `FloodRules` on `data/map.json`,
this slice):**

| flood | cells flooded | cells where a barricade holds back more than its own cell (dam 1) | same with dam 0 |
|---|---|---|---|
| level 1 (waves 8, 13) | 15 | none: every flooded cell touches the open sea | none |
| level 2 (wave 15) | 30 | 9 cells, all at height 1; best (43,8) keeps 11 of 30 cells dry | none (each keeps only itself dry) |
| level 3 (not in waves.json) | 50 | 7 cells at height 2, best keeps 5 | none |

With the best dam at (43,8), the nearest flooded cell on wave 15 moves from 19 to 26 cells
from the lighthouse, the same as a level-1 flood. **So on `spit_01` dam height barely matters
for the player at all:** it can change one flood of 20 waves (wave 15), and only if a barricade
stands on one of 9 cells. Of those, only (43,8), (42,8) and (41,8) move the nearest spawn by 5-7
cells; the other six keep 2-4 cells dry and move it by 0-4 cells. Arm A6 measures how much that
one change is worth; a small or null result is the expected answer, not a failed measurement.

## 2. The rule

### 2.1 Flood-relevant cells

On a day whose next wave has a **sea-level flood** (`board_snapshot().flood_level > 0`, so the
day's forecast `flood_forecast` is a level plan):

- Candidates: the forecast cells (in its take order, sea first) that `can_build_barricade`
  accepts. A cell outside the forecast can never change the water (it is dry, or a wall).
- Score `saved(c)` = `flood_forecast.size()` - the size of the same plan with one more standing
  barricade on `c`. The bot gets the second plan from a **new pure sim query**,
  `SimDriver.flood_preview_if_barricade(c)`: the next wave's level plan with the standing
  barricades plus `c`, under the config's own `dam_levels`. The bot copies no flood rule
  (LT-147 decision B: tools reach rules only through the driver; G1/G17 guards).
- A dam cell qualifies when `saved(c) >= barricade_flood_min` (default 2: it must keep at least
  one cell dry besides its own; a barricade cell never floods in either arm, so `saved` is 1 for
  any forecast cell when the dam does not hold). The best is the highest `saved`, ties to the
  first in take order (seaward).

With `dam_levels` 0 no cell ever qualifies (every `saved` is 1), so the dam-off bot does not
dam; it plays exactly as the route-fire bot of LT-245 (see Q1).

Score choice: kept cells, not the distance of the nearest flooded cell. On `spit_01` both pick
the same cell, (43,8). Cells kept dry is one subtraction, while the distance needs a walk field
the driver does not expose to tools. The distance is a possible later refinement.

### 2.2 When the bot spends a barricade on it

In `day_barricades`, after the repairs and **before** the route-fire build (the dam goes first
on a flood eve):

1. If the next wave has no level flood: remove every standing dam the bot built (refund at
   `sell_refund_ratio`, 0.7; 12 gold lost per dam), so the slot returns to route fire. Done with
   dams.
2. Else, while the bot's standing dams number below `barricade_flood` and the best qualifying
   cell exists: build it. If the board is at `min(barricade_max, barricade_cap)` barricades,
   first remove the route-fire barricade with the least `cover()` (ties: lowest id), but only
   when gold is at least the barricade cost. After each dam is built the next best is
   re-scored with it standing, so a second dam never duplicates the first.
3. Dams are recorded in `dam_cells` (cell -> true, reset per run like `barricades_skip`). They
   are never checked by the detour revert (that check judges only the route-fire build of the
   same call) and never enter `barricades_skip`. They are repaired like any barricade.
4. Then the existing route-fire step runs unchanged. Dams count toward `barricade_max`, so on a
   flood eve with a full cap it builds nothing.

A dam stays up while consecutive waves flood (no churn) and comes down the first day whose
next wave has no level flood. On `spit_01` that means: built on the day before wave 15 (if
the bot has `build_first` towers and 40 gold), removed the day before wave 16.

### 2.3 Strategy parameter or global

Global tunables in `strategies.json` `tunables`, next to `barricade_max`. They are not
per-strategy rows, because barricades are a shared policy today:

| key | default | meaning |
|---|---|---|
| `barricade_flood` | 0 | dams the bot keeps at once; 0 = the rule is off |
| `barricade_flood_min` | 2 | cells a dam must keep dry (its own included) to be built |

Both go into `OPTIONAL_TUNABLES` (missing = default) **and** into the shipped
`strategies.json` with their defaults. A variant's `bot` patch can only change keys the file
already has (balance.py `apply_patch`).

### 2.4 Existing behaviour where the rule does not apply (guarantee)

- `barricade_flood` 0 (shipped file, every existing variant): `day_barricades` skips the new
  block before any new call, so the commands issued are exactly today's. The new query is never
  called and is pure anyway (no state, RNG, event or command log change), so the golden
  replay/trace digests do not move. Pinned by test B2, the unchanged
  `tests/bot_barricade_policy_test.gd`, and the golden replay test.
- No level flood next wave (volume floods, two-front volume maps, flood-free waves):
  `flood_level` is 0, the block only removes dams the bot itself built (none in those runs).
  The query returns the unchanged preview for a volume flood, so `saved` is 0 even if called.
- `dam_levels` 0: no cell qualifies, so the commands are the same as the route-fire bot. Lab check
  in §5 step 1.

## 3. Edit map

Change (line ranges at 583487c):

| file | lines | change |
|---|---|---|
| `sim/core/systems/flood_system.gd` | 58-68 `_level_plan` | take the barricade dict as a parameter (callers pass `_state.barricade_at`) |
| same | after 85 (`preview_cells`) | `preview_if_barricade(cell) -> Array[Vector2i]`: for a level flood of `_preview_wave`, `_level_plan` on a **copy** of `barricade_at` plus `cell`; else a copy of the preview |
| `sim/core/simulation.gd` | after 677-688 `flood_preview` | `flood_preview_if_barricade(cell)`: BUILD only (else empty), forwards to FloodSystem |
| `sim/view/sim_reader.gd` | near 182 `can_build_barricade` | forward |
| `sim/view/sim_driver.gd` | 116-122 (barricade queries) | forward, doc comment |
| `tools/bot/bot_placement.gd` | after 182-199 `barricade_cell` | `static func dam_cell(sim, min_saved) -> Vector2i` (§2.1) |
| `tools/bot/bot_strategies.gd` | 22-36 vars; 385-413 `day_barricades` | `dam_cells`, `dams_built`; the §2.2 block before the route-fire build; displacement |
| `tools/bot/strategy_table.gd` | 20-27 `OPTIONAL_TUNABLES` + doc; 54-58 vars | `barricade_flood` 0, `barricade_flood_min` 2 (validated by `_read_tunables` as counts) |
| `tools/bot/strategies.json` | `tunables` | the two keys with defaults |
| `tools/bot_runs.gd` | 36-42 header; 248-256 per-run reset; 289-305 `match ev.type`; 341-366 RUN dict | reset `dam_cells`/`dams_built`; tally `flood_cells` (+= `FLOOD_RISING` `cells.size()`); RUN keys `dams_built`, `flood_cells` |
| `tools/balance/variants/` | new | `lt247_dam_on.json` / `lt247_dam_off.json`: `"bot": {"tunables": {"barricade_max": 3, "barricade_flood": 1}}`, `dam_levels` 1 / 0 |
| `tools/balance/README.md` | 83-92 *Dam height* | the flood-aware policy, the new RUN keys, the lt247 variants |
| `tests/bot_flood_dam_test.gd` | new | §4 |

Read for context: `FloodRules.level_mask` / `compute` (sim/rules/flood_rules.gd 59-77, 139+),
`FloodSystem.plan_preview` (44-56), `Simulation._replan_after` (875-882),
`BarricadeSystem.can_build_barricade` / `remove_refund` (77-99, 127-130),
`Placement.cover` / `route_fire` (171-214), `tests/flood_level_test.gd` (fixture `v3_flood`,
`DAM`, `BEHIND_DAM`, `_sim`), `tests/bot_barricade_policy_test.gd` (`_policy`, `_table`).
Not touched: `bot_runs.gd` play loop, `balance.py` (the observation is read from logs, §5).

## 4. Behaviours the tests must pin (fixture `tests/fixtures/maps/v3_flood`, level 2 next wave)

The fixture: a level-2 flood fills the lane (18..24, 4); a barricade on `DAM` (21,4) keeps
(18..21, 4) dry (saved 4); a shoal cell (22..24, 4) is height 0, so a barricade there keeps
only itself dry (saved 1). Route fire is switched off in B1-B5 with `barricade_min_cover` 99.

| # | behaviour | control revert (code, never the test) |
|---|---|---|
| B1 | `barricade_flood` 1, `barricade_max` 3: the bot builds exactly `DAM`, and the forecast loses `BEHIND_DAM` and `DAM` | `dam_cell` scores every candidate 1 (ignores `saved`) -> picks the first forecast cell, a shoal |
| B2 | same board, `barricade_flood` 0 (and the shipped table): no barricade, no new query issued | `OPTIONAL_TUNABLES` default `barricade_flood` 1 and the shipped value dropped from the test's table -> builds |
| B3 | `dam_levels` 0: nothing qualifies, nothing built | `barricade_flood_min` default 1 -> builds a cell |
| B4 | the query: `flood_preview_if_barricade(DAM)` = level-2 forecast minus `BEHIND_DAM` and `DAM`; afterwards `flood_forecast`, `barricades`, gold and the command log are unchanged | (a) the hypothetical cell not added to the copy -> equals the full forecast; (b) write into `_state.barricade_at` instead of a copy -> state changes (one control per sub-case; group them in one build) |
| B5 | full cap: `barricade_max` 1, one route-fire barricade standing; on the flood eve the bot removes it and builds `DAM` | skip the displacement -> no dam |
| B6 | the dam survives the detour revert and stays while the next wave floods; on the first day whose next wave has no flood it is removed (refund 0.7) | drop step 1 of §2.2 -> the dam stays |
| B7 | a bot run on the fixture prints RUN `dams_built` 1 and `flood_cells` = the flooded set size of its flood wave (4 smaller than without the dam) | drop the `FLOOD_RISING` tally -> `flood_cells` 0 |

7 controls (B4 counts its two sub-cases as one behaviour, two patches in one build). The
unchanged-elsewhere guarantee (§2.4) is pinned by the existing barricade-policy and golden
tests, not a new control. No timers or threads: no 5x repeats.

## 5. Measurement spec (arm A6)

Setup: shipped `spit_01`, shipped `waves.json` (20 waves; level floods 8/13/15 at levels 1/1/2),
gold 1000, all 10 strategies, 20 seeds = 200 runs per arm. Record `uptime` before/after (the
report header does) and `/usr/bin/time -p` around the call.

1. **Dry run, guarantee check** (1 seed, 2 strategies, under a minute):
   `python3 tools/balance/balance.py lt245_dam_off lt247_dam_off --seeds=1 --strategies=mundane,occult`.
   Every RUN field except the new `dams_built` / `flood_cells` must match between the two
   variants (`dams_built` 0). If not, stop: the rule leaks into dam-off play.
2. **The arm:**
   `/usr/bin/time -p python3 tools/balance/balance.py lt247_dam_on lt247_dam_off --seeds=20 --out=<.data>/LT-247/a6.md --work=<.data>/LT-247/work`
   (`<.data>` = `~/Projects/ClaudeProjects/.data/lovecraft-td`). One background launch; the
   20-seed job timeout is 1320 s, so 2 arms x 10 jobs / 3 parallel should finish well under an
   hour.

Metrics, per arm and strategy, from the report:
- losses (`wins/losses` table);
- **wave reached** ("Where runs end": the loss-by-wave distribution and mean waves survived).
  This is the metric that does not saturate (LT-239: all bots lose by ~wave 18, so losses are
  near 20/20 in both arms);
- lighthouse HP left (mean/median; 0 for lost runs, so secondary).

**The cheap observation that proves the arms differ** (not reported by the lab today; added as
RUN keys, read from logs, no balance.py table):
- `dams_built` per run: dam-on > 0 in runs that reach the wave-15 eve, dam-off exactly 0.
- `flood_cells` per run: dam-on smaller by 11 (30 -> 19 on wave 15) in runs with a dam on
  (43,8). The "Sim events per run" table already shows a side effect for free
  (`BARRICADE_BUILT` / `BARRICADE_REMOVED` higher in dam-on).

One-liner for the note (count runs, sum per arm):
`python3 -c "import json,glob,sys;[print(v,sum(1 for f in glob.glob(f'{sys.argv[1]}/logs/{v}.*.log') for l in open(f) if l.startswith('RUN ') and json.loads(l[4:])['dams_built']>0), sum(json.loads(l[4:])['flood_cells'] for f in glob.glob(f'{sys.argv[1]}/logs/{v}.*.log') for l in open(f) if l.startswith('RUN '))) for v in ('lt247_dam_on','lt247_dam_off')]" <work>`

If the dam-on arm shows `dams_built` 0 everywhere, the observation failed: the arms measured
nothing; report that, do not read the losses. Expected: the effect is confined to runs that
reach wave 15 and visible only in wave reached. A difference under ~0.2 waves mean at 200 runs
is a null result: state that dam height does not matter on `spit_01`.

## 6. Open questions for the owner

**Q1. What should the dam-off arm compare against?** Without the dam, a barricade on the water's
path holds nothing back, so a sensible player would not spend one there.
- (a) **Each arm plays its own rules well (Recommended).** With the dam, the bot builds the dam on
  the day before wave 15. Without it, the bot uses those barricades for fire as before. This
  answers "how much does dam height help a player who knows the rules". Risk: the arms differ
  in where barricades stand too, not only in the water.
- (b) **Same barricades in both arms.** The dam-off bot still builds the wave-15 barricade on
  (43,8), which holds back nothing. This isolates the water rule alone. Risk: it measures a
  player making a useless move, and it needs one more tunable.

**Q2. The bot's barricade limit (3) is usually full by wave 15. Where does the dam's slot come
from?**
- (a) **On the day before the flood, take down the weakest fire barricade for the dam
  (Recommended).** It costs about 12 gold per swap and touches only flood eves. Risk: a little
  less fire on routes during the flood wave.
- (b) **Dam only if a slot happens to be free.** Simplest. Risk: likely few or no dams, so A6
  measures nothing again.
- (c) **Keep one slot reserved all game.** Risk: the bot plays waves 1-14 with one barricade
  fewer for a single flood, which mixes a second effect into the arm.

**Owner decisions (2026-12-14):**
- Q1: "Каждая серия играет разумно (Recommended)" = (a), each arm plays its own rules.
- Q2: "Снять слабую баррикаду (Recommended)" = (a), swap out the weakest fire barricade on a flood eve.

## 7. Risks

- **Small, late effect.** Only wave 15 can change, and only in runs that reach it. Many runs
  lose earlier, so the signal may be below noise. Section 5 says how to call that a null result.
- **Dams change routes too.** (43,8) is a sea channel cell. A barricade there adds breach weight,
  so wave-15 sea enemies may detour or stop to break it. In arm (a) that is part of "playing the
  dam", and the note will say so.
- **Gold churn.** A swap plus the later removal cost about 24 gold per run. That is negligible at
  1000 starting gold.
- **Stale dam**: if two consecutive level floods differ in level, a dam built for the first
  may hold nothing in the second and is kept (no removal while floods continue). `spit_01`'s
  floods are not consecutive (8, 13, 15), so this does not arise today.
- **Purity of the new query.** It must copy `barricade_at`. Writing into the live dict would
  change state and the golden digests (B4 control b).
- **Rift sites or an enemy** can make the best cell unbuildable. The next best is taken, and B1
  pins the order only on a clean board.
- **Cost.** At most ~30 plan recomputes (one Dijkstra each over 57x18 cells) per flood eve:
  negligible next to a wave.

## 8. Results (LT-247/S6)

Run 2026-12-14 22:33-23:34 on commit `1a8103f` (release-0.28.0 merged in), 3 Godot processes at a
time, `real 3603 s / user 9794 s / sys 121 s`; load average 33 at start (falling after another
session's job stopped), 4.8 at end. An earlier attempt the same evening at load 150-600 timed out
three strategies and was discarded unread.

**Dry run (guarantee).** `lt245_dam_off` vs `lt247_dam_off`, 1 seed, mundane + occult: 0 mismatches
in every RUN field except the new `dams_built` / `flood_cells`, and `dams_built` 0. With no dam
possible the bot plays exactly as before LT-247.

**Arm A6.** `lt247_dam_on` vs `lt247_dam_off`, 20 seeds x 10 strategies, 0 timeouts.

| metric | dam_on | dam_off |
|---|---|---|
| losses (of 200) | 199 | 199 |
| mean wave reached | 16.8 | 16.8 |
| lighthouse HP left, mean | 0.0-0.3 (demolition) | 0.0-0.8 (demolition) |
| runs with a dam built | 198 / 200 (madness 18/20) | 0 / 200 |
| dams per run | 1.0 | 0 |
| flooded cells, mean per run | 48.8 | 59.7 |
| barricades built / removed, per run | 6.2-13.3 / 2.5-9.1 | 4.7-12.2 / 1.1-9.1 |

Per strategy, mean wave reached differs by at most 0.2 (battery 17.6 vs 17.8; every other strategy
0.0-0.1), and the losses-by-wave rows move by one or two runs between adjacent waves.

**Verdict: null result on outcome, with a working control.** The arms are told apart (198 runs with
a dam against 0, flooded cells down 18 %), so the null is a measurement, not a blind spot: the bot
dams the flood as designed, and keeping ~11 cells dry does not change how far it gets (difference
in mean wave reached 0.0, under the 0.2 threshold of §5). Removing a route-fire barricade for a dam
at full cap shows only as ~1-2 more removals per run in dam_on; the RUN line does not record why a
barricade was removed, so "removed without a dam" is not measurable from these logs.

Raw report: `.data/lovecraft-td/LT-247/a6.md` (outside git).
