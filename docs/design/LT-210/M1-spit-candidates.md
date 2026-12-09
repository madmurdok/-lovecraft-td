# LT-210 M1: spit candidates, seeds 1-20

Spec: `docs/design/LT-210-spit-map.md` §6, §4.1-4.2, §2.7. Branch tip f4641a6 (spit generator LT-229,
check_map and map viewer LT-230, level floods LT-233). Default `spit` preset, no overrides.

Commands (per seed N): `export_map.gd --preset spit --seed N`, then `check_map.gd --map <dir>`
(meta `{"preset":"spit"}`); rejects from `MapGenerator.generate` (`res.rejects`) with the
`mapgen_report.gd` `map_line` for the chokepoint fields (`mapgen_report.sh` itself has no `spit`
preset). Sheets: `map_viewer.tscn -- --mute --map <dir> --png <out>`.
Machine: load average 3.7 / 8.1 / 6.7 at start (shared). Whole run (20 exports, 20 checks, reject
pass): `real 55.07 user 39.62 sys 5.80`; the reject pass alone `real 11.42 user 10.93`.

Reading the tables: TOP = 4, so sea levels 1..3. "West" in the generator is the land side, "east"
the sea side. Flood counts are cells with no barricades, as check_map computes them; `@n` is the
route cost in cells of the nearest flooded cell from L (C10 needs >= 8).

## 1. Reject rates during generation

All 20 seeds produced a map (attempt cap is 50; the worst seed needed 8). 53 attempts in total, 33
rejected: **62% of attempts rejected**, 7 of 20 seeds passed on the first attempt.

| code | what | attempts rejected by it |
|---|---|---|
| S5 | a corridor has no loop candidate (layout) | 13 |
| C9 | rift sites (land-side landing spots) | 10 |
| C1 | chokepoint spacing | 5 |
| C10 | flood room | 4 |
| C4 | route length bounds | 4 |
| C5 | detour after cutting a chokepoint | 3 |
| C8 | side balance ratio | 3 |
| S6 | too few pocket candidates | 2 |
| S1 | no funnel node at floor distance | 1 |
| S2 | entries not all placed | 1 |
| C2, C3, C6, C7, C11, C12, S3, S4, S7 | | 0 |

