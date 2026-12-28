# LT-291: the three houses on the battle board (design, S1 2026-12-28)

## Outcome (2026-12-28): declined

The owner looked at the mock pictures and declined the three board houses. Verbatim:
"Оставь как есть сейчас, миниатюра норм, а морской домик вообще не вписывается на карту";
"не перерисовываем"; "пусть горят окна оригинальных  домиков"; on clicks: "Выбирает маяк (Recommended)".

What stays exactly as it is: today's lighthouse picture with its two side buildings, their lit
windows at night, and the click that selects the lighthouse. No BoardHouses, no new art.
What goes: only the dead annex card code that LT-290 left behind (§2.9: BandAnnexes, its test and
fixtures, `BuildingArt.rooms()`, `Board3D.annexes` / `rooms_source`). The rest of this note is
the record of the rejected design.

Owner decision before this note: "Те же три дома (Recommended)": the board shows the same three
houses as the lighthouse screen (big house, lean-to, water hut) beside the lighthouse.
Read at 12e38d9 (release-0.38.0 with LT-226 and LT-290). Inputs: `LT-290-free-building.md` §2,
§5, §14; `LT-226-cutaway-art.md` §3.2, §4; `LT-257-annexes-on-board.md` (the code this replaces).
View-only: no sim, balance, golden or replay change.

## 0. Short answer

- **Three billboard cards in the 3D board** (the painted lighthouse's own technique), one per
  house, standing **one hex row behind the lighthouse** on its rock band: big house west of the
  tower, lean-to east of it, water hut further east. The tower stands in front of the houses'
  inner ends, as on the lighthouse screen.
- **The board lighthouse card loses its painted side buildings** (a teal gabled house and a flat
  annex are part of `assets/lighthouse/lighthouse.png` today); otherwise the board would show five
  buildings. A tower-only copy of the card is cut by script.
- **Pictures by script, no generator run:** the lighthouse-screen houses are cut-away interiors;
  a Pillow script closes each open front with plank wall taken from the same picture's gable,
  and puts one window per room slot. Feasible and checked: `art_closed_fronts.png` (§10).
- **Cells:** measured in the game (4 camera views, day): **0 tower places and 0 path cells newly
  hidden**; only band rock and the lighthouse's own cells are covered. One path cell (west of the
  lighthouse) gets back the 11% the old side building hid.
- **States (recommended, Q1):** every house always shown; a house whose places the beam has not
  opened is boarded up; an open house shows **one window per room place, lit for a built room**
  (warm pane by day, glow at night, Q2). Rooms off or a map without a rock band: no houses.
- **Code:** `BandAnnexes` (its tests, its fixture art, `BuildingArt.rooms()`) is removed;
  a new `BoardHouses` takes its place in `Board3D`. Cost: 3 draw calls, about 200 KB of lossless
  PNG in the web pack, about 1.5 MB of texture memory.
- **Owner questions (§9):** Q1 when a house appears, Q2 how built rooms show, Q3 what a click on
  a house does.

## 1. What exists [R]

- **Room data (LT-290):** `snapshot.rooms` is room id -> slot id; `snapshot.slots_open` lists the
  open slots; the slot groups come from `data/rooms.json` `slots` (`RoomsConfig.Slot.group`):
  `big_house` (big_1..big_4, beam L1), `lean_to` (lean_1, lean_2, lean_attic, beam L2),
  `water_hut` (hut, beam L1, sea), plus `tower` and `cellars` (not houses). With rooms off
  `GameConfig.rooms` is null and `snapshot.rooms` is empty.
- **Who uses the annex code** (grep; g-mesh indexes only Python here):
  `scenes/board/band_annexes.gd` (class `BandAnnexes`), created in `Board3D._ready`
  (`board_3d.gd:140-141`), fed by `Board3D._sync_annexes` (`:177-180`) from `rooms_source`
  (set in `game.gd:227`), lit by `Lighting._apply_night` (`lighting.gd:212`).
  `BuildingArt.ROOM_DIR` / `rooms()` (`building_art.gd:23-24, 28, 135, 168-172`; no
  `assets/rooms/` folder exists) is read only by BandAnnexes and `building_art_test.gd:466`.
  Tests: `tests/band_annexes_test.gd` (24 tests) with `tests/fixtures/room_art/` (fx_a, fx_b).
  Comments only: `lighthouse_3d.gd:142`, `painted_lighthouse_test.gd:161`, `bot_rooms_test.gd:39`.
  `annex_cell` / `band_side` are gone since LT-290 (no reference left).
