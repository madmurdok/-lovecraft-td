# LT-197/S5: two-front sweeps on the fixed bot (LT-205)

Commit `0d15ebb` (bot fix LT-205: towers on each side before upgrades) plus the new variants and maps of this task. 20 seeds (1000-1019) x 10 strategies = 200 runs per variant, 15 variants, all pooled over the 10 strategies. Metric next to losses: **wave reached** (a run that is lost in wave N reports N; a won run reports 10). Every two-front run is lost, so losses (200/200) carry no signal there; wave reached does.

## Result in short

1. **Gold now calibrates the map.** Two-front at 1200 gold reaches wave 6.7 (median 7), the all-sea control at today's 300 gold reaches 6.1 (median 6). 600 gold gives 4.7. By interpolation about 1050 gold matches all-sea 300; the tested point 1200 is slightly easier. Still 200/200 lost at every gold.
2. **No §4.4 map/rift sweep moves wave reached by more than 0.3** (near x2/÷2, rift count, `sink_pct`, rift-per). Standard error of a 200-run mean is about 0.1, so `near` 6 (-0.27) and rift-per 2 (-0.21) are marginal, the rest is noise. The first sea wave, not the rifts, decides the run (bot diagnosis, cause C).
3. **A later first sea wave helps a little**: L L S L S S L S S S gives 4.0 (vs 3.25); 106 of 200 runs die in wave 3, the new first sea wave, instead of 76 in wave 2.
4. **The side table against all-sea**: all-sea 6.1, two-front 3.25 at equal gold: the two-front gap is about 2.9 waves at 300 gold, 2.7 at 600, 1.7 at 1200 (all-sea 1200 saturates at the wave 10 cap: 80 runs end there).

## Main table (pooled, 200 runs each)

| variant | runs | losses | wave mean/median | HP left | towers built | centre-kill | lit rifts | rift spawned/base | rift sites/run |
|---|---|---|---|---|---|---|---|---|---|
| lt196_two_front | 200 | 200 | 3.25 / 3 | 0.00 | 7.4 | 0% | 4% | 1458/1463 | 4.53 |
| lt196_two_front_allsea | 200 | 197 | 6.14 / 6 | 0.14 | 6.5 | 0% | 0% | 0/0 | 0.00 |
| lt197_allsea_gold1200 | 200 | 145 | 8.39 / 8 | 3.82 | 15.1 | 0% | 0% | 0/0 | 0.00 |
| lt197_allsea_gold600 | 200 | 185 | 7.46 / 7 | 0.70 | 9.5 | 0% | 0% | 0/0 | 0.00 |
| lt197_count1 | 200 | 200 | 3.27 / 3 | 0.00 | 7.4 | 0% | 5% | 1465/1488 | 1.53 |
| lt197_count6 | 200 | 200 | 3.25 / 3 | 0.00 | 7.4 | 0% | 4% | 1459/1463 | 9.06 |
| lt197_late_sea | 200 | 200 | 3.98 / 3 | 0.00 | 9.0 | 0% | 5% | 2271/2300 | 7.77 |
| lt197_near24 | 200 | 200 | 3.10 / 3 | 0.00 | 7.3 | 0% | 0% | 1357/1357 | 4.37 |
| lt197_near6 | 200 | 200 | 2.98 / 2 | 0.00 | 6.7 | 0% | 9% | 1316/1328 | 4.21 |
| lt197_rift_per2 | 200 | 200 | 3.04 / 3 | 0.00 | 7.3 | 0% | 4% | 2234/2271 | 4.05 |
| lt197_rift_per8 | 200 | 200 | 3.29 / 3 | 0.00 | 7.4 | 0% | 3% | 860/862 | 4.59 |
| lt197_sink100 | 200 | 200 | 3.25 / 3 | 0.00 | 7.4 | 0% | 4% | 1450/1455 | 4.53 |
| lt197_sink30 | 200 | 200 | 3.25 / 3 | 0.00 | 7.4 | 0% | 4% | 1458/1463 | 4.53 |
| lt197_two_front_gold1200 | 200 | 200 | 6.68 / 7 | 0.00 | 12.4 | 1% | 7% | 4955/5095 | 10.48 |
| lt197_two_front_gold600 | 200 | 200 | 4.74 / 5 | 0.00 | 9.8 | 0% | 6% | 2840/2898 | 7.44 |

