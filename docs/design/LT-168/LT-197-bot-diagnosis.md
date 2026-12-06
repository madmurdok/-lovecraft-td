# LT-197/S4: why the bot loses every two-front game in wave 2-3

Question (from S2, `LT-197-gold-calibration.md`): on `lt196_two_front` the bot loses 200/200 and dies in
wave 2-3 at any starting gold up to 2400, builds ~5 towers at 300 and 600 gold, and lights 0-3% of
rift sites; on `lt196_two_front_allsea` it reaches wave 6 and its tower count grows with gold. Why?

## Result in short

1. **The killer is the first sea wave, not the land side or the rifts.** The side table
   (`tools/balance/maps/two_front_s1.waves.json`) is L S S L L S L S S S. Wave 1 (land) is held
   with 0-2 HP lost in every trace. Wave 2 (sea: 12 cultists + 2 Deep One groups = 10 Deep Ones,
   packs of 4-6) or wave 3 (sea: 14 Deep Ones + 6 hybrids) then walks to `L` almost unshot:
   every leak in a fatal wave is a sea enemy, mostly Deep Ones (speed 1.6, ~24 s from the sea
   edge to `L`).
2. **Cause A (bot, main): the bot spends day 2 on the wrong things.** After 5 towers
   (`build_first`) `act` puts oil, the lighthouse level and *upgrades of existing towers* before
   any new build. All 5 day-1 towers stand on the land side, so on day 2 the gold (60 wage +
   relic sales) goes to oil (to 12, 90 g) and an upgrade of a land tower; no sea tower is built.
   At 1200 gold the whole stock goes on day 1 into L3 upgrades of the 5 land towers, the
   lighthouse level and oil (1145 of 1200 g). That is why tower count stays ~5 and gold does not
   help.
