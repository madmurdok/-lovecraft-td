# LT-137: FX renderer registry (one script per fx kind, colours in look rows)

Source: LT-94 C3 / X5, LT-95 #4 / X4, LT-96 G7 (all three: "make looks a registry, one file
per look"). Base: `release-0.18.0` (`4a5d5a0`). Design slice S1; no code changes here.
Owner answers (§6): Q1 "Да, как C4 (Recommended)"; Q2 "Перекраска через looks.json".

Goal: `FxLayer`'s two draw ladders become one lookup in a registry of per-kind renderer
scripts under `scenes/board/fx/` (builders included, C4); the seven attack-look colours leave
`Board` and live as literals in `LookCatalog`'s built-in rows, and `data/looks.json` may
recolour a built-in look and set its accent colour (C5). With the shipped looks.json: pixels,
timings, warm-up and FPS unchanged.

## 1. Current state

### 1.1 The ladders (`scenes/board/fx_layer.gd`, 838 lines)

| ladder | where | what it dispatches |
|---|---|---|
| L1 upright | `_draw_effects` `:380-394` (match `:382-394`) | 6 arms: tracer, harpoon, astray, dynamite, shell, lift |
| L2 ground | `draw_ground` `:404-434` (match `:412-434`) | 11 arms: wave, astray, dynamite, shell, beam, banish, blast, death, dissolve, leak, lift; death / dissolve / leak are inline one-liners (`:427-432`) |
| (L3 builder) | `_shot_fx` `:187-259` (match `:227-257`) and the SHOT arm of `on_event` `:122-139` | per-kind ttl / end / radius / pass_t / factor / detonate fields; banish cap, dynamite `throw_tick`, beam `end_tick` + `_drop_beam` |

