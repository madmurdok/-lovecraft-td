# LT-172: Field routes in the game (FieldRouteProvider over RouteField)

Spec: LT-168 §6.1 I3 and §4.1; LT-18 §3, §3.1 (a), §4, §10, §13. Base: release-0.20.0.

## 0. What already exists (LT-109, LT-170)

- `RouteProvider` (`sim/grid/route_provider.gd`): `ids()`, `cells(id, extra_cost)`; pure.
  `FixedRouteProvider` serves a v1 map (`{"main": path}`).
- `RouteSystem` (`sim/core/systems/route_system.gd`) is the one writer of `state.route_next`
  (planned by `Simulation.on_build_start`, called first in `WaveDirector._begin_build`, before
  `BUILD_STARTED`) and `state.route_now` (`freeze()` from `Simulation.on_wave_start`, after
  `wave_index += 1`, before `WAVE_STARTED`). `RoutePlan` = `{wave, group_routes, cells}`, a
  value replaced whole. **Plan at dawn / freeze at wave start is already wired**; LT-172 only
  changes where the cells come from on a v2 map and announces the plan.
- `SpawnSystem._route_for` builds a `SimRoute` from `route_now.cells[id]`, cached per id while
  the cells are equal; enemies keep their own `e.route`.
- `MapDef` v2 (LT-170): `entries` in ascending `grid.index`, `route_ids = entry_1..entry_k`,
  connectivity checked (every entry reaches L), `path`/`routes` empty, `route_provider()` still
  returns a `FixedRouteProvider` over the empty `routes` -> a v2 spawn gets no cells today.
- `RouteField` (`sim/mapgen/route_field.gd`): reverse Dijkstra from L, integer costs, heap key
  `cost * n + index`, next hop = first neighbour (pinned `neighbours()` order) with
  `cost[nb] + enter(nb) == cost[cell]`. Built only from a `GenMap`. The generator's metric uses it
  as "the game's tie rule" (`map_generator.gd:1697`).

## 1. FieldRouteProvider and where the field lives

Block rules (architecture guard G17, `sim_layout_test`): `sim/grid` may name nothing,
`sim/defs` may name `sim/kernel`, `sim/grid`; `sim/mapgen` may name `sim/kernel`, `sim/grid`.
So `MapDef` cannot name `RouteField` (mapgen), and a provider in `sim/grid` cannot either.

**Decision: move the Dijkstra core down into `sim/grid`, keep one implementation.**

- New `WalkField` (`sim/grid/walk_field.gd`, `extends RefCounted`): the body of today's
  `RouteField` with the map input replaced by plain data:
  `static func over(grid, goal, walk: PackedByteArray, step: int, extra_cost := PackedInt64Array()) -> WalkField`.
  Members `grid, goal, cost, UNREACHED`, `cost_at`, `reaches`, `next_hop`, `route`, the heap.
  `_enter_cost(i) = _step + (extra_cost[i] if not extra_cost.is_empty() else 0)`. `step` is a
  parameter because `sim/grid` may not name `SimTime`.
- `RouteField extends WalkField`: keeps `build(m: GenMap, blocked)` (walk mask from
  `m.is_walkable`, blocked cells zeroed, `step = SimTime.UNITS_PER_CELL`), `cells_at` and
  `UNREACHED`. Every mapgen caller and test keeps its API; same algorithm, so the same costs.
- New `FieldRouteProvider extends RouteProvider` (`sim/grid/field_route_provider.gd`):
  `_init(grid, goal, walk, starts: Array[Vector2i], route_ids: PackedStringArray, step: int)`.
  `ids()` = `route_ids`; `cells(id, extra)` = `WalkField.over(..., extra).route(starts[i])` for
  `id == route_ids[i]`, empty for an unknown id.
- `RouteProvider` gains `all_cells(extra_cost) -> Dictionary[String, Array]` (default: loop
  `cells` over `ids()`); `FieldRouteProvider` overrides it with **one** field for all ids
  (LT-18 §3 "one field per plan"). `RouteSystem._plan` calls `all_cells`.
