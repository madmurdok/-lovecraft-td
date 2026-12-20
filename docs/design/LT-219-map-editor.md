# LT-219: Map editor (click-to-paint) for saved maps

Status: design (LT-219/S1), owner questions in §9. Base: release-0.35.0.

**Goal.** The owner opens a saved map (`maps/<name>/`), repaints cells and heights with the
mouse, sees the `check_map` verdict and failing cells as soon as a stroke ends, and saves a
`map.json` that `check_map` accepts. Today saved maps are tuned as text (LT-210 §2.1 step 3,
§2.5); this replaces the text edit, not the check: the editor runs the same `MapCheck` code.

**Shape in one line.** A dev tool next to the LT-230 map viewer (`tools/proto/`, excluded from
exports): a headless edit model (`map_edit.gd`: the map.json object, paint, undo, save) and a
window (`map_editor.gd`) that draws one large panel with the existing `MapSheet` drawing code and
re-runs `MapCheck.analyse` on the in-memory map at the end of every stroke.

## 1. What exists (read before changing anything)

| Piece | Where | What the editor takes from it |
|---|---|---|
| The check | `tools/mapgen/map_check.gd` `analyse` 45-60, `_check` 73-135 | Every verdict, per-check status, failing cells (`checks[i].cells`), the report lines. Reads `map.json` from disk at line 75: the only change is an in-memory entry (§5.1). |
| The review sheet | `tools/proto/map_sheet.gd` `load_dir` 80-103, `cell_at` 149-158, `draw` 161-175, `_draw_panel` 178-231, `_draw_fail_marks` 342-346, `_draw_report` 393-444 | Cell palette, heights shading and digits, flood, routes, failing-cell colours (`bad`, `fails`, `FAIL_COLOURS`), the report column, the mouse -> cell pick. |
| The viewer window | `tools/proto/map_viewer.gd` `KIND_COLOUR` 28-35, `_ready` 72-112, `_ready_map` 124-151, `_show_map` 174-181, `_unhandled_input` 189-195, `_map_key` 217-226 | The window setup (canvas scale to `MapSheet.SIZE`), `--mute`, hover, key handling pattern. |
| The JSON writer | `tools/mapgen/export_map.gd` `_ints` 338-347, `_write_json` 356-363 | `JSON.stringify(_ints(root), " ", false) + "\n"`, the writer every library map was written with. |
| Map text | `sim/mapgen/gen_map.gd` `Terrain` 9, `LEGEND` 11, `from_rows` 65, `set_kind` 112, `level_at` 134 | Terrain characters `~#.^SL`, the drawn map the sheet holds. |
| Topology | `sim/grid/grid_topology.gd` `neighbours` 22, `cells` 67, `index` 71, `cell_of_text` 83, `text_of` 88 | Cell <-> text coordinates (row `y`, column `x` of `rows`), the 7-cell brush. |
| Island outlines | `scenes/board/island_art.gd` `write_svg` 186 | Rewritten on save, as `check_map.gd` does (tools may name `IslandArt`, G17_ALLOW_CLASS). |
| Mute | `io/debug_args.gd` `apply_mute` 59 | `-- --mute` for agent-opened windows. |
| Library pins | `tests/map_v3_test.gd:511` (every `maps/*` passes), `tests/config_valid_test.gd:374` (`data/map.json` == `maps/<current.txt>/map.json`) | What a saved edit must keep green (§4.4). |

Measured on this branch (headless, load 3.0): `MapCheck.analyse` takes 15 ms (`small_s1`),
50 ms (`two_front_s1`), 91 ms (`spit_01`); parse -> `_ints` -> the writer above gives
**byte-identical** files for all three library maps. So a check per stroke is cheap enough and
the round trip needs no custom writer.

## 2. Decisions

### 2.1 Entry point (pending owner Q3; recommended shown)

