# LT-239 S1: balance lab on the spit map (LT-210 §8)

## Setup

- Commit `1d94bd2` (release-0.25.0 tip), lab `tools/balance/balance.py`, 10 bot strategies.
- Shipped data: `spit_01` map, 20 waves (LT-218), gold 1000. Level floods fall on waves 8 (level 1), 13 (level 1), 15 (level 2); §8's "w3/w5" map to 13/15, so A4/A5 set wave 15 to level 1 / 3.
- **Seeds: 10 per strategy, not 20** (100 runs per arm, 600 in all). The machine was loaded (load average up to 114, another Godot suite running); the lab's job timeout was raised to 600 + 300 s x seeds through a wrapper (constants only, nothing edited in the repo). No job timed out.
- **A0 waves**: `data/waves.json` (20 waves) with the three shipped `flood` blocks (`level`, `deep_ones`, `at_s`) rewritten as the old volume form (`deep_ones`, `at_s`, `volume: 20`, no `level`) on waves 8, 13, 15. Group lists, sides and `hp_mult` are identical to the shipped waves (checked wave by wave). Map: `two_front_s1.map.json`. It is a local file, `tools/balance/maps/lt239_a0.waves.json`, not committed.
- Variants (not committed, one line each): A1 none (shipped data); A2/A3 `economy.json starting_gold` 500 / 2000; A4/A5 `waves.json waves.14.flood.level` 1 / 3.
- **A6 not run.** The dam height is the code constant `FloodRules.DAM_LEVELS` (`sim/rules/flood_rules.gd`), not data, so a variant cannot set it to 0. The lab bot also builds no barricades by default (`barricade_max` 0), so a dam-off arm with the default bot would be identical to A1 by construction. A real A6 needs a one-line code switch and the bot's barricade policy on in both arms.
- Machine: `uptime` start `15:02 load averages: 114.16 38.78 18.84`, end `17:40 load averages: 14.11 86.39 84.66`. `/usr/bin/time -p`: real 9487 s, user 21100 s, sys 289 s (user/real 2.2 for 5 jobs: CPU-bound on average, but A5's rows show user/real 0.11 and 210 s per run, i.e. waiting on a load spike; timings are not comparable between arms).
- Raw outputs: `~/Projects/ClaudeProjects/.data/lovecraft-td/LT-239/run2/` (report.md, logs, time.txt).

## Results (10 strategies x 10 seeds per arm)

| arm | what | losses of 100 | wave reached mean / median | HP left | towers built (mean) | lit-rift share | centre-kill share |
|---|---|---|---|---|---|---|---|
| A0 | two_front_s1, volume floods, gold 1000 | 90 | 17.3 / 17 | 0.6 | 19.1 | 7% | 1% |
| A1 | spit, floods L1/L1/L2, gold 1000 | 100 | 16.7 / 17 | 0 | 15.2 | 2% | 4% |
| A2 | A1, gold 500 | 100 | 16.3 / 17 | 0 | 13.1 | 2% | 5% |
| A3 | A1, gold 2000 | 91 | 16.8 / 17 | 1.1 | 20.9 | 3% | 3% |
| A4 | A1, wave 15 level 1 | 100 | 16.6 / 17 | 0 | 15.1 | 2% | 4% |
| A5 | A1, wave 15 level 3 | 100 | 16.7 / 17 | 0 | 15.3 | 2% | 4% |
| A6 | no dam | not run | | | | | |

Notes on columns. HP left is the pooled mean over runs (lost runs count 0), so it is mostly 0 and only shows the rare wins (A0 light 9 wins, A0 demolition 1 win, A3 demolition 9 wins). Wave reached is the metric that does not saturate. Tower count is the mean TOWER_BUILT per run, averaged over the 10 strategies. **Centre-kill caveat**: `tools/bot_runs.gd _is_centre` counts a tower as central when it is within R of ANY of the 4 lighthouse cells, so the share is an upper bound for "kills near the lighthouse" and not directly comparable between a map with a 1-cell and a 4-cell footprint (A0 vs the spit arms). Flood Deep Ones spawned and their route cost from L at spawn: the lab reports neither (it counts only FLOOD_PEAK etc. and total SPAWNED per run); skipped. Per-strategy wave reached is in the run's report.md (distributions: nearly every run ends in waves 15-18, e.g. A1 loses 1 / 19 / 9 / 49 / 22 runs in waves 14..18 by the pooled row; A0 loses 1 / 14 / 8 / 38 / 16 / 12 / 1 in waves 14..20).

## What the table shows

- Every bot loses on the spit at gold 1000 (100 of 100), and the mean wave reached is 16.7. On the old map A0 is slightly easier: 17.3, and 10 of 100 runs win. Those wins come from two strategies only: `light` (9 of 10) and `demolition` (1 of 10). Without `light` A0 is 17.0 and A1 16.7.
- A1 is 0.6 waves below A0 (0.3-0.4 without `light`). With 10 seeds the noise is around +-0.3 on a mean of 100 runs, so this is a small real gap, not a clear one.
- Gold hardly moves the result: 500 -> 16.3, 1000 -> 16.7, 2000 -> 16.8. Doubling gold builds 37 percent more towers (15 -> 21) and lets `demolition` win 9 of 10, but the other nine strategies still die at waves 15-17. The wall is the big waves 15-17 (the old wave 5-7 mass, plus the level-2 flood on 15), not money.
- Flood level on wave 15 does not matter: level 1 / 2 / 3 give 16.6 / 16.7 / 16.7 (null result, as §8 says: not tuned). Wave 8 and 13 floods were not varied.
- The dam arm could not be measured (see Setup).

## Proposal (owner picks the shipped numbers)

- **Gold: keep 1000.** Target is A1 near A0. The gap is 0.6 waves, and the A3 arm (the only gold step that could close it) reaches 16.8, no closer. Bisecting gold between 1000 and 2000 cannot reach 17.3, so no bisect was run (the §8 bisect rule assumes gold moves the result; here it does not). If the owner wants A1 nearer A0, the lever is not gold.
- **Flood levels: keep 1 / 1 / 2** (waves 8 / 13 / 15). Levels 1 and 3 on wave 15 change nothing; the shipped values are as good as any.
- **Open point for the owner:** all bots lose by wave 18 on both maps, so "A1 near A0" is met in the sense that both are hard; the real balance question (the 15-17 wall, `light` and `demolition` being the only strategies to win) is separate from LT-239. Rerun at 20 seeds if a decision hangs on the 0.6 gap.

## Owner decision (2026-12-12)

- Numbers: "Оставить 1000 и 1/1/2 (Recommended)". Gold stays 1000; level floods stay 1/1/2 on waves 8/13/15.
- Dam-off arm (A6): "Задачей в бэклог (Recommended)". It needs a dam switch and the bot's barricade policy; tracked as a backlog task.

## LT-245 follow-up: dam-off arm (2026-12-14)

The lab can now switch dam height per variant (`barricades.json` `dam_levels`, default 1;
see tools/balance/README.md) and the variants `lt245_dam_on` / `lt245_dam_off` run spit_01
(20 waves) with barricade-building bots (`barricade_max` 3). A one-seed dry run (mundane,
occult) built 7 and 11 barricades, yet every RUN number matched between the arms. Reason: on
spit_01 the dam changes only the wave-15 flood (level 2), and only for a barricade on one of
9 height-1 cells; the bot picks barricade cells by route fire, not by flood. So dam height
barely matters on this map, and arm A6 needs a flood-aware barricade bot first (LT-247).
Owner decision: "Переключатель сейчас, замер потом (Recommended)".
