# LT-204: the bot values both fronts (look-ahead placement on two-front maps)

Design note (LT-204/S1), docs only. Branch `feat/LT-204-bot-two-fronts` off
`feat/LT-196-lab-two-front` (a09dbd1). Feeds LT-197 (LT-168 §4.4 sweeps: the side table vs an
all-sea control).

**Problem (LT-196/S3 review).** `Placement.best_cell` scores a cell only against the next
wave's routes (`planned_routes()`, LT-182 §1). On a two-front map those are one side's routes,
and the rock spine (text column 28 on `two_front_s1`) makes a cell next to `L` see only that
side's last few route cells, so it loses to cells deep in that side's field. Review probe
(10 strategies x seed 1000): 50 towers, all 4-15 hex steps from `L`, although 18 buildable cells
lie within 3 of `L`. The lab's centre-kill share (LT-196 §1.1) reads 0, so LT-197 cannot test
§4.4's main risk (centre dominance: towers near `L` serve both fronts and never idle).

**Acceptance.** On a two-front map the bot's placement values the waves after the next one
too; on every one-front map (v1 and v2) the bot plays byte-identically to today.

**Facts the design leans on (read).**

- `state.route_next` is a `RoutePlan` (`sim/core/route_plan.gd`): `wave` (1-based, the wave it
  is for), `group_routes` (resolved route id per group) and `cells` = **every** route id's cells
  (`RouteSystem._plan` 70-79 calls `provider.all_cells(extra)` with the barricade weight). So the
  other side's routes, with today's barricades, already exist in the plan; only the next wave's
  ids are handed out (`Simulation.planned_routes` 729-739 filters by `_planned_ids` 756).
