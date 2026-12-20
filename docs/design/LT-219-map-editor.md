# LT-219: Map editor (click-to-paint) for saved maps

Status: design (LT-219/S1), revised for the owner's answers (§9). Base: release-0.35.0 (ffe3d14).

**Goal.** The owner opens a saved map (`maps/<name>/`), repaints cells and heights with the
mouse **on the game's 3D board**, sees the `check_map` verdict and failing cells as soon as a
stroke ends, and saves a `map.json` that `check_map` accepts; a failing map is never saved.
Today saved maps are tuned as text (LT-210 §2.1 step 3, §2.5); the editor replaces the text
edit, not the check: it runs the same `MapCheck` code.

**Shape in one line.** A dev-only scene in a new folder `tools/editor/` (its own architecture
block, excluded from the export) that composes the board's own pieces without a `Game`:
`BoardView` + `BoardCamera` + the board's `MapLayer` + `Board3D` (terraces, lighthouse, town),
plus an edit-marks layer on the ground and a rule panel. A headless model (`map_edit.gd`) holds
the map.json object, paint, undo and save; after every stroke the editor re-runs
`MapCheck.analyse` on the in-memory map and rebuilds the board from a freshly parsed `MapDef`.

## 1. What exists (read before changing anything)

| Piece | Where | What the editor takes from it |
|---|---|---|
| The check | `tools/mapgen/map_check.gd` `analyse` 45-60, `_check` 73-135 | Verdict, per-check status, failing cells (`checks[i].cells`), report lines. Reads `map.json` from disk at line 75: needs an in-memory entry (§4.1). |
| Check data for display | `tools/proto/map_sheet.gd` `load_dir` 80-103, `_load_fails` 106-116 (`bad`, `fails`), `_draw_report` 393-444, `FAIL_COLOURS` 34 | Failing cells -> check index, routes, the report column text. Only the headless part and the report drawing are reused (no flat panels). |
| Board composition in the game | `scenes/game.gd` `_add_board_3d` 196-213; `scenes/board.gd` `_ready` 106-141, `sync_map` 160-168, `_unhandled_input` 190-229 | How view, camera, ground root, MapLayer and Board3D are wired; camera input on right/middle drag, wheel, keys; left button free for painting. |
| The ground map | `scenes/board.gd` inner `MapLayer` 417-564: `set_map` 428-441, `build_tris` 460-482, `fill_color` 497, `_draw` 552-564 | Board-texture tiles, entries, lighthouse cells, town, painted island tops (`art_dir`). Rebuilds when handed a different `MapDef` instance. |
| The 3D ground | `scenes/board/board_3d.gd` `_init` 78-81, `_ready` 84-153, `_process` 156-162, `_sync_terrace` 166-175, `_build_terrace` 184-200, `_build_lighthouse` 203-207, `_resize` 231-252 | Terraces, lighthouse, town houses, sea, Camera3D. Needs only `view`, `ground_root`, `map_source` (and optional `rooms_source`): no Game. |
| Picking | `scenes/board/board_view.gd` `cell_at_screen` 146-161, `cell_at_ground` 163-185, `project` 187, `cell_h` 199, `levels` 207, `unproject` 261, `fill_cell` 378, `outline_cell` 383 | The game's pick: level planes from the top down, the first plane whose hit cell is at least that high (the visible top). |
| Camera | `scenes/board/board_camera.gd` `visible_rect` 47, `fit_rect` 61, `_init` 67, `fit` 109, `input` 254-288, `key_input` 312, `tick` 340, `reveal` 392; `scenes/board/board_projection.gd` `DEFAULT_TILT` 12 (35 deg from vertical), `tilt_deg` 19, `plane_hit` 77 | Pan, zoom, WASD, edge pan, reveal; the tilt for the steep-view toggle. |
| Map parse | `sim/defs/map_def.gd` `parse_root` 85-89, `parse` 92-124 | `parse` always returns the partly read def; `parse_root` returns null on any error. |
| JSON writer | `tools/mapgen/export_map.gd` `_ints` 338-347, `_write_json` 356-363 | `JSON.stringify(_ints(root), " ", false) + "\n"`, the writer of every library map. |
| Map text | `sim/mapgen/gen_map.gd` `Terrain` 9, `LEGEND` 11 | Terrain characters `~#.^SL`. |
| Topology | `sim/grid/grid_topology.gd` `neighbours` 22, `cells` 67, `index` 71, `cell_of_text` 83, `text_of` 88 | Cell <-> text coordinates, the 7-cell brush. |
| Island outlines | `scenes/board/island_art.gd` `write_svg` 186 | Rewritten on save, as `check_map.gd` does. |
| Mute | `io/debug_args.gd` `apply_mute` 59 | `-- --mute` for agent-opened windows. |
| Block rules | `tests/architecture_guard_test.gd` G17 tables 533-583 (`tools` row 576) | Why the editor gets its own block (§2.6). |
| Export filter | `export_presets.cfg:11` `exclude_filter` | Add `tools/editor/*`. |
| Library pins | `tests/map_v3_test.gd:511` (every `maps/*` passes), `tests/config_valid_test.gd:374` (`data/map.json` == `maps/<current.txt>/map.json`) | What a saved edit must keep green. |

