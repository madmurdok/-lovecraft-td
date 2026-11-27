# LT-134: sim/ folder layout (kernel, grid, api)

Design note for slice S1. Source: the 2026-11-27 architecture reviews (Fable: §1.2 L1-L3, M4;
Opus: §1.2, §1.3 L1-L5, §2.1 B1-B4, M2, M4, owner question Q4). Base: `release-0.16.0` at
`ec6f7be`. Dependent work: LT-132 (G17 import-direction guard) and LT-141 (island generator in
`sim/mapgen/`) build on this layout.

Facts this note relies on (all measured by grep over `*.gd`, `*.tscn`, `*.tres`, `*.godot`,
`*.cfg`, `*.sh`, `*.py`, `*.json`; g-mesh does not index GDScript):

- No `preload`/`load` of any `res://sim/...` script, no `.tscn`/`.tres` ext_resource into `sim/`,
  no autoload in `project.godot`. Every sim class is reached by its global `class_name`, so a
  `git mv` changes no code that names a class. The only path-bearing sites are test guards and
  comments (§3).
- A block-level class-reference scan (code only, comments and strings blanked) was run before
  and after the proposed moves; its results are §4.

## 1. Folder names

| Folder | Holds | Role |
|---|---|---|
| `sim/kernel/` | `SimTime`, `SimRng`, `ConfigReader` | Units, deterministic RNG, the parse helper. No game meaning; names nothing in `sim/`. Any sim block may name it. |
| `sim/api/` | `SimEvent`, `SimCommand`, `SimEnums` (new: `Phase`, `Outcome`, `SanityState`) | The message vocabulary between the sim and presentation/tools. Names nothing in `sim/`. |
| `sim/grid/` | `GridTopology`, `GridFactory`, `SquareGrid`, `HexGrid`, `RouteProvider`, `FixedRouteProvider` | Board geometry and pure route sources over it. Knows no towers, enemies or config. |

Rationale:

- **kernel and api apart**: presentation legitimately names `SimEvent`, `SimCommand` and the
  enums (11 + 7 + 10 scenes/ui files); it should not name `SimRng` (G4a already confines `SimRng.new` to
  `sim_context.gd`) and names `ConfigReader` only for `fmt` (Fable L9, a leak to fix later).
  Two folders let G17 say "scenes/ui may name `sim/api/` and `sim/view/`" without a per-class
  exception list. `SimTime` is named by 4 presentation files (`scenes/relic_tokens.gd`,
  `scenes/lighting.gd`, `scenes/board/fx_layer.gd`, `ui/hud.gd`); G17 will need that one
  kernel exception (or SimTime goes to api: see Q1 option b).
- **grid, not geom**: every class is `*Grid*` or a route over a grid; guard G10 already finds
  its homes by "file name contains `grid`"; Fable and the tracker say `grid`.
- **Route providers go to `sim/grid/`**, not left in `sim/rules/`: `MapDef.route_provider()`
  (`sim/defs/map_def.gd:146-147`) builds `FixedRouteProvider`, so if they stayed, `defs -> rules`
  would remain and with `rules -> defs` (`tower_rules.gd` names `GameConfig`, `TowerDef`,
  `EffectCatalog`) the rules<->defs cycle would survive the move. They are pure (no RNG, no
  state, LT-109 §2.2) and name only `GridTopology`-level types. Risk: LT-18's field-based
  provider will need `RouteField` (`sim/mapgen/`); it then belongs in `sim/mapgen/`, not
  `sim/grid/`, which keeps grid at the bottom.
- **Not moved**: `GameConfig` (`sim/config.gd`) and `ConfigLoadResult`
  (`sim/config_load_result.gd`) stay at `sim/` root. Root then depends only on `defs` and
  `kernel` (no cycle). Moving them into `sim/defs/` is a later, separate choice.