- **Today's board:** since LT-290 no Vector2i reaches `show_rooms`, so BandAnnexes stays hidden
  and the board shows the lighthouse card alone. That card (334 x 396 art px at 160 px per cell,
  2.09 x 2.48 cells, anchor (164, 394)) already paints a gabled teal house west of the tower and
  a flat annex east of it, with lit windows in its night layer.
- **Map:** one shipped map (`data/map.json` = `maps/spit_01`, v3, hex, two fronts). Lighthouse
  cells (grid coords; the map.json text column is x + floor(y/2)) (25,7) (24,8) (25,8) (24,9),
  centre (29.0, 7.51). The rock band (22 cells, kind ROCK, never buildable) and the 4 path cells
  (22,8) (23,8) (26,8) (27,8) are fixed by `LighthouseFootprint.of`, so their shape relative to
  the lighthouse is the same on every v3 map. Band rock stands at 0.62, buildable cells round it
  at 0.44-0.52. Cells next to the band: buildable (24,5) (27,4) (28,4) (28,5) (28,6) north,
  (21,7) (22,7) west, (29,7) east; the land route comes in along row 8 from the west, the sea
  route along row 8 from the east. `maps/small_s1`, `maps/two_front_s1` (lab only) are v2: no
  band, no footprint.
- **Camera:** about 26.8 px per cell at fit (the lighthouse card is 56 x 67 px), 67 px at max
  zoom. By day the side panel covers the board right of x 956: on the land side the lighthouse
  stands at the panel edge and anything east of it is under the panel; on the sea side the
  lighthouse stands at the left edge and the east is open. At night the panel hides.
- **Draw order:** 3D objects (lighthouse, town houses, water sheet) sort by depth; every 2D
  figure (enemies, towers, posts, crew, effects) draws over the whole 3D view; ground layers
  (route line, range and beam light, flood outline) are in the ground texture, under all 3D.
- **Clicks:** `Board.tower_at_screen` (`board.gd:265-295`) tries tower cards, barricades, then
  `Lighthouse3D.picks` (opaque card pixels through `pick_mask()` from `ART_BODY`, or the
  plinth); else `BoardView.cell_at_screen`. The board has no hover highlight.

## 2. Decisions

### 2.1 Layer and technique

Each house is a camera-facing quad in `Board3D` (unshaded, `BILLBOARD_ENABLED`, linear
mipmaps, alpha scissor 0.5 so it writes depth), exactly as BandAnnexes drew a room card and as
the lighthouse card is drawn; plus a night quad (additive, depth-tested, `render_priority` 1) for
lit windows. Reason: the tower must hide the houses' inner ends (true depth), which only the 3D
view can do; this material already exists twice, so no new shader pipeline is compiled.

### 2.2 Where each house stands (shipped map)

Foot point = lighthouse centre + offset (cells), height = `view.cell_h` of the cell under the
foot (0.62, band rock). All three stand one hex row (0.866) north of the lighthouse centre.

| House | Offset (x, z) | Foot cell | Width spans x | Size (cells) | On screen, fit / max zoom |
|---|---|---|---|---|---|
| Big house | (-0.96, -0.866) | (24,7) band | 27.28-28.80: (23,7), (24,7), behind the tower | 1.51 x 1.11 | 41 x 30 / 101 x 74 px |
| Lean-to | (+0.56, -0.866) | (26,7) band | 29.20-29.93: (26,7), behind the tower | 0.73 x 1.09 | 20 x 29 / 49 x 73 px |
| Water hut | (+1.60, -0.866) | (27,7) band | 30.16-31.04: (26,7), (27,7) | 0.89 x 0.95 | 24 x 25 / 59 x 64 px |

