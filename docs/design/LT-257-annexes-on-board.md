Superseded: see LT-291, annex cards removed

# LT-257: built annexes on the board next to the lighthouse (design, slice S1)

Specs read: LT-217 §7 and §9.2 (annexes on band cells belong to "the LT-211 batch"), LT-226 §3
row 5 (the annex card: 160 x 128, LT-213 §8 contract, "the same card can later stand on the
annex's band cell on the board"), LT-211 §2 and §7, LT-256 (rooms ship on), LT-213 §8.

## 0. Short answer

Built annexes are drawn **in the 3D scene (Board3D), not on the 2D EntityLayer**, by a new node
`BandAnnexes` next to `TownHouses`: a painted card becomes a camera-facing quad (the painted
lighthouse's own technique), a room without art becomes a small procedural stone hut (the
TownHouses mesh helpers). The depth buffer then hides the parts of an annex standing behind the
lighthouse, which the 2D layer cannot do. No function of `entity_layer.gd` is touched; in
`building_art.gd` only a new catalogue (`ROOM_DIR`, `rooms()`) is added, so the code slice is
independent of LT-249 and LT-250.

## 1. What exists [R, probe 2026-12-19]

- `SimSnapshot.rooms` (sim/view/sim_snapshot.gd:35): room id -> floor index (int) or annex cell
  (Vector2i); a copy per snapshot, empty with rooms off. Sold rooms leave it (RoomSystem.sell_room
  erases the key, room_system.gd:287).
- The cell an annex takes is chosen by the sim (RoomSystem.annex_cell, room_system.gd:108); the
  board only reads it. Shipped map (probe, sandbox, all 7 annexes built in rooms.json order):
  lighthouse (25,7) (24,8) (25,8) (24,9), centre (29.0, 7.51) cells; Boathouse (26,6), Shooting
  range (25,6), Lamp shed (24,7), Gun yard (26,7), Shrine (23,9), Observatory (25,9), Powder store
  (23,10). All 22 band cells are rock at height 0.62.
- **The first two annexes most players build (Boathouse, Shooting range) take the two cells
  straight behind the lighthouse** (row 6, 1.73 cells north of its centre, ±0.5 cell east-west).
  Lamp shed and Gun yard (row 7) stand behind the lighthouse's side wings.
- The lighthouse (default look PAINTED) is a 3D billboard card in Board3D, about 2.1 x 2.5 cells
  (334 x 396 art px at 160 px per cell), foot at the centre. Board3D's comment: "The upright layer
  (Board) draws on the root canvas over this 3D view": anything drawn in EntityLayer is always on
  top of the lighthouse, whatever its depth.
- Probe screenshots (docs/design/LT-257/, probe script `probe.gd.txt`, window 1600x900, `--mute
  --sandbox`):
  - `flat-markers-on-top.png`: 2D markers on the 7 cells, drawn on the EntityLayer: the two north
    markers sit on the lighthouse tower next to the lantern, the row-7 ones on its wings.
  - `huts-3d-depth.png` (fit, 27 px per cell) and `huts-3d-zoom.png` (max zoom, 67 px per cell):
    the same 7 cells as 3D huts in Board3D: the tower and wings cover the huts behind them, the
    huts in front cover the plinth. This is the recommended look.
- Today nothing on the board reads `rooms` (grep of scenes/board/, scenes/board.gd).

## 2. Decisions

1. **Layer: 3D, in Board3D.** A new `BandAnnexes extends Node3D` (scenes/board/band_annexes.gd),
   a child of Board3D added after `town_houses`. Reason: an annex behind the lighthouse must be
   hidden by it (§1); the 2D figure pass can only sort 2D figures against each other, never against
   the 3D lighthouse. Owner Q1 confirms the look. Cost: one draw call for all placeholder huts,
   one per annex with a card (two with a glow layer); at most 7 annexes.
2. **Cell.** The annex's cell is exactly `snapshot.rooms[id]` when it is a Vector2i (the sim
   decides it, LT-211 §2); the board never recomputes it and never calls `band_side`/`annex_cell`
   (they are sim code; G16: presentation reads the snapshot only). Foot point in the 3D world
   (1 unit = 1 cell, +Y up): `(grid.centre(cell).x, view.cell_h(cell), grid.centre(cell).y)`.
