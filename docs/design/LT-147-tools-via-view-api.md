# LT-147: tools reach the sim only through sim/view and sim/api

Source: LT-132 G17, owner: "Ужесточить: tools только через view/api". Base: `release-0.17.0`
(`bfce335`). Design slice S1; no code changes here.

Goal: the five tools rows of `G17_KNOWN_VIOLATIONS` (`tests/architecture_guard_test.gd:599-603`)
go to zero, golden output stays byte-identical, and the owner decides whether the remaining
`tools` allow entries (sim root, defs, grid, rules, mapgen) stay.

## 1. Every sim use in tools/, classified

Method: every `class_name` under `sim/` (68 classes) grepped as a word in `tools/**/*.gd`, plus
every member access on a `Simulation` value (`sim.`, `st := sim.state`). g-mesh does not index
GDScript, so this is grep. Classes: **R** read model (state/entities), **C** command,
**D** config-def (immutable data), **G** generator, **Q** rule query (a sim answer that is not
state: light, routes, upgrade targets), **K** construction.

### tools/bot_runs.gd (G17 rows: Simulation, SimTower, WaveDirector)

| line | symbol | class |
|---|---|---|
| 85 | `var _cfg: GameConfig` | D (sim root) |
| 178 | `Simulation.new(_cfg, run_seed)` | K, **violation** (sim/core) |
| 179 | `sim.set_spawner(WaveDirector.new(_cfg.waves))` | K, **violation** (sim/core) |
| 181 | `sim.debug_reveal_fakes = OS.is_debug_build()` | K (debug flag) |
| 184, 205, 228-244, 255-259, 309-327 | `st := sim.state`: `tick, outcome, sanity, sanity_cap, sanity_state, lighthouse_hp, lighthouse_level, gold, towers, enemies` | R (SimState, sim/core; no class named, so G17 cannot see it) |
| 230-237, 316-322 | `st.towers[i].post / lit / shadowed / def.id / branch / level` | R (SimTower fields) |
| 244-245 | `sim.reserve_of(t)` (t: SimTower) | Q |
| 246-249 | `sim.debug_is_fake(e)` over `st.enemies` (dead ones of this tick included) | R (debug) |
| 251 | `sim.drain_events()` | R (events, sim/api type) |
| 253 | `_event_sink.call(sim, evs)` | test hook (golden, crew/bot tests) |
| 255-305 | `SimEvent.Type.*`, `ev.data` | R (sim/api, allowed) |
| 228-314 | `SimEnums.Outcome / SanityState` | sim/api, allowed |
| 269 | `sim.tower_by_id(ev.id)` | R (returns SimTower) |
| 320 | `TowerDef.LEVEL_COUNT` | D (sim/defs) |
| 225, 353 | `_cfg.economy.relic_ids()`, `_cfg.waves.waves.size()` | D |
| 376-377 | `_beam_lit(sim: Simulation, t: SimTower)`: `sim.light_at(t.centre(), t.id)` | Q, **violation** (SimTower, Simulation) |
| 149 | `ConfigLoader.load_dir` | io, allowed |

### tools/bot/bot_placement.gd (G17 row: Simulation)

| line | symbol | class |
|---|---|---|
| 17, 57, 80 | `cfg: GameConfig`, `sim: Simulation` params | D / **violation** |
| 19 | `sim.planned_route_cells()` | Q |
| 24-31 | `cfg.towers[id].levels[0].range_cells/min_range`, `cfg.map.grid.cells()/distance`, `m.is_buildable` | D (defs, grid) |
| 43 | `sim.state.tower_at.has(cell)` | R |
| 58-59 | `TowerDef`, `TowerDef.Level` | D (sim/defs) |
| 62-65 | `sim.state.towers`: `o.def.kind`, `o.stats().acts()`, `o.centre()` | R |
| 65 | `LightRules.covers(sim.config.map.grid, ...)` | Q (sim/rules) |
| 72, 81 | `sim.light_at(sim.config.map.grid.centre(cell))` | Q |

### tools/bot/bot_strategies.gd (G17 row: Simulation)

