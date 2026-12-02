# LT-176: Barricades in the sim

Spec: LT-168 §6.1 I7 (§5 owner decisions); LT-18 §3, §3.1 (a), §5, §6.1-6.2, §13 (Q1 plan by
day / freeze, Q3 (a) by day for money, Q4 cap 3 +1 per lighthouse level, repair by day pro rata,
breach per enemy type; Q8 fakes deal no damage); LT-172 (WalkField, FieldRouteProvider,
RouteSystem.plan_next). Base: release-0.21.0. View is LT-177, tests LT-178, flood LT-179.

## 1. Data, defs, state

**`data/barricades.json`** (new, optional file; absent = barricades off, GameConfig rule LT-100):

| Key | Type | Default | Meaning |
|---|---|---|---|
| `enabled` | bool | `true` | parsed and validated when false, but off (like crew.json) |
| `cost` | int >= 0 | 40 | build price (rifleman is 50) |
| `hp` | float > 0 | 100 | max HP of a fresh barricade |
| `weight_cells` | int >= 0 | 8 | route weight of a fresh barricade, in cells (LT-18 §3) |
| `water_weight_cells` | int >= 0 | 4 | flood weight of a fresh barricade, in cells (LT-18 §6.1; read by LT-179) |
| `max_count` | int >= 0 | 3 | live barricades allowed at lighthouse level L1 |
| `per_lighthouse_level` | int >= 0 | 1 | added per lighthouse level above L1 |
| `floor_cells` | int >= 0 | 6 | no barricade on a cell with base route cost < this (§6) |
| `breach` | object | `{"default": 1.0, "hybrid": 2.0, "shoggoth": 4.0}` | breach DPS = `leak_damage` x factor; `default` for any enemy id not listed |

Resulting breach DPS: cultist 1, deep_one 1, hybrid 2, shoggoth 20 (night_gaunt flies, never
breaches). A fresh barricade holds 8 cultists ~12.5 s, one shoggoth 5 s.
`breach` keys other than `default` must be enemy ids (`ctx["enemy_ids"]`), factor >= 0.

**Defs loader** `sim/defs/barricade_config.gd`, `class_name BarricadeConfig`, shaped like
`CrewConfig`: `FIELDS`, `static func parse(r, root, enemy_ids) -> BarricadeConfig`, members as
the table, `breach: Dictionary[String, float]`, `breach_default: float`, and
`func breach_dps(def: EnemyDef) -> float` (`def.leak_damage * breach.get(def.id, breach_default)`).
`GameConfig`: `const BARRICADES_FILE := "barricades.json"`, `var barricades: BarricadeConfig`
(null = off), `func barricades_on() -> bool` (non-null and enabled), row
`[BARRICADES_FILE, _parse_barricades, false]` appended **last** in `_sections()` (older files keep
their error order), `_parse_barricades` reads `ctx.get("enemy_ids", [])`.

**`SimBarricade`** (`sim/core/sim_barricade.gd`, `extends RefCounted`): `id: int` (from
`SimContext.next_id`, shared counter), `cell: Vector2i`, `hp: float`, `max_hp: float`,
`build_tick: int`, `built_today: bool` (LT-169 rule, cleared at dawn).
**`SimState`**: `barricades: Array[SimBarricade]` (id order), `barricade_at:
Dictionary[Vector2i, int]` (cell -> id). Writer: `core/systems/barricade_system.gd` only.

## 2. Commands (CommandTable.COMMANDS, after "deploy")

```
"build_barricade":  {"args": [TYPE_VECTOR2I], "can": &"can_build_barricade",  "apply": &"build_barricade",  "text": ""},
"repair_barricade": {"args": [TYPE_INT],      "can": &"can_repair_barricade", "apply": &"repair_barricade", "text": ""},
"remove_barricade": {"args": [TYPE_INT],      "can": &"can_remove_barricade", "apply": &"remove_barricade", "text": ""},
```

Logic lives in a new `BarricadeSystem` (`sim/core/systems/barricade_system.gd`); `Simulation`
gets one-line forwarders (as for crew). New `SimCommand.CommandResult` values, appended after
`NOT_A_TOWER`: `NO_BARRICADES` (off), `NOT_A_CHANNEL`, `IN_FLOOR`, `BARRICADE_CAP`,
`NO_SUCH_BARRICADE`, `FULL_HP`. Check order (first failing wins, `day_only()` last as in
`can_build`):