Sizes keep the lighthouse screen's proportions (house height / tower height there: big house
0.46, lean-to 0.45, hut 0.39). The offsets live in the art layout file (§4), not in code,
because they follow the pictures' widths (the big house's east end and the lean-to's west end
tuck behind the tower). The water hut stands on stilts on rock beside the sea route's last
channel cells; it shows best on the sea side (the land-side day view has it under the panel).

**Rejected:** houses in front (row 10, south of the lighthouse): measured, they cover 29% of
path cell (23,8) and 11% of (26,8), because an upright picture covers the ground north of its
foot. Houses at 75% size behind: also clean, but smaller than the screen's proportions for no
gain.

### 2.3 What gets hidden (measured)

Probe: the game at 1280x720, day, renders "no lighthouse card, no houses", "today's card" and
"tower card + houses" in four views (land fit, sea fit, land max zoom, sea max zoom); every
changed pixel is mapped to the cell the board would pick there (`cell_at_screen`). Worst view per
cell:

| Cell | Kind | Hidden today | Hidden with houses |
|---|---|---|---|
| (23,8) | path | 11% | **0%** |
| any buildable cell | buildable | - | **0% newly hidden** (24,5) (27,4) (28,4) (28,5) (28,6) all unchanged |
| (24,6) (25,6) (26,6) (27,6) | band rock | 0-43% | 52-94% |
| (24,7) (26,7) (23,7) (27,7) | band rock | 0-85% | 6-44% |
| (25,5) (26,5) | band rock | 18-38% | 24-38% |
| (25,7) (24,8) (25,8) | lighthouse | 19-83% | 4-50% |

So no tower place, path cell or click target is lost or hidden. Earlier probe layouts showed
where the margin is: the hut 0.35 cell further east hides 20% of buildable (28,6); a 25% bigger
hut hides (28,5). The test of §6 item 7 pins the shipped layout.

### 2.4 States

Per house group, from `RoomsConfig` slots of that group, `snapshot.slots_open` and the slots that
hold a room in `snapshot.rooms`:

| State | When | Picture |
|---|---|---|
| none | rooms off (`snapshot.rooms` empty), the map has no band, or no art for the group | not drawn |
| closed | no slot of the group is open | `closed.png`: windows boarded with two planks |
| open | some slot is open | `body.png`: dark glass in every window |
| room built | a slot of the group holds a room | its window from `lit.png` (warm pane) by day, from `glow.png` at night |

- With the shipped data on day 1: big house open (4 dark windows), lean-to boarded (opens at
  beam L2), water hut open. Recommended "always shown" is Q1; per-room windows is Q2.
- Window order per house is data (the layout file lists slot ids, §4): big house lower left
  big_1, lower right big_2, upper left big_3, upper right big_4; lean-to ground lean_1, upper
  lean_2, gable window lean_attic; hut one window, hut. A slot the file does not list just has
  no window (a modded rooms.json still draws, with fewer hints).
- Build, same-day sale, beam level: the next snapshot changes the state; the house's textures
  are recomposed (§2.6). No animation.

### 2.5 The lighthouse card

`Lighthouse3D.ART_BODY` / `ART_GLOW` point to `lighthouse-tower.png` / `lighthouse-tower-glow.png`:
the same canvas (334 x 396, so `sprite.json`, the anchor and every apex/lantern number stay),
everything outside the tower cleared by the art script (tower edges x 129-197 at y 228, widening
to 121-203 at the foot; above y 236 the card is only the tower and lantern). The pick mask
follows (it reads `ART_BODY`), so the old side buildings' pixels stop picking the lighthouse;
houses pick instead (Q3). The brushwork files stay as they are (sources).

Reason: the painted side buildings are a second, different big house and annex; keeping them
next to the three houses would show five buildings and overlap the big house. Kept-wings
alternative (only the hut added) mocked as `alt_keep_wings_*`: smaller change, but two of the
three houses never show their state and the board would not match the lighthouse screen.

### 2.6 Rendering, day and night

- Per house: one card node (body quad + night quad), so 3 draw calls by day, 6 at night with lit
  rooms (the night quad is hidden by day, as BandAnnexes did).
