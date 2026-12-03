# LT-182: Bot and lab for map v2 (exposure scoring, barricade policy, map variant)

LT-168 §6.1 I13. Sources: LT-18 §5 (barricades), §8 (`exposure`), §10 (bots row); LT-168 §4.3,
§4.4; LT-176 (barricade sim); LT-172 (field routes). Out of scope: two-front lab metrics (LT-196),
flood wave-2 measure (LT-183), a rift-site scorer term (LT-168 §4.3: none in the first cut).

Acceptance: the bot scores exposure and builds barricades by policy; the lab runs a map variant;
every existing variant's RUN lines and the golden digests stay byte-identical.

## 1. Exposure score (tower placement)

Today `Placement.best_cell` scores a buildable cell `b` for tower `id` as the number of cells of
`planned_route_cells()` (the union of the next wave's routes, each cell once) with
`min_range <= grid.distance(b, p) <= range_cells` (L1 stats), plus `CAST_WEIGHT * cast_term`.

New score, per LT-18 §8 summed over the next wave's routes:

```
exposure(b, r)  = #{ p in r.cells : min_range <= grid.distance(b, p) <= range_cells }
score(b)        = sum over r in planned_routes() of exposure(b, r)  +  CAST_WEIGHT * cast_term
```

- Routes come from `planned_routes()` (ids in route_ids order, cells start ... L). A trunk shared
  by k routes counts k times: a tower on the shared trunk sees every group (fixes the union's
  under-weighting of convergence chokepoints).
- Range is the tower's own L1 range and min_range, not LT-18's reference `R` (`R` is for the
  map metric). `grid.distance` is the centre distance in the world frame on both grids, the same
  ball as `ChokepointMetric._within`.
- Two-front: `planned_routes()` holds only the next wave's side, so the bot builds for that side
  with no side logic (LT-168 §4.3).
- **v1 identity:** a v1 map has one route (`main` = `map.path`); the sum has one term equal to
  today's union count, same list, same sort, same tie order. Barricades never stand with the
  policy off, so the plan never changes either.
- Cache: `ROUTE_CELLS_KEY` holds the routes it scored (`[[id, cells], ...]` from
  `planned_routes()`), compared by value; any re-plan (wave, barricade build/repair/remove)
  with other routes empties the cache.

## 2. Barricade policy (bot, day only)

Off unless the strategy table's tunable `barricade_max > 0` (optional tunable, default 0, like
`crew_reserve`). Runs in `act()` by day, once per day, after the board has `build_first` towers,
before the purchase loop (Q2). No-op when `sim.barricades_on()` is false (golden data has no
`barricades.json`).

Order inside `day_barricades(sim)`:

1. **Repair:** every standing barricade with `hp < max_hp`, in snapshot id order, while
   `repair_barricade(id)` is OK (pro rata cost; a refusal stops repairs for the day).
2. **Build** (at most one per day), while live barricades `< min(barricade_max, sim cap)`:
   - Candidates: cells of `planned_route_cells()` in that order (route_ids order, then walking
     order start ... L) with `can_build_barricade(c) == OK` (channel, not entry/L, not in floor,
     free, gold, cap).
   - `cover(c)` = acting real towers (not posts) `t` with
     `min_range <= grid.distance(t.cell, c) <= t.stats.range_cells` (current level stats): how
     many guns fire on enemies stalled at the barricade.
   - Pick the max `cover(c)` with `cover(c) >= barricade_min_cover` (optional tunable, default
     2); ties keep the first candidate (farthest from L along the first route).
   - Record `E_before = route_fire(sim)`, issue `build_barricade(c)`.
3. **Revert check (the only remove):** the build re-plans. If `planned_routes()` changed (the
   enemies detour) and `route_fire(sim) < E_before`, issue `remove_barricade(id)` the same day
   (`same_day_refund_ratio` 1.0: gold-neutral) and build nothing more that day. A breach (route
   unchanged) or a detour that keeps or raises fire is kept.
   - `route_fire(sim)` = sum over acting real towers `t` and planned routes `r` of
     `exposure(t.cell, r)` with `t`'s current range: tower-cells of fire the next wave walks.
4. Never removed otherwise (refund 0.7 x HP fraction is a loss; an idle-side barricade on a
   two-front map is reused later) (Q3).

Night: nothing (all three commands are day only). Flood: ignored by the policy (LT-183 measures).

Metrics: none added to RUN lines (new keys would break byte identity). The generic tallies
(LT-139) already carry `events.BARRICADE_BUILT/REPAIRED/REMOVED/BROKEN` and `event_deltas`
`GOLD_CHANGED:barricade|barricade_repair|barricade_remove`; the lab's events table shows them.

## 3. Lab: map variant

New optional variant key `"files"`: data file name -> a file under `tools/balance/maps/`,
copied over the `data/` copy **before** `patch` is applied (patch then edits the replaced file).

```json
{
  "description": "LT-182: generated one-front v2 map, small preset seed <s>, policy on",
  "files": { "map.json": "small_s<s>.map.json", "waves.json": "small_s<s>.waves.json" },
  "bot": { "tunables": { "barricade_max": 3 } }
}
```