`centre-kill` = share of tower kills by a tower within R of the lighthouse; `lit rifts` = share of rift sites lit at the freeze; `rift spawned/base` = rift creatures spawned vs the config total; `rift sites/run` = sites drawn, summed over the run's land waves.

## 1. Sweeps on the two-front map (gold 300)

| sweep | arm | wave mean/median | vs baseline 3.25 | lit rifts | rift sites/run |
|---|---|---|---|---|---|
| baseline | near 12, count 3, sink 60, per 4 | 3.25 / 3 | - | 4% | 4.53 |
| rift `near` | 24 (x2) | 3.10 / 3 | -0.15 | 0% | 4.37 |
| | 6 (÷2) | 2.98 / 2 | -0.27 | 9% | 4.21 |
| rift `count` | 6 (x2) | 3.25 / 3 | 0.00 | 4% | 9.06 |
| | 1 (÷3) | 3.27 / 3 | +0.02 | 5% | 1.53 |
| `sink_pct` | 100 | 3.25 / 3 | 0.00 | 4% | 4.53 |
| | 30 | 3.25 / 3 | 0.00 | 4% | 4.53 |
| rift strength (`--rift-per`, hybrids per site = n/d) | 2 (x2 creatures) | 3.04 / 3 | -0.21 | 4% | 4.05 |
| | 8 (÷2 creatures) | 3.29 / 3 | +0.04 | 3% | 4.59 |

Losses are 200/200 in every arm. Per-strategy cells (losses/20, mean wave) are in the appendix.

Controls (did the patch apply, does anything differ between arms):
- `near`: the patched `waves.json` holds `near` 24 / 6 on every land wave (checked with `--check` output). Observable difference: lit-rift share 0% / 4% / 9% for 24 / 12 / 6 and rift spawned/base 1357/1357 vs 1458/1463 vs 1316/1328. Effect on wave reached is small.
- `count`: sites per run 1.53 / 4.53 / 9.06 for 1 / 3 / 6, so the patch applied. Rift creatures spawned stay about 1460 in all three (`rift_base` 1488 / 1463 / 1463): the count only splits the wave's fixed rift total over more sites (largest-remainder split, LT-168 §3.1). So this sweep changes the number of sites, not the strength, and measured nothing about the rift's weight.
- `sink_pct`: the maps differ (the sink100 and sink30 map files differ from the base map), but the three arms give the same wave distribution to within 1-2 runs. Sinking only reshapes the outer eastern band, where the bot builds nothing: **measured nothing** on bot difficulty (it may still matter to the look of the map, which this lab does not judge).
- `--rift-per`: rift spawned/base 2234/2271 (per 2), 1458/1463 (per 4), 860/862 (per 8): the strength really scales x2, x1, x0.5; wave reached barely moves, so the rift creatures are not what kills the runs.

Wave reached distribution (wave: runs of 200), baseline `lt196_two_front` {2: 76, 3: 74, 4: 17, 5: 8, 6: 6, 7: 19}; all arms of this table look alike (full list in the appendix).

## 2. Side table L S S L L S L S S S against the all-sea control (gold 300)

| variant | losses | wave mean/median | HP left | towers built | wave distribution |
|---|---|---|---|---|---|
| `lt196_two_front` (L S S L L S L S S S) | 200 | 3.25 / 3 | 0.00 | 7.4 | 2: 76, 3: 74, 4: 17, 5: 8, 6: 6, 7: 19 |
| `lt196_two_front_allsea` (same map, all waves from the sea, no rifts) | 197 | 6.14 / 6 | 0.14 | 6.5 | 3: 13, 4: 21, 5: 27, 6: 59, 7: 39, 8: 33, 10: 8 |