- `can_build_barricade(cell)`: OUTCOME_REACHED; NO_BARRICADES; NOT_A_CHANNEL (kind is not PATH,
  or cell is an entry / `map.spawn`, or L, or the base field does not reach it); IN_FLOOR (§6);
  OCCUPIED (a barricade there, or a live ground enemy whose `grid.cell_at(route.position_at(
  distance))` is the cell; by day there are none, so this only bites without a WaveDirector);
  BARRICADE_CAP (§6); NOT_ENOUGH_GOLD (`gold < cost`); `day_only()`.
- `can_repair_barricade(id)`: OUTCOME_REACHED; NO_SUCH_BARRICADE; FULL_HP (`hp >= max_hp`);
  NOT_ENOUGH_GOLD (`gold < repair_cost(b)`); `day_only()`.
- `can_remove_barricade(id)`: OUTCOME_REACHED; NO_SUCH_BARRICADE; `day_only()`.

Apply (each checks its `can_*` first, logs, emits, then re-plans, §5):

- `build_barricade(cell)`: new SimBarricade (`hp = max_hp = config.hp`, `built_today = true`),
  append, `barricade_at[cell] = id`; log `[tick, "build_barricade", cell]`; emit
  `BARRICADE_BUILT`; `add_gold(-cost, "barricade", id)`; re-plan.
- `repair_barricade(id)`: price `repair_cost(b) = ceili(cost * (max_hp - hp) / max_hp)` (pro
  rata, LT-18 Q4); `hp = max_hp`; log; emit `BARRICADE_REPAIRED`; `add_gold(-price,
  "barricade_repair", id)`; re-plan.
- `remove_barricade(id)`: refund `remove_refund(b) = roundi(cost * ratio * hp / max_hp)`, ratio
  `economy.same_day_refund_ratio` if `built_today` else `economy.sell_refund_ratio` (Q2); erase;
  log; emit `BARRICADE_REMOVED`; `add_gold(refund, "barricade_remove", id)`; re-plan.

## 3. Breach weight, stop and breach damage

**Weight** (`BarricadeSystem.route_extra_cost() -> PackedInt64Array`): **empty** when no live
barricade; else a **full-length** array (`resize(map.grid.cell_count())`, zero-filled; a short
array crashes `WalkField._enter_cost`) with, per barricade in id order,
`extra[grid.index(cell)] = ceili(weight_cells * UNITS_PER_CELL * hp / max_hp)` (LT-18 §3).
`RouteSystem._plan` passes it to `_provider.all_cells(...)` instead of `PackedInt64Array()`.
A v1 map's `FixedRouteProvider` ignores it: on v1 every route breaches.

**Stop** (`SpawnSystem.move`, ground enemies only, `not e.def.flying`): before the clamp ask
`_barricades.stop_for(e) -> Vector2i(stop, id)` (`id == 0`: none). The blocking barricade is the
live one on `e.route` with the smallest `stop = route.distance_of(cell) - UNITS_PER_CELL / 2`
that is `>= e.distance` (pre-move); one behind the enemy is ignored. Then
`e.distance = mini(clampi(e.distance + step, 0, length), stop)`. Needs
`SimRoute.distance_of(cell) -> int` (-1 off the route): `from_cells` also fills a
`_index: Dictionary[Vector2i, int]` (routes are simple paths, each cell once). A barricade is
never on an entry, so `stop >= UNITS_PER_CELL / 2 > 0`.

**Breach damage** (same loop, after the clamp): an enemy with `e.distance == stop`, `step > 0`
(held or stunned enemies do not hit, Q4) and `not e.is_fake` calls
`_barricades.hit(id, config.breach_dps(e.def) * SimTime.DT, e.id)`. Fakes stop but deal **no
damage** (LT-18 Q8, the tell is accepted). `hit` lowers `hp`; at `hp <= 0` it erases the
barricade at once and emits `BARRICADE_BROKEN`; enemies later in the same loop no longer see it,
earlier ones walk on next tick. No re-plan at night (route frozen, LT-18 §3.1 a).

