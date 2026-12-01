# LT-201: C9 rejects on the two-front generator (diagnosis and fix options)

Input: LT-189 measure (`docs/design/LT-168/T5-two-front-mapgen-measure.md`): 47/200 seeds hit the
cap, 96.9% of attempts rejected, C9 84%, p95 9.9 s. Spec: `docs/design/LT-168-two-front-map.md`
§1.4, §3.1, §4.2. No production code changed; a throwaway probe (outside the repo) ran
`MapGenerator.generate`'s loop and recomputed C9 per attempt.

## Probe setup

- Seeds 1..100 of `two_front()` (each seed until accept or cap 50: 2195 attempts, 1918 reach the
  metric); `funnel_steps` 4 and 5 over seeds 1..60; a per-step timing replica of `attempt()`
  over seeds 1..20 x attempts 0..4 (its terrain checked equal to `attempt()`'s).
- Machine: Godot 4.7.2 headless; load averages 3.4-5.0 during the runs, 8.6 at the end (other
  agent sessions). Base run `/usr/bin/time -p`: real 514.9 s, user 494.5 s, sys 3.1 s (CPU-bound).
  Means here (attempt 161 ms, check 55 ms) are ~15% above LT-189's 141 / 49 ms: load, not code.
- Variant numbers for check-only changes are replayed from the same attempts (C9 is a pure check,
  `attempt()` does not see it): an attempt is accepted when it has no other reason and the
  variant's C9 holds.

## 1. Cause

**Not a bug in the band or the side: the default numbers cannot be met on one path, and the
generator makes the band one path.**

- The west band [6, 10] cells is **a single path in 1690 of 1831 C9 fails** (exactly one west
  CHANNEL cell per cost level 6..10; 88% of fails) and in 0 of 87 C9 passes. Candidates: 5 in
  1690/1918 metric-stage attempts.
- A path of 5 cells with sites "more than 2 steps apart" holds at most 2 sites (costs 6 and 9).
  `rift_count_max` 3 therefore needs a fork inside the band. The existing unit test
  `test_two_front_c9_counts_spaced_west_band_cells` pins exactly this arithmetic (2 sites).
- Why one path: §1.4 / `_required_side` puts F at >= `floor_cells + 1` = 7 cells and closes
  every non-trunk segment within `funnel_steps - 1` = 6 steps of L or ending at a trunk node
  below F (the funnel zone, by design: one trunk). So cost 0..F is the trunk only. F's cost
  (trunk length) in C9 fails: median 10-11, range 7..22; C9 passes only at trunk 7 (31) or 8
  (56). With trunk >= 10 the whole band lies on the trunk.
- "How far from passing" (greedy sites, metric-stage attempts): 1 site 164, **2 sites 1667**,
  3 sites 85, 4 sites 2. Almost every fail is one site short.
- C9 code checked: band bounds inclusive, cost in sim units / `UNITS_PER_CELL`, west side
  (`SIDES[0]` = -1), CHANNEL only (pockets in, L / ENTRY out) all match §3.1. Greedy in index
  order equals the exact maximum spaced set in 1759/1918 attempts; the other 159 are mostly
  1-vs-2, so a better packing would not change the reject rate. The east side's same band looks
  the same (2 sites in 1709/1918): it is the funnel design, not a west-only defect.
- **Finding beyond the reject rate: C9 does not deliver its meaning even when it passes.** §3.1
  draws sites by random `pick`, dropping candidates within 2 steps. The worst draw (smallest
  maximal spaced set, computed exactly) is 1 site in 1893/1918 attempts and never 3 (0/100
  seeds would pass "worst draw >= 3"). Seed 20 attempt 0 (pinned as passing, `rift_sites` 3)
  can still draw 1 site: picking the middle of a 5-cell path drops all the others. C9 counts the
  greedy-in-index-order set; the sim's draw (T8, not built yet) does not use that set.
- **C5** (7.7% of attempts): only reason in 0.3%; it co-occurs with C9 (the same short-trunk
  maps). With C9 removed the reject rate is 20%: S2 4.6, S6 2.6, S5 2.4, S7 1.8, S1 1.3 (layout,
  before the metric), the rest C5/C1/C2/C4 in small shares. Not a separate problem now.
- **attempt() cost** (mean ms per attempt, steps): 5b island fit 31.9, 10 close 26.1,
  8 segment graph 21.2 (twice per attempt counting terminal retries), 7 terminals 11.2,
  9 required 9.5, blank grid + neighbour table 8.3, rest < 7 each. `check()` 45.8 (63 when the
  metric runs; C5 rebuilds a route field per chokepoint segment). 57x18 is 1.8x the cells of
  `p1_large`.
- **p95 bar**: even with C9 removed, p95 is 556 ms per map (mean 270 ms). The < 200 ms bar
  (set for one-front maps) needs every map to pass on attempt 0 at ~215 ms per attempt; it is
  not reachable by any C9 change. It needs a perf task or a two-front bar.

## 2. Fix options (predictions over seeds 1..100, cap 50)

| Option | Accepted | Cap fail | Attempt reject | ms/map mean / p95 |
|---|---|---|---|---|
| today (spread 4, drop within 2, count 3) | 80 | 20 | 96.4% | 3218 / 8190 |
| A. spacing: sites >= 2 steps apart (drop within 1) | 100 | 0 | 31.5% | 327 / 622 |
| B. count 2 (`rift_count_max` 2, data `count` 2) | 100 | 0 | 27.5% | 294 / 768 |
| C1. spread 6 ([6, 12]) | 100 | 0 | 51.7% | 438 / 1172 |
| C2. spread 8 ([6, 14], double) | 100 | 0 | 24.2% | 283 / 558 |
| D. generator: `funnel_steps` 4 / 5 (two_front only) | 59/60, 57/60 | 1, 3 | 92.5%, 93.2% | 2235 / 6130, 3359 / 9881 |
| (floor) no C9 at all | 100 | 0 | 20.0% | 270 / 556 |

- **A. Spacing 2 instead of 3.** §4.2 literally says "spaced 2 steps apart"; §3.1 and the code
  drop "within 2 steps" (>= 3 apart). Taking §4.2's reading, a 5-cell path holds 3 sites
  (6, 8, 10). Game meaning: rifts can sit with one cell between them, so one tower's light can
  cover two sites (each lit site still halves only its own share, §3.1), and the barricade ban on
  site cells blocks more of a short road. Changes the §3.1 rule (T8 not built yet: no sim code).
- **B. Count 2.** The rule stays, the guarantee shrinks: the hardest band holds 2 sites; a wave
  with `count` 3 gets 2 (§3.1 already logs "fewer sites"). Balance: fewer, larger rifts.
- **C. Wider band.** Spread 6 is the smallest width that fits 3 sites at spacing 3 on one path
  (7 cells: 6, 9, 12), but forks are rare, so 52% rejects. Spread 8: hardest rifts tear up to
  14 cells from L, i.e. beyond the trunk into the branches; the band no longer means "close to
  the lighthouse" as much. C9's spread must equal the shipped rift data `spread`, so this is a
  data change too.
- **D. Generator (rejected).** A closer F target does not shorten the trunk: F still needs
  >= 7 cells and the weighted shortest path winds (trunk median stays 9-10). A real generator
  guarantee (pick F so that two branches diverge inside the band, or keep band segments open in
  the share draw) means a new step 9 rule, new digests and its own S-reject; even at trunk
  7-8 only ~30% of attempts pass C9 today. Not worth it against A-C.
- **E. Raise the cap (stopgap only).** 20/100 seeds fail at 50; with 96% rejects a higher cap
  only trades cap failures for multi-second maps (not measured past 50). Not recommended.

**Draw alignment (needed with any option).** To make C9 a real guarantee, the §3.1 draw should
pick from C9's own set: build the spaced set greedily in ascending `grid.index` (as C9), then
`pick` `count` sites from it on the `RIFT` stream. Then the sim gets `min(count, rift_sites)`
sites, and C9 >= `rift_count_max` means every hardest-band draw gets them. Cost: the draw spreads
less randomly (fixed candidate set per field), still seeded and light-independent.

## 3. Recommendation

**A (spacing >= 2 steps) plus the draw alignment**, as a `rift_gap` param (min steps between
sites, default 2) used by both C9 and, later, T8. Predicted: 0 cap failures, 31.5% attempt
reject, p95 ~620 ms (vs 8.2 s). It keeps count 3 and the [6, 10] band (the "close to L" meaning)
and matches §4.2's own wording. Risk: denser rift clusters, so one tower lights two sites; the
balance lab should watch the lit-rift share (T12). If < 30% reject is a hard bar, C2 (spread 8)
or B (count 2) reach it; A + B together would land near the 20% floor.

**Owner decides** (the lab proposes, the owner picks numbers):
1. Which rule changes: spacing 2 (A), count 2 (B), spread 6/8 (C), or a combination.
2. The draw alignment for §3.1 (sites drawn from C9's fixed spaced set).
3. The p95 bar for two-front maps: < 200 ms is out of reach without a perf task (floor 556 ms
   with no C9 at all); accept e.g. < 1 s for two-front, or open a perf task (5b fit, close,
   segment graph, C5's route-field rebuilds).

## 4. Safety

- `attempt()` is untouched by options A-C: every attempt digest stays (one-front
  `ONE_FRONT_DIGESTS`, `ATTEMPT0_DIGESTS`, `GENERATE_DIGESTS` in `map_generator_test`; two-front
  `ATTEMPT0_DIGESTS` in `two_front_layout_test`).
- C9 runs only when `m.two_front`: one-front `evaluate` is unchanged, so `map_generator_test`
  and the one-front cases of `chokepoint_metric_test` do not move. `rift_gap`'s default changes
  nothing for `p1_small` / `p1_large` (C9 never runs there).
- Two-front pins that move under A (from the probe):
  - `two_front_layout_test` `GENERATE_SEED` 3: attempt 0 now passes (gap-2 sites 3), so
    `GENERATE_ATTEMPTS` 5 -> 1 and `GENERATE_DIGEST` becomes attempt 0's digest (already pinned in
    `ATTEMPT0_DIGESTS[3]`, 26f88...). Regen by running the code; justification: the accept point
    moved, not the layout.
  - `test_metric_per_side_on_a_generated_map` (seed 20): `rift_sites` 3 -> 4.
  - `chokepoint_metric_test` `test_two_front_c9_counts_spaced_west_band_cells`: the 5-cell lane
    gives 3 sites at gap 2; rewrite to pin both gaps (gap 3: 2 sites, C9 fails; gap 2: 3, passes).
  - Under B or C the same generate pin moves (seed 3 attempt 0: 2 sites at count 2; 3 sites at
    spread 6 or 8); seed 20 `rift_sites` becomes 4 under C.

## 5. Edit map (code slice, option A)

- `sim/mapgen/map_gen_params.gd`: `KEYS` / `NON_NEGATIVE` (lines 9-26) add `rift_gap`; new var
  next to `rift_count_max` / `rift_spread` (lines 63-65), `rift_gap := 2  ## sites at least this
  many steps apart (LT-201)`; `check()` (165-220): `rift_gap >= 1`.
- `sim/mapgen/chokepoint_metric.gd` `c9_rift_sites` (196-219): `<= 2` -> `< p.rift_gap`; doc
  comment. `evaluate` C9 detail (lines 136-139): add "spaced >= %d".
- `docs/design/LT-168-two-front-map.md` §3.1 (draw: from C9's greedy spaced set, spacing
  `rift_gap`) and §4.2 (spacing wording): owner-approved text only.
- Tests: `tests/chokepoint_metric_test.gd` 587-600; `tests/two_front_layout_test.gd` lines 23-27
  (generate pin) and 326 (`rift_sites`), regenerated by running the code.
- Not in this task: T8's draw (record the alignment in T8's brief); perf of `attempt()`/`check()`.

## Behaviours for the tests slice

1. On one path of 5 band cells, gap 3 gives 2 sites (C9 fails), gap 2 gives 3 (passes).
2. A fork: two branches inside the band count separately when > gap - 1 steps apart.
3. `rift_gap` from `from_dict` / `to_dict` round-trips; `check()` rejects 0 and negatives.
4. One-front `evaluate` never reports C9 and `rift_sites` stays -1 whatever `rift_gap` is.
5. `generate(3, two_front())` accepted at attempt 1 with attempt 0's digest; seed 20
   `rift_sites` 4.
6. Controls: revert `< p.rift_gap` to `<= 2` -> behaviours 1 and 5 fail.
7. Report check (verify, not a test): `scripts/mapgen-report.sh --preset two_front --seeds 100`
   gives 0 cap failures and attempt reject near 31%.
