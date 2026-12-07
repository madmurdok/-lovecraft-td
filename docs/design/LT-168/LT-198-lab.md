# LT-198/S7: lab confirmation of the shipped two-front data (design note §6.1)

Branch tip at start `ff4bf5f`. Shipped `data/`: map `two_front_s1`, sides L L S L S S L S L S, rifts on land waves, floods in waves 3 (5 Deep Ones) and 5 (12), wave 10 = 30 hybrids, fronts, `starting_gold` 600 (provisional). 20 seeds (1000-1019) x 10 strategies = 200 runs per variant, pooled. Wave reached = waves survived + 1 for a lost run, 10 for a won run (same as LT-197).

## Result in short

1. **M1 (600 gold) reaches wave 5.35 (median 5)**: below the ~5.5 line and below the ~6 target (all-sea control 6.14, LT-197). 200/200 lost.
2. **The gold control moved, but less than expected**: 300 gold gives 4.55, so 300 -> 600 is +0.80 waves, not the +1.5 seen in LT-197 without floods/late table. Gold measures something (not a null result), but each 300 gold buys about half of what LT-197 saw here.
3. **Bracket** (M1 short): 1200 gold 6.42 (median 6), 900 gold 5.86 (median 6). Wave 6.0 is at about 950 gold by interpolation (one more bisect step, e.g. 1050 or 750, was not run).
4. **Floods work on the two-front map**: the flood peak fired in wave 3 in 200/200 runs (5 Deep Ones each, 1000 in total at 600 gold) and in wave 5 in 173/200 (the rest died earlier; 12 each, 2076). Deaths in wave 2: 0/200. Deaths in wave 3: 0/200 (against 106/200 in `lt197_late_sea`). Deaths in wave 4: 27, wave 5: 102.
5. **Waves 9/10**: at 600 gold no run reaches wave 9. At 1200 gold 5 runs reach wave 9+ and 1 wins; the 9/10 split was not measured at 600 gold and is barely measured at 1200 (5 runs, 1 win).

## Table (200 runs each)

| variant | gold | losses | wave mean/median | HP left | towers built | lit rifts | rift spawned/base | wave distribution (wave: runs) |
|---|---|---|---|---|---|---|---|---|
| lt198_gold300 (control) | 300 | 200 | 4.55 / 4 | 0.00 | 9.1 | 4.5% | 2439/2470 | 4:106 5:83 6:6 7:5 |
| lt198_shipped (M1) | 600 | 200 | 5.35 / 5 | 0.00 | 10.1 | 4.5% | 2713/2750 | 4:27 5:102 6:46 7:24 8:1 |
| lt198_gold900 | 900 | 200 | 5.86 / 6 | 0.00 | 10.4 | 4.6% | 2959/3002 | 4:17 5:44 6:96 7:37 8:6 |
| lt198_gold1200 | 1200 | 199 | 6.42 / 6 | 0.04 | 11.5 | 6.5% | 3699/3798 | 5:39 6:69 7:66 8:21 9:4 10:1 |

Flood peaks (runs with a first / second FLOOD_PEAK): 300 gold 200/94; 600 gold 200/173; 900 gold 200/183; 1200 gold 200/200. Deep Ones from floods are counted as peaks x the wave's `deep_ones` (5, 12) from the FLOOD_PEAK events; a flood with no flooded cell still spawns them at the route start, so this checks that the flood fires, not where the Deep Ones stand.

## Proposal for the owner (the owner picks the shipped gold)

| starting gold | wave reached (mean) | note |
|---|---|---|
| 300 | 4.55 | control; 106/200 die in wave 4 |
| 600 (now) | 5.35 | below target; none reach wave 9 |
| 900 | 5.86 | close to 6; none reach wave 9 |
| about 950 | about 6.0 (interpolated, not run) | matches the all-sea 300 reference of 6.14 |
| 1200 | 6.42 | 5/200 reach wave 9+, 1 win; first point where wave 9/10 is seen |

Recommended to try: 900 (measured 5.86) or 1000 (interpolated about 6.1). Risk: gold barely moves wave reached past 900 here (+0.5 per 300), so a high start gold shifts the whole run's feel for a small gain; a start of 1200 starts to expose waves 9/10, so that split can only be tuned from there.

## Setup and machine state

- `python3 tools/balance/balance.py <variant> --seeds=20 --jobs=4` through a wrapper that raises `JOB_TIMEOUT_PER_SEED` to 300 (balance.py unchanged); one background script ran the variants in turn, the bracket chosen by M1 (< 5.5 -> 1200, then 900). No job failed.
- Variants added: `lt198_shipped`, `lt198_gold300`, `lt198_gold900`, `lt198_gold1200`, `lt198_gold450` (not run: M1 did not overshoot).
- The machine was heavily shared (another agent ran the gdUnit suite), so real time is long and load is far above the 8 cores' worth:

| variant | `/usr/bin/time -p` real / user / sys (s) | uptime load at start -> end |
|---|---|---|
| shipped | 3883 / 5140 / 117 | 44.4 -> 270.9 |
| gold300 | 2655 / 3281 / 80 | 270.9 -> 428.4 |
| gold1200 | 2979 / 6075 / 116 | 428.4 -> 8.2 |
| gold900 | 1852 / 4460 / 81 | 8.2 -> 12.0 |

user/real was 1.3 for the first runs, i.e. the runs mostly waited on the CPU; results do not depend on timing (seeded sim), the CPU waiting only stretched wall time. LT-197 reference: ~800 s real per variant.
- Logs and the extraction script: session scratchpad `LT-198/s7/` (not committed).

## Window check (`-- --mute`, sandbox, seed 1, shipped data)

The game loads `two_front_s1` from `data/` (10 towers, 5 enemies, 10 waves). Night 1 shows the top bar "Land front" with a left arrow and the camera on the lighthouse's land side, three numbered rift markers ("1") on the land route. Night 3 shows "Sea front" with a right arrow, the camera moved to the other side, and the flood's blue cells on the sea shore with the Deep One path. Screenshot: `/private/tmp/claude-502/-Users-Valentin-Taiurskii-Projects-ClaudeProjects-lovecraft-td/cb74aae5-8cb1-4c69-af2c-77484fa34060/scratchpad/LT-198/s7/window_night3_sea.png` (night 1 in the same folder under `shots/`). The look used a throwaway scene, deleted afterwards.

## Owner pick (2026-12-07)

"1000 (Recommended)": `data/economy.json` `starting_gold` 1000 (interpolated ~6.1 waves between the 900 and 1200 runs; not run directly).