- Composition on state change only (CPU, `Image.blend_rect_mask`): start from `closed` or `body`;
  for each lit slot blend `lit` through that window's mask (built once from `windows.png`, value
  40 x (index + 1)); the night image is `glow` through the lit windows' masks. `generate_mipmaps`,
  then `ImageTexture.update`. About 85k pixels in all; no work on a still frame (one dictionary
  compare, as BandAnnexes).
- Light: `set_light(amb, night)` from `Lighting._apply_night` (replaces the annex line): card
  albedo = ambient, night quad alpha = night. No sanity tint of their own (the screen-wide sanity
  effect covers them), no madness grade (enemies only).
- Looks at real size (mocks, §10): by day at fit the houses are small brown shapes beside the
  teal tower (41 x 30 px big house), windows about 5 px; at night lit windows read as warm dots,
  an empty house stays dark. At max zoom the planks, windows and boards are clear.
- Beam: the cone is above the houses (lantern about 2.6 cells up, house tops at most 1.73); its ground
  light is in the ground texture, under them, as under the lighthouse.
- Range circles and the route line on covered band cells are drawn under the houses, as under
  the lighthouse today; no range or route crosses a covered buildable or path cell (§2.3).
- Enemies, towers, crew, flyers and sea units (on the east channel, row 8, in front of the hut)
  draw over the houses, as over the lighthouse.
- Flood: the band is never flooded (no path), so the houses never stand in water.

### 2.7 Clicks and hover

Recommended (Q3 A): an opaque house pixel picks the lighthouse, as the side buildings did
today. `BoardHouses.picks(proj, p)` mirrors `Lighthouse3D.card_opaque_at` (ray hit on the card's
billboard plane, art pixel through a BitMap of `body.png` alpha >= 0.25). `Board.tower_at_screen`
tries it after the lighthouse, at the depth of the lighthouse centre. Safe because a house covers
no buildable or path cell (§2.3), so no tower place loses its click. No hover change (the board
has none).

### 2.8 Rooms off, other maps

- Rooms off (golden runs, `rooms.json` disabled or absent): `snapshot.rooms` is empty -> no
  houses; the board shows the tower-only card. Golden digests are untouched (view only).
- Square maps (v1) and hex maps without a band (v2 lab maps): no houses (the offsets are only
  known to be safe next to a v3 footprint). Hex v2 maps keep the tower-only lighthouse card.

### 2.9 What happens to the annex code

Removed: `scenes/board/band_annexes.gd` (+ `.uid`), `tests/band_annexes_test.gd`,
`tests/fixtures/room_art/`, `BuildingArt.ROOM_DIR`, `_rooms`, `rooms()` and their comment lines,
the `BuildingArt.rooms()` entry of `building_art_test.gd:466`, `Board3D.annexes`,
`rooms_source`, `_sync_annexes`. Reason: no room card exists or is planned (rooms are drawn on
the lighthouse screen; the board shows houses, keyed by slot group), and the Vector2i cell path
is dead since LT-290. Kept and reused: the card material recipe, `rebuilds` as a test hook, the
"no sim read / no id literal" source checks. `LT-257-annexes-on-board.md` gets one line at the
top: "Superseded by LT-291 (board houses)".

### 2.10 Cost

- Draw calls +3 (day) / up to +6 (night) while rooms are on; BandAnnexes, hidden since LT-290, drew none.
- Files: 15 house PNGs + 1 layout JSON + 2 tower-only PNGs, about 200 KB with `optimize`
  (body 19-41 KB, closed 19-41 KB, lit about the same as body, glow 2-8 KB, windows < 1 KB each);
  lossless import like `assets/lighthouse/` (`compress/mode=0`, mipmaps, `fix_alpha_border`,
  `detect_3d/compress_to=0`). Texture memory about 1.5 MB with mipmaps (plus the CPU copies kept
  for composition, about 1 MB).
- Startup: no new shader (StandardMaterial3D variants already used by the lighthouse card).

## 3. Mock pictures (not committed)