### 1.1 Measured on this branch (headless, macOS, load 3.0-3.4)

| Step on `spit_01` (57 x 18 hex, v3) | ms |
|---|---|
| `MapCheck.analyse` (small_s1 / two_front_s1 / spit_01) | 15 / 50 / 91 |
| `MapDef.parse_root` | 12.5-13.7 |
| `MapLayer.set_map` (tiles, seams, town, paintings) | 88-97 |
| `Board3D` rebuild (`_process` after a map change: terrace 15.1k tris, lighthouse, town houses) | 71-95 |

Full stroke-end refresh, CPU side: ~13 + ~92 + ~76 + ~91 (check) + the sheet's routes/flood
≈ **0.3 s** (probe: 6 rebuilds, `real 3.21 s`, `user 2.66 s`: CPU-bound, not waiting). The GPU
mesh upload is not in this number (dummy renderer). Round trip: parse -> `_ints` -> the writer
gives byte-identical files for all three library maps.

Consequence: rebuild **once per stroke** (mouse release), never per painted cell (a 7-cell
drag over 20 cells would cost seconds). During a drag, paint shows as a flat preview on the
ground (§2.3); incremental rebuild (patch only the changed cells' tiles and terrace walls) is
out of v1: both builders produce one mesh for the whole map.

## 2. Decisions

### 2.1 Entry point (owner Q3: "Скрипт (Recommended)")

- `scripts/map-editor.sh <name-or-folder>`: a bare name means `maps/<name>`; runs
  `godot --path <repo> res://tools/editor/map_editor.tscn -- --map <dir> [extra args]`.
  No argument: usage line, exit 2 (no picker in v1). Agents add `--mute`.
- Not in the game, no debug key; `tools/editor/*` is excluded from the export.

### 2.2 The board (owner Q1: "3D-доска игры")

The editor shows the game's board as the game draws it: board-texture tiles (MapLayer), the
terraces and walls, the lighthouse, Innsmouth's houses, the painted island tops from
`<dir>/map_art/`, the sea plane, at the play tilt (35 deg) and field of view. Not shown: the
`Lighting` node (lamp light, fog, night shading), entities, the next wave's routes, flood
water: the editor has no sim and no waves. The day look is the edit look.

Composition (`map_editor.gd`, mirrors `Game._add_board_3d` 196-213 and `Board._ready` 106-118):

1. `view := BoardView.new()`; `proj.viewport_size = BoardProjection.base_size()`.
2. `ground_root := Node2D` with `map_layer := Board.MapLayer.new()` (`view`, `art_dir =
   <dir>/map_art`) and `marks := EditMarks.new()` (§2.4) above it.
3. `camera := BoardCamera.new(view)`; `camera.visible_rect` = `BoardView.play_rect()` with
   `end.x` cut at the rule panel's left edge; `fit_rect` empty, so zoom 1 fits the whole map
   (both fronts at once).
4. `board_3d := Board3D.new(view, ground_root)`; `map_source = func(): return _shown_def`.
5. An upright `Node2D` over the 3D view for the hovered cell's label (`view.project`).
6. A `CanvasLayer` with the rule panel (§2.4).

Showing a map: `_shown_def` = the parsed def; `view.grid/map = def`; `map_layer.set_map(def)`;
Board3D picks the new instance up in its `_process`. A map that fails `parse_root` (for
example a cut route, a broken band) must still draw: new `MapDef.parse_for_view(root)` (§4.2)
returns the partly read def whenever the rows read, so the board shows the map being edited.

### 2.3 Tools and picking

| Tool | Input | Rule |
|---|---|---|
| Terrain paint | `1` island `.`, `2` channel `#`, `3` rock `^`, `4` sea `~`, `5` entry `S`; left drag | **Lighthouse locked** (owner Q4): never paints `L`, never paints an `L` cell. Painting `~` on a v3 map also sets the height to `0` in the same undo step (MapDef requires `~` at 0). |
| Height paint | `H` toggles terrain/height; `0`-`9` pick the level; left drag | v3 only ("no heights (version 2 map)" otherwise). Skips `~` and `L` cells. Absolute level. |
| Eyedropper | `Alt` + left click | Picks the cell's terrain or level (the right button stays the camera's drag, as in the game). |
| Brush | `B` | 1 cell or 7 cells (cell + `grid.neighbours`, off-grid dropped). |
| Undo / redo | Cmd/Ctrl+Z, Cmd/Ctrl+Shift+Z | One step per stroke (press to release). |
| Steep view | `T` | Tilt 35 deg <-> 10 deg (`proj.tilt_deg`, then `view.set_target` to re-sync); see picking. |
| Next failure | `F` | `camera.reveal` the next failing cell (cycles through `MapSheet.bad`). |
| Save | Cmd/Ctrl+S | §2.5. |
| Camera | right/middle drag, wheel, WASD, edge pan | `BoardCamera.input` / `key_input` / `tick`, as on the game board. |
| Quit | window close / Esc | Unsaved changes: the first close is refused ("unsaved: close again to discard"). |

