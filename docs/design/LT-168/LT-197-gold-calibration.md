# LT-197/S2: starting-gold calibration on the two-front map

Question: at which starting gold does `lt196_two_front` reach a wave count close to `lt196_two_front_allsea` at today's 300 gold (wave reached 6.1 mean / 6.0 median)?

## Result in one line

**No gold value calibrates the two-front map.** Doubling gold three times (300 -> 600 -> 1200 -> 2400) moves the pooled wave reached only 2.6 -> 2.3 -> 3.0 -> 3.0 (target ~6.1). All 200 runs are lost at every gold level. Gold is not the limiting factor on this map; the sweeps should not be built on a gold change.

## Setup

- Commit `5063241` plus the new variants (dirty), 20 seeds x 10 strategies = 200 runs per variant, `--jobs=4`, per-job timeout raised to 120 + 300 x seeds s by overriding `balance.JOB_TIMEOUT_PER_SEED` in a wrapper (the constant is not a CLI option; `balance.py` itself is unchanged).
- Variants: `lt197_two_front_gold{600,1200,2400}`, `lt197_allsea_gold{600,1200}` (= the lt196 variant's `files` + `"patch": {"economy.json": {"starting_gold": N}}`). `data/economy.json` has `starting_gold` 300 today. 2400 was run on two-front only (the allsea control is already at 8.4 with 1200).
- Machine state, run 1 (6 variants): start `load averages 5.08 4.11 3.61`, end `6.80 30.12 68.25`; `/usr/bin/time -p` real 5338 s, user 15853 s, sys 229 s (user/real 2.97 with 4 jobs, so CPU-bound; the end load spike is another process on the machine). Run 2 (gold 2400): start load `6.54 28.92 67.15`, end `8.61 30.91 57.10`; real 502 s, user 1513 s, sys 15 s. The machine was loaded by other work during both runs; timings are not comparable with other reports, results are not time-dependent.

## Table (pooled over 10 strategies, 20 seeds each)

| variant | gold | wave reached mean/median | losses of 200 | lighthouse HP left | centre-kill share | lit-rift share | towers built (mean of strategy means) |
|---|---|---|---|---|---|---|---|
| lt196_two_front | 300 | 2.6 / 2.0 | 200 | 0.0 | 14% | 0% | 4.9 |
| lt197_two_front_gold600 | 600 | 2.3 / 2.0 | 200 | 0.0 | 7% | 0% | 4.9 |
| lt197_two_front_gold1200 | 1200 | 3.0 / 3.0 | 200 | 0.0 | 29% | 2% | ~5.3 |
| lt197_two_front_gold2400 | 2400 | 3.0 / 3.0 | 200 | 0.0 | 22% | 3% | 9.1 |
| lt196_two_front_allsea | 300 | 6.1 / 6.0 | 197 (3 wins) | 0.1 (demolition 0.8, light 0.7) | 0% | - | 6.5 |
| lt197_allsea_gold600 | 600 | 7.5 / 7.0 | 185 (15 wins) | 0.7 (demolition 3.5, light 3.5) | 0% | - | 9.5 |
| lt197_allsea_gold1200 | 1200 | 8.4 / 8.0 | 145 (55 wins)* | 3.8 (demolition 12.2, battery 6.9, light 18.4) | 0% | - | 15.1 |

Allsea losses are 200 minus the wins summed from the per-strategy cells; allsea HP is the mean of the per-strategy means. *At 1200 allsea two strategies (demolition, light) win 20/20 and battery 13/20; waves reached saturates at the 10-wave cap there.

Wave reached per strategy (mean):

| strategy | 2F 300 | 2F 600 | 2F 1200 | 2F 2400 | AS 300 | AS 600 | AS 1200 |
|---|---|---|---|---|---|---|---|
| mundane | 2.0 | 2.1 | 3.0 | 3.4 | 4.8 | 8.8 | 10.0 |
| occult | 2.2 | 2.0 | 3.0 | 3.0 | 8.0 | 8.0 | 8.0 |
| mixed | 2.1 | 2.1 | 3.3 | 3.4 | 6.0 | 7.0 | 8.2 |
| madness | 5.8 | 3.0 | 2.0 | 2.0 | 6.8 | 6.2 | 5.5 |
| demolition | 2.0 | 2.1 | 3.0 | 3.0 | 7.1 | 9.1 | 10.0 |
| battery | 3.0 | 3.0 | 3.3 | 3.1 | 7.5 | 8.0 | 9.9 |
| resonator | 2.1 | 2.1 | 3.0 | 3.0 | 6.2 | 6.7 | 7.8 |
| gate | 2.0 | 2.1 | 3.0 | 3.0 | 3.8 | 5.7 | 6.6 |
| circle | 3.0 | 2.1 | 3.0 | 2.9 | 5.7 | 6.7 | 7.8 |
| light | 2.0 | 2.1 | 3.0 | 3.4 | 5.6 | 8.6 | 10.0 |

(2F = two-front, AS = all-sea.) Full tables, including per-strategy HP, centre-kill and lit-rift shares: `report1.md` / `report2.md` from the run (kept in the session scratchpad, not committed; the numbers above are copied from them).

## Control (does wave reached tell gold 300 and 600 apart on two-front?)

Means differ (2.6 vs 2.3) but in the wrong direction and by less than the noise (medians both 2.0; per-strategy cells are 1.0-3.0 with most runs dying in wave 2 or 3 at both gold levels). So **doubling gold from 300 to 600 measured nothing on the two-front map**. The metric does react to gold elsewhere: on all-sea it moves 6.1 -> 7.5 -> 8.4, so the instrument works; the two-front map is simply insensitive to gold up to 2400.

## Why gold does not help (observation, not tested here)

- Tower count stays ~5 at 300 and 600 gold on two-front (`TOWER_BUILT` 5.0 for nearly every strategy), while on all-sea it grows with gold (6.5 -> 9 -> 15). The bot is not gold-limited there; it is limited by what it builds and where.
- Runs end in wave 2 (first land wave with a rift) or wave 3; at 1200+ the shift from wave 2 to 3 is the only visible gain. Lit-rift share is 0-3% at every gold level: the bot almost never lights the rift site, so the land front is not defended.
- `madness` is the only strategy at 5.8 on 300 gold and falls to 3.0 / 2.0 with more gold (it plays a different build once it has gold; noise or a genuine interaction, not investigated).

## Proposed calibrated gold

None. By the closest-wave rule the nearest value to 6.1 is a tie at 1200 and 2400 (3.0, still 3 waves short), and at 2400 gold is 8x today's economy: not a reasonable calibration. Recommendation: keep 300 and spend the later sweeps on the levers that change where the bot builds and what the land wave looks like (rift `near`/`count`, `sink_pct`, rift strength, the bot's look-ahead for the second front, LT-204), not on gold. Needs the owner's decision: continue the sweeps at gold 300, or choose a gold anyway (e.g. 1200 as the point where the wave 2 -> 3 shift appears).

## Per-run details

Logs of the runs: `<scratchpad>/work1/logs`, `<scratchpad>/work2/logs` (session scratchpad, not committed).
