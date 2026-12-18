# LT-226: cut-away art and annexes on the base screen (design, slice S1)

Task: LT-211 §11 task 8. Acceptance of the task: a screenshot of the base screen with the cut-away
art and a built Boathouse annex on the sea side. Read on `release-0.33.0` `d775c29`.

Sources: LT-211 §2, §7, §11; LT-223 §2, §8; LT-217 §7, §9.1-9.2, §12; LT-224 (G4, C4); LT-213 §8
(the brushwork sprite contract); `ui/base_screen.gd`; `scenes/board/building_art.gd`;
`sim/core/systems/room_system.gd` (`band_side`, `annex_cell`); `tests/base_screen_test.gd`.

## 0. Short answer

- **Recommendation: hybrid.** The code slice adds one drawing seam for the cut-away (a `CutawayView`
  under today's buttons) with a **procedural look** drawn in Godot now, and loads **painted
  brushwork images** in its place when they exist (no sprite.json = procedural; the LT-213
  pattern "code ships before the art"). LT-226 closes on the procedural look; a brushwork task
  paints the kit in §3 later, with no code change.
- **Annexes:** land left, sea right (unchanged, LT-224 G4 holds). Two fixes so the screen agrees
  with the board: the side of a built annex comes from **its real band cell** (an "any" room on
  a west cell is drawn on the land side), and boxes are ordered **nearest cell first** (today:
  rooms.json order). Each side joins the tower at a door on the ground row: the 2D twin of
  LT-217's `door_toward` for the west and east paths.
- **Readability:** every text stays a text node (no text in the art); floor names sit on a dark
  caption band at the foot of their row, notes on a dim plate, annexes show a short name under
  the building. Nothing changes on the right (build list, People).

Images: `docs/design/LT-226/greybox-today.png` (today, 1280x720) and
`docs/design/LT-226/mock-proposal.png` (the proposal drawn over the same state: Sigil room and
Library built, one "+" floor, two locked floors, Shooting range and Lamp shed on land, Boathouse
on the sea side).

## 1. What exists today [R]

- `BaseScreen` (ui/base_screen.gd) is grey-box: `_make_tower` (144-178) draws ColorRects `Sea`,
  `Lamp`, `Wall`, `RockBand`, then one Button per floor row (`GroundRow`, `Floor1..n`) and a note
  Label right of each; `_refresh_annexes` / `_place_annexes` / `_annex_box` (347-400) rebuild one
  64x44 Button per built annex plus "+" per side under the `annexes` Control.
- Geometry (base 1200x675, window x1.0667): cut-away 0-860 x 48-675; tower x 330-530; floor rows
  56 px (5 rows with the fixture: floors_base 3 + 1 per beam level); ground row top 437; annex row
  499-543; info strip 567-627. The beam/oil strip (`LighthousePanel`, embedded) sits top left,
  12-312 x 40-~260.
- The board already shows a **painted** lighthouse (LT-243/LT-248, `assets/lighthouse/`, brushwork
  schema 2) and painted tower cards (`assets/buildings/<key>/`, `BuildingArt`, 160 px per cell).
  So the brushwork pipeline exists; it has never painted a side view or an interior.
- Screenshot recipe used here (not committed): a SceneTree script that loads `main.tscn` with
  `-- --mute --seed=7 --config-dir=<data + tests/fixtures/rooms_full.json as rooms.json +
  crew_rooms.json as crew.json>`, builds the rooms through `game.commands.build_room`, calls
  `game.open_base()`, waits 180 frames and saves the root viewport (`--resolution 1280x720`).
  The verify slice can reuse it for the acceptance shot.

## 2. Where the art comes from (decision 1)

| Option | What it is | Benefit | Risk |
|---|---|---|---|
| **A. Procedural in Godot** | `CutawayView._draw()`: sky/sea/rock, a tapered stone tower cut open, floor slabs, a stair line, boarded locked rows, a lantern; one generic shed for land annexes and a shed with a slipway for sea annexes | No art dependency; any floor count; LT-226 closes in one batch | Programmer-art; rooms look alike (identity only by name); thrown away when the paint arrives |
| **B. brushwork painting only** | The kit of §3 painted first; the code only places images | Matches the painted board; each room has its own look | Blocks LT-226 on ~15 images and owner reviews; a missing image means a hole on screen |
| **C. Hybrid (recommended)** | A's code with B's loader: a part with images draws them, a part without draws A | Ships now; the paint drops in file by file with no code change; same pattern as `BuildingArt` (no sprite.json = marker) | Two looks to keep in step (the procedural one must leave the same calm zones and anchors as §3); some code for a look that is later replaced |

The look is daylight, overcast (the base screen opens by day only, LT-223 §1): the lamp is unlit,
so no glow layer is needed for the shell; the palette is LT-213's `lovecraft-flat` (teal masses,
3-4 flat steps, amber rim on the left), seen straight from the side.