**Picking** (the hard part on a terraced map):

- The paint target is `view.cell_at_screen(mouse)`: the game's own pick, the **visible top**
  under the cursor. What is highlighted is what gets painted.
- **Hover highlight**: the target cell is outlined white on its own top (drawn by `EditMarks`
  into the ground texture, which the terrace top samples) and the panel shows
  `(x,y) kind level`. Before any click the owner sees which cell a stroke starts on.
- **Hidden low cells**: a low cell behind a high island cannot be the visible top at 35 deg.
  `T` switches to a steep 10 deg view where walls hide almost nothing (same pick function);
  `T` again returns to the play view. No x-ray or ground-plane pick in v1: it would paint a
  cell other than the one the cursor appears to be on.
- **Stable during a stroke**: the board is not rebuilt until release, so a height stroke does
  not move the pick under the cursor mid-drag.
- **During a stroke** each accepted cell is drawn by `EditMarks` as a flat preview: the new
  terrain's board colour (`Board.MapLayer.fill_color`) or the new level digit, on the cell's
  current top. On release: rebuild (§1.1), check, marks refresh.

### 2.4 Violations: on the board and in a list

- **On the board** (`EditMarks`, a Node2D in `ground_root` above MapLayer, so it lies on the
  tiles and the terrace tops): every failing cell filled with its check's colour
  (`MapSheet.FAIL_COLOURS[bad[c] % 4]`) at 45 % alpha plus a 2 px outline
  (`view.fill_cell` / `view.outline_cell`); cells of a check that is **new** since load
  (passed at load, fails now) get a 4 px outline. Hover outline and stroke preview as §2.3.
- **List**: a right-hand rule panel (`RulePanel`, a Control on a CanvasLayer, ~300 base px):
  draws `MapSheet._draw_report` through a public `draw_report(ci, at, new_fails)`: PASS/FAIL,
  each check with status, findings and a `NEW` tag, `routes changed` / `flood changed` against
  `report.txt` (LT-210 §2.5: the lab-run signal), provenance; under it the tool line (tool,
  kind/level, brush, tilt) and messages (save refused, unsaved, played map).
