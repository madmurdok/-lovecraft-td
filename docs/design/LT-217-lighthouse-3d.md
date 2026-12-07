# LT-217: the lighthouse as a 3D building in the b2 view (design, slice S1)

Owner, 2026-12-07: "Давай сосредоточимся на дизайне и внешнем виде косы и игровом поле. Возможно
нужно сразу добавить визуал для маяка". Scope: the lighthouse only. Towers, barricades and mobile
posts are LT-213. Revised the same day for the owner's 4-cell lighthouse decision (§12).

Tags: [R] read in the code, [M] measured in the throwaway prototype, [I] inferred.

## 0. Short answer

- **Primitive meshes built in code**, not an imported model. A small builder (like
  `TerraceBuilder`) bakes the plinth, an eight-sided tapering tower, a gallery and a roof into **one
  vertex-shaded, unshaded mesh**. A second mesh is the lantern, and one thin "lens" bar per beam
  turns with it. Under 450 triangles and +1 to +3 draw calls [M]. No textures, no import pipeline,
  no new shader variant.
- **Footprint: 4 hex cells** (owner, §12). This note assumes a compact **vertical diamond**: a west
  and an east cell side by side, plus one cell above and one below them. It is symmetric left to
  right, so one enemy path can arrive from the west and one from the east. LT-210 picks the exact
  shape. The plinth is the four hexes extruded to just above the rock band. The tower stands on
  the diamond's centre.
- **Two looks** were prototyped at the 4-cell scale (§3): **A**, a tall slender tower (4.4 cells to
  the roof tip), and **B**, a stout short tower (3.1 cells). The recommendation is A: it reads as
  "the lighthouse" at a glance, has room for 6 lit floors, and the ground it hides still stays
  inside the 2-ring rock band.
- **Light.** The lit ground (beam cones, glow, flare, tower lamps) stays a set of 2D lights on the
  ground texture. The only change is the **origin**: the diamond's centre instead of one cell's
  centre. The sim's lit test and the drawn light move together, through one new map function
  (§6). The building follows the lights: its body takes the ambient plus a little glow, the
  lantern goes from dark glass to the beam colour, and the lens bars face the beams.
- **Readability.** The 3D board is drawn *under* every upright figure, so the building **never hides
  a tower, a room or an enemy**. It hides ground: a strip about 1.1 cells wide reaching 3.1 cells
  north of the centre (look A). On the new map rules that is all rock band (rooms only), never a
  route or a tower cell. Clicks on the building get their own pick box (§5).
- Three owner questions (§9): which look, whether the tower grows with the level, and whether the
  "L" letter goes.

## 1. What exists today [R]

- b2 (LT-128): the ground (map, ground layers, `Lighting` with its `PointLight2D`s and sea fog)
  draws in 2D inside `BoardViewport`. Its texture lies on `BoardTerrace` (LT-162, built by
  `TerraceBuilder`), which a `Camera3D` sees at tilt 35°, fov 20° (`BoardProjection.DEFAULT_*`).
  Upright figures draw on the **root canvas over the 3D view**, darkened by `FigureDarkness` and
  lit by a CPU gain (`FigureLight`).
- The lighthouse today is one PATH cell (`MapDef.lighthouse`, one `L` in the map text, height 0).
  It is drawn as (a) a yellow cell fill, `Board.COLOR_LIGHTHOUSE`, in the ground mesh
  (`board.gd:423`), and (b) a black upright "L" at the cell centre (`overlay_layer.gd:32-33`).
- Every light at the lighthouse sits at `grid.centre(map.lighthouse)`: `LighthouseGlow` (radius 3
  cells, energy = night), `Beam0..n` (one per `beam_count()`, rotation from
  `beam_directions(alpha)`), `FlareLight` (`lighting.gd:101`, `:204`, `:240`). The same point is
  used by the CPU figure tint (`figure_light.gd:44`), the leak flash (`fx_layer.gd:160`) and **the
  sim's lit test** (`light_system.gd:436`, LT-26 §1.1). Every 3D material is unshaded, and there
  are no 3D lights (`board_3d.gd:68-124`).
