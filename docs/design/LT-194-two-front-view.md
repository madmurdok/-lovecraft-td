# LT-194: view for two fronts (side fit, dawn ease, overview zoom, side HUD marker, per-side looks, rift layer)

Design note (LT-194/S1), docs only. Branch `feat/LT-194-two-front-view` off `release-0.23.0`
(440b69b). Implements LT-168 §6.2 T10 against §4.5 and §3.2, with owner decisions Q5 ("Активная
сторона (Recommended)": the camera follows the active side) and Q6 ("Только утонувшие
(Recommended)": only drowned cells look sunk). Tests are LT-195 (T11). Presentation only: no file
under `sim/` changes.

**Code this starts from (read).**

- `BoardCamera` (b2): zoom in `[1, ZOOM_MAX]`, `distance = d_fit / zoom`; `_refit` fits
  `view.grid.bounds()` (the whole map) into V; `fit()` sets zoom 1 at once; one ease
  (`_ease_b2`) of target + distance, always `EASE_SECONDS` (0.25 s); any user pan cancels it.
  `BoardView.clamp_target` clamps against the whole map, so a fit narrower than the map can
  already pan over all of it. Flat mode (`view.proj == null`) is out of LT-194: the owner
  removes it in a separate task (LT-194 Q5); LT-194 adds no flat code, leaves today's flat
  behaviour as it is, and its new b2 code assumes nothing about flat existing.
- The view has no "wave side" query, and needs none: `MapDef.two_front`, `MapDef.side_of(cell)`
  (-1 land / west, 1 sea / east, 0 spine or one-front), `MapDef.entries[i] <-> route_ids[i]`,
  and `config.waves.waves[n - 1].side` (`"land"`, `"sea"`, `""`) are all shared immutable
  config, read through `game.reader.config` / `ctx.config` as `sanity_fx.gd` and
  `figure_light.gd` already do. `_check_sides` makes `side` mandatory on a two-front map.
- `SimSnapshot.rifts` (= `Simulation.rift_preview()`), `rift_phase`, `rift_progress` exist
  (LT-192). Rows: `{cell, counts, lit}` per site, or the one site-less row
  `{route, counts, lit: false}` of a 0-site rift wave (LT-192/S4). BUILD: live lit/counts;
  WAVE FROZEN/OPEN: frozen; otherwise empty. Events: `RIFT_PLANNED {wave, cells, wanted}`,
  `RIFT_OPENED {wave, cells, lit, counts[, route_row]}`, `RIFT_CLOSED {wave, cut}`.
- `Game._consume_events`: views get each event (Board first), then on BUILD_STARTED /
  WAVE_STARTED `side_panel.sync_visible()` changes V (`camera.set_visible_rect`), which eases.
- Colours: `Board.MapLayer.fill_color(m, k)` (by kind only) feeds the 2D tiles, and under b2 the
  terrace samples that texture (`TerraceBuilder` UVs), so one colour function serves both views.
  Terrace heights are by kind only (`TerraceBuilder.height_of`).
- `FloodLayer` (LT-180) is the layer template: snapshot for state, events only for pulse/fade,
  `tick(delta)` holds the last drawn rows for a cut fade.

## 1. Active side (new pure helper `scenes/board/front_view.gd`, `class_name FrontView`)

All static, no state, so LT-195 tests them without a scene.

- `active_wave(s: SimSnapshot) -> int`: WAVE -> `s.wave_index`; else (BUILD, NONE, DONE)
  `s.wave_index + 1`; clamped to `[1, s.waves_total]` (0 when `waves_total` is 0).
- `active_side(s: SimSnapshot, waves: WavesConfig) -> int`: 0 unless `s.map.two_front`;
  otherwise `-1` for `"land"`, `1` for `"sea"`, 0 for `""` (cannot load on a two-front map, kept
  as a safe default: whole-map fit). Day shows the wave the night will bring (the one
  `route_next` / the rift preview / the flood forecast are for); night shows the running one.
- `fit_rect(m: MapDef, side: int) -> Rect2` (cells): `Rect2()` when `side == 0` or not
  `two_front`; else the x-extent of the union of `m.grid.polygon(c)` over every cell with
  `m.side_of(c) == side` **or** `m.side_of(c) == 0` (the spine column, so `L` is in the fit,
  LT-168 §4.5 "the active side plus L"), and the y-extent of `m.grid.bounds()` (the full map
  depth, so the z fit and the far-row tap height of LT-128 §6 hold). On 57x18 that is about 29.5
  columns (land) / 29 (sea).
- `side_name(side: int) -> String`: `"land"` / `"sea"` / `""`.

## 2. Camera (`scenes/board/board_camera.gd`)

### 2.1 Fit rect per side (zoom 1)

- New `var fit_rect := Rect2()` (cells; empty = the whole map, today). New
  `func _fit_bounds() -> Rect2`: `fit_rect` if it has area, else `view.grid.bounds()`.
- `_refit()` fits `_fit_bounds()` (not `grid.bounds()`), stores `d_fit` and the fit's own target
  `_fit_target` (the target `BoardProjection.fit` centred on the rect, before restoring), then
  fits `grid.bounds()` too and sets `zoom_min = minf(1.0, d_fit / d_whole)`.
- `fit()` sets the target to `_clamp_at(_fit_target, d_fit)` (today `_clamp_at(proj.target,
  d_fit)`; on a one-front map both give the centred target, since at zoom 1 the clamp ignores
  `t` on both axes: no change there). Sets `_on_fit = true`.
- Pan bounds stay the whole map (`view.clamp_target` untouched): at zoom 1 on a side, x does not
  fit, so the player can pan over the other side (LT-168 §4.5 "pan covers the whole map").
- `_on_fit` (new bool): true after `fit()` / `follow()`, false after `pan_by` or `zoom_by`.
  `set_visible_rect` (b2 branch): when `_on_fit`, the goal is the new V's `_clamp_at(
  _fit_target, d)` after `_refit()` (so the panel opening at dawn keeps the side centred in the
  smaller V); otherwise today's `_clamp_at(goal_t, d)`.

### 2.2 Dawn ease (follow the active side, LT-168 Q5)

- New `const DAWN_EASE_SECONDS := 0.8` (design choice D2) and `var _ease_secs :=
  EASE_SECONDS`; `_ease_b2(t, d, secs := EASE_SECONDS)` stores `secs`; `tick` divides by
  `_ease_secs` in the b2 ease branch only (the flat branch is not touched). Every existing
  caller keeps 0.25 s.
- New `func follow(r: Rect2, ease: bool, force := false) -> void`:
  - `not b2()`: return (no flat path). When `r == fit_rect` and not `force`, return (Q1
    decided: same side, keep the player's framing). Else `fit_rect = r`, `zoom = 1.0`, `_refit()`, then ease
    (`_ease_b2(_clamp_at(_fit_target, d_fit), d_fit, DAWN_EASE_SECONDS)`) or set at once;
    `_on_fit = true`.
  - `r` empty (one-front) and `fit_rect` empty: no-op, so a one-front map never moves at dawn.
- Trigger: `Game._consume_events`, on BUILD_STARTED, **after** `side_panel.sync_visible()` (V
  first, then the ease starts from wherever the V ease left the camera this frame, aimed at the
  new V): `board.follow_front()`. Not on WAVE_STARTED (the side does not change at dusk).
- `Board.follow_front(force := false)` (returns when `view.proj == null`): `camera.follow(FrontView.fit_rect(view.map,
  active_side()), true, force)`. `Board.fit_front()` (returns when `view.proj == null`): `camera.fit_rect = FrontView.fit_rect(
  view.map, active_side())`, then `camera.fit()` (at once): called by `sync_map` on a new map
  (replacing its bare `camera.fit()`) and by `Game._add_board_3d` (replacing its
  `board.camera.fit()`), so the first day opens on wave 1's side with no ease.
- A user pan during the dawn ease cancels it (today's rule, unchanged).

### 2.3 Overview zoom

- `zoom_by` clamps to `[zoom_min, ZOOM_MAX]` (today `[1, ZOOM_MAX]`); one-front maps have
  `zoom_min == 1`, so nothing changes there.
- Q2 recommended (snap): a notch or key (`ease == true`) with `factor < 1` at `zoom <= 1` goes
  straight to `zoom_min`; with `factor > 1` at `zoom < 1` straight to 1. Pinch (`ease ==
  false`) stays continuous in `[zoom_min, ZOOM_MAX]`. The point under the cursor keeps today's
  rule; at `zoom_min` both axes fit, so the clamp centres the whole map (overview) whatever the
  cursor.
- Picking needs nothing: `cell_at_screen` is projection-based at any distance (LT-128 §5), so
  building from the overview works. `Board3D.SEA_SIZE` (4000 cells) covers the overview
  distance (about 2x `d_fit`).

## 3. HUD side marker (`ui/hud.gd`, `ui/ui_context.gd`, `scenes/game_ui_context.gd`)

- Q3 recommended: a `FrontButton` in the bar right after the Status column (`_button(bar, "FrontButton", ctx.show_front)`), text
  `"◀ Land front"` (land, west = screen left) / `"Sea front ▶"` (sea), from
  `static func front_text(s: SimSnapshot, waves: WavesConfig) -> String` (`""` on a one-front
  map). Hidden when the text is `""`, so v1 and one-front v2 HUDs are unchanged. Refreshed in
  `_refresh_phase` (G_PHASE: BUILD_STARTED, WAVE_STARTED, WAVE_CLEARED, OUTCOME already mark it).
  Tooltip: `"Show the %s side"`. Added to the jitter list.
- Pressing it: `ctx.show_front()` (new abstract in `UiContext`; `GameUiContext.show_front()` ->
  `game.board.follow_front(true)` when the board exists): eases back to the active side at zoom
  1 even when the side did not change (the way back after a pan or the overview).
- Width: the bar fits 1200 base px today including the buyout button; the code slice checks a
  screenshot (`-- --mute`) at 1200x675 with buyout shown; if it overflows, shorten to
  `"◀ Land"` / `"Sea ▶"` (no new question).

## 4. Per-side looks (`Board.MapLayer`, `scenes/board/board_palette.gd`)

- `fill_color(m, k, side := 0)`: on PATH with `m.version >= 2`: side -1 -> new
  `BoardPalette.COLOR_CHANNEL_LAND` (road / mud, `Color(0.47, 0.40, 0.30)`), else today's
  `COLOR_CHANNEL` (wet sand / shoal). On BUILDABLE: side 1 -> new `COLOR_ISLAND_SEA` (bare rock /
  machair, `Color(0.33, 0.35, 0.31)`), else today's `Board.COLOR_BUILDABLE` (moor / fields).
  ROCK, water, the spine column (side 0) and every one-front cell: today's colours.
  `build_tris` passes `m.side_of(c)`. Colour values are a first proposal; the owner tunes them
  on the screenshot, no question now.
- **Q6 (decided): only drowned cells look sunk.** Drowned islands are already SEA in the map
  (the generator writes them so), so they draw as water at height 0 with no extra code. Nothing
  else depends on the distance to the east edge: no gradient, no darker outer islands, no lower
  terrace (`TerraceBuilder.height_of` stays by kind). This is a guard, pinned by LT-195 (B12).
- Seams (`CellLook.seam_of`) and the hex tint stay by kind and cell hash: unchanged.

## 5. Rift layer (new `scenes/board/rift_layer.gd`, `class_name RiftLayer extends BoardLayer`)

Data from `game.snapshot.rifts` / `rift_phase` / `rift_progress` only; events drive pulse and
fade, as `FloodLayer`. Reads the sim; writes nothing.

- **Placement (Q4 recommended: crack on the ground, badge upright).** Upright `RiftLayer` added
  before `EntityLayer` (so creatures stand in front of badges); its ground half via
  `_add_ground(rift_layer, "GroundRiftLayer")` placed right after `RouteLayer` in GroundRoot
  (cracks over the route highlight, under phantoms, entity ground marks and Lighting).
- **Rows.** `rows_shown() -> Array[Dictionary]`: `snapshot.rifts` while non-empty, else the
  held rows during a cut fade, else `[]`. Each row gets an anchor:
  `static func anchor_cell(m: MapDef, row: Dictionary) -> Vector2i`: `row["cell"]` when
  `row.has("cell")`; else the entry of `row["route"]` (`m.entries[m.route_ids.find(route)]`);
  `BoardView.OFF_BOARD` when the route is unknown (the row is skipped, no crash).
- **Crack (ground, site rows only).** A zigzag polyline of 5 points across the cell, its shape
  hashed from the cell (`CellLook`-style hash, presentation only), `COLOR_CRACK` dark violet
  `Color(0.35, 0.10, 0.45)`, width 3 px. Lit: drawn half length with `COLOR_CRACK_LIT`
  (the light's warm tint, `Color(0.95, 0.85, 0.55)`) at width 2. Phase OPEN: the crack widens
  into a filled sliver, its width `crack_width(lit, phase, progress)` rising to full by
  `progress` 0.25 and held (lit: 0.5 of unlit, plus a light rim). After close: nothing.
  `static func crack_width(lit: bool, phase: int, progress: float) -> float` is the pure part.
- **Badge (upright).** A dark rounded rect with the total count `badge_text(row)` = sum of
  `row.counts` values as a decimal string, at `view.cell_centre(anchor) + BADGE_OFFSET`
  (`Vector2(0, -18)`), font `ThemeDB.fallback_font` size 13, constant screen size (no
  `figure_scale`), readable at the overview. Lit site rows: light-tinted frame; the number is
  already halved by the sim (counts come from the snapshot, never halved here). Same by day
  (live) and night (frozen); nothing new is computed at the freeze.
- **0-site row (LT-192/S4, handoff 2).** `not row.has("cell")`: no crack; the badge sits on the
  route's entry cell with `COLOR_BADGE_EDGE` frame (grey, never lit) so it reads as "they come
  from the edge". `RIFT_OPENED` with `route_row` (and empty `cells`) pulses that badge.
- **Events (handoff 1: consumed here).** `on_event(ev)`:
  - `RIFT_PLANNED`: fresh day: `_pulse_t = 0`, `_fade_t = 0`, clear held rows.
  - `RIFT_OPENED`: `_pulse_t = OPEN_PULSE_S` (0.6 s, badges and cracks lightened, as the flood
    peak pulse).
  - `RIFT_CLOSED`: `cut` and rows held -> `_fade_t = CUT_FADE_S` (0.6 s) of the held rows (the
    dawn clears the snapshot before the event reaches the view); not cut -> clear held rows.
  - `tick(delta)`: ages pulse and fade; holds `snapshot.rifts` while non-empty (the arrays are
    replaced by the sim, never mutated, as the flood's).
- `tests/architecture_guard_test.gd` 799-801: the code slice removes `"RIFT_PLANNED",
  "RIFT_OPENED", "RIFT_CLOSED"` from `UNCONSUMED_OK` and rewrites the LT-192 comment line as
  "LT-194: the RIFT_* events (pinned by LT-192) are consumed by the board's RiftLayer." The
  guard is two-way (a consumed-and-pinned key fails as `wrongly_pinned`), so the edit is
  required in the same commit.
- Hover/tooltip on a badge: out of scope (no input on the layer).

## 6. Design choices (recommended option and its risk)

- **D1 Active side from config, no new sim query.** `FrontView.active_side` reads the snapshot
  and `config.waves`. Benefit: no `sim/` change, golden untouched, no SimReader pin change.
  Risk: duplicates the day/night "which wave" rule the sim keeps in `wave_index + 1`; pinned by
  B2. Rejected: a `SimReader.active_side()` forward (touches the sim API and its method pin).
- **D2 Dawn ease 0.8 s** (not 0.25 s): a side switch moves the target about 28 columns; at
  0.25 s it reads as a jump. Risk: 0.8 s of camera motion at each side change; a pan cancels it.
- **D3 Snap overview to `zoom_min`** (see Q2).
- **D5 Side fit includes the spine column** (L on screen at zoom 1, as §4.5). Risk: none known.
- **D6 Rift counts are drawn, never computed**, from `snapshot.rifts`, so the badge equals what
  spawns (LT-192 §7 guarantee). Risk: none; a halving bug would be the sim's.

## 7. Owner decisions (LT-194/S1, note approved: "Утверждаю (Recommended)")

- Q1 dawn ease when the side does not change: "Только при смене (Recommended)": ease only when
  the next wave's side differs; same side keeps the player's pan and zoom (the HUD button is
  the way back).
- Q2 overview zoom: "Один щелчок (Recommended)": one zoom-out notch from zoom 1 snaps to the
  whole map, one notch in snaps back; pinch stays continuous.
- Q3 HUD side marker: "Кнопка со стороной (Recommended)": `"◀ Land front"` / `"Sea front ▶"`
  button after the phase line; a click eases back to the active side.
- Q4 rift badge: "Счётчик стойко (Recommended)": crack on the ground, count badge upright and
  screen-sized, drawn before EntityLayer.
- Q5 flat view: "мы убираем плоский вид совсем, можешь завести задачу на его вырезание из кода.
  Нет смысла тратить время, если у нас всё будет под углом ( углы и фов еще потом доработаем на
  живых прогонах, но плоский вид точно убираем )". LT-194 is b2 only: no flat code; flat stays
  as today until the separate removal task cuts it.

## 8. Edit map

Line ranges are this worktree at 440b69b.

| File | Function / lines | Change |
|---|---|---|
| new `scenes/board/front_view.gd` | - | `FrontView`: `active_wave`, `active_side`, `fit_rect`, `side_name` (§1) |
| `scenes/board/board_camera.gd` | header doc 1-17 | add LT-194 paragraph (side fit, dawn ease, overview) |
| | consts 19-28 | `DAWN_EASE_SECONDS := 0.8` |
| | vars 38-50 | `fit_rect`, `zoom_min := 1.0`, `_fit_target`, `_on_fit`, `_ease_secs` |
| | `set_visible_rect` 65-88 | b2 branch only: goal `_fit_target` when `_on_fit`; flat branch untouched |
| | `pan_by` 89-99 | `_on_fit = false` |
| | `fit` 106-117 | target from `_fit_target`; `_on_fit = true` |
| | `zoom_by` 118-143 | clamp `[zoom_min, ZOOM_MAX]`; Q2 snap for `ease`; `_on_fit = false` |
| | `_refit` 149-159 | fit `_fit_bounds()`, store `_fit_target`; whole-map fit -> `zoom_min` |
| | `_ease_b2` 183-197 | `secs := EASE_SECONDS` param -> `_ease_secs` |
| | `tick` 284-327 | the b2 ease branch divides by `_ease_secs`; flat branch untouched |
| | new after `fit` | `follow(r, ease, force := false)` (b2 only, returns when `not b2()`, §2.2), `_fit_bounds()` |
| `scenes/board.gd` | header doc 1-44 | LT-194 lines: RiftLayer placement, side follow |
| | vars 76-86 | `rift_layer: RiftLayer`, `ground_rift_layer: GroundLayer` |
| | `_ready` 92-121 | `ground_rift_layer = _add_ground(rift_layer, "GroundRiftLayer")` after RouteLayer; `_add_layer(rift_layer, "RiftLayer")` before EntityLayer (one-set-before-_ready seam as the others) |
| | `sync_map` 140-150 | `camera.fit()` -> `fit_front()` |
| | `on_event` 286-294 | `rift_layer.on_event(ev)` |
| | `tick_effects` 302-308 | `rift_layer.tick(delta)` |
| | new after `sync_map` | `active_side()`, `fit_front()`, `follow_front(force := false)` |
| | `MapLayer.build_tris` 379-397, `fill_color` 400-408 | `fill_color(m, k, side := 0)`; `build_tris` passes `m.side_of(c)` (§4) |
| `scenes/board/board_palette.gd` | 1-16 | `COLOR_CHANNEL_LAND`, `COLOR_ISLAND_SEA` |
| new `scenes/board/rift_layer.gd` | - | `RiftLayer` (§5): consts, `on_event`, `tick`, `rows_shown`, `anchor_cell`, `badge_text`, `crack_width`, `draw_ground`, `_draw` |
| `scenes/game.gd` | `_add_board_3d` 182-198 | `board.camera.fit()` -> `board.fit_front()` |
| | `_consume_events` 291-315 | after `side_panel.sync_visible()`, on BUILD_STARTED only: `board.follow_front()` |
| `ui/ui_context.gd` | after `set_board_visible_rect` 72-73 | `@abstract func show_front() -> void` + doc |
| `scenes/game_ui_context.gd` | after `set_board_visible_rect` 91-93 | `show_front()` -> `game.board.follow_front(true)` when the board exists |
| `ui/hud.gd` | vars 14-37 | `front_button: Button` |
| | `_ready` 89-224 (Status column 144-147; jitter list 216-218) | `FrontButton` after Status; add to jitter list |
| | `_refresh_phase` 305-315 | text / visible from `front_text` |
| | new after `phase_text` 447-459 | `static func front_text(s, waves) -> String` |
| `tests/architecture_guard_test.gd` | 799-801 | drop the three `RIFT_*` from `UNCONSUMED_OK`, comment line (§5) |
| `tests/board_layers_test.gd` | `test_board_creates_the_five_layers_in_draw_order` 321-345 | expected orders: upright `["GroundRoot", "RiftLayer", "EntityLayer", "FxLayer", "OverlayLayer"]` (indices +1), ground adds `"GroundRiftLayer"` after `"RouteLayer"` (the code changes the order, so the code slice updates this pin) |

Read for context only: `BoardProjection.fit` 112-136, `clamp_target` 138-163, `_centre_on`
185-188; `BoardView.clamp_pan` 89-104, `clamp_target` 115-120, `set_target` 123-130,
`cell_centre` 346-347; `FloodLayer` (whole, 133 lines: the layer template); `OverlayLayer._draw`
19-35 (upright text at `view.cell_centre`); `BoardLayer` (30 lines); `Hud._refresh_phase`
305-315 and `REFRESH_ON` 67-87; `SidePanel.sync_visible` (`ui/side_panel.gd` 226); `RiftSystem.preview` 190-222
(`sim/core/systems/rift_system.gd`, row shapes); `SimEvent` RIFT_* docs (`sim/api/sim_event.gd`
51-61); `MapDef.side_of` 331-334, `route_ids` / `entries` order (LT-190 §1); `HexGrid.polygon`
63-68, `bounds` 110-111; `Game._add_board_3d` 182-198 (boot order: Board `_ready` runs with
`view.proj == null`, so the first fit is `_add_board_3d`'s).

**References this relied on (grep: g-mesh indexes only go/python/rust/typescript, not
GDScript).**

- Who reads the wave side: `grep -rnE "\.side\b|side_of|two_front|route_side" sim scenes ui
  tools --include="*.gd"` -> only `sim/` (config checks, route_system, spawn_system,
  flood_rules, rift_rules) and tools; no view reader today.
- Who emits RIFT_*: `grep -n RIFT sim/api/sim_event.gd`, `RiftSystem` (LT-192 §6); who lists
  them unconsumed: `grep -n RIFT tests/architecture_guard_test.gd` -> 799-801.
- Who sets the camera: `grep -rn "\.fit()" scenes tests` -> `Board.sync_map` 149,
  `Game._add_board_3d` 194, tests `board_projection_test` 214, `board_height_view_test` 175,
  `board_b2_game_test` 212, `barricade_board_test` 137/169 (all one-front: unchanged);
  `set_visible_rect` via `GameUiContext.set_board_visible_rect` 91-93 (SidePanel).
- `fill_color` callers: `grep -rn "fill_color\|MapLayer" scenes tests tools` -> only
  `build_tris`; `tests/board_v2_look_test.gd` pins one-front v2 fills (unchanged).
- Layer order pin: `grep -rn "\"OverlayLayer\"\]" tests` -> `board_layers_test.gd` 328/333.
- Config from the view: `grep -rn "reader.config\|ctx.config" scenes ui` (sanity_fx,
  relic_tokens, figure_light, lighting, tower_picker): the sanctioned path.

## 9. Golden replays

Unaffected, byte-identical, no regen. No file under `sim/`, `io/` or `tools/` changes; no RNG
draw, event, state, snapshot field or SimReader member is added. The view reads config and the
snapshot only; `golden_runs` drives the sim without scenes. One-front maps (golden data, the
shipped v1 map, LT-172..LT-181 fixtures) take the old path everywhere: `fit_rect` empty,
`zoom_min` 1, side 0 colours, marker hidden, no rift rows.

## 10. Behaviours for LT-195 (one test each; control = revert this code, the test must fail)

| # | Behaviour | Implemented by | Control revert |
|---|---|---|---|
| B1 | land `fit_rect` holds every west cell and L, no east cell centre; sea mirrored; one-front -> `Rect2()` | `FrontView.fit_rect` | drop the `side_of == 0` term (L outside the land rect) |
| B2 | active side: BUILD -> wave `wave_index + 1`'s side, WAVE -> wave `wave_index`'s; one-front 0 | `FrontView.active_side` / `active_wave` | use `wave_index` by day |
| B3 | zoom 1 on two-front fits the side rect: its bbox inside V, the other side's far edge outside V | `BoardCamera._refit` / `fit` | `_refit` fits `grid.bounds()` |
| B4 | `zoom_min = d_side / d_whole < 1` on two-front; `== 1` and `zoom_by(0.8)` a no-op on one-front | `BoardCamera._refit` / `zoom_by` | clamp lower bound back to 1 |
| B5 | one zoom-out notch at zoom 1 -> `zoom == zoom_min`, whole map inside V; one notch in -> 1 | `BoardCamera.zoom_by` (snap) | `z = zoom * factor` (no snap) |
| B6 | BUILD_STARTED with a side change: easing, goal = new side's fit target, still easing after 0.25 s, at goal after 0.8 s | `Game._consume_events` -> `Board.follow_front` -> `BoardCamera.follow`, `_ease_secs` | `follow` eases with `EASE_SECONDS` (or drop the call) |
| B7 | same side at dawn: no ease, pan and zoom kept (Q1) | `BoardCamera.follow` | remove the `r == fit_rect` early return |
| B8 | panel shows at dawn on a fitted camera: goal recentred on the side for the new V | `BoardCamera.set_visible_rect` (`_on_fit`) | always `_clamp_at(goal_t, d)` |
| B9 | HUD marker: hidden one-front; "◀ Land front" / "Sea front ▶" by active side; flips at BUILD_STARTED; press -> camera goal = side fit at zoom 1 | `Hud.front_text`, `_refresh_phase`, `GameUiContext.show_front` | `front_text` from `wave_index` by day |
| B10 | looks by side: land PATH `COLOR_CHANNEL_LAND`, sea PATH `COLOR_CHANNEL`, sea BUILDABLE `COLOR_ISLAND_SEA`, land BUILDABLE `COLOR_BUILDABLE`; one-front unchanged | `MapLayer.fill_color` / `build_tris` | `build_tris` passes side 0 |
| B11 | spine column and L keep today's colours on two-front | `MapLayer.fill_color` | treat side 0 as land |
| B12 | Q6 guard: two east ISLAND cells at different x have the same base colour and terrace height as each other (height == west ISLAND's) | `fill_color`, `TerraceBuilder.height_of` | (guard; control: lerp the sea island colour by x) |
| B13 | site rows: badge = sum of counts, lit row shows the snapshot's halved number and lit look; crack only on site rows | `RiftLayer.badge_text`, `anchor_cell`, `draw_ground` | `badge_text` takes the first type only |
| B14 | 0-site row: anchored on `entries[route_ids.find(route)]`, no crack, never lit; unknown route skipped, no error | `RiftLayer.anchor_cell` | read `row["cell"]` unconditionally |
| B15 | RIFT_CLOSED cut: held rows fade over `CUT_FADE_S`; not cut: gone at once; RIFT_PLANNED clears | `RiftLayer.on_event` / `tick` | ignore `cut` |
| B16 | OPEN: crack width rises with `rift_progress`; lit at half; RIFT_OPENED starts the pulse | `RiftLayer.crack_width`, `on_event` | width constant in OPEN |
| B17 | guard: RIFT_* consumed in scenes/, not in `UNCONSUMED_OK` | `architecture_guard_test` + `RiftLayer.on_event` | (the guard itself) |
| B18 | one-front camera unchanged: existing `board_projection_test` / `board_camera_test` pins pass | `BoardCamera` | (existing tests) |

Candidate controls for the tests slice (6-8): B1, B2, B3, B5, B6, B10, B14, B15.

## 11. Out of scope

Tests (LT-195), balance and lab (LT-196+), data (`data/waves.json` sides, rift blocks, the
shipped two-front map: T14), sim changes, badge tooltips, minimap, rift sounds.
