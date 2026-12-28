# LT-226: the painted base screen (design; S1 2026-12-18, S10 2026-12-28)

Task: LT-211 §11 task 8. Acceptance: a screenshot of the base screen drawn with the painted kit and
a built Boathouse in the water hut, every function of today's grey-box screen still there.
S1 read `release-0.33.0`; S10 (this rewrite of §0, §3-§7) reads `release-0.38.0` `826d439`, after
the kit landed (BRU-165, `docs/art/lighthouse-screen/`, accepted by the owner 2026-12-28).

Sources: `docs/art/lighthouse-screen/kit-spec.md` (approved 2026-12-27; supersedes S1's §3),
`README.md`, `export.py`, `room_items.json`, `mocks/final11.py`; LT-211 §2, §7; LT-223 §2;
`ui/base_screen.gd`; `scenes/game.gd`; `data/rooms.json`; `sim/core/systems/room_system.gd`;
`tests/base_screen_test.gd`, `tests/architecture_guard_test.gd` (G6c, G17, G19).

Owner order (fixed): 1) LT-226, the painted screen with **today's room rules**; 2) LT-290, free
building (any room in any of the 17 slots); 3) LT-292, buyers (smugglers, Yith, messenger). So here
the rift is the closed crack, the grotto is empty, no visitors, no slot picking, no sim change.

## 0. Short answer

- **Art:** the BRU-165 kit as it is: separate layers (sky, sea, cliff, grotto, houses, hut, rift
  crack, tower closed / cut), room furniture per room (whole picture, cut items, person), padlock,
  boards, "+". Imported by one script into `assets/base/`, scaled to **2 px per screen px** (sky
  1.25): 3.4 Mpx, 13.5 MB in memory (18 MB with mipmaps) instead of 74 MB, about 1.6 MB of download.
- **Data:** one `assets/base/screen.json` (art layout, not game rules), made by the script from the
  kit, read and checked by a new `BaseArt`; slot geometry is keyed by slot id, so LT-290 reuses it.
- **Rooms under today's rules (§4):** Keeper's quarters on the tower's ground floor, floor rooms in
  tower floors 2-6 as today's rows (Watch gallery on the top open floor), every land / "any" annex in
  the two houses in build order, the sea room in the water hut. Cellars, the upper lean-to floor and
  the attic are never reached today. The second sea room is owner question Q4.
- **Screen (§5):** the painting fills x 0-930 (screen px at 1280x720) under the HUD; the right panel
  keeps BUILD over PEOPLE from x 930; the beam/oil strip stays top left on its own plate; the info
  strip with Sell stays at the bottom. Floor effect notes move to tooltips (Q6).
- **Render check (§3.6):** slot geometry in `screen.json` is right; its furniture rules are
  incomplete (people, tints, tower cut, marks). With the 8 additions listed there, a render from
  `export/` alone matches the three accepted mocks to a mean pixel difference of 0.5 / 255.

Pictures: `docs/design/LT-226/greybox-today.png` (today), `docs/design/LT-226/painted-proposal.png`
(the proposal, 1280x720, day 6 at beam L2: Sigil room, Library, Tillinghast's laboratory, one "+"
floor, one locked floor; Shooting range, Lamp shed, Powder store in the houses; Boathouse with its
harpooner in the hut; Library selected), `docs/design/LT-226/painted-second-sea-room.png` (Q4 (a)).

## 1. What exists today [R]

- `BaseScreen` (`ui/base_screen.gd`) is grey-box: `_make_tower` (145-179) draws ColorRects `Sea`,
  `Lamp`, `Wall`, `RockBand`, one Button per floor row (`GroundRow`, `Floor1..5`) with a note Label
  right of it; `_refresh_annexes` / `_place_annexes` / `_annex_box` (370-423) rebuild a 64x44 Button
  per built annex plus a "+" per side under the `annexes` Control. Base 1200x675, window x1.0667 at
  1280x720; cut-away 0-860, right panel 860-1200 (BUILD 32-360, PEOPLE below); info strip the last
  60 px; the beam/oil strip (`LighthousePanel`, embedded) at 12-312 x 40-~260.
- `BaseScreen` exists only with rooms on; `scenes/game.gd:145-149` makes it once at start (hidden),
  `open_base` / `close_base` (372-383) show and hide it; the board is hidden while it is open.
- Painted art today: `assets/lighthouse/` (lossless, mipmapped, `.import` committed),
  `assets/buildings/` and `assets/enemies/` through `BuildingArt` (scenes/board; `.import` ignored,
  mipmaps made at load). `assets/rooms/<id>/` is already reserved by LT-257 for the annex cards on
  the board (`BuildingArt.rooms()`, sprite.json contract; no art yet). The web preset exports every
  resource plus `include_filter` for the JSON files (`export_presets.cfg:10`).
- Rules that bound the screen (all unchanged here): floor slots = 3 + 1 per beam level, 3 beam levels
  so 5 floor rows at most (`RoomText.max_floors`, `ui/text/room_text.gd:104`); 5 floor rooms; one
  built-in room; 7 annexes (2 sea, 3 land, 2 any) on a band of 22 cells, so a side never runs out of
  cells; an annex takes the nearest free cell of its side (`RoomSystem.annex_cell`, 108).
