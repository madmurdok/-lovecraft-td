# LT-218: balance lab on the doubled run (20 waves, spit map)

Measure slice S3. Raw report and logs: `~/Projects/ClaudeProjects/.data/lovecraft-td/LT-218/` (`report2.md`, `run2/`).
Commit `a66aa4c`; variants `lt218_early_x2`, `lt218_early_d2`, `lt218_old10` (not committed; they patch the
group counts of waves 1-10, and for `old10` replace `waves.json` with the file from `65f696f^` and set the
night gaunt `tower_lift.from_wave` back to 6).

## Run conditions

20 seeds, all 10 bot strategies, 4 Godot processes at a time, one background script. Wall time 9566 s,
`user` 13677 s, `sys` 240 s (`/usr/bin/time -p`), user/real 0.7-0.83 per arm: CPU-bound, not waiting.
`uptime` at start: load 9.2 / 5.4 / 5.7; at end: 18.6 / 62.5 / 108.4 (other processes on the machine).
**15 of 40 jobs hit the lab's 1320 s timeout** (they stay in the table with fewer than 20 runs: the
runs that finished before the kill). Cells below are therefore n = 6..20 per strategy; the counts of
finished runs are in `report2.md`. Totals: baseline 160 runs, x2 148, /2 196, old10 200 (of 200 each).
Not exposed by the lab: gold at wave 11 (only final gold per run), so it is not reported.

## Results (all arms pooled over strategies)

| arm | runs | losses | losses in waves 1-10 | losses in waves 11-12 | wave reached, mean (per strategy range) | lighthouse HP left |
|---|---|---|---|---|---|---|
| baseline (shipped 20 waves) | 160 | 160 | 0 | 0 | 16.8 (13.8 - 17.9) | 0.0 (every run lost) |
| early x2 (waves 1-10 counts x2) | 148 | 148 | 4 (3 in wave 10 gate, 1 madness) | 1 | 16.4 (12.8 - 18.0) | 0.0 |
| early /2 (counts halved, min 1) | 196 | 196 | 0 | 0 | 16.7 (13.6 - 17.0) | 0.0 |
| old 10 waves | 200 | 200 | 200 (all in waves 3-7) | - | 5.1 (3.0 - 7.0) | 0.0 |

Losses by wave, baseline, all strategies summed (waves 13..18): 1, 2, 32, 8, 75, 42. Wave 19 and 20 are never
reached. Lighthouse HP left is useless here (every run is a loss, so it is 0), so the non-saturating metric is the
wave reached.

## What it shows

- **The start is very easy: yes.** Baseline and /2 have no loss before wave 13 in any strategy; x2 has 4 losses
  in 148 runs (all in wave 10, one strategy pair: gate, madness). The lab cannot show lighthouse HP through
  wave 10 (final HP only), but with zero losses through wave 12 the lighthouse was not dying.
- **Doubling or halving waves 1-10 changes almost nothing.** Wave reached: 16.8 (baseline), 16.4 (x2),
  16.7 (/2); the gap is inside the lab's noise (about 0.5 wave across strategies, and x2 has fewer finished runs).
  Waves 1-10 are so far below the bots' strength that their size does not matter; x2 only costs a little extra
  gold income (more kills) and a few wave-10 losses.
- **The 10 -> 11 step is smooth.** No arm loses a run in wave 11 or 12 (x2 one run in wave 12 for madness).
  The first real deaths are in waves 13-15 (the first big floods and the night gaunts), the bulk in 15-18.
- **The end is no easier in kind, but the bots reach it far richer.** The old 10-wave run was lost in waves
  3-7 (mean 5.1, no run past wave 7). The doubled run is lost in waves 15-18, which are the old waves 5-8. So
  waves 11-20 kill the bots at about the same old wave number, but nobody ever sees old waves 9-10 (new 19-20):
  every strategy loses before wave 19. Bots lose 20/20 on every arm, so the "loses at least 10 of 20" target is
  met everywhere except strategies with too few finished runs; it says nothing about how hard waves 19-20 are
  for a human player.
- The weakest strategies (gate, madness, circle, light) die earliest (waves 13-16); the strong ones
  (demolition, battery) reach 17-18.

## Proposal for waves 1-10

Keep the shipped counts (3, 3, 5, 7, 8 ... see `LT-218-waves-table.md`). The lab gives no direction to bisect:
x2 and /2 are both inside the noise, so I did not run x1.5 (rule: double/halve, then bisect only toward a
visible direction). If the owner wants the first ten waves to matter, the lever is not their counts at all:
x2 on waves 1-10 still gives 0 losses in 144 of 148 runs. Options for the owner, in order of how much they
change the game:

1. Ship as is: the start is a gentle tutorial, the run is decided in waves 13-18.
2. Raise only waves 6-10 by about x2 (wave 8 and 10 flood/pack waves, wave 9 gaunts): the only part of the
   start that x2 touched (the 4 wave-10 losses), and about +1 wave of difficulty there. Needs a new lab run
   with a variant that patches waves 6-10 only (not done here).
3. Make the tail (waves 19-20) reachable for the bots' best strategies by easing waves 15-18: out of scope
   for LT-218 (waves 11-20 are the old balance), noted because no bot sees waves 19-20.

The owner picks the numbers.