- The group -> route rule lives in `RouteSystem.plan_next` 42-63 (explicit `route`, else the
  wave side's ids round-robin `side_ids[gi % k]`, else `ids[0]`); `used_ids` 82 turns group
  routes into the planned ids.
- `route_next.wave`: in BUILD the coming wave (`WaveDirector._begin_build` 121 plans
  `wave_index + 1`); in WAVE (night) the wave being fought (it stays until the next dawn). A
  barricade command re-plans `wave_index + 1` (`Simulation._replan_after`).
- The spine splits the field: a land barricade never changes a sea route and vice versa
  (LT-168 §4.1), but it does change later same-side waves' routes (same field).
- The bot never sells or moves a tower (`tools/bot_runs.gd` header: "No sells"). Builds are
  day-only (`act`); night posts (LT-32) also call `best_cell` (`night_posts`, `post_tower`), and
  the shipped table has `crew_reserve` 0, so no lab variant deploys posts.
- Score cache: `score_cache[ROUTE_CELLS_KEY]` holds what the scores were made for, compared by
  value; a mismatch empties it (`best_cell` 23-26).
- `two_front_s1.waves.json` side table (LT-168 §2.3 auto): L S S L L S L S S S;
  `two_front_s1_allsea.waves.json`: every wave S, no rifts.
- Strategy tunables: `StrategyTable.OPTIONAL_TUNABLES` (`strategy_table.gd` 24) take a default
  when the file omits them; a lab variant sets one through its `bot` patch (LT-112, e.g.
  `lt182_v2_small`: `"bot": {"tunables": {"barricade_max": 3}}`).
- `SimReader`'s method list is pinned (`tests/ui_context_test.gd` 144, `READER_QUERIES_*`).

## 1. Scoring rule on two-front maps

### 1.1 Options

**(B) Look-ahead over the side table (recommended).** Score a cell against the next `K` waves,
each wave's own routes, the weight halving per wave of distance:

```
R_j        = the routes wave (n + j) would use, cells from today's plan      (n = route_next.wave)
             R_0 = planned_routes() exactly; waves past the last one are skipped
score_K(b) = sum over j in 0..K-1 of 2^(K-1-j) * sum over r in R_j of exposure(b, r)
best       = argmax over free cells of score_K(b) + 2^(K-1) * CAST_WEIGHT * cast_term(b)
```

`K` = new tunable `front_lookahead` (shipped 3: weights 4/2/1). A cell next to `L` sees the tail
of both sides' routes and collects from every wave; a cell deep in one side's field scores only
on that side's waves. On the all-sea control every `R_j` is a sea route set, so the control's
bot stays a sea builder (no towers wasted on a land side that never attacks).
Benefit: the bot builds for the waves that will actually come, in the order they come; the
side table and the all-sea control are scored by the same rule, so LT-197's comparison measures
the map, not a bot belief (probe §3: all-sea control unchanged, centre share 0% -> 14%). Risk: the bot reads the whole fixed side table, while the game only
telegraphs the next wave's side (HUD marker, LT-168 §2.2): the bot is a player who knows the
table (a returning player does; a first-time player does not). One more sim query
(§1.3) and one tunable.

**(A) Both sides, equal weight, every wave.** `score(b) = sum over every route id of the map of
exposure(b, r)` (the next side's planned routes plus all of the other side's routes).
Benefit: simplest; uses no future-wave knowledge. Risk: on the all-sea control the bot still
values the land side, builds towers that never fire and handicaps the control by a bot belief,
which biases exactly the comparison LT-197 runs; it also ignores which side comes next, so the
first wave (land) can be under-defended by towers placed for the sea.

**(C) Next side plus a weighted other side.** `score(b) = 100 * e_next(b) + w * e_other(b)`,
`w` a tunable percent (0 = today), `e_other` zeroed when the other side has no remaining wave.
Benefit: one lab-sweepable knob (double/halve around 100). Risk: the knob is a bot belief, not a
game parameter: LT-197's centre share would move with `w`, so the lab measures the bot, and the
"no remaining wave" zeroing is a cut-down (B) anyway.

### 1.2 Recommended rule, exactly

- `best_cell(cfg, sim, id, score_cache, lookahead := 1)`. `lookahead` is the caller's `K`;
  default 1 so every caller that passes nothing (tests, `night_posts`) keeps today's rule.
- **Branch:** `if not cfg.map.two_front or lookahead <= 1:` the function body is today's,
  unchanged (same key `route_key(sim)`, same list, same `CAST_WEIGHT` term). Only otherwise:
- `terms := Placement.lookahead_terms(sim, lookahead)` = `[[weight, routes], ...]` for
  `j = 0..K-1`, `weight = 1 << (K-1-j)`, `routes = sim.upcoming_routes(j)` as `[[id, cells]...]`
  (the `route_key` shape); a `j` whose `upcoming_routes(j)` is empty is left out.
- Cache key: `ROUTE_CELLS_KEY` holds `[K, terms]` (value compare). So a barricade that changes a
  later wave's route (other side, or same side later), a new wave, or another `K` empties it.
- Cached score per cell: `sum of weight * exposure(b, r)` over the terms; kept when `> 0`; same
  sort (desc, stable, row-major ties).
- Pick: `sc = e[0] + (1 << (K-1)) * CAST_WEIGHT * cast_term(...)`, strict `>`: the cast term
  keeps its worth relative to the next wave's exposure (at `K = 1` the formula is today's).
- `act` passes `table.front_lookahead`; `night_posts` passes nothing (posts fight the wave on the
  map now and are gone by day: next-wave rule).
- Integers throughout (weights are powers of 2), no float ties.

### 1.3 Sim query `upcoming_routes(ahead)`