L1 and L2 are the task. L3 is the third ladder the reviews counted (LT-94 C3 "three match
ladders"); it moves too, as C4 (owner Q1).

The non-SHOT event arms of `on_event` (BLAST, DIED, FAKE_DISSOLVED, TOWER_LIFTED, LEAKED,
`:140-165`) dispatch on the *sim event type*, not on an fx kind; they stay as they are.

### 1.2 Each fx kind and its colour

| kind | made by | passes | primary colour today | fixed colours (stay) |
|---|---|---|---|---|
| tracer | SHOT, look `tracer` | U | `fx.color` <- row <- `Board.TRACER_COLOR` (`board.gd:55`); fallback same (`fx_layer.gd:489`) | - |
| harpoon | SHOT, look `harpoon` | U | `Board.HARPOON_COLOR` (`:56`), fallback `:518` | - |
| astray | SHOT of any look, astray with no hits (`:216-226`) | U+G | `FxLayer.COLOR_ASTRAY` (`fx_layer.gd:33`), ignores `fx.color` | - |
| dynamite | SHOT, look `dynamite` | U+G | `Board.DYNAMITE_COLOR` (`:61`), fallback `:727` | `DYN_STICK_COLOR`, `DYN_SMOKE`, literals in `_draw_stick` `:804-814` |
| shell | SHOT, look `shell` | U+G | `Board.SHELL_COLOR` (`:65`), fallback `:660` | `SHELL_SMOKE`, flash literals `:682`, `:690`, `:707` |
| lift | TOWER_LIFTED | U+G | `FxLayer.LIFT_COLOR` (`:90`) | - |
| wave | SHOT, look `wave` | G | `Board.WAVE_RIM` (`:57`), fallback `:558`; `COLOR_ASTRAY` rim when astray | `WAVE_FILL` |
| beam | SHOT, look `beam` | G | `Board.BEAM_COLOR` (`:71`), fallback `:585` | `BEAM_CORE` |
| banish | SHOT, look `banish` | G | `Board.BANISH_COLOR` (`:76`), fallback `:619` | `BANISH_GHOST` |
| blast | BLAST | G | `fx.color` <- `LookCatalog.blast_color(def)` (dynamite row or its variant); fallback `Board.DYNAMITE_COLOR` `:820` | `DYN_SMOKE`, flash literal `:829` |
| death | DIED | G | `FxLayer.COLOR_DEATH` (`:31`) | - |
| dissolve | FAKE_DISSOLVED | G | `FxLayer.COLOR_DISSOLVE` (`:32`; also `relic_tokens.gd:139`) | - |
| leak | LEAKED | G | `Board.COLOR_LEAK` (`board.gd:54`; also `overlay_layer.gd:53-54`) | - |

U = drawn in L1 (upright, over figures), G = in L2 (ground canvas). A U+G kind's function
takes `gci` (null = upright pass) so both halves share one timing (LT-128 §1/§8).

Other colour readers: `LookCatalog.builtin()` (`look_catalog.gd:84-104`) builds the seven
tower rows from `Board.*_COLOR` (`:89-95`); `EntityLayer` reads `Board.BANISH_COLOR` for the
sealed lid (`entity_layer.gd:493`) and the row colour through `attack_color` /
`LookCatalog.row` (`:286`, `:546`); `_draw_warmup` uses `Board.TRACER_COLOR` (`:367`).
Tests: `look_catalog_test.gd:93-99,175,178,186-195`, `look_render_test.gd:134-135,157,209`,
`tower_attack_visuals_test.gd:483-485,598-600`.

Guard facts that shape the design (`tests/architecture_guard_test.gd`):
- G17 (`:511-689`): a file's block is its *exact* directory (`_g17_block_of` `:602`); a file
  in an unmapped directory fails the test. `scenes/board -> scenes` (`Board`) is closed;
  `look_catalog.gd -> Board` is a known violation (`:575`) that this task removes.
- G2 role (`:126-176`): `G2_ROLE_NO_ARC_FILES` lists `fx_layer.gd` (no raw `draw_arc`), and
  asserts every listed file was scanned.
- `lt62_fps_test.gd:133-153` reads `_draw_warmup`'s source from `fx_layer.gd`; spies override
  `_draw_effects` / `_draw_warmup` (`board_layers_test.gd:47-62`, `board_b2_game_test.gd:338`,
  `lt62_fps_test.gd:26`) and read `_line_drawn` / `_polyline_drawn` / `_polygon_drawn`.

## 2. Registry shape

### 2.1 Files (all under `scenes/board/fx/`, block `scenes/board`)

- `fx_renderer.gd`: `class_name FxRenderer extends RefCounted`, the base.
- `fx_registry.gd`: `class_name FxRegistry extends RefCounted`, static, never instanced.
- One script per kind, 13: `fx_tracer.gd` (`FxTracer`), `fx_harpoon.gd`, `fx_astray.gd`,
  `fx_dynamite.gd`, `fx_shell.gd`, `fx_lift.gd`, `fx_wave.gd`, `fx_beam.gd`, `fx_banish.gd`,
  `fx_blast.gd`, `fx_death.gd`, `fx_dissolve.gd`, `fx_leak.gd`. Each extends `FxRenderer`
  and holds its `_draw_*` body (plus its private helper: `_draw_stick` -> `fx_dynamite.gd`,
  `_draw_shell_impact` -> `fx_shell.gd`). The doc comments of `board.gd:58-75` (LT-47/48/50/51
  effect descriptions) move to the headers of their scripts.

### 2.2 Renderer interface

```gdscript
class_name FxRenderer
extends RefCounted
## Stateless: one shared instance per kind serves every FxLayer (tests make many).

var upright := false  ## drawn in FxLayer._draw_effects (gci null)
var ground := false   ## drawn in FxLayer.draw_ground (on gci)
var fallback_color := Color.BLACK  ## for an fx dict without "color" (hand-built in tests)
var fallback_accent := Color.BLACK  ## C5: same for "accent" (kinds with an accent, §3.1)

## Draws `fx` on `layer` (upright pass, gci null) or on `gci` (ground pass).
func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	pass

# SHOT kinds only (C4, owner Q1): the old _shot_fx / on_event arms.
func shot_fx(layer: FxLayer, t: TowerRecord, data: Dictionary, look: String, row: Dictionary) -> Dictionary:
	return layer.base_shot_fx(t, data, look, row, self)  # generic dict, then shape()
func shape(layer: FxLayer, fx: Dictionary, t: TowerRecord, data: Dictionary) -> void:
	pass  # ttl / end / radius / pass_t / factor / detonate_tick
func fizzle_radius() -> float:
	return -1.0  # an empty astray shot's ring; wave: FxLayer.WAVE_FIZZLE_CELLS
func on_shot(layer: FxLayer, fx: Dictionary, tick: int, t: TowerRecord) -> void:
	pass  # dynamite: throw_tick; beam: end_tick + layer._drop_beam
func cap(t: TowerRecord, row_cap: int) -> int:
	return row_cap  # banish: maxi(row_cap, t.stats.banish_targets())
```

`draw` keeps today's `gci` contract unchanged, so each body moves with one mechanical
rewrite: an upright `draw_*(` becomes `layer.draw_*(`, `view` / `board` / `game` / `alpha`
become locals read once from `layer` at the top, the shared helpers are called on `layer`
(`_tower_end`, `_body_end`, `_elapsed`, `_wave_points`, `_waver_points`, `arc_point`,
`FxLayer._air`), and a warm-up flag is set as `layer._line_drawn = true` (names kept: tests
read them). Banish overrides `shot_fx` (it builds a different dict, `:193-200`).

Constants stay in `FxLayer` (renderers read `FxLayer.TRACER_SECONDS` etc.): most are shared
by the builder, two renderers or tests (e.g. `WAVE_FLASH` by wave, shell, blast;
`BEAM_RIM_CELLS` by beam, banish; 12 are read by tests). Compile-time constants cost nothing
at run time. A new kind keeps its own constants in its script.

### 2.3 Registry and loading

```gdscript
class_name FxRegistry
extends RefCounted
static var _all: Dictionary[String, FxRenderer] = {}
static var _up: Dictionary[String, FxRenderer] = {}
static var _ground: Dictionary[String, FxRenderer] = {}

static func all() -> Dictionary[String, FxRenderer]:  # built once, on first use
	if _all.is_empty():
		_all = {"tracer": FxTracer.new(), "harpoon": FxHarpoon.new(), ... 13 entries}
		for k in _all:  # fallback colour from the built-in look row of the same id
			var row: Dictionary = LookCatalog.builtin().get(k, {})
			if row.has("color"): _all[k].fallback_color = row["color"]
			if _all[k].upright: _up[k] = _all[k]
			if _all[k].ground: _ground[k] = _all[k]
	return _all
static func upright() -> Dictionary[String, FxRenderer]  # all(); return _up
static func ground() -> Dictionary[String, FxRenderer]   # all(); return _ground
```

- Explicit list in code, built in a static func (not a `const` Dictionary: LT-104 §2.1 notes
  the cyclic-parse risk of a const naming classes that name it back). No directory scan:
  an exported build holds `.gdc`/`.remap`, not the `.gd` names.
- Keyed by the kind string that `fx["kind"]` already carries and that a look row's `fx`
  field names; no new id space. The blast fallback is `LookCatalog.builtin()["dynamite"]`
  (blast has no row of its own: set explicitly).
- `FxLayer` keeps `_up` / `_ground` references in members (`var _up := FxRegistry.upright()`),
  so the per-frame path has no static call.

Dispatch (both ladders become this; the method names stay, the spies override them):

```gdscript
func _draw_effects() -> void:
	for fx in effects:
		var r: FxRenderer = _up.get(fx["kind"])
		if r != null:
			r.draw(self, fx, null)
```

`draw_ground` likewise with `_ground` and `ci`. An unknown kind draws nothing, as the
`match` without a default arm does today (no per-frame error); the registry completeness
test (§5 P1) catches a missing entry instead.

### 2.4 Adding a kind (after this task)

1. New `scenes/board/fx/fx_<kind>.gd`: `class_name Fx<Kind> extends FxRenderer`; `_init` sets
   `upright` / `ground`; `draw` (and for a SHOT kind `shape`, maybe `on_shot` / `cap`).
2. One line in `FxRegistry.all()`.
3. A tower look: a built-in row in `LookCatalog.builtin()` with its colour literal and
   `fx: "<kind>"` (plus a `derived_tower_look` arm if it is a new mode). An event kind: an
   `on_event` arm appending `{"kind": "<kind>", ...}`.
4. Tests: the kind's own visual test; P1 already fails until step 2 is done.

Edit sites for a new look drop from 4 places in `fx_layer.gd` + `board.gd` (LT-95 §5-6) to
1 new file + 1 registry line + 1 catalog row.

## 3. Colour move

| constant (`scenes/board.gd`) | goes to | readers rewritten |
|---|---|---|
| `TRACER_COLOR` `:55` | literal in `LookCatalog.builtin()["tracer"].color` | warm-up `fx_layer.gd:367` -> `LookCatalog.color("tracer")`; renderer fallback -> `fallback_color` |
| `HARPOON_COLOR` `:56` | row `harpoon` | fallback |
| `WAVE_RIM` `:57` | row `wave` | fallback |
| `DYNAMITE_COLOR` `:61` | row `dynamite` | fallbacks (dynamite, blast) |
| `SHELL_COLOR` `:65` | row `shell` | fallback |
| `BEAM_COLOR` `:71` | row `beam` | fallback |
| `BANISH_COLOR` `:76` | row `banish` | fallback; `entity_layer.gd:493` -> `LookCatalog.color("banish")` |
| `COLOR_LEAK` `:54` | `BoardPalette.COLOR_LEAK` (LT-151 home for colours both Board and layers name) | `fx_leak.gd`, `overlay_layer.gd:53-54` |

The literal values are copied from `board.gd` as they stand at `4a5d5a0` (computed, not
retyped: the implementer moves the right-hand sides). `COLOR_LEAK` moves because a renderer
under `scenes/board/fx/` may not name `Board` (G17); it is no attack look, so it gets no row.

C1 leaves the `data/looks.json` schema as it is; C5 extends it (§3.1). The colour reaches a
renderer as today: `_shot_fx` copies `row.color` into `fx.color`, `blast_color` into a blast.

Defaults / fallback:
- Unknown look id: `LookCatalog.row` -> `_none_row` (BLACK, no fx), unchanged.
- An fx dict without `color` (tests build these, `lt62_fps_test.gd:165-169`): the renderer's
  `fallback_color`, set once from the built-in row of the same id (= today's `Board` constant).
- Fixed per-renderer colours: the five accents of §3.1 become row data in C5 (their
  `FxLayer` constants stay as the code defaults); the rest (death, dissolve, astray, lift,
  `DYN_STICK_COLOR`, the flash literals) stay `FxLayer` constants or literals.
- `FxLayer.COLOR_DISSOLVE` stays where it is (read by `relic_tokens.gd:139`).

Comment updates: `board.gd:46-48` (palette paragraph), `look_catalog.gd:34`
("a const could not name Board's colours").

### 3.1 looks.json recolour and accent (owner Q2, commit C5)

Schema change: a `looks` entry keyed by a **built-in id** (no `base`) overrides that built-in
row, and tower looks gain an optional `accent` colour:

```
looks {<built-in id>: {color?, accent?, cap?}            tower built-in, recoloured in place
       <built-in id>: {color?, radius?, ring?}           the `enemy` built-in
       <variant id>:  {base, color?, accent?, cap?}      tower variant (as today + accent)
       <variant id>:  {base, color?, radius?, ring?}}    enemy variant (as today)
```

`accent` is the look's second colour, today a fixed constant in one renderer. Built-in
defaults (the row stores the `FxLayer` constant itself, by reference, never a retyped literal):

| look | accent default | read by |
|---|---|---|
| wave | `FxLayer.WAVE_FILL` (`fx_layer.gd:54`, alpha 0.55: the renderer keeps `accent.a * (1 - k)`) | fx_wave |
| shell | `FxLayer.SHELL_SMOKE` (`:74`) | fx_shell (flight and impact smoke) |
| dynamite | `FxLayer.DYN_SMOKE` (`:65`) | fx_dynamite (dud smoke), fx_blast (via `blast_accent`) |
| beam | `FxLayer.BEAM_CORE` (`:79`) | fx_beam |
| banish | `FxLayer.BANISH_GHOST` (`:86`) | fx_banish |
| tracer, harpoon, aura, searchlight, summon, enemy | none (no `accent` key in the row) | - |

Defaults, byte-identical: with no entry for an id (the shipped `data/looks.json` has empty
sections) its row is the code row, whose `color` is C1's literal and whose `accent` is the
same `FxLayer` constant the renderer reads today; the value only travels through `fx` instead
of a constant. The sim never loads LookCatalog, so golden output cannot change; visuals do not
change with the shipped file.

Resolution order in `_rebuild` (`look_catalog.gd:320-336`): copy the built-in rows; apply the
built-in-id entries to the copies (the static `_builtin_rows` stays the code defaults, so
`builtin()` keeps answering "what the code ships"); then build variants from the *resulting*
base rows, so a variant inherits a recoloured base unless it sets its own field. Everything
that reads a row follows a recolour: the tower frame and glyph (`attack_color`), the effect,
`ally_color` / `blast_color`, the sealed lid (`entity_layer.gd:493` after C1).

Validation (`validate`, `look_catalog.gd:237-299`), same policy as today: every problem is a
`push_error`, an invalid table is used as `{}` (all code defaults), and `Main` refuses to start
(`main.gd:48-51`).
- Built-in id with `base` -> `looks.<id>.base: a built-in look takes no base`. This replaces
  `looks.<id>: shadows a built-in look` (`:255-257`; test `look_catalog_test.gd:217`).
- Fields: built-in tower id `{color, accent, cap}`, variant tower `{base, color, accent, cap}`,
  enemy as today; others -> the existing "unknown field" error.
- `accent` on a look whose (base) row has no accent -> `looks.<id>.accent: look <base> has no
  accent colour` (no silently ignored field).
- `accent` values: `_check_color` as for `color` (`:305-312`): `[r, g, b]` or `[r, g, b, a]`,
  each 0..4; three channels give alpha 1.0 (a wave fill from data is then opaque unless it
  gives the alpha: noted in the file header comment).

Code changes (all in C5):
- `look_catalog.gd:3-17` header (schema above); `:22` `TOWER_FIELDS` += `accent`;
  `:84-104` `builtin()` and `:107-109` `_tower_row` (an `accent` arg, key omitted when null);
  `:176-202` new `accent(id)` and `blast_accent(def_id)` (`def_color` `:184-194` generalised to
  a field name); `:237-299` `validate`; `:320-336` `_rebuild`.
- `fx_layer.gd`: the generic shot dict (`_shot_fx`, after C4) copies `row.accent` when present;
  `on_event` BLAST (`:140-145`) adds `"accent": LookCatalog.blast_accent(def)`.
- `fx_renderer.gd` `fallback_accent`; `fx_registry.gd` sets it from `builtin()` (blast from
  `dynamite`), like `fallback_color`.
- Renderers wave, shell, dynamite, beam, banish, blast: `fx.get("accent", fallback_accent)`
  replaces the constant.
- `data/looks.json`: unchanged (empty sections).

## 4. Performance

The draw path is per frame x per live effect x 2 passes; today's dispatch is a String `match`
(up to 11 sequential compares) and a call on `self`.

| risk | how the design avoids it |
|---|---|
| Per-frame allocation (renderer per effect, Array of args, Callable binds) | Renderers are built once and shared (static cache); dispatch is a typed method call, no `Callable.call`/`callv` (they allocate an args Array). No new Dictionary/Array per frame. |
| Lookup cost | One `Dictionary.get` on a short String per effect per pass, against up to 11 string compares today: equal or cheaper. The pass dicts hold only kinds with that half, so a ground-only kind costs no call in the upright pass (as today's missing arm). |
| Member access through another object | Inside a renderer, `layer.view` is a named get (slower than a `self` member). Each `draw` reads `view`, `board`, `game` from `layer` once into locals; constants (`FxLayer.X`) are compile-time. |
| Default argument evaluated every draw | `fx.get("color", fallback_color)` reads a member; never `fx.get("color", LookCatalog.color(...))`, which would call into the catalog on every draw (allowed only transiently in commit 1, gone in commit 3). |
| Data colours (C5) read in the draw | Row colours and accents are copied into the fx dict once per SHOT / BLAST; a renderer reads `fx.get("accent", fallback_accent)` (a member). No LookCatalog call per frame; `_rebuild` runs only on load or `use()`. |
| Warm-up regress (first-use stall back) | `_draw_warmup` and its flags stay on `FxLayer`; renderers set the flags on the same draws as today (lt62 tests P2-P4 unchanged). |

Measure (later slice): FPS / frame time with `-- --mute` and `--frame-stats` (FrameStats,
LT-38) on the same busy scene before (base `4a5d5a0`) and after, with `uptime` and
`/usr/bin/time -p` recorded; plus `game.gd`'s effect count in the spike context to confirm
equal load. Expected: no difference beyond noise.

## 5. Edit map (commit order; suite green after each)

Read for context first: `fx_layer.gd` `on_event` `:120-166`, `_shot_fx` `:187-259`,
`_draw_warmup` `:365-373`, `_draw_effects` `:380-394`, `draw_ground` `:404-434`, one U+G
renderer (`_draw_shell` `:659-694`); `look_catalog.gd` `builtin` `:84-104`, `_rebuild`
`:320-336`, `validate` `:237-299`; `board_palette.gd`; guard `:126-176`, `:522-535`, `:567-577`.

**C1 `refactor: LT-137 attack-look colours into LookCatalog rows`**
- `scenes/board.gd:46-48,54-76`: delete the 8 constants (move the LT-47..51 comments to
  `look_catalog.gd` beside their rows for now).
- `scenes/board/board_palette.gd`: add `COLOR_LEAK`.
- `scenes/board/look_catalog.gd:34,89-95`: literals.
- `scenes/board/fx_layer.gd:367,432,489,518,558,585,619,660,727,820`: `LookCatalog.color(id)` /
  `BoardPalette.COLOR_LEAK`.
- `scenes/board/entity_layer.gd:493`, `scenes/board/overlay_layer.gd:53-54`.
- Tests: `look_catalog_test.gd:93-99` take the literals (this pins the values);
  `:175,178,186-195`, `look_render_test.gd:134-135,157,209`,
  `tower_attack_visuals_test.gd:483-485,598-600` -> `LookCatalog.color("<id>")`.
- Guard: delete the `look_catalog.gd -> Board` row (`:575`; the stale check demands it).

**C2 `refactor: LT-137 FxRegistry dispatch for the fx draw passes`**
- New `fx/fx_renderer.gd`, `fx/fx_registry.gd`, 13 `fx/fx_<kind>.gd` whose `draw` still calls
  back into `layer._draw_<kind>(fx, gci)` (adapters; death/dissolve/leak bodies move now,
  they are one line each).
- `fx_layer.gd:380-394`, `:404-434`: the dispatch of §2.3; `_up` / `_ground` members.
- Guard: `G17_BLOCK_OF_DIR` += `"res://scenes/board/fx": "scenes/board"` (`:528`);
  G2 no-arc covers every file under `res://scenes/board/fx/` (a dir prefix next to
  `G2_ROLE_NO_ARC_FILES`, and the scanned-count assertion `:175` counts them).

**C3 `refactor: LT-137 move each fx renderer body into its script`**
- `fx_layer.gd:452-462,488-787,802-838`: each `_draw_*` body (with `_draw_stick`,
  `_draw_shell_impact`) moves into its script per §2.2; the adapters go; `fallback_color`
  replaces `fx.get("color", LookCatalog.color(..))`. Stays in `FxLayer`: `_tower_end`,
  `_body_end`, `_air`, `_elapsed`, `_wave_points`, `_waver_points`, `arc_point`, `astray_end`,
  warm-up, flags, constants. `fx_layer.gd` drops from ~838 to ~400 lines.
- One kind per hunk; mechanical. Board-move comments go to the script headers.

**C4 `refactor: LT-137 per-kind shot builders` (owner Q1)**
- `fx_layer.gd:187-259`: `_shot_fx` keeps the generic part and astray substitution, calls
  `r.shot_fx` / `r.shape` / `r.fizzle_radius`; the `match kind` `:227-257` and the
  `kind == "banish"` branch `:193-200` move to their scripts.
- `on_event` `:122-139`: `r.on_shot(...)`, `_add_attack_fx(fx, r.cap(t, cap))`; the three
  `kind ==` checks go.

**C5 `feat: LT-137 looks.json recolours built-in looks and sets accents` (owner Q2)**
- The code changes listed at the end of §3.1; `look_catalog_test.gd:217` takes the new
  message. Last, because it needs the renderer scripts (C3) and the per-kind builder (C4).

### Behaviours the tests slice must pin

| # | behaviour | control (revert in a throwaway worktree, test must fail) |
|---|---|---|
| P1 | Registry completeness: every built-in row's non-empty `fx` and every event kind (astray, blast, death, dissolve, leak, lift) has a renderer; `FxRegistry.upright().keys()` == the 6 L1 kinds and `ground().keys()` == the 11 L2 kinds of §1.1 | drop `lift` from `all()`; flip `fx_beam.upright` |
| P2 | Built-in colours unchanged: the 7 row colours equal today's values (literal table) and `BoardPalette.COLOR_LEAK` equals today's leak red | change one literal |
| P3 | `fallback_color` / `fallback_accent` of each kind equal its code row (`builtin()`), blast's equal dynamite's, also after `LookCatalog.use()` of a recolouring table | drop the fallback loop |
| P4 | Renderers are shared: `FxRegistry.all()` returns the same instances on every call and two FxLayers dispatch to the same objects (no per-frame / per-layer allocation) | build `all()` fresh per call |
| P5 | A variant colour from looks.json still reaches `fx.color` of a SHOT and a blast (existing `look_render_test` covers; keep green) | - (existing) |
| P6 | An unknown kind in `effects` draws a frame without a SCRIPT ERROR and without a renderer call | make dispatch assert on a missing kind |
| P7 | `fx_layer.gd` has no `match fx["kind"]` and no `_draw_<kind>` funcs left (source read, like `lt62_fps_test:133`) | restore one arm |
| P8 | (C4) shot builder fields: existing `tower_attack_visuals_test` ttl/end/radius/cap/end_tick tests stay green; add one for banish cap via `FxBanish.cap` | revert banish `cap` override |
| P9 | (C5) Defaults byte-identical: with the shipped `data/looks.json`, every row's `color` and `accent` equal `builtin()`; the 5 accents are exactly the `FxLayer` constants (`WAVE_FILL` with alpha 0.55); the other looks have no `accent` key | give wave's row `Color(WAVE_FILL, 1.0)` |
| P10 | (C5) Recolour a built-in: `{"looks": {"tracer": {"color": [1, 0, 0]}}}` -> `row("tracer").color`, `attack_color("tracer")` and a SHOT's `fx.color` are red; `builtin()["tracer"].color` is unchanged | skip the built-in pass in `_rebuild` |
| P11 | (C5) A variant inherits a recoloured base and keeps its own `color` when it sets one | apply variants before built-in overrides |
| P12 | (C5) Accent flows: a beam accent reaches the SHOT's `fx.accent`; a dynamite accent reaches a BLAST's `fx.accent` (`blast_accent`), also through a tower override | drop the accent copy in the shot dict |
| P13 | (C5) Validation: built-in id with `base`; `accent` on `tracer` and on a tracer variant; accent `[5, 0, 0]` and `[1, 1]`; each named in `errors()`, the table used as `{}` | remove the no-accent check |

Controls: run the 8 marked by the verify slice, P1, P2, P4, P9, P10, P11, P12, P13 (one per
behaviour; P3, P5-P8 are pinned by existing tests or are a source read).

Existing coverage that must stay green untouched: warm-up flags per kind
(`lt62_fps_test.gd:205-227`), warm-up rect (`:133`), b2 ground/upright split
(`board_b2_game_test`, `board_height_game_test`), spies on `_draw_effects`, guards G2/G17.

## 6. Owner decisions (2026-11-30)

- **Q1 Builder scope: "Да, как C4 (Recommended)".** Asked: move the per-kind shot-builder arms (`_shot_fx` match, `on_event`
  kind checks) into the renderer scripts as C4 (recommended: a new look becomes one file;
  risk: C4 touches gameplay-facing effect fields, covered by existing visual tests), or stop
  after C3 (renderers only; a new SHOT look still edits `_shot_fx`).
- **Q2 Colours in data: "Перекраска через looks.json"** (not the recommended option; designed
  in §3.1, commit C5). Asked: keep built-in colours as code rows with looks.json unchanged
  (recommended: a missing/invalid looks.json still draws correctly; LT-104's "never shadows a
  built-in" holds), or let looks.json recolour built-in ids / add a second `accent` colour
  (beam core, smoke) per row (more tunable without code; risk: a bad file recolours shipped
  looks, validator and tests grow).