- `MapDef.route_provider()`: `version == 1` -> `FixedRouteProvider` (unchanged);
  `version == 2` -> `FieldRouteProvider(grid, lighthouse, walk mask (_kinds == PATH: `#`, `S`,
  `L`; ROCK/SEA/ISLAND off), entries, route_ids, SimTime.UNITS_PER_CELL)`.
- Per-entry ids: unchanged from LT-170, `route_ids[i] = "entry_<i+1>"` starts at `entries[i]`
  (ascending `grid.index`). Every entry reaches L (MapDef checks it), so no route is empty.
  Two-front `land_*`/`sea_*` ids (LT-168 §4.1) are a later task; they only rename ids.
- `extra_cost` stays empty in LT-172 (no barricades yet; I7 fills it). Heap keys stay far
  below 2^63 with breach weights (cells x 30000 x weights x n ~ 1e12).
- `map.routes` / `map.path` stay empty on v2 (the provider is the one source; LT-171 tests pin
  them empty). `SpawnSystem._route_cells`' no-RouteSystem fallback (bare-system tests) asks a
  provider built once from `_config.map.route_provider()` instead of `map.routes`, so a bare
  v2 spawn gets field cells too; on v1 the result is the same cells.

## 2. Plan at dawn, freeze at wave start

- Unchanged flow: `_begin_build` -> `on_build_start(n)` -> `RouteSystem.plan_next(n)` builds
  `route_next` from `all_cells(empty)`; `start_wave` -> `on_wave_start` -> `freeze()`
  (`route_now = route_next`). Spawns read `route_now` only, so routes are frozen for the wave.
- State: nothing new; `RoutePlan.cells` now holds field cells on v2.
- "Re-plan on every day change" (LT-18 §3.1 a) needs a change source; the only one is a
  barricade (I7). I7 adds the re-plan call (same `plan_next(wave_index + 1)`), not LT-172.
- Determinism: integer costs, `(cost, grid.index)` heap order, pinned neighbour order; no
  floats in the field, **no RNG draw** (the `ROUTE` stream stays undrawn; `"any"` stays rejected
  by `GameConfig._check_routes`, see Q1). Snapshot: nothing new (view work is I5).

## 3. planned_routes() and ROUTE_PLANNED

- `Simulation.planned_routes() -> Array[Dictionary]`: one `{"id": String, "cells":
  Array[Vector2i]}` per route id the next wave's groups use (`state.route_next.group_routes`;
  the default `route_ids[0]` when it names none), in `route_ids` order, cells start ... L,
  **copies** (the plan stays immutable). The used-id rule moves into a private
  `_planned_ids()` shared with `planned_route_cells()`, whose output stays identical (bots
  and golden bot runs read it). No `SimReader` forward in LT-172 (the view consumer is I5,
  which adds it with the `ui_context_test` lists).
- `SimEvent.Type.ROUTE_PLANNED`, appended **last** to the enum; id 0, data
  `{"wave": int, "routes": Array[String]}` (the ids `planned_routes()` returns, same order).
  Emitted by `RouteSystem.plan_next` through `_ctx.emit`, after `route_next` is set, so in the
  same tick and before `BUILD_STARTED`. Readers re-query `planned_routes()` for cells (lean
  payload, no Vector2i arrays in traces). No reader in LT-172: add it to
  `UNCONSUMED_OK` (architecture guard G6b) until I5's route layer consumes it.
- Golden: every drained event is hashed (`GoldenRuns.event_line`), so an emission on a v1 run
  would change the digests. **Emit only when `_config.map.version >= 2`** (a flag set once in
  `RouteSystem._init`). The golden config's map has no `version` (v1).

## 4. Golden safety (v1 maps and tests/golden_* stay byte-identical)

1. v1 provider unchanged: `MapDef.route_provider()` returns the same `FixedRouteProvider`;
   its inherited `all_cells` returns the same cells per id as the old `_plan` loop.
2. No `ROUTE_PLANNED` on v1 (gate above); event lines use type **names**, so appending an enum
   value moves no hashed text (`event_line`, `trace_event_line` use `Type.keys()[type]`).
3. No RNG draw added; `dumped_streams` and stream states unchanged.
4. `planned_route_cells()` output unchanged (same ids, same order, same dedup).
5. `RouteField` -> `WalkField` touches mapgen only (golden runs never call it); the mapgen
   tests that pin field costs and generator digests (`two_front_layout_test`,
   `map_generator_test`, `chokepoint_metric_test`) must pass unchanged.
6. Ties on a v2 map never matter to golden (no v2 golden run). On a one-path map every cell has
   exactly one cheaper walkable neighbour, so the field route is `path` whatever the order.

## 5. Edit map (code slice)

Change / add:

| File | Lines | Change |
|---|---|---|
| `sim/grid/walk_field.gd` (+ `.uid` from Godot import) | new | `WalkField`: `over(...)`, `cost_at`, `reaches`, `next_hop`, `route`, `_enter_cost` with `extra_cost`, heap (moved from `route_field.gd` 9-148) |
| `sim/mapgen/route_field.gd` | 1-148 | `extends WalkField`; keep `build(m, blocked)` (walk mask, `step = SimTime.UNITS_PER_CELL`), `cells_at`; drop moved code |
| `sim/grid/field_route_provider.gd` (+ `.uid`) | new | `FieldRouteProvider`: `_init`, `ids`, `cells`, `all_cells` |
| `sim/grid/route_provider.gd` | 9-18 | add `all_cells(extra_cost)` default; header comment names FieldRouteProvider |
| `sim/defs/map_def.gd` | 1-17, 213-217 | header; `route_provider()` picks by `version`; helper building the walk mask from `_kinds` |
| `sim/core/systems/route_system.gd` | 1-50 | header ("emits ROUTE_PLANNED on v2"); `_announce` flag in `_init`; `_plan` uses `all_cells`; `plan_next` emits after setting `route_next` |
| `sim/core/systems/spawn_system.gd` | 156-161 (+ a member near 14-21) | fallback through a provider built once instead of `map.routes` |
| `sim/core/simulation.gd` | 643-680 | comment of `on_build_start`; add `planned_routes()`, `_planned_ids()`; `planned_route_cells()` uses `_planned_ids()` |
| `sim/api/sim_event.gd` | 29-34 | append `ROUTE_PLANNED` last, with its payload comment |
| `sim/core/wave_director.gd` | 17-19 | comment: "Neither draws nor emits" -> on_build_start emits ROUTE_PLANNED on v2 maps |
| `tests/architecture_guard_test.gd` | 796 | `UNCONSUMED_OK` += `ROUTE_PLANNED` |
| `tests/sim_layout_test.gd` | 18-22, 68 | `HOMES` += `WalkField`, `FieldRouteProvider` (GRID); size 12 -> 14 |

Read for context only: `sim/mapgen/gen_map.gd` `is_walkable` (95), `sim/defs/map_def.gd`
`_read_entries` (123-145), `sim/core/route_plan.gd`, `sim/core/systems/sim_context.gd` `emit`
(37-40), `sim/core/wave_director.gd` `start_wave` (88-103), `_begin_build` (116-122),
`tests/golden_runs.gd` `event_line` (137-138), `tests/map_def_test.gd` `_v1_state` (237-241).
Do not change: `sim/config.gd` (`"any"` stays rejected), `sim/view/*`, `scenes/*`, fixtures.

## 6. Behaviours for LT-173 (tests)

1. FieldRouteProvider on a v1 map (ids `[main]`, start `spawn`) returns exactly `map.path` (square and hex fixtures).
2. A v1 `MapDef.route_provider()` is still a FixedRouteProvider; `_v1_state` dump unchanged.
3. v2 with k entries: ids `entry_1..k` follow ascending `grid.index`; each route starts at its entry, ends at L, steps are neighbours, step count = `cells_at(entry)`.
4. Tie (two equal branches): the route takes the first cheaper neighbour in `neighbours()` order; three builds give the same cells.
5. `extra_cost` on a branch cell larger than the detour switches the route; an equal total keeps the tie choice.
6. `all_cells(extra)` equals `cells(id, extra)` for every id, both providers.
7. RouteField costs on mapgen fixtures unchanged (existing mapgen tests pass; no regen).
8. v2 run: `route_next` holds field cells after build start; `route_now` changes only at wave start; a walker's `e.route` follows its group's planned cells.
9. v2: one `ROUTE_PLANNED` per build start, `{wave, routes}`, same tick and before `BUILD_STARTED`.
10. v1 (golden config): zero `ROUTE_PLANNED` events in a full run (control: drop the version gate).
11. `planned_routes()` returns used ids in `route_ids` order as copies (mutating the result leaves `route_next` alone); `planned_route_cells()` equals its flattened, de-duplicated cells.
12. v2 run draws nothing from the `ROUTE` stream (state equals a fresh generator).
13. Bare SpawnSystem (no RouteSystem) on a v2 map spawns on the field route of `entry_1`.
14. Golden replay and trace tests pass with no regen.

## 7. Open questions for the owner

- **Q1 `"any"` entry draw** (LT-18 §4.1: drawn at dawn on the `ROUTE` stream). Recommended:
  **a later task**, not LT-172 (not in I3's acceptance; keeps RNG untouched here). Risk: until
  then a v2 group without `"route"` always comes from `entry_1`, so a multi-entry map needs
  explicit routes in `waves.json`; no v2 map ships before I15, so nothing playable is affected.
- **Q2 v2 `map.routes`/`map.path`**: recommended **keep empty**, the provider is the one source
  (a zero-cost copy in `MapDef` would go stale once barricades re-weight the field). Risk: any
  future reader of `map.routes` on v2 sees nothing; today the only reader is the SpawnSystem
  fallback, fixed in §1.

Not a question, noted for LT-179 (flood): MapDef accepts channel components not connected to L;
the field leaves them `UNREACHED`, so a flood spawn there gets an empty route and must be
filtered or placed only on reached cells.
