# LT-179: Flood in the sim

Spec: LT-168 §6.1 I10 (§5 Q7: LT-18 integration first); LT-18 §2 (kinds), §3 (field), §6.1-6.6,
§7 (pockets), §13 (Q5 (a) islands never flood, Q6 one volume + pocket capacity 2, Q7 floor in
route cost, default 6, Q12 waves 2, 3, 5, 6); LT-176 §6-§7 (floor, `water_extra_cost`); LT-172
§"noted for LT-179" (unconnected channels). Base: release-0.21.0 (barricades in). View is
LT-180, tests LT-181, shipped `waves.json` numbers I15 (not here).

## 1. `sim/rules/flood_rules.gd` (`class_name FloodRules`, pure static, no RNG, no state)

Consts: `BAND_CELLS := 2`, `POCKET_CAPACITY := 2`, `DEFAULT_FLOOR_CELLS := 6`,
`ENEMY := "deep_one"`, `ROUTE_ID := "flood"`, `FALLOFFS := ["linear", "front"]`.

**Passable mask** `passable(map, base: WalkField, floor_cells) -> PackedByteArray`, per
`grid.index`: 1 when `map.kind_at(c) == PATH` (CHANNEL/ENTRY), `c != map.lighthouse`,
`base.reaches(c)` and not in the floor (`base.cost_at(c) >= floor_cells * UNITS_PER_CELL`, the
LT-176 `in_floor` formula). ISLAND, ROCK, SEA, L are never water (Q5 (a): islands never flood).
- **Floor**: floor cells are walls (not taken, not expanded); the flood goes on in the other
  branches. LT-18 §6.1 step 2 "stop when the next cell is inside the floor" read as "the front
  stops at the floor" (§6.2's wording); see Q2.
- **Channel components not connected to L** (LT-170 accepts them, LT-172 note): `base` leaves
  them UNREACHED, so they are walls too: never flooded, never spawned on, consume no volume (a
  Deep One there could never reach L and the wave would never clear).
- `base` = `BarricadeSystem.base_field()` (new getter on `_base`: the field over `walk_mask()`
  with no weight), so flood and barricades share one floor. `floor_cells` = `config.barricades.
  floor_cells` when `config.barricades != null` (also with `enabled: false`), else
  `DEFAULT_FLOOR_CELLS` (LT-176 Q5 (a) "LT-179 can move it with a fallback"). Do not call
  `in_floor()`: it answers false when barricades are off.

**Sources** `sources(map, pass) -> Array[Vector2i]`: every `Kind.WATER` cell in the grid with a
neighbour `j` where `pass[j] == 1`, ascending index. Cells off the grid are not sources (a channel
on the map edge with no `~` beside it gets no water). LT-185 / T6 (two-front): the west coast
water must **not** be a source (LT-168 §1.2); T6 filters this list by side (`text_x > Lx`), so
`sources` stays a separate function that `compute` takes as an argument.

**Pocket capacity** `capacities(map, pass) -> PackedByteArray` (1 or 2 per index): peel leaves
of the passable graph (a passable cell with <= 1 passable neighbour that is not an entry),
repeatedly, in ascending index per round; every peeled cell is a pocket cell, capacity
`POCKET_CAPACITY`; others 1. A v1 map peels nothing (its ends are S and the floor). Derived, no
map-format change (LT-141 pockets are dead-end channel basins, LT-18 §7). See Q3.

**Spreading** `compute(map, pass, cap, sources, water_extra: PackedInt64Array, volume) ->
FloodRules.Result` (`RefCounted`: `cells: Array[Vector2i]` in take order, `cost:
PackedInt64Array` water cost per taken cell, `bands: PackedInt32Array` per taken cell):
1. Multi-source Dijkstra in sim units: each source has cost 0; entering passable index `i` costs
   `UNITS_PER_CELL + (water_extra[i] if not empty)`. `water_extra` =
   `BarricadeSystem.water_extra_cost()` (empty with none): `ceil(water_weight_cells x UNITS x
   hp / max_hp)` (LT-176 §7). Heap key `cost * n + index` (WalkField's heap: copy `_push`/`_pop`,
   ~25 lines), so pops come in `(cost, index)` order exactly.
2. Pop order = take order. A cell in `state.barricade_at` is popped and expanded (water flows
   past at its extra cost) but **not taken** (intact barricade cells are not flooded, LT-18 §6.1).
   Every other popped passable cell is taken: append, `left -= cap[i]`; stop when `left <= 0`
   (a capacity-2 cell with 1 left is still taken) or the heap is empty.
