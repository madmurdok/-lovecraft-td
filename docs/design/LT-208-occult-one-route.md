# LT-208: occult bot does not spend when one route carries the whole wave (diagnosis)

Slice S1 (diagnosis only). Background: `docs/design/LT-184-test-migration.md` §3 B1.

## 1. Repro

Lab variants (kept, the later slices reuse them):

- `tools/balance/variants/lt208_one_route.json`: map `small_s1.map.json` (hex, 24x16),
  waves `tools/balance/maps/small_s1.flood_w2pick_noroute.waves.json` = the LT-184 waves
  (`small_s1.flood_w2pick.waves.json`) with every group's `route` key removed, so every group
  walks `entry_1`. Default bot (no `barricade_max`, as B1 measured).
- `tools/balance/variants/lt208_three_routes.json`: control, same map, the original
  `small_s1.flood_w2pick.waves.json` (groups on `entry_1..3`), default bot.

Command: `python3 tools/balance/balance.py lt208_one_route lt208_three_routes
--strategies=mundane,occult --seeds=3 --jobs=4` (2026-12-13 23:16, commit 0b5351a + the
variants; load 66 -> 318, user/real 0.35-0.43: the machine was overloaded, timings are not
comparable, RUN lines are deterministic and repeated byte for byte in §3).

| variant / strategy | seeds 1000, 1001, 1002 |
|---|---|
| one_route / occult | waves 1/1/1; towers `{rifleman: 1}`; gold at end 1020 each; `reserve_peak` 0; HP lost per wave [10, 10] |
| one_route / mundane | waves 6/6/6; towers 7 rifleman + 3 harpooner; gold at end 130/380/255 |
| three_routes / occult | waves 6/6/6; towers 3 rifleman + 2 elder_sign + 2 reader; `reserve_peak` 68 |
| three_routes / mundane | waves 8/9/8; towers 12/17/12 rifleman + 6/8/5 harpooner |

Same picture as B1 (occult stops after the first rifleman, 1 wave on every seed). Numbers
differ from B1 because `data/` changed since (starting gold now 1000, so 950 unspent at the
first call, not 320).

## 2. Root cause

`tools/bot/bot_strategies.gd:act` uses `cell.x < 0` as the test for "no free cell"
(line 136, also line 133). Placement returns `Vector2i(-1, -1)` for "none", but on a hex map
cells are axial `(q, r)` with `q = x - (y - (y & 1)) / 2` (`sim/grid/hex_grid.gd` header),
so every buildable cell in the left part of the lower rows has a **negative x** and is a real
cell. When `Placement.best_cell` picks such a cell, `act` reads it as "nothing to build" and
`break`s out of the purchase loop: no build, no later purchase, the bot calls the wave.

Traced with a throwaway `printerr` at the `break` (reverted), occult seed 1000 on
`lt208_one_route`, day 1 (tick 0, gold 950) and day 2 (tick 1350, gold 1020):

```
DBG break id=elder_sign cell=(-1, 9) gold=950 tick=0 cands=[[7, (3, 8)], [6, (2, 8)], [5, (-1, 9)], ...] routes=[["entry_1", 26]]
```

The rifleman stands on (3, 8); (2, 8) loses 3 points of cast term (an elder sign's shadow
next to a mundane tower), so the elder sign's best cell is (-1, 9): a valid buildable cell
that `act` drops. Every day the same pick, so the run ends with 1 tower.

Why one route only: with groups on `entry_1..3` the exposure sum over three routes puts the
best cells at x >= 0, so the bug never fires early. Why "mundane unaffected" was only
partly true: mundane hits the same bug later, once the x >= 0 cells near `entry_1` are taken
(one_route mundane ends with 10 towers and 130-380 gold unspent; fixed: 12-14 towers, see §3).

All sites with the wrong test (grep `\.x (<|>=) 0` in `tools/`, `sim/`, `scenes/`, `ui/`;
each by role):