- Guards that bind the code: G17 (`ui` may not name `scenes/board` classes, so no `BuildingArt`
  in `ui/`), G19 (no shipped room id as a string literal in `ui/`), G6c (no `_process` in `ui/`).

## 2. Where the art comes from

Settled: S1's question went to the owner, who chose to wait for brushwork paintings (§8 Q1). The
kit now exists and is accepted; no procedural look is coded. The look is daylight, overcast (the
base screen opens by day only).

## 3. The kit in the game (rewritten for the BRU-165 kit)

### 3.1 What is imported (today's screen only)

| Group | Pictures | Notes |
|---|---|---|
| Scenery | `sky`, `sea`, `cliff`, `grotto`, `house_big`, `house_lean`, `hut`, `hut_ripples`, `rift_crack`, `tower`, `tower_cut` | `screen.json` scenery with `when` = always / closed floors / open floors / yith not called |
| Marks | `plus`, `lock`, `boards` | |
| Rooms | 13 whole pictures; 18 cut items of 8 rooms (`room_items.json`); 5 people (keeper, cultist, dynamiter, harpooner, gunner) | renamed to game ids: kit `keeper` = `keepers_quarters`, kit `ritual` = `ritual_chamber` |

50 pictures. Not imported now (no use under today's rules, each comes with its task): `smugglers`,
`rift`, `rift_ledge`, `yith`, `nodens_envoy` (LT-292), `underground_a/_b/_ladder` (LT-290). The script
keeps them listed, switched off.

### 3.2 Paths

- `assets/base/<name>.png` for scenery and marks; `assets/base/rooms/<room id>/whole.png`,
  `<item>.png` (item names from `room_items.json`), `person.png`; `assets/base/screen.json`.
- Not `assets/rooms/`: that folder is LT-257's board-card contract (a `sprite.json` there makes
  `BuildingArt.rooms()` draw a card on the board); mixing the two would let a base-screen file
  change the board. LT-291 paints the board cards there.
- `.import` sidecars of `assets/base/**` are committed (like `assets/lighthouse/`): lossless
  (`compress/mode=0`), `mipmaps/generate=true`, `process/fix_alpha_border=true`, and
  `detect_3d/compress_to=0` (as `assets/lighthouse/`; Godot's default 1 would VRAM-compress a
  texture it once saw used in 3D; S15).

### 3.3 Scale (decision 4)