3. `bands[k] = (cost[k] - UNITS_PER_CELL) / (BAND_CELLS * UNITS_PER_CELL)` (integer division;
   the first cell costs one step, so band 0 = water cost 1..2 cells).
Pure: same inputs, same Result. The facade passes `state.barricade_at` as a 7th argument.

**Gradient** `split(n, bands: PackedInt32Array, falloff) -> PackedInt32Array` (count per band
index `0 .. B-1`, `B = max(bands) + 1`): weight `w_k = B - k` (`"linear"`) or `w_k = 1` only for
`k = B-1` (`"front"`); bands that hold no cell (a barricade jump) get weight 0. Largest
remainder, integers only: `c_k = n * w_k / W`, `r_k = n * w_k % W` (`W = sum w_k`); the
`n - sum c_k` leftovers go one each to the largest `r_k`, ties to the lower `k` (nearer the sea).
No RNG. `n == 0` or no cell: all zero.

## 2. Wave `"flood"` block (`sim/defs/waves_config.gd`)

`Wave.WAVE_FIELDS += "flood"`; `var flood: Flood = null` (null = no flood: every existing wave).
New inner `class Flood` (`FLOOD_FIELDS`, `static parse(r, obj, path, enemy_ids)`):

| Key | Type | Default | Check |
|---|---|---|---|
| `volume` | int | required | >= 1 (cells of capacity) |
| `deep_ones` | int | required | >= 0, individual Deep Ones (Q1) |
| `at_s` | number | 0 | >= 0, seconds after wave tick 0 |
| `rise_s` | number | 3 | >= 0 |
| `fall_s` | number | 3 | >= 0 |
| `falloff` | string | `"linear"` | one of `FloodRules.FALLOFFS` (`r.as_string(v, p, allowed)`) |

- `parse`: `enemy_ids != null and not enemy_ids.has(FloodRules.ENEMY)` -> error at
  `waves[i].flood` ("needs enemy \"deep_one\"").
- New cross-check `_check_flood` appended **last** in `GameConfig._cross_checks()` (older error
  order unchanged): the `deep_one` def is not `flying` (it walks a field route). LT-168 T6 adds
  "flood only on `side: \"sea\"`" there later.
