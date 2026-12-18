# LT-225: first rooms balance pass (lab plan)

Design slice S1. Spec: `LT-211-base-building.md` §3 (rooms), §6 (no day timer), §8 (lab arms),
§11 task 7. Input: `LT-216-measure.md` (rooms arms at e2f88d7), `LT-218/lab-doubled-waves.md`.
Exit of the whole task: a table of losses, wave reached and lighthouse HP left per arm, with
proposed numbers for the owner. This note only plans the runs; the owner picks shipped numbers.

## 0. What the earlier runs really measured (read first)

Two findings change how the LT-216 numbers read:

1. **The Shrine did nothing in every LT-216 rooms arm.** Night luck is
   `EconomySystem.early_night_luck` (`sim/core/systems/economy_system.gd:97`): with a day timer
   (`build_phase_seconds` > 0) it is `1 + 0.02 x seconds left`, and the Shrine's
   `night_luck` is used **only when the day has no timer**. `data/waves.json` still has
   `build_phase_seconds: 40` and no rooms variant patched it, and the bot calls the night at
   once, so every LT-216 run had luck 1.8 from night 1 whether or not the Shrine stood. Yet the
   bot saved for it (`shrine_night` 3) and bought Sigil room + Shrine ($200) in 200/200 runs by
   day 6-8. In `rooms_v1` the Shrine was a $120 tax with no return, and `rooms_shrine_free` would
   have measured nothing. Every LT-225 rooms arm therefore patches `build_phase_seconds: 0`
   (the shipped design, LT-211 §6): luck 1.0 until the Shrine, 1.8 after.
2. **`baseline` vs `rooms_v1` mixes two changes.** `baseline` is the shipped game: rooms off and
   **start $1000** (`data/economy.json`); `rooms_v1` is rooms on and start $300. The 16.8 -> 14.0
   wave drop is gold and rooms together. LT-225 adds `lt225_ref300`: rooms off, start $300, so
   the rooms' own cost is `lt225_ref300` minus `lt225_rooms`.

Also from LT-216-measure: with rooms on, almost every run is a rifleman run (`tower:rifleman`
11 builds per run, every other unlocked tower < 0.5 per run, `x2` arm: all 10 strategies median
wave 13). Rooms currently erase the strategies' differences; a pass that only watches the
pooled wave would miss this, so a second metric (own tower) is added in §2.

## 1. Knobs

| knob | today (lab copy `tools/balance/maps/rooms_v1.rooms.json`) | kept? |
|---|---|---|
| all room costs at once | 60/80/60/80, 120, 100/100/100, 150/150/150/180 ($1330 total) | yes: first direction |
| tier-1 costs (Boathouse, Shooting range, Lamp shed, Sigil room) | 60, 80, 60, 80 | yes |
| tier-2 costs **without the Shrine** (Powder store, Watch gallery, Library) | 100 each | yes (Shrine split off so the knobs do not overlap) |
| tier-3 costs (Ritual chamber, Gun yard, Tillinghast lab, Observatory) | 150, 150, 150, 180 | yes |
| start gold | $300 (owner NQ2) | yes, but informational: the owner already chose $300, so a cost change is the preferred lever when both fix the same gap |
| Shrine price | $120 (+ Sigil room $80 before it) | yes |
| **added:** Shrine never bought (`shrine_night` 0) | bot saves for it from day 3 | yes: with `lt225_shrine_free` it brackets what luck is worth (luck 1.0 all run vs 1.8 from night 1); without it a Shrine-price result cannot tell "the Shrine is too dear" from "luck is worth little" |
| dropped: Shrine luck value (1.8) | | a threshold knob (1.0 = no effect); the free/never pair already gives its whole range. Re-open in round 2 only if the Shrine is worth more than 1 wave either way |
| dropped: sanity reserves (-5, -10), floor count, beam prices | | not room-pricing knobs; beam prices are the lighthouse's balance (LT-117), floors need beam upgrades the bot already buys |
| conditional: waves 1-10 (LT-211 §11 task 7) | LT-218 counts | only if a rooms arm loses a run in waves 1-10 (§2 "too hard" c); LT-218 showed waves 1-10 x2 and /2 inside the noise with rooms off |

