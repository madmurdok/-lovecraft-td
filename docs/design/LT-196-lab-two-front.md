# LT-196: lab two-front variant (centre-kill share, lit-rift share, wave reached)

Design note (LT-196/S1), docs only. Branch `feat/LT-196-lab-two-front` off `release-0.23.0`
(440b69b). Implements LT-168 §6.2 T12 against §4.4; it must make T13's sweeps (LT-197: `near`,
rift `count`, `sink_pct`, the side table vs an all-sea control) expressible as plain variant files.
Pattern: LT-182 §3 (`files` key, exporter, one shipped map variant).

**Acceptance.** The lab runs a two-front variant and reports centre-kill share, lit-rift share and
wave reached; every existing variant's RUN lines are byte-identical.

**Facts the design leans on (read).**

- `SimEvent.SHOT` (id = the shooting tower or post, `data.hits` = enemy ids) is emitted right
  before `apply_damage` (`combat_system.gd` 348/351, 403/406); `BLAST` (`data.tower`, `data.hits`)
  right before its `apply_damage` (539/543). `DIED` carries only `{source}` = the tower **def** id
  (not the tower id), `"debug"`, a post id or a bleed source (`apply_damage` 109-135). So the
  killing tower is not in the event; the harness must attribute it.
- Fakes can `DIED` (`_on_enemy_killed` returns early for `is_fake`, 145); the harness already reads
  `sim.debug_fake_ids()` every tick (debug builds; the lab runs debug).
- `RIFT_OPENED {wave (1-based wave_index), cells, lit: Array[bool], counts: Array[Dictionary]}`,
  a 0-site wave adds `route_row {route, counts, lit: false}` with empty `cells/lit/counts`
  (`sim_event.gd`, `rift_system.gd` 137-145). `lit` is the freeze-time flag (LT-192 §5).
- `WavesConfig.Rift.spawns: Array[Spawn]` (`waves_config.gd` 121-131) holds the unhalved totals.
- `ChokepointMetric.within(grid, a, b, r)` (`chokepoint_metric.gd` 294) and
  `MapGenParams.two_front().tower_range` (= R, the rifleman L1 range, 3.0) are the tools the generator's
  **centre overlap** (LT-168 §4.2) uses. The lab's "centre" is within R of `L`, not the generator's
  overlap (cells within R of both trunks): same R, different set (LT-196/S3 review).
- `MapDef.two_front`, `MapDef.lighthouse`, `MapDef.grid` (`map_def.gd` 45, 50, 57).
- Wave reached already exists in `balance.py`: `_end_wave(run)` (330) = `waves_survived` for a won
  run, `waves_survived + 1` otherwise; `waves_table` prints its mean. No bot change is needed for it.
- `export_map.gd` on `--preset two_front` today writes every group `route` cycling **all** ids
  (land and sea) and no `side`: the file fails to load (X2 missing side, X1 route of the other
  side). So the exporter must change for a two-front pair.
- `data/waves.json` has no `side`, `flood` or `rift`; `data/enemies.json` has no `fronts` yet (T14),
  so every type loads on both sides today (waves 9-10's shoggoth + Deep One conflict, LT-168 §2.3,
  does not fail to load until T14 sets fronts).
- Patch selectors (`_select`, 89): `"side=land"` addresses every land wave, so a sweep of a rift
  key on all land waves is one patch line.

## 1. Metrics: exact definitions

All three are reported per variant x strategy and pooled over all strategies ("all" column).
New RUN keys exist **only on a two-front config** (§3).

### 1.1 Centre-kill share

- **Attribution (harness).** `hit_centre: Dictionary` enemy id -> bool, per run. On each `SHOT`:
  look up `st.tower(ev.id)` (already done for `lit_shots`); if not null, for every id in
  `ev.data["hits"]` set `hit_centre[id] = _is_centre(cell)`. On each `BLAST`: same with
  `ev.data["tower"]`. "The last tower that hit the enemy gets the kill" (direct shots exact: SHOT
  precedes its DIED in the same drain; bleed, ally and trait kills go to the last tower hit).
- `_is_centre(cell) = ChokepointMetric.within(_cfg.map.grid, cell, _cfg.map.lighthouse, R)`,
  `R = MapGenParams.two_front().tower_range`, read once at the first two-front `_play`, never typed.
  Posts count as towers (they emit SHOT; default `crew_reserve` 0 deploys none).