Difference 2.9 waves. Control: the arms differ in wave distribution (two-front peaks at 2-3, all-sea at 6) and in rift sites (4.5 vs 0). The 7 in the two-front tail is `madness` (6.8 mean) and `demolition` (3.9), which survive further than the other strategies.

## 3. Later first sea wave (new variant `lt197_late_sea`, gold 300)

Side table L L S L S S L S S S (wave 2 moves to land, wave 5 to sea; the first sea wave is wave 3). Caveat: wave 2 still lists its 2 Deep One groups, now on the land side (the lab does not enforce fronts yet, `enemies.json` `fronts` ships with T14), and its rift spawns follow the wave's creature count, so the late table has more rift creatures (2271 vs 1458 on 4 land waves).

| variant | wave mean/median | HP | towers built | wave distribution |
|---|---|---|---|---|
| L S S L L S L S S S | 3.25 / 3 | 0.00 | 7.4 | 2: 76, 3: 74, 4: 17, 5: 8, 6: 6, 7: 19 |
| L L S L S S L S S S | 3.98 / 3 | 0.00 | 9.0 | 3: 106, 4: 42, 5: 27, 6: 1, 7: 24 |

Pushing the first sea wave one wave later gains 0.7 waves and 1.6 towers (the bot gets two days of income before the sea), and no run dies before wave 3. But the run still ends at the first sea wave: 106 of 200 die in wave 3. A later first sea wave alone does not make the map playable; it is worth about as much as 140 starting gold (300 -> 600 gold gives 3.25 -> 4.74, +1.5 waves per 300 gold).

## 4. Starting gold, two-front against all-sea

| starting gold | two-front wave mean/median | towers built | all-sea wave mean/median | all-sea losses | gap (all-sea - two-front) |
|---|---|---|---|---|---|
| 300 | 3.25 / 3 | 7.4 | 6.14 / 6 | 197 | 2.9 |
| 600 | 4.74 / 5 | 9.8 | 7.46 / 7 | 185 | 2.7 |
| 1200 | 6.68 / 7 | 12.4 | 8.39 / 8 | 145 | 1.7 (all-sea capped at 10) |

Two-front losses are 200/200 at every gold. Control: unlike the old bot (LT-197/S2: 2.6 -> 2.3 -> 3.0 from 300 to 1200), wave reached now rises with gold on two-front (3.25 -> 4.74 -> 6.68) and so does the tower count (7.4 -> 9.8 -> 12.4): the bot fix removed the "gold does not help" effect.

Closest match to all-sea at today's 300 gold (6.14): two-front at 1200 (6.68, +0.5); by a straight line between 600 and 1200 (0.0032 waves per gold) the match is about 1050 gold (4.74 + 0.0032 x 450 = 6.2).

## Proposal for the owner (the owner picks the shipped numbers)

- **Starting gold: about 1050-1200** for the two-front map (1200 measured; 1050 is interpolated, not run). The cost is a gold economy 3-4 times today's at the start; if that is too much, split the difference with the first sea wave moved later (below).
- **First sea wave later**: take L L S L S S L S S S or a similar table if the owner wants a gentler start: +0.7 waves at no cost to the economy. Not tested together with the gold change, so the two gains are not known to add up.
- **Rift knobs: keep the defaults** (`near` 12, `count` 3, strength `--rift-per 4`): no arm moved wave reached by more than 0.3. If the owner wants a harder or easier land front, `near` is the only knob with a visible effect (6: harder, -0.27, lit sites 9%).
- **`sink_pct`**: keep 60; no effect on difficulty.
- Open: all runs are lost at every setting, so the owner's target "bots lose at least 10 of 20" is already met everywhere; what the lab can now tune is how far they get. Choose a target wave (the all-sea control reaches 6) before T14 data work.

