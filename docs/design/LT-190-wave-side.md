# LT-190: fronts and wave side (map flag, parse, round-robin, cross-checks, enemy fronts)

Design note (LT-190/S1), docs only. Branch `feat/LT-190-fronts-wave-side` from `release-0.22.0`
(43f4ffb). Implements LT-168 §6.2 T6 against §2. Tests are LT-191 (T7), rifts LT-192 (T8), view
LT-194 (T10). No RNG draw, event, state field or snapshot field is added.

**Code this starts from (read).** `MapDef` v2 names routes `entry_<i+1>` (ascending
`grid.index`), `route_provider()` pairs `entries[i]` with `route_ids[i]`. `RouteSystem.plan_next`
gives a group without `"route"` `ids[0]`. `SpawnSystem._resolve_route_id("")` returns `ids[0]`;
hallucinated fakes (`spawn_enemy(id, true)`) and flood Deep Ones with no flooded cell
(`spawn_on_cells(id, [])`) both take that path. `FloodRules.sources` takes every `~` cell next to
a passable cell. `GenMap.to_map_dict()` writes `two_front` but no `version`. Flyers already start
at `cells[0]` of their group's route (`SpawnSystem._route_for`).

## 1. Map flag

- `map.json` key `"two_front"` (bool, optional, default false), read in `MapDef.parse` by
  `r.opt_bool` before `_read_rows`. Requires `"version": 2`.
- Constants: `MapDef.FRONTS := ["land", "sea"]` (the one list; `WavesConfig` and `EnemyDef` read
  it). Prefixes `LAND_ROUTE_PREFIX := "land_"`, `SEA_ROUTE_PREFIX := "sea_"`.
- `spine_x() -> int`: `width / 2` when `two_front`, else -1 (same rule as `GenMap.spine_x`).
- `side_of(cell) -> int`: `signi(grid.text_of(cell).x - spine_x())`, 0 on one-front maps (as
  `GenMap.side_of`). -1 = land, 1 = sea.
- `_read_entries` on a two-front map: entries = west entries (ascending `grid.index`) then east
  ones; route ids `land_1..k`, `sea_1..m` in that order, so `entries[i]` <-> `route_ids[i]` still
  holds for `FieldRouteProvider`. `spawn = entries[0]` (= `land_1`). One-front v2 keeps
  `entry_<i+1>` and ascending order unchanged.
- `side_route_ids(side: String) -> PackedStringArray`: the ids of that side in `route_ids` order;
  on a one-front map, all `route_ids`. `route_side(id) -> String`: `"land"`/`"sea"`, `""` on a
  one-front map. Both built once at parse (two `PackedStringArray` fields).
- **Flood sources (LT-185 handoff).** The two_front generator writes coast water as SEA, so the
  plain rule would flood from the west coast. `FloodRules.sources`: on a two-front map skip every
  `~` cell with `map.side_of(c) <= 0`. The spine is ROCK and L is never passable, so water from the
  east cannot reach the west. One-front maps: unchanged.
- `GenMap.funnel` (east F) / `GenMap.trunk` (west + east) are not read by anything in this task
  (the sim reads `MapDef`, which has neither). Recorded for LT-192: per-side consumers use
  `GenMap.funnels` / `trunks`.

## 2. Wave `side`

- `WavesConfig.Wave.WAVE_FIELDS += "side"`; `var side := ""`; parse:
  `if obj.has("side"): w.side = r.as_string(obj["side"], join(path, "side"), MapDef.FRONTS)`.