`Simulation.upcoming_routes(ahead: int) -> Array[Dictionary]`: the routes wave
`route_next.wave + ahead` would use, `{"id", "cells"}` each, in `route_ids` order, cells copied
from `state.route_next.cells` (today's field and barricade weight). Empty when that wave is
`< 1` or past `waves.size()` (not the `ids[0]` default `plan_next` uses for an unknown wave).
`upcoming_routes(0) == planned_routes()` in BUILD and WAVE.

- Group -> route ids: `RouteSystem.group_routes(config, wave) -> PackedStringArray`, a pure
  static extracted from `plan_next` 43-58 (`plan_next` then calls it; its output is unchanged),
  then `used_ids` on a throw-away `RoutePlan` with those `group_routes`.
- Pure: no draw, no event, no state write. Forwarded by `SimReader` and `SimDriver` (the bot
  reaches the sim only through `SimDriver`, LT-147).
- Why not compute it in the bot: the bot would copy `plan_next`'s round-robin rule and read
  barricade-free routes from its own provider; a copy drifts, and with barricades on it scores
  routes the enemies do not walk.

### 1.4 Interactions

- **Strategies** (`bot_strategies.gd`, `strategies.json`, `strategy_table.gd`): the build order
  is untouched; only where each build lands changes. One optional tunable
  `front_lookahead` (`OPTIONAL_TUNABLES`, default 3, integer >= 1; 0 is a parse error like
  `ticks_per_wave`), written into `strategies.json` at 3. A variant changes it by its `bot`
  patch.
- **Barricades (LT-182 §2):** unchanged. `barricade_cell` and `route_fire` stay on the next
  wave's routes: a barricade is a day decision for the coming wave, and the revert check asks
  whether *that* wave walks less fire. The new rule only sees barricades through the plan cells
  (a kept detour re-plans; the cache key catches it). Shipped `barricade_max` 0, and the
  two-front variants keep it off (LT-196 D5).
- **Selling/moving:** the bot does neither; none added. A tower placed for the next side stays;
  that is the point of valuing later waves.
- **Upgrades** (`next_upgrade`): cheapest-first over all towers, no placement term; unchanged.
- **Rifts (LT-168 §4.3):** still no rift-site term (out of scope; §4.3's "covers a rift site"
  stays a later addition if the lit share stays near 0).

## 2. Gate: one-front maps and existing variants byte-identical

How the code guarantees it:

1. **One-front maps never enter the new path.** The branch condition reads `cfg.map.two_front`
   (false on every v1 map and on `small_s1`, `lt182_v2_small`'s one-front v2 map) before the
   tunable, so the shipped `front_lookahead` 3 has no effect there; the else-branch is today's
   body verbatim (no reordered statement, same cache key shape `route_key(sim)`).
2. **`upcoming_routes` is never called on that path** and is pure; the `plan_next` extraction
   returns the same `group_routes` (existing `tests/route_plan_v2_test.gd`,
   `tests/two_front_waves_test.gd` and the golden replays pin it). No draw on any stream, no new
   event, so golden digests (`tests/golden_runs.gd`, v1 data) cannot move.
3. **No new RUN key**, no harness change: `tools/bot_runs.gd` is touched only in its header doc.
4. **Night posts** keep `lookahead` 1 on every map.

Which variants change, on purpose: the two two-front variants of LT-196 (`lt196_two_front`,
`lt196_two_front_allsea`; not on `main`, not yet measured by LT-197) get the new placement by
default (owner Q2 decides whether that is the default or an opt-in).

**Measured by verify (not a control):** RUN lines, base (a09dbd1) vs task, 2 seeds x all
strategies, for `baseline` and `lt182_v2_small`: identical. Plus `K = 1` on two-front:
`lt196_two_front` with `"bot": {"tunables": {"front_lookahead": 1}}` on the task branch vs
`lt196_two_front` on the base: identical (the branch condition `lookahead <= 1`).

## 3. Probe: where towers land on `two_front_s1`

Headless, `-- --data=<copy of data/ with the variant's map.json and waves.json>`, 10 strategies
x seeds 1000-1004, 5 arms on `lt196_two_front` and 3 on `lt196_two_front_allsea`. The rule was a
temporary patch of `best_cell` selected by an env var (reverted; the branch holds no code).
Script and logs: `/private/tmp/claude-502/-Users-Valentin-Taiurskii-Projects-ClaudeProjects-lovecraft-td/91fe335a-3786-4910-9fff-ecc475906fdb/scratchpad/LT-204/` (`probe.gd`, `run_probe.sh`, `probe_summary.txt`; scratch, may be cleared). "Steps" =
`grid.steps(cell, L)`; "share" = LT-196's pooled centre kills / tower kills (R = 3 from `L`).
Machine: load 44-76 at the start (`uptime`), each arm 230-456 s real at user 196-300 s.

| Arm | Rule | Builds | Within 3 of L | Centre share | Wave reached | Steps histogram |
|---|---|---|---|---|---|---|
| side table | today (next wave only) | 246 | 0 (0%) | 0% | 2.60 | 4:5 5:5 6:31 7:56 8:85 9:44 14:5 15:15 |
| side table | (C) w = 50 | 246 | 45 (18%) | 14% | 2.62 | 3:45 4:15 5:5 6:5 7:80 8:57 9:24 10:5 14:5 20:5 |
| side table | (A) = (C) w = 100 | 252 | 76 (30%) | 64% | 3.14 | 2:20 3:56 4:5 5:1 6:15 7:110 8:45 |
| side table | (C) w = 200 | 250 | 5 (2%) | 0% | 2.80 | 3:5 4:5 6:40 7:95 8:64 9:1 10:30 11:10 |
| side table | **(B) K = 3** | 246 | 45 (18%) | 14% | 2.66 | 3:45 4:10 5:5 6:36 7:95 8:41 9:4 16:10 |
| all-sea | today | 307 | 0 (0%) | 0% | 6.04 | 6:62 7:80 8:66 10:59 11:37 12:3 |
| all-sea | (A) | 245 | 75 (31%) | 57% | 3.24 | 2:20 3:55 4:5 6:15 7:105 8:45 |
| all-sea | **(B) K = 3** | 308 | 0 (0%) | 0% | 6.06 | 6:60 7:87 8:77 10:44 11:37 12:3 |

Reading (sanity check, not the measure):

- (B) moves the first build of every strategy but madness next to `L` (steps 3); the rest stay
  in the next side's field. Centre share goes 0% -> 14%, so LT-197's metric now moves.
- (A) builds 30% of towers next to `L` and wins more waves on the side table (2.60 -> 3.14), but
  on the all-sea control it drops wave reached from 6.04 to 3.24: towers on a land side that
  never attacks. That is the control bias of §1.1 (A), measured.
- (B) on the all-sea control plays as today (6.04 vs 6.06; the small change: later sea waves
  use other sea routes than the next one).
- (C) is not monotonic in `w`: at 200 the other side wins outright and towers go deep into it
  (0% centre). A `w` sweep would measure the bot's belief, not the map.
- Caveat for LT-197: on `two_front_s1` every strategy builds about 5 towers (the first dawn) and
  loses at wave 2-3 (madness and occult excepted), so every two-front number rests on the first
  few placements; the all-sea control reaches wave 6.

## 4. Edit map

Change:

| File | Lines | Symbol | Change |
|---|---|---|---|
| `sim/core/systems/route_system.gd` | 37-63 | `plan_next` | body 43-58 moves into new `static func group_routes(config: GameConfig, wave: int) -> PackedStringArray`; `plan_next` calls it (doc comment moves with it) |
| `sim/core/simulation.gd` | after 739 | new `func upcoming_routes(ahead: int) -> Array[Dictionary]` | §1.3; reads `state.route_next.wave`, `RouteSystem.group_routes`, `used_ids`, copies cells as `planned_routes` does |
| `sim/view/sim_reader.gd` | after 252 | new forward `upcoming_routes(ahead)` | `_ask.call(&"upcoming_routes", [ahead])` |
| `sim/view/sim_driver.gd` | after 97 | new forward `upcoming_routes(ahead)` | `_reader.upcoming_routes(ahead)` |
| `tools/bot/bot_placement.gd` | 9-13 | `ROUTE_CELLS_KEY` doc | two-front key `[K, terms]` |
| `tools/bot/bot_placement.gd` | 16-52 | `best_cell` | `lookahead := 1` param; §1.2 branch; today's body as the else-path |
| `tools/bot/bot_placement.gd` | new after 61 | `static func lookahead_terms(sim: SimDriver, k: int) -> Array` | `[[1 << (k-1-j), routes_j], ...]`, empty `j` left out |
| `tools/bot/bot_strategies.gd` | 106 | `act` | `Placement.best_cell(cfg, sim, id, score_cache, table.front_lookahead)` |
| `tools/bot/strategy_table.gd` | 17-25, after 54 | `OPTIONAL_TUNABLES`, `var front_lookahead := 3` | default 3; `_read_tunables` 155-165: reject `< 1` (as `ticks_per_wave`, 163) |
| `tools/bot/strategies.json` | 2-11 | `tunables` | `"front_lookahead": 3` |
| `tools/bot_runs.gd` | 28-32 | header doc | one sentence: two-front look-ahead, `front_lookahead` |
| `tools/balance/README.md` | bot tunables part | doc | `front_lookahead` and how a variant sets it |
| `docs/design/LT-168-two-front-map.md` | §4.3 | doc | "builds for the next wave's side" -> LT-204 look-ahead |

Read for context (do not change): `Simulation.planned_routes` / `planned_route_cells` /
`_planned_ids` (`simulation.gd` 729-758) and `_replan_after` (~850); `RouteSystem._plan` 70-79,
`used_ids` 82-93; `RoutePlan` (`route_plan.gd`); `MapDef.side_route_ids` / `route_side`
(`map_def.gd` 339-358); `WaveDirector._begin_build` (`wave_director.gd` 119-125);
`Placement.exposure` 67-73, `cast_term` 127-145, `route_key` 57-61, `barricade_cell` 94-104,
`route_fire` 110-119; `Strategies.night_posts` 167-180 (keeps the default), `day_barricades`
203-231; `tests/bot_exposure_test.gd` (oracles `_union_score`, `_route_sum`, fixture TWO);
`tests/two_front_waves_test.gd` (fixture TWO, 9 x 5 two-front); `tests/ui_context_test.gd`
21-31, 144-162 (reader pin).

Lookups the edit map relied on (g-mesh does not index GDScript; grep, one symbol at a time):
`best_cell` (callers: `bot_strategies.gd` 106, 174; tests `bot_exposure_test.gd`),
`planned_routes` (sim, reader, driver, `route_layer.gd`, bot, tests), `route_key`
(`bot_placement.gd`, `bot_strategies.gd` 219/224), `route_next` / `plan_next`
(`route_system.gd`, `simulation.gd` 659/855, `wave_director.gd` 121), `get_script_method_list`
(reader pin in `ui_context_test.gd`), `OPTIONAL_TUNABLES` (`strategy_table.gd` only),
`text_of` / `steps` (`hex_grid.gd`: cells are axial).

## 5. Behaviours for the tests slice

One line each: behaviour - implementing function - control (revert the code, the test must fail).

1. One-front map (v2, two routes used by alternating waves): `best_cell` with `lookahead` 3 equals `lookahead` 1 for every tower id - `best_cell` branch - control: drop `not cfg.map.two_front or` from the condition.
2. Two-front fixture, `lookahead` 3: every cached score equals the oracle `4*e(R_0) + 2*e(R_1) + 1*e(R_2)` - `best_cell` / `lookahead_terms` - control: all weights 1.
3. Two-front fixture, side table L S S, a cell between both sides' tails beats a deeper land cell that wins at `lookahead` 1 - `best_cell` - control: `lookahead_terms` returns only `j = 0`.
4. Last wave (and the one before it): terms past `waves.size()` are left out; `upcoming_routes(j)` is `[]` there - `Simulation.upcoming_routes` - control: fall back to `ids[0]` like `plan_next`.
5. `upcoming_routes(0) == planned_routes()` in BUILD and in WAVE; `upcoming_routes(1)` names the next-but-one wave's side ids in `route_ids` order - `Simulation.upcoming_routes` - control: base the wave on `state.wave_index + 1` instead of `route_next.wave` (fails in WAVE).
6. A barricade on the other side's route (re-plan, next wave's routes unchanged) empties the cache and the next `best_cell` scores the new later-wave routes - `best_cell` cache key - control: key on `route_key(sim)` only.
7. The cast term is scaled by `2^(K-1)`: a fixture where one shadow caster flips the pick at `K = 1` flips it the same way at `K = 3` - `best_cell` pick - control: unscaled `CAST_WEIGHT`.
8. Night posts keep the next-wave rule (two-front, `crew_reserve` > 0): the deploy cell equals `best_cell(..., 1)` - `Strategies.night_posts` - control: pass `table.front_lookahead`.
9. Table: `front_lookahead` absent -> 3; `0`, `-1`, `1.5`, `"3"` -> parse error naming the key; the shipped file holds 3 - `StrategyTable._read_tunables` - control: default 1.
10. `RouteSystem.group_routes` returns what `plan_next` planned before for every wave of the two-front and v1 fixtures (existing route tests stay green) - `RouteSystem.group_routes` - no control (refactor; covered by existing tests).
11. `SimReader` pin lists `upcoming_routes` (`READER_QUERIES_LT204`) - `SimReader.upcoming_routes` - no control (pin).
12. Golden replays unchanged - `tests/golden_replay_test.gd` (existing) - no control.

Controls for verify: 1, 2, 3, 4, 5, 6, 8, 9 (eight; 7 optional if a shadow fixture is cheap).
Byte identity (§2) is a measurement in verify, not a control.

## 6. Open questions for the owner

Plain words first: the bot places each tower on the free cell that "sees" the most enemy path.
Today it looks only at the next wave's path. On the two-front map the next wave comes from one
side only, so the bot never builds near the lighthouse, where one tower could cover both sides.
The lab then cannot tell whether "build in the centre" is too strong, which is what LT-197 is
meant to check.

**Q1. How should the bot value the other front?**

- (a) **Look ahead over the wave table (Recommended).** The bot scores a cell against the next 3
  waves, the nearer wave counting more (4/2/1). Benefit: it builds for the waves that will really
  come; the all-sea control keeps playing as today, so LT-197 compares maps, not bot beliefs.
  Risk: the bot knows the whole side table, while a first-time player only sees the next wave's
  side; one new read-only sim query.
- (b) **Always count both sides equally.** Benefit: simplest, no future knowledge, the most centre
  building (30% of towers, centre share 64% in the probe). Risk: on the all-sea control the bot
  wastes towers on the land side (wave reached 6.0 -> 3.2), so the side-table vs control
  comparison would measure the bot's mistake.
- (c) **Next side plus a weight for the other side, a lab knob.** Benefit: sweepable. Risk: the
  result depends on the knob and is not even monotonic (weight 100: 64% centre share, 200: 0%),
  so LT-197 would measure the bot, not the map.

**Q2. Should the new placement be on by default for two-front maps?**

- (a) **On by default (Recommended).** Benefit: every two-front variant, LT-197's sweeps included,
  gets it without remembering a flag; one-front maps are untouched by construction. Risk: the two
  LT-196 variants' numbers change (they are not on `main` and not yet used by LT-197); the old
  behaviour stays one line away (`"bot": {"tunables": {"front_lookahead": 1}}`).
- (b) **Off by default, variants opt in.** Benefit: every existing variant, two-front included,
  keeps byte-identical runs. Risk: every LT-197 variant must carry the patch, and a forgotten
  one silently measures the old bot (the reason LT-196 rejected a flag for its metrics).

**Q3. How many waves ahead should the bot look?**

- (a) **3 waves, weights 4/2/1 (Recommended).** Benefit: the next wave still dominates (the first
  wave is not left undefended), yet a side coming twice soon pulls towers toward the centre.
  Risk: one number chosen by reasoning; LT-197 can double/halve it (6 / 1 = today's bot).
- (b) **2 waves (2/1).** Benefit: closest to what the game shows (the next wave) plus one. Risk:
  weaker pull to the centre; with the table L S S a land wave sees only one sea wave.
- (c) **All remaining waves, equal weight.** Benefit: plans for the whole game. Risk: late waves
  (the last three are all sea here) pull early towers away from the first land waves.

## 7. Owner decisions (2026-12-04)

- Q1: "B: на 3 волны вперёд (Recommended)": look-ahead over the side table (§1.2).
- Q2: "Включено по умолчанию (Recommended)": on by default on two-front maps.
- Q3: "3 волны, 4/2/1 (Recommended)": `front_lookahead` = 3.
- Note: "Утверждаю (Recommended)", including the read-only sim query `upcoming_routes` (§1.3).