## 4. Events (appended LAST to `SimEvent.Type`, after `ROUTE_PLANNED`)

`BARRICADE_BUILT` id = barricade `{cell, cost, hp}`; `BARRICADE_REPAIRED` `{cell, cost, hp}`;
`BARRICADE_REMOVED` `{cell, refund}`; `BARRICADE_BROKEN` `{cell, by}` (by = the enemy id).
Per-tick HP is not an event (the view reads the snapshot). Order inside a command:
`BARRICADE_*`, `GOLD_CHANGED`, then `ROUTE_PLANNED` (v2 only). All four go into
`UNCONSUMED_OK` (architecture guard G6b) until LT-177 consumes them.

## 5. Re-plan

After every OK build / repair / remove: `_routes.plan_next(state.wave_index + 1)` (LT-18 §3.1 a,
"re-plan on every day change"), called by `Simulation` after the system's apply (BarricadeSystem
does not hold RouteSystem). All three are `day_only()`, so a re-plan only happens by day (phase
BUILD, or NONE without a WaveDirector); at night the frozen `route_now` stays (Q1). In BUILD,
`wave_index + 1` is the wave `_begin_build` planned, so `route_next.group_routes` is rebuilt the
same. A break at night changes nothing until the next dawn plan, which reads the damaged HP
(lower weight). On v2 each re-plan emits one `ROUTE_PLANNED`; on v1 none.

## 6. Cap and floor ban

- **Cap**: `cap() = max_count + per_lighthouse_level * state.lighthouse_level` (L1 = level 0 -> 3,
  L2 -> 4, L3 -> 5). BARRICADE_CAP when `state.barricades.size() >= cap()`. Lighthouse level never
  falls, so no barricade is ever over the cap.