| line | symbol | class |
|---|---|---|
| 15 | `var cfg: GameConfig` | D |
| 27, 43, 55, 111, 122, 129, 137, 146, 158, 173, 187, 198 | `sim: Simulation` params | **violation** |
| 48 | `sim.state.sanity_cap` | R |
| 57 | `sim.buy_sanity()` | C |
| 58, 104 | `sim.state.phase == SimEnums.Phase.*` | R |
| 63 | `sim.sell_relics()` | C |
| 69-70 | `sim.state.oil`, `sim.buy_oil()` | R, C |
| 74 | `sim.upgrade_lighthouse()` | C |
| 80, 92 | `sim.upgrade_tower(id, branch)` | C |
| 97 | `sim.build_tower(id, cell)` | C |
| 105 | `sim.call_wave()` | C |
| 113 | `sim.lighthouse_upgrade_cost()` | Q |
| 116 | `sim.upgrade_target(sim.tower_by_id(id), branch)` | Q (entity-taking) |
| 123 | `sim.flare_cost_oil()` | Q |
| 134 | `sim.fire_flare()` | C |
| 139-141 | `sim.state.towers[i].post` | R |
| 148-150 | `sim.state.enemies[i].is_live()` | R |
| 159, 165, 190-191 | `sim.crew_reserve()` | Q |
| 166 | `sim.deploy(kind, cell)` | C |
| 183 | `sim.hire(kind)` | C |
| 204-224 | `sim.state.towers`, `sim.upgrade_branches(t)`, `sim.upgrade_target(t, b)`, `sim.reserve_delta(def_id, t.stats(), target)`, `t.def.id`, `t.id` | R, Q |
| 159-166, 176-180 | `cfg.crew_on()`, `cfg.crew.crews`, `cfg.crew.post_of(kind)` | D |

### tools/bot/strategy_table.gd

| line | symbol | class |
|---|---|---|
| 67 | `check_towers(cfg: GameConfig)` | D |

### tools/mapgen/mapgen_report.gd (no G17 row)

| line | symbol | class |
|---|---|---|
| 30-35, 155, 239, 248 | `MapGenParams` (`p1_small/p1_large/from_dict`) | G (sim/mapgen) |
| 112, 118 | `MapGenerator.REASON_ORDER` | G |
| 155-183, 212 | `MapGenerator.GenResult`, `.attempt`, `.check`, `.cap_error` | G |
| 164 | `MapRng.attempt_seed` | G |
| 196 | `MapGenerator._land_components` | G, **private member across files** (side finding, §6) |

### tools/proto/map_viewer.gd (no LT-147 row; its DebugArgs row is LT-146's)

| line | symbol | class |
|---|---|---|
| 20-25, 134, 157 | `GenMap.Terrain.*`, `GenMap.NO_CELL` | G |
| 33, 44, 48 | `MapGenParams` | G |
| 37, 98, 114 | `MapGenerator.GenResult`, `MapGenerator.generate` | G |
| 167 | `_tile(grid: GridTopology, ...)` | D (sim/grid) |

### tools/golden/regen.gd, tools/balance/ (no sim use)

`regen.gd` names only `GoldenRuns` (tests/, allowed); the sim runs inside `tests/golden_runs.gd`
through `tools/bot_runs.gd` (`make_bot`, `bot_run`: golden_runs.gd:310-337). `tools/balance/`
is Python and drives `tools/bot_runs.gd` as a process (`balance.py:34, 241`); its contract is
the RUN/SUMMARY lines.

### Tests that call the bot with a live Simulation (they change with the bot)

| file | call sites | what |
|---|---|---|
| tests/bot_upgrade_test.gd | 75 | `Strategies.*(sim, ...)`, `Placement.*(cfg, sim, ...)`, `_beam_lit(sim, SimTower)`, `_event_sink` (559: calls `sim.debug_set_sanity`) |
| tests/strategy_table_test.gd | 27 | `order/act/cap_allows/next_upgrade/night_flare(sim, ...)` |
| tests/crew_bot_test.gd | 6 | `hire_reserve/act/next_upgrade/tower_count(sim)`, `_event_sink` (199: reads `sim.state.towers`, `sim.tower_by_id`) |
| tests/sim_rule_queries_test.gd | 6 | `_beam_lit(sim, rifle)`, `Placement.in_shadow_radius(s2, cell)` |
| tests/golden_runs.gd | 2 | `Recorder.sink(p_sim: Simulation, events)` (84), `bot_run` (332-337) |