Real board, Godot 4.7.2, 1280x720, `--mute`, houses added as 3D cards by a probe:
`rec_land_day_fit`, `rec_sea_day_fit`, `rec_land_night_fit`, `rec_sea_night_fit`,
`rec_day_zoom`, `rec_night_zoom` (recommended: two rooms built in the big house, lean-to closed,
Boathouse in the hut); `today_day_zoom`, `today_night_zoom` (today's board);
`q1a_day1_*`, `q1b_day1_day_zoom`, `q1c_day1_day_zoom` (Q1 on day 1); `q2b_all_windows_night_zoom`
(Q2 B); `alt_keep_wings_*` (§2.5 rejected); `art_closed_fronts` (the script's pictures, open and
closed, and the tower-only card). The pictures go to the owner with the slice report.

## 4. Art

New script `tools/art/make_board_houses.py` (Pillow pinned 13.0.0 like `import_base_screen.py`,
deterministic bytes, `--check` mode comparing against the committed files). Inputs, all in the
repo: `assets/base/house_big.png` (685 x 500), `house_lean.png` (335 x 496), `hut.png`
(398 x 426), `assets/lighthouse/lighthouse.png`, `lighthouse-glow.png`. Steps per house:

1. Fill each open room (the big house's two floors, the lean-to's two floors, the hut's room)
   with a tile cut from the same picture's own plank wall (big house and lean-to: a strip of the
   gable under the roof; hut: its back wall), keeping the floor beams, corner posts and walls.
2. Paste one window per slot: the big house's gable window, scaled 1.5 (1.25 on the hut), at
   each room's centre; the lean-to's existing gable window is its attic slot.
3. Write `body` (dark glass), `lit` (glass tinted 65% towards warm (236, 178, 92)), `closed`
   (two planks across every window), `glow` (glass pixels (255, 196, 110) plus a 10 px blur
   halo), `windows` (8-bit index mask, nearest), scaled with LANCZOS on premultiplied alpha to
   the board height: big house 177 px, lean-to 174, hut 152 (160 px per cell).
4. Write `assets/board_houses/houses.json`:
   `{"version": 1, "px_per_cell": 160, "houses": {"big_house": {"canvas": [242, 177],
   "anchor": [121, 175], "offset": [-0.96, -0.866], "windows": ["big_3", "big_4", "big_1",
   "big_2"]}, "lean_to": {..., "offset": [0.56, -0.866], "windows": ["lean_2", "lean_1",
   "lean_attic"]}, "water_hut": {..., "offset": [1.6, -0.866], "windows": ["hut"]}}}`
   (keys are rooms.json slot groups; window k has mask value 40 x (k + 1)).
5. Cut the tower-only lighthouse card and night layer (§2.5).

Output: `assets/board_houses/<group>/{body,lit,closed,glow,windows}.png` (+ `.import`),
`assets/board_houses/houses.json`, `assets/lighthouse/lighthouse-tower.png`,
`lighthouse-tower-glow.png` (+ `.import`). The design probe's version of steps 1-5 (on the larger
BRU-165 exports) made `art_closed_fronts`; the slice rescales the rectangles to `assets/base/`.

## 5. Edit map

