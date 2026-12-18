# LT-216 lab measurement: room cost variants

Measured at e2f88d7 (release-0.32.0 merged), 20 seeds per strategy, 10 strategies, arms baseline / rooms_v1 / rooms_cost_x2 / rooms_cost_d2. Numbers are proposals for the owner, not shipped values.

# LT-216/S20 measure: rooms arms (commit e2f88d7, 20 seeds, 10 strategies, 3 jobs)
Full lab report: /private/tmp/claude-501/s/116151104583/scratchpad/lt220/report.md (log full.log).
Run: `/usr/bin/time -p` real 3487.75 s, user 9729.28, sys 129.08. uptime before 18:32 load 5.86 5.39 4.75; after 19:30 load 3.49 5.26 5.93 (another agent's gdUnit ran alongside).

## Losses /20 and HP left
Every arm x every strategy: 20/20 losses, lighthouse HP left 0/0 (median). Saturated; the non-saturating metric is wave reached.

## Wave reached (mean/median, all 10 strategies pooled)
baseline 16.8/17, rooms_v1 14.0/14, rooms_cost_x2 13.2/13, rooms_cost_d2 15.1/15.
Per strategy (mundane occult mixed madness demolition battery resonator gate circle light), medians:
- baseline 18 17 17 15 18 18 17 15 16 17
- rooms_v1 15 13 14 13 14 14 14 14 14 15
- x2 13 13 13 13 13 13 13 13 13 13
- d2 15 17 17 17 16 13 13 13 14 15

## Rooms built (runs/200 pooled over strategies, median day)
| room | rooms_v1 | x2 | d2 |
|---|---|---|---|
| sigil_room | 200 d6 | 200 d8 | 200 d5 |
| shrine | 200 d8 | 200 d11 | 200 d7 |
| boathouse | 43 d10 | 40 d13 | 44 d8 |
| library | 120 d10 | 66 d13 | 120 d8 |
| lamp_shed | 40 d11 | 17 d13 | 40 d9 |
| powder_store | 40 d11.5 | 4 d12 | 40 d9 |
| ritual_chamber | 20 d12 | 2 d13 | 20 d10 |
| observatory | 20 d12.5 | 1 d13 | 20 d10 |
| gun_yard | 20 d13 | 0 | 20 d10 |
| tillinghast_lab | 20 d13 | 0 | 20 d10 |
| shooting_range | 83 d12 | 37 d13 | 126 d14 |
| watch_gallery | 51 d15 | 4 d15 | 114 d15 |
| rooms built (mean) | 4.3 | 2.9 | 4.8 |
| room gold (mean) | 426.6 | 542.6 | 237.8 |
| locked waits | 6.4 | 9.1 | 4.4 |
| gold left | 30.9 | 75.5 | 39.4 |

## Unlocks used (mean per run, >=0.5)
rooms_v1: tower:rifleman 11.0, branch:rifleman.a 1.1. x2: tower:rifleman 10.8. d2: tower:rifleman 11.3, branch:rifleman.a 4.5, tower:necronomicon_reader 0.5. (Other unlock rows < 0.5; see report.md.)