## 3. brushwork handoff (the kit, for C or B)

Painted at **2x the base-screen size** (sharp at 1280x720 and at the 1600x900 default window).
Coordinates below are art px; the code scales by 0.5 x the window factor.

| # | File | Canvas | What it shows | Points (sprite.json) |
|---|---|---|---|---|
| 1 | `assets/base/backdrop.png` | 1720 x 1070 (the cut-away between the header and the info strip, base 0-860 x 32-567) | overcast day sky; land rock on the left rising to the tower; the sea on the right from x 1060, with a low rock shelf for sea annexes; the foot line (where annexes stand) at y 1022; **no lighthouse**. Calm, low-detail zones: top left 0-640 x 0-460 (beam/oil strip) and the note column x 1084-1720, y 180-920 | `foot_y` |
| 2 | `assets/base/shell.png` | 480 x 960 | the lighthouse cut in half, front wall removed: tapered stone outer wall, the inside back wall (plain, no furniture, no floor slabs: the code draws slabs because the floor count varies), a stair line on the right inner wall, the ground floor with a **land door on the left** and a **sea door on the right**, the gallery, the unlit lantern room and roof | `foot` (bottom centre), `interior` [x0, y0, x1, y1] (the shaft the floors fill), `door_land`, `door_sea`, `lantern` |
| 3 | `assets/base/locked.png` | 376 x 104 | a boarded-up, dark floor (one row; scaled to the row) | none |
| 4 | `assets/rooms/<room id>/room.png`, one per floor room and built-in room (fixture: Keeper's quarters, Sigil room, Library, Watch gallery, Ritual chamber, Tillinghast's laboratory = 6) | 376 x 104 | the room's furniture only, transparent around it (the shell's back wall shows through); the **bottom 36 px low-detail** (the name caption sits there) | none |
| 5 | `assets/rooms/<room id>/<room id>.png` + `sprite.json`, one per annex (fixture: Boathouse, Gun yard = sea; Shooting range, Shrine, Powder store = land; Lamp shed, Observatory = any: 7) | 160 x 128 | the annex building, side view, standing on its foot; ≤ 128 px wide; a sea annex carries its own jetty or slipway reaching **right** into the water, a land annex its path stub reaching **toward the tower** is drawn by the code | LT-213 §8 contract as is: `px_per_cell` 160, `canvas`, `anchor` (foot, bottom centre). The same card can later stand on the annex's band cell on the board (LT-217 §9.2) |

Count with the fixture: 3 + 6 + 7 = 16 images. Rooms are data (rooms.json ships off), so keys are
room ids read from the config, never literals in `ui/` (G19's spirit; G19 itself scans relic,
tower and enemy ids only). Check in brushwork: the shell with rows split for 5 and for 7 floors;
the backdrop with the grey-box strip and notes laid over it (the mock is the reference).

The fixed tower height (owner, LT-217 Q2) is what makes one shell image work: the code divides
`interior` into ground + n rows (n = `RoomText.max_floors`), so 5 rows are about 56 base px and 7
about 44; `room.png` is scaled to the row with its aspect kept.

## 4. Annexes left and right (decision 2)

