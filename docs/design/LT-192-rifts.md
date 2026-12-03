# LT-192: rifts in the sim (band, dawn draw, split, halving at freeze, open/close, preview)

Design note (LT-192/S1), docs only. Branch `feat/LT-192-rifts-sim` off `release-0.22.0` (5e2f620,
LT-190 merged). Implements LT-168 §6.2 T8 against §3 (with LT-201's draw alignment). Tests are
LT-193 (T9), the view rift layer LT-194 (T10), the lab variant LT-196 (T12).

**Code this starts from (read).** The flood (LT-179) is the template and is reused shape for
shape: `FloodSystem` (plan at build start, freeze at wave start, `step(wave_tick)` from
`WaveDirector._spawn_due`, `pending()` holds the wave clear, `debug_skip`, `on_dawn` cut),
`FloodRules` (pure static), `WavesConfig.Flood` (block parse), `SimState.flood_*`,
`SimSnapshot.flood_*`. Facts the design leans on:

- `BarricadeSystem.base_field()`: one `WalkField` toward L over `map.walk_mask()` (PATH = `# S L`),
  step `UNITS_PER_CELL`, no barricade weight. Same walk set, step and tie rule as the generator's
  `RouteField` (CHANNEL, ENTRY, LIGHTHOUSE), so its costs equal the costs C9 counted.
- `ChokepointMetric.c9_rift_sites` (`sim/mapgen/chokepoint_metric.gd` 196-219): west CHANNEL cells,
  cost in `[floor_cells, floor_cells + rift_spread]` cells inclusive, greedy in `grid.cells()` order
  (= ascending `grid.index` on both grids), drop a candidate `< rift_gap` steps from a kept one.
- Every tower command (build, sell, upgrade) is day only (`SimContext.day_only`). At night a light
  tower's coverage changes only by a night-gaunt lift (`Simulation._lift_tower`, LT-117) or by a
  test appending to `state.towers`.
- No difficulty multiplier exists in code (the flood's volume is plain per-wave data too), so
  §3.1's `near' = max(floor_cells, floor(near / difficulty_mult))` is `max(floor_cells, near)`;
  a later difficulty task divides `near` there.
- `golden_runs.gd` dumps streams `>= PINNED_STREAMS` (ROUTE) only once drawn; events are keyed by
  `SimEvent.Type.keys()` name.

## 1. Data: wave `"rift"` block

`WavesConfig.Rift` (in `sim/defs/waves_config.gd`, next to `Flood`; defs may not name sim/rules):

```json
"rift": {"count": 3, "near": 12, "spread": 4, "at_s": 10, "open_s": 8,
         "spawns": [{"type": "hybrid", "count": 6}, {"type": "cultist", "count": 2}]}
```

| Key | Rule | Default |
|---|---|---|
| `count` | int >= 1, sites wanted | required |
| `near` | int >= 0, band start in cells | required |
| `spread` | int >= 0, band width in cells | required |
| `at_s` | number >= 0, open after wave tick 0 | 0.0 |
| `open_s` | number >= 0, spawn window | 8.0 |
| `spawns` | non-empty array of `{type, count >= 1}`; unknown type `unknown enemy "%s"`; duplicate type `duplicate type "%s"` | required |

`Wave.WAVE_FIELDS += "rift"`; `var rift: Rift = null`. Cross-check `GameConfig._check_rifts`,
appended **last** in `_cross_checks()` (after `_check_sides`), same guard as `_check_sides`:

| # | Path | Message | When |
|---|---|---|---|
| R1 | `waves[i].rift` | `a rift needs side "land", the wave's side is "%s"` | two-front map, wave side not land (no side: X2 only) |
| R2 | `waves[i].rift.spawns[k].type` | `enemy "%s" has no front "land" (fronts: %s)` | two-front map |
| R3 | `waves[i].rift.spawns[k].type` | `enemy "%s" must not be flying (it walks a field route)` | any map (as `_check_flood`; Q4) |

A rift on a one-front map (v1 or v2) is legal and uses every channel cell (as a flood on a
one-front map uses every sea source); this keeps lab and test fixtures small.

## 2. Band (`RiftRules.band`)

`near' = maxi(floor_cells, near)`; candidates are the cells `c` in `grid.cells()` order with

- `map.kind_at(c) == PATH`, `c != map.lighthouse`, `not map.entries.has(c)` (pockets in);
- `map.side_of(c) < 0` on a two-front map (land, west of the spine); any side on a one-front map;
- `base.cost_at(c)` reached and in `[near' * U, (near' + spread) * U]` inclusive, `U = UNITS_PER_CELL`.

`floor_cells` = `config.barricades.floor_cells`, or `FloodRules.DEFAULT_FLOOR_CELLS` (6) without
barricades.json: the expression `FloodSystem._build_terrain` uses, so flood, barricade floor and
rift floor are one number. **Field: the base field** (no barricade weight; Q1), so the band equals
C9's on the hardest wave and no player action moves it.

**Floor clamp**: `near < floor_cells` gives `near' = floor_cells`; no site ever has cost
`< floor_cells` cells.

## 3. Dawn draw (`RiftRules.spaced` + `RiftSystem.plan`)

At `Simulation.on_build_start(next_wave)` (after `_routes.plan_next`, after `_flood.plan_preview`),
`RiftSystem.plan(next_wave)`:

1. No rift block on that wave: clear `state.rift_*` (write nothing if already clear) and return.
   No field read, no draw, no event.
2. `spaced = RiftRules.spaced(grid, band, gap)`: greedy over the band in its `grid.cells()` order,
   keep `c` when `grid.steps(c, q) >= gap` for every kept `q` (C9's loop, `gap = RiftRules.GAP = 2`,
   Q2).
3. `k = mini(count, spaced.size())`; repeat `k` times: `i = randi_range(RIFT, 0, pool.size() - 1)`,
   take `pool[i]`, `remove_at(i)`. Sites keep **draw order** (site index 0 = first drawn).
   `randi_range` with `from == to` draws nothing (`SimRng`), so a 1-cell pool costs no draw.
4. `state.rift_sites = sites` (a fresh array), `rift_phase = PLANNED`; emit
   `RIFT_PLANNED {wave, cells: sites, wanted: count}` (before BUILD_STARTED, like ROUTE_PLANNED).
   `cells.size() < wanted` is the "fewer sites" log. 0 sites (Q3, recommended (a)): the freeze
   treats the rift as one unlit virtual site whose creatures enter by `spawn_on_cells(type, [])`
   (the wave's default route, LT-190 `_resolve_route_id`) on the same timeline.

`SimRng.Stream.RIFT` is appended after FLOOD (index 10). Nothing in steps 1-4 reads a tower, the
light, the beam, gold or a barricade, so the RIFT stream's draws are a function of (seed, wave
order, map, rift blocks) only: identical with and without a lit site. On the hardest band
(`near' = floor_cells`, `spread = rift_spread`, `gap = rift_gap`) `spaced` is C9's set, so C9 >=
`rift_count_max` guarantees `k = count` for every `count <= rift_count_max`.

Sites stay fixed for that day and night: barricade commands re-plan routes and the flood
(`_replan_after`) but not rifts. **Barricade ban**: `BarricadeSystem.can_build_barricade` returns
the new `RIFT_SITE` (CommandResult appended last) when `state.rift_sites.has(cell)`, checked after
IN_FLOOR, before OCCUPIED. A barricade already standing on a drawn site (built on an earlier day)
stays; a creature born there walks off it (`stop_for` ignores a barricade at stop `-U/2 <
distance 0`).

## 4. Split (`RiftRules.split`)

Per spawns entry `t` with count `n`, over `k` sites of equal weight: largest remainder with ties
to the lower site index, which for equal weights is `n / k` each plus 1 for sites `0 .. n % k - 1`.
Result `base[i][t]`, no RNG. Example `n = 8, k = 3`: `3, 3, 2`.

## 5. Halving at freeze (`RiftRules.halve`, `RiftSystem.on_wave_start`)

- **Lit test** `RiftSystem._lit(site)`: `LightSystem.lit_by_towers(grid.centre(site))`, a new
  public wrapper of `_in_cast(p, "casts_light", -1, _casters())`: some tower whose current level
  has `effects.casts_light > 0` covers the site centre (`LightRules.covers`, LT-70). The beam and
  the flare do not count (§3.1); shadow casters do not cancel it (Q5).
- **Freeze** in `Simulation.on_wave_start` (after `_routes.freeze()`, `_flood.on_wave_start()`):
  for the wave's rift, `state.rift_lit[i] = _lit(site_i)` on the towers standing now, and
  `state.rift_counts[i][t] = halve(base[i][t], lit_i)`, with `halve(n, lit) = (n + 1) / 2` when
  lit, else `n` (integers: 1 -> 1, 5 -> 3, 6 -> 3, 0 -> 0). Per site and per type; removed
  creatures are not moved to other sites. `rift_phase = FROZEN`; the spawn field is built here
  (`WalkField.over(grid, L, walk_mask, U, _barricades.route_extra_cost())`, as the flood's).
- **Why a night tower cannot change the counts**: `rift_lit` / `rift_counts` are written only in
  `on_wave_start`; `step()` and `rift_preview()` in WAVE read them and never call `_lit`. The only
  night changes to light coverage (a lift, a test's appended tower) therefore change nothing.

## 6. Open / close (`RiftSystem.step(wave_tick)`)

Called from `WaveDirector._spawn_due` after `flood_step` (when the wave has a rift). `a =
ticks(at_s)`, `O = ticks(open_s)`.

- `wave_tick == a`: `rift_phase = OPEN` (`rift_phase_tick = tick`, `rift_phase_ticks = O`); emit
  `RIFT_OPENED {wave, cells, lit: Array[bool], counts: Array[Dictionary type -> int]}`; then the
  spawns due on this tick.
- Site `i` spawns `m_i = sum_t counts[i][t]` creatures, its types in spawns order, each type's
  block consecutive. Creature `j` is due at `a + (j * O) / m_i` (integer; first at open, last
  before `a + O`). Each tick: sites in index order, due creatures in order:
  `spawn.spawn_on_cells(type, field.route(site), RiftRules.ROUTE_ID)` (`"rift"`; `from_event`
  false: no pack roll, no SPAWN draw, wave hp/speed mults apply via `_enter`).
- `wave_tick == a + O` and phase OPEN (after the spawns of that tick, so `O = 0` opens, spawns
  all, closes on one tick): `rift_phase = NONE`, clear sites / lit / counts, emit
  `RIFT_CLOSED {wave, cut: false}`.
- `pending()`: the wave has a rift and not every creature has spawned (holds `_all_fired`).
  `debug_skip()`: every creature counts as spawned. `on_dawn()`: phase not NONE ->
  `RIFT_CLOSED {wave, cut: true}`, then clear (a wave can clear between the last spawn and `a + O`).

## 7. `rift_preview()` (Simulation, pure)

Returns `Array[Dictionary]`, one `{cell: Vector2i, counts: Dictionary[String, int] (spawns order),
lit: bool}` per site in site order:

- BUILD with sites planned: `lit = _lit(site)` **now**, counts `halve(base, lit)`: live, updates as
  towers are built, sold, upgraded; the same `_lit` and `halve` the freeze runs, so the preview
  at the last BUILD tick equals what spawns.
- WAVE with phase FROZEN or OPEN: the frozen `rift_lit` / `rift_counts`.
- Otherwise (no rift, after close, DONE): empty. No draw, no event.
- **LT-192/S4 (owner: "Строка превью на маршрут волны (Recommended)").** A rift wave with 0 sites
  (Q3) gives one site-less row `{route: String, counts, lit: false}` with no `cell` key: `route` is
  the default route its creatures enter on (`SpawnSystem.default_route_id`: on a two-front map the
  plan's first group route, else the map's first route id; `route_next` by day, `route_now` by
  night), `counts` the whole spawns list (split over 1, never halved). `RIFT_OPENED` of such a
  wave keeps `cells` / `lit` / `counts` empty and adds `route_row` with that row; waves with sites
  carry no `route_row`. LT-194 tells the row kinds apart by `row.has("cell")`.

## 8. State, events, snapshot

- `SimEnums.RiftPhase {NONE, PLANNED, FROZEN, OPEN}` (new enum).
- `SimState` (written only by `RiftSystem`; replaced, never mutated): `rift_sites:
  Array[Vector2i]`, `rift_lit: Array[bool]`, `rift_counts: Array[Dictionary]`, `rift_phase`,
  `rift_phase_tick`, `rift_phase_ticks`.
- `SimEvent.Type` appended after FLOOD_RECEDED: `RIFT_PLANNED`, `RIFT_OPENED`, `RIFT_CLOSED`
  (id 0, payloads above).
- `SimSnapshot`: `rifts: Array[Dictionary]` (= `rift_preview()`), `rift_phase`, `rift_progress`
  (OPEN: elapsed / ticks, 1.0 when ticks 0; else 0.0). Enough for LT-194's cracks, badges and
  open/close animation.
- `ui/text/command_text.gd`: `RIFT_SITE: "a rift opens here"`.

## 9. Golden byte-identical

Golden data (`tests/fixtures/golden_data/`) and `data/waves.json` have no `rift`. Every new path is
gated on `wave.rift != null`: `plan` returns before any read or draw and writes nothing to an
already clear state; `on_wave_start` / `step` / `pending` return early; `_check_rifts` emits
nothing; `can_build_barricade` checks an empty `rift_sites`. RIFT is appended last and never
drawn, so `dumped_streams` omits it; new events, the CommandResult and the enum are appended last
(existing ints and names unchanged). Snapshot fields are not in the golden trace. One pin moves:
`tests/route_source_test.gd` 279-284 (`Stream.size()` 10 -> 11, add `RIFT == 10`), updated by the
code slice since the change breaks it.

## 10. Edit map

| File | Function / lines | Change |
|---|---|---|
| `sim/kernel/sim_rng.gd` | doc 8-13, enum 14 | append `RIFT` + doc line |
| `sim/api/sim_event.gd` | enum tail 41-50 | append `RIFT_PLANNED, RIFT_OPENED, RIFT_CLOSED` with payload docs |
| `sim/api/command_result.gd` | tail 42-46 | append `RIFT_SITE` |
| `sim/api/sim_enums.gd` | after 14 | `RiftPhase` |
| `sim/core/sim_state.gd` | after 75 | `rift_*` fields |
| `sim/defs/waves_config.gd` | `Wave` 29-77 (`WAVE_FIELDS` 32, parse 49-77); after `Flood` (~80-113) | `rift` field + parse; new `Rift` class (+ `Spawn` pair) |
| `sim/config.gd` | `_cross_checks` 124-126; new `_check_rifts` after `_check_sides` (304-337) | R1-R3 |
| new `sim/rules/rift_rules.gd` | - | `GAP`, `ROUTE_ID`, `band(map, base, floor_cells, near, spread)`, `spaced(grid, cells, gap)`, `split(n, k)`, `halve(n, lit)` |
| new `sim/core/systems/rift_system.gd` | - | `plan`, `on_wave_start`, `step`, `pending`, `debug_skip`, `on_dawn`, `preview`, `_lit`, `_rift_of`, `_floor_cells`, `_set_phase`, `_reset` (FloodSystem's shape) |
| `sim/core/systems/light_system.gd` | near `_in_cast` 322-331 | public `lit_by_towers(p) -> bool` |
| `sim/core/systems/barricade_system.gd` | `can_build_barricade` 69-93 (+ doc) | RIFT_SITE after IN_FLOOR |
| `sim/core/systems/spawn_system.gd` | `spawn_on_cells` 81-95 | `route_id := FloodRules.ROUTE_ID` param (flood callers unchanged) |
| `sim/core/simulation.gd` | vars 31-33; `_init` 51-52; `on_dawn` 638-648; `on_build_start` 655-657; `on_wave_start` 663-665; after `flood_debug_skip` 690-692; `snapshot` 977-983 | `_rift` (built after `_flood`, with `_light`, `_barricades`, `_spawn`); hooks; `rift_preview`, `rift_step`, `rift_pending`, `rift_debug_skip`; snapshot fields; `_rift_progress` |
| `sim/core/wave_director.gd` | `debug_fire_all` 109-115; `_spawn_due` 129-142; `_all_fired` 145-150 | `rift_debug_skip`; `rift_step` after `flood_step`; `and not sim.rift_pending()` |
| `sim/view/sim_snapshot.gd` | 33-42 | `rifts`, `rift_phase`, `rift_progress` |
| `ui/text/command_text.gd` | `TEXT` 9-44 | `RIFT_SITE` |
| `tests/route_source_test.gd` | 279-284 | stream count pin |

Read for context only: `FloodSystem` (whole, 198 lines); `BarricadeSystem.in_floor` 49-56,
`base_field` 59-60, `_is_channel` 265-272; `MapDef.walk_mask` 289-294, `side_of` 321-325;
`ChokepointMetric.c9_rift_sites` 196-219; `LightSystem._casters` 311-318; `SpawnSystem._enter`
142-181; `WalkField.route` 91-105; `tests/flood_test_base.gd` (fixture helpers `fcfg`, `fsim`,
`undrawn`, `replay_draws`).

## 11. Behaviours for LT-193 (one test each)

Fixture: a two-front v2 map (LT-190 §8's shape widened so the west has a fork in the band) with
`barricades.json` `floor_cells` 2 so the band fits; one land wave with a rift block.

1. Rift block parses; each bad key / duplicate type errors at its path (`Rift.parse`).
2. R1 rift on a sea wave; R2 type without land; R3 flying type (`_check_rifts`); errors after all older ones (`_cross_checks`).
3. Band = PATH cells of the land side in the cost window, no L / entry / sea-side cell (`RiftRules.band`).
4. Floor clamp: `near` 0 gives the band from `floor_cells`; no site below it (`RiftRules.band`).
5. Spaced set equals C9's greedy on the same cells and gap (`RiftRules.spaced`; cross-check with `c9_rift_sites` on a GenMap fixture).
6. Fewer spaced cells than `count`: that many sites, `RIFT_PLANNED.wanted` = count (`RiftSystem.plan`).
7. Draw is on RIFT and matches a replay of `randi_range` on a fresh RIFT generator (`RiftSystem.plan`).
8. RIFT draws identical with and without a light tower on a site (stream state and sites equal) (`RiftSystem.plan`).
9. Barricade commands by day do not move sites (`_replan_after` leaves rifts).
10. `build_barricade` on a site: RIFT_SITE (`can_build_barricade`).
11. Split 8 over 3 = 3, 3, 2; 2 over 3 = 1, 1, 0 (`RiftRules.split`).
12. Halving 1 -> 1, 5 -> 3, 6 -> 3, 0 -> 0 per site and type; unlit sites keep theirs (`RiftRules.halve`, `on_wave_start`).
13. A light tower appended to `state.towers` at night (and a lift moving one) leaves `rift_lit` / counts unchanged (`on_wave_start` only).
14. `rift_preview()` at the last BUILD tick equals the spawned counts per site and type (`Simulation.rift_preview`, `step`).
15. Day preview updates after build / sell of a light tower (`rift_preview`).
16. Timeline: RIFT_OPENED at `at_s`, creature due ticks `a + j*O/m`, RIFT_CLOSED at `a + O`; `open_s` 0 on one tick (`step`).
17. Rift creatures: route id `"rift"`, route starts at the site, no pack roll, no SPAWN draw (`spawn_on_cells`).
18. Wave does not clear before the last rift spawn; `debug_end_night` clears it (`pending`, `debug_skip`).
19. Dawn with the rift still open: RIFT_CLOSED cut true, state cleared (`on_dawn`).
20. A wave without rift: no RIFT draw, no rift event, `rift_*` untouched (`plan` guard).
21. Golden replay / trace unchanged; stream pin 11 (existing tests).

## 12. Candidate controls (revert code, the test must fail)

1. `halve`: `n / 2` instead of `(n + 1) / 2` -> 12 (1 -> 0).
2. `on_wave_start`: skip storing lit; `step` / `rift_preview` call `_lit` live -> 13.
3. `plan`: draw from the band (not `spaced`) -> 5/7.
4. `plan`: skip the draw when a site is lit (light reorders) -> 8.
5. `band`: drop `maxi(floor_cells, near)` -> 4.
6. `can_build_barricade`: drop the RIFT_SITE check -> 10.
7. `_all_fired`: drop `rift_pending` -> 18.
8. `rift_preview` BUILD: unhalved counts -> 14.

## 13. Owner questions

- **Q1. Band field.** (a) Base field, no barricade weight (Recommended): equals C9's field, so
  C9's guarantee holds and the draw depends on nothing the player does; risk: a barricade in the
  band cannot push rifts away. (b) The dawn field with standing barricades' weight (§3.1's
  wording): barricades shape where rifts tear; risk: C9 no longer guarantees the sites, and
  the draw depends on earlier days' barricades.
- **Q2. Where the sim's `gap` lives.** (a) `RiftRules.GAP = 2`, a test pins it equal to
  `MapGenParams.new().rift_gap` (Recommended): one number, no data key; risk: a lab change needs
  code. (b) Optional `"gap"` key in the rift block, default 2: lab-tunable; risk: a wave with a
  bigger gap than C9's loses the guarantee.
- **Q3. A rift wave with 0 sites** (band empty on a far `near`). (a) Its creatures enter at the
  wave's first group route (as the flood's no-cell fallback, Q5 of LT-179) (Recommended): the
  wave keeps its HP budget; risk: they come from the edge, not a rift. (b) They are dropped:
  simple; risk: a data slip silently weakens the wave.
- **Q4. Flying rift types (night-gaunts).** (a) Load error R3 (Recommended): one walk rule, as
  the flood; risk: gaunts cannot come from rifts. (b) Allowed, flying straight from the site to
  L: more variety; risk: a new route shape to test and draw.
- **Q5. Shadow towers on a site.** (a) Ignored: only `casts_light` coverage counts
  (Recommended, §3.1 wording); risk: differs from the tower rule where light and shadow cancel.
  (b) Net light as towers (light and shadow cancel): consistent with LT-70; risk: a shadow tower
  next to a site undoes the player's light tower.