- At 1280x720, by day the camera fits one front (`Board.fit_front`, about 29 of the 57 columns of
  the shipped map), and a hex is about 31 px wide on screen. When the whole map is fitted, it is
  about 16 px.

## 2. Primitive meshes vs an imported model

| | Primitives built in code (recommended) | Imported model (glTF from Blender) |
|---|---|---|
| Look | Clean low-poly silhouette. That matches the flat-shaded terrace and the letter-plate towers. | Any detail, but at 40-60 px wide on screen most detail is lost |
| Lighting | Face shade baked into vertex colours (as `TerraceBuilder` walls do), with an unshaded material tinted per frame. That is the same rule as every other 3D surface here. | The model's materials would have to be converted to unshaded with vertex colours, or we would need a 3D light rig for this one object |
| Footprint | Built from the map's 4 cells, so any shape LT-210 picks works without new art | Needs one model per footprint shape |
| Tests | Pure builder: triangle count, bounds inside the 4 cells, anchor positions, all headless | Only load-and-exists tests |
| Web cost | A few KB of code. The unshaded and vertex-colour shader variants already exist (sea plane, terrace), so no new compile hitch | A file in the web pack (tens to hundreds of KB) and possibly a new material variant |

An imported model stays possible later. `Lighthouse3D` would load a tower mesh instead of building
one, and the plinth and anchors (§7) stay as they are.

## 3. The two looks (prototype screenshots)

Prototype setup: the shipped map still has a 1-cell lighthouse, so the prototype fakes the 4-cell
diamond. It puts the shipped `L` cell as the diamond's west cell and draws the plinth over L, its
east neighbour and the two cells above and below them. The ground around it is today's terrain,
not the future rock band. The screenshots show **scale and look**, not the new map. The plinth top
is 0.34, just above the rock tops (0.3).

Both looks share: weathered pale stone with darker trim, a dark gallery, a cone roof, an 8-sided
glowing lantern drum. Window 1280x720 (`-- --mute`), seed 4242, sandbox, 5 towers built 2-3 cells
from L (the R, H, B, S, E plates). The camera is asked to centre on the lighthouse at one-front
zoom. By day the camera keeps to the current front, so the lighthouse sits near the board's left
edge. At night it is centred, 25 s into night 1 with enemies on the board. The "-zoom" files are
3x nearest-neighbour crops, so they show the real pixels.

| | Before (today) | A: tall slender | B: stout short |
|---|---|---|---|
| Day | [full](LT-217/before-day.png), [zoom](LT-217/before-day-zoom.png) | [full](LT-217/a4-day.png), [zoom](LT-217/a4-day-zoom.png) | [full](LT-217/b4-day.png), [zoom](LT-217/b4-day-zoom.png) |
| Night | [full](LT-217/before-night.png), [zoom](LT-217/before-night-zoom.png) | [full](LT-217/a4-night.png), [zoom](LT-217/a4-night-zoom.png) | [full](LT-217/b4-night.png), [zoom](LT-217/b4-night-zoom.png) |

| | A: tall slender | B: stout short |
|---|---|---|
| Tower | 3.0 cells tall, radius 0.54 at the foot to 0.36 at the top, two red bands | 1.7 cells tall, radius 0.72 to 0.59, a door on the west side |
| Total height (to the roof tip) [M] | 4.40 cells | 3.06 cells |
| On screen at one-front zoom (≈31 px per cell) | plinth ≈62 px wide, tower ≈33 px wide, ≈80 px tall [M/I: crop + 4.4·sin 35°·31] | plinth ≈62 px, tower ≈45 px wide, ≈55 px tall [I] |
| Ground hidden north of the centre (§4) | 3.1 cells | 2.1 cells |
| Inside floors that fit (§7) | 6 at 0.5 cells each (about 15 px) | 3 at 0.57; 6 would be cramped |

