# LT-204 measure (S6)

Base arm `354f941`, task arm `4d70a3e`. Lab run with per-job timeout raised (3000 s + 300 s/seed), 4 jobs at a time, all 10 strategies. Raw lab reports were kept outside the repo (scratchpad `out/*.md`).

## 1. Two-front effect (20 seeds, 10 strategies)

Pooled over all strategies (the "all" column of the lab's two-front table):

| variant | arm | centre kills | lit rifts | rift spawned/base | wave reached mean/median | lighthouse HP left | losses |
|---|---|---|---|---|---|---|---|
| lt196_two_front | base | 0% | 4% | 930/930 | 2.5/2.0 | 0.0 (every strategy) | 200/200 |
| lt196_two_front | task | 14% | 0% | 921/921 | 2.6/2.0 | 0.0 (every strategy) | 200/200 |
| lt196_two_front_allsea | base | 0% | - | - | 6.1/6.0 | 0.8 demolition, 0.7 light, else 0.0 | 197/200 |
| lt196_two_front_allsea | task | 0% | - | - | 6.1/6.0 | identical to base | 197/200 |

Per strategy, centre kills base -> task on lt196_two_front: mundane 0->7%, occult 0->71%, mixed 0->63%, madness 0->0%, demolition 0->5%, battery 0->3%, resonator 0->10%, gate 0->47%, circle 0->19%, light 0->9%.
Per strategy, wave reached (mean) base -> task on lt196_two_front: battery 2.1 -> 3.0, occult 2.3 -> 2.2, others within 0.1. Light lit rifts 45% -> 0%.

All-sea per-strategy differences: only occult (one run ended in wave 8 instead of 7; mean wave 7.9 -> 8.0). Every other cell, win/loss count and HP value is identical.

Share of towers within 3 hex steps of the lighthouse: not measured. The RUN lines carry no per-tower distance, only the centre-kill share; a probe was not run.

## 2. One-front unchanged (2 seeds, 10 strategies)

64 variants (every one not `lt196_*`) x 10 strategies = 640 jobs per arm. Sorted RUN lines compared per job file: **640/640 identical**, no timeouts, no failed jobs.

## Machine state

Lab ran next to another agent's lab runs; 8 cores.

| arm / part | real s | user s | sys s | load at start |
|---|---|---|---|---|
| base part 1 (2 variants, 20 seeds) | 1888 | 4158 | 52 | 44 |
| base part 2 (64 variants, 2 seeds) | 16197 | 28476 | 587 | 22 |
| task part 1 | 796 | 2728 | 27 | 14 |
| task part 2 | 4743 | 17761 | 329 | 6 |

Real time differs by arm mainly because of the other agent's load (user/real 0.6 for base part 1 vs 0.89-0.97 for task). Results are deterministic per seed, so the timing difference does not affect the tables.

## Reading

1. Centre share moved off 0: 0% -> 14% pooled (occult 71%, mixed 63%, gate 47%), but waves reached barely moved (2.5 -> 2.6) and all 200 runs still lose with 0 HP left; lit rifts fell 4% -> 0% (light 45% -> 0%).
2. All-sea control stayed as before in the headline metrics (centre 0%, wave 6.1/6.0, losses 197/200); one run (occult) ended a wave later, so it is not byte-identical. One-front variants are fully identical (640/640).