- **On `DIED`** of enemy `e` (source not `"debug"`, `e` not in the run's seen fake ids): if
  `hit_centre.has(e)`: `tower_kills += 1`, and `centre_kills += 1` when `hit_centre[e]`. A kill
  with no recorded hitter (never hit by a tower) is in neither count.
- **RUN keys:** `"centre_kills"`, `"tower_kills"` (ints).
- **Share** (balance.py): pooled `sum(centre_kills) / sum(tower_kills)` over the cell's runs, as a
  whole percent. `sum(tower_kills) == 0` (or no run carries the key) -> `-`. Pooled, not a mean of
  per-run ratios: a run with 3 kills must not weigh like one with 300.

### 1.2 Lit-rift share

- **Count (harness)** on each `RIFT_OPENED`: `rift_sites += data.cells.size()`,
  `rift_lit += count of true in data.lit`. A 0-site wave (`route_row`) adds 0 sites.
- Also on `RIFT_OPENED` (cheap, same event; LT-168 §4.4 "rift creatures spawned vs base"):
  `rift_spawned += sum of every counts dict's values` (plus `route_row.counts` when present);
  `rift_base += sum(s.count for s in _cfg.waves.waves[data.wave - 1].rift.spawns)`.
- Counted at open, not at freeze: a run lost between wave start and `at_s` does not count that
  wave's sites (no event exists at freeze; the lit flag in `RIFT_OPENED` is the frozen one).
- **RUN keys:** `"rift_sites"`, `"rift_lit"`, `"rift_spawned"`, `"rift_base"` (ints).
- **Share:** pooled `sum(rift_lit) / sum(rift_sites)`, percent; `sum(rift_sites) == 0` -> `-`
  (e.g. the all-sea control). The spawned/base row prints `spawned/base` sums, `-` when base 0.

### 1.3 Wave reached

- `_end_wave(run)` per run (no new RUN key): won = `waves_survived`, lost/timeout =
  `waves_survived + 1`. Cell: `mean/median` to one decimal over runs carrying `waves_survived`.
- **Non-saturating pair:** wave reached saturates at the last wave when every run wins; the
  existing `hp_table` (lighthouse HP left, LT-116) covers that end, and both shares are ratios
  that move with no run outcome flipping. The report keeps both tables.

## 2. Variant shape and data

### 2.1 Exporter (`tools/mapgen/export_map.gd`)

On a two-front map (`res.map.two_front`) the exporter writes a loadable waves file:

- **No group `route`** (the sim's LT-190 §4 round-robin over the side's routes does it); `cycle_routes`
  stays for one-front maps only.
- **`side` per wave** from `--sides auto|land|sea|<csv>`: `auto` (default) = LT-168 §2.3's
  mechanical rule, `sea` if any group's type is `deep_one`, else `land` (4 land / 6 sea today);
  `land`/`sea` = every wave; a csv of `land`/`sea` must have one item per wave (else exit 2).
- **`rift` on every land wave** (not on sea waves, R1). The block's fixed keys come from
  `DEFAULT_RIFT` = LT-168 §3.1's `{"count": 3, "near": 12, "spread": 4, "at_s": 10, "open_s": 8}`
  (a const citing §3.1). **Spawns scale per wave** (owner Q1, "Масштаб по волне"):
  `spawns = [{"type": "hybrid", "count": h}]` with
  `n` = the wave's total group creatures (sum of `groups[*].count`), divisor `d` = `--rift-per`
  (default 4, int >= 1), and

  `h = max(1, (n + d / 2) / d)` (integer division; = `round(n / d)` with halves up, i.e. k = 1/4).

  No upper cap (the largest land wave gives 14). Rift creatures are **added** to the wave (its
  groups are not reduced), as LT-168 §3.1 states. `hybrid` because it is the one existing type
  allowed on land after T14 that every land wave already fights (Q4 of LT-168).
  Result on `data/waves.json` (release-0.23.0) with `--sides auto` (land = waves 1, 4, 5, 7):

  | Wave | Groups (type x count) | n | hybrids h (d = 4) | split over 3 sites (largest remainder) |
  |---|---|---|---|---|
  | 1 | cultist 8 + 4 | 12 | 3 | 1, 1, 1 |
  | 4 | hybrid 12, night_gaunt 10 | 22 | 6 | 2, 2, 2 |
  | 5 | hybrid 6 + 5 + 9, night_gaunt 9 + 7 | 36 | 9 | 3, 3, 3 |
  | 7 | shoggoth 1, cultist 30, hybrid 16, night_gaunt 8 | 55 | 14 | 5, 5, 4 |

  (n computed from the file, not typed; the code slice's test recomputes it.)
- **`--rift <json object>`** overrides keys of `DEFAULT_RIFT` (`count`, `near`, `spread`, `at_s`,
  `open_s`; unknown key exit 2). If it contains `spawns`, that list is written verbatim on every
  land wave and the scaling is off (`--rift-per` together with `--rift` `spawns`: exit 2). To vary
  rift strength, re-export with `--rift-per 2` (x2) / `8` (/2).
- `--params <json object>`: `MapGenParams.from_dict(d, preset)` overrides (errors exit 2), for the
  `sink_pct` sweep maps. `--name <stem>`: output stem (default `<preset>_s<N>`).
- `--sides`/`--rift` on a one-front preset: exit 2 (they mean nothing there).
- One-front output is byte-identical to today (`lt182_v2_small`'s files re-export unchanged).

### 2.2 Shipped files

- `tools/balance/maps/two_front_s<N>.map.json`, `two_front_s<N>.waves.json` (`--sides auto`),
  `two_front_s<N>_allsea.waves.json` (`--sides sea --name two_front_s<N>_allsea`; its duplicate
  map file is checked equal and not committed). `N` = the first seed from 1 whose export succeeds
  and whose files load with `ConfigLoader` (the code slice states it and the attempts).
- `variants/lt196_two_front.json`:
  `{"description": "LT-196: generated two-front map (seed N), side table auto (LT-168 §2.3), rift
  §3.1 block on land waves, hybrids = round(n/4) per wave", "files": {"map.json": "two_front_s<N>.map.json", "waves.json":
  "two_front_s<N>.waves.json"}}`. No `bot` patch: the shipped table (barricade policy off) so the
  first numbers have one new factor.
- `variants/lt196_two_front_allsea.json`: same map, `"waves.json": "two_front_s<N>_allsea.waves.json"`.
  This is LT-197's **all-sea control**: same map and groups, every wave from the sea, no rifts.

### 2.3 How LT-197's sweeps are written (no code)

| Sweep | x2 / /2 variant body (on top of `lt196_two_front`'s `files`) |
|---|---|
| rift `near` 12 | `"patch": {"waves.json": {"waves": {"side=land": {"rift": {"near": 24}}}}}` / `6` (= floor_cells, the clamp) |
| rift `count` 3 | same path, `"count": 6` / `1` (or `2`) |
| `sink_pct` 60 | new map from `--params '{"sink_pct": 100}' --name two_front_s<N>_sink100` / `30`; `files.map.json` points at it (waves file reused: same entries per side, check on export) |
| side table | `lt196_two_front` vs `lt196_two_front_allsea` |
| rift strength (not in §4.4's list, available) | waves re-exported with `--rift-per 2` / `8`, `files.waves.json` points at it |

`count` and `near` patches touch only that key of each land wave's `rift`; the per-wave `spawns`
already written in the file stay as they are (the split over more or fewer sites changes, the
wave's rift total does not).

Risk for the `sink_pct` row: a different `sink_pct` may need another attempt and give another land
layout; LT-197 compares the west halves of the two maps before reading the numbers.

## 3. Existing variants byte-identical

**Chosen: gate on the map.** `_play` adds the six keys and runs the tracking only when
`_cfg.map.two_front`. No existing variant has a two-front map (`baseline`.. use `data/map.json`
v1; `lt182_v2_small` is one-front v2), so their RUN dicts gain no key and no code path runs for
them; the golden replay (`tests/golden_runs.gd`, v1 data) is untouched. The report's new table is
empty when no run carries `tower_kills`, so existing reports are unchanged too.

Rejected: (b) always emit the keys: JSON.stringify sorts keys, so they land mid-line and the
measure slice's base-vs-task diff of 2 seeds fails; (c) a `--front-metrics=1` flag set by the
variant's `flags`: explicit, but every two-front variant (sweeps, control) must remember it, and
a forgotten flag silently drops the metrics.

## 4. Edit map

Change (line numbers in this worktree, 440b69b):

| File | Lines | Symbol | Change |
|---|---|---|---|
| `tools/bot_runs.gd` | 1-91 | header doc | paragraph: two-front RUN keys, attribution rule, R, gate |
| `tools/bot_runs.gd` | 100-115 | vars | `var _centre_r := -1.0` (lazy R) |
| `tools/bot_runs.gd` | 195-352 | `_play` | when `_cfg.map.two_front`: `front := {}` accumulators, `fake_seen` set filled in the existing `debug_fake_ids` loop (258-261), call `front_tally` per event after `tally_event` (267), add the six keys to `run` after the dict (318-346), before `if _upgrades` (347) |
| `tools/bot_runs.gd` | new after 377 (after `tally_event`) | `static func front_tally(ev: SimEvent, centre_of: Callable, fakes: Dictionary, rift_base_of: Callable, acc: Dictionary) -> void` | §1.1/§1.2 counting, pure over its arguments (testable without a sim) |
| `tools/bot_runs.gd` | new | `func _is_centre(cell: Vector2i) -> bool`, `func _rift_base(wave: int) -> int` | §1.1 test, §1.2 base |
| `tools/balance/balance.py` | 330-337 | `_end_wave` | unchanged; reused |
| `tools/balance/balance.py` | new after 408 (after `hp_table`) | `front_ratio(runs, num, den)`, `wave_reached_cell(runs)`, `front_table(variants, strategies, results)` | §1 cells; rows variant x {centre kills, lit rifts, rift spawned/base, wave reached}, columns strategies + `all`; only variants whose runs carry `tower_kills`; `[]` when none |
| `tools/balance/balance.py` | 492-542 | `report` | `lines += front_table(...)` right after `hp_table` |
| `tools/mapgen/export_map.gd` | 1-15, 22-65 | header, `_main` | `--sides`, `--rift`, `--rift-per`, `--params`, `--name`; two-front branch |
| `tools/mapgen/export_map.gd` | new | `static func set_sides(waves, sides: PackedStringArray, rift: Dictionary)`, `static func auto_sides(waves) -> PackedStringArray`, `static func rift_hybrids(n: int, d: int) -> int`, `static func rift_block(wave: Dictionary, base: Dictionary, d: int) -> Dictionary`, `const DEFAULT_RIFT`, `const RIFT_PER := 4` | §2.1 (scaling: `rift_block` sums the wave's group counts, calls `rift_hybrids` unless `base` has `spawns`) |
| `tools/balance/README.md` | 85-110 | "Map variants" | two-front exporter options, the two variants, the sweep table, the new report table |
| `tools/balance/maps/`, `tools/balance/variants/` | new | | §2.2 files |

Read for context only: `combat_system.gd` `apply_damage` (109-135), SHOT/BLAST emits (329-348,
396-403, 535-544); `rift_system.gd` 127-150; `sim_event.gd` RIFT_* docs; `waves_config.gd`
`Rift` (121-131); `map_def.gd` `two_front`/`lighthouse`/`grid`; `chokepoint_metric.gd` `within`
(294-302), `centre_overlap` (224); `map_gen_params.gd` `two_front()` (104), `from_dict` (118);
`sim_snapshot.gd` `tower()` (98); `balance.py` `hp_cell`/`hp_table` (379-408, the cell pattern),
`_select` (89); `tests/lab_generic_events_test.gd` `_bot` (46, the harness-without-`_init`
pattern); `tests/rift_spawn_test.gd` fixtures (`_cfg`, `_land`, `_rift`, 45-68, a small rift map);
`tests/two_front_waves_test.gd` `_root` (68, a two-front map dict); `test_balance.py` `HpTableTest`
(568), `ReportTest` (483).

## 5. Behaviours for the tests slice

gdUnit (new `tests/lab_two_front_test.gd`) unless marked py (`tools/balance/tests/test_balance.py`).

1. `front_tally`: SHOT from a centre tower then DIED of a hit enemy -> tower_kills 1, centre_kills 1; from a far tower -> 1, 0. Control: `centre_kills` counted on every DIED with a hitter.
2. `front_tally`: two towers hit one enemy, the last hitter decides the centre flag. Control: set `hit_centre` only when absent (first hitter).
3. `front_tally`: BLAST hits attribute to `data.tower`. Control: drop the BLAST branch.
4. `front_tally`: DIED of a never-hit enemy, of a fake id, or with source `"debug"` counts nowhere. Control: drop the fake check.
5. `_is_centre`: a cell at exactly R from L is centre, R + 1 is not (R read from `MapGenParams.two_front()`). Control: `<` instead of `within`'s `<=` (or R typed as 2.0).
6. `front_tally`: RIFT_OPENED with lit `[true, false, true]` -> sites 3, lit 2; a `route_row` wave -> sites 0, spawned = its counts sum; base = the config's spawns sum. Control: count `cells.size()` as lit.
7. `_play` on a two-front fixture with a rift wave: RUN has all six keys, `rift_sites > 0`. Control: gate on `version == 2` -> behaviour 8 fails instead (pair them).
8. `_play` on v1 data and on the `lt182` one-front v2 data: none of the six keys; RUN dict equal to the pre-change key set. Control: drop the gate.
9. py `front_ratio`: pooled sums, `-` on 0 denominator and on runs without the key. Control: mean of per-run ratios.
10. py `wave_reached_cell`: won 10 -> 10, lost after 3 survived -> 4, mean/median one decimal. Control: use `waves_survived` directly.
11. py `front_table`: empty without `tower_kills`; rows only for variants carrying it; `all` column pools strategies; `report` places it right after the HP table. Control: render for every variant.
12. Exporter `auto_sides`: deep_one waves sea, others land (today's data -> 4 land / 6 sea); csv length mismatch exits 2. Control: auto = all land.
12a. Exporter `rift_hybrids`: n 12/22/36/55 at d 4 -> 3/6/9/14; n 1 -> 1 (the floor); n 2 -> 1, n 6 -> 2 (halves up: (6+2)/4 = 2), d 2 doubles. Control: `n / d` without the `+ d / 2` (wave 4 gives 5).
12b. Exporter `rift_block`: land waves of today's data get hybrids 3, 6, 9, 14 with §3.1's count/near/spread/at_s/open_s; `--rift` with `spawns` writes that list verbatim; `--rift` `{"count": 6}` keeps the scaled spawns; `--rift-per` with `--rift` spawns exits 2. Control: ignore `--rift` `spawns` (always scale).
13. Exporter two-front output: no group `route`, `rift` only on land waves, loads with `ConfigLoader` together with the map. Control: keep `cycle_routes` on two-front (load fails X1/X2).
14. Exporter one-front output byte-identical to the committed `small_s1.*` files. Control: apply `set_sides` on one-front.
15. py: `lt196_two_front` and `_allsea` load and materialize (`--check`); a `side=land` rift patch applies on the exported waves file. No control (existing mechanism).
16. Golden digests unchanged (`tests/golden_replay_test.gd`, existing).

Controls to run (8): 1, 2, 4, 6, 8, 11, 12a, 13 (9 dropped for 12a, the owner's new rule). Byte identity of existing variants is a measure
step: `baseline` and `lt182_v2_small`, 2 seeds, all strategies, RUN lines diffed base vs task.

## 6. Design choices (recommended first)

- **D1 Kill attribution.** (a) Last tower hit, from SHOT/BLAST hits in the harness (Recommended:
  no sim change, golden untouched; risk: bleed/ally kills approximate). (b) Add the tower id to
  `DIED` data in the sim (exact; risk: a sim edit outside T12's files, golden trace may move).
  (c) Kill position within R of L (no attribution; risk: measures where enemies die, not which
  towers dominate, the opposite of §4.4's question).
- **D2 Gate.** Map `two_front` flag (Recommended, §3); risk: a future one-front rift variant gets
  no lit share (then widen the gate to "any wave has a rift").
- **D3 Ratio.** Pooled sums (Recommended); risk: one long run dominates a cell. Median of per-run
  ratios is the alternative.
- **D4 Rift spawned/base keys.** Included (Recommended: same event, §4.4 asks for it); risk: two
  more keys to pin.
- **D5 Barricade policy in the variant.** Off, shipped table (Recommended: one new factor);
  risk: barricades' effect on two fronts unmeasured until a sweep turns it on.
- **D6 Exporter scope.** `--sides`, `--rift`, `--rift-per`, `--params`, `--name` here (Recommended: LT-197 then
  writes only data); risk: a larger code slice than T12's file list (adds `export_map.gd`).

## 7. Owner decisions (2026-12-04)

- Note: "Утверждаю (Recommended)" (D1-D6 as recommended, D6 = exporter in scope).
- Q1 rift block on land waves: "Масштаб по волне" (option b, not the recommended fixed block):
  spawns scale per wave, `h = max(1, (n + 2) / 4)` hybrids (§2.1, table there).
- Q2 centre radius: "Радиус 3 клетки (Recommended)": `R = MapGenParams.two_front().tower_range`
  (3.0), read, not typed (§1.1).
- Q3 control: "Только «всё с моря» (Recommended)": one control, same groups, every wave `sea`, no
  rifts (`lt196_two_front_allsea`, §2.2); no all-land arm.

No open questions left.