- A separate scene `tools/proto/map_editor.tscn`, opened from the command line:
  `godot --path . res://tools/proto/map_editor.tscn -- [--mute] --map maps/spit_01`, wrapped in
  `scripts/map-editor.sh <name-or-folder>` (a bare name means `maps/<name>`). With no `--map`,
  it opens `maps/` and N / P page through the folders like the viewer (pick, then edit).
- Not in the game: no main menu exists (the game boots straight into a run), scenes/ may not
  name tools/ (G17), and `tools/proto/*` is excluded from exports, so the editor never ships.
- No CLI flag on the game and no debug key: the game's `--map <dir>` preview (LT-210 §2.4) stays
  the way to play an edited map before promoting it.

### 2.2 View, picking and camera (pending owner Q1; recommended shown)

- **Flat 2D**, the viewer's look: one large panel (the map area of the sheet,
  `Rect2(0, 0, SIZE.x - REPORT_W, SIZE.y - FOOTER_H)`, about 30 px per hex column on the
  57-column spit) and the report column on the right.
- **Picking reuses** `MapSheet.cell_at` (panel rect -> `GridTopology.cell_at`), which is the
  same topology call `BoardView.cell_at_ground` is built on. The game board's own picking and
  camera (`BoardView`, `BoardCamera`, the b2 projection) are **not** reused: G17 forbids the
  tools block from naming `scenes/board` classes, `Board` needs a running `Game`, and picking on
  raised terraces (LT-163 levels) would make height painting land on the wrong cell when a
  higher island hides a lower one.
- **No camera** in v1: the whole map fits the panel (the viewer's canvas scaling already
  handles window size). Zoom / pan are cut (§6).