- Window title: `<name> PASS|FAIL [*]`.

### 2.5 File format, round trip, save (owner Q2: "Не сохранять")

- No format change (map.json v2/v3, LT-210 §2.3). The model keeps the parsed root (through
  `_ints`) and changes only characters of `rows[y]` / `heights[y]`; `footprint`, `two_front`,
  `rift_cells` and unknown keys are written back as read. The lighthouse is locked, so
  `footprint` never needs a rewrite (band/path cells may be repainted; MapDef reports that as
  a failure, shown live).
- Text out = `ExportMap.json_text(root)` (= the export writer). Measured: no edit -> byte
  identical for every library map; an edit changes only the edited row lines.
- **Save while the check fails is refused**: Cmd+S runs `MapCheck.analyse(dir, root)`; on FAIL
  nothing is written, the panel shows `NOT SAVED: fails C3, C11 (see list)` in red until the
  next stroke, the map stays dirty. On PASS: write `<dir>/map.json` (only when the text
  differs from the file), rewrite `<dir>/map_art/islands.svg` (`IslandArt.write_svg`), clear
  dirty. No draft folder.
- The editor never writes `meta.json`, `report.txt` or `data/`. Saving the played map
  (`maps/current.txt`) adds the panel line "played map changed: run promote_map"
  (`config_valid_test` pins `data/map.json` to it until then).
- Quit guard on unsaved changes (§2.3). Since a failing map cannot be saved, closing in the
  middle of a broken edit loses it (accepted with Q2).

### 2.6 Architecture: a new block `tools/editor`

The editor must name `BoardView`, `BoardCamera`, `Board3D`, `Board` (for `Board.MapLayer`),
`BoardProjection`, `IslandArt`: classes of blocks `scenes/board` and `scenes`. The `tools`
block may not (G17, `tests/architecture_guard_test.gd:576`; owner LT-132: tools reach the
runtime only through view/api). Choice: **a new leaf block for one folder**, not a wider
`tools` row and not a class exception (G17_ALLOW_CLASS is per block, so an exception would
open the board to every tool).

Guard edits (`tests/architecture_guard_test.gd`):

- `G17_BLOCK_OF_DIR` 533-547: add `"res://tools/editor": "tools/editor",` (comment: LT-219,
  the map editor composes the board without a Game).
- `G17_ALLOW` 549-577: add
  `"tools/editor": ["io", "screen", "sim", "sim/defs", "sim/grid", "sim/mapgen", "sim/view",
  "scenes", "scenes/board", "tools"],`. Not `sim/core`, `sim/rules`, `sim/api`, `ui`: the
  editor runs no sim.
- The `tools` row 576 is **unchanged**: every other tool stays off the board.

Why it stays safe:

- Nothing can depend on the editor: its scripts declare no `class_name` (pinned, B18), so no
  block can name them, and no allow list contains `tools/editor`.