- **Floor ban**: `BarricadeSystem` builds once, in `_init`, the **base field**
  `WalkField.over(grid, map.lighthouse, map.walk_mask(), UNITS_PER_CELL)` (no extra cost; a v1 map
  gets its path cells). `in_floor(cell) := base.cost_at(cell) < floor_cells * UNITS_PER_CELL`
  (reached cells only; L has cost 0). Forbidden: building on any cell in the floor, i.e. on a cell
  fewer than `floor_cells` steps of route from L with no barricades. Not forbidden: a barricade
  outside the floor that lengthens routes into the floor. Why the base field: extra costs only
  raise costs, and a floor cell's cheapest walk to L runs through floor cells only (costs fall
  strictly along it), none of which can hold a barricade, so **every floor cell keeps its base
  cost under any legal barricade set**: the floor never moves (LT-18 §6.2 a's risk). LT-178 pins
  this.

## 7. Snapshot and hooks

- `sim/view/barricade_record.gd` `BarricadeRecord` (`id, cell, centre, hp, max_hp, built_today`;
  `static from_barricade(b)`, the only reader of a live SimBarricade). `SimSnapshot.barricades:
  Array[BarricadeRecord]` (id order) and `barricade_cap: int`; filled in `Simulation.snapshot`.
- Queries for the picker (LT-177 adds the SimReader forwards and `ui_context_test` lists):
  `Simulation.barricades_on()`, `barricade_cost()`, `barricade_cap()`, `repair_cost_of(id)`,
  `remove_refund_of(id)`, `can_*` via the table.
- LT-179 (flood) reads `BarricadeSystem.water_extra_cost() -> PackedInt64Array` (same shape and
  rule as §3 with `water_weight_cells`; empty when none), `state.barricade_at` (intact cells are
  not flooded) and `in_floor(cell)` (one floor definition for both).

## 8. Golden safety (golden_replay / golden_trace byte-identical, no regen)

1. Golden config is `tests/fixtures/golden_data`, which has no `barricades.json`: barricades off,
   every `can_*` is NO_BARRICADES, nothing is ever built. Golden runs and bots issue no barricade
   command.
2. No RNG: no stream is drawn anywhere in this task (`dumped_streams` unchanged).
3. Construction: `BarricadeSystem._init` emits nothing, draws nothing, takes no `next_id`; its
   base field is pure arithmetic.
4. `route_extra_cost()` returns an **empty** array with no barricade, so `_plan` makes the very
   same `all_cells(PackedInt64Array())` call; no extra `plan_next` is made.
5. `move()`: with `state.barricades` empty `stop_for` is skipped (one `is_empty()` check), so
   the distance arithmetic is unchanged. `SimRoute._index` adds data, changes no number.
6. Event lines use type **names**; new `SimEvent.Type` and `CommandResult` values are appended
   last, so no existing value moves. No new event is emitted with no barricade.
7. `on_dawn` gains `_barricades.on_dawn()` (clears `built_today`), emits nothing.
8. Do **not** add barricades to `GoldenRuns.state_text` / `trace_final` / `SimNoTreeLoop.digest`.

## 9. Edit map (code slice)

| File | Lines | Change |
|---|---|---|
| `data/barricades.json` | new | the §1 defaults |
| `sim/defs/barricade_config.gd` (+ `.uid`) | new | `BarricadeConfig`: FIELDS, `parse`, `breach_dps` |
| `sim/config.gd` | 16-22, 24-32, 104-116, 178-191 | const, var, registry row last, `_parse_barricades`, `barricades_on()` |
| `sim/core/sim_barricade.gd` (+ `.uid`) | new | `SimBarricade` fields §1 |
| `sim/core/sim_state.gd` | after 63 | `barricades`, `barricade_at` |
| `sim/core/systems/barricade_system.gd` (+ `.uid`) | new | `_init(ctx, economy)` (base field), `cap`, `in_floor`, `can_*`, apply x3, `repair_cost`, `remove_refund`, `route_extra_cost`, `water_extra_cost`, `stop_for`, `hit`, `on_dawn` |
| `sim/core/sim_route.gd` | 6-27 | `_index` filled in `from_cells`; `distance_of(cell)` |
| `sim/defs/map_def.gd` | 226-231 | public `walk_mask()` (rename `_walk_mask`, update its caller 218-223) |
| `sim/core/systems/route_system.gd` | 1-27, 51-56 | header; `_init(ctx, barricades: BarricadeSystem)` (null-safe); `_plan` uses `route_extra_cost()` |
| `sim/core/systems/spawn_system.gd` | 1-9, 33, 43-50, 203-211 | header; `_barricades` member + `set_barricades(b)` (null = none; bare-system tests unchanged); stop + hit in `move` |
| `sim/core/simulation.gd` | 22-58, 632-645, 695-731 region, 839-877 | build `_barricades` before `_routes`, pass it; `_spawn.set_barricades`; forwarders + re-plan; `on_dawn` line; snapshot fields |
| `sim/api/command_table.gd` | 27-29 | three rows (§2) |
| `sim/api/command_result.gd` | 38-39 | six values appended (§2) |
| `sim/api/sim_event.gd` | 35-38 | four types appended with payload comments (§4) |
| `sim/view/barricade_record.gd` (+ `.uid`), `sim/view/sim_snapshot.gd` | new, 9-31 | record; `barricades`, `barricade_cap` |
| `ui/text/command_text.gd` | 9-38 | TEXT rows for the six results (`test_every_command_result_has_a_text`) |
| `tests/architecture_guard_test.gd` | 797, 975-1011 | `UNCONSUMED_OK` += 4 events; `G4B_OWNERS` `barricades`/`barricade_at` -> `core/systems/barricade_system.gd` |
| `tests/config_registry_test.gd` | 32, 44, 80 | registry pin += `"barricades.json"` (optional 8th row) |

Read for context only: `simulation.gd` `can_build`/`build_tower`/`sell_tower` (160-249, the
command pattern), `sell_refund` (737-746); `crew_system.gd` (whole, the system-with-forwarders
pattern); `sim_context.gd` `emit`, `day_only`, `next_id` (37-61); `walk_field.gd` `over`,
`cost_at`, `_enter_cost` (24-112); `field_route_provider.gd` `all_cells` (42-55);
`wave_director.gd` `start_wave`, `_begin_build` (90-125); `economy_system.gd` `add_gold`,
`end_same_day_refunds` (29-34, 115-118); `tests/golden_runs.gd` `golden_config`, `state_text`
(126-130, 283-311); `tests/sim_boundary_api_test.gd` `BAD_ENTRIES` (~500-537: LT-178 adds the
three commands). Do not change: `GoldenRuns`, fixtures, `enemies.json`, `EnemyDef`, `scenes/*`.

## 10. Behaviours for LT-178 (tests), and owner questions

1. No `barricades.json`: every `can_*` is NO_BARRICADES; golden replay/trace pass with no regen. (`can_build_barricade`)
2. Bad `barricades.json` (unknown key, unknown breach enemy id, negative number) is a load error. (`BarricadeConfig.parse`)
3. Build on CHANNEL: OK, gold -cost, `BARRICADE_BUILT` then `GOLD_CHANGED`, logged, replays. (`build_barricade`)
4. Refusals in order: island/rock/sea/entry/L -> NOT_A_CHANNEL; floor -> IN_FLOOR; second on cell -> OCCUPIED; at night -> NOT_BUILD_PHASE. (`can_build_barricade`)
5. Cap 3 at L1, 4 after `upgrade_lighthouse`. (`BarricadeSystem.cap`)
6. Floor: a cell at base cost floor-1 refused, at floor allowed; every floor cell's field cost is unchanged with a legal barricade set. (`in_floor`)
7. v2 fork: a barricade whose weight exceeds the detour switches `route_next` to the detour; equal total keeps the tie route. (`route_extra_cost`, `RouteSystem._plan`)
8. Half HP halves the weight (ceil); the next dawn plan reads it. (`route_extra_cost`)
9. Each build/repair/remove by day re-plans: one `ROUTE_PLANNED` on v2, none on v1; `route_now` unchanged until wave start. (`Simulation` forwarders)
10. A walker on a route through a barricade stops at `cell distance - UNITS_PER_CELL/2` and never passes while it stands. (`SpawnSystem.move`, `stop_for`)
11. Breach: HP falls by `leak_damage x factor x DT` per enemy per tick; at 0 `BARRICADE_BROKEN {by}` and the queue walks on. (`hit`)
12. Fakes stop and deal no damage; flyers ignore barricades; a held (speed 0) enemy deals none. (`move`)
13. Repair: price `ceil(cost x missing/max)`, HP back to max, FULL_HP at full, refused at night. (`repair_barricade`)
14. Remove: refund same-day ratio on the day built, sell ratio x HP fraction after a dawn. (`remove_barricade`)
15. Snapshot lists barricades with hp/max_hp in id order and `barricade_cap`. (`Simulation.snapshot`)
16. Extra-cost arrays are empty with no barricade and grid-length otherwise. (`route_extra_cost`, `water_extra_cost`)

Owner questions (recommended first):

- **Q1 Numbers**: cost 40, hp 100, weight 8, water 4, breach default 1.0 / hybrid 2 / shoggoth 4,
  floor 6. Recommended: **ship these, tune in the lab (I13/I14)**. Risk: cheap stalls on the v1
  map until tuned.
- **Q2 Remove refund**: (a) **like towers: same-day full, then sell ratio x HP fraction
  (recommended)**; (b) no refund; (c) full always. Risk of (a): one more refund rule; (c) makes
  free route reshaping.
- **Q3 Shipped `barricades.json`**: (a) **`enabled: true` now, also on the v1 map, where every
  barricade is a pure stall (recommended: LT-177/178 need it playable; bots build none, so lab
  numbers do not move)**; (b) `enabled: false` until I15 exports a v2 map. Risk of (a): players
  get a strong stall on v1 before tuning.
- **Q4 Held/stunned enemies**: (a) **no breach damage while `step == 0` (recommended,
  consistent with "stopped")**; (b) always hit. Risk of (a): an ally hold plus a barricade is a
  longer stall.
- **Q5 Where `floor_cells` lives**: (a) **in `barricades.json`, LT-179 reads `in_floor`
  (recommended, one definition)**; (b) in `map.json`. Risk of (a): flood depends on the
  barricade file for its floor; LT-179 can move it with a fallback.

**Owner decisions (2026-12-02):** note and numbers: "Утверждаю, тюним в лабе (Recommended)" (Q1, Q5 (a)); Q2: "Как у башен (Recommended)"; Q3: "Включить сейчас, и на v1 (Recommended)"; Q4: "Не бьют (Recommended)".