- **View modes** (Tab cycles; the panel is `MapSheet`'s panel 0, 1, 2 or 4): Cells, Heights
  (shading + digit per cell), Flood (per sea level, keys F then 1-9/0 as in the viewer), Routes.
  Failing cells are outlined in every mode (`_draw_fail_marks` + the check's colour fill in the
  Cells mode only where the cell is in `bad`).

### 2.3 Tools

| Tool | Input | Rule |
|---|---|---|
| Terrain paint | keys `1` island `.`, `2` channel `#`, `3` rock `^`, `4` sea `~`, `5` entry `S`; left drag paints | Never paints `L` and never paints over an `L` cell (lighthouse fixed in v1, §6, Q4). Painting `~` on a v3 map also sets that cell's height to `0` in the same undo step (MapDef requires `~` at 0; without this every sea stroke would be a parse error). |
| Height paint | `H` switches to heights; digits `0`-`9` pick the level; left drag paints | v3 maps only (a v2 map has no `heights`; the tool says "no heights (version 2 map)"). Skips `~` cells (they must stay 0). Absolute level, not raise/lower. |
| Eyedropper | right click | Picks the cell's terrain (terrain tool) or level (height tool). |
| Brush | `B` toggles | 1 cell, or 7 cells (the cell + `grid.neighbours`, off-grid dropped). |
| Undo / redo | Cmd/Ctrl+Z, Cmd/Ctrl+Shift+Z | One step = one stroke (press to release). Unbounded stack, cleared on load. |
| Save | Cmd/Ctrl+S | §2.5. |
| Quit | window close / Esc | With unsaved changes the first close is refused and the footer says "unsaved: close again to discard" (`auto_accept_quit = false`, `NOTIFICATION_WM_CLOSE_REQUEST`). |

The footer shows: tool and current kind/level, brush, view mode, the hovered cell
`(x,y) kind level`, the findings that name the hovered cell, and `unsaved` when dirty.

### 2.4 Live check display: both, board and list

- At the **end of every stroke** (mouse release), after every undo/redo and on load, the
  editor builds a fresh `MapSheet` from the in-memory map (§5.2): `MapCheck.analyse(dir, root)`
  then the sheet's layers. ~0.1-0.2 s on the spit; no thread.
- **During** a stroke each painted cell is mirrored into the shown `sheet.m`
  (`set_kind`, `levels[index]`) so the paint shows at once; the fail marks are the previous
  check's until release.
- **On the board**: failing cells outlined white and filled with their check's colour
  (`MapSheet.bad` / `FAIL_COLOURS`, the viewer's panel 5 logic) over the current view mode.
- **List**: the report column (`_draw_report`): PASS/FAIL, each check with status and findings,
  `routes changed` / `flood changed` against `report.txt` (the LT-210 §2.5 signal that a lab
  run is due), provenance. New in the editor: a check that passed at load and fails now is
  marked `NEW` (compare statuses with the load-time analysis), so a stroke's damage is obvious.
- The window title carries `PASS` / `FAIL` and `*` when unsaved.

### 2.5 File format and round trip

- No format change: map.json v2/v3 as LT-210 §2.3. The edit model keeps the parsed root
  (through `_ints`, so ints stay ints) and changes only characters inside `rows[y]` and
  `heights[y]` strings (array element replaced, key order untouched). Every other key
  (`footprint`, `two_front`, `rift_cells`, unknown keys) is written back as read.
- Text out = `JSON.stringify(root, " ", false) + "\n"` (export_map's writer). Measured: load
  -> save with no edit is byte-identical for every library map; with an edit, only the edited
  row lines differ (pinned, §7).
- `footprint` needs no rewrite because the lighthouse cannot move in v1 (band/path cells may be
  repainted; MapDef then reports the footprint rule as a parse failure, shown live).
- **Save** (pending owner Q2; recommended): when the map passes, overwrite
  `<dir>/map.json` and rewrite `<dir>/map_art/islands.svg` (`IslandArt.write_svg`, as
  `check_map.gd`). When it fails, write to `maps/_candidates/<name>_draft/` instead (map.json,
  plus copies of meta.json, report.txt and map_art/ when present; `_candidates/` is
  git-ignored and skipped by the library pin), switch the editor to that folder, and say so in
  the footer. Re-opening the draft later continues the work; a passing save from a draft
  writes the draft folder (moving it into `maps/` stays a deliberate step: rename or
  promote, LT-210 §2.1 step 4).
- The editor never writes `meta.json` or `report.txt` (report.txt is the approved baseline the
  "routes changed" line compares with) and never touches `data/`. When the saved folder is the
  played map (`maps/current.txt`), the footer reminds: "played map changed: run promote_map"
  (`config_valid_test` pins `data/map.json` to it until then).

### 2.6 Architecture rules the code must respect

- Files live in `tools/proto/` (G17 block `tools`, already mapped). Allowed names: `GenMap`
  (sim/mapgen), `GridTopology` / `GridFactory` (sim/grid), `MapDef` (sim/defs), `SimDriver`
  (sim/view, via MapSheet), `DebugArgs` (io), `IslandArt` (class exception). **Never** a
  `scenes/board` class (`BoardView`, `BoardCamera`, `Board`, `CellLook`).
- Preload sibling scripts (`MapCheck`, `MapSheet`, `ExportMap`), no `class_name` (the proto
  convention).
- G10: iterate `grid.cells()` / `grid.neighbours()`, never `for x in width`, no
  `Vector2i.LEFT`-style neighbour arithmetic. G15: topologies only via `GridFactory.make`.
  G3: centres via `grid.centre`. G2: no identifier named `CELL`, `ORIGIN` or `BOARD_ORIGIN`.
- G16 / G7 (scan tools/ too): no member access `.state`, no `selection.<field> =` or
  `selected_cell =`; name the model's fields e.g. `tool`, `kind`, `level`, `brush`.
- No sim/core, no sim/rules (tools block): the check and the sheet already go through
  `MapCheck`, `ChokepointMetric` (mapgen) and `SimDriver`.

## 3. Data flow

```mermaid
sequenceDiagram
  participant U as Owner (mouse/keys)
  participant W as map_editor.gd (window)
  participant E as map_edit.gd (model)
  participant S as MapSheet
  participant C as MapCheck
  U->>W: press + drag
  W->>S: cell_at(mouse)
  W->>E: paint(cell)  (row/height chars, undo record)
  W->>S: mirror cell into sheet.m, redraw
  U->>W: release
  W->>E: end_stroke()
  W->>S: new MapSheet.load_root(dir, E.root)
  S->>C: analyse(dir, root)
  C-->>S: ok, checks, cells, lines
  W->>W: redraw panel + report (NEW marks)
  U->>W: Cmd+S
  W->>E: save(): text -> map.json (or draft folder), islands.svg
```

## 4. Edit map

Line numbers are on `release-0.35.0` (ffe3d14).

### 4.1 `tools/mapgen/map_check.gd` (change)

- `analyse` 45-60: add an optional `map_root: Variant = null`. Pass it to `_check`. Doc line:
  "with `map_root` (a map.json object) the check runs on it instead of `<dir>/map.json`;
  meta.json, report.txt and map_art/ still come from `dir`".
- `_check` 73-135: take `map_root`; when it is a Dictionary skip lines 75-85 (read + parse of map.json)
  and use it as `root`; else as today. Everything after is unchanged.
- `check` 24-26 and `library` 63-70: unchanged (no root).

### 4.2 `tools/proto/map_sheet.gd` (change)

- `load_dir` 80-103 -> split: `load_root(p_dir: String, root: Variant) -> void` holds today's
  body with `a = MapCheck.analyse(p_dir, root)`; `load_dir(p_dir)` calls
  `load_root(p_dir, null)`. A sheet is single-use (fields append): the editor makes a new one
  per check, as `map_viewer._show_map` does.
- New public `draw_panel(ci: CanvasItem, mode: int, r: Rect2, kind_colour: Dictionary,
  fail_fill: bool) -> void`: clears `_panels`, calls `_draw_panel(ci, font, mode, r, title,
  kind_colour)`, then `_draw_fail_marks`; with `fail_fill` the Cells mode fills `bad` cells
  with their `FAIL_COLOURS` (reuse the `match i: 5` colour expression at 204-206, extracted
  into `_fail_colour(c, col)`).
- New public `draw_report(ci: CanvasItem, at: Vector2, new_fails: Array) -> void` wrapping
  `_draw_report` 393-444; `_draw_report` gains a `new_fails` parameter (default `[]`) and
  appends ` NEW` to a check line whose code is in it. `draw` 161-175 passes `[]` (viewer
  unchanged).
- Keep `_panels` semantics: `cell_at` 149-158 then works on the one editor panel.

### 4.3 `tools/mapgen/export_map.gd` (change)

- Add `static func json_text(data: Variant) -> String: return JSON.stringify(_ints(data), " ",
  false) + "\n"` next to `_ints` 338; `_write_json` 356-363 stores `json_text(data)`
  (`_ints` is idempotent on already-int data, so export output is unchanged; the export_map
  test digests pin that).

### 4.4 `tools/proto/map_edit.gd` (new, RefCounted, preload, no class_name)

The headless model; all logic the tests pin lives here.

- `var dir: String`, `var root: Dictionary`, `var grid: GridTopology`, `var dirty := false`,
  `var undo_stack: Array`, `var redo_stack: Array`, `var _stroke: Array` (records
  `[text_x, text_y, old_row_char, old_height_char, new_row_char, new_height_char]`).
- `static func open(p_dir: String) -> MapEdit-like instance or null` + `var error := ""`:
  reads `<dir>/map.json`, `ExportMap._ints(JSON.parse_string(text))`; refuses a non-object, a
  missing/ragged `rows`, a `heights` of another size; `grid = GridFactory.make(root.grid or
  "square", width, height)`. Keeps the original text in `loaded_text`.
- `has_heights() -> bool` (`root.has("heights")`).
- `kind_char(cell) -> String`, `level(cell) -> int` (via `grid.text_of(cell)`).
- `begin_stroke()`, `paint_kind(cell, ch: String) -> bool`, `paint_level(cell, d: int) -> bool`,
  `end_stroke() -> bool` (pushes the stroke when non-empty, clears redo, sets dirty).
  `paint_kind` refuses `L`, refuses an `L` cell, refuses a character outside `.#^~S`, sets
  height `0` when painting `~` on a map with heights; `paint_level` refuses no-heights maps,
  `~` cells, digits outside 0-9. A paint equal to the current value records nothing.
- `brush_cells(cell, size: int) -> Array[Vector2i]` (1 or 7, `grid.neighbours`, in-grid only).
- `undo() -> bool`, `redo() -> bool` (apply a stroke's old / new chars).
- `text() -> String` = `ExportMap.json_text(root)`.
- `save() -> Dictionary` `{"ok": bool, "dir": String, "draft": bool, "error": String}` per §2.5
  (pending Q2): runs `MapCheck.analyse(dir, root)`; pass -> write `<dir>/map.json` and
  `IslandArt.write_svg(def, "<dir>/map_art/islands.svg")`; fail -> draft folder
  `res://maps/_candidates/<name>_draft` (or `<dir>` itself when already under `_candidates/`),
  copy meta.json / report.txt / map_art files once, write map.json there, `dir` switches.
  Clears `dirty`. A test may pass the candidates root (`save(cand_root := "res://maps/_candidates")`)
  so tests write under the test user dir.
- `is_played_map() -> bool`: `dir` is `res://maps/<current.txt>`.

### 4.5 `tools/proto/map_editor.gd` + `map_editor.tscn` (new, Node2D, like map_viewer.tscn)

- `_ready`: `DebugArgs.apply_mute(args)`; `--map` (folder or name; none -> `res://maps`,
  `MapSheet.map_dirs` paging); window setup copied from `map_viewer._ready_map` 124-139
  (content scale to `MapSheet.SIZE`, 1600 x 900); `get_tree().auto_accept_quit = false`.
- `_load(dir)`: `MapEdit.open`, `_recheck()`, keep `_loaded_status` (code -> status) for NEW.
- `_recheck()`: `_sheet = MapSheet.new(); _sheet.load_root(_edit.dir, _edit.root)`,
  `_new_fails` = codes failing now that passed at load; title; `queue_redraw`.
- `_draw`/canvas draw: `_sheet.draw_panel(canvas, MODES[_mode], map_rect, KIND_COLOUR, true)`,
  `_sheet.draw_report(canvas, Vector2(map_w + 8, 0), _new_fails)`, footer (§2.3).
  `KIND_COLOUR`: preload map_viewer.gd and read its constant (no copy).
- `_unhandled_input`: mouse motion -> hover + paint while held; left press -> `begin_stroke` +
  paint; left release -> `end_stroke` + `_recheck`; right press -> eyedropper.
  Painting: for each `c` in `_edit.brush_cells(cell, brush)` call `paint_kind`/`paint_level`,
  mirror accepted ones into `_sheet.m` (`set_kind(c, GenMap.LEGEND.find(ch))`, levels), redraw.
- `_unhandled_key_input`: keys of §2.3; `N`/`P` only while not dirty (else footer warns).
- `_notification(NOTIFICATION_WM_CLOSE_REQUEST)` + Esc: quit unless dirty-and-first-press.

### 4.6 `scripts/map-editor.sh` (new; pending Q3)

`#!/usr/bin/env bash`, resolves the Godot binary like `scripts/test.sh` (`GODOT` env, default
`/Applications/Godot.app/Contents/MacOS/Godot`), maps a bare name to `maps/<name>`, runs
`"$GODOT" --path <repo> res://tools/proto/map_editor.tscn -- --map <dir> "$@"`. Imports first
when `.godot/global_script_class_cache.cfg` is missing (same check as test.sh lines ~22-25, 81).

### 4.7 Docs

- `docs/design/LT-210-spit-map.md` §2.1 step 3: "A click-to-paint editor is backlog LT-219"
  -> points at this note and `scripts/map-editor.sh`.
- `tools/proto/map_viewer.gd` header: one line naming the editor.

### 4.8 Tests (new `tests/map_edit_test.gd`; additions to `tests/map_sheet_test.gd`)

Fixtures: copy `maps/small_s1`, `maps/two_front_s1`, `maps/spit_01` (map.json, meta.json,
report.txt) into `TestUserDir.path("map_edit_<name>")` (pattern: `map_sheet_test._write` 41);
never write under `res://maps`.

## 5. Implementation order (suggested slices)

1. `map_check.analyse(dir, root)`, `MapSheet.load_root` / `draw_panel` / `draw_report`,
   `export_map.json_text` + their tests (B1-B3 below). Viewer output unchanged.
2. `map_edit.gd` + `tests/map_edit_test.gd` (B4-B14).
3. `map_editor.gd/.tscn`, `scripts/map-editor.sh`, docs; one windowed screenshot probe with
   `-- --mute` (B15 by hand: paint, see the fail, undo, save).

## 6. v1 scope cut

In: open any saved/candidate folder, terrain paint (`. # ^ ~ S`), height paint (v3), 1/7-cell
brush, eyedropper, undo/redo, live check on stroke end (board + list + NEW), byte-stable save,
draft save for a failing map, islands.svg refresh, unsaved-changes guard.

Out (later tasks if wanted): moving the lighthouse (Q4), zoom/pan, resizing or a new blank map,
toggling `two_front`, adding heights to a v2 map, editing `rift_cells`, `meta.json` editing
(approval notes stay manual), clickable palette buttons, a live check during the drag,
auto-promote to `data/`, multiple maps open, playing the map from the editor (use the game's
`--map` preview).

## 7. Behaviours tests must pin

| # | Behaviour | Test (suite) | Control (revert the code -> this test fails) |
|---|---|---|---|
| B1 | `analyse(dir, root)` on the parsed file equals `analyse(dir)` (ok, lines, every check's status and cells) for the three library maps | map_sheet_test | `_check` ignores `map_root` (reads the file) while the root carries an edit |
| B2 | `analyse(dir, root)` with one channel cell repainted to rock reports the failure from the root, not the file; meta/report.txt still read from `dir` | map_sheet_test | same as B1 (one control covers both) |
| B3 | `export_map.json_text` of a parsed library map equals the file bytes (all three) | map_edit_test | `json_text` without `_ints` (writes `57.0`) |
| B4 | open -> `text()` with no edit is byte-identical to the file (three maps) | map_edit_test | (covered by B3's control) |
| B5 | one painted cell changes exactly one `rows` line of `text()`; every other line identical; undo restores the original bytes | map_edit_test | `paint_kind` writes the char at `y, x` swapped |
| B6 | painting `~` on a v3 cell with height > 0 sets its height to 0; one undo restores both | map_edit_test | drop the height reset |
| B7 | `L` is refused as paint and `L` cells refuse paint (no record, no dirty) | map_edit_test | remove the L-cell guard |
| B8 | height paint refused on a v2 map and on `~` cells; accepted digit lands in `heights[y][x]` | map_edit_test | remove the `~` skip |
| B9 | one stroke over N cells is one undo step; redo re-applies it; a new stroke clears redo | map_edit_test | push one undo entry per cell |
| B10 | 7-cell brush = cell + in-grid neighbours (edge cell gives fewer), via `grid.neighbours` | map_edit_test | brush returns only the cell |
| B11 | a stroke that breaks a rule makes `MapCheck.analyse(dir, edit.root)` fail with that cell among the failing check's cells; undo makes it pass again | map_edit_test | (B1's control) |
| B12 | save of a passing edit writes `<dir>/map.json` (bytes = `text()`), rewrites islands.svg, clears dirty; `check(dir)` passes | map_edit_test | save writes the loaded text |
| B13 | save of a failing edit writes the draft folder (map.json + meta/report copies), leaves `<dir>/map.json` byte-unchanged, switches `dir` | map_edit_test | save ignores the verdict (overwrites in place) |
| B14 | `MapSheet` NEW marks: a check passing at load and failing after the edit is in `new_fails`; one already failing is not | map_edit_test | NEW computed from the current failures only |
| B15 | guards: `architecture_guard_test.gd`, `sim_boundary_test.gd` stay green (new files scanned) | existing | none (scan) |

No timers, threads or processes in the model, so no 5x repeat is required; B12/B13 touch the
filesystem under the test user dir only.

## 8. Risks

- Live check cost grows with map size: 91 ms on the spit today plus the sheet's flood fill;
  a much bigger map may need the check deferred a frame (show "checking...") or a thread.
- A saved edit of `spit_01` breaks `config_valid_test` until `promote_map` runs; the footer
  reminder is the only guard (by design: promotion stays a deliberate step).
- Godot's JSON round trip is byte-stable today because every library file was written by the
  same writer; a hand-formatted map.json would be reformatted on its first save (one-time diff,
  content unchanged). B3/B4 pin the library files.
- The flat view does not show what the 3D board shows (terraces, walls hiding cells); a
  playable check still needs the game's `--map` preview.

## 9. Owner questions

**Q1. What should the editor look like: a flat map tool, or the game's own 3D board?**
The problem: you paint on some picture of the map. The game board is a tilted 3D view with
raised islands; the map viewer you used for picking `spit_01` is a flat top-down map with
coloured cells, height digits and the rule report beside it.
- **Flat tool, like the map viewer (Recommended).** You see the whole map at once, every cell
  the same size, height digits on cells, failing cells outlined, the rule list on the right.
  Benefit: ready in about 3 small tasks, reuses the viewer and the rule check as they are, a
  click always lands on the cell under the cursor. Risk: it does not look like the game; to
  see the terraces and walls you open the map in the game (`--map` preview).
- **The game's 3D board.** You paint on the board as it looks when you play. Benefit: what you
  paint is what you see in play. Risk: roughly double the work; the tool code would have to be
  allowed into the game's board code (an architecture rule says tools stay out), and on high
  islands a click can hit the island in front instead of the low cell behind it, which makes
  height painting fiddly.

**Q2. What happens when you save a map that breaks a rule?**
The problem: half-finished edits often break a rule (a cut route, a too-steep slope). A broken
map in `maps/` makes the test suite fail (one test checks every saved map) until it is fixed.
- **Save it as a draft next to the candidates (Recommended).** Example: you edit `spit_01`, a
  route is cut, Cmd+S writes `maps/_candidates/spit_01_draft/` and keeps `spit_01` as it was;
  once the draft passes you save again and move it in. Benefit: work is never lost, the
  approved map and the tests are never broken. Risk: one extra step to bring the draft back
  under its real name.
- **Refuse to save until it passes.** Benefit: simplest; `maps/` only ever holds passing maps.
  Risk: closing the editor mid-edit loses the work.
- **Save over the map anyway, with a warning.** Benefit: one file, one place. Risk: the tests
  stay red until you fix it, and the played map can be left broken if you forget.

**Q3. How do you open the editor?**
- **A command / script (Recommended):** `scripts/map-editor.sh spit_01` opens the editor on that
  map; with no name it opens a list of saved maps (N / P to page). Benefit: no change to the
  game, the editor never ships in the game build. Risk: needs a terminal (or asking an agent).
- **A key inside the running game** (for example F9 opens the editor on the played map).
  Benefit: no terminal. Risk: the editor would have to ship inside the game build and break the
  rule that tools stay outside the game, about one extra task; the editor would also have to
  stop the running round.

**Q4. Should version 1 be able to move the lighthouse?**
The problem: the lighthouse is 4 cells with a fixed ring of rocks and two path cells around it
(LT-210 §5). Moving it means re-stamping all of that.
- **No, the lighthouse stays where the map has it (Recommended).** You repaint everything else;
  painting over the lighthouse cells is blocked. Benefit: smallest editor, the ring rule cannot
  be broken by accident. Risk: to move the lighthouse you still regenerate or edit text.
- **Yes, a "move lighthouse" stamp:** click a cell and the lighthouse, its rock ring and paths
  move there; the old place becomes plain island. Benefit: full layout control. Risk: one more
  task, and a stamp near water or entries can break routes in ways that need several repairs.