- Validation in `load_variant`: an object of str -> str; keys must be files in `data/`; values
  are paths relative to `tools/balance/maps/`, must exist and stay inside it (no `..`), must be
  valid JSON. Errors name the variant, like patch errors. Exit 2.
- The bot needs no new flag: the lab already passes `--data=<materialized dir>`.
- Waves on a v2 map: a group without `route` goes to `route_ids[0]` (`entry_1`), so a variant
  that wants all entries used ships its own `waves.json` with `route: "entry_<i>"` per group
  (Q4). The exporter (below) writes one.
- Exporter `tools/mapgen/export_map.gd` (SceneTree script, `-- --preset small|large|two_front
  --seed N --out <dir>`): `MapGenerator` on the preset at seed N, writes
  `<name>.map.json` = `{"version": 2, width, height, grid, rows}` (`GenMap.to_map_dict()` minus
  `two_front`, which `MapDef.FIELDS` does not accept yet) and `<name>.waves.json` = `data/waves.json`
  with each group's `route` set to `entry_<(gi mod entries) + 1>` (Q5).
- One shipped map variant: `variants/lt182_v2_small.json` + its two map files, seed chosen by the
  code slice from the first seed whose map passes `ChokepointMetric.evaluate` (state it).
- **Existing variants identical:** no existing variant has `files`; `materialize` copies `data/`
  exactly as before when `files` is absent; the policy is off with the shipped table; v1
  exposure equals today's score (§1). Verified by RUN-line diff of `baseline` (20 seeds, all
  strategies) before/after and the golden replay test.
- `strategies.json`: add `"barricade_max": 0, "barricade_min_cover": 2` to `tunables` explicitly
  (the `crew_reserve` precedent), so a variant's `bot` patch may set them without a
  `BOT_OPTIONAL_KEYS` change. Values equal the defaults, so behaviour is unchanged.

## 4. Edit map

Change:

| File | Lines | Symbol | Change |
|---|---|---|---|
| `tools/bot/bot_placement.gd` | 7-11 | `ROUTE_CELLS_KEY` doc | key holds routes, not union cells |
| `tools/bot/bot_placement.gd` | 14-51 | `best_cell` | score = §1 sum via new `exposure()`; cache key from `planned_routes()` |
| `tools/bot/bot_placement.gd` | new | `static func exposure(grid, b, cells, rng, min_rng) -> int` | §1 count |
| `tools/bot/bot_placement.gd` | new | `static func barricade_cell(sim, min_cover) -> Vector2i`, `cover()`, `route_fire(sim) -> int` | §2 build pick and revert measure |
| `tools/bot/bot_strategies.gd` | 15-22 | fields | `barricades_built`/`barricades_reverted` counters (not in RUN lines; tests read them) |
| `tools/bot/bot_strategies.gd` | 56-107 | `act` | call `day_barricades(sim)` once before `while true` (line 67) when `tower_count >= build_first` |
| `tools/bot/bot_strategies.gd` | new after 184 | `func day_barricades(sim)` | §2 repair, build, revert |
| `tools/bot/strategy_table.gd` | 20, 36-45 | `OPTIONAL_TUNABLES`, vars | `barricade_max` 0, `barricade_min_cover` 2 |
| `tools/bot/strategies.json` | 2-9 | `tunables` | the two keys at their defaults |
| `sim/view/sim_driver.gd` | after 92 | forwarders | `planned_routes()`, `barricades_on()`, `can_build_barricade(cell)` via `_reader` (SimReader 162-190, 250 already has them) |
| `tools/bot_runs.gd` | 1-86 | header doc | exposure score and barricade policy paragraph; no code change |
| `tools/balance/balance.py` | 33-38 | consts | `MAPS = os.path.join(HERE, "maps")`; `"files"` in `VARIANT_KEYS` |
| `tools/balance/balance.py` | 153-179 | `load_variant` | validate `files`, return it (default `{}`) |
| `tools/balance/balance.py` | 182-199 | `materialize` | copy `files` over the `data/` copies before the patch loop |
| `tools/balance/README.md` | 42-81 | "Add a variant" | `files` key, maps dir, exporter |
| `tools/mapgen/export_map.gd` | new | | §3 exporter |
| `tools/balance/maps/`, `variants/lt182_v2_small.json` | new | | §3 shipped map variant |

Read for context (do not change): `Simulation.planned_routes` / `planned_route_cells` /
`_replan_after` (`sim/core/simulation.gd` 698-723, 822-828); `BarricadeSystem.can_build_barricade`
/ `repair_cost` / `remove_refund` (`sim/core/systems/barricade_system.gd` 75-130);
`RouteSystem.used_ids` (`route_system.gd` 68-78) and group route default (`plan_next`, ~44);
`ChokepointMetric.exposure` / `_within` (`sim/mapgen/chokepoint_metric.gd` 243-303);
`GenMap.to_map_dict` (`sim/mapgen/gen_map.gd` 117-124); `MapDef.FIELDS` (`sim/defs/map_def.gd` 23);
`BarricadeRecord` (`sim/view/barricade_record.gd`); `SimSnapshot.barricades` (12) and
`barricade_cap` (32); `tests/golden_runs.gd` 328 (`strategies()`); `tools/balance/tests/test_balance.py`
`MaterializeTest` (185), `LoadVariantTest` (235), `BotPatchTest` (287); `tests/barricade_test_base.gd`
(v2 test maps with barricades).