## Setup and machine state

- `python3 tools/balance/balance.py` through a wrapper that raises `JOB_TIMEOUT_PER_SEED` to 300 (balance.py itself unchanged), `--seeds=20 --jobs=4`. No job timed out; every group passed on the first try.
- Group A (7 variants: base two-front, all-sea, late sea, two-front gold 600/1200, all-sea gold 600/1200): `/usr/bin/time -p` real 5787 s, user 19441 s, sys 187 s (user/real 3.4 with 4 jobs, CPU-bound); uptime at start `load averages 18.23 75.87 94.71`, at end `4.17 5.78 10.25`.
- Group B (6 variants: near, count, rift-per): real 1528 s, user 5687 s, sys 61 s; end load `6.70 11.10 10.57`.
- Group C (2 variants: sink): real 515 s, user 1804 s, sys 19 s; end load `3.97 6.77 8.60`.
- Variants: `lt197_near24`, `lt197_near6`, `lt197_count6`, `lt197_count1` (patches on `lt196_two_front`'s files), `lt197_sink100`, `lt197_sink30`, `lt197_rift_per2`, `lt197_rift_per8`, `lt197_late_sea` with the maps and waves exported in `tools/balance/maps/` by `export_map.gd --preset two_front --seed 1` (`--params '{"sink_pct": N}'`, `--rift-per N`, `--sides land,land,sea,land,sea,sea,land,sea,sea,sea`). Gold variants are LT-197/S2's. All numbers recomputed from the RUN lines of the logs (not committed, in the session scratchpad `lt197s5/`).

## Appendix: per strategy (losses/20, mean wave reached)

| variant | battery | circle | demolition | gate | light | madness | mixed | mundane | occult | resonator |
|---|---|---|---|---|---|---|---|---|---|---|
| lt196_two_front | 20/20, 3.0 | 20/20, 3.0 | 20/20, 3.9 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.8 | 20/20, 2.4 | 20/20, 3.4 | 20/20, 2.4 | 20/20, 2.2 |
| lt196_two_front_allsea | 20/20, 7.5 | 20/20, 5.7 | 18/20, 7.1 | 20/20, 3.8 | 19/20, 5.6 | 20/20, 6.8 | 20/20, 6.0 | 20/20, 4.8 | 20/20, 8.0 | 20/20, 6.2 |
| lt197_allsea_gold1200 | 7/20, 9.9 | 20/20, 7.8 | 0/20, 10.0 | 20/20, 6.6 | 0/20, 10.0 | 20/20, 5.5 | 20/20, 8.2 | 18/20, 10.0 | 20/20, 8.0 | 20/20, 7.8 |
| lt197_allsea_gold600 | 20/20, 8.0 | 20/20, 6.7 | 11/20, 9.1 | 20/20, 5.7 | 15/20, 8.6 | 20/20, 6.2 | 20/20, 7.0 | 19/20, 8.8 | 20/20, 8.0 | 20/20, 6.7 |
| lt197_count1 | 20/20, 3.2 | 20/20, 2.6 | 20/20, 4.0 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.8 | 20/20, 2.4 | 20/20, 3.5 | 20/20, 2.3 | 20/20, 2.5 |
| lt197_count6 | 20/20, 3.0 | 20/20, 3.0 | 20/20, 3.9 | 20/20, 2.1 | 20/20, 3.3 | 20/20, 6.9 | 20/20, 2.4 | 20/20, 3.4 | 20/20, 2.3 | 20/20, 2.2 |
| lt197_late_sea | 20/20, 3.9 | 20/20, 3.0 | 20/20, 4.7 | 20/20, 3.0 | 20/20, 4.0 | 20/20, 7.0 | 20/20, 3.9 | 20/20, 3.1 | 20/20, 4.2 | 20/20, 3.1 |
| lt197_near24 | 20/20, 3.1 | 20/20, 2.1 | 20/20, 3.7 | 20/20, 2.0 | 20/20, 3.2 | 20/20, 6.8 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 2.5 | 20/20, 2.2 |
| lt197_near6 | 20/20, 2.4 | 20/20, 3.0 | 20/20, 2.2 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.9 | 20/20, 2.4 | 20/20, 3.0 | 20/20, 2.3 | 20/20, 2.1 |
| lt197_rift_per2 | 20/20, 2.9 | 20/20, 2.6 | 20/20, 3.4 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.3 | 20/20, 2.2 | 20/20, 3.1 | 20/20, 2.3 | 20/20, 2.1 |
| lt197_rift_per8 | 20/20, 3.0 | 20/20, 3.0 | 20/20, 3.9 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.8 | 20/20, 2.4 | 20/20, 3.5 | 20/20, 2.5 | 20/20, 2.4 |
| lt197_sink100 | 20/20, 3.0 | 20/20, 3.0 | 20/20, 4.0 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.8 | 20/20, 2.4 | 20/20, 3.4 | 20/20, 2.3 | 20/20, 2.2 |
| lt197_sink30 | 20/20, 3.0 | 20/20, 3.0 | 20/20, 3.9 | 20/20, 2.1 | 20/20, 3.2 | 20/20, 6.8 | 20/20, 2.4 | 20/20, 3.4 | 20/20, 2.4 | 20/20, 2.2 |
| lt197_two_front_gold1200 | 20/20, 6.7 | 20/20, 6.0 | 20/20, 8.8 | 20/20, 4.3 | 20/20, 7.2 | 20/20, 5.8 | 20/20, 7.0 | 20/20, 7.6 | 20/20, 7.0 | 20/20, 6.3 |
| lt197_two_front_gold600 | 20/20, 6.1 | 20/20, 3.7 | 20/20, 5.8 | 20/20, 3.0 | 20/20, 5.0 | 20/20, 6.3 | 20/20, 5.2 | 20/20, 4.9 | 20/20, 2.5 | 20/20, 4.9 |

## Appendix: wave reached distribution (pooled, wave: runs)

```
DISTRIBUTION (pooled): wave:count
lt196_two_front {2: 76, 3: 74, 4: 17, 5: 8, 6: 6, 7: 19}
lt196_two_front_allsea {3: 13, 4: 21, 5: 27, 6: 59, 7: 39, 8: 33, 10: 8}
lt197_allsea_gold1200 {5: 11, 6: 16, 7: 20, 8: 70, 9: 3, 10: 80}
lt197_allsea_gold600 {4: 2, 5: 3, 6: 56, 7: 47, 8: 54, 9: 8, 10: 30}
lt197_count1 {2: 80, 3: 65, 4: 21, 5: 8, 6: 8, 7: 18}
lt197_count6 {2: 76, 3: 74, 4: 17, 5: 8, 6: 6, 7: 19}
lt197_late_sea {3: 106, 4: 42, 5: 27, 6: 1, 7: 24}
lt197_near24 {2: 95, 3: 56, 4: 24, 5: 2, 6: 6, 7: 17}
lt197_near6 {2: 109, 3: 59, 4: 2, 5: 7, 6: 4, 7: 19}
lt197_rift_per2 {2: 84, 3: 79, 4: 11, 5: 5, 6: 14, 7: 7}
lt197_rift_per8 {2: 75, 3: 72, 4: 19, 5: 7, 6: 8, 7: 19}
lt197_sink100 {2: 76, 3: 73, 4: 18, 5: 9, 6: 6, 7: 18}
lt197_sink30 {2: 76, 3: 74, 4: 17, 5: 8, 6: 6, 7: 19}
lt197_two_front_gold1200 {3: 8, 4: 1, 5: 11, 6: 64, 7: 78, 8: 27, 9: 2, 10: 9}
lt197_two_front_gold600 {2: 18, 3: 30, 4: 26, 5: 59, 6: 49, 7: 15, 8: 3}
```