## 2. Proposed surface: `SimDriver` in sim/view

The five rows have three causes: the bot **constructs** the sim (Simulation, WaveDirector),
**holds** it as its handle (Simulation in 15 signatures) and **reads entities** (SimTower,
`sim.state`). One class covers all three: a handle on a running Simulation whose API speaks only
sim/api (commands, events, enums), sim/view (SimSnapshot, TowerRecord) and sim/defs types.

Placement: `sim/view/sim_driver.gd`. sim/view may already name sim/core (G17_ALLOW
`"sim/view"`), tools may already name sim/view, so no G17 table row changes for the driver
itself. Alternative considered: a new block `sim/port`; benefit, sim/view stays a pure read
model; risk, a new G17_BLOCK_OF_DIR row, a G17_ALLOW row and a `tools` entry for one file.
Rejected for one file; the driver is "the read model plus the command door", which is what
sim/view is for a non-scene client.

```gdscript
class_name SimDriver
extends RefCounted
## LT-147: the one handle a tool holds on a running Simulation (tools only via view/api).
## Reads go through snapshot() (a SimSnapshot, rebuilt after step() or an OK command) and
## the id/value queries below; writes only through issue(). Names no entity in its API.

var config: GameConfig:  ## the shared immutable config (read-only)
	get: return _sim.config
var _sim: Simulation
var _snap: SimSnapshot = null  ## null: stale
var _prev: SimSnapshot = null  ## the last built one, passed as `prev` (TowerRecord reuse)

static func start(cfg: GameConfig, run_seed: int, reveal_fakes := false) -> SimDriver
	# Simulation.new(cfg, run_seed); set_spawner(WaveDirector.new(cfg.waves));
	# debug_reveal_fakes = reveal_fakes. Same order as bot_runs.gd:178-181 today.
static func wrap(sim: Simulation) -> SimDriver  ## tests: a driver on a sim the test built
func simulation_for_tests() -> Simulation       ## tests only; denied in tools/ (§3, G16)

func step() -> void                              ## _sim.step(); marks the snapshot stale
func drain_events() -> Array[SimEvent]
func issue(name: String, args: Array) -> SimCommand.CommandResult  ## Simulation.issue; OK -> stale
func snapshot() -> SimSnapshot                   ## cached until stale; _sim.snapshot(_prev)

# rule queries: ids and values in, defs/values out
func planned_route_cells() -> Array[Vector2i]
func light_at(p: Vector2, skip_id := -1) -> Dictionary
func upgrade_branches_of(tower_id: int) -> PackedStringArray
func upgrade_target_of(tower_id: int, branch := "") -> TowerDef.Level
func reserve_of_id(tower_id: int) -> float       ## _sim.reserve_of(_sim.tower_by_id(id))
func reserve_delta(def_id: String, from: TowerDef.Level, to: TowerDef.Level) -> float
func lighthouse_upgrade_cost() -> int
func flare_cost_oil() -> int
func crew_reserve() -> Dictionary
func reveals_fakes() -> bool
func debug_fake_ids() -> PackedInt64Array        ## every fake in state.enemies, dead ones of
                                                 ## this tick too (today's count); empty unless reveal
# only with option B/C of §4 (tools lose sim/rules):
func light_covers(cell: Vector2i, range_cells: float, p: Vector2) -> bool
```

Design points, each a golden or RUN-line risk:

- **Commands through `issue(name, args)`**, not typed forwarders: `Simulation.issue` runs the
  same public method (checked and logged the same way, simulation.gd:580-587), so the command
  log and events are unchanged; the driver does not grow when a command is added. Arg types
  the bot passes match COMMANDS: `build [String, Vector2i]`, `upgrade [int, String]`,
  `sell_relics [""]` (today `sell_relics()` defaults `kind := ""`), `hire [String]`,
  `deploy [String, Vector2i]`, the rest `[]`.
- **Snapshot staleness.** Inside `act()` the bot reads state after each purchase (oil loop,
  `tower_at` in `best_cell` after a build or deploy). The cache goes stale on `step()` and on
  every `issue()` that returns OK (a refused command changes nothing, simulation.gd:576-579), so a
  tool can never read a stale one. Tests that write the sim directly wrap a fresh driver per
  call (`SimDriver.wrap(sim)`), so they never hold a stale cache either.
