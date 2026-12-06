# LT-203: remove the flat board view

Owner decision (LT-194/Q5, 2026-12-04): the flat (top-down) view goes completely; b2 (the
tilted 3D view, LT-128) becomes the only board view on desktop and web. Angles and FOV are
out of scope (tuned later on live runs; the `--tilt`/`--fov`/`--board-scale` debug flags
stay for that).

Acceptance: no flat view mode in code or flags; the game starts in b2 on desktop and web;
suite green; golden replays unchanged (the change is view-only).

## 0. How the view is chosen today

- `DebugArgs.parse` sets `view = default_view(is_web)`: `"b2"` on web, `"flat"` on desktop.
  A debug build may override it with `--view=b2|flat`; a release build ignores the flag.
- `Game._ready`: `if debug.view == VIEW_B2: _add_board_3d()`. That one call is the whole
  switch: it creates a `BoardProjection`, sets `board.view.proj`, fits the camera and adds
  `Board3D` (the SubViewport that takes over `board.ground_root`).
- Everywhere else "flat" is spelled `view.proj == null` (BoardView, BoardCamera, Board,
  EntityLayer, FxLayer) or `game.board_3d == null` (Game, Lighting). BoardCamera wraps it
  as `b2()`.
- Desktop tests run with no user args, so every game suite that does not pass
  `["--view=b2"]` runs flat today. Release desktop builds are flat today too.

**Probe (design slice, throwaway worktree, not committed):** `default_view` forced to b2,
all 53 game-building suites + `golden_trace_test` + `board_projection_test` run headless:
760 cases, 24 tests fail (listed in §3), no crash, `golden_trace_test` green. b2 runs fine
headless. Run: `real 484 s, user 350 s, sys 24 s` at load average ~29 (other worktrees busy),
so no timing conclusion from it.

## 1. Inventory

### 1.1 Real flat-view code

| Where | What |
|---|---|
| `io/debug_args.gd` 24-36, 44, 53, 60-62, 69-71 | `VIEW_ARG`, `VIEW_FLAT`, `VIEW_B2`, `var view`, `default_view()`, the `--view` parse, the doc block |
| `scenes/game.gd` 39, 103-104, 109, 182-198 | `board_3d` "null in the flat view", the `if debug.view == VIEW_B2` switch, `lighting.setup(self, board_3d.viewport if board_3d != null else self)` |
| `scenes/board/board_view.gd` | `var pan` (47), `world_rect_for` (61, tests only), `world_rect` flat branch (68-76), `origin()` + pan (80-84), `clamp_pan` (89-103), `set_pan` (106-110), null guards in `clamp_target` (115), `set_target` (123), `_raised` (185), identity branches of `project` (175-181), `unproject` (240-245), `depth` (251-255), `figure_scale` (260-266); "flat/identity" header and function comments (15-31, 45-50, 59, 134, 183-224, 231, 313) |
| `scenes/board/board_camera.gd` | flat halves of `set_visible_rect` (94-104), `pan_by` (115-116), `tick` (370-374 flat pan, 384-391 flat ease), `reveal` (422-436); `b2()` (120-121) and its 11 uses (guards in `fit` 128, `follow` 142, `zoom_by` 170; conditions at 83, 109, 273, 292, 324, 366, 375, 415); header comments 3-17 |
| `scenes/board.gd` | `sync_map` `and view.proj != null` (156), `fit_front`/`follow_front` null guards (170, 179), `_ready` `position = view.origin()` + `panned.connect(_on_panned)` (100-101) and `_on_panned` (185-186), `enemy_at_screen` `if view.proj != null` (246), MapLayer flat sea rect (482-487), `camera` comment "input -> view.pan" (95), header 34 |
| `scenes/board/entity_layer.gd` 116-117, 163, 218 | `_tint = view.proj != null and ...` and comments |
| `scenes/board/fx_layer.gd` 362-367, 415 | `draw_ground` warm-up only `if view.proj != null`; comments |
| `scenes/lighting.gd` 3-5, 73-89, 186 | `setup(world)` "the Game in flat", `if world != p_game` (FigureDarkness), `if game.board_3d != null` |
| `scenes/board/ground_layer.gd` 8-9, `scenes/board/board_3d.gd` 4-6 | comments only ("in the flat view GroundRoot sits under...", "exactly as in flat mode") |