3. **Which rooms.** Every entry whose value is a Vector2i. Floor rooms (int) and the built-in room
   (int 0) are skipped. Keys are room ids taken from the snapshot, never literals (G19 already
   scans scenes/ for room ids since LT-256; no allow row is added).
4. **Card (art present).** New catalogue `BuildingArt.rooms()` over `ROOM_DIR :=
   "res://assets/rooms"`, keyed by room id: `assets/rooms/<id>/<id>.png` + `sprite.json` (+
   optional `<id>-glow.png`), parsed by the existing `_load` (LT-213 §8 contract, 160 px per cell,
   canvas 160 x 128, `anchor` = foot). Drawn as a QuadMesh of `canvas / px_per_cell` cells with
   `center_offset` putting the anchor on the foot point, material as Lighthouse3D._card_material
   (unshaded, BILLBOARD_ENABLED, linear mipmaps, alpha scissor 0.5 so it writes depth). A
   `placeholder: true` card is drawn like any card. Glow layer, when present: a second quad,
   additive, depth-tested (unlike the lighthouse glow: an annex window must not shine through the
   tower), alpha 0 by day rising to 1 at night, drawn in its own colour.
5. **Placeholder (no art).** A small stone hut per annex, all in one ArrayMesh: a box 0.5 x 0.42
   cells, walls 0.30 high, a gable roof 0.22 high, ridge along x; walls `Color(0.55, 0.53, 0.50)`,
   roof `Color(0.42, 0.20, 0.14)` (the probe's colours, picked by eye; a different roof colour
   from the town's blue-grey roofs so an annex never reads as a town house). Built with
   `TownHouses._box` / `TownHouses._roof` (static; the probe called them as they are) and lit by
   the TownHouses shader code (`TownHouses.SHADER_CODE`, `ambient`, `night`); no windows.
6. **Size on screen.** World size is fixed in cells, so it follows the zoom like every 3D object:
   card ≤ 0.8 cell wide (128 art px) and 0.8 cell tall: ≤ 25 x 25 px at 31 px per cell, ≤ 62 x 62 px
   at 78 px per cell; hut about 16 x 16 px at 31 px, 39 x 40 px at 78 px. For scale: the lighthouse
   card is about 65 x 78 px at 31 px per cell.
7. **Build / sell / new run.** `BandAnnexes.show_rooms(rooms: Dictionary, view)` rebuilds only when
   the set of (id, cell) pairs changed (kept as a duplicate, compared with `==`), so a still frame
   costs one dictionary compare of ≤ 13 entries. A sold annex (same day only, LT-223) is gone at
   the next snapshot; a rebuilt one takes the cell the sim gives it (possibly another one). A new
   run or rooms off (empty rooms) clears and hides the node. Rebuild count kept in `rebuilds`
   (test hook, as WaterSurface.rebuilds).
8. **Light and sanity.** Lighting._apply_night calls `board_3d.annexes.set_light(amb, night)`
   next to `town_houses.set_light`: the card materials' `albedo_color` = ambient, the hut shader's
   `ambient` / `night`, the glow alpha = night. No sanity tint of its own: the sanity screen layer
   (SanityFx) distorts the whole picture, annexes included; the madness red grade is for enemies
   only, as for towers and the lighthouse.
9. **Interaction with what is already there.**
   - Lighthouse: true depth (§0). The lighthouse's pick (Lighthouse3D.picks) is unchanged; an
     annex is not pickable (owner Q3), so a click on an annex does what a click on that rock cell
     does today.
   - Enemies, towers and other 2D figures are drawn over every 3D object, annexes included. An
     enemy on a path cell (row 8) is in front of the row-6/7 annexes (correct) and behind the
     row-9/10 ones (drawn over them anyway). Accepted: the same holds for the lighthouse today.
   - Flood: a level flood's WaterSurface is 3D, so water above the rock height would wrap the
     hut's foot correctly; a volume flood draws in the ground texture, under the annex. The sim
     never floods the band (no path), so this is visual only.
   - Ground layers (route, overlay, flood outline) are in the ground texture: under the annex.
   - Camera: the probe at max zoom showed the sea-side annexes near the right edge of the board
     area (the camera clamp keeps the lighthouse near the map's east edge); not changed here.
10. **Square grids / v1-v2 maps.** No band, so no annex is ever built there; `show_rooms` draws
    whatever Vector2i cells it is given, no grid check needed.

## 3. Edit map (code slice)

Touched (one after LT-249 and LT-250; no overlap with them):

| File | Function / place | Change |
|---|---|---|
| scenes/board/band_annexes.gd (new) | `class_name BandAnnexes extends Node3D`: `var art := BuildingArt.rooms()` (tests swap it), `var rebuilds := 0`, `show_rooms(rooms: Dictionary, view: BoardView)`, `set_light(amb: Color, night: float)`, `_build()`, `_card_node(id, card, foot)`, `_huts_mesh(feet)` | §2 items 2-8 |
| scenes/board/building_art.gd | const block lines 16-17: add `const ROOM_DIR := "res://assets/rooms"` after `ENEMY_DIR`; static vars lines 83-84: add `static var _rooms: BuildingArt`; after `enemies()` (lines 103-108): new `static func rooms() -> BuildingArt` (same shape as `enemies()`); class comment lines 3-14: one line on room cards | catalogue only; `card`, `key_of`, `tower_card`, `_load`, `Card` untouched |
| scenes/board/board_3d.gd | class comment lines 1-16 (one line), vars lines 37-39 (`var annexes: BandAnnexes`, `var rooms_source := Callable()`), `_ready` lines 78-146 (create `annexes` after `town_houses`, line 131-132), `_process` lines 147-154 (call `_sync_annexes()`), new `_sync_annexes()` | `annexes.show_rooms(rooms_source.call() if valid else {}, view)` |
| scenes/game.gd | line 209 (next to `board_3d.map_source = ...`) | `board_3d.rooms_source = func() -> Dictionary: return snapshot.rooms if snapshot != null else {}` |
| scenes/lighting.gd | `_apply_night` lines 199-217, after line 206 | `game.board_3d.annexes.set_light(amb, night)` |

Not touched: every function of scenes/board/entity_layer.gd; `Card` and every existing function of
building_art.gd; town_houses.gd (its static `_box`, `_roof` and `SHADER_CODE` are called, not
changed); Lighthouse3D; the sim.

Read for context: Lighthouse3D `_make_painted` / `_card_material` (lighthouse_3d.gd:122-157),
`TownHouses._init` / `show_for` / `set_light` / `_box` / `_roof` (town_houses.gd:51-88, 179-223),
`Board3D._sync_terrace` (board_3d.gd:156-165), `BuildingArt._load` (building_art.gd:145-185),
`BoardView.cell_h` (board_view.gd:199), the G19 guard (tests/architecture_guard_test.gd:1725).

Tests: a new suite tests/band_annexes_test.gd (BandAnnexes alone with a GridTopology/BoardView of
the shipped map or a small hex fixture, art from a temp dir as building_art_test does), plus one
Game-level check in the shipped-rooms style (build an annex, the node shows it; sell it the same
day, it is gone). Touched suites to run: band_annexes_test, building_art_test, lighting_test,
board_3d_terrace_test, architecture_guard_test (G16, G19).

## 4. Behaviours the tests must pin

1. Each Vector2i entry of `rooms` gives one annex whose foot is (centre.x, cell_h, centre.y) of that cell.
2. Int entries (floor rooms, the built-in room) give no annex.
3. A room with a card (art dir has `<id>/sprite.json`) is a quad of canvas/160 cells with its anchor on the foot; one without is a hut in the shared placeholder mesh.
4. A broken card (bad sprite.json) falls back to the hut (BuildingArt returns null and push_errors).
5. Removing an id from `rooms` (sell) removes its annex at the next `show_rooms`.
6. The same `rooms` again does not rebuild (`rebuilds` unchanged); a changed cell or id does.
7. Empty `rooms` hides the node and leaves no child mesh with geometry.
8. `set_light` sets the card albedo to the ambient and the hut shader's `ambient`/`night`; glow alpha follows night (0 by day).
9. Game level: `build_room(<an annex id read from config>)` by day makes the annex appear on `snapshot.rooms[id]`; `sell_room` the same day removes it.
10. G19 stays green: no room id literal in scenes/ (no allow row added).

Controls (one per behaviour group): drop the Vector2i filter (2 fails); skip the rebuild on change
(5, 9 fail); always rebuild (6 fails); ignore the card and always draw huts (3 fails); omit the
set_light call in Lighting (8's Game-level variant fails).

Acceptance screenshot for the owner (code slice): the shipped map in a `-- --mute --sandbox`
window, all 7 annexes built, fit and max zoom, day and night, like `huts-3d-*.png` here.

## 5. Owner questions

**Q1. How should annexes behind the lighthouse look?** The first two annexes most players buy
(Boathouse, Shooting range) are placed by the game on the two rock cells directly behind the
lighthouse; two more sit behind its side wings. The board draws towers and enemies as flat
pictures on top of the 3D lighthouse, so drawing annexes the same way would put them on the
lighthouse's tower.
- **A. Real depth (Recommended):** annexes are 3D objects next to the lighthouse; the tower covers
  the part of an annex behind it, like a real building (`huts-3d-depth.png`: the two rear huts
  peek out beside the tower). Benefit: looks right at every zoom. Risk: a rear annex is partly
  hidden (about a third of it at the default zoom); its painted card should keep its key shape on
  the side away from the tower.
- **B. Flat, always on top:** annexes drawn like towers, always fully visible
  (`flat-markers-on-top.png`). Benefit: every annex is fully seen. Risk: the rear ones sit on the
  lighthouse's tower and wings, which reads as "floating" and covers the lighthouse picture.
- **C. Real depth and never use the cells right behind the lighthouse:** the game picks front and
  side cells first. Benefit: all annexes in full view. Risk: a rule change in the game itself
  (which cell an annex takes; no effect on play, the rock band is not walkable) and annexes end
  up further from the tower.

**Q2. What should an annex without its painting look like until the brushwork cards arrive?**
- **A. A small stone hut with a red-brown roof, all alike (Recommended)** (`huts-3d-zoom.png`).
  Benefit: reads as "a building here" right away, no text. Risk: you cannot tell the Boathouse
  from the Shrine on the board; the base screen tells you.
- **B. The same hut, roof colour by side:** brown on the land side, slate blue on the sea side.
  Benefit: a hint of which kind it is. Risk: still not which room; a colour rule to drop later.
- **C. A flat marker with the room's first letters (like "BO", "SH")** (`flat-markers-on-top.png`).
  Benefit: each annex named. Risk: letters at 31 px per cell are tiny and two rooms share "SH"
  (Shooting range, Shrine); flat text cannot be hidden behind the tower (it would be drawn on top).

**Q3. Should a click on an annex on the board do something?**
- **A. Nothing for now (Recommended):** a click there acts as on that rock cell today. Benefit:
  no new interaction to test this release. Risk: players may click it and expect the base screen.
- **B. Open the base screen (as a click on the lighthouse does by day).** Benefit: natural
  shortcut. Risk: one more pick area near the lighthouse, more work and tests.
- **C. A hover tooltip with the annex's name only.** Benefit: tells placeholders apart. Risk: a
  hover hit test for 3D objects that does not exist yet.

## 6. Owner decisions (2026-12-20)

- Q1: "Настоящая глубина (Recommended)" — option A, annexes are 3D objects, the tower hides part of rear ones.
- Q2: "Одинаковые домики (Recommended)" — option A, identical stone huts with a red-brown roof.
- Q3: "Пока ничего (Recommended)" — option A, a click on an annex acts as on that rock cell today.