- **Equal reads.** `snapshot().towers` = all `state.towers` (no filter, simulation.gd:860-862);
  `snapshot().enemies` = the live ones, which is exactly `live_count`'s filter; TowerRecord
  carries `id, def, cell, centre, level, branch, stats, post, lit, shadowed`
  (tower_record.gd:9-22), all the bot reads; `snapshot().tower_at(cell)` replaces
  `state.tower_at.has(cell)`; `snapshot().tower(id)` replaces `tower_by_id`. The fake count is
  the one read a live-only snapshot would change (a fake that spawns and dies in one step is in
  `state.enemies` until compaction, spawn_system.gd:259), hence `debug_fake_ids()`.
- **G6a.** The driver calls `_sim.drain_events()` under sim/; `G6_DRAIN_HOMES`
  (architecture_guard_test.gd:787) gains `res://sim/view/sim_driver.gd`. The tools stay the
  one consumer per drain (the driver only forwards).
- **Cost.** One snapshot per tick in `_play` (enemy records each tick; towers shared via
  `prev`). The code slice measures it (§5); gate +25% wall time on the bot run.

### Bot changes (shape)

- `bot_runs._play`: `var sim := SimDriver.start(_cfg, run_seed, OS.is_debug_build())`; each
  read of `st.*` becomes `sim.snapshot().*` read once per tick into a local `snap`; reserve sum
  over `snap.towers` with `reserve_of_id(t.id)` (same order, same float sum); fakes from
  `debug_fake_ids()`; shooter from `snap.tower(ev.id)`; `_event_sink.call(sim, evs)` now passes
  the driver.
- `_beam_lit(sim: SimDriver, t: TowerRecord)`: `sim.light_at(t.centre, t.id)`.
- `bot_strategies` / `bot_placement`: param type `SimDriver` (name `sim` kept, small diff);
  `sim.state.X` -> `sim.snapshot().X`; commands -> `sim.issue("build", [id, cell])` etc.;
  `upgrade_target(t, b)` -> `upgrade_target_of(t.id, b)`; `upgrade_branches(t)` ->
  `upgrade_branches_of(t.id)`; `sim.config.map.grid` -> `cfg.map.grid` (the same object:
  Simulation keeps the config it was given).
- Tests: a helper per file (`SimDriver.wrap(sim)` at each call site); sinks take
  `(drv: SimDriver, evs)` and use `drv.simulation_for_tests()` where they need the live sim
  (golden `Recorder.sink`, crew_bot_test:199, bot_upgrade_test:559).

## 3. G17 tools row after the change, and the text guard

`G17_KNOWN_VIOLATIONS`: rows 599-603 deleted (Simulation x3 files, SimTower, WaveDirector).
After LT-146 and LT-147 no tools row is left.

`G17_ALLOW["tools"]` (architecture_guard_test.gd:558), by the option chosen in §4:

| option | tools row |
|---|---|
| A (keep) | `["io", "sim", "sim/api", "sim/defs", "sim/grid", "sim/mapgen", "sim/rules", "sim/view", "tests"]` (unchanged) |
| B (recommended) | `["io", "sim", "sim/api", "sim/defs", "sim/grid", "sim/mapgen", "sim/view", "tests"]` |
| C | B, with `sim/mapgen` and `sim/grid` only for the generator tools (split block, §4) |
| D | `["io", "sim/api", "sim/view", "tests"]` |

G17 is a class-name scan: it cannot see `sim.state`, an untyped `var s = drv.simulation_for_tests()`
or a `get("state")`. "Tools only via view/api" therefore also needs the G16 text guard on tools:
`G16_DIRS` (architecture_guard_test.gd:1601) gains `res://tools`, its comment at 1596-1600
("tools/ is out of scope: bots are players with full rules access") is replaced by the LT-132
owner decision, and `G16_DENY` gains `\bsimulation_for_tests\s*\(`. After the bot change no
tools line matches G16_DENY (`upgrade_branches_of(` / `upgrade_target_of(` do not match
`upgrade_branches\s*\(`); the code slice confirms with the guard run. This is part of LT-147's
scope, not a new owner question: without it the G17 rows could be "fixed" by deleting type hints.