### 1.2 Not flat-view code (leave alone)

- `StyleBoxFlat` (ui/*, rift_layer, tests), "flat-to-flat width" (hex_grid), "flattened" arrays
  (sim_enemy, gen_map, route_plan_v2_test, sim_* tests), `armor` "flat damage reduction",
  `tower_rules_test` `flat` local, `config_reject_test` "flat files", `sanity_feedback_test`
  "flat series", `side_panel_test` "flat box/button", `terrace_builder_test` /
  `board_3d_terrace_test` `SQ_FLAT`/`HEX_FLAT` (a map with no raised cell), lighting/light_look
  "near-flat core" of a texture, `terrace_builder` "flat plane's UV", `board_3d` SeaPlane
  "flat-colour".
- `board_projection.gd` 130 "as the flat clamp": a comment wording only; reword, no code.
- `Board3D` §7 scale policy "pixel parity with the flat board" (board_3d.gd 40-42) and the two
  tests `test_the_board_subviewport_never_shades_more_px_than_the_flat_board`
  (board_projection_test 303) / `test_the_live_board_subviewport_has_no_more_px_than_the_flat_board`
  (board_b2_game_test 98): "flat board" here is a size reference (map px at CELL per cell),
  a b2 rule. Keep the code and tests; reword "flat board" to "the CELL-scale board" in
  comments and test names.
- `BoardView.origin()` stays (b2 uses it: the upright canvas offset `ORIGIN`); it just loses
  the `+ pan`. `signal panned` stays (Board3D `_sync_camera` listens to it).
- `PAN_MARGIN` stays (b2 `clamp_target` uses it as cells of slack).

### 1.3 Flags, export, web, scripts, UI, docs

- `export_presets.cfg`, `project.godot`, `scripts/export-web.sh`, `scripts/serve-web.py`,
  `scripts/test.sh`: no `--view` and no flat reference (grep). Web already defaults to b2. No
  `web/` dir. Nothing to change.
- UI: no view toggle button or hotkey exists (grep `toggle_view`, `KEY_V`, view mode). The
  HUD front button (LT-194) is b2-only already.
- tools/ (bot, balance, golden, mapgen): no Game and no view use; golden runs are sim
  command logs. Nothing to change.
- Docs: `--view` / flat view appear only in historical design notes (LT-64, LT-128, LT-144,
  LT-164, LT-194). Leave them as history; this note supersedes their flat parts. README has
  no flag.

### 1.4 Tests that touch flat (see §3 for what happens to each)

Pinning flat by name: board_b2_game_test (3), board_projection_test (2 DebugArgs + 2 identity
parts), board_v2_route_game_test (1), board_v2_look_test (1 + `_flat` helper),
board_height_view_test (1), barricade_board_test (1).
Using the deleted API (`view.pan`, `set_pan`, `clamp_pan`, `world_rect_for`, `VIEW_*`,
`default_view`, `b2()`): board_camera_test (60 refs, the whole LT-66 pan suite),
board_view_test (9), overlay_panel_test (6), board_projection_test (8), sanity_fx_screen_test (2).
Silently flat by running a desktop game with no args (probe failures): board_view_test (6),
board_layers_test (1), map_layer_test (1), lighting_test (1), overlay_panel_test (5),
side_panel_test (4).
Using `BoardView.new()` as an identity view (§2.1 makes `proj` non-null): cell_pick_test,
ui_polish_test (`cell_centre` offsets), figure_order_test (identity order test),
board_view_test (identity / pan block, ~485-530).

## 2. Edit map

### 2.1 Decision: `BoardView.proj` becomes mandatory

`var proj := BoardProjection.new()` (never null). Every `proj == null` / `!= null` branch
collapses to its b2 side. `Game` configures the existing projection (tilt, fov,
viewport_size) instead of creating one.

- Benefit: no hidden identity mode left; no test can keep pinning a view the game never shows.
- Risk: unit tests that built a bare `BoardView.new()` and relied on identity numbers
  (`project(p) == p * 40`) must be rewritten (§3). Ground-role tests (cell_polygon, insets,
  outline quads, ring, ground_rect, cell_to_world, mesh) are proj-independent and stay.
- Rejected alternative: keep `proj == null` as a "test-only identity". Cheaper (only the flag,
  Game and camera change), but it keeps a flat code path in BoardView, BoardCamera and Board
  that the owner asked to cut, and keeps tests pinning it.

`BoardView.map` stays nullable (a view without its map has all heights 0): `_raised()`
becomes `map != null and map.grid == grid`.

### 2.2 Per file

**`io/debug_args.gd`** (read: whole file, 100 lines)
- Delete `VIEW_ARG`, `VIEW_FLAT`, `VIEW_B2`, `var view`, `default_view()`, the view lines of
  `parse` (53, 60-62). Keep `parse(args, debug_build, is_web)` signature? `is_web` becomes
  unused: drop the parameter (callers: `Game.setup` passes one arg; tests pass 2-3, see
  board_projection_test 379-395 which is deleted, and ui_event_refresh_test 346/371 which pass
  2). Rewrite the doc block (24-30): `--tilt`, `--fov`, `--board-scale` (debug only) set the
  b2 camera; no view flag. A stray `--view=...` is ignored like any unknown arg.

**`scenes/game.gd`** (read: `setup`, `_ready`, `_add_board_3d`)
- `_ready`: call `_add_board_3d()` unconditionally (103-104); `lighting.setup(self,
  board_3d.viewport)` (109).
- `_add_board_3d` (182-198): configure `board.view.proj` (already non-null) instead of
  `BoardProjection.new()`; rest unchanged. Comment on `board_3d` (39): "the ground in 3D".

**`scenes/board/board_view.gd`** (read: header 1-31, 42-130, 136-148, 175-266, 314-316)
- Delete `var pan` (47), `world_rect_for` (57-63), `clamp_pan` (86-103), `set_pan` (104-110).
- `var proj := BoardProjection.new()` (50); comment: the b2 camera; the pan lives in
  `proj.target`.
- `world_rect` (65-76): `var r := project_rect(grid.bounds()); r.position += ORIGIN; return r`.
- `origin()` (78-84): `return ORIGIN` (keep the function: 6 non-view callers + tests).
- `clamp_target` (115): guard `grid == null` only. `set_target` (124): drop `proj == null`.
- `project` (175-181), `unproject` (240-245), `depth` (251-255), `figure_scale` (260-266):
  keep only the proj line(s).
- `_raised` (185-186): `map != null and map.grid == grid`.
- Comments: header (15-31: "all at identity today", "the identity view looks straight down",
  "(a) fallback"), and every "flat mode"/"at identity" phrase at 45, 59, 134, 183-224, 231,
  313. `cell_at_screen` comment: "a view without its map: only the ground plane".
- `ground`/`ring`/`ground_rect`/`cell_polygon`/`cells_to_px`: unchanged (the b2 ground is
  drawn at CELL scale in the SubViewport).

**`scenes/board/board_camera.gd`** (read: header 1-24, `set_visible_rect`, `pan_by`, `b2`,
`fit`, `follow`, `zoom_by`, `input` 264-320, `key_input`, `tick`, `reveal`, `_reveal_delta`)
- Delete `b2()` (119-121). Remove the `if not b2(): return` guards in `fit` (128),
  `follow` (142), `zoom_by` (170); drop `b2() and` from the conditions at 273, 292, 324
  (zoom with Ctrl/Cmd+wheel, pinch, +/- now always on) and the `if b2():` wrappers at 83,
  109, 366, 375, 415 (keep the body).
- Delete the flat tails: `set_visible_rect` 94-104, `pan_by` 115-116, `tick` 370-374 (flat
  pan) and 384-391 (flat ease, `elif _easing:`), `reveal` 422-436 (keep `_reveal_delta`).
- Header 3-17: rewrite as "turns input into the b2 camera's target and distance"; drop "No
  zoom in flat mode", "Every pan goes through BoardView.clamp_pan", "Flat mode never zooms".
- `EASE_SECONDS` stays (b2 V-change ease).

**`scenes/board.gd`** (read: header 28-45, `_ready`, `sync_map`, `fit_front`, `follow_front`,
`_on_panned`, `enemy_at_screen`, MapLayer `_draw` 476-490)
- `_ready` 100-101: `position = BoardView.ORIGIN`; drop `view.panned.connect(_on_panned)`;
  delete `_on_panned` (184-186). (Board3D keeps its own `panned` connection.)
- `sync_map` 156: `if changed:`. `fit_front` 170-171 / `follow_front` 179-180: drop the guards.
- `enemy_at_screen` 246-247: always `reach = maxf(base_reach * view.figure_scale(...),
  PICK_FLOOR_PX)`.
- MapLayer `_draw` 482-487: `var sea := view.ground_rect(bounds).grow(view.cells_to_px(
  Board3D.SUB_MARGIN) + 1.0)`; delete `play` and the `grow_individual` rect. Comment: b2
  draws only Board3D's margin; SeaPlane covers the rest.
- Comments 34 ("b2 split, flat view"), 95 ("input -> view.pan"), 230 ("At the identity view").

**`scenes/board/entity_layer.gd`** 218: `_tint = game.lighting != null and
figure_light.prepare(game.lighting)`; comments 116-117, 163.
Note: a Board built in a test without a Game Lighting keeps `_tint` false (unchanged).

**`scenes/board/fx_layer.gd`** 367: `if not (_line_drawn and _polyline_drawn and _polygon_drawn):`;
comments 362-363, 415.

**`scenes/lighting.gd`** (read: `setup`, `_apply_night`)
- `setup(p_game, world)`: `world` is always the BoardViewport now; keep the parameter (tests
  and Game pass it) but create FigureDarkness unconditionally (drop `if world != p_game`).
  `figure_darkness` comment "b2 only, else null" -> always set.
- `_apply_night` 186: drop `if game.board_3d != null` only if every Lighting is set up by a
  Game with Board3D (true after this task: Lighting is only built in `Game._ready`). Keep the
  guard if the code agent finds another builder; it costs nothing.
- Comment 3-5.

**Comment-only:** `scenes/board/ground_layer.gd` 8-9, `scenes/board/board_3d.gd` 4-6 and 40-42
("the CELL-scale board"), `scenes/board/board_projection.gd` 130.

Size: 10 production files, about -150 / +25 lines (most of it BoardCamera and BoardView).

## 3. Test plan

### 3.1 Delete (flat-only)
- board_b2_game_test: `test_a_desktop_game_without_a_view_flag_is_flat`,
  `test_in_the_flat_view_only_the_upright_pass_warms_up`, `test_flat_cell_to_screen_is_origin_plus_project`.
- board_projection_test: `test_without_a_view_flag_the_web_runs_b2_and_the_desktop_runs_flat`,
  `test_a_debug_view_flag_overrides_the_default_and_a_release_build_ignores_it`,
  `test_at_identity_the_arc_is_a_pure_screen_up_bulge_of_its_height`; the "one when flat" half
  of `test_figure_scale_is_the_camera_length_of_one_cell_across_and_one_when_flat` (rename).
- board_v2_route_game_test `test_flat_v2_game_keeps_rock_on_the_ground`;
  board_v2_look_test `test_flat_view_keeps_rock_at_zero` and `_flat()`;
  board_height_view_test `test_without_a_projection_every_height_is_zero_and_picking_is_flat`
  (keep its "no map -> heights 0" half as a new small test: a view with proj and no map);
  barricade_board_test `test_in_the_flat_view_the_pick_box_is_inside_its_own_tile`.
- board_view_test identity/pan block: `test_project_and_ground_are_the_cell_scale_at_identity...`,
  `test_unproject_inverts_cell_to_screen_with_the_pan_added_once`,
  `test_cell_picking_under_a_pan_follows_the_moved_board`,
  `test_a_non_identity_project_reaches_the_screen_through_one_origin_and_one_pan`, the
  hand-computed edge-pick tests (69-101, spec numbers "40 per cell, origin (0, 48)") and
  `world_rect_for` asserts (142-153). The inverse tests (120-140) stay, via `cell_to_screen`.
- sanity_fx_screen_test `test_copy_rect_equals_the_play_rect_at_a_non_zero_pan`: rewrite with
  `view.set_target` (a moved camera), not delete; the rule (copy rect = play rect) holds in b2.

### 3.2 Rewrite to b2
- **board_camera_test (the big one).** The LT-66 input suite is the only coverage of keys,
  drag, wheel, gesture, modifiers, edge dwell, V-change ease, reveal and the Board input
  filter; no b2 suite covers them (b2 suites cover fit/zoom/follow only). Rewrite, do not
  delete. `_cam()` builds a fitted b2 camera and zooms in (e.g. `zoom_by(2.0, centre, false)`)
  so there is travel; assert on `proj.target` and on the screen motion of a ground point
  (`cell_to_screen`) instead of `view.pan`. Pan-clamp tests (94-128, 260) are covered by
  board_projection_test `clamp_target` tests: delete those, keep one "every pan is clamped"
  through the camera. Move board_projection_test `_b2_view` into `tests/support/` as a shared
  fitted-view helper if two suites need it.
- **DebugArgs:** new test (ui_event_refresh_test B7 or board_projection_test): `parse` has no
  `view`; a debug and a release build with `["--view=flat"]` still produce a b2 game
  (`board.view.proj != null`, `board_3d != null`) — one game test, desktop, no args and with
  `--view=flat`.
- **board_view_test** game tests (world_rect 155, relic tokens 355, clicks 381/393, signals
  407, enemy body 598): compute screen points through `view.cell_to_screen` /
  `entity_layer.figure_anchor`, not hand-computed 40-px numbers; `world_rect` test asserts
  the projected bbox is the same at 1200x675 and 1920x1080 (base units), not the flat rect.
- **board_layers_test** `test_board_creates_the_five_layers_in_draw_order`: GroundRoot is in
  Board3D's SubViewport under b2; expected children are the four upright layers, plus one
  assert that `ground_root.get_parent()` is the SubViewport.
- **map_layer_test** `test_map_layer_is_the_boards_first_child...`: same move (GroundRoot's
  first child is MapLayer; GroundRoot lives in Board3D).
- **lighting_test** `test_darkness_dims_world_canvas_but_not_the_ui_layer`: Darkness's parent
  is `board_3d.viewport`; FigureDarkness is a child of the Game with the same colour.
- **overlay_panel_test** (5 + relic-token 493): pan assertions on `view.pan.x` become
  `proj.target.x`; "a cell under the overlay" needs a zoomed/panned camera first (b2 fits the
  map left of the panel, so at zoom 1 nothing lies under it — the probe's "no buildable cell
  under the overlay's margin strip"); the pick-radius test aims through `figure_anchor`.
- **side_panel_test** (4): `world_rect().position.y` is no longer the HUD bottom under b2
  (the fitted map starts lower); assert against `BoardView.play_rect()` / `ScreenFrame`
  (the panel, HUD and footer frame) instead of the map rect; the range-ring test opens the
  tower through `cell_to_screen`.
- **cell_pick_test:** call `cell_at_ground(ground_px / CELL)` (what it really tests: hex
  polygon ownership) instead of `cell_at_screen(origin() + px)`.
- **ui_polish_test** 230: anchor offsets from `view.cell_centre(c)` vs the tile rect assume
  identity; compare `tower_anchors(a)` to `a + offsets` for an arbitrary anchor `a`.
- **figure_order_test** `test_at_identity_the_figures_are_drawn_by_kind_then_snapshot_order`:
  use a constant-depth spy view (like its `DepthByX`, returning 0) to keep the tie-order pin.
- **board_b2_game_test / board_two_front_test / barricade_board_test / board_v2_route_game_test
  / board_height_game_test:** drop the now pointless `["--view=b2"]` (`B2` consts) args;
  optional, harmless if left (ignored arg). Prefer dropping so no test mentions the flag.

Guard suites to run in the tests slice: every suite above, plus golden_trace_test,
board_projection_test, board_two_front_test, board_b2_game_test, ui_event_refresh_test,
architecture_guard_test. Golden digests must not be regenerated (`scripts/golden-regen.sh`
must not run); `golden_trace_test` green is the "replays unchanged" check.

### 3.3 Controls (6; each a production revert in a throwaway worktree, test must fail)
1. `Game._ready`: `if not OS.get_cmdline_user_args().has("--view=flat"): _add_board_3d()` (and
   guard the lighting call) -> the new "desktop game with/without `--view=flat` is b2" test fails.
2. `BoardCamera.tick`: drop the `- edge_dwell` (use `_edge_t` in place of `moving`) -> the
   rewritten edge-dwell test fails.
3. `BoardCamera.key_input`/`tick`: `d = look * KEY_SPEED * delta` (sign flip) -> the rewritten
   held-key test fails.
4. `BoardCamera.set_visible_rect`: `view.set_target(...)` at once instead of `_ease_b2` -> the
   rewritten V-change ease test fails (and overlay_panel dusk ease).
5. `Game._ready`: `lighting.setup(self, self)` -> the rewritten lighting_test fails.
6. `Board._unhandled_input`: forward key events to the camera too -> the rewritten
   input-filter test fails.
2, 3, 4 and 6 are in board_camera_test (one build group); 1 and 5 are separate suites.

## 4. Risks

- **Game logic / golden replays:** none expected. The sim never reads the view; golden runs
  are command logs. Probe: `golden_trace_test` green with b2 default. Do not regenerate goldens.
- **Headless tests:** b2 (SubViewport + Camera3D) works headless (the probe ran 760 cases, no
  crash). Test time may grow because every game suite now builds Board3D; the verify slice
  records the game suites' `real`/`user` against the last release run (machine load with it).
- **Tests building a Board without a Game** (figure_order SpyBoard, barricade SpyBoard,
  standalone MapLayer): they get a default camera (target 0, distance 20) and no Board3D, so
  ground layers draw on the main canvas. Drawing order/spies still work; only asserts that
  assumed identity screen numbers change (listed in §3.2).
- **Desktop players:** desktop debug and release builds switch from flat to b2 (intended).
  Desktop now pays the SubViewport cost; LT-128 §7 keeps it at pixel parity, and lt62_fps_test
  passed in the probe. Angles/FOV tuning is later work.
- **Web export:** unchanged (already b2; no flag in presets or scripts).
- **Muted windows:** any agent that opens a game window for a check launches it with
  `-- --mute`.

No owner question: the owner already decided to remove flat completely; the keep-or-cut of
the test-only identity path (§2.1) is a code decision, and the cut follows the owner's
"убираем плоский вид совсем".
