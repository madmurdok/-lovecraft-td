# LT-209: one "within radius" rule on hex

Design slice LT-209/S1. Base: `release-0.27.0`.

## 1. Problem

Two code paths check whether something is within a tower's radius, and on the hex grid
they give different answers for cells whose centre sits exactly on the radius:

- **A, `grid.distance(a, b) <= r`**: `HexGrid.distance` computes the centre distance from
  the axial *deltas* in 64-bit floats, then takes `sqrt`. The bot (`Placement.exposure`,
  `Placement.cover`) and several test oracles use it.
- **B, `LightRules.covers(grid, cell, r, p)`**: `|p - grid.centre(cell)|² <= r²`. The two
  centres are *absolute* `Vector2`s, which are float32, so `cell.y * sqrt(3)/2` is rounded
  differently on each row. The sim uses it for light and shadow casters, auras, the board's
  "lit by" overlay and the bot's `cast_term`. **Tower targeting uses the same formula**:
  `CombatSystem.enemies_near` computes `dx² + dy² <= r²` against `grid.centre(cell)`, and
  `TowerRules.in_dead_zone` uses `< min²`.

So the sim's tower range and the sim's light already use one formula (B). The split is
**bot and test oracles (A) against the sim (B)**. Also, B is not stable at the edge: whether a
boundary cell counts depends on its row.

There is a third, exact form: `ChokepointMetric._within` (mapgen, LT-130/S20) works from
integer deltas, `4d² = (2dq + dr)² + 3dr²`, so it has no rounding at all. It is the reference
("C") below.

Mathematically A, B and C describe the same disc: Euclidean centre distance, boundary
included (LT-70 §2.1, the `enemies_in_range` doc comment "boundary included",
`light_rules_test` "exactly 3" -> true). They differ only through rounding.

## 2. Measurement (probe, real code)

A throwaway headless GDScript probe (`HexGrid`, `LightRules.covers`, `TowerRules.in_dead_zone`,
`ChokepointMetric.within`, run in this worktree, then deleted) took every pair (tower cell =
buildable `.`, target = buildable or path) on the three shipped hex maps, for every `range`
and `min_range` in `data/towers.json` (ranges 2.5, 3, 3.5, 4, 4.5, 5, 7, 8; min_range 2).

The acceptance case, `(3,4) -> (3,7)`, radius 3: `distance = 3.00000000000000000`,
**A = in, B = out, C = in**.

Disagreeing pairs per map ("boundary" = pairs exactly on the radius, by C):

| map | r | boundary | A vs C | B vs C (all: C in, B out) |
|---|---|---|---|---|
| spit_01 (shipped, = data/map.json) | 3 | 1309 | 0 | 527 |
| | 4 | 1229 | 0 | 534 |
| | 5 | 1149 | 0 | 382 |
| | 7 | 2838 | 0 | 1247 |
| | 8 | 871 | 0 | 189 |
| | min 2 (dead zone) | 1318 | 871 (A says "too close") | 172 (B says "too close") |
| two_front_s1 | 3 / 4 / 5 / 7 / 8 | 1651 / 1542 / 1438 / 3581 / 1151 | 0 | 637 / 732 / 482 / 1491 / 233 |
| | min 2 | 1713 | 1126 | 208 |
| small_s1 | 3 / 4 / 5 / 7 / 8 | 671 / 636 / 556 / 1362 / 428 | 0 | 298 / 299 / 226 / 715 / 116 |
| | min 2 | 699 | 461 | 140 |

Radii 2.5, 3.5 and 4.5 have no boundary pairs on hex (`4r²` = 25, 49, 81 is never
`u² + 3v²` with `u ≡ v mod 2`), so 0 everywhere.

Which way they disagree:

- **Range / light radius**: A is always right. B drops some boundary cells (about 40%,
  depending on the row) and never adds one. Today the sim misses ~40% of the exact-edge
  ring: light and auras do not reach those cells, and a tower does not fire at an enemy
  standing exactly on such a centre. The bot counts those cells as covered.
- **Dead zone (min_range 2, Coast battery and its branches)**: here A is wrong too. `sqrt`
  of the boundary value lands just below 2.0, so the bot treats every exact-distance-2 cell
  as "too close to fire at" (871 pairs on spit_01). B gets 172 of them wrong in the same
  direction.