| file:line | function | role | affected |
|---|---|---|---|
| `tools/bot/bot_strategies.gd:133` | `act` | "short side gave no cell, fall back to `best_cell`" | yes (two-front: a valid short-side cell with x < 0 is replaced by the general pick) |
| `tools/bot/bot_strategies.gd:136` | `act` | "no cell: stop buying" | **yes, the LT-208 cause** |
| `tools/bot/bot_strategies.gd:357` | `night_posts` | "no cell: stop deploying posts" | yes (only with crew on and `crew_reserve` > 0; shipped 0) |
| `tools/bot/bot_strategies.gd:399` | `day_barricades` | "no barricade cell: skip" | yes (only with `barricade_max` > 0; a route cell with x < 0 skips the day's barricade) |
| `sim/grid/hex_grid.gd:94`, `sim/grid/square_grid.gd:60` | `contains` | bounds of the text/offset coords | no (correct: tested on text coords / square) |
| `scenes/board/entity_layer.gd:354` | drawing | a float vector side | no |

The sentinel value itself is safe: `(-1, -1)` is never on the board (row y = -1 is outside on
square and hex), so the fix is the test, not the sentinel. `ui/` and `scenes/` compare with
`NO_CELL` / `NONE` / `OFF_BOARD` by equality (correct).

## 3. Control (throwaway patch, reverted)

Patch, in a throwaway worktree (removed afterwards; the branch has no code change): the four
`cell.x < 0` tests above -> `cell == Vector2i(-1, -1)`. Same 7 variants, mundane + occult,
3 seeds, before (unpatched) and after; RUN lines compared as whole JSON per seed.

| variant / strategy | before | after |
|---|---|---|
| lt208_one_route / occult | waves 1/1/1, 1 rifleman, 1020 gold left, reserve_peak 0, HP lost [10, 10] | waves 6/6/6, 3 rifleman + 2 elder_sign + 2 reader, gold left 60/300/235, reserve_peak 68, HP lost 0 in waves 1-6 |
| lt208_one_route / mundane | waves 6/6/6, 10 towers, gold left 130/380/255 | waves 7/6/7, 13/12/14 towers, gold left 30/85/5 |

The patch removes the stall: occult on one route now plays like the three-route control
(waves 6, same tower set). Before-arm RUN lines equal the §1 repro byte for byte.

## 4. Effect on the existing variants

Every other RUN line was identical before/after (24 of 24: 3 seeds x mundane, occult):
`baseline` (shipped `data/`, the hex two-front map), `lt182_v2_small`, `lt184_w2pick`
(barricade_max 3), `lt196_two_front`, `lt196_two_front_allsea`, `lt208_three_routes`.
So on these the bot never picked a negative-x cell for a build, post or barricade (their
best cells sit at x >= 0, or the runs end before the left cells are reached). Other
strategies (mixed, madness, ...) and the remaining variants were not run; the fix can only
change a run where some pick had x < 0, which before the fix stalled that run, so any
change there is a stall removed, not a new behaviour. Expect `lt184_w*` with
`barricade_max` and two-front variants with `short_side` to stay as they are unless a pick
there hits x < 0.

## 5. Edit map for the code slice

1. `tools/bot/bot_strategies.gd:act` (lines 133 and 136): "no cell" = `cell == NO_CELL`
   (a named const `NO_CELL := Vector2i(-1, -1)`, in `bot_placement.gd`, used by both files),
   not `cell.x < 0`.
2. `tools/bot/bot_strategies.gd:night_posts` (line 357): same.
3. `tools/bot/bot_strategies.gd:day_barricades` (line 399): same.
4. `tools/bot/bot_placement.gd:best_cell` (line 50), `_best_cell_terms` (line 110),
   `barricade_cell` (line 177): return `NO_CELL` instead of the literal; doc comments
   (lines 19, 78, 172) already say "(-1, -1)".
5. Re-grep `tools/` for `\.x < 0` / `\.x >= 0` after the edit: none left in the bot.

No sim, data or UI change.

## 6. Behaviours the tests must pin

- On a hex map whose best cell for the next build has x < 0, `act` builds there (the tower
  appears on that cell; gold drops by its price). Control: revert to `cell.x < 0`, the test
  fails (no build). A small fixture or the `lt208_one_route` data with a seed where the
  elder sign's pick is (-1, 9) after the first rifleman.
- With no free scoring cell (every candidate occupied), `act` still stops (no build, the
  wave is called): the sentinel path keeps working.
- Run level: occult on the `lt208_one_route` data survives more than 1 wave and builds
  more than 1 tower (today 6 waves, 7 towers; assert the direction, not the exact count).
- Optional, same rule: `day_barricades` builds on a route cell with x < 0 when it is the
  best one; `night_posts` deploys on a cell with x < 0 (crew on, reserve > 0).

## 7. Owner question

None: the fix changes only the test bot's purchase loop, not the game or its balance.
Note for the owner's lab reading: lab results on hex maps were not distorted on the
variants checked in §4 (identical RUN lines); only runs where the whole wave walks one
route (the shipped waves before the LT-184 route decision) were.
