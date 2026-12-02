# LT-168 T5: two-front map generator measurement (LT-189)

Spec: `docs/design/LT-168-two-front-map.md` §6.2 row T5 (metrics per §4.2). Measurement only, no code changes (branch off release-0.20.0).

## Setup

- Godot 4.7.2.stable.official.ed1daf0bf, headless for the report, windowed (`-- --mute`) for the viewer.
- Report: `scripts/mapgen-report.sh --preset two_front --seeds 200 --from 1 --maps --out t5.json` (seeds 1..200, attempt cap 50, rock share 50, hex 57x18, entries 1-4).
- Viewer: `godot --path . res://tools/proto/map_viewer.tscn -- --mute --preset two_front --from <1|7|13> --screenshot <png>`.
- Machine (macOS, other agent sessions running at the same time):
  - before: `load averages: 4.50 8.59 9.97`; after: `5.12 4.64 6.02`.
  - `/usr/bin/time -p` for the report: real 942.07 s, user 924.62 s, sys 4.83 s (CPU-bound, so real is not waiting; load from other processes may still inflate ms).

## Results (200 seeds)

| Metric | Value |
|---|---|
| Accepted maps | 153 / 200 |
| Cap failures (no map in 50 attempts) | 47 (seed-level reject 23.5%) |
| Attempt-level reject rate | 96.9% (4757 / 4910 attempts) |
| First-attempt pass rate | 4.5% |
| ms per accepted map: mean / p95 / max | 4668.5 / 9853.6 / 14904.1 (max at seed 47) |
| ms per attempt: attempt() / check() mean | 140.89 / 49.26 |
| Bar line of the report (reject < 30%, p95 < 200 ms, no cap failure) | FAIL |

Median ms per map is not printed by the report and per-map ms is not in the JSON, so it is not given here.

### Rejects by reason (an attempt counts under each code it failed)

| Code | Attempts | Share of all attempts |
|---|---|---|
| C9 | 4133 | 84.2% |
| C5 | 390 | 7.9% |
| S2 | 201 | 4.1% |
| S6 | 138 | 2.8% |
| S5 | 124 | 2.5% |
| S7 | 75 | 1.5% |
| S1 | 64 | 1.3% |
| C1 | 41 | 0.8% |
| C2 | 13 | 0.3% |
| C4 | 7 | 0.1% |

### Per-side medians over accepted maps (per route; c3 per map where a side has 2+ routes)

| Side | len | segs | chokes | cells | cut | detour | c3 |
|---|---|---|---|---|---|---|---|
| west | 36 | 7 | 7 | 35 | 25 | 5 | 80 |
| east | 37 | 6 | 6 | 35 | 20 | 6 | 71 |

Per map: c8 113, rift 3, overlap 8. Other medians: segs 6, chokes 6, cells 35, cut 25, detour 5, c5 4, islands 59.

## Viewer screenshots (6 seeds per page, drowned islands teal)

- [seeds 1-6](T5-viewer-from-1.png)
- [seeds 7-12](T5-viewer-from-7.png)
- [seeds 13-18](T5-viewer-from-13.png)

## What this says

Over seeds 1..200 the generator ends with a map for 76.5% of seeds, but it gets there by rejecting almost every attempt: 96.9% of attempts fail and only 4.5% of seeds pass on the first one. C9 is by far the dominant reject code (84.2% of attempts), and the next, C5, is 7.9%. Time per accepted map is high: mean 4.7 s, p95 9.9 s, max 14.9 s, because each map takes about 25 attempts at ~141 ms. The report's own bar (reject < 30%, p95 < 200 ms, no cap failure) fails on all three counts. Per-side medians are close between west and east: route length 36/37, cells 35/35, with segs and chokes 7/6, cut 25/20, detour 5/6 and c3 80/71.

## After LT-201 (rift_gap 2)

Command (same as above, rift_gap = 2 in C9): `scripts/mapgen-report.sh --preset two_front --seeds 200 --from 1 --maps --out report.json`.

Machine (macOS, other sessions running): the run waited for 1-minute load below 4.0 on two consecutive checks (threshold relaxed from 3.0 by owner decision, since the load sat at 2.5-3.5 with spikes and never gave two checks below 3.0 in 60 minutes). `uptime` before: `load averages: 3.86 3.70 3.44`; after: `4.30 3.89 3.53`. Load1 samples during the run (every 60 s): 3.86, 4.59 (min 3.86, max 4.59). `/usr/bin/time -p`: real 61.63 s, user 59.41 s, sys 0.62 s (CPU-bound, real is not waiting; the load is moderate, so ms may be slightly inflated).

| Metric | Before (LT-189) | After (rift_gap 2) |
|---|---|---|
| Accepted maps | 153 / 200 | 200 / 200 |
| Cap failures | 47 | 0 |
| Attempt reject rate | 96.9% (4757 / 4910) | 30.6% (88 / 288) |
| First-attempt pass rate | 4.5% | 65.0% |
| Top rejects (attempts) | C9 4133, C5 390, S2 201, S6 138, S5 124 | C9 48, C5 17, S2 7, S1 5, S6 4 (S5 6, S7 3, C1 3) |
| ms per map: mean / p95 / max | 4668.5 / 9853.6 / 14904.1 | 257.4 / 526.2 / 1175.3 (max at seed 173) |
| ms per attempt: attempt() / check() | 140.89 / 49.26 | 131.60 / 47.12 |
| west median: len / segs / chokes / cells / cut / detour / c3 | 36 / 7 / 7 / 35 / 25 / 5 / 80 | 38 / 6 / 6 / 37 / 25 / 5 / 83 |
| east median: len / segs / chokes / cells / cut / detour / c3 | 37 / 6 / 6 / 35 / 20 / 6 / 71 | 36 / 6 / 5 / 35 / 20 / 6 / 70 |
| Per map: c8 / rift / overlap | 113 / 3 / 8 | 113 / 3 / 8 |

Note: the report's own bar line prints FAIL for this run because its attempt reject rate (30.6%) is just above the 30% line; the p95 and cap-failure parts of the bar pass.

With rift_gap 2 the C9 rejects fell from 4133 to 48 attempts, every seed now yields a map (0 cap failures) and the attempt reject rate dropped from 96.9% to 30.6%, at about 1.4 attempts per map instead of 25. The two_front p95 is 526.2 ms per accepted map, so the owner bar p95 < 1 s holds (max 1175.3 ms, one seed above 1 s).