## 4. Owner decision: do tools -> sim root, defs, grid, rules, mapgen stay allowed?

What tools use there today: sim root `GameConfig` (5 type hints; the bot reads `cfg.towers`,
`cfg.map`, `cfg.waves`, `cfg.economy`, `cfg.crew`); defs `TowerDef` (3: `LEVEL_COUNT`,
`TowerDef.Level`); grid `GridTopology` (1, map_viewer) and `cfg.map.grid.*` calls; rules
`LightRules.covers` (1, bot_placement.gd:65); mapgen 20+ uses in the two generator tools.
For comparison, `ui` is allowed sim root + defs, `scenes/board` also grid + rules.

- **A. Keep all five allowed.** Benefit: no work beyond §2; config and defs are immutable
  data, grid/rules are pure functions, mapgen is a pure generator whose report and viewer are its
  own dev tools. Risk: "only via view/api" holds for runtime state only; a bot may call any
  rule function and drift into a rule copy (G1 still bans copies of named constants).
- **B. Drop sim/rules, keep data (root, defs, grid) and the generator (mapgen). (Recommended)**
  Benefit: tools see runtime state, commands and rule answers only through the driver, data
  only as data; one call site moves (`LightRules.covers` -> `SimDriver.light_covers`, forwarded
  by a new `Simulation.light_covers` because sim/view may not name sim/rules). Risk: one
  forwarder on the 1000-line facade; mapgen tools still name a sim block directly (as a library
  call, not a runtime).
- **C. B plus split tools into two blocks**: `tools/bot` (+ `tools/` root) -> io, sim, sim/api,
  sim/defs, sim/grid, sim/view, tests; `tools/mapgen` + `tools/proto` -> sim/mapgen, sim/grid,
  io (DebugArgs after LT-146). Benefit: each tool names only what it is for; a bot
  calling the generator fails. Risk: two more G17_BLOCK_OF_DIR/G17_ALLOW rows, and every new
  tools/ folder must pick a side; little gain today (no bot calls mapgen).
- **D. Full tightening: tools -> io, sim/api, sim/view, tests only.** Benefit: the literal
  two-door rule. Risk: GameConfig and TowerDef must be re-exported or the bot goes untyped (the
  class scan then sees nothing, i.e. a cosmetic pass); the generator tools need a sim/view
  façade over sim/mapgen; mapgen/proto tooling gains a layer for no runtime reason. Largest
  churn, weakest real gain.

Recommendation: **B**. The owner's concern (LT-132) is tools reaching the runtime; data and the
pure generator are not runtime, while a rule call from a bot is the one remaining way to compute
a sim answer outside the sim.

**Owner decision (2026-11-29):** "B: убрать sim/rules (Recommended)". The code slice implements B.

## 5. Edit map for the code slice (S2)

Starts after LT-146 merges (rebase on the release branch first). Functions to change:

| file | function / site | lines (release-0.17.0) |
|---|---|---|
| sim/view/sim_driver.gd (+ `.uid` from the Godot import) | new, §2 | new |
| sim/core/simulation.gd | `light_covers` (option B/C only), next to `light_at` | after 954-955 |
| tools/bot_runs.gd | header doc | 16-17 |
| tools/bot_runs.gd | `_event_sink` doc | 93-95 |
| tools/bot_runs.gd | `_play` | 177-349 |
| tools/bot_runs.gd | `_beam_lit` + doc | 372-377 |
| tools/bot/bot_placement.gd | `best_cell`, `cast_term`, `in_shadow_radius` | 13-81 |
| tools/bot/bot_strategies.gd | `order`, `cap_allows`, `act`, `lighthouse_next`, `bot_oil_target`, `night_flare`, `tower_count`, `live_count`, `night_posts`, `hire_reserve`, `_reserve_total`, `next_upgrade` | 22-224 |
| tests/architecture_guard_test.gd | `G17_ALLOW["tools"]` + comment | 557-558 |
| tests/architecture_guard_test.gd | `G17_KNOWN_VIOLATIONS` tools rows | 599-603 |
| tests/architecture_guard_test.gd | `G6_DRAIN_HOMES` | 787 |
| tests/architecture_guard_test.gd | G16 comment, `G16_DIRS`, `G16_DENY` | 1594-1609 |
| tests/golden_runs.gd | `Recorder.sink`, `bot_run`, `make_bot` doc | 60-95, 310-337 |
| tests/bot_upgrade_test.gd | 75 call sites (§1), `_strat`/`_bot` helpers | 48-75, call sites |
| tests/strategy_table_test.gd | 27 call sites, `_strat` | 85-130, call sites |
| tests/crew_bot_test.gd | 6 call sites, sink | 49-70, 117-227 |
| tests/sim_rule_queries_test.gd | `_beam_lit` / `in_shadow_radius` calls | 385-408 |

