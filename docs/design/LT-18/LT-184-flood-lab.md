# LT-184/S1 report

Setup: small_s1 map, bot barricade_max 3, 20 seeds x 4 strategies (mundane, occult, mixed, gate) = 80 runs/arm, jobs=4, loaded machine (load 25-390, see r1_times.txt/r2_times.txt). Wave 2 at owner pick V20 N6 at_s 8 in every arm except lt183_flood (N2). Wave 3/5/6 arms: that wave's entry Deep Ones removed and replaced by flood V20 N=current (w3: 3, w6: 5; w5 has no Deep Ones in data/waves.json, N4 chosen as start). x2 = V40 and N*2, d2 = V10 and N/2 rounded up. gate dies in waves 3-4 (only ~2/20 reach w5), so w5/w6 means are diluted ~25%. All arms 80/80 losses, HP left 0: saturated. Wave-N HP lost columns are means over all 80 runs. Noise about +-0.3.

## Round 1
| variant | runs | losses | waves | HP left | w2 lost | w3 lost | w5 lost | w6 lost | runs hurt w3/w5/w6 | bone | amber | relic gold | gold spent | wave bonus |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| lt184_w2pick | 80 | 80 | 5.46 | 0.00 | 1.73 | 3.54 | 0.17 | 0.91 | 20/4/9 | 125 | 48 | 1500 | 2216 | 466 |
| lt183_flood | 80 | 80 | 5.60 | 0.00 | 0.00 | 3.61 | 0.15 | 0.91 | 20/4/10 | 124 | 48 | 1492 | 2227 | 476 |
| lt184_w3_cur | 80 | 80 | 5.60 | 0.00 | 1.73 | 1.00 | 0.33 | 0.54 | 18/6/4 | 120 | 45 | 1435 | 2170 | 476 |
| lt184_w3_x2 | 80 | 80 | 5.53 | 0.00 | 1.73 | 1.88 | 0.61 | 1.18 | 19/8/13 | 118 | 45 | 1406 | 2139 | 468 |
| lt184_w3_d2 | 80 | 80 | 5.65 | 0.00 | 1.73 | 0.74 | 0.33 | 0.71 | 17/6/5 | 120 | 46 | 1460 | 2207 | 481 |
| lt184_w5_cur | 80 | 80 | 5.41 | 0.00 | 1.73 | 3.54 | 0.44 | 1.44 | 20/6/13 | 126 | 49 | 1512 | 2226 | 460 |
| lt184_w5_x2 | 80 | 80 | 5.36 | 0.00 | 1.73 | 3.54 | 0.72 | 2.14 | 20/7/16 | 125 | 49 | 1501 | 2199 | 454 |
| lt184_w5_d2 | 80 | 80 | 5.50 | 0.00 | 1.73 | 3.54 | 0.38 | 0.95 | 20/6/10 | 127 | 49 | 1527 | 2260 | 470 |
| lt184_w6_cur | 80 | 80 | 5.46 | 0.00 | 1.73 | 3.54 | 0.17 | 0.04 | 20/4/1 | 116 | 43 | 1375 | 2106 | 466 |
| lt184_w6_x2 | 80 | 80 | 5.50 | 0.00 | 1.73 | 3.54 | 0.17 | 0.04 | 20/4/1 | 119 | 45 | 1431 | 2166 | 470 |
| lt184_w6_d2 | 80 | 80 | 5.50 | 0.00 | 1.73 | 3.54 | 0.17 | 0.04 | 20/4/1 | 116 | 42 | 1374 | 2102 | 470 |

## Round 2 (bisect, V20)
| variant | runs | losses | waves | HP left | w2 lost | w3 lost | w5 lost | w6 lost | runs hurt w3/w5/w6 | bone | amber | relic gold | gold spent | wave bonus |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| lt184_w3_n4 | 80 | 80 | 5.58 | 0.00 | 1.73 | 1.26 | 0.59 | 1.25 | 18/10/12 | 118 | 44 | 1414 | 2153 | 473 |
| lt184_w3_n5 | 80 | 80 | 5.59 | 0.00 | 1.73 | 1.52 | 0.42 | 1.10 | 19/8/12 | 120 | 45 | 1433 | 2171 | 474 |
| lt184_w5_n12 | 80 | 80 | 5.24 | 0.00 | 1.73 | 3.54 | 1.21 | 2.50 | 20/13/20 | 123 | 47 | 1464 | 2154 | 440 |
| lt184_w5_n16 | 80 | 80 | 5.22 | 0.00 | 1.73 | 3.54 | 1.56 | 1.94 | 20/17/15 | 124 | 48 | 1488 | 2177 | 438 |
| lt184_w6_n20 | 80 | 80 | 5.51 | 0.00 | 1.73 | 3.54 | 0.17 | 0.23 | 20/4/5 | 126 | 48 | 1501 | 2228 | 472 |
| lt184_w6_n30 | 80 | 80 | 5.46 | 0.00 | 1.73 | 3.54 | 0.17 | 0.61 | 20/4/9 | 128 | 50 | 1557 | 2273 | 466 |

Reference: entry Deep Ones: w3 3.54 HP, w6 0.91 HP (lt184_w2pick). Target: ~1.7 HP lost on the wave (LT-183 wave-2 scale).

## Economy (w2 N2 = lt183_flood vs N6 = lt184_w2pick, run totals; per-wave drops are not in RUN lines)
bone 124 vs 125, amber 48 vs 48, relic gold 1492 vs 1500, gold spent 2227 vs 2216, wave bonus 476 vs 466, waves survived 5.60 vs 5.46 (w2 HP lost 0.00 vs 1.73), losses 80/80 both. No measurable difference in drops or spending.

## Owner picks (2026-12-06)

- Wave 2: "6 — мягче" (LT-183) -> flood V20 N6 at 8 s, entry Deep Ones removed.
- Wave 3: "5 из воды (Recommended)" -> flood V20 N5, entry Deep Ones removed.
- Wave 5: "12 из воды (Recommended)" -> flood V20 N12 (wave had no Deep Ones).
- Wave 6: "Оставить как есть (Recommended)" -> no flood, 5 entry Deep Ones stay.