- Allowed on v1 and v2 maps (a v1 map's `~` next to its path is a source; fixtures for LT-181).
- **Frozen set** (Q4): the set is the day preview at wave start, frozen with `route_now`; it does
  not change after that (night breaches do not move water). Rise only animates it from `at_s`.

## 3. FLOOD stream and the cell draw (`sim/kernel/sim_rng.gd`)

`enum Stream {..., ROUTE, FLOOD}`: appended **last** (index 9; seed `run_seed * 16 + 9`, stride 16
holds it). Each stream has its own generator seeded by index, so appending moves no seed and no
existing draw. Comment line: "FLOOD picks a flood Deep One's cell inside its band (LT-179)".

Draw at peak, band 0 first, then the band's members in order: the band's taken cells in take
order form a pool; each Deep One takes `pool[randi_range(FLOOD, 0, pool.size() - 1)]` and removes
it (no two on one cell); an empty pool is refilled with the band's cells. A pool of one draws
nothing (`randi_range(from == to)`). No other flood draw exists.

## 4. Queries and events

- `Simulation.flood_preview() -> Array[Vector2i]` (copy, take order): BUILD = the set wave
  `wave_index + 1` would flood with the standing barricades (FloodSystem's cache); WAVE = the
  frozen set of the current wave; empty when that wave has no `flood` block or in NONE/DONE.
  Pure (no draw, no emit). **Preview equals actual by construction**: `on_wave_start` freezes the
  cached preview itself (§5), and the cache is rebuilt after every input change by day (build
  start, every OK barricade command in `_replan_after`). By day nothing else changes barricade HP.
- `SimEvent.Type` appended **last**, after `BARRICADE_BROKEN`, with payload comments:
  `FLOOD_RISING` id 0 `{wave, cells: Array[Vector2i] (take order), rise_ticks}`;
  `FLOOD_PEAK` id 0 `{wave, deep_ones: int (spawned)}`, emitted before their `SPAWNED`s;
  `FLOOD_RECEDED` id 0 `{wave, cut: bool}` (cut = the dawn came before the fall ended).
  All three go into `UNCONSUMED_OK` (guard G6b) until LT-180 consumes them.

## 5. Game effect and timing

**Effect (LT-18 §6.4-6.5, Q5 (a))**: water changes no rule. Enemies, allies and posts on flooded
cells: no slow, no damage. Towers: islands never flood, so no tower is ever wet. Barricades: their
cells are never flooded; they only cost water (§1). Routes: unchanged (the plan was frozen at wave
start; LT-18 §3.1 a). The flood's only effect is **where Deep Ones enter**.

**`sim/core/systems/flood_system.gd`** (`class_name FloodSystem`, LT-80 pattern; the one writer of
the `flood_*` state fields). `_init(ctx, barricades, spawn)`: pass mask, capacities, sources (pure;
emits, draws, ids nothing). Built in `Simulation._init` right after `_spawn.set_barricades`.
- `plan_preview(wave)`: cache `_preview` (Result or null) for wave `wave`'s `flood`, else null.
  Called from `on_build_start` (after `_routes.plan_next`) and `_replan_after` (OK only).
  Skipped entirely when that wave has no `flood` block (no Dijkstra).
- `on_wave_start()`: wave `state.wave_index` with a flood: `flood_cells/bands = _preview`,
  `flood_phase = PENDING`, `_spawn_field = WalkField.over(grid, L, walk_mask(), UNITS,
  barricades.route_extra_cost())` (the same weights as the frozen `route_now`, LT-18 §3 "one
  field serves every flood Deep One"); `_spawned = false`. No flood: reset to NONE, nothing else.
- `step(wave_tick)`, called by WaveDirector (below) on flood waves only. With
  `a = ticks(at_s)`, `p = a + ticks(rise_s)`, `f = p + ticks(fall_s)`:
  `wave_tick == a` -> RISING, `FLOOD_RISING`; `== p` -> peak: `FLOOD_PEAK`, spawn (`split` +
  §3 draw; each enters via `SpawnSystem.spawn_on_cells(ENEMY, _spawn_field.route(cell))`),
  `_spawned = true`, FALLING; `== f` -> NONE, `FLOOD_RECEDED {cut: false}`. Zero `rise_s`/`fall_s`
  run the steps in that order in one tick.
- `pending() -> bool`: a flood wave whose peak has not spawned yet.
- `debug_skip()`: `_spawned = true` (no spawn; `debug_end_night`).
- `on_dawn()`: if phase != NONE: `FLOOD_RECEDED {cut: true}`, reset. Last line of `Simulation.on_dawn`.
- **No spawnable cell** (empty set: no source, all in the floor): the `deep_ones` enter at the
  start of the default route of `route_now` instead (Q5), still `from_event = false`.

**SpawnSystem.spawn_on_cells(def_id, cells) -> int**: like `spawn_enemy` (outcome / unknown id
guards), then `_enter(def, false, 0, false, ROUTE_ID, SimRoute.from_cells(grid, cells))`:
`_enter` gains an optional `route: SimRoute = null`; when set it skips `_resolve_route_id` /
`_route_for` (no cache). `from_event = false`, so `PackTrait.on_spawn` does not roll: one Deep One
per count, no SPAWN draw (Q1). Wave `hp_mult`/`speed_mult` apply as for any spawn.

**WaveDirector**: `_spawn_due`: after the group loop, before `_wave_tick += 1`:
`if _current_wave(s).flood != null: sim.flood_step(_wave_tick)`. `_all_fired`: also false while
`sim.flood_pending()` (the wave cannot clear before its peak). `debug_fire_all`: also
`sim.flood_debug_skip()`. `fake_candidates` unchanged (flood Deep Ones are not fake candidates; with
groups done it returns empty as before). Timer start vs `call_wave` is handled by `_wave_tick`.

## 6. State and snapshot (for LT-180)

`SimEnums`: new `enum FloodPhase {NONE, PENDING, RISING, FALLING}` (new enum, no value moves).
`SimState` (writer `core/systems/flood_system.gd`, G4b rows): `flood_cells: Array[Vector2i]`,
`flood_bands: PackedInt32Array`, `flood_phase: SimEnums.FloodPhase`, `flood_phase_tick: int`
(tick the phase began), `flood_phase_ticks: int` (rise or fall length). Arrays are replaced,
never mutated (the snapshot shares them).

`SimSnapshot`: `flood_forecast: Array[Vector2i]` (BUILD: `flood_preview()`, else empty: the faint
outline), `flood_cells`, `flood_bands` (gradient tint), `flood_phase`, `flood_progress: float`
(RISING `elapsed / ticks`, FALLING `1 - elapsed / ticks`, 1.0 when ticks == 0; 0 otherwise).
The view reveals the first `ceil(progress x size)` cells in take order (water advancing from the
sea). No SimReader change here (LT-180 adds forwards it needs).

## 7. Golden safety (golden_replay / golden_trace byte-identical, no regen)

1. `tests/fixtures/golden_data/waves.json` has no `flood` block: `Wave.flood` is null for every
   wave, so `plan_preview` returns before any Dijkstra, `on_wave_start` resets NONE, `step` is never
   called, `_all_fired` and `debug_fire_all` take the old path (`flood_pending()` false).
2. RNG: FLOOD is appended last; no seed moves (seed by index). FLOOD is never drawn without a
   flood, and `GoldenRuns.dumped_streams` dumps a stream >= `PINNED_STREAMS` (ROUTE) only once
   drawn, so state text and trace keep 8 `rng` entries. No SPAWN draw added (no pack roll).
3. Events: three types appended last (names in lines; no value moves); none emitted without a
   flood. Event order of existing types unchanged (`step` runs after the groups' spawns).
4. Construction: FloodSystem emits, draws and takes no `next_id`; its fields are pure arithmetic.
   `BarricadeSystem.base_field()` is a getter (no second field build).
5. `_enter` with `route == null` is byte-for-byte today's path.
6. Do **not** add flood fields to `GoldenRuns.state_text` / `trace_final` / `SimNoTreeLoop.digest`.
7. `tests/route_source_test.gd` `test_rng_stream_enum_and_seeds` pins `Stream.size() == 9`: the
   code slice changes it to 10 and adds `Stream.FLOOD == 9` (the dumper tests stay as they are).

## 8. Edit map (code slice)

| File | Lines | Change |
|---|---|---|
| `sim/rules/flood_rules.gd` (+ `.uid`) | new | §1: consts, `passable`, `sources`, `capacities`, `compute` + `Result`, `split`, heap |
| `sim/core/systems/flood_system.gd` (+ `.uid`) | new | §5: `_init`, `plan_preview`, `preview_cells`, `on_wave_start`, `step`, `pending`, `debug_skip`, `on_dawn`, `_spawn_peak` |
| `sim/defs/waves_config.gd` | 29-61 | `WAVE_FIELDS += "flood"`, `var flood`, parse via `opt_object`; new `class Flood` after `Wave` |
| `sim/config.gd` | 124-125, after 276 | `_check_flood` appended last; the function |
| `sim/kernel/sim_rng.gd` | 8-13 | `FLOOD` last + comment |
| `sim/api/sim_event.gd` | 39-41 | three types after `BARRICADE_BROKEN`, payload comments |
| `sim/api/sim_enums.gd` | after 11 | `FloodPhase` |
| `sim/core/sim_state.gd` | after 67 | five `flood_*` fields (§6) |
| `sim/core/systems/barricade_system.gd` | 14-17, after 55 | `func base_field() -> WalkField` |
| `sim/core/systems/spawn_system.gd` | 60-75, 124-156 | `spawn_on_cells`; `_enter(..., route: SimRoute = null)` |
| `sim/core/wave_director.gd` | 109-114, 128-146 | `debug_fire_all`, `_spawn_due`, `_all_fired` (§5) |
| `sim/core/simulation.gd` | 20-33, 52-55, 636-664, 791-796, 904-945 | `_flood` member + build; `on_dawn` last line; `on_build_start` / `_replan_after` call `plan_preview`; `on_wave_start` calls `_flood.on_wave_start()` after `freeze`; forwarders `flood_preview`, `flood_step`, `flood_pending`, `flood_debug_skip`; snapshot fields |
| `sim/view/sim_snapshot.gd` | 12-33 | five fields (§6) |
| `tests/architecture_guard_test.gd` | 798-799, 977-1014 | `UNCONSUMED_OK` += 3 FLOOD_*; G4b rows for the five fields |
| `tests/route_source_test.gd` | 278-288 | stream count 10, `FLOOD == 9`, loop `for i in 10` |

Read for context only: `barricade_system.gd` `in_floor`, `water_extra_cost`, `_extra_cost`
(49-55, 195-200, 247-256); `walk_field.gd` `_fill`, `route`, `_push`/`_pop` (33-64, 91-105,
114-140); `map_def.gd` `walk_mask`, `kind_at` (227-248); `spawn_system.gd` `_resolve_route_id`,
`_route_for` (158-199); `pack_trait.gd` `on_spawn` (43-51); `hallucination_system.gd` `tick`
(24-43); `tests/golden_runs.gd` `PINNED_STREAMS`, `dumped_streams` (29-32, 249-260). Do not change:
`data/*.json` (I15), fixtures, `GoldenRuns`, `scenes/*`, `FieldRouteProvider`, `RouteSystem`.

## 9. Behaviours for LT-181 (tests), and owner questions

1. No `flood` block: golden replay/trace pass, no regen; FLOOD stream undrawn. (`WaveDirector._spawn_due`)
2. Bad block (unknown key, volume 0, negative deep_ones/at_s, falloff "exp") is a load error at `waves[i].flood...`. (`WavesConfig.Flood.parse`)
3. Flying or missing `deep_one` with a flood block is a load error. (`GameConfig._check_flood`)
4. Sources: only `~` cells next to a passable cell; L, ISLAND, ROCK never taken. (`FloodRules.sources`, `passable`)
5. Volume V on a straight channel takes exactly V cells, nearest the sea first. (`FloodRules.compute`)
6. Two branches equal cost: cells alternate by `(cost, index)`; the set is the cost prefix. (`compute`)
7. A barricade with water weight w pushes the cells behind it w cells back; the volume goes to the other branch; its own cell is never taken. (`compute`)
8. Half HP halves the water weight (ceil). (`BarricadeSystem.water_extra_cost`, `compute`)
9. Pocket (dead-end) cells consume 2; a capacity-2 cell with 1 left is still taken. (`capacities`, `compute`)
10. Floor cells (base cost < floor_cells) are never taken and water does not pass them; floor from barricades.json, 6 without it. (`passable`)
11. A channel component not connected to L is never taken. (`passable`)
12. Bands of 2 cells; `split` linear 10 over B=3 gives 5/3/2 (largest remainder, ties nearer the sea); `front` puts all in the last band. (`FloodRules.split`)
13. Peak: `deep_ones` Deep Ones, each on a taken cell of its band, distinct while the band has room, no pack roll, SPAWN untouched; draws only FLOOD. (`FloodSystem._spawn_peak`)
14. Each flood Deep One walks the field route from its cell to L (pocket ones walk out). (`SpawnSystem.spawn_on_cells`)
15. Preview by day equals FLOOD_RISING cells; it updates after a barricade build/repair/remove; a night breach before at_s does not change the set. (`flood_preview`, `on_wave_start`)
16. Timing: FLOOD_RISING at `ticks(at_s)`, FLOOD_PEAK then SPAWNEDs at `+ticks(rise_s)`, FLOOD_RECEDED at `+ticks(fall_s)`; also with call_wave. (`FloodSystem.step`)
17. The wave does not clear before the peak even with every group dead; the dawn cuts a running fall (`cut: true`). (`_all_fired`, `on_dawn`)
18. Empty flooded set: Deep Ones enter at the default route start. (`_spawn_peak`)
19. Snapshot: forecast in BUILD only, phase and progress through rise/fall. (`Simulation.snapshot`)
20. Same seed twice: identical flood cells and spawn cells. (`compute`, `_spawn_peak`)

Owner questions (recommended first; numbers stay data, tuned in I14):

- **Q1 `deep_ones` meaning**: (a) **individual Deep Ones, no pack roll, all at peak on distinct
  cells (recommended: the gradient splits exact counts; no SPAWN draw)**; (b) spawn events, each
  rolling a pack of 4-6 with 0.5 s spacing. Risk of (a): I15 must set ~5x today's event counts
  (wave 6's 5 events ~25 Deep Ones); LT-18 §6.3's "pack spacing per band" is dropped.
- **Q2 Floor**: (a) **floor cells are walls, the flood goes on elsewhere (recommended)**; (b)
  stop the whole flood at the first floor cell popped. Risk of (a): with a big V every branch
  fills up to the floor at once; (b) wastes volume and depends on one branch.
- **Q3 Pocket cells**: (a) **derived: every dead-end branch cell (leaf peeling) has capacity 2
  (recommended, no map change)**; (b) a new map legend char for deep cells. Risk of (a): an
  inland dead end also counts as a pocket.
- **Q4 When the set freezes**: (a) **at wave start, with the routes (recommended: preview equals
  the flood exactly)**; (b) at rise start (LT-18 §6.4 wording). Risk of (a): a barricade broken
  in the first `at_s` seconds still holds water; (b): the forecast can be wrong.
- **Q5 No spawnable cell**: (a) **enter at the default entry (recommended: the wave keeps its
  strength)**; (b) drop them. Risk of (a): hides a bad map/volume; LT-181 pins it.

**Owner decisions (2026-12-02):** note with Q3 (a) and Q5 (a): "Утверждаю с дефолтами Q3/Q5 (Recommended)"; Q1: "Отдельные Глубокие, без стай (Recommended)"; Q2: "Эти клетки — стена, вода идёт дальше (Recommended)"; Q4: "В начале волны, вместе с маршрутами (Recommended)".