| File | Function / lines | Change |
|---|---|---|
| tools/art/make_board_houses.py (new) | whole file | §4 |
| assets/board_houses/** , assets/lighthouse/lighthouse-tower*.png (new) | generated | §4 |
| scenes/board/board_houses.gd (new) | `class_name BoardHouses extends Node3D`: `const LAYOUT := "res://assets/board_houses/houses.json"`, `var layout` (tests swap), `var rebuilds`, `static func state_of(slots: Dictionary, rooms: Dictionary, slots_open: PackedStringArray) -> Dictionary` (group -> {open: bool, lit: PackedStringArray}; {} when `rooms` is empty), `show_houses(state, view)`, `set_light(amb, night)`, `picks(proj, p) -> bool`, `foot_of(group) -> Vector3`, `_build()`, `_compose(group)`, `_card_node(...)` | §2.1-2.8 |
| scenes/board/band_annexes.gd (+ .uid) | whole file | delete |
| scenes/board/board_3d.gd | comment 18-19; vars 42-45 (`annexes`, `rooms_source` -> `houses: BoardHouses`, `houses_source := Callable()`); `_ready` 140-141; `_process` 160; `_sync_annexes` 177-180 -> `_sync_houses` | `houses.show_houses(houses_source.call() if valid else {}, view)` |
| scenes/game.gd | 227 | `board_3d.houses_source = func() -> Dictionary: return BoardHouses.state_of(reader.config.rooms.slots, snapshot.rooms, snapshot.slots_open) if snapshot != null and reader.config.rooms != null else {}` |
| scenes/lighting.gd | `_apply_night` 212 | `game.board_3d.houses.set_light(amb, night)  # LT-291` |
| scenes/board/lighthouse_3d.gd | 29-30, comment 142 | `ART_BODY` / `ART_GLOW` -> tower-only files; "an annex" -> "a house" |
| scenes/board.gd | `tower_at_screen` 286-294 | after the lighthouse test: `or game.board_3d.houses.picks(view.proj, p)` picks the lighthouse (Q3 A; Q3 B/C change only this site) |
| scenes/board/building_art.gd | 23-24, 28, 135, 138-139 comment, 167-172 | drop `ROOM_DIR`, `_rooms`, `rooms()` and the annex comments |
| tests/band_annexes_test.gd, tests/fixtures/room_art/ | whole | delete |
| tests/building_art_test.gd | 466 | `[BuildingArt.enemies()]` only |
| tests/painted_lighthouse_test.gd | comment 161; `_check_neighbours` 370-395 | "annex" -> "house"; exclude points covered by a house's opaque pixels (they pick the lighthouse now), keep "more than 8 samples" by replacing a neighbour the houses cover with a band cell they do not (e.g. (24,7) -> (22,9)) |
| tests/board_houses_test.gd (new) | | §6 |
| docs/design/LT-257-annexes-on-board.md | line 1 | add "Superseded by LT-291" |

Not touched: the sim, `entity_layer.gd`, `town_houses.gd`, `ui/` (the lighthouse screen),
`data/`, golden fixtures, the bot and lab.

Touched suites to run: board_houses_test, painted_lighthouse_test, lighthouse_art_schema_test,
building_art_test, lighting_test, board_3d_terrace_test, plus sim_boundary_test and
architecture_guard_test (G16, G17, G19).

## 6. Tests to pin (`tests/board_houses_test.gd` unless named)

1. `state_of`: a group is open when any of its slots is in `slots_open`, closed otherwise; `lit`
   lists exactly the group's slots holding a room; `{}` when `rooms` is empty (rooms off).
2. One card per group with art on a v3 map; none on a square map, none on a hex map without a
   band; groups without art (tower, cellars) draw nothing; empty state hides the node.
3. Foot = lighthouse centre + the layout offset, y = `cell_h` of the foot cell; a new map moves
   it (rebuild).
4. Closed group uses the closed picture; open group the body; a lit slot's window centre pixel
   equals `lit` by day and its night image equals `glow` there; an unlit window stays dark; the
   window order comes from the layout file (swap two entries in a fixture layout, the other
   window lights).
5. Same state, same map: no rebuild and no recomposition on still frames (`rebuilds`); a sale
   the same day clears its window; beam L2 opens the lean-to.
6. `set_light`: albedo = ambient, night quad alpha = night and hidden by day; reapplied after a
   rebuild.
7. **No buildable or path cell under a house** on the shipped map: sample every 4th opaque pixel
   of each house card, map it to screen through the billboard plane at fit and max zoom on both
   fronts, `cell_at_screen` there is band rock or a lighthouse cell (headless, no render).
8. Picks: an opaque house pixel makes `Board.tower_at_screen` return the lighthouse; a
   transparent pixel beside it returns the cell (Game-level).
9. Lighthouse card (`lighthouse_art_schema_test` / `painted_lighthouse_test`): `ART_BODY` is the
   tower-only picture at the canvas size; the pick mask is clear at an old side-building pixel
   ((40, 330)) and set on the tower ((164, 300)).
10. Layout data: every window id is a slot of its group in `data/rooms.json`; every slot of the
    three house groups has exactly one window; canvas and anchor match the PNG sizes.
11. Source checks: no room, slot or group id literal in `board_houses.gd`; no `Simulation`,
    `SimState`, `state.`, `SimCommand` in it.
12. `make_board_houses.py --check` passes on the committed files (run by the slice, recorded).

No test waits on frames or timers (Board3D._process(0) by hand, as the annex tests did), so no
5x repeats.

## 7. Control reverts (verify reverts code, the named test must fail)

1. `state_of` ignores `slots_open` (every group open) -> test 1 / 4 (closed picture).
2. Window order reversed in `_compose` (index from the end) -> test 4 (order).
3. Foot at the lighthouse centre, offset ignored -> tests 3 and 7.
4. `ART_BODY` back to `lighthouse.png` -> test 9.
5. The band check dropped (houses on every hex map) -> test 2.
6. The houses' pick line removed from `tower_at_screen` -> test 8.
7. `_build` no longer re-applies the light -> test 6.
8. `state_of` returns houses when `rooms` is empty -> test 1 (rooms off).

## 8. Risks

- **Style:** the brown plank houses (lighthouse screen style) sit next to the flat teal tower;
  at fit they read as small warm shapes. Mitigation: the owner judges the mocks; tint is a
  script parameter.
- **Other v3 maps:** the band is fixed by rule, but the cells behind it are not; a future map
  with a raised cell or a different elevation north of the band could change what is hidden.
  Test 7 pins the shipped map; the map checker could run the same sampling later.
- **Picks:** houses taking clicks changes `painted_lighthouse_test`'s neighbour samples (§5); a
  wrong sample choice gives a false failure, not a game bug.
- **Land-side day view:** lean-to and hut sit at or under the side panel edge; the player sees
  them on the sea side and at night. Not changed here (camera clamp, LT-257 noted the same).
- **Script art quality:** tiled planks repeat every tile width; at board size (at most 101 px
  wide at max zoom) the repeat is not visible in the mocks.

## 9. Owner questions

### Q1. When does a house appear on the board?

On the lighthouse screen all three houses are always drawn; a house the beam has not opened yet
is boarded up with a padlock. On the board the question is whether a house is there from the
start. Pictures: `q1a_day1_day_zoom`, `q1b_day1_day_zoom`, `q1c_day1_day_zoom` (day 1).

- **A. Always, boarded up while closed (Recommended).** Day 1: big house and water hut with dark
  windows, the lean-to with planks over its windows; it opens when the beam reaches level 2.
  Benefit: the board matches the lighthouse screen and the lighthouse never looks bare. Risk: a
  boarded house means little to a player who has not opened the lighthouse screen.
- **B. When the beam opens it.** Day 1: big house and hut; the lean-to appears with beam L2.
  Benefit: a visible reward for the beam upgrade. Risk: the board and the lighthouse screen
  differ; the board changes shape mid-run.
- **C. When the first room is built in it.** Day 1: the tower alone; a house appears with its
  first room. Benefit: every house on the board means "I built something here". Risk: the first
  days show a bare tower (the old side buildings are gone), and an emptied house (sold the same
  day) vanishes again.

### Q2. Should the board show which rooms are built?

Each house place on the lighthouse screen holds one room (big house 4, lean-to 3, hut 1).
Pictures: `rec_night_zoom` (A), `q2b_all_windows_night_zoom` (B).

- **A. One window per room place, lit when a room stands there (Recommended).** By day the pane
  is warm yellow, at night it glows; an empty place has dark glass. Example: Library and Shrine
  in the big house -> two of its four windows lit. Benefit: the board tells at a glance how many
  rooms each house holds. Risk: windows are about 5 px at the normal zoom, so by day the
  difference is subtle.
- **B. No per-room sign.** Every window of an open house lights at night, like the town's
  houses. Benefit: simplest and always lively at night. Risk: the houses say nothing about what
  the player built.

### Q3. What happens when the player clicks a house?

Today a click on the lighthouse's painted side buildings selects the lighthouse (beam upgrade
and oil in the side panel). Those side buildings are replaced by the three houses.

- **A. Selects the lighthouse, as the side buildings did (Recommended).** Benefit: nothing
  changes for the player; houses cover no tower place, so no cell loses its click. Risk: none
  found beyond a test update.
- **B. Opens the lighthouse screen (the rooms).** Benefit: a short way to the rooms from the
  board. Risk: a new shortcut a player may hit by accident while aiming at the tower; one more
  input path to test.
- **C. Nothing (acts as a click on the rock behind).** Benefit: no click code. Risk: the place
  where the side buildings used to select the lighthouse goes dead.