- `SimCommand` keeps its file name `command_result.gd` (path move only; renaming the file to
  `sim_command.gd` is free for code but out of the task's "path moves only").

### Owner questions

**Q1. Folder names and split.**
(a) `sim/kernel/` (SimTime, SimRng, ConfigReader) + `sim/api/` (SimEvent, SimCommand, SimEnums)
+ `sim/grid/` (Recommended): benefit, the guard can name "what presentation may see" (api)
apart from internals (kernel), names match the tracker and G10; risk, two small folders, and
`SimTime` needs one G17 exception for presentation.
(b) One `sim/api/` for all six + `sim/geom/` (Opus B1/B2): benefit, one vocabulary folder,
no SimTime exception; risk, `SimRng` and `ConfigReader` sit in the folder presentation is
allowed to name, so G17 needs exceptions the other way, and G10's "grid" home rule reads oddly
under `geom/`.
(c) One `sim/kernel/` for all six + `sim/grid/`: benefit, fewest folders; risk, the
"contract" folder Opus Q4 asked for does not exist, G17 cannot separate messages from internals.

**Q2. Enum extraction scope** (Opus Q4 / M2). Moving `Phase`, `Outcome`, `SanityState` out of
`SimState` is not a path move: every `SimState.<Enum>` must become `SimEnums.<Enum>`.
Measured: 347 occurrences in 90 files (sim 66/12, scenes 20/6, ui 17/4, tools 9/2, tests
235/66); 9 are type hints (`s: SimState.SanityState`), so a `const` alias in `SimState` cannot
cover them.
(a) New `sim/api/sim_enums.gd` (`class_name SimEnums`), one scripted rename of all 347 in this
task (Recommended): benefit, presentation stops naming `SimState` entirely, G16 drops its enum
exception, one vocabulary; risk, a 90-file diff that conflicts with any open branch touching
those lines (rebase = rerun the same perl line).
(b) Same file, but `SimState` keeps `const Phase := SimEnums.Phase` etc. and only
scenes/ui/tools (12 files, 46 occurrences) plus the 9 type hints are rewritten: benefit,
small diff; risk, two names for one enum indefinitely, G16 must still special-case.
(c) Path moves only now; enum extraction becomes its own task: benefit, LT-134 stays purely
`git mv`; risk, the task's "presentation stops naming SimState" is not met and LT-132's G17
inherits the exception.

**Q3. The defs -> core edge** (Fable L1). Path moves alone do **not** remove the defs<->core
cycle: after them, `sim/defs` still names `AllySystem` (`tower_def.gd:211`,
`AllySystem.ALLY_CONTACT`) and `TraitCatalog`/`EnemyTrait` (`enemy_def.gd:29-93`).
(a) Add one small edit: the constant moves to `TowerDef` (`const DEFAULT_SUMMON_CONTACT := 0.4`),
`AllySystem.ALLY_CONTACT := TowerDef.DEFAULT_SUMMON_CONTACT` stays as an alias so its 9 users
and tests are untouched; `defs -> traits` is declared an allowed edge (Fable M4: "descriptor API
only") for G17 (Recommended): benefit, the systems half of the cycle goes, value identical so
golden is untouched; risk, one non-move edit in a move task, and defs<->traits remains (by
decision, not by accident).
(b) Path moves only; record both defs -> core edges in G17's shrinking violation list
(LT-132): benefit, S2 stays 100% mechanical; risk, "removes defs<->core" is not met and the
tracker text must be amended.
(c) Also split `TraitCatalog` into a descriptor table in `sim/defs/` and the hook classes in
`sim/core/traits/`: benefit, no defs -> core edge at all; risk, a real refactor of the trait
registry (LT-106), golden risk, well beyond this task.

The rest of this note assumes Q1(a), Q2(a), Q3(a). Under other answers the move list shrinks or
changes folder names; the edit map stays the same shape.

## 2. Move list

All with `git mv`, `.uid` sibling moved by the same command pair (Godot keeps the uid, so no
reference by uid changes). `class_name` unchanged everywhere.

| # | Old path | New path |
|---|---|---|
| 1 | `sim/core/sim_time.gd` (+`.uid`) | `sim/kernel/sim_time.gd` (+`.uid`) |
| 2 | `sim/core/sim_rng.gd` (+`.uid`) | `sim/kernel/sim_rng.gd` (+`.uid`) |
| 3 | `sim/config_reader.gd` (+`.uid`) | `sim/kernel/config_reader.gd` (+`.uid`) |
| 4 | `sim/core/sim_event.gd` (+`.uid`) | `sim/api/sim_event.gd` (+`.uid`) |
| 5 | `sim/core/command_result.gd` (+`.uid`) | `sim/api/command_result.gd` (+`.uid`) |
| 6 | (new) | `sim/api/sim_enums.gd` (+`.uid` generated by Godot import, never hand-written) |
| 7 | `sim/rules/grid_topology.gd` (+`.uid`) | `sim/grid/grid_topology.gd` (+`.uid`) |
| 8 | `sim/rules/grid_factory.gd` (+`.uid`) | `sim/grid/grid_factory.gd` (+`.uid`) |
| 9 | `sim/rules/square_grid.gd` (+`.uid`) | `sim/grid/square_grid.gd` (+`.uid`) |
| 10 | `sim/rules/hex_grid.gd` (+`.uid`) | `sim/grid/hex_grid.gd` (+`.uid`) |
| 11 | `sim/rules/route_provider.gd` (+`.uid`) | `sim/grid/route_provider.gd` (+`.uid`) |
| 12 | `sim/rules/fixed_route_provider.gd` (+`.uid`) | `sim/grid/fixed_route_provider.gd` (+`.uid`) |

After the move `sim/rules/` holds `tower_rules.gd`, `light_rules.gd`; `sim/` root holds
`config.gd`, `config_load_result.gd`, `.gitkeep`.

## 3. References to update (by role)

No preload, load, scene or autoload references exist (see facts). The sites:

### 3.1 Guard path constants (must change, or the guard tests a path that no longer exists)

| File:line | Constant | Role | New value |
|---|---|---|---|
| `tests/architecture_guard_test.gd:224` | `G3_HOME` | G3 exempts the two topologies' `centre()` | `["res://sim/grid/square_grid.gd", "res://sim/grid/hex_grid.gd"]` |
| `tests/architecture_guard_test.gd:366` | `G10_HOME_DIR` | G10 exempts files under this dir whose name contains `grid`; asserts exactly 4 homes | `"res://sim/grid/"` (still 4: the route providers have no `grid` in their names and stay scanned, as today) |
| `tests/architecture_guard_test.gd:413` | `G15_FACTORY` | G15: the one file allowed `<Name>Grid.new(` | `"res://sim/grid/grid_factory.gd"` |
| `tests/sim_boundary_test.gd:53` | `SIM_RNG_HOMES[0]` | LT-102: files allowed to reach the generator | `"res://sim/kernel/sim_rng.gd"` (others unchanged) |

### 3.2 Guard path constants that do not change (checked; files stay)

`architecture_guard_test.gd`: `G4_*` (651-657: systems, traits, sim_context, simulation,
sim_state), G4 writer map (668+, paths relative to `res://sim/`: only core files), `:940`
(`wave_director.gd`), `G12_*` (1081, 1092, 1103), probes at 1174/1220-1221; dir roots
`res://sim` in G2/G3/G10/G12/G15/G4 dir lists (recursive scans, see
`SimBoundaryTest._gd_files`). `sim_boundary_test.gd:18,20,54,784-785` (`config.gd`,
`sim_state.gd`, `tower_def.gd`, `map_rng.gd`). `sim_boundary_api_test.gd:619`,
`beam_test.gd:165`, `enemy_traits_test.gd:13-15` (defs and traits dirs),
`command_text_test.gd:73`, `sim_determinism_test.gd:149`, `render_isolation_test.gd:60`.

### 3.3 Comments naming the moved paths (code-facing docs)

| File:line | Edit |
|---|---|
| `sim/kernel/sim_rng.gd:6` (after move) | `sim/core/sim_time.gd` -> `sim/kernel/sim_time.gd` |
| `tests/architecture_guard_test.gd:219-220` (G3 doc) | `sim/rules/square_grid.gd` / `sim/rules/hex_grid.gd` -> `sim/grid/...` |
| `tests/architecture_guard_test.gd:362` (G10 doc) | `sim/rules/*grid*.gd` -> `sim/grid/*grid*.gd` |
| `ui/lighthouse_panel.gd:69`, `ui/model/tower_stats_model.gd:4` | none: they name `sim/rules` for `TowerRules`/`LightRules`, which stay |

`README.md`, `tests/fixtures/README.md`, `scripts/*.sh`, `tools/**` and `project.godot` name no
moved path. `docs/design/*.md` are historical records and are not edited.

### 3.4 Enum rename sites (Q2a)

- `sim/core/sim_state.gd`: delete the three `enum` lines and their doc comments (lines 5-11),
  which move verbatim to `sim/api/sim_enums.gd`; the three unqualified uses (`:14`
  `Outcome.NONE`, `:41` `Phase.NONE`, `:49` `SanityState.LUCID`) become `SimEnums.<...>`.
  Header comment line 3 ("scenes read it directly") is stale (G16 forbids it, Fable): change to
  "presentation reads SimSnapshot, never this (G16)".
- Every `SimState.(Phase|Outcome|SanityState)` in `*.gd` -> `SimEnums.\1` (347 in 90 files),
  **except two guard probes that are text, not code, and must stay verbatim**:
  - `tests/architecture_guard_test.gd:1360` `"enum": "if p == SimState.Phase.BUILD:"` (G16's
    allowed-form probe; S3 changes it when it tightens G16).
  - `tests/sim_boundary_test.gd:757` `"func f(st: SimState.SanityState) -> void:\n\tst.x = 1"`
    (a near-miss probe for the state-write scan's typed-binding regex; it stays a valid
    near-miss whether or not the enum exists).
- `G16_DENY` (`architecture_guard_test.gd:1307`) is not touched by S2 (its escaped regex does
  not match the sweep); S3 tightens it.
- Presentation sites that stop naming `SimState` (they name `SimEnums` instead): scenes
  `game.gd` (148, 268, 274, 281, 291), `game_commands.gd:31`, `lighting.gd:96-97`,
  `board/overlay_layer.gd:63`, `sanity_fx.gd` (39, 99, 109, 117, 119, 154, 155, 157),
  `whisper_audio.gd` (13, 23, 50); ui `hud.gd` (311, 314, 328, 331, 374, 519, 522, 524),
  `sanity_bar.gd` (114, 116), `side_panel.gd` (218, 219), `tower_picker.gd` (193, 417, 428,
  487); tools `bot_runs.gd` (228, 241, 291, 293, 309, 311, 314), `bot/bot_strategies.gd` (58,
  104). After the sweep no file under `scenes/`, `ui/`, `tools/` names `SimState` at all
  (measured today: every one of their 45 `SimState` lines is an enum access).

### 3.5 ALLY_CONTACT (Q3a)

| File | Edit |
|---|---|
| `sim/defs/tower_def.gd` | top-level `const DEFAULT_SUMMON_CONTACT := 0.4` (doc: "LT-103 Q2: a summoned unit's hold distance in cells when summon_contact is absent"); `:211` returns `DEFAULT_SUMMON_CONTACT` (inner class `Level` reads the outer constant); `:208` comment follows |
| `sim/core/systems/ally_system.gd:11` | `const ALLY_CONTACT := TowerDef.DEFAULT_SUMMON_CONTACT` (alias; `simulation.gd:9,891`, `sim_ally.gd:15`, tests `sim_combat_test.gd`, `summon_reach_test.gd` unchanged and still assert 0.4) |
| `sim/defs/effect_catalog.gd:64` | comment `AllySystem.ALLY_CONTACT` -> `TowerDef.DEFAULT_SUMMON_CONTACT` |

## 4. Cycles and edges: before and after

Block-level class references (code only), measured with a scan over `sim/`, `scenes/`, `ui/`,
`tools/`, `io/`:

| Edge | Before | After (Q1a-Q3a) |
|---|---|---|
| `sim/rules -> sim/defs` | `tower_rules.gd` (GameConfig root, TowerDef, EffectCatalog) | unchanged (allowed: rules sit above defs) |
| `sim/defs -> sim/rules` | `map_def.gd` -> GridFactory, GridTopology, RouteProvider, FixedRouteProvider | **gone** (now `defs -> grid`) |
| `sim/rules -> sim/core` | `tower_rules.gd` -> SimTime | **gone** (now `rules -> kernel`) |
| `sim/core -> sim/rules` grid part | `sim_route.gd` -> GridTopology; `route_system.gd` -> RouteProvider | now `-> grid`; `core -> rules` keeps only LightRules/TowerRules (allowed) |
| `sim/defs <-> sim(root)` | defs -> ConfigReader (7 files), root `config.gd` -> defs | **gone** (defs -> kernel; root -> defs, kernel) |
| `sim/core/traits -> sim(root)` | ConfigReader (3) | now `-> kernel` |
| `sim/mapgen -> sim/core` | SimTime (2) | **gone** (now `-> kernel`); mapgen -> grid, kernel only |
| `sim/view -> sim/core` | SimTime (1) + entities | SimTime part -> kernel; entity edges stay (Fable L4, out of scope) |
| `sim/defs -> sim/core/systems` | `tower_def.gd` -> AllySystem | **gone** with Q3a |
| `sim/defs -> sim/core/traits` | `enemy_def.gd` -> TraitCatalog, EnemyTrait | stays, declared allowed (Q3a) |
| `sim/kernel`, `sim/api`, `sim/grid` -> anything in `sim/` | (new) | none (measured: no outgoing edge) |

So rules<->defs is removed by path moves alone (grid + route providers out of rules, SimTime
out of core). defs<->core is removed for `core` and `core/systems` with Q3a; defs<->traits
stays by decision. `sim/view <-> sim/core` (Fable L4) is untouched.

## 5. Move order and edit map for S2 (mechanical)

Everything lands in **one commit** (class names are global, so there is no safe intermediate
order and no reason for one). Commands from the worktree root.

1. Preconditions: `git status` clean; `pgrep -fl Godot` shows no Godot on this worktree.
2. Moves:
   ```sh
   mkdir -p sim/kernel sim/api sim/grid
   for f in sim_time sim_rng; do git mv sim/core/$f.gd sim/kernel/; git mv sim/core/$f.gd.uid sim/kernel/; done
   git mv sim/config_reader.gd sim/kernel/; git mv sim/config_reader.gd.uid sim/kernel/
   for f in sim_event command_result; do git mv sim/core/$f.gd sim/api/; git mv sim/core/$f.gd.uid sim/api/; done
   for f in grid_topology grid_factory square_grid hex_grid route_provider fixed_route_provider; do
     git mv sim/rules/$f.gd sim/grid/; git mv sim/rules/$f.gd.uid sim/grid/; done
   ```
3. New `sim/api/sim_enums.gd`: `class_name SimEnums`, `extends RefCounted` (as `SimTime`), a
   one-line `##` header ("LT-134: sim <-> presentation enums, moved out of SimState"), then the
   three enums with their doc comments cut verbatim from `sim/core/sim_state.gd:5-11` (same
   order, same members: values must not shift). Edit `sim_state.gd` per §3.4.
4. Enum sweep (perl, word-bounded; the two probe lines are restored after):
   ```sh
   git ls-files '*.gd' | xargs perl -pi -e 's/\bSimState\.(Phase|Outcome|SanityState)\b/SimEnums.$1/g'
   ```
   Then restore verbatim with Edit: `tests/architecture_guard_test.gd:1360` and
   `tests/sim_boundary_test.gd:757` (texts in §3.4). Check:
   `grep -rnE 'SimState\.(Phase|Outcome|SanityState)' --include='*.gd' .` returns exactly those
   two lines; `grep -rnw SimState --include='*.gd' scenes ui tools` returns nothing.
5. ALLY_CONTACT edits per §3.5.
6. Path constants per §3.1, comments per §3.3.
7. Re-import (moved files keep their mtime, so `scripts/test.sh`'s "newer than the class
   cache" check does not fire): `rm -f .godot/global_script_class_cache.cfg` then
   `"$GODOT" --headless --path . --import`. `git add sim/api/sim_enums.gd.uid` (the generated
   one). `git status` must show only renames, the new file pair, and edits; no stray `.uid`.
8. Targeted tests (one background run): `scripts/test.sh tests/architecture_guard_test.gd
   tests/sim_boundary_test.gd tests/sim_boundary_api_test.gd tests/beam_test.gd
   tests/enemy_traits_test.gd tests/hex_grid_test.gd tests/square_grid_test.gd
   tests/grid_factory_test.gd tests/route_source_test.gd tests/sim_rng_test.gd
   tests/sim_combat_test.gd tests/summon_reach_test.gd tests/golden_replay_test.gd
   tests/golden_trace_test.gd`. The full suite runs in verify (S4).
9. Golden byte-identical: `scripts/golden-regen.sh` (rewrites `tests/fixtures/golden_digests.json`
   and `tests/fixtures/golden_trace/` from `tools/golden/regen.gd` on the frozen
   `tests/fixtures/golden_data/`), then
   `git diff --exit-code -- tests/fixtures/golden_digests.json tests/fixtures/golden_trace/`.
   Exit 0 = byte-identical. Any diff is a finding: `git checkout -- tests/fixtures/` and stop.
   `golden_replay_test.gd` and `golden_trace_test.gd` passing in step 8 is the second check.
10. Commit with named paths (the moved and new paths, plus every file the sweep changed:
    `git diff --name-only` lists them), message `refactor: LT-134 sim kernel, api and grid folders`.

## 6. What S3 (tests) pins

New suite `tests/sim_layout_test.gd` (plus one G16 edit):

1. **Homes**: a table class -> folder (`SimTime`, `SimRng`, `ConfigReader` -> `res://sim/kernel/`;
   `SimEvent`, `SimCommand`, `SimEnums` -> `res://sim/api/`; the six grid/route classes ->
   `res://sim/grid/`), checked against `ProjectSettings.get_global_class_list()` paths, so a
   file moved back fails by class name. Also: each of those `.gd` has its `.uid` sibling in
   the same folder.
2. **Bottom blocks name nothing above them**: no code line (comments and strings blanked with
   `SimBoundaryTest._code_lines`) in `sim/kernel/`, `sim/api/`, `sim/grid/` names a class whose
   file lies outside those three folders (class list from `get_global_class_list()`; engine
   classes are not in it). Pins the rules<->defs fix: grid cannot drift back toward defs.
3. **defs do not name core runtime**: no code line under `sim/defs/` names a class whose file
   is under `sim/core/` except `sim/core/traits/` (the Q3a allowed edge). Pins ALLY_CONTACT.
4. **SimState is not the vocabulary**: `sim/core/sim_state.gd` declares no `enum`; G16_DENY's
   SimState branch becomes `\bSimState\b` (no enum lookahead); the G16 allowed probe "enum"
   becomes `"if p == SimEnums.Phase.BUILD:"` and a planted probe
   `"SimState enum": "if p == SimState.Phase.BUILD:"` is added.

Each new scan asserts it walked files (count > 0) and fires on one planted probe, like G10.

Controls (built and run in S4, each in a throwaway worktree, revert = code, never the test):

- **C1**: `git mv sim/kernel/sim_time.gd* sim/core/` -> test 1 fails naming `SimTime`.
- **C2**: `git mv sim/grid/hex_grid.gd* sim/rules/` -> test 1 fails naming `HexGrid` (and G3/G10
  home counts fail too).
- **C3**: in `sim/defs/tower_def.gd` return `AllySystem.ALLY_CONTACT` again -> test 3 fails
  naming `tower_def.gd`.
- **C4**: in `ui/hud.gd:311` write `SimState.Phase` again (keep `SimEnums` existing; give
  `SimState` a `const Phase := SimEnums.Phase` so it parses) -> G16 fails on `hud.gd`.

Golden: S4 reruns §5 step 9 on the final branch tip.