- **Side:** land (west) left of the tower, sea (east) right: the board's land path comes from the
  west and the sea path from the east (LT-211 §2), so the screen is the board seen from the south,
  like LT-217's `floor_i` windows on the south face. LT-224 G4 (`test_built_annexes_are_drawn_land_
  left_sea_right_and_any_balances`, control C4) keeps holding.
- **Fix 1, the real cell decides the side.** Today `_refresh_annexes` puts every "any" room on the
  side with fewer boxes, whatever cell it took. The snapshot already holds a built annex's cell
  (`snapshot.rooms[id]` is a `Vector2i`), and `RoomSystem.band_side(cell)` says its side. Use it;
  only a centre-column cell (side "") goes to the shorter side, which is what LT-223 §2 specified.
  Probe (seed 7, the fixture, every annex built): lamp_shed (24,7) land, observatory (25,9) sea,
  the rest on their own sides; G4's third assert (Lamp shed on land after Boathouse and Shooting
  range) still holds, because its cell is west.
- **Fix 2, nearest cell first.** Boxes go outward from the tower in grid steps from the lighthouse
  (ties: lower row, then column, `annex_cell`'s rule), so the box next to the tower is the annex
  next to the lighthouse on the board. Today it is rooms.json order.
- **Joining the tower:** a plank walk on the foot line from each side's boxes to `door_land` /
  `door_sea` (procedural: the tower's outline at the ground row). This is LT-217's `door_toward`
  for the west and east path cells, seen from the side. The "+" box is a dashed ghost shed at the
  end of its side.
- **Floors:** row k bottom-up = LT-217's `floor_k` (bottom-up on the board's south face), so a later
  "lit window per built room" on the board uses the same index.

## 5. Readability at 1280x720 (decision 3)

- Text never lives in the art: names, notes, "+", "[4]" stay Labels/Buttons (also what the tests
  read). Floor buttons become flat (no grey box); the name sits on a dark caption band (black at
  ~60 %) at the foot of the row, 15 px bold; the selected room gets a 2 px amber outline instead of
  today's modulate (a modulate would tint the painting too).
- Notes right of the tower sit on a dim plate (black ~45 %); the backdrop keeps that column calm.
- Annex names: today the 64 px box clips "Boathou", "Shooting". Show the first word under the
  building on a small dark band (12 px), full name on hover (as today). Four boxes fit per side (land
  boxes at x 260, 190, 120, 50; sea at 536-746): the fixture's worst case is 4 land with no "+"
  left (every land room built). The LAND / SEA tags move above the annex row (today LAND at x 12
  would sit under a fourth land box). A fifth box on a side would need narrower steps: out of
  scope with the fixture.
- The beam/oil strip keeps its own opaque panel top left; the art leaves that zone calm.
- Right side (build list, People) is untouched.
- Locked rows: boarded and darker, caption grey (`COLOR_LOCKED`); empty: bare floor with a large
  faint "+".

## 6. Edit map (code slice)

| Where | Change |
|---|---|
| new `ui/cutaway_view.gd` (`class_name CutawayView extends Control`, mouse ignore) | `_draw()`: backdrop, shell, slabs per row, room images or procedural vignettes per row, locked boards, annex cards or procedural sheds at each box's foot, walks to the doors. Fed by `set_layout(rows: Array, annexes: Array)` from BaseScreen (ids, row rects, box rects, selected), then `queue_redraw()`. Reads no sim, only what BaseScreen passes (G16) |
| new `ui/cutaway_art.gd` (`class_name CutawayArt`, RefCounted, cached like `BuildingArt.shared()`) | loads §3 items 1-4 (`assets/base/`, `assets/rooms/<id>/room.png`); annex cards via `BuildingArt.new("res://assets/rooms").card(id)` (scenes/board/building_art.gd:92 `_init(p_dir)`, :112 `card`, :145 `_load`, :188 `meta_error`: 160 px/cell contract reused as is). Missing files = null = procedural; a broken file = `push_error` + procedural |
| ui/base_screen.gd:79-95 `_ready` | add the `CutawayView` right after `Background` (under every button) |
| ui/base_screen.gd:144-178 `_make_tower` | drop the `Sea`/`Lamp`/`Wall`/`RockBand` ColorRects; take the shaft rect from `CutawayArt` (shell `interior` when painted, today's TOWER_X/TOWER_W/_row_h when not); keep `GroundRow`/`Floor%d`/`FloorNote%d` node names, texts and order (tests 260-344 read them); make the row buttons flat with the caption band; keep `TOWER_X`/`TOWER_W` constants (G4 test 576-577 reads them) |
| ui/base_screen.gd:305-344 `_refresh_floors` | after the texts, pass per-row state (room id / "+" / locked) to the view |
| ui/base_screen.gd:347-371 `_refresh_annexes` | side from the cell (§4 fix 1), order by steps (fix 2), then the view's annex list |
| ui/base_screen.gd:374-385 `_place_annexes` | unchanged placement math (dir -1 land, +1 sea: C4 swaps these); records box rects for the view |
| ui/base_screen.gd:388-400 `_annex_box` | flat button, text at the bottom (short name band); node names `Annex_<id>` / `AnnexPlus_<side>` kept (tests 102, 106) |
| ui/base_screen.gd:473-474 `_mark` | outline style override instead of `modulate` |
| sim/core/systems/room_system.gd:93 `band_side`; sim/core/simulation.gd:877 area; sim/view/sim_reader.gd:161 area | expose `band_side(cell)` to the UI as `SimReader.band_side` (one `_ask` line, the pattern of `room_slot`) so the rule is not copied into `ui/` |

Read for context, not changed: `RoomText.max_floors`, `RoomText.floor_opens_at`, `SidePanel.make_button`,
`UiStyle.theme`, `scenes/game.gd:145-149, 371-395` (open/close, board hidden while open).

Guards: G16 (presentation reads the snapshot and the reader, never sim state: the view gets data
from BaseScreen); G19 (no content id literal in `ui/`: room art keys come from config ids); the
sim/UI boundary of LT-223 §4 (no new command). No balance number changes; `tools/balance` and
`data/` are not touched.

Callers/references checked (grep; g-mesh does not index GDScript): `TOWER_X`, `TOWER_W`,
`ANNEX_SIZE`, `annexes`, `floor_buttons`, `floor_notes`, `ground_button`, `_place_annexes`,
`_refresh_annexes`, `_annex_box` are used only in ui/base_screen.gd and tests/base_screen_test.gd
(lines 102, 106, 263-344, 406, 576-577); `BaseScreen` is created and driven only by
scenes/game.gd (60, 145-149, 174-175, 226, 365-395).

Tests for the tests slice (sketch): side from the cell for an "any" room on a sea cell; nearest
cell first after a sell frees a near cell; with no `assets/base/` the view draws (procedural) and
with a test kit dir it loads it; a broken sprite.json falls back with an error. Acceptance: the
§1 recipe with `--rooms=boathouse,...`, Boathouse right of the tower.

## 7. Owner questions

**Q1. Where does the lighthouse picture on the base screen come from now?**
The base screen (where you build rooms by day) shows the lighthouse as grey boxes today. It needs a
real picture: the tower cut open with its floors, the rock, the sea, and small buildings (annexes)
beside it.
- **(a) Draw it in code now, swap in a painting later (Recommended).** The game draws a simple
  picture itself (a stone tower cut open, wooden floors, boarded-up locked floors, a shed for each
  annex, a boathouse with a slipway on the sea side), like the mock. When brushwork paintings are
  ready they replace it file by file, no new code. Benefit: done in this batch, nothing blocks.
  Risk: the drawn version is plain, rooms look alike, and the effort is replaced later.
- **(b) Wait for the brushwork paintings.** About 16 images (background, tower, one per room) are
  painted first; the task closes after. Benefit: one look, matches the painted lighthouse on the
  map. Risk: the task waits on painting and your reviews of 16 images.
- **(c) Code drawing only, no painting planned.** Benefit: cheapest. Risk: the base screen stays
  plainer than the painted map.

**Q2. Should every room have its own picture?**
In the painting, each built room can show its own interior (books in the Library, a glowing sign
in the Sigil room) and each annex its own building (a boathouse, a firing range).
- **(a) Own picture per room (Recommended).** 13 rooms with the test table (6 floors incl. the
  keeper's, 7 annexes). Benefit: you see what you built at a glance. Risk: more painting; every new
  room in rooms.json needs a picture (until then it shows the plain drawn look).
- **(b) Own building per annex, one shared interior for floors.** 7 annex pictures + 1 floor.
  Benefit: half the painting. Risk: floors look the same, only the name tells them apart.
- **(c) One shared look for all.** Benefit: least work. Risk: the screen reads like a list.

**Q3. How do room names sit on the picture?**
Each floor is clickable and shows the room's name.
- **(a) A thin dark band with the name at the bottom of each floor (Recommended).** The room
  picture shows above it. Benefit: picture visible, name always readable. Risk: covers the lower
  third of the painting.
- **(b) Keep today's grey button over the whole floor.** Benefit: most readable, no change. Risk:
  hides almost all of the picture.
- **(c) Name only on hover.** Benefit: the cleanest picture. Risk: you must hover to read; floors
  that look alike become guesswork.

Design decisions taken here (not owner questions): annex side from its real cell and nearest-first
order (§4), daylight look (§2), text never painted (§5).

## 8. Owner decisions (2026-12-18)

- Q1: "Ждать картины brushwork" (option b). The cut-away is painted in brushwork first; no
  procedural look is coded. The edit map in §6 drops the procedural drawing in `CutawayView`
  (the loader stays); the code slice runs after the kit of §3 lands.
- Q2: "Своя у каждой (Recommended)": one `room.png` per floor room and one card per annex (§3 rows 4-5).
- Q3: "Тёмная полоса внизу (Recommended)": the name caption band at the foot of each row; the
  bottom 36 px of every `room.png` stays low-detail.
- Batch: "Вынести из батча, задача в brushwork (Recommended)". LT-226 leaves release 0.33.0 and
  waits for a brushwork task that paints the §3 kit.