- It ships nowhere: `export_presets.cfg:11` `exclude_filter` gains `tools/editor/*` (pinned).
- It reads the board, never the sim: G16 (`.state`, live entities), G7 (selection writes), G1,
  G2 (`CELL`/`ORIGIN`: pixels only via the view's methods), G3, G10, G15 scan `res://tools`
  recursively, so they cover `tools/editor` with no change.
- It adds no branch to the board code the game runs (Board, MapLayer, Board3D unchanged);
  `MapDef.parse_for_view` is a new function, the game keeps `parse` / `parse_root`.

## 3. Data flow

```mermaid
sequenceDiagram
  participant U as Owner
  participant W as map_editor.gd
  participant E as map_edit.gd
  participant K as EditMarks
  participant B as MapLayer + Board3D
  participant C as MapCheck / MapSheet
  U->>W: hover
  W->>K: hover = view.cell_at_screen(mouse)
  U->>W: left press + drag
  W->>E: paint_kind / paint_level (brush cells)
  W->>K: preview cells
  U->>W: release
  W->>E: end_stroke()
  W->>B: def = MapDef.parse_for_view(root); map_layer.set_map(def); Board3D rebuilds (~0.17 s)
  W->>C: sheet.load_root(dir, root) (~0.1 s)
  W->>K: failing cells, NEW checks
  U->>W: Cmd+S
  W->>E: save() -> written, or refused with the failing checks
```

## 4. Edit map

Line numbers are on release-0.35.0 (ffe3d14).

### 4.1 `tools/mapgen/map_check.gd` (change)

- `analyse` 45-60: optional `map_root: Variant = null`, passed to `_check`. Doc: "with
  `map_root` (a map.json object) the check runs on it instead of `<dir>/map.json`; meta.json,
  report.txt and map_art/ still come from `dir`".
- `_check` 73-135: when `map_root is Dictionary`, skip the read + parse of lines 75-84 and use
  it as `root`; the rest unchanged. `check` 24-26, `library` 63-70 unchanged.

### 4.2 `sim/defs/map_def.gd` (change)

- New after `parse_root` 85-89: `static func parse_for_view(root: Dictionary) -> MapDef`:
  `var r := ConfigReader.new("map.json"); var def := parse(r, root); return def if
  def._rows_ok else null`. Doc: for a view of a map being edited; the def may hold errors (no
  routes when a route is cut); the game never calls it. Read `_read_rows` 130-175 and
  `_read_v3` 336-342 to confirm what a def holds when entries/connectivity fail (`entries`,
  `lighthouse`, `_lights`, `_heights` set; `route_ids` may be empty).
- If MapLayer, Board3D, `TownPlan.of` or `Lighthouse3D` break on such a def, do not add a
  branch to them: `parse_for_view` then returns null for that case and the editor keeps the
  last drawable def, with the panel line "board shows the last drawable state". B15 decides.

### 4.3 `tools/proto/map_sheet.gd` (change)

- `load_dir` 80-103 -> `load_root(p_dir: String, root: Variant)` holds the body with
  `a = MapCheck.analyse(p_dir, root)`; `load_dir(p_dir)` calls `load_root(p_dir, null)`.
  A sheet is single-use (fields append): a new one per check.
- `_draw_report` 393-444 gains `new_fails: Array = []` (a check line whose code is in it gets
  ` NEW`); public `draw_report(ci, at, new_fails)` wraps it; `draw` 161-175 passes `[]`
  (viewer unchanged).

### 4.4 `tools/mapgen/export_map.gd` (change)

- `static func json_text(data: Variant) -> String` = `JSON.stringify(_ints(data), " ", false) +
  "\n"` next to `_ints` 338; `_write_json` 356-363 stores `json_text(data)`.

### 4.5 `tools/editor/map_edit.gd` (new, RefCounted, preload, no class_name)

Headless model; everything tests pin lives here or in `EditMarks.marks`.

- Fields: `dir`, `root: Dictionary`, `grid: GridTopology`, `dirty`, `undo_stack`,
  `redo_stack`, `_stroke` (records `[tx, ty, old_row_ch, old_h_ch, new_row_ch, new_h_ch]`),
  `error`, `_quit_armed`.
- `static func open(p_dir) -> instance or null` (error set): read, `ExportMap._ints(JSON...)`,
  refuse non-object / ragged rows / heights of another size; `grid = GridFactory.make(...)`.
- `has_heights()`, `kind_char(cell)`, `level(cell)` via `grid.text_of`.
- `begin_stroke()`, `paint_kind(cell, ch) -> bool`, `paint_level(cell, d) -> bool`,
  `end_stroke() -> bool`; rules of §2.3 (L locked both ways, `~` zeroes height, heights only
  on v3 and not on `~`/`L`, a no-op paint records nothing).
- `brush_cells(cell, size) -> Array[Vector2i]`; `undo()`, `redo()`.
- `text()` = `ExportMap.json_text(root)`.
- `save() -> Dictionary` `{"ok", "written": bool, "fails": PackedStringArray, "lines"}`:
  `MapCheck.analyse(dir, root)`; FAIL -> `ok=false`, `fails` = failing check codes, nothing
  written; PASS -> write map.json when `text()` differs from the file, `IslandArt.write_svg`,
  `dirty = false`.
- `request_quit() -> bool`: true when clean; dirty: false the first time (arms), true the
  second; any paint disarms.
- `is_played_map() -> bool` (`dir` == `res://maps/<current.txt>`).

### 4.6 `tools/editor/edit_marks.gd` (new, Node2D, preload, no class_name)

- `var view: BoardView`, `hover := BoardView.OFF_BOARD`, `bad := {}` (cell -> check index),
  `new_codes: Array`, `fails: Array` (MapSheet.fails), `preview := {}` (cell -> Color or digit).
- `static func marks(bad, fails, new_codes, hover, preview) -> Array` of
  `[cell, fill: Color, outline_px: float]` (pure; the list the tests pin).
- `_draw()`: `view.fill_cell` / `view.outline_cell` per mark; preview digits at
  `view.cell_centre`.

### 4.7 `tools/editor/rule_panel.gd` (new, Control, preload, no class_name)

- Right-hand panel; `_draw()` calls `sheet.draw_report(self, ..., new_fails)` scaled to its
  width, then the tool line and `message` (save refusal in red, played-map reminder).
- `mouse_filter = STOP`: clicks on it never paint.

### 4.8 `tools/editor/map_editor.gd` + `map_editor.tscn` (new, Node2D root)

- `_ready`: `DebugArgs.apply_mute`; `--map` (required; else usage, quit 2); window like the
  game (base size, canvas_items stretch from project.godot); `get_tree().auto_accept_quit =
  false`; build §2.2 steps 1-6; `_load(dir)`.
- `_load(dir)`: `MapEdit.open`; `_refresh()`; keep load-time statuses for NEW; `camera.fit()`.
- `_refresh()`: `def := MapDef.parse_for_view(edit.root)` (null -> keep the last);
  `view.grid/map = def`, `map_layer.set_map(def)`; `sheet = MapSheet.new();
  sheet.load_root(edit.dir, edit.root)`; marks `bad/fails/new_codes`; panel; title.
- `_unhandled_input`: right/middle/wheel/gestures to `camera.input` (events in base units, as
  `Game.make_input_local` does: read it in `scenes/game.gd`); motion -> hover
  (`view.cell_at_screen`), paint while left held; left press (Alt: eyedropper) ->
  `begin_stroke` + paint; release -> `end_stroke` + `_refresh`.
- `_unhandled_key_input`: §2.3 keys; WASD to `camera.key_input`.
- `_process(delta)`: `camera.tick(delta, mouse, edge_ok)` (no edge pan while a button is held
  or the cursor is over the panel).
- `_notification(NOTIFICATION_WM_CLOSE_REQUEST)` and Esc: `if edit.request_quit(): quit`.
- `T`: `view.proj.tilt_deg = 10.0` or `BoardProjection.DEFAULT_TILT`, then
  `view.set_target(view.proj.target, view.proj.distance)` (emits `panned`, Board3D follows).

### 4.9 `scripts/map-editor.sh` (new)

Godot binary like `scripts/test.sh` (`GODOT`, default `/Applications/Godot.app/...`); import
first when `.godot/global_script_class_cache.cfg` is missing or stale (same check as test.sh
~22-25, 81); bare name -> `maps/<name>`; missing folder -> exit 2.

### 4.10 Guards, export, docs

- `tests/architecture_guard_test.gd` 533-577: §2.6 rows, plus a test (B18): only
  `tools/editor` among the `tools*` blocks allows `scenes/board`; no `class_name` under
  `res://tools/editor`; `export_presets.cfg` excludes `tools/editor/*`.
- `export_presets.cfg:11`: `exclude_filter="addons/gdUnit4/*, tests/*, tools/proto/*,
  tools/editor/*"`.
- `docs/design/LT-210-spit-map.md` §2.1 step 3: the backlog sentence points here and at
  `scripts/map-editor.sh`.

### 4.11 Tests

New `tests/map_edit_test.gd` (model, save, quit, parse_for_view, picking, marks), additions
to `tests/map_sheet_test.gd` (analyse with a root, NEW tag) and to
`tests/architecture_guard_test.gd` (B18). Fixtures: copy the three library folders into
`TestUserDir.path("map_edit_<name>")` (pattern `map_sheet_test._write` 41); never write under
`res://maps`. Picking and marks are tested on the math (BoardView with grid/map/look and
`proj.viewport_size = BoardProjection.base_size()`), not pixels.

## 5. Slices and estimate

1. Check and data hooks: `analyse(dir, root)`, `MapSheet.load_root` / `draw_report(new_fails)`,
   `export_map.json_text`, `MapDef.parse_for_view` + tests B1-B4, B14, B15.
2. Model: `map_edit.gd` + tests B5-B13, B19.
3. Board composition: `tools/editor/` block + guard rows + export filter, `map_editor.gd/.tscn`
   showing a map on the 3D board with camera, hover, steep toggle, picking (B16, B18).
4. Editing loop: strokes, preview, rebuild + recheck on release, `EditMarks` (B17), rule
   panel, save refusal, quit guard, `scripts/map-editor.sh`, docs; one windowed probe with
   `-- --mute` (screenshots: a failing stroke marked, the refusal line, steep view).
5. Verify.

Estimate: the flat version was 3 implement slices; the 3D version is 4 (about 1.5-2x the
code: board composition, picking on terraces, the marks layer, the guard/export change) plus a
windowed probe in slices 3 and 4 that the flat version did not need.

## 6. v1 scope cut

In: open a saved/candidate folder by script, the game's 3D board look (no lighting/fog),
terrain paint (`. # ^ ~ S`), height paint (v3), 1/7-cell brush, eyedropper, undo/redo, the
game camera, hover highlight, steep-view toggle, next-failure jump, live check on stroke end
(board marks + list + NEW), byte-stable save, save refused while failing, islands.svg
refresh, quit guard.

Out: moving the lighthouse (owner Q4), a map picker, live 3D rebuild during the drag,
incremental (per-cell) rebuild, lighting/fog/night, an x-ray or ground pick for hidden cells,
resizing / new blank map, toggling `two_front`, adding heights to a v2 map, editing
`rift_cells` or `meta.json`, draft saves, clickable palette buttons, clicking a rule to fly
to it (`F` covers it), auto-promote to `data/`, playing the map from the editor (use the
game's `--map` preview).

## 7. Behaviours tests must pin

Controls: the tests slice picks 6-8 of those listed (one per behaviour group).

| # | Behaviour | Suite | Control (revert the code -> fails) |
|---|---|---|---|
| B1 | `analyse(dir, root)` on the parsed file equals `analyse(dir)` (ok, lines, statuses, cells), three maps | map_sheet_test | `_check` ignores `map_root` |
| B2 | `analyse(dir, root)` with a channel cell repainted to rock reports the failure from the root; meta/report.txt still read from `dir` | map_sheet_test | (B1's control) |
| B3 | `json_text` of a parsed library map equals the file bytes, three maps | map_edit_test | `json_text` without `_ints` |
| B4 | open -> `text()` with no edit is byte-identical | map_edit_test | (B3's control) |
| B5 | one painted cell changes exactly one `rows` line; undo restores the original bytes | map_edit_test | `paint_kind` swaps x and y |
| B6 | painting `~` on a raised v3 cell sets its height 0; one undo restores both | map_edit_test | drop the height reset |
| B7 | lighthouse locked: `L` refused as paint, `L` cells refuse terrain and height paint, nothing recorded, not dirty | map_edit_test | remove the L-cell guard |
| B8 | height paint refused on a v2 map and on `~`; an accepted digit lands at `heights[y][x]` | map_edit_test | remove the `~` skip |
| B9 | one stroke over N cells = one undo step; redo re-applies; a new stroke clears redo | map_edit_test | one undo entry per cell |
| B10 | 7-cell brush = cell + in-grid neighbours (edge cell fewer) | map_edit_test | brush returns only the cell |
| B11 | a rule-breaking stroke makes `analyse(dir, root)` fail with that cell among the check's cells; undo passes again | map_edit_test | (B1's control) |
| B12 | save of a passing edit writes map.json (= `text()`) and islands.svg, clears dirty; `check(dir)` passes; save with no change writes nothing | map_edit_test | save writes the loaded text |
| B13 | **save refused while failing**: map.json bytes unchanged, result `ok=false` with the failing codes, still dirty | map_edit_test | save ignores the verdict |
| B14 | NEW: a check passing at load and failing after the edit is tagged; one failing at load is not | map_sheet_test | NEW from current failures only |
| B15 | `parse_for_view` returns a def for a map with a cut route (where `parse_root` is null) and `MapLayer.set_map` + the `Board3D` terrace build from it without an error (or, per §4.2, returns null and the editor keeps the last def) | map_edit_test | `parse_for_view` = `parse_root` |
| B16 | **picking**: at 35 deg the screen point of a low cell hidden behind a raised one picks the raised cell (= `cell_at_screen`); at 10 deg the low cell's projected point picks the low cell; during a stroke the target does not change when cells under it are painted higher (no rebuild before release) | map_edit_test | the steep toggle does not change `tilt_deg` |
| B17 | **3D marks**: `EditMarks.marks` lists every `bad` cell with its check colour, NEW checks with the thick outline, the hover cell, the stroke preview; after undo of the breaking stroke only the hover remains | map_edit_test | marks skip NEW / use one colour |
| B18 | guards: only `tools/editor` among `tools*` blocks allows `scenes/board`; no `class_name` under `tools/editor`; export excludes `tools/editor/*`; `architecture_guard_test.gd` and `sim_boundary_test.gd` green | architecture_guard_test | add `scenes/board` to the `tools` row |
| B19 | quit guard: `request_quit()` true when clean; dirty: false then true; a paint in between re-arms | map_edit_test | `request_quit` ignores dirty |

No timers, threads or processes: no 5x repeats needed. File writes only under the test user dir.

## 8. Risks

- **Stroke-end hitch ~0.3 s** on the spit (CPU, §1.1) plus the GPU upload: fine per stroke,
  felt on fast undo chains; a bigger map scales it. Later mitigation: incremental rebuild.
- **Board pieces built for the Game**: MapLayer, Board3D, TownPlan, Lighthouse3D have only run
  on valid defs. A partly parsed def (cut route, broken band) may hit an assumption; B15
  decides between drawing it and keeping the last drawable def (§4.2).
- **Picking on terraces**: at the play tilt low cells behind islands are unreachable without
  `T`; the hover outline makes this visible instead of mis-painting.
- **No lighting**: colours are the unlit day board, not the in-game evening look.
- **G17 widening**: a new block that may name the board; contained by no class_name, no
  dependents, export exclusion (B18).
- Saving the played map breaks `config_valid_test` until `promote_map` (panel reminder).
- A hand-formatted map.json is reformatted on first save (content unchanged); library files
  are already in writer format (B3).
- Refusing failing saves loses a half-broken edit on quit (owner choice, Q2).

## 9. Owner answers (2026-12-20)

| Q | Question (short) | Answer (verbatim) | Effect |
|---|---|---|---|
| Q1 | What to paint on: flat map tool or the game's 3D board | "3D-доска игры" | §2.2, §2.3 picking, §2.6 new block, estimate 4 slices |
| Q2 | Saving a map that breaks a rule | "Не сохранять" | §2.5: save refused with the failing checks, no draft folder |
| Q3 | How to open the editor | "Скрипт (Recommended)" | §2.1 `scripts/map-editor.sh <name>` |
| Q4 | Move the lighthouse in v1 | "Нет, маяк на месте (Recommended)" | lighthouse cells locked (§2.3, B7) |

No new owner decision is needed: the unlit board look, the stroke-end rebuild and the
steep-view toggle for hidden cells are design choices inside these answers.