Quick sanity table (from `data/towers.json`, L1, price includes crew; entry = the room chain
that opens it + the tower; no model, just a check on why the bot stays on riflemen):

| tower | L1 DPS | price | rooms to open it | entry price | DPS per $ (first one) | DPS per $ (next ones) |
|---|---|---|---|---|---|---|
| Rifleman | 12.5 | 50 | built in | 50 | 0.25 | 0.25 |
| Harpooner | 11.3 | 70 | Boathouse 60 | 130 | 0.09 | 0.16 |
| Necronomicon Reader | 33.3 | 150 | Sigil 80 + Library 100 | 330 | 0.10 | 0.22 |
| Dynamite crew (area) | 18.0 | 90 | Range 80 + Powder 100 | 270 | 0.07 | 0.20 |
| Coast battery | 23.3 | 120 | Range + Powder + Gun yard 150 | 450 | 0.05 | 0.19 |
| Resonator | 15.0 | 130 | Sigil + Library + Lamp shed 60 + Lab 150 | 520 | 0.03 | 0.12 |
| Searchlight / Elder Sign / Silver Key / Circle (no DPS) | - | 80 / 100 / 140 / 160 | 60 / 80 / 360 / 330 | 140 / 180 / 500 / 490 | - | - |

The first specialist tower costs 2.5-4x its own price; a halved tier-3 still leaves the Coast
battery's entry at $315 against a $50 rifleman. Expect the cost knobs to move the own-tower
metric more than the pooled wave.

## 2. Target and metrics

**Losses out of 20 do not decide anything here.** Every arm since LT-218 loses 20/20, so LT-56's
"bots lose at least 10 of 20" is met by every arm and cannot rank them; the lighthouse HP left is
0 in every lost run for the same reason. Both stay in the table (the task's exit asks for them,
and a "too easy" arm would show there first), but the decision uses:

- **M1, wave reached** (pooled mean over 10 strategies x 20 seeds, and per-strategy median):
  `wave_reached_cell` in the lab's rooms table, `waves_table` mean. Noise: about 0.5 wave pooled
  (LT-218), about 1 wave on one strategy's median.
