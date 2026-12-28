# LT-290 measure: do free building slots move the balance?

Slice LT-290-S13. Question: rooms can now be built in any open slot and the beam opens
buildings (scheme B). Does that move the balance against today's rules, and do places ever
limit the bot?

## How it was run

- Arms, 20 seeds (1000..1019) x 10 strategies = 200 runs each, the same seeds everywhere:
  - `pre`: `baseline` at 9896def (today's rules: floors `floors_base 3 + 1 per beam level`, annexes), detached worktree, untouched.
  - `post`: `baseline` on `lab/LT-290-opening-rules` (scheme B: slots open 7 / 11 / 15 regular places at beam L1 / L2 / L3).
  - `lt290_open_all`: every slot beam 1 (15 regular places from L1; the loose end). Patch of `rooms.json`.
  - `lt290_tight`: big house upper floor at L2, lean-to and cellars at L3, so 5 / 8 / 15 places at L1 / L2 / L3 (the tight end). Uses `tools/balance/maps/lt290_tight.rooms.json` (a full copy of `data/rooms.json` with changed slot beams, because slot `beam` is an optional key and cannot be patched in).
- Both baselines use `data/rooms.json` with rooms on (`enabled: true`) and the same room prices
  (boathouse 20, shooting_range 30, lamp_shed 20, sigil_room 30, shrine 40, powder_store 40,
  watch_gallery 40, library 40, ritual_chamber 50, gun_yard 50, tillinghast_lab 50,
  observatory 60); not the older `maps/rooms_v1.rooms.json`. Checked from the patched data
  dirs of the dry run. Only the opening rules differ.
- Dry run (2 seeds x resonator, mundane) on every arm: all ran; `tight` showed `slot_beams` 0.5
  where the others had 0; patched data gives regular places at beam L1/L2/L3 of
  pre (floors 3/4/5), post 7/11/15, open_all 15/15/15, tight 5/8/15.
- Full run: 2 arms at a time, `--jobs=3` each (at most 6 Godot processes), then the other two.
- Timeouts: first pass had 11 jobs killed at the runner's 1320 s limit (120 + 60 x 20): the
  machine was overloaded by other work (load average up to 118 during the run, seen in
  `uptime`), and the slow strategies (mundane, mixed) take 1000-1300 s even when healthy.
  Reruns: 6 jobs finished at the default limit with `--jobs=2`; the last 5 (post/mixed, and
  mundane+mixed of open_all and tight) were rerun with the limit raised to 200 s per seed
  (a one-off override from a wrapper, `balance.py` unchanged) and finished in 820-935 s.
  Final data: all 40 arm x strategy jobs have exactly 20 RUN lines, no timeouts left.
- Machine state per arm (first pass; `/usr/bin/time -p` of the whole `balance.py` call, three
  jobs at a time):

| arm | real s | user s | sys s | uptime at start -> end (load 1/5/15 min) |
|---|---|---|---|---|
| pre | 3406 | 6027 | 76 | 9.00 6.08 5.44 -> 7.98 61.65 118.87 |
| post | 3504 | 5439 | 67 | 9.00 6.08 5.44 -> 13.73 48.50 107.70 |
| open_all | 3864 | 3119 | 30 | 13.73 48.50 107.70 -> 19.83 34.91 99.73 |
| tight | 3859 | 3110 | 30 | 13.73 48.50 107.70 -> 9.98 33.25 99.53 |

  user/real is 1.6-1.8 for pre and post and 0.8 for open_all and tight (their killed jobs ran
  with the processes waiting for CPU; the kills contribute real time but little user time).
  The reruns' times are in the scratch logs only; a load of 14-20 was seen before each.
- Beam L2/L3 day is NOT a run key (the RUN line has only the final `lighthouse_level`, and
  the lab reports no day for it), so it is not measured. Proxy used: mean final beam level
  (note the run ends at the loss, so it is the level reached by then).

## Results

"Wave" is the wave the run ended in (a lost run: waves survived + 1), mean/median over 20 seeds.
HP is lighthouse HP left; lost = losses of 20. Every run of every arm lost (HP left 0), so
HP and losses do not tell the arms apart; the wave is the metric that moves.

| strategy | pre wave mean/med, HP, lost | post wave mean/med, HP, lost | open_all wave mean/med, HP, lost | tight wave mean/med, HP, lost |
|---|---|---|---|---|
| mundane | 15.9/15.5, 0.0, 20/20 | 15.9/15.5, 0.0, 20/20 | 15.9/15.5, 0.0, 20/20 | 15.9/15.5, 0.0, 20/20 |
| occult | 16.1/17, 0.0, 20/20 | 16.1/17, 0.0, 20/20 | 16.1/17, 0.0, 20/20 | 16.1/17, 0.0, 20/20 |
| mixed | 16.8/17, 0.0, 20/20 | 16.8/17, 0.0, 20/20 | 16.8/17, 0.0, 20/20 | 16.8/17, 0.0, 20/20 |
| madness | 16.1/16.5, 0.0, 20/20 | 16.1/16.5, 0.0, 20/20 | 16.1/16.5, 0.0, 20/20 | 16.1/16.5, 0.0, 20/20 |
| demolition | 16.4/17, 0.0, 20/20 | 16.4/17, 0.0, 20/20 | 16.4/17, 0.0, 20/20 | 16.4/17, 0.0, 20/20 |
| battery | 15.9/16, 0.0, 20/20 | 15.9/16, 0.0, 20/20 | 15.9/16, 0.0, 20/20 | 15.9/16, 0.0, 20/20 |
| resonator | 14.2/14.5, 0.0, 20/20 | 14.3/14.5, 0.0, 20/20 | 14.3/14.5, 0.0, 20/20 | 14.2/14.5, 0.0, 20/20 |
| gate | 14.1/13.5, 0.0, 20/20 | 14.1/13.5, 0.0, 20/20 | 14.1/13.5, 0.0, 20/20 | 14.1/13.5, 0.0, 20/20 |
| circle | 15.3/15, 0.0, 20/20 | 15.3/15, 0.0, 20/20 | 15.3/15, 0.0, 20/20 | 15.3/15, 0.0, 20/20 |
| light | 15.8/15, 0.0, 20/20 | 15.8/15, 0.0, 20/20 | 15.8/15, 0.0, 20/20 | 15.8/15, 0.0, 20/20 |

Pooled (200 runs per arm):

| arm | wave mean | wave median | HP left | losses | rooms built | room gold | slot_beams | locked waits | final beam level | gold left |
|---|---|---|---|---|---|---|---|---|---|---|
| pre | 15.67 | 15 | 0.0 | 200/200 | 5.19 | 186 | nan (runs>0: 0) | 2.85 | 0.93 | 43 |
| post | 15.69 | 15 | 0.0 | 200/200 | 5.19 | 186 | 0.000 (runs>0: 0) | 2.79 | 0.82 | 44 |
| open_all | 15.69 | 15 | 0.0 | 200/200 | 5.19 | 186 | 0.000 (runs>0: 0) | 2.79 | 0.82 | 44 |
| tight | 15.66 | 15 | 0.0 | 200/200 | 5.18 | 186 | 0.185 (runs>0: 37) | 2.88 | 0.96 | 43 |

Per strategy, delta wave mean vs pre (post / open_all / tight), slot_beams mean (post / open_all / tight), rooms built (pre / post), final beam level (pre / post):

| strategy | d post | d open_all | d tight | slot_beams p/o/t | rooms pre/post | beam lvl pre/post | gold pre/post |
|---|---|---|---|---|---|---|---|
| mundane | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 5.0/5.0 | 0.90/0.90 | 38/38 |
| occult | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 4.8/4.8 | 1.10/1.10 | 64/64 |
| mixed | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 6.0/6.0 | 1.10/1.10 | 50/50 |
| madness | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 3.0/3.0 | 1.70/1.70 | 74/74 |
| demolition | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 5.0/5.0 | 1.20/1.20 | 40/40 |
| battery | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 6.0/6.0 | 0.80/0.80 | 42/42 |
| resonator | +0.10 | +0.10 | -0.05 | 0.00/0.00/0.50 | 6.0/6.0 | 0.60/0.25 | 26/38 |
| gate | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.40 | 4.9/4.9 | 0.20/0.20 | 21/21 |
| circle | +0.05 | +0.05 | +0.00 | 0.00/0.00/0.95 | 5.9/5.9 | 1.10/0.40 | 42/38 |
| light | +0.00 | +0.00 | +0.00 | 0.00/0.00/0.00 | 5.3/5.3 | 0.60/0.60 | 33/33 |

Room day medians (all strategies pooled; k/N built):

| room | pre | post | open_all | tight |
|---|---|---|---|---|
| boathouse | 46/200 d6.5 | 46/200 d6.5 | 46/200 d6.5 | 46/200 d6.5 |
| gun_yard | 20/200 d9 | 20/200 d9 | 20/200 d9 | 20/200 d9 |
| lamp_shed | 40/200 d8 | 40/200 d8 | 40/200 d8 | 40/200 d8 |
| library | 120/200 d8 | 120/200 d8 | 120/200 d8 | 120/200 d8 |
| observatory | 20/200 d9 | 20/200 d9 | 20/200 d9 | 20/200 d9 |
| powder_store | 40/200 d8 | 40/200 d8 | 40/200 d8 | 40/200 d8 |
| ritual_chamber | 20/200 d9 | 20/200 d9 | 20/200 d9 | 20/200 d9 |
| shooting_range | 156/200 d14 | 156/200 d14 | 156/200 d14 | 156/200 d14 |
| shrine | 200/200 d5 | 200/200 d5 | 200/200 d5 | 200/200 d5 |
| sigil_room | 200/200 d5 | 200/200 d5 | 200/200 d5 | 200/200 d5 |
| tillinghast_lab | 20/200 d9 | 20/200 d9 | 20/200 d9 | 20/200 d9 |
| watch_gallery | 156/200 d14 | 156/200 d14 | 156/200 d14 | 155/200 d14 |

## Verdict

- Against the 0.5 wave limit: `post` is within it. Pooled wave mean pre 15.67, post 15.69
  (+0.02), open_all 15.69, tight 15.66. Same on the 200 runs of any single strategy: the
  largest per-strategy difference is +0.10 (resonator, 20 seeds, well inside the +-1 median
  noise). Scheme B is accepted by the §7 rule; no new prices proposed.
- `slot_beams` is 0 in every `post` and `open_all` run (0 of 200 runs). Under the tight end it
  is 0.185 per run pooled, 37 of 200 runs, all in circle (0.95), resonator (0.50) and gate
  (0.40). So at the shipped values (L1 7 places) places never limit the bot; only the
  deliberately tight arm (5 places at L1) makes them bind, and even there it moves the wave
  by -0.01 pooled.
- What does differ against `pre`: the beam. `pre` needs beam L2 for a 4th floor room, so the
  resonator row (and circle) bought it earlier: final beam level resonator 0.60 -> 0.25 and circle
  1.10 -> 0.40, with gold left 26 -> 38 for resonator (4 less for circle). The `tight` arm brings the beam level back (resonator/circle
  via `slot_beams`). This beam-day change did not move the wave beyond noise.
- Rooms built (5.19 pooled), room gold (186), build days of every room (median day) are the
  same across all four arms.
- Strategies moving more than noise: none.

## What the lab cannot show

- The bot picks the slot by data order (`build_room(room, "")`), so where a room stands never
  matters; the lab says nothing about the player's arrangement, only the number of open
  places and the gold the beam takes.
- Every run loses (200/200 in every arm; the LT-56 target of at least 10 of 20 lost is met by
  every strategy with room to spare), so HP and losses saturate; only the wave is informative, and it differs by less than 0.1
  in nearly every cell.
- Beam L2/L3 day is not logged (see above); final beam level is a weak proxy.
- Bot-only: a human may buy several rooms before the beam, hit places earlier than the bot,
  or buy the beam for places rather than for its value; `slot_beams` counts only the bot's
  forced purchase.
- 20 seeds: pooled wave +-0.5, one strategy's median +-1 (LT-225 §9).