Read for context (not to change): `Simulation.issue/_check/COMMANDS` (simulation.gd:554-637),
`Simulation.snapshot` (850-886), `light_at` (954), `upgrade_branches_of/upgrade_target_of`
(282-300), `reserve_of` (782), `debug_is_fake_id` (995); `SimSnapshot` (sim_snapshot.gd);
`TowerRecord` fields (tower_record.gd:9-22); G16 tests (architecture_guard_test.gd:1534, 1625, 1641);
`SpawnSystem` compaction (spawn_system.gd:259) for the fake count.

New tests (tests slice): SimDriver unit tests: snapshot goes stale on step and on an OK issue,
not on a refused one; `start` equals `Simulation.new + WaveDirector` (same digest after N ticks);
`debug_fake_ids` empty without reveal. Controls: (1) make `issue` keep the cache on OK -> a
bot_upgrade_test placement test fails; (2) drop `res://tools` from G16_DIRS and add
`var s = drv.simulation_for_tests().state` to a tools file in the throwaway worktree -> G16 passes
(the control that shows G16 is what catches it; the reverse with tools in G16_DIRS must fail).

### Checks that the behaviour did not change

1. **Golden, byte-identical.** On the code branch: `scripts/golden-regen.sh`, then
   `git status --porcelain tests/fixtures/golden_digests.json tests/fixtures/golden_trace/`
   must print nothing (regen rewrites the files from the bot runs; any command or event
   difference shows as a diff). The golden replay test in `scripts/test.sh` checks the same
   without rewriting. Never commit a regenerated fixture in this task.
2. **RUN lines identical** (balance lab contract, not covered by golden: fakes, reserve_peak,
   lit_shots are RUN-only). Before (release branch tip) and after, in one background script:
   `$GODOT --headless --path . -s res://tools/bot_runs.gd -- --seeds=3 --out=<f>` and
   `cmp` the two SUMMARY files.
3. **Cost.** The same two runs under `/usr/bin/time -p` with `uptime` recorded; report
   `real/user/sys` both ways. Above +25% wall: stop and report (fallback: a towers-only read on
   the driver for the per-tick metrics), do not tune silently.

## 6. Overlaps and side findings

- **LT-146** (DebugArgs scenes/ -> io/) deletes the `map_viewer.gd`/`DebugArgs` row at
  architecture_guard_test.gd:597-598, the line right above LT-147's rows 599-603: same hunk,
  so S2 rebases after LT-146 merges and re-reads the line numbers. LT-146 may also touch
  `G17_ALLOW["tools"]` if it changes what io names; S2 applies the §4 option to whatever row
  is there.
- **LT-145** (Simulation.COMMANDS/QUERIES -> sim/api): `SimDriver.issue` forwards to
  `Simulation.issue`, so moving the table does not touch the driver; once a QUERIES table
  exists in sim/api, the driver's hand-written queries (§2) should become one
  `query(name, args)` forwarder over it, and its names are the tools' query vocabulary. Whichever
  of LT-145/LT-147 lands second does that fold. LT-145 also edits the `command_text.gd` row
  (589-590), not adjacent to ours.
- **ui/ holds Simulation** (rows 585-588, Fable L8/M7): SimDriver is a candidate handle for that
  fix too; out of scope here.
- **Side finding:** `tools/mapgen/mapgen_report.gd:196` calls the private
  `MapGenerator._land_components`, and `generate_timed` (155-181) copies `MapGenerator.generate`'s
  loop to time it. Not a G17 edge (mapgen is allowed); a candidate follow-up (make it public,
  or give the generator a timing hook) under any option of §4.