An attempt counts under each code it failed (46 hits over 33 rejected attempts). Notable: the
layout rule S5 is the main cost (it rejects 13 of 53 attempts, 25%), then C9. C4 (route lmin 20,
the spec's worry that the shorter sea route rejects more) rejected only 4 attempts, none of the
accepted maps has a route under 21. C11 and C12 never reject (the generator builds slope and
footprint by construction).

Attempts and reject codes per seed (rejected attempts, in order, `|` joins codes of one attempt):

| seed | attempts | rejected attempts |
|---|---|---|
| 1, 2, 6, 15, 17, 18, 19 | 1 | none |
| 3 | 8 | S5, C4+C9, S1, C1, C9, C9+C10, C1+C5+C9 |
| 4 | 2 | S5 |
| 5 | 2 | S5 |
| 7 | 2 | C1 |
| 8 | 2 | C4+C8+C9 |
| 9 | 2 | C9 |
| 10 | 2 | C1+C4+C8 |
| 11 | 3 | S5, S2 |
| 12 | 3 | S5, S5 |
| 13 | 2 | S5 |
| 14 | 4 | S5, C9, C9 |
| 16 | 6 | S5, C1+C9, S5, S6, S5 |
| 20 | 8 | S6, S5, C5, S5, C4+C8+C10, C5+C10, C9+C10 |

## 2. Flood table and route lengths (steps)

| seed | land routes | sea routes | level 1 | level 2 | level 3 |
|---|---|---|---|---|---|
| 1 | 34 | 31 | 12 @23 | 24 @19 | 40 @12 |
| 2 | 35 | 30 / 26 | 7 @25 | 31 @19 | 50 @10 |
| 3 | 35 / 33 | 29 / 34 / 24 | 14 @24 | 31 @18 | 53 @11 |
| 4 | 34 / 33 | 31 / 33 | 17 @27 | 31 @19 | 52 @14 |
| 5 | 36 | 35 / 29 | 18 @29 | 32 @23 | 42 @17 |
| 6 | 36 / 35 | 37 | 8 @30 | 17 @21 | 36 @14 |
| 7 | 34 | 36 | 6 @33 | 15 @26 | 28 @18 |
| 8 | 40 / 38 | 40 | 13 @34 | 26 @25 | 43 @19 |
| 9 | 38 / 38 | 27 | 13 @25 | 30 @19 | 51 @14 |
| 10 | 39 / 37 / 37 | 30 / 29 | 15 @26 | 30 @19 | 50 @13 |
| 11 | 37 / 36 | 29 | 16 @24 | 33 @18 | 43 @13 |
| 12 | 36 / 35 | 22 / 21 | 8 @21 | 26 @15 | 46 @9 |
| 13 | 36 / 36 | 28 | 12 @23 | 29 @18 | 54 @14 |
| 14 | 37 | 21 / 32 / 26 | 9 @26 | 28 @21 | 51 @12 |
| 15 | 37 / 35 | 22 / 26 | 8 @27 | 27 @20 | 39 @13 |
| 16 | 38 | 28 | 6 @21 | 12 @17 | 33 @10 |
| 17 | 40 / 39 / 39 | 30 / 30 | 16 @23 | 35 @17 | 59 @10 |
| 18 | 37 / 36 / 35 | 31 / 28 | 7 @24 | 28 @20 | 46 @13 |
| 19 | 36 / 36 | 22 | 7 @23 | 22 @15 | 38 @10 |
| 20 | 44 / 43 | 32 | 7 @28 | 22 @21 | 38 @15 |

All 20 pass check_map (C1-C12). Across seeds: level 1 floods 6-18 cells, level 2 12-35, level 3
28-59. The spec's rough overlay guessed ~31 / ~61 / ~73 (§4.2); the generated maps flood about half
of that, so the shipped wave levels (wave 3 level 1, wave 5 level 2) would flood 6-18 and 12-35
cells against today's 20: level 1 alone is below today's wave on every seed. Land routes are
33-44 steps, sea routes 21-40: the sea side is shorter on most seeds (median 29 vs 36), as the spec
expected.

## 3. Criteria for the best 3

Chosen before looking at the sheets, from §6:

1. **Chokepoints**: at least 4 chokepoint segments on every route, no long blind stretch (the
   `blind` field of the metric: the longest run without a tower covering the route), some cut
   (bridge) segments.
2. **Route balance**: shortest sea route close to the shortest land route (ratio near 1), and
   neither side a single thin route if another seed offers two.
3. **Flood growth**: each level adds a similar number of cells (a smooth 1 : 2 : 3-4 ramp), level 1
   large enough to matter (>= 12), level 3 under ~55, and the nearest flooded cell far from L.
4. **Build space**: island count and size (islands = tower footprints): ~50 islands, median 7 on
   all seeds; prefer no huge outlier (max <= 12) and centre overlap 0 (true for all).

Attempts needed was not a criterion: a seed is fixed once picked.

## 4. The 3 best seeds

| seed | land | sea | chokes per route | blind | flood 1 / 2 / 3 | islands (n, min/med/max) |
|---|---|---|---|---|---|---|
| 10 | 39 / 37 / 37 | 30 / 29 | 6, 6, 7 / 5, 4 | 0,0,0 / 2, 1 | 15 / 30 / 50 | 51, 4/7/12 |
| 4 | 34 / 33 | 31 / 33 | 5, 6 / 5, 4 | 0, 0 / 0, 5 | 17 / 31 / 52 | 51, 4/7/12 |
| 5 | 36 | 35 / 29 | 7 / 5, 4 | 0 / 2, 0 | 18 / 32 / 42 | 49, 4/7/19 |

- **Seed 10**: the best chokepoint profile (4-7 per route, blind 2 or less everywhere), three land
  and two sea routes, smooth flood ramp 15 / 30 / 50 with the nearest flooded cell 26 / 19 / 13
  from L. Weakness: sea routes ~8 steps shorter than land (29-30 vs 37-39), and the sea bay is
  small (the flood shows as two lobes).
- **Seed 4**: the best route balance (land 33-34, sea 31-33, within 3 steps), two routes per
  side, flood 17 / 31 / 52 (steady). Weakness: one sea route has a blind stretch of 5, and level 3
  (52) is on the high side.
- **Seed 5**: the cleanest flood (18 / 32 / 42, nearest flooded cell 29 / 23 / 17 from L, the most
  room of all 20 for the defender), land 36 vs sea 35 / 29, and 2 sea routes. Weakness: a single
  land route (one land chokepoint line to defend), and one island of 19 cells (the others <= 12).

Runners-up: seed 1 (one route per side, 34 vs 31, perfectly linear flood 12 / 24 / 40, but a blind
stretch of 6 on the sea route), seed 17 (2 + 3 routes, 30 vs 39, but only 3-4 chokepoints per
land route and level 3 floods 59). Weak: seeds 11 and 13 (one sea route with only 2 chokepoints),
seeds 7 and 16 (level 1 floods 6 cells, level 2 12-15: the sea barely rises).

Sheets: `M1-spit-seed10.png`, `M1-spit-seed4.png`, `M1-spit-seed5.png` (`--map` viewer: cells,
heights, flood levels, footprint, routes, check results). Regenerate a candidate with
`export_map.gd --preset spit --seed N` (maps are not committed; the generator is deterministic).