## 5. Behaviours for the tests slice

1. One-route map: `best_cell` returns today's cell for every tower id (pinned against the union rule) — `Placement.best_cell`.
2. Two routes sharing a trunk: a trunk cell scores per route (k times), beats an equal single-route cell — `Placement.best_cell` / `exposure`.
3. `exposure` excludes cells inside `min_range` and beyond `range_cells` — `Placement.exposure`.
4. A barricade build that re-plans routes empties the score cache; the next `best_cell` reads the new routes — `Placement.best_cell`.
5. Shipped table: `barricade_max` 0, a full bot run issues no `*_barricade` command — `day_barricades`.
6. Policy on: one barricade per day at most, never above `min(barricade_max, cap)` — `day_barricades`.
7. Build pick is the max-cover candidate; below `barricade_min_cover` nothing is built — `Placement.barricade_cell`.
8. Damaged barricade is repaired the next day before any build — `day_barricades`.
9. Detour that lowers `route_fire` is removed the same day, gold unchanged — `day_barricades`.
10. Breach (route unchanged) or a fire-raising detour is kept — `day_barricades`.
11. Barricades off (`barricades_on` false): no command, no error — `day_barricades`.
12. Lab: `files` replaces the data file; patch applies on top of the replaced file — `balance.materialize`.
13. Lab: bad `files` (unknown data file, missing map file, `..`, non-JSON) exits 2 naming the variant — `balance.load_variant`.
14. Lab: a variant without `files` materializes byte-identical to today — `balance.materialize`.
15. Exporter: output parses with `ConfigLoader` (v2, every entry reaches L); groups cycle entry routes — `export_map.gd`.
16. Golden digests unchanged — `tests/golden_replay_test.gd` (existing).

## 6. Candidate controls (revert the code, the named test must fail)

1. `best_cell` back to `planned_route_cells()` union — behaviour 2 fails.
2. Cache key back to union cells, on a fixture where a barricade switches between two routes with equal union — behaviour 4 fails.
3. `OPTIONAL_TUNABLES["barricade_max"]` default 3 (and strategies.json 3) — behaviour 5 fails.
4. Drop the repair step — behaviour 8 fails.
5. Drop the revert `remove_barricade` — behaviour 9 fails.
6. Ignore `barricade_min_cover` — behaviour 7 fails.
7. `materialize` ignores `files` — behaviour 12 fails.
8. Apply `files` after the patch loop — behaviour 12 (patch-on-top half) fails.

Byte identity is checked by verify as a measurement, not a control: `baseline` 20 seeds x all
strategies, RUN lines diffed against `main` (`git worktree` of `release-0.22.0` base).

## 7. Open questions for the owner

- **Q1 Route weight in the score.** (a) Each planned route weight 1, shared trunk counts per
  route (Recommended: no wave read, v1 identical; risk: a route with one group counts as much as
  one with ten). (b) Weight by the next wave's enemy count per route (closer to real fire time;
  risk: more code, reads waves config per day). (c) Keep the union (today; risk: undervalues the
  convergence chokepoint).
- **Q2 Barricade gold priority.** (a) After `build_first` towers, before upgrades, one per day
  (Recommended: the 40 g stall gets built at all; risk: slows tower growth a little). (b) Only
  gold left after the purchase loop (risk: the bot saves for its next purchase, so it almost
  never builds). (c) A barricade item inside strategy rows (risk: per-strategy tuning, more
  schema).
- **Q3 Remove policy.** (a) Only the same-day revert of a fire-lowering detour (Recommended:
  gold-neutral, no loss). (b) Also remove barricades off the next wave's routes to free the cap
  (risk: 30 % loss each time, churn on two-front maps). (c) Never remove (risk: a bad detour
  stays all run).
- **Q4 Map variant mechanism.** (a) `files` key copying whole data files from
  `tools/balance/maps/` before the patch (Recommended: covers map, waves with routes, and
  LT-183's flood blocks; risk: a copied waves file drifts from `data/waves.json`). (b) Add
  `route` and `flood` to `OPTIONAL_KEYS` plus a map-only replace (risk: the map shape still
  needs a replace; two mechanisms). (c) A bot `--map=` flag (risk: waves cannot follow).
- **Q5 Which map LT-182 ships.** (a) Exporter + one generated small one-front map, groups cycling
  entries (Recommended: proves the path end to end; two-front stays LT-196). (b) Only a
  hand-written v2 fixture (risk: not a generator map, I14 still needs the exporter). (c) No map,
  exporter only (risk: acceptance "lab can run a map variant" is shown only in tests).