- Square grid: centres are `x + 0.5`, exact in float32, and `d²` is an integer, so A = B = C
  (no disagreement). That is why all golden runs agree with each other.

## 3. Recommendation

**The canonical rule is the exact Euclidean disc of cell centres, boundary included.** It
is what every doc comment already promises, what the drawn ring shows (a circle of radius r
around the tower centre), what mapgen's C1/C9 metric uses, and what square maps do today.
Hex distance in steps (`HexGrid.steps`) is not an option: it would change every tower's
footprint from a disc to a hexagon, which is a real redesign.

How to make B exact without giving up points (enemy positions are continuous `Vector2`):
add a **grid-specific slack** to the one squared-distance test.

- For two hex cell centres `4d²` and `4r²` are integers when r is a multiple of 0.5 (all
  shipped radii). So a pair that is not on the boundary is at least `0.25` away from `r²`.
- The float32 error of `d²` from absolute centres is at most about `2·(|dx|+|dy|)·ulp`:
  coordinates up to ~66 give an ulp of 7.6e-6, so at r = 8 the error is <= ~2.5e-4.
- **Slack `1/64` (0.015625, exact in binary)** sits far above the error and far below the
  gap: every cell-centre pair is decided exactly as C decides it.
- For a moving enemy the disc grows by at most `slack / (2r)`, i.e. 0.0026 cells at r = 3,
  which no one can see.
- **Square slack is 0.0**: square answers stay bit-identical, so the golden digests do not
  move.

Risk: a future radius that is not a multiple of 0.5 (say 2.3) has a smaller gap, but 1/64
is still safe for any `4r²` whose distance from an integer is above 1/16. Validating
`range`/`min_range` as multiples of 0.5 in `TowerDef` is optional and outside LT-209.

### API (where the one rule lives)

The bot (`tools`) may not name `sim/rules` (G17, LT-147 owner decision B) but may name
`sim/grid`, and `sim/grid` names nothing. So the rule lives on **`GridTopology`**:

```gdscript
## LT-209: the one "within radius" test: |p - c|² <= r² + slack, boundary inclusive.
func within(c: Vector2, r: float, p: Vector2) -> bool
## Strictly inside (dead zone): |p - c|² < r² - slack.
func strictly_within(c: Vector2, r: float, p: Vector2) -> bool
## Float32 slack of centre-to-centre squared distances: square 0.0, hex 1.0 / 64.0.
func radius_slack() -> float      # base returns 0.0; HexGrid overrides
```

Both compute in 64-bit (`float(p.x) - c.x`), as `in_cast_radius` does today. Cell-to-cell
callers pass `grid.centre(a)` and `grid.centre(b)`. `grid.distance` stays for lengths (route
lengths, `sim_route.gd:25`) and gets a doc line saying it is not the radius test.

`ChokepointMetric._within` is already exact and agrees with the new rule. Leave it alone
(mapgen, not in the acceptance).

## 4. Edit map (mechanical code slice, sonnet)

Line numbers are from `release-0.27.0`.