Prototype verdict [M]: at the 4-cell scale both are the largest object on the board and cannot
be missed. A reads as a lighthouse immediately: a striped tower with a light on top, tall enough to
own the spit. B reads as a squat fort or a stump. In A's crops the tower plates next to it (R, H,
S) and behind it stay fully readable, because they draw on top of the building (§4). At night the
body goes dark against the lit ground and the lantern is the brightest point on the board.

## 4. Readability in the tilted camera

- **Figures are never hidden.** The 3D view renders first and the root canvas draws on top
  (LT-128 §1), so towers, rooms, enemies, HP bars and fx always draw over the building, even when
  they stand behind it. The cost is a small depth error: a figure behind the tower draws in front
  of it (in the first, 1-cell prototype the coast battery plate "B", one cell behind the building,
  drew over the lantern). That is the same rule every upright figure already follows over the
  raised terrace (LT-128 Q4, accepted).
- **Ground it covers.** A vertical edge of height h hides ground 0.70·h cells behind it (tan 35°),
  north on screen. That is 3.08 cells north of the diamond's centre for A and 2.14 for B, in a strip
  as wide as the tower (1.1 cells for A, 1.4 for B).
- **Where that ground is.** The diamond reaches 1.44 cells north of its centre (the top cell's tip).
  The 2-ring rock band beyond it reaches 1.44 + 2 × 0.866 + 0.29 ≈ 3.2 cells. So **both looks hide
  only the diamond and the rock band**: ground that holds only day-built rooms, never a route, a
  tower or a barricade. A room's ground mark (its cell tint) is partly hidden behind A, but its
  upright figure, if it has one, is not. The rule for the code slice: **roof tip ≤ 4.5 cells** keeps
  the strip inside the band (3.2 / 0.70).
- **Route cells.** The W and E paths end at the diamond's west and east cells, at the building's
  sides on screen, so nothing covers them.
- **Edge of the camera.** `BoardCamera` fit uses the terrace top (`view.top_h()`). A 4.4-cell roof
  is 4.4·sin 35° ≈ 2.5 cells of screen height. If LT-210 puts the lighthouse within 3 rows of the
  far (top) edge, the fit must include the roof tip (edit map). In the middle rows, as on today's
  map, it already fits [M].

## 5. Picking

Today a click opens the lighthouse panel when the cell equals `map.lighthouse` (`game.gd:339`).
New rules:
- any of the 4 lighthouse cells opens the panel (`cell in map.lighthouse_cells`);
- a **pick box**, the screen bbox of the building's projected tower (plinth top to roof tip,
  tower radius), opens it too. Without it, a click on the tower body hits the rock-band cell
  *behind* the building. `Board.tower_at_screen` (`board.gd:249`) tests it alongside the tower
  plates with the depth of the diamond's centre, so a tower plate or room figure in front still
  wins. A click on a visible piece of a room cell behind the building still picks that cell.

## 6. How the lantern light ties to the beam