- **M2, own tower:** per strategy, the share of runs that built the strategy's signature tower
  at least once (the first `cycle` tower that is not the rifleman), and its median day. Read from
  the RUN lines' `unlocks_used` in the work dir's logs with a one-off script in the measure slice
  (no `balance.py` change; the lab's rooms table pools strategies, so it cannot show this).
- **M3, early losses:** losses in waves 1-10 (from `waves_table`, losses per wave).
- Also reported, not deciding: rooms built and their median day, room gold, gold left, locked waits.

Anchor: `lt225_ref300` (same $300 start, rooms off, luck 1.8). Rooms are meant to delay the
roster, not to cut the run short.

- **Too hard** (a knob value is "too weak" in the owner's words, i.e. rooms too dear): any of
  (a) M1 pooled more than **1.0 wave** below `lt225_ref300`; (b) any strategy's median at
  wave 12 or lower (dead before waves 13-15, where LT-218's first real losses are);
  (c) any loss in waves 1-10 (LT-218 target: the first ten waves stay a gentle start).
- **Too easy** (rooms too cheap to matter): M1 pooled at or above `lt225_ref300` (rooms cost
  nothing), or the full roster (all 12 rooms) bought by night 10 in the median run of the
  strategies that buy tier 3.
- **In band:** neither, and M2 at least 10/20 runs per strategy (a strategy whose tower appears
  in fewer than half its runs is a rifleman run under another name).

If no arm reaches the band on M2 while M1 is in band, the result is "costs are not the lever"
and goes to the owner as such (the bot's opening rule, LT-216 Q2, or tower prices are the next
levers), not bisected further.

## 3. Arms

Common to every `lt225_*` rooms arm: `files` rooms_v1.rooms.json + rooms_v1.crew.json,
`economy.json starting_gold 300`, `waves.json build_phase_seconds 0`. Files exist in
`tools/balance/variants/` (written by this slice, `--check` passes; §5).

### Round 1a: references and whole knobs (10 run + 2 reused)

| arm | changes vs `lt225_rooms` | question |
|---|---|---|
| `baseline` | shipped game: rooms off, $1000, timer 40 | link to LT-216/218 numbers (expect 16.8) |
| `rooms_v1` | timer 40 (luck 1.8 free) | with `lt225_rooms`: cost of gating luck behind the Shrine |
| `lt225_ref300` | rooms off, $300, timer 40 | anchor (§2) |
| `lt225_rooms` | - | the new rooms baseline |
| `lt225_cost_x2` | all 12 rooms x2: 120/160/120/160, 240, 200/200/200, 300/300/300/360 | |
| `lt225_cost_d2` | all 12 rooms /2: 30/40/30/40, 60, 50/50/50, 75/75/75/90 | |
| `lt225_gold_x2` | start $600 | |
| `lt225_gold_d2` | start $150 | |
| `lt225_shrine_x2` | Shrine $240 | |
| `lt225_shrine_d2` | Shrine $60 | |
| `lt225_shrine_free` | Shrine $0, no Sigil room needed, bot buys it day 1 | LT-211 §8 arm 3: luck's best case |
| `lt225_shrine_never` | bot never buys the Shrine | luck's worst case |

`baseline` and `rooms_v1` are **not re-run**: `git log e2f88d7..HEAD -- sim tools/bot tools/bot_runs.gd
tools/balance/balance.py` is empty and runs are seeded, so LT-216-measure's numbers stand (baseline 16.8,
rooms_v1 14.0). The measure slice re-checks that log first and re-runs both only if it is not empty.
Round 1a therefore runs 10 arms.

### Round 1b: per tier (6 arms), only if `lt225_cost_x2` and `lt225_cost_d2` differ by more than 1 wave pooled or by 5/20 on M2 for some strategy

| arm | values |
|---|---|
| `lt225_t1_x2` / `lt225_t1_d2` | Boathouse 120/30, Range 160/40, Lamp shed 120/30, Sigil 160/40 |
| `lt225_t2_x2` / `lt225_t2_d2` | Powder, Watch gallery, Library 200 / 50 |
| `lt225_t3_x2` / `lt225_t3_d2` | Ritual, Gun yard, Lab 300 / 75, Observatory 360 / 90 |

Read tier 3 per strategy (circle, gate, resonator, battery use it); pooled it will look flat.

### Round 2: bisect (2-3 steps per knob, at most 2 knobs)

For each knob whose x2 and /2 land on different sides of the band (one too hard, the other in
band or too easy), bisect the factor geometrically between the last too-hard and the last
not-too-hard value: step 1 at their geometric mean (between x1 and x0.5: x0.71; between x1 and
x2: x1.41), step 2 at the geometric mean of the new pair, stop at step 3 or when a step lands in
band. Room costs round to $10, start gold to $50. Arm names: `lt225_<knob>_<factor x100>`, e.g.
`lt225_cost_71` (each room x0.71: 40/60/40/60, 90, 70/70/70, 110/110/110/130),
`lt225_t2_71`, `lt225_shrine_71` ($90), `lt225_gold_141` ($400).
If x2 and /2 are both too hard (the smoke hints this for whole costs: /2 reached 15.0 against
the anchor's 16.5), the next step halves again (`lt225_cost_d4`: 20/20/20/20, 30, 30/30/30, 40/40/40/50,
rounded to $10, min $20) instead of bisecting; if /4 is still too hard, stop and report "costs alone
cannot close the gap" (§2 last paragraph).
Knob priority: whole costs or the one tier that moved M1/M2 most; then the Shrine. Start gold
only if no cost value reaches the band (owner chose $300).
Then one combined arm `lt225_pick` with the chosen values together (knobs interact through
gold), plus its per-strategy M2. A knob with x2 and /2 both inside the noise (|dM1| < 0.5 and
M2 within 3/20) is not bisected; it is reported as "insensitive, keep today's number".

## 4. Time

Smoke (§5): 16 arms x 10 strategies x 2 seeds = 320 runs, `--jobs=4`: real 1573 s, user 5224 s,
sys 110 s, i.e. about 16 CPU-s per run and an effective parallelism of 3.3 (user/real) on a
machine whose load rose from 4 to 60 during the run (other processes; `lt225_shrine_x2`'s
jobs show user/real 0.49, i.e. waiting for CPU, not slow). LT-216 S20 at load ~5: 12 CPU-s per
run, ~870 s real per arm.

Estimate at 20 seeds (200 runs per arm), `--jobs=4`: **~15-17 min real per arm** (200 x 16 s /
3.3; ~11 min on a quiet machine).

| round | arms | estimate |
|---|---|---|
| 1a | 10 | ~2.5-2.8 h |
| 1b (per tier, conditional) | 6 | ~1.5-1.7 h |
| 2 (bisect + `lt225_pick`) | up to 6 | up to ~1.7 h |

Lab timeout per job (one variant x one strategy) is 120 + 60 x seeds = 1320 s at 20 seeds,
against ~320 CPU-s of work per job: safe at normal load, but LT-218 lost 15 of 40 jobs at load
60-100. The measure slice records `uptime` before and after, re-runs a timed-out job alone, and
never reads a short cell as a result.

Measure slice rules: one background script per round (fail-fast, one wakeup), `--jobs=4` on this
8-core machine if the 1-minute load is below 8 at start, else 3; `/usr/bin/time -p` on the whole
run. Rounds 1a and 1b may go into one script (1b's condition is checked inside it from 1a's
report) to keep within two long-run wakeups.

## 5. Smoke (this slice)

Commit: branch `feat/LT-225-rooms-balance-pass` off `release-0.33.0` (d775c29), Godot
4.7.2.stable. `godot --headless --import`, then `balance.py baseline rooms_v1 <16 lt225 arms>
--check`: all valid. Then the 16 `lt225_*` arms, `--seeds=2 --jobs=4`, all 10 strategies: exit
0, no timeouts, every job wrote its RUN lines; rooms arms carry the `rooms` table. `uptime`
before: load 4.21 13.17 14.11; after: 10.87 62.62 63.06.

Two seeds are not a result (noise about +-1 wave pooled); the numbers only show the arms load
and move in the expected directions. Wave reached, pooled mean (rooms table; `lt225_ref300` from
the waves table, survived + 1):

| arm | wave reached | arm | wave reached |
|---|---|---|---|
| `lt225_ref300` | 16.5 | `lt225_gold_x2` / `_d2` | 14.8 / 14.3 |
| `lt225_rooms` | 13.9 | `lt225_shrine_x2` / `_d2` | 13.6 / 13.8 |
| `lt225_cost_x2` / `_d2` | 13.1 / 15.0 | `lt225_shrine_free` / `_never` | 14.9 / 14.2 |
| `lt225_t1_x2` / `_d2` | 13.8 / 13.8 | `lt225_t2_x2` / `_d2` | 14.6 / 14.2 |
| `lt225_t3_x2` / `_d2` | 13.9 / 14.1 | | |

Early ok (survived waves 1-9) 20/20 in every arm; no loss before wave 13. Losses 20/20 and HP
left 0 everywhere, as expected. What the smoke already hints at, for the measure slice to confirm
or refute at 20 seeds:

- With the same $300, rooms cost about 2.6 waves (16.5 -> 13.9), so `lt225_rooms` is "too hard"
  by §2; the gap between `baseline` ($1000, 16.8) and `lt225_ref300` ($300, 16.5) is small, so
  it is the rooms, not the start gold.
- All costs /2 recovers about 1 wave and is the only knob so far with a clear move; the
  per-tier and Shrine-price arms are within two-seed noise of `lt225_rooms`.
- `lt225_shrine_never` (14.2) is not worse than `lt225_rooms` (13.9): at today's price, saving
  for the Shrine from day 3 may cost the bot about what the luck returns.
- Own towers stay rare in every arm (each specialist tower < 0.6 builds per run pooled); only
  `branch:rifleman.a` (Marksman) rises with cheaper rooms or more gold (0.8 -> 4+). M2 may well
  end as "costs are not the lever" (§2).

## 6. Owner questions

### Q1. Ship rooms in the real game now?

**What it is.** Today rooms exist only in the tests and in the lab: in the game you can play,
all 10 towers are open from the start and you begin with $1000. LT-211 decided that the shipped
game opens only the rifleman and the rest through rooms bought by day, with $300 at the start.
Switching that on means adding the rooms table to the game data (`data/rooms.json`) and the
Initiates people kind (the crew of the Summoning Circle; without it the game refuses to load
with "unknown crew kind"), setting start gold to $300, and moving the many game tests that build
non-rifleman towers on the real data to test-only data (LT-211 §8: 86 test files load the data).

- **(a) (Recommended) A separate task in this batch, after LT-225's numbers are picked.**
  Benefit: the game ships the prices you chose, not today's guesses; LT-225 stays a lab task
  with no game change; the test move (likely the biggest part) gets its own design and review.
  Risk: one more task in the batch; for this release's playtest the game still plays without
  rooms unless that task lands too.
- **(b) Inside LT-225, with today's prices.** Benefit: you can play rooms this release.
  Risk: LT-225 grows from "run the lab" into a code and test change; shipped prices are the
  untuned ones (bots reach wave ~14 instead of ~17 with them), and they change again right after.
- **(c) Not this release.** Benefit: nothing changes for players. Risk: the room screen and the
  bot work stay invisible for another release, and lab numbers age as other balance moves.

### Q2. Should the day have a timer (40 s) or last until you press "Call night"?

**What it is.** Now the day lasts 40 seconds; calling the night early gives more "luck" (rare
relics drop more often: up to x1.8 if you call at once). LT-211 decided the shipped game has no
day timer: the day lasts as long as you want, and luck x1.8 comes only from the Shrine room
($80 Sigil room + $120 Shrine). The data still says 40, and with 40 the Shrine does nothing
at all (luck is computed from the timer whenever a timer exists). The lab runs LT-225 with no
timer, as decided.

- **(a) (Recommended) No timer (`build_phase_seconds` 0) when rooms ship, in the same task.**
  Benefit: matches your decision and makes the Shrine worth buying; the player can plan the
  base screen without a clock. Risk: without rooms, no timer means luck 1.0 for everyone
  (fewer rare relics, less gold) - so it must switch together with rooms, not before.
- **(b) Keep 40 s.** Benefit: today's pace and "light the lamp early" choice stay. Risk: the
  Shrine is a dead room ($200 for nothing but Elder Sign's room), contradicting LT-211 §6.
- **(c) Keep a timer but let the Shrine raise the cap (e.g. x2.2 with it).** Benefit: both
  ideas live. Risk: a new rule not in the design, needs its own lab arm.

### Q3. Pin the Watch gallery to the top floor on the base screen?

**What it is.** LT-211 says the Watch gallery (the room that opens the Marksman upgrade) is
always drawn at the top of the lighthouse, under the lamp, while other floor rooms fill from the
bottom. Today the base screen stacks every floor room bottom-up in build order, so the gallery
can end up on floor 1. Drawing it on top needs a field in the room data (e.g. `"pin": "top"`),
because a test guard (G19) forbids naming room ids inside the screen code. It changes only the
picture, not the game's numbers.

- **(a) (Recommended) Add the data field in the "ship rooms" task (Q1a).** Benefit: the
  picture matches the design the first time players see rooms; a small change next to the
  data file it lives in. Risk: a little more scope in that task.
- **(b) Later, with LT-217's cut-away art (LT-211 task 8).** Benefit: the art decides the floor
  layout once. Risk: players see the gallery at the bottom until then.
- **(c) Drop the rule.** Benefit: nothing to build. Risk: the "gallery under the lamp" image of
  LT-211 is lost; floors read as plain slots.

## 7. Owner decisions (2026-12-18)

- Arm list and plan: "Утверждаю (Recommended)" (round 1b stays conditional).
- Q1: "Отдельной задачей в этом батче (Recommended)": shipping rooms is a new task in 0.33.0
  after LT-225's numbers are picked.
- Q2: "Убрать вместе с комнатами (Recommended)": `build_phase_seconds` 0 in the same task that
  ships rooms.
- Q3: "В задаче «комнаты в игру» (Recommended)": the Watch gallery top-floor data field goes into
  the ship-rooms task.