| # | file:line | today | change |
|---|---|---|---|
| 1 | `sim/grid/grid_topology.gd` (after `distance`, l.26) | — | add `within`, `strictly_within`, virtual `radius_slack()` returning 0.0 (API above); doc line on `distance`: "a length, not the radius test (LT-209)" |
| 2 | `sim/grid/hex_grid.gd` (after `distance`, l.48-52) | — | `func radius_slack() -> float: return 1.0 / 64.0` with the §3 bound in a comment |
| 3 | `sim/grid/square_grid.gd` | — | nothing (inherits 0.0) |
| 4 | `sim/rules/light_rules.gd:9-12` `in_cast_radius` | squared test, no grid | unchanged: a pure slack-0 point test, used only by the `Simulation.in_cast_radius` facade and tests. Doc line: "no grid slack; sim code uses `grid.within` (LT-209)" |
| 5 | `sim/rules/light_rules.gd:18-19` `covers` | `in_cast_radius(grid.centre(cell), r, p)` | `grid.within(grid.centre(cell), range_cells, p)`. Covers light_system.gd:337,351, combat_system.gd:190 (auras), simulation.gd:1161 -> SimDriver/SimReader `light_covers`, overlay_layer.gd:97 and bot `cast_term` (bot_placement.gd:216) at once |
| 6 | `sim/core/systems/combat_system.gd:70-82` `enemies_near` | own `dx²+dy² <= r2` | `_state.map.grid.within(centre, radius, p)`. Tower targeting (l.449 via `enemies_in_range`), fakes (l.95), blasts (l.313, 533) |
| 7 | `sim/rules/tower_rules.gd:197-202` `in_dead_zone(c, min, p)` | `< min²` | add a `grid: GridTopology` first parameter, body `min_range > 0.0 and grid.strictly_within(c, min_range, p)` |
| 8 | `sim/core/systems/combat_system.gd:477` | `TowerRules.in_dead_zone(c, ...)` | pass `_state.map.grid` |
| 9 | `tools/bot/bot_placement.gd:149-156` `exposure` | `d := grid.distance(b, p)`, `d <= rng and d >= min_rng` | `var cb := grid.centre(b)`, per p: `var cp := grid.centre(p)`; count when `grid.within(cb, rng, cp) and not (min_rng > 0.0 and grid.strictly_within(cb, min_rng, cp))`; doc comment l.146-148 updated |
| 10 | `tools/bot/bot_placement.gd:160-170` `cover` | `grid.distance(t.cell, cell)` | same test as #9, with `t.stats.range_cells` / `t.stats.min_range` (better: call a shared private `_reaches(grid, b, p, rng, min_rng)` used by #9 and #10) |
| 11 | `tests/tower_rules_test.gd:265-269` | `in_dead_zone(c, ...)` | pass a `SquareGrid` (the asserted values stay) |
| 12 | test oracles on `grid.distance`: `tests/bot_exposure_test.gd:57-64` `_count`, `tests/bot_barricade_policy_test.gd:79-80, 108-109`, `tests/bot_upgrade_test.gd:805-806` `_window_score`, `tests/sim_determinism_test.gd:29` | `grid.distance <= r` / `>= min` | `grid.within(grid.centre(c), hi, grid.centre(p)) and not strictly_within(..., lo, ...)` (the oracle copies the spec rule) |
| 13 | `tests/bot_upgrade_test.gd:1046` `_dist`, `:1055` `_covers` | — | `_covers` already uses `LightRules.covers` (fine after #5). Check where `_dist` feeds a radius comparison; switch those comparisons to `grid.within` |

Out of scope, reported only:
- `scenes/board/entity_layer.gd:551` `ward_alpha`: `p.distance_to(c) <= r` decides a
  cosmetic pulse from interpolated draw positions. It could use `grid.within`, but nothing
  depends on it.
- `tests/bot_barricade_policy_test.gd:237`, `tests/hex_grid_test.gd`, `square_grid_test.gd`,
  `sim_route_lookup_test.gd`: they test `distance` as a length. They stay.

Checked with grep (g-mesh indexes only Python here): every `LightRules.covers`,
`in_cast_radius`, `in_dead_zone`, `enemies_near`/`enemies_in_range`, `light_covers`,
`grid.distance`/`.distance(` and `range_cells` site under `sim/ scenes/ tools/ tests/`.

## 5. Tests to pin (tests slice) and controls

T1, `tests/hex_grid_test.gd` (or `light_rules_test.gd`), the acceptance edge case.
`HexGrid.new(10, 10)`, `a = (3,4)`, `b = (3,7)`:
- `grid.within(grid.centre(a), 3.0, grid.centre(b))` is true,
- `LightRules.covers(grid, a, 3.0, grid.centre(b))` is true (today false, measured),
- and `grid.distance(a, b) <= 3.0` agrees with both.
- One more line: `(3,4) -> (3,8)` (d = sqrt(13) > 3) is false for both (the slack does not
  leak).

T2, parity on hex: for every cell pair of `HexGrid.new(12, 12)` and every r in
{2, 2.5, 3, 3.5, 4, 5, 7, 8}, `grid.within(centre(a), r, centre(b))` ==
`ChokepointMetric.within(grid, a, b, r)` (the exact integer form), and
`grid.strictly_within(...)` == `u*u + 3*dr*dr < 4*r*r` (u = 2dq + dr) computed in the test.

T3, the bot and the sim agree on the dead zone. `Placement.exposure(grid, (4,2), [(4,4)], 7.0, 2.0)`
on a hex grid is 1 (exact distance 2 may be fired at: `in_dead_zone` is strict); today 0
(measured: A says "too close" for every `(q,r) -> (q,r+2)`).

T4 (optional), tower range in the sim: a `sim_combat_test` case on a hex map with one enemy
held at `centre((3,7))` and a rifleman (range 3) on `(3,4)`:
`enemies_in_range((3,4), 3.0)` contains it. Today it does not (same formula as B).

Controls (revert code, never the test):
- **C1**: `HexGrid.radius_slack()` returns `0.0` -> T1 `covers` assert and T2 fail (B = out,
  measured), and T4 fails.
- **C2**: `Placement.exposure` back to `grid.distance` -> T3 fails (A = 0, measured).
- **C3**: `combat_system.gd` `enemies_near` back to its own `<= r2` -> T4 fails (only if T4
  is written).

## 6. Goldens and balance

- **Golden digests and golden trace: expected unchanged.** Every golden run loads
  `tests/fixtures/golden_data`, whose `map.json` has no `"grid"` key, so it is a square map,
  and square slack is 0.0 (bit-identical arithmetic). If `golden_replay_test` or
  `golden_trace_test` moves, that is a finding, not a regen.
- **Hex runs will move a little**: the sim lights and auras now reach the ~40% of exact-edge
  cells they miss today, towers fire at enemies standing exactly on such a centre, and the
  bot's Coast battery scoring stops excluding distance-2 cells. Tests that assert exact
  outcomes of bot runs on shipped data (`bot_two_front_test`, `bot_exposure_test` l.149/195,
  `bot_upgrade_test`, `lighthouse_goal_set_test`, `lab_*`, `crew_bot_test`,
  `strategy_table_test`) are the likely ones to need new expected values. Verify runs them,
  and a changed number needs a stated reason.
- Balance lab: re-run `baseline` on spit_01 after the change and compare losses and wave
  reached. A small shift toward the player is expected (more coverage). No retuning in
  LT-209.

## 7. Owner question (the choice changes gameplay a little on hex maps)

**What the problem is.** Each tower has a radius, e.g. the Searchlight lights everything
within 3 cells and the Rifleman shoots within 3 cells. On the hex map, cells whose centre
is *exactly* 3 cells away are a coin toss today: depending on which row they are in, about
4 in 10 of them are left out (a rounding error in the computer's arithmetic, not a design
choice). On the shipped map that is 527 tower/cell pairs at radius 3. The bot that tests
balance assumes those cells *are* covered, so its picture of the board differs from the game.
Example: a Searchlight on one cell does not light a gun exactly 3 cells straight
"down-and-right" of it, while the same gun 3 cells straight to the right is lit.

**Option 1 (Recommended): the edge counts.** Every cell whose centre is exactly at the
radius is inside, on every row, for light, auras and shooting alike. This is what the
drawn ring shows and what the square map already does.
- Benefit: the rule is predictable ("range 3 reaches every cell up to and including 3
  away"), and the bot and game finally agree.
- Risk: towers on hex get slightly more reach (the edge ring is filled in). Balance runs on
  the hex maps may shift slightly in the player's favour. Golden replays (square map) do not
  change.

**Option 2: the edge never counts.** Cells exactly at the radius are always outside.
- Benefit: also predictable. Towers get slightly *less* reach than today (the ~6 in 10 edge
  cells that count now would stop counting), so the game gets a bit harder, never easier.
- Risk: it contradicts the drawn ring and the square map (where exactly 3 counts), and it
  needs the square rule changed too, which would move the golden replays.

**Option 3: leave the game as it is, only make the bot copy it.**
- Benefit: no gameplay change at all.
- Risk: the row-by-row coin toss stays in the game, players can see a gun on the ring that is
  lit in one direction but not another, and every new tool has to copy the float quirk.