- Absent = `""` = today: groups without a route plan `ids[0]` (not "all routes" as LT-168 §2.2
  words it; the acceptance asks for today's routes, and that is `ids[0]`).

## 3. Load errors (full list)

Messages exact; path is the ConfigReader path in the named file.

| # | File, path | Message | Raised in |
|---|---|---|---|
| M1 | map.json `two_front` | `expected bool, got <type>` (existing `opt_bool`) | `MapDef.parse` |
| M2 | map.json `two_front` | `needs "version": 2` | `MapDef.parse` |
| M3 | map.json `rows[y]` | `L must be on the spine column %d (two_front), got column %d` | `MapDef._read_entries` |
| M4 | map.json `rows[y]` | `spine column %d must be "^" or L (two_front), got "%s"` (one per offending row) | `MapDef._read_entries` |
| M5 | map.json `rows` | `two_front needs at least one land entry (S west of column %d)` | `MapDef._read_entries` |
| M6 | map.json `rows` | `two_front needs at least one sea entry (S east of column %d)` | `MapDef._read_entries` |
| W1 | waves.json `waves[i].side` | `must be one of [land, sea], got "%s"` / `expected string, got <type>` (existing `as_string`) | `Wave.parse` |
| E1 | enemies.json `enemies.<id>.fronts` | `expected array, got <type>` (existing `as_array`) / `must not be empty` | `EnemyDef.parse` |
| E2 | enemies.json `enemies.<id>.fronts[k]` | `must be one of [land, sea], got "%s"` (existing `as_string`) | `EnemyDef.parse` |
| E3 | enemies.json `enemies.<id>.fronts[k]` | `duplicate front "%s"` | `EnemyDef.parse` |
| X1 | waves.json `waves[i].groups[j].route` | `route "%s" is on side "%s", not the wave's side "%s"` | `GameConfig._check_routes` (in the loop, after the unknown-route branch) |
| X2 | waves.json `waves[i]` | `missing "side" (the map is two-front: "land" or "sea")` | new `GameConfig._check_sides` |
| X3 | waves.json `waves[i].side` | `the map has one front; remove "side"` (Q1) | `_check_sides` |
| X4 | waves.json `waves[i].flood` | `a flood needs side "sea", the wave's side is "%s"` | `_check_sides` |
| X5 | waves.json `waves[i].groups[j].type` | `enemy "%s" has no front "%s" (fronts: %s)` | `_check_sides` |
| X6 | waves.json `waves[i].flood` | `enemy "deep_one" has no front "sea" (fronts: %s)` | `_check_sides` |

- `_check_sides` is appended **last** in `_cross_checks()` (after `_check_flood`), so every older
  error keeps its order. It returns early when `c.waves == null`, `c.map == null` or
  `c.map.route_ids.is_empty()` (map failed), the same guard as `_check_routes`. X5/X6 skip a type
  not in `c.enemies` (reported elsewhere). X2 and X3-X6 never fire together for one wave: no side
  on a two-front map gives X2 only.
- X1 fires only when `c.map.two_front` and the wave has a side (with no side X2 already fires).

## 4. Round-robin rule

`RouteSystem.plan_next(wave)`, per group `gi` of wave `w`:

- `g.route` non-empty: that id (checked by `_check_routes` / X1).
- else if `w.side != ""`: `side_ids[gi % side_ids.size()]`, `side_ids = map.side_route_ids(w.side)`.
  `gi` is the group's index in the wave (LT-168 §2.2), counting groups with an explicit route too.
- else: `ids[0]` (today).

No RNG. `used_ids` is unchanged: a side wave's groups name only that side's ids, so
`planned_routes()`, `planned_route_cells()` and `ROUTE_PLANNED` show one side.

**Default route on a two-front map.** `SpawnSystem._resolve_route_id("")`: when
`_config.map.two_front` and `_state.route_now != null` and `route_now.group_routes` is not
empty, return `route_now.group_routes[0]` (a route of the frozen wave's side); otherwise `ids[0]`
as today. This covers fakes (hallucinations) and the flood's no-cell fallback, which would
otherwise enter at `land_1` during a sea wave.

## 5. Enemy `fronts`, flyers per side

- `EnemyDef.FIELDS += "fronts"`; `var fronts: PackedStringArray = MapDef.FRONTS` (both); parse
  with `r.opt_array`-style read (`as_array`, then `as_string(v, path[k], MapDef.FRONTS)` per item,
  E1-E3). Stored in `MapDef.FRONTS` order. `has_front(side) -> bool`.
- Data values (Q4 of LT-168: `deep_one` `["sea"]`, `shoggoth` `["land"]`) are T14's; this task
  ships no data change.
- Flyers per side: no code. A flyer's route is `SimRoute.straight(cells[0], cells[-1])` of its
  group's route id; on a two-front map that id is a side route, so it starts at its side's entry.
  Pinned by a test only.

## 6. Why golden replay and trace stay byte-identical

Golden data (`tests/fixtures/golden_data/`) has a v1 map, no `two_front`, no `side`, no
`fronts`, no `flood` (checked by grep). Every new branch is gated on `map.two_front` or
`wave.side != ""`: `plan_next` takes the `ids[0]` branch, `_resolve_route_id("")` the `ids[0]`
branch, `FloodRules.sources` its old loop, `_check_sides` returns no error. No new RNG draw, no
event, no state or snapshot field, `fronts` default is not serialised. One-front v2 maps keep
`entry_<i+1>` ids and entry order, so LT-172..LT-181 pins hold too.

## 7. Edit map

| File | Function / lines | Change |
|---|---|---|
| `sim/defs/map_def.gd` | header doc 1-19; `FIELDS` 23; consts 24-31; vars 33-48 | `two_front`, `FRONTS`, prefixes, `_land_ids`/`_sea_ids`; entries doc (two-front order) |
| | `parse` 51-71 | read `two_front`, M2 |
| | `_read_entries` 125-147 | M3-M6, west/east order, `land_`/`sea_` ids |
| | after `kind_at` 244-248 | add `spine_x`, `side_of`, `side_route_ids`, `route_side` |
| `sim/defs/waves_config.gd` | `Wave` 29-66 (`WAVE_FIELDS` 32, parse 41-66) | `side`, W1 |
| `sim/defs/enemy_def.gd` | `FIELDS` 5-6; vars 8-30; `parse` 41-78 | `fronts`, E1-E3, `has_front` |
| `sim/config.gd` | `_cross_checks` 124-125 | append `_check_sides` |
| | `_check_routes` 252-273 | X1 branch + doc |
| | new `_check_sides` after `_check_flood` (276-291) | X2-X6 |
| `sim/core/systems/route_system.gd` | `plan_next` 35-49 + class doc 1-10 | round-robin |
| `sim/core/systems/spawn_system.gd` | `_resolve_route_id` 177-188 | two-front default |
| `sim/rules/flood_rules.gd` | `sources` 48-61 | east-only on two-front |
| `sim/mapgen/gen_map.gd` | `to_map_dict` 118-123 | `"version": 2` (Q2) and `tests/map_generator_test.gd:614` pin |

Read for context only: `MapDef._check_connected` 150-164, `route_provider` 218-224;
`FieldRouteProvider._init` 18-26; `RouteSystem.used_ids` 65-78; `SpawnSystem._enter` 142-176,
`_route_for` 203-222, `spawn_on_cells` 81-90; `WaveDirector._spawn_due`
(`sim/core/wave_director.gd` 127-139); `FloodSystem._spawn_peak` 135-160, `_build_terrain`
162-173; `ConfigReader.as_string` 139-150, `as_array` 100-104; `GenMap.spine_x`/`side_of`
127-138.

## 8. Behaviours for LT-191 (one test each)

Fixture: a square two-front map, `version` 2, `two_front` true, spine x = 4:

```
~~~~^~~~~
S###L###S
...#^#...
S###^###S
~~~~^~~~~
```

Land `land_1` (0,1), `land_2` (0,3); sea `sea_1` (8,1), `sea_2` (8,3). Coast water x 0-3 rows 0
and 4 touches channels.

1. Two-front map parses: ids `land_1, land_2, sea_1, sea_2`, entries in that order (`_read_entries`).
2. `side_of` / `side_route_ids` / `route_side` per side (`MapDef`).
3. M2-M6 each from a one-change variant of the fixture (`MapDef.parse`, `_read_entries`).
4. `side` parses; bad value gives W1 (`Wave.parse`).
5. `fronts` parses; default both; E1-E3 (`EnemyDef.parse`).
6. X1 route of the other side (`_check_routes`).
7. X2 missing side on a two-front map (`_check_sides`).
8. X3 side on a v1 map (`_check_sides`).
9. X4 flood on a land wave; X6 deep_one without sea (`_check_sides`).
10. X5 type without the wave's front (`_check_sides`).
11. Cross-check errors come after all older errors (`_cross_checks` order).
12. Round-robin: land wave with 3 routeless groups plans `land_1, land_2, land_1`; an explicit
    route keeps its slot index (`RouteSystem.plan_next`).
13. `planned_routes()` of a sea wave holds only `sea_*` (`used_ids`).
14. A wave without `side` on the v1 map plans exactly `["main", ...]` as before (`plan_next`).
15. A flyer in a sea wave starts at its sea entry (`SpawnSystem._route_for`).
16. A fake spawned during a sea wave enters on a `sea_*` route (`_resolve_route_id`).
17. Flood sources on the fixture are all east of the spine (`FloodRules.sources`, pure call with
    `walk_mask()` minus L as the mask).
18. One-front v2 map keeps `entry_<i+1>` and ascending entries (`_read_entries`).
19. Golden replay/trace unchanged (existing tests, no regen).

## 9. Candidate controls (revert code, the test must fail)

1. `plan_next`: drop the side branch (routeless group -> `ids[0]`) -> 12 fails.
2. `plan_next`: round-robin over all `ids` instead of `side_ids` -> 12/13 fail (a land wave gets `sea_1`).
3. `_check_sides`: drop X2 -> 7 fails.
4. `_check_routes`: drop X1 -> 6 fails.
5. `_check_sides`: drop X5 -> 10 fails.
6. `FloodRules.sources`: drop the side filter -> 17 fails (coast cells become sources).
7. `_resolve_route_id`: drop the two-front branch -> 16 fails (fake enters at `land_1`).
8. `_read_entries`: keep ascending order with `land_`/`sea_` ids -> 1 fails (ids pair the wrong entries).

## 10. Owner questions

- **Q1. `side` on a one-front map.** (a) Load error X3 (Recommended): catches waves.json and
  map.json shipped out of step; risk: a lab variant must swap both files together (it must
  anyway, X2). (b) Allowed and ignored: lenient; risk: a wrong map plays silently with no fronts.
- **Q2. `GenMap.to_map_dict()` adds `"version": 2`.** (a) Yes, in this task (Recommended): a
  generated map loads as MapDef as is (LT-191 and T14 export need it); risk: one existing pin
  (`map_generator_test.gd:614`) changes, generator digests do not (`canonical()` is separate).
  (b) No, T14 adds it at export: smaller diff; risk: every test fixture adds it by hand.
- **Q3. Spine check strictness.** (a) Every non-L spine cell must be `^` (Recommended): matches
  the generator and LT-168 §1.1; risk: hand fixtures must draw the spine. (b) Only "not
  walkable": looser; risk: SEA on the spine is legal and its side is 0.
- **Q4. A side with no entries.** (a) Map load error M5/M6 (Recommended): simple, one place;
  risk: a sea-only test map needs a dummy land entry. (b) Error only when a wave uses that side:
  more permissive; risk: the check moves into the cross-checks and splits across files.