- **One origin for sim and view.** The 4-cell lighthouse needs one point that the beam starts from.
  Proposal: `MapDef.lighthouse_centre() -> Vector2`, the mean of the 4 cell centres (the diamond's
  centre, which is the tower's axis). It replaces `grid.centre(map.lighthouse)` at all six sites:
  the sim's lit test (`light_system.gd:436`), `Lighting` (`:101`, `:204`, `:240`),
  `FigureLight.prepare` (`figure_light.gd:44`) and the leak flash (`fx_layer.gd:160`). Then what
  the player sees lit and what the sim counts as lit stay one cone. `MapDef`'s lighthouse fields
  belong to LT-210, and this note only asks for that one function.
- **Beam reach.** `reach_cells` (LT-26) is measured from the centre. With a 4-cell building and a
  2-ring rock band, the first ~3.2 cells of every cone fall on the building and rooms, not on
  enemy routes, so the beam's *useful* length shrinks by about 2 cells compared with today. That is
  a balance matter for LT-210/the lab, flagged here, not decided. The same goes for
  `LIGHTHOUSE_GLOW_CELLS` = 3, which now barely leaves the band.
- **The lit area itself does not change otherwise.** Same textures, energies and rotation. The
  existing light tests keep their meaning. Tests that place the lighthouse by its cell need the new
  centre (test slice).
- **The building follows the lights** (one call each from `Lighting`, no new state):
  - body: `albedo = vertex shade × (ambient(night) + GLOW_K × night × BEAM_COLOR + flare term)`,
    with `GLOW_K` = 0.25 in the prototype. The factor stays low so the tower is a dark silhouette
    against the lit ground at night. The flare term reuses `FigureLight`'s flare maths at the
    centre, so the tower lights up with a flare. It must not use `FigureLight.gain` as a whole:
    the beam terms at the cone's origin would wash the tower out to white.
  - lantern: `day glass (0.32, 0.36, 0.38) × ambient` blended toward `LightLook.BEAM_COLOR` by
    `night`, on the same night ease as everything else.
  - lens: one bright bar per visible beam on the lantern's side facing it. The yaw is
    `-beams[i].rotation` (the 2D angle is y-down, and the 3D ground is (x, 0, y)) [M]. It is
    hidden by day, like the beams.
  - The drawn beam still starts on the ground under the lantern, not at the lantern's height. A 2D
    ground light cannot be lifted to a 3D height, and a 3D light rig is rejected: it needs shaded
    materials, and the board is unshaded on purpose (LT-128 §7 cost).

## 7. Lighthouse footprint and anchors (shared with LT-210 / LT-211)

Owner rules (§12): the lighthouse takes 4 cells, one path reaches it from each side (W, E), and the
two rings of hexes round it are rock where only day-built upgrade structures (LT-211 rooms) stand.

- The building takes **only its 4 cells**. The plinth is the union of the 4 hexes, extruded to
  0.34, so the route ends (the ring-1 cells W of the west cell and E of the east cell) stay free.
  The tower's foot radius (0.54 for A, 0.72 for B) stays within the diamond's inner circle (0.76:
  the nearest outer notch from the centre).
- Ring 1 round the diamond has 10 cells: the top cell's NW, NE, W and E, the bottom cell's SW,
  SE, W and E, the west cell's W and the east cell's E. The last two are the paths, so ring 1 has
  **8 room cells**. Ring 2 has 14 cells, 12 of them rooms (2 are path). LT-210 owns the list, and
  LT-211 picks which room goes where.
- Because LT-210 may change the shape, outside anchors are **a function, not a fixed list**:

| Anchor | Value | Use |
|---|---|---|
| `door_toward(cell)` | the point where the segment from the centre to `cell`'s centre leaves the plinth outline, y = plinth top, facing along that segment | where a room on a band cell visually attaches to the building: a path, a wall or a rope line from the room to that point |
| `door_n`, `door_s` | `door_toward` of the band cells straight north and south: the top cell's and bottom cell's outer tips (0, 0.34, ∓1.44) | LT-211's default N1/S1 rooms |
| `floor_1..floor_n` | (0, 0.34 + (i − 0.5)·tower_h / n, +r(y)) on the tower's **south** face, facing +Z (the camera) | inside floors stacked in the tower: a lit window per built room. n = 3 + lighthouse level. On the north face they would be hidden (§4) |
| `lantern` | (0, lantern_y, 0) | the lens pivot. A lamp-related room may also show its effect here |

  r(y) is the tower radius at that height. With A, 6 floors are 0.5 cells each, about 15 px on
  screen: enough for a lit window, not for an icon. So a room's icon belongs in the lighthouse panel
  and on its band cell, and the tower shows "lit window = room built".

## 8. Web cost

- Measured in the 1-cell prototype [M] (1280x720, `Performance` monitors, median of 300 frames):
  day draw calls 140 before vs 141 with the building; day primitives 40634 vs 40948 (A) / 40864 (B).
  Night draw calls vary with the enemies on screen (166-174), so they cannot separate the arms. The
  4-cell build adds the 3 extra plinth hexes, 4 × 24 triangles [I]: still one draw call for the body.
- Frame time is **not** measured here (orchestrator: machine load was high, `uptime` 13-135 during
  the runs, the GPU render-time query returns 0 under Compatibility). The acceptance measure (frame
  time at 1280x720 not worse than before beyond noise) and the web export smoke at board scale 0.5
  are the measure slice's.
- Expected [I]: three tiny opaque meshes with existing shader variants. Fill rate is bounded by
  about 60x80 px of the screen, and the CPU work is one material colour per frame plus one yaw per
  beam. Nothing per enemy or per tower.

## 9. Owner questions

**Q1. Which look should the lighthouse have?** The lighthouse is now a big building on 4 cells. We
drew two versions of the building on the game board (pictures linked in §3, "before", "A" and "B",
day and night; the ground around it is still today's map).
- **A: tall slender tower, about 4.4 cells high, with red bands (Recommended).** Benefit: it is
  recognisable from anywhere on the board, and it has room for 6 lit windows, one per room built
  inside. Risk: it hides the ground in a strip about 3 cells deep behind it (north). That ground is
  only the rock ring where rooms stand: enemies, towers and the room figures themselves stay
  visible, but part of a room cell's ground colour is hidden.
- **B: stout short tower, about 3 cells high.** Benefit: hides less ground (about 2 cells), so the
  north rooms are fully visible. Risk: on a 4-cell base it looks squat, more like a fort than a
  lighthouse, and only about 3 windows fit.

**Q2. Should the tower grow when the lighthouse is upgraded?** Each lighthouse upgrade adds a beam
and one more inside room.
- **Fixed height; upgrades show as more lit windows and more turning lens faces (Recommended).**
  Benefit: the board never changes shape mid-game, and the hidden strip never leaves the rock ring.
  Risk: the upgrade is visible mostly at night or up close.
- **Grow by one section (about 0.3 cells) per level.** Benefit: the upgrade is visible at a glance,
  day or night. Risk: after 3 upgrades look A reaches about 5.3 cells, and the hidden strip
  (3.7 cells) spills past the rock ring onto the first row where towers and enemies stand. Their
  figures still show, but their ground marks (range circles, slow marks) would be cut.

**Q3. Does the letter "L" go away?** Today a black "L" marks the lighthouse.
- **Remove it; the building is the marker, and a click anywhere on the building or its 4 cells opens
  the lighthouse panel (Recommended).** Benefit: no letter floating on the building. Risk: a new
  player sees no label, only the building (the panel title names it on the first click).
- **Keep an "L" on the building's foot.** Benefit: nothing changes for current players. Risk: a black
  letter pasted on a 3D building looks like a debug label.

## 10. Edit map (code slice)

Depends on LT-210 for the 4-cell map format (`MapDef.lighthouse_cells`, `lighthouse_centre()`).

| File | Function (lines on cb1a178) | Change |
|---|---|---|
| `scenes/board/lighthouse_builder.gd` (new) | — | Pure statics, like `TerraceBuilder`: `build(cells_centres, look) -> Array` (one surface: 4-hex plinth + tower + gallery + roof, vertex colours = albedo × face shade, display-space), `lantern_mesh(look)`, `door_toward(centres, cell_centre)`, `floors(look, n)`. The prototype's `_add`/`_cyl` are a working start (proto worktree `scenes/board/lighthouse_3d.gd`) |
| `scenes/board/lighthouse_3d.gd` (new) | — | `Lighthouse3D` (Node3D): body + lantern + lens pivots; `build(m)`, `apply_light(night, amb, flare)`, `set_beam_angles(angles)`, `screen_box(proj)` for picking |
| `scenes/board/board_3d.gd` | `_ready` 68-124, `_sync_terrace` 135-142 | add the node in `_ready`; rebuild it on a map change next to `_build_terrace` |
| `scenes/lighting.gd` | `_ready` 98-121, `_apply_night` 179-197, `_sync_beams` 200-226, `_sync_flare` / `flare_cover_cells` 229-251 | origin = `m.lighthouse_centre()` (`:101`, `:204`, `:240`); call `apply_light`; pass every beam's rotation to `set_beam_angles` |
| `sim/core/systems/light_system.gd` | `_lit_by` 433-445 | origin = `lighthouse_centre()` (with LT-210's map change) |
| `scenes/board/figure_light.gd` | `prepare` 37-59 | `_lh` = `lighthouse_centre()` |
| `scenes/board/fx_layer.gd` | the `LEAKED` case ~158-162 | the flash from `lighthouse_centre()` |
| `scenes/board/overlay_layer.gd` | `_draw` 19-33 | drop the "L" (if Q3 = remove) and the doc comment lines 8-9 |
| `scenes/board.gd` | `tower_at_screen` 249-~280 | also test the lighthouse pick box (depth of the centre) and return a lighthouse cell |
| `scenes/game.gd` | `_on_cell_clicked` 335-341 | `cell in map.lighthouse_cells` |
| `scenes/board/board_camera.gd` | `_refit` 187-203 | only if LT-210 puts the lighthouse within 3 rows of the far edge: include the roof tip in `top` |

Functions to read for context: `TerraceBuilder.build` / `_wall` (`terrace_builder.gd:47-127`, the
vertex-shade convention), `FigureLight.prepare` / `gain` (`figure_light.gd:37-77`, flare maths),
`BoardProjection.to_screen` / `screen_bbox` (`board_projection.gd:48-107`), `Board.fit_front`
(`board.gd:168`), `HexGrid.centre` / `polygon` (`hex_grid.gd:36`, `:63`).

Prototype (throwaway, not committed): worktree
`~/Projects/ClaudeProjects/.worktrees/lovecraft-td/LT-217-proto`, branch `tmp/LT-217-proto`.
Env `LT217_BIG=1 LT217_LOOK=a|b|none LT217_NIGHT=0|1 LT217_SHOT=<png prefix>` with
`godot --path . --resolution 1280x720 -- --mute --seed=4242 --sandbox`. `scenes/lt217_shot.gd`
builds 5 towers, waits for night, centres the camera, saves the PNGs and prints draw calls. Do not
merge its hooks (env checks in `game.gd`, `lighting.gd`, `overlay_layer.gd`).

## 11. Proposed slices

| Slice | Model | Work | Exit criterion |
|---|---|---|---|
| S2 code | sonnet (edit map above), after LT-210's map format lands | builder, node, `lighthouse_centre()` at the six origin sites, Lighting hooks, "L" removal, pick box, the owner's look | the game shows the picked look on the new spit map in a `--mute` window; the existing light tests are green (targeted run) |
| S3 tests | sonnet | builder: tris ≤ 500, plinth vertices inside the 4 hexes (xz), roof tip ≤ 4.5; `door_toward` lies on the plinth outline; `floor_i` strictly rising on the south face; `apply_light` colours at night 0 and 1; lens yaw = −beam rotation; sim lit test and `Lighting` beam share `lighthouse_centre()`; a pick on the roof returns the lighthouse and a tower plate in front wins; the overlay draws no "L". Controls: lens sign, pick box, beam origin | the tests pass and each control fails |
| S4 measure | sonnet | frame time at 1280x720, before vs after, day and night, on a quiet machine (`uptime`, `/usr/bin/time -p`), plus a web export smoke at board scale 0.5 | after ≤ before + noise, with the noise stated |
| S5 owner look | orchestrator | a window `-- --mute` for the owner, day and night | the owner approves the look |

## 12. Decisions

- Owner, 2026-12-07 (answered on the LT-211 rooms note), verbatim: "Надо сделать правила для карты.
  Маяк будет большой и занимать сразу 4 клети, с каждой стороны должна быть по одной тропинке к
  маяку. Вокруг маяка - ближайшие 2 ряда гексов - это скалы, на которых можно строить только
  строения днем для апгрейда".
  - Read here as: the building spans 4 hex cells (shape assumed: a vertical diamond; LT-210 picks
    it), one enemy path arrives from the west and one from the east, and the two rings round it are
    a rock band for day-built rooms. Outside room anchors point at that band (§7).