3. **Cause B (bot): look-ahead does not move day-1 towers toward the centre.** With weights 4/2/1
   on waves 1(L)/2(S)/3(S), deep land cells (exposure 18-24 land) beat centre cells: on this map a
   rifleman next to `L` sees at most 3 land and 6 sea route cells (the spine and rocks leave only
   the routes' last few cells within reach). All five day-1 towers are on the land side,
   3-8 hex steps from `L`, and fire 0 shots in sea waves. `front_lookahead` 1 and 3 give the same
   day-1 placement and the same wave reached (wave 2) in the traces.
4. **Cause C (map/economy): the first sea wave comes after one wave of income.** All-sea needs ~5
   L1 towers on the sea side to clear wave 2 with 5 HP lost. On two-front the player has to pay
   for two such sets (~2 x 270 g) before wave 2, with 300 start + ~60-150 g day-1 income. Even a
   bot that builds sea towers on day 2 affords only 2-3 of them at 300 gold (prototype below:
   wave 2 -> 3).
5. **Rifts are not the problem.** Rift spawns are 3 hybrids on wave 1 (one per site) and are
   killed by the land towers; at most 2 rift hybrids leaked in any traced wave 1. The 0% lit
   share is real (no light caster stands within reach of the sites at (15,9), (15,11), (17,3)),
   but it does not decide the games.

## Method

Throwaway probe (session scratchpad `lt197s4/probe.gd`, not committed): plays exactly like
`tools/bot_runs.gd` `_play` (same `Strategies` policy from `tools/bot/bot_strategies.gd`, `act` every
30 ticks, same tick cap) and prints, per day: gold before/after, oil, lighthouse level, every tower
(cell, side, distance to `L`, path cells of land/sea routes in its current range), and the
purchase it stopped at (`next_upgrade`, `lighthouse_next`, `order` + `Placement.best_cell`); per
wave: enemies spawned/killed/leaked by type and side (rift spawns tagged), leak times, shots and
kills per tower. Data dirs built by `tools/balance/balance.py --check` (`materialize`). A second
probe (`map_scan.gd`) counts cells that reach both fronts. Runs: seeds 1000-1002, strategies
mundane/light/occult/battery at 300, mundane/light at 1200, mundane/light/battery at 600,
all-sea mundane/light at 300 (seeds 1000-1001), and two-front with `front_lookahead` 1.
Machine: load 4-24 (other work on the machine); each run ~5 s user, results are deterministic per
seed.

Code read: `tools/bot/bot_strategies.gd` (`act`, `order`, `next_upgrade`, `lighthouse_next`,
`bot_oil_target`, `tower_count`), `tools/bot/bot_placement.gd` (`best_cell`, `_best_cell_ahead`,
`lookahead_terms`, `exposure`), `tools/bot/strategies.json` (tunables: `build_first` 5,
`front_lookahead` 3), `tools/bot_runs.gd` (`_play`, `front_tally`), `sim/view/sim_driver.gd`
(`upcoming_routes`, `planned_routes`), `sim/defs/map_def.gd` (`side_of`, `route_side`),
`sim/core/systems/spawn_system.gd` (`leak`), `data/economy.json`, `data/enemies.json`,
`data/towers.json`, `tools/balance/maps/two_front_s1.*`.

## Evidence (numbers from the traces)

### Two-front, 300 gold (all 12 traced runs lose)

mundane seed 1000 (the other seeds and light are the same to the cell):

| day before | gold before -> after | what was bought | towers by side |
|---|---|---|---|
| wave 1 (L) | 300 -> 0 | rifleman x4 + harpooner (270), oil 3 (30) | 5 W (3-7 steps from L, land reach 18-24, sea reach 0-2) |
| wave 2 (S) | 60 -> 25 | oil to 12 (90, incl. 95 g relic sales), rifleman#1 L2 (40) | 5 W, 0 E |

Stop reason on day 2: next purchase is an upgrade (40 g) with 25 g left; the next *build* would go
to (31,8), sea side, but builds come after upgrades once 5 towers stand.

Wave 2: 22 sea enemies (12 cultists, 10 Deep Ones), **0 shots from all 5 towers**, 20 leaks
(10 Deep Ones at 33-49 s, 10 cultists at 41-58 s), HP 20 -> 0 at 57.8 s.

| strategy (3 seeds) | wave reached | fatal leaks |
|---|---|---|
| mundane | 2, 2, 2 | 10 Deep Ones + 10 cultists, every seed |
| light | 2, 2, 2 | same |
| occult | 2, 2, 2 | same (4 towers; one sea elder_sign on day 2, it does not shoot) |
| battery | 3, 3, 3 | wave 3: 7-8 Deep Ones. The coast battery (range 7) at (22,4) reaches 8 sea cells and fires 10 shots in wave 2; one sea rifleman built day 2 |

`front_lookahead` 1 instead of 3 (mundane, light, 3 seeds): same placement, wave 2 in all 6.

### Two-front, 1200 gold

Day 1: 1200 -> 55: 5 land towers (270), all five to L2 then L3a (635), lighthouse level 1 (120),
oil 12 (120). Day 2: one sea harpooner (L1). Wave 2 survived at HP 9 (9 Deep Ones leak; the
L3 rifleman at (22,6), 3 steps from `L`, makes 9 kills on the sea tail); wave 3 lost to 8-10
Deep Ones. All 6 runs (mundane, light) reach wave 3: S2's 3.0.

### All-sea control, 300 gold

Day 1: the same 5 towers, all on the sea side ((29,8)-(34,8), sea reach 18-28). Wave 2: 5 Deep
Ones leak (HP 20 -> 15), all 5 towers fire 19-38 shots. Reaches wave 4-6.

### Map: cells that reach both fronts

| tower (L1 range) | buildable cells reaching both sides' routes | best min(land, sea), summed over 2 routes per side |
|---|---|---|
| rifleman (3) | 19 | 6 (= 3 cells per route) at (25,8), (26,7) |
| harpooner (4) | 30 | 10 at (23,8) |
| coast battery (7) | 85 | 18 at (22,11), (21,11) |

A deep land cell gives a rifleman 18-20. Both sides' routes converge only in their last ~5
cells ((20,8)-(24,7) land, (28,8)-(26,6) sea), so a centre rifleman sees a Deep One for about
2-3 s. "Centre dominance" (LT-168 §4.4) is weak on this map for short-range towers; only the
coast battery profits.

## Prototype: per-front build_first (scratch copy, not committed)

To check that cause A is real and fixable, a scratch copy of `bot_strategies.gd`
(`lt197s4/bot_strategies_fix.gd`) changes only `act`, on two-front maps:

- `build_first` counts per side: the bot is "ready" (oil, lighthouse, upgrades allowed) only when
  every side among the next `front_lookahead` waves has at least `build_first` acting towers whose
  range reaches that side's routes;
- while a side is short (first in wave order), the next build is placed by that side's routes only
  (exposure to the first upcoming wave of that side, plus the cast term).

| arm (3 seeds each) | 300 gold | 600 gold | 1200 gold |
|---|---|---|---|
| mundane today | 2, 2, 2 | 2, 2, 2 | 3, 3, 3 |
| mundane prototype | 3, 3, 3 | 3, 3, 3 | **6, 6, 6** |
| light today | 2, 2, 2 | 2, 2, 2 | 3, 3, 3 |
| light prototype | 3, 3, 3 | 3, 3, 3 | **7, 6, 6** |
| battery today | 3, 3, 3 | 3, 3, 3 | - |
| battery prototype | 3, 2, 3 | **6, 6, 6** | **7, 8, 6** |
| occult prototype | 2, 2, 2 | - | 3, 2, 2 |

At 1200 the prototype builds 5 land + 3 sea towers on day 1, holds waves 1-5 (HP 20 -> 14) and
dies in wave 6 (sea, hp_mult 1.28: 7-10 Deep Ones leak), the all-sea control's 300-gold level
(6.1). Towers built grow with gold (5 -> 8 -> 9-14).

Prototype defects found (fix them in the real change, they explain why 300/600 move only one wave):

- **Cover threshold.** "Reaches the side" counted any exposure > 0, so the two land towers next to
  `L` with sea exposure 2 counted as sea towers: the bot stopped at 3 real sea towers and went back
  to oil/upgrades. The real rule should count a tower for a side only when it stands on that side
  (`MapDef.side_of`) or its exposure to that side is at least a fixed share of the best free cell's.
- **Acting towers only.** Elder signs and searchlights do not act, so occult kept building (12
  towers, still wave 2: its build order has few shooters) and on the all-sea control `light` built
  more (waves 9 and 10-won instead of 6 and 4). The real change must leave the all-sea control
  identical: apply the per-side rule only when the look-ahead window holds both sides, and count
  towers as `tower_count` does today.

## Fix proposal

**1. Bot fix (tools/, recommended first): per-front `build_first` in `act`.**
`tools/bot/bot_strategies.gd` `act` (the four `tower_count(sim) >= build_first` checks) plus a
side-restricted placement in `tools/bot/bot_placement.gd` (a `best_cell` variant scored on one
side's routes from `upcoming_routes`, cached like `_best_cell_ahead`). Rule: on a two-front map,
while some side among the next `front_lookahead` waves has fewer than `build_first` towers on its
side, the next purchase is a build on that side (the side of the nearest such wave first); oil,
lighthouse and upgrades come after. One-front maps and windows with a single side keep today's
code path.

- Expected effect (prototype, 3 seeds): wave reached 3 -> 6-8 at 1200 gold (mundane, light,
  battery), 2 -> 3 at 300 (+1 wave, limited by gold, see 2). With the cover-threshold defect fixed,
  300/600 should gain a little more (5 real sea towers instead of 3), not measured.
- Benefit: the lab then measures the map, not a bot that never defends the second front; the
  gold sweep becomes meaningful (wave reached follows gold, as on all-sea).
- Risks: it is a bot belief ("each front needs 5 towers before upgrades"), so the centre-kill
  share and the "towers idle on the other front" cost depend on `build_first`; a player who
  upgrades a few centre towers may do better. All-sea and one-front runs must stay byte-identical
  (the gate above); `night_posts` keeps the next-wave rule.

**2. Map/economy (data, owner decision after 1).** Even a perfect split cannot hold wave 2 at
300 gold: two 5-tower sets cost ~540 g and the player has ~360-450 g by then. Levers, in order of
how little they change elsewhere:
- side table: give the first two waves the same side (e.g. S S L L ... or L L S ...), so the second
  defence is bought from two waves of income; or make wave 2 lighter (it is the all-sea wave 2 plus
  the land wave before it);
- starting gold on two-front maps only (the prototype holds the all-sea level at 1200; 600 was
  enough for battery, not for mundane/light with the threshold defect);
- map generator: a longer shared tail near `L` (fewer rocks next to `L`), so centre cells reach
  both trunks and one set of towers serves both fronts (today 3 + 6 route cells per rifleman).

**3. Rifts (minor, later).** The bot never lights a site: add the LT-168 §4.3 scorer term
("covers a rift site") only after 1, since rift hybrids do not decide any traced game.

## Needs a decision

- Implement fix 1 as a task (bot only, tools/), then re-run S2's gold sweep on it before choosing
  a gold value or touching the side table.
- After that, which map/economy lever (side table, two-front gold, generator tail) the owner wants
  to sweep.