The kit is painted at 3.5 art px per screen px (sky, sea, cliff 2). Room furniture is drawn much
smaller than painted (a 507 px tall bunk shows 55 px tall), so each picture is scaled by its own
largest drawn size, not by one factor. Measured with the 50 pictures (`export.py` output, drawn sizes
from §3.6's rules; PNG sizes from Pillow, optimize on):

| Density (art px per screen px) | Pixels | Memory RGBA8 / with mipmaps | VRAM-compressed (S3TC/BPTC, 1 B/px) / mipmaps | PNG download |
|---|---|---|---|---|
| as exported | 18.5 Mpx | 74.2 / 98.9 MB | 18.5 / 24.7 MB | 6.3 MB |
| 2.5 | 5.97 Mpx | 23.9 / 31.9 MB | 6.0 / 8.0 MB | 2.3 MB |
| **2, sky 1.25 (decided)** | **3.38 Mpx** | **13.5 / 18.0 MB** | 3.4 / 4.5 MB | **about 1.6 MB** |
| the committed `assets/base/` (S15, measured from the files) | 3.34 Mpx | 13.3 / 17.8 MB | | 1.70 MB |
| 2 | 4.84 Mpx | 19.4 / 25.8 MB | 4.8 / 6.5 MB | 1.8 MB |
| 1.25 | 1.89 Mpx | 7.6 / 10.1 MB | 1.9 / 2.5 MB | (not measured) |

- **Why 2:** the game window scales the 1200x675 base with `canvas_items` / `keep`. The default window
  is 1600x900 (1.25 screen px per kit px), 1920x1080 is 1.5, 2560x1440 is 2. At 2 the art stays sharp
  up to 2560x1440; at 1.25 it is already soft at 1080p. The sky is a soft gradient with clouds and is
  the largest picture (2.4 of 4.84 Mpx at 2), so it goes to 1.25.
- **Why lossless, not VRAM-compressed:** compressed textures are stored raw in the pack, so the
  download is larger (4.5 MB against about 1.6 MB), and S3TC blocks smear the black ink lines and the
  soft alpha edges. 18 MB of texture memory is acceptable for the desktop web build.
- **Mipmaps on** and `texture_filter = LINEAR_WITH_MIPMAPS` on the view: at 1600x900 every picture
  is shrunk 1.6x, which shimmers on ink lines without mipmaps.

### 3.4 How the data gets in (decision 5)

- **`assets/base/screen.json`**, written by the import script, read at runtime by `BaseArt`
  (`ui/base_art.gd`). It is art layout, not a game rule, so it is not in `data/` (that folder is the
  game config read by `ConfigLoader`, and `OpenData` ships it to modders). Rooms are keyed by room id
  in the JSON (G19 allows ids in data, not in `ui/` code). `manifest.json` is not shipped; every
  anchor is the bottom centre. Sizes do not come from the textures (S15): each picture is scaled
  by its own factor (§3.3), and the rules mix sizes of different pictures (keeper's bunk and
  person), so `screen.json` keeps each picture's kit size (art px) in `pictures`, and a texture is
  always drawn into a rect computed from those numbers.
- Fields: `version`, `screen` [1280, 720], `density`; `pictures` (name -> kit size; name =
  path under `assets/base/` without `.png`); `scenery` (name, rect, when); `tower` (closed / cut
  picture, rect, floor line of floor 1 at y 584, floor step 69, seam bands, tint area); `marks`
  (plus, lock, boards picture names); `slots` (id, `kind` tower / house / water / under / yard,
  `order`, cx, align, floor, w, h, wide, label, plus, lock, boards: mark rects or null);
  `rooms` (per room id: whole picture, items with boxes, items size and height and the main item,
  whole-picture height rule, person with its place rule, tint, glow point); `furniture` (item_h,
  max_gap, wide_fill, person_drop, person_scale, glow shape). Screen px of the 1280x720 kit frame
  throughout. The 17 kit slots plus one `yard` slot (Q4: the second sea room on the cliff top,
  cx 692, floor 584, w 70, h 55, a "+" only; `outside_kit: true`), added by the import script, not
  the kit.
- **Validation:** `BaseArt.layout_error(root) -> String` (first error, "" when good; the
  `BuildingArt.meta_error` pattern): version, screen size, required fields and types, unique slot
  ids, 6 tower slots with orders 1-6, at least one water slot, every slot id `BaseLayout` fills,
  every picture path loads, and the person (per place), glow and `glow_shape` numbers the view
  reads (a glow's item one of the room's items). A broken
  file: `push_error`, no painting (the build list, People and the buttons still work, as they do
  not need the art). A room id in the config with no `rooms` entry: its caption only, one
  `push_warning` per process. More floor rows than tower slots - 1, more land/any annexes than
  house slots, or more sea annexes than sea slots (only a modded rooms.json can do that): one
  `push_error` per config and case; the extra rooms are not drawn, but each built one gets a plain
  button (its name) in a column on the sky right of the tower, so it can still be selected and
  sold (the build list builds them; it never sells).
- **Export:** `export_presets.cfg:10` gets `assets/base/*.json` (PNGs export as imported resources).
- **Reproducible pictures:** `tools/art/import_base_screen.py`, run with
  `uv run --no-project --with pillow==<version> python tools/art/import_base_screen.py [--check]`
  (the Pillow version the implementer resolves, written once into the script's docstring):
  1. copies `docs/art/lighthouse-screen/` to a temp dir and runs `export.py` there (`export/` is
     never written into `docs/`);
  2. resizes each picture of §3.1 to `round(size x density x drawn_h / h)` (never up), LANCZOS on
     premultiplied alpha (the mock's own `put`), saves PNG with optimize;
  3. renames kit ids to game ids, writes `assets/base/screen.json` from `export/screen.json` plus
     `room_items.json`;
  4. writes each missing `.import` with the §3.2 params (no uid: Godot adds it on
     `Godot --headless --import`, and those rewritten files are what gets committed; an existing
     one is never rewritten);
  5. `--check` does 1-3 into a temp dir and exits 1 when any byte differs from `assets/base/`, a
     file is missing or extra, or a committed `.import` is not exactly the expected import
     (importer/type, and its `[params]` lines equal to the expected set, each once; what Godot
     writes itself, uid, imported paths and hashes, is ignored).
- The 8 corrections of §3.6 belong to the kit, so they go into `docs/art/lighthouse-screen/export.py`
  (it emits the `rooms` section, slot kinds and orders, marks and the tower rule); the import script
  only converts.

### 3.5 Loading (decision 6)

- `BaseArt.shared()` (static, like `BuildingArt.shared()`): parses the JSON and loads the 50
  textures once, then keeps them for the process. Never unloaded: the screen opens every day, and a
  reload would put the hitch on every day.
- **When (S16, the fallback below applied):** S15 measured the first `shared()` at 281 ms on desktop
  headless, over the 250 ms web budget. S16 timed the parts (desktop headless, load average 7-9):
  file read 0.2-0.4 ms, JSON parse 0.4-0.8 ms, `layout_error` 2.5-4.5 ms, the 50 texture loads
  87-113 ms (no outlier: sky 12-21 ms, the tower pair and the houses 6-10 ms each, the rest small),
  so S15's 281 ms was the machine's load at the time. Two changes: (1) `load_from` requests every
  picture with `ResourceLoader.load_threaded_request` first and collects them after, so the decodes
  run on the worker pool: 51-54 ms instead of 87-100 ms on the same machine (a web build without
  threads loads them in turn); (2) `Game` warms the cache when rooms are on, on the second
  `process_frame` after its `_ready` (the first frame is drawn by then; not `frame_post_draw`,
  which a headless run never emits), so the first open costs only the screen's own build (13-14 ms
  in a 1280x720 window). `open()` still calls `shared()`, so it loads there when the warm-up has not
  run (a test that opens at once, a freed Game).
- Cost: about 18 MB of texture memory from the first game frame of a rooms-on run; one decode of
  about 1.6 MB of lossless pictures then. Runs with rooms off pay nothing. The verify slice still
  measures the warm-up frame in the web build.

### 3.6 Render check of `screen.json` (S10)

Method: `export.py` run on a scratch copy; a renderer that reads only `export/` and
`export/screen.json` drew the three accepted states (`u_day`, `u_yith`, `u_other`) at 2x, compared
pixel by pixel with `mocks/*@2x.png` over the scene (x 0-928, y 46-688) and per slot box.

| Render | Mean difference (0-255), day / yith / other | Pixels off by more than 60 |
|---|---|---|
| `screen.json` alone, its documented fields read literally | 2.1 / 3.5 / 3.6 | 0.78 / 1.35 / 1.21 % |
| with the 8 additions below | 0.53 / 0.49 / 0.50 | 0.04 / 0.00 / 0.00 % |
| S15: the committed `assets/base/` + its `screen.json` alone (cellar pieces, rift, Yith, boat, messenger, not imported, from the kit) | 0.49 / 0.30 / 0.29 | 0.04 / 0.00 / 0.00 % |

The slot numbers (cx, floor, w, h, wide, label) are right: with the additions the furniture lands
where the mock has it. The differences came from what `screen.json` does not say (it is only in
`final11.py`); before the additions they sat in every slot holding a room with a person (tower_1,
tower_4, big_1, big_2, lean_1, hut) and in the cellars. Additions, all values read from `final11.py`:

1. **Room -> person.** keepers_quarters: keeper (in wide slots scaled with the bunk picture, 52 px;
   drawn beside the whole picture overlapping it by 6 art px); ritual_chamber: cultist, **behind**
   the altar at 128 art px from its left, the pair 582 art px tall; powder_store: dynamiter 44;
   boathouse: harpooner 47; gun_yard: gunner 45. The people table had only the last three and no
   room link.
2. **Tight-slot person height** = table height x min(h, 55) / 50, gap -4 screen px; wide slot: the
   table height, at the end of the item row.
3. **Whole-picture height:** keepers_quarters, library and ritual_chamber fill the slot height h
   (55 in wide slots, 50 in the tower); the others cap at item_h 50; gun_yard 63 uncapped; boathouse
   is capped by the hut's h 55 (its `boathouse_h` 56 never applies).
4. **Tower cut:** the closed picture is drawn whole and the cut picture over it from the floor line
   above the highest open floor down (y = 584 - 69 x open floors, the ground floor counted). With 4
   open floors a 38 px band of the closed picture (tower px row - 20 to + 18) covers the seam; with
   5 there is none and the cut ends in a straight line (checked: it reads fine).
5. **Back-wall tint** per built tower floor: the cut picture's interior (rows `row(i+1)+16` to
   `row(i)-34` in tower px, half width `(tw(y) - 10) x 3.5`, `tw(y) = 62 + (y - 170) / 414 x 18`)
   multiplied by the room's tint x 0.86. Tints: keepers_quarters 1.16/.96/.74, library 1/.98/.82,
   ritual_chamber 1.08/.66/.70, sigil_room .86/.84/1.02, watch_gallery .84/.92/1.06, tillinghast_lab
   .92/.80/.94, shooting_range 1/.92/.78, shrine .82/.94/.84, powder_store 1/.84/.72, lamp_shed
   1/.94/.74, observatory .76/.82/1.06 (sea rooms never stand in the tower).
6. **Marks per slot** (floor = the slot's `floor`): "+" centre: tower (446, floor - 24), house and
   hut (box centre, floor - 28), attic (546, 410); padlock point: tower (432, floor - 26), house
   (box centre, floor - 25), attic (546, 410), the picture's centre 2.1 px above the point; boards:
   house slots centred, top at floor - 59, width max(126, box width - 2); attic boards fitted to
   513-583 x 388-432 (new: the mock has only a padlock there). These places are of the uncropped
   layer canvas (`final11.py` draws `layers/*.png`); `screen.json` holds the rect of the cropped
   picture (S15: reading them as the cropped picture's places put "+" and padlock 1.1-1.4 px off and
   the boards 2.3 px too tall; u_day's mean difference was 0.94 with that, 0.49 without).
7. **Glow** (library pedestal): 12 nested ellipses, r = 12 down to 1, half-widths 2.55 r, up
   1.8 r, down 1.425 r screen px, alpha (13 - r) x 7 / 255, colour 130/255/160, normal blend.
8. **Ids:** the kit says `keeper` / `ritual` (and `keeper_man` / `ritual_man`); the game says
   `keepers_quarters` / `ritual_chamber`. The import renames.

Not checked: the cellar tint (cellars are not drawn today). Draw order: the kit spec's (all
buildings, then furniture, people, marks); the mock draws the house furniture before the tower,
which differs by at most a 1 px column at the lean-to's left edge (measured: 45 overlap pixels).

## 4. Which slot each room takes today (decision 1, rewritten)

A pure function `BaseLayout.plan(config, built, floor_slots, can_take) -> Dictionary` (slot id ->
state; `ui/base_layout.gd`, static, no nodes; `can_take(kind)` says whether an unbuilt room of that
kind has a free cell) turns today's rules into slot states. `CutawayView` draws any plan by slot id,
so LT-290 replaces only the plan (by sim-held slot ids).

| Slot (kit) | Today |
|---|---|
| `tower_1` (ground) | the first built-in room (Keeper's quarters); caption = all built-in names joined, as today |
| `tower_2`-`tower_6` | floor rows 1-5 of today's `_floor_rows` (built floor rooms bottom-up by floor index, a `pin: top` room on the highest open row); free open row = "+"; row above `floor_slots()` = locked; with fewer than 5 rows in a config, the rest = closed wall |
| houses, order `big_1`, `big_2`, `lean_1`, `big_3`, `big_4`, `lean_2`, `lean_attic` | every built land or "any" annex, in build order (the order of `snapshot.rooms`, which `RoomSystem` appends to and erases from); ground floors first, left house first |
| `hut` | the first built sea annex (Q4 for the second) |
| `under_1`-`under_3` | not drawn (solid rock; LT-290) |

- **Every reachable state** with the shipped table: tower 4, 5 or 6 open floors (beam L1-L3) with
  0-5 floor rooms; 0-5 land/any annexes, so `big_1`..`big_4` and `lean_1` are used and `lean_2`,
  `lean_attic` never are; 0-2 sea annexes (both can stand: Gun yard needs only the Powder store).
- An "any" annex on a sea cell (the sim gives it the nearest free cell of either side) still goes to
  a house: sea slots take sea rooms only (kit). The board shows it east of the lighthouse.
- Build order, not cell order: the next annex always lands where the "+" stood. A sell moves the
  later rooms down one slot (sells are mostly the same-day undo; LT-290 makes slots sticky).
- Two rooms on one slot cannot happen: each kind fills its own slot list.

### 4.1 What each slot shows (decision 2)

| State | Shows | Click |
|---|---|---|
| room | furniture, the person when the room's people kind has anyone (reserve + on duty > 0), caption | selects (info strip, Sell) |
| free, next ("+") | the "+" picture; on every free open tower floor (as today), on the next house slot while a land/any annex can still take a cell, on the hut while a sea room can | tower: floor filter; house: land filter (land + any rooms); hut: sea filter (**sea rooms only**, a change: "any" rooms no longer show under the hut's "+", because they would never be built there) |
| free, later | empty room, nothing on it | none (no button) |
| locked (tower only) | closed wall, padlock, grey caption "locked: beam L3" (today's note text) | none (disabled button, as today) |
| closed | houses: boards without a padlock; tower: closed wall | none |
| hidden | cellars: not drawn | none |

A padlock means "a beam upgrade opens this"; it is used only where that is true. Q5 asks the owner
about the never-used slots.

## 5. The screen at 1280x720 (decision 3, updated)

> LT-292 (`docs/design/LT-292-relic-buyers.md` §3 L2, §4.3) moved the header's BASE and floors
> text, the beam/oil strip and the info plate off the painting into the right column; only the
> "< Back to map" plate (x 0-134 base) stays on it. The plate positions below are history.

- **Frame:** the kit frame (1280x720 screen px) maps to the base 1200x675 by x 0.9375 and is moved
  8 screen px down so the lantern spire clears the HUD: `base_local = (kit_x, kit_y + 8) x 0.9375 -
  (0, HUD_H)`. The factor is computed (`viewport_width / screen[0]`), not written in code.
- **Right panel from x 930** (`LEFT_W` 860 -> 872 base): BUILD (title, Show all, the scrolling list)
  over PEOPLE, both as today, 12 px narrower (more rows wrap to two lines). The mock's right panel
  showed BUILD and the LT-292 buyers; buyers are not part of this task.
- **Header row:** Back to map, BASE, "Floors N of M used" on a dark plate at x 0-340; the rest of the
  row shows the sky and the tower roof.
- **Beam/oil strip:** stays at the top left on its own dark plate (x 8-338, y 92-308 screen); the kit
  has sky there, the big house's roof starts at y 346.
- **Info strip** (selected room, Built today / Permanent, Sell): stays the bottom 60 base px (y 656
  screen). It covers the lower grotto and the cellar row, both empty today; LT-290 must move it
  (cellar captions sit at y 679).
- **Captions:** each slot's name on a dark band (12 base px text, kit colour 12/20/22) centred at the
  slot's label point; full names ("Tillinghast's laboratory" overhangs the tower wall, checked in the
  proposal on floor 4). Text never lives in the art.
- **Selection:** a 2 px amber outline round the selected slot (a modulate would tint the painting).
- **Moved functions:** the per-floor effect notes have no room beside the tower (the lean-to stands
  there): they become the button tooltip and stay in the info strip on click (Q6). The LAND / SEA
  tags go (the houses and the water hut say it). Annex names are now full (today "Boathou").
- Checked in `painted-proposal.png`: no caption, mark or plate overlaps another; the strip, header
  plate and right panel cover only sky, sea and the empty grotto.
- Every function of today's screen is listed in §6.3 with its new place.

## 6. Edit map (code slice)

### 6.1 Sites

| Where | Change | Read for context |
|---|---|---|
| new `tools/art/import_base_screen.py` | §3.4 steps 1-5 | `docs/art/lighthouse-screen/export.py` |
| `docs/art/lighthouse-screen/export.py:36-45` (slots, furniture, dump) | emit §3.6 additions 1-7: `rooms` section, slot `kind` / `order` / `plus` / `lock` / `boards`, `tower` block, glow shape; game ids in `rooms` keys | `mocks/final11.py` `furnish`, `spread`, `furnish2`, `glow`, `screen` |
| new `assets/base/**` | script output + Godot `.import` | |
| `export_presets.cfg:10` | add `assets/base/*.json` to `include_filter` | |
| new `ui/base_art.gd` (`class_name BaseArt`, RefCounted) | `shared()`, `layout_error()`, textures by name, room entries, slot geometry converted to base px (§5 frame) | `scenes/board/building_art.gd:155` `shared`, `:328` `meta_error`, `:432` `_image` (pattern only; G17 forbids naming it) |
| new `ui/base_layout.gd` (`class_name BaseLayout`) | static `plan()` of §4 / §4.1 | `ui/base_screen.gd:301-325` `_floor_rows` (moves here unchanged), `:426-437` `_side_has_room` |
| new `ui/cutaway_view.gd` (`class_name CutawayView extends Control`, mouse ignore) | `_draw()`: scenery, tower cut + seam band, furniture per slot (§3.6 rules), people, glow, marks; child `TowerTint` with a `CanvasItemMaterial` multiply blend for the back-wall tints; `texture_filter = LINEAR_WITH_MIPMAPS`; `set_plan(plan, people_on)` then `queue_redraw()`; reads nothing from the sim (G16) | |
| `ui/base_screen.gd:35-52` consts | `LEFT_W` 872; drop `TOWER_X`, `TOWER_W`, `ROW_H`, `LAMP_H`, `ANNEX_SIZE`, `COLOR_WALL`, `COLOR_ROCK`, `COLOR_SEA`, `COLOR_LAMP`; add `var tower_rect: Rect2` (from `BaseArt`) | |
| `ui/base_screen.gd:80-96` `_ready` | `CutawayView` right after `Background` (under every button) | |
| `ui/base_screen.gd:129-142` `_make_header` | header plate x 0-340 behind Back / BASE / FloorsLabel (FloorsLabel at x 205 screen); a plate behind `lighthouse` | `ui/lighthouse_panel.gd` |
| `ui/base_screen.gd:145-179` `_make_tower` | no ColorRects, no LandTag / SeaTag; `GroundRow` / `Floor%d` buttons flat (empty styleboxes) on the tower slot rects, node names and order kept; `FloorNote%d` / `GroundNote` kept as labels (tests read them), shown only on locked rows as the caption under the padlock; a caption Label per slot with a dark StyleBoxFlat; `annexes` Control at the origin | `RoomText.max_floors`, `floor_opens_at` (`ui/text/room_text.gd:104`, `:109`) |
| `ui/base_screen.gd:182-187` `_make_info` | unchanged geometry (uses `LEFT_W`) | |
| `ui/base_screen.gd:238-243` `open`, `:277-297` `_rebuild` | load `BaseArt.shared()` on the first open; compute the plan once per rebuild, give it to the view and the refreshers | |
| `ui/base_screen.gd:328-366` `_refresh_floors` | button texts as today ("+", "[k]", names: tests read them) but drawn text hidden (font colours alpha 0), the caption shows the name; effect into `tooltip_text`; notes visible only when locked | |
| `ui/base_screen.gd:370-423` `_refresh_annexes`, `_place_annexes`, `_annex_box` | from the plan: `Annex_<id>` flat buttons on their slot rects with the full name; `AnnexPlus_land` on the next house slot, `AnnexPlus_sea` on the hut (with Q4 (a): on the cliff spot when the hut is taken); no buttons on later / closed / hidden slots | `ui/crew_panel.gd:97` `on_duty`, `sim/view/sim_reader.gd:124` `crew_reserve` (person rule) |
| `ui/base_screen.gd:426-446` `_side_has_room`, `_matches_filter` | "land" = land + any rooms (as today), "sea" = sea rooms only | |
| `ui/base_screen.gd:496-497` `_mark` | amber outline style instead of `modulate` | |
| `ui/base_screen.gd:1-13` doc comment | describe the painted screen | |

`scenes/game.gd` (S16, §3.5 fallback): `_ready` connects `_warm_base_art` to `process_frame` when the
base screen exists; it calls `BaseArt.shared()` on the second frame (one-shot connections, renewed once; a Game out of the tree stops). Not changed:
its create (145-149) and open/close (372-383), the sim, `data/`, `tools/balance`.

S16 deviations: the back-wall tints are textured polygons of the cut picture drawn with the room
tint as the vertex colour (the same multiply, in `CutawayView._draw_tower`), not a child
`TowerTint` with a multiply material, because a child draws after the tower floors' furniture and
would tint it; the plan's state key is `show` (G16 denies a `["state"]` read in presentation); a
broken art file places the plain buttons on a small fallback grid so the screen stays usable.

Callers checked (grep; g-mesh indexes only Python here): `TOWER_X`, `TOWER_W`, `ANNEX_SIZE`,
`annexes`, `floor_buttons`, `floor_notes`, `ground_button`, `_place_annexes`, `_refresh_annexes`,
`_annex_box` appear only in `ui/base_screen.gd` and `tests/base_screen_test.gd` (102, 106, 260-344,
552-585); `BaseScreen` is made and driven only by `scenes/game.gd`; `BuildingArt.rooms()` /
`assets/rooms` only by `scenes/board/band_annexes.gd` and its tests.

### 6.2 Behaviours the tests must pin

1. Plan: Keeper's quarters in `tower_1`; floor row k in `tower_{k+1}`; a pinned room on the top open
   floor; locked floors with the "locked: beam L<n>" caption; at L1 `tower_5`, `tower_6` locked.
2. Land/any annexes fill `big_1`, `big_2`, `lean_1`, `big_3`, `big_4` in build order; selling the
   first moves the others down; building it again puts it last.
3. An "any" annex on a sea cell is in a house, never the hut (G4's spirit: land rooms left of the
   tower first, sea right).
4. Sea: the first sea annex in the hut; the second per Q4; the hut's "+" filters to sea rooms only.
5. One "+" per annex kind; no button on later / closed / hidden slots; `lean_2`, `lean_attic` closed
   and the cellars not drawn with the shipped table.
6. A person shows only when its people kind has anyone.
7. Node names and texts kept: `GroundRow`, `Floor%d` ("+", "[k]", name), `FloorNote%d`,
   `Annex_<id>` (full name), `AnnexPlus_land` / `AnnexPlus_sea`; G4 reads `tower_rect`.
8. `BaseArt`: the shipped `screen.json` validates; every shipped room id (and every id of
   `tests/fixtures/rooms_full.json`) has an entry; every referenced picture loads; a broken file
   `push_error`s and the screen still builds and sells; textures load once per process: on the
   second frame of a rooms-on Game (§3.5), or on the first open when that has not run; never in a
   rooms-off Game.
9. Every `assets/base/**/*.png.import` is lossless with mipmaps; `export_presets.cfg` includes
   `assets/base/*.json`.
10. No control of the cut-away right of x 872 base, none of the right panel left of it.
11. `import_base_screen.py --check` passes on the committed files (run by the verify slice).

Controls (revert the code, the test must fail): build-order fill (sort by rooms.json instead), the
sea filter (keep "any"), the button on free-later slots (give it one), the person rule (always on),
the warm-up (load in `_ready`, or not at all with rooms off).

### 6.3 Today's functions and their new place

Back to map, BASE, Floors N of M: header plate. Beam upgrade, oil, flare: top-left strip. Floor rows
(select, "+" filter, locked level): tower slots, locked level as caption. Floor effect notes:
tooltip + info strip (Q6). Ground row with every built-in name: `tower_1`. Annex boxes, their "+"
per side, full name on hover: house / hut slots with full captions, "+" per kind. LAND / SEA tags:
removed (the picture says it). Info strip and Sell: unchanged. BUILD list, filters, Show all,
refusal texts, madness mark: unchanged, from x 930. PEOPLE (beds, Hire): unchanged. Esc, B, the
wave closing it: unchanged (`scenes/game.gd`).

### 6.4 Risks

- **Two sea rooms** (Q4) until LT-290/LT-292 allow one; the cliff spot is a throwaway extra slot.
- **Board and screen disagree** for an "any" annex on a sea cell (east on the board, left house on
  the screen) and for order (board: nearest cell; screen: build order). Accepted until LT-290.
- **Slot shift on sell** (§4): a room can move one slot after another room is sold.
- **First-open hitch** on the web build (§3.5), measured by verify.
- **Long captions** overhang the tower on floors 5-6 ("Tillinghast's laboratory" is wider than the
  tower there); readable, but it may touch the lean-to roof.
- **Info strip over the cellar row**: fine today, LT-290 must move it.
- **Committed `.import` files** change uids when regenerated; the script never writes uids.
- **Modded configs** with more floors or annexes than slots lose drawing for the extra rooms (§3.4).
- **Two copies of the furniture rules** (Python mock and GDScript view): the screen.json additions
  make them data, and a verify screenshot of the three mock states against the mocks (mean
  difference under 2 / 255 with the HUD and panel masked) keeps them in step.

## 7. Owner questions

S1's Q1-Q3 are answered (§8). New in S10:

**Q4 (new). Two sea rooms, one water hut.**
Under today's rules you can build both sea rooms: the Boathouse (harpooners) and, once the Powder
store stands, the Gun yard (coast battery). The painting has one water hut, made for one sea room
(the kit's later rule "one sea room at a time" comes with LT-290/LT-292, and the sim rules may not
change in this task). Where does the second one show?
- **(a) Outdoors on the cliff top between the lean-to and the hut (Recommended).** Example: the
  Boathouse stands in the hut, the Gun yard is a cannon with its gunner on the rocks next to it
  (`docs/design/LT-226/painted-second-sea-room.png`). Benefit: both rooms are visible and clickable
  at full size, and it reads naturally (a coastal gun outdoors). Risk: one place outside the 17
  slots, removed again when one sea room becomes the rule.
- **(b) Both inside the hut, side by side, at half size.** Benefit: stays inside the kit. Risk: each
  object about 35 px tall, hard to read, the people barely fit.
- **(c) In the next free house room.** Benefit: no new place. Risk: a boat or a naval gun inside a
  wooden house on land looks wrong and breaks the kit's "sea rooms only in the hut".

**Q5 (new). Rooms nothing can fill today.**
With today's rules the upper floor of the lean-to, its attic and the three cellars are never used
(at most 5 land rooms exist; they take the two ground floors of the big house, the lean-to's ground
floor and the big house's upper floor). They become usable with LT-290. What do they show now?
- **(a) Lean-to upper floor and attic boarded up without a padlock, cellars hidden in solid rock
  (Recommended, as in `painted-proposal.png`).** Benefit: nothing looks clickable that does nothing;
  no promise of an unlock. Risk: the lean-to looks half abandoned.
- **(b) Shown as empty rooms, cellars too.** Benefit: the full building as painted. Risk: empty rooms
  look like places to build, but a click does nothing.
- **(c) Boards with a padlock, as in the mock.** Benefit: matches the accepted mock. Risk: a padlock
  promises an unlock (on the tower it means "upgrade the beam"), but nothing unlocks these today.

**Q6 (new). The effect line beside each floor.**
Today each floor has a text to its right: what the room gives ("opens Elder Sign, sanity cap -5"),
or "locked: beam L2". In the painting the lean-to stands right of the tower, so there is no room for
it.
- **(a) On hover and in the bottom strip on click (Recommended).** The locked level stays as a small
  caption under the padlock. Benefit: the painting stays clean; the information is one hover away,
  and the build list still shows the effects of unbuilt rooms. Risk: you no longer see all effects
  at a glance.
- **(b) A "Built" list in the right panel** (one line per built room with its effect). Benefit:
  everything at a glance. Risk: the build list gets shorter and scrolls more.
- **(c) A second small line under each caption.** Benefit: at a glance, next to the room. Risk:
  crowded; long effects do not fit in the narrow tower floors.

**Decided in design (not owner questions):** the kit layers, draw order and furniture rules as
accepted; scale 2 px per screen px (sky 1.25), lossless with mipmaps (§3.3); `assets/base/` paths
and one `screen.json` checked by `BaseArt` (§3.2, §3.4); loading on the first open, kept for the
process (§3.5); the slot fill order and build-order packing (§4); one "+" per annex kind and no
buttons on unused slots (§4.1); the hut's "+" lists sea rooms only (§4.1); right panel from x 930,
header and strip plates, info strip kept, kit moved 8 px down (§5); English captions, full names,
12 px; the amber outline for selection; the kit's ids renamed to game ids on import; the 8
corrections of §3.6.

## 8. Owner decisions (2026-12-18)

- Q1: "Ждать картины brushwork" (option b). Done: the kit exists (BRU-165, accepted 2026-12-28);
  no procedural look is coded.
- Q2: "Своя у каждой (Recommended)". Stands, in the kit's form: each room has its own furniture
  (whole picture, cut items for 8 rooms, a person for 5); S1's "one `room.png` per floor room and one
  card per annex" is superseded by the kit spec (rooms are layers, any room fits any slot).
- Q3: "Тёмная полоса внизу (Recommended)". Stands: a dark caption band at the foot of each slot;
  the kit puts it on the floor line (label point = floor + 4), so S1's "bottom 36 px of every
  `room.png` low-detail" no longer applies.
- Batch: "Вынести из батча, задача в brushwork (Recommended)". Done: the brushwork task painted the
  kit; LT-226 is back in a game batch (0.38.0).

### 2026-12-28 (S10)

- Q4: "На скале у хижины (Recommended)" (option a): the second sea room stands on the cliff top
  between the lean-to and the hut.
- Q5: "Доски, подвалов не видно (Recommended)" (option a): boards without a padlock, no cellars.
- Q6: "При наведении и внизу (Recommended)" (option a): tooltip plus the info strip.
- The rest of the design: "Да, утверждаю (Recommended)".
