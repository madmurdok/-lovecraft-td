# LT-217: the lighthouse as a 3D building in the b2 view (design, slice S1)

Owner, 2026-12-07: "Давай сосредоточимся на дизайне и внешнем виде косы и игровом поле. Возможно
нужно сразу добавить визуал для маяка". Scope: the lighthouse only. Towers, barricades and mobile
posts are LT-213.

Tags: [R] read in the code, [M] measured in the throwaway prototype, [I] inferred.

## 0. Short answer

- **Primitive meshes built in code**, not an imported model. One small builder (like
  `TerraceBuilder`) bakes a plinth, an eight-sided tapering tower, a gallery and a roof into **one
  vertex-shaded, unshaded mesh**. A second mesh is the lantern, and a thin "lens" bar turns with the
  beam. Under 300 triangles and +1 to +3 draw calls [M]. No textures, no import pipeline, no new
  shader variant.
- **Footprint: the lighthouse's own hex cell only.** The plinth is 0.92 of the hex and the tower is
  at most 0.8 cells wide, so nothing stands on the route cells beside it.
- **Two looks** were prototyped (§3): **A**, a tall slender tower (2.8 cells to the roof tip), and
  **B**, a stout short tower (1.9 cells). The recommendation is A: it reads as "the lighthouse" at
  a glance at 1280x720, and it has room for stacked inside floors (LT-211).
- **Light.** The lit ground (beam cones, glow, flare, tower lamps) stays exactly as it is: 2D lights
  on the ground texture, so the existing light tests are not touched. The building only follows
  them. Its body is tinted by the ambient plus a little of the lighthouse glow, the lantern goes
  from dark glass by day to the beam colour at night, and one lens bar per beam faces that beam.
- **Readability.** The 3D board is drawn *under* every upright figure (towers, enemies, bars), so
  the building **never hides an enemy or a tower**. What it does cover is ground: a strip about 0.6
  cells wide and up to about 2 cells deep north of the lighthouse (look A). Range rings, the
  selection outline and the north room cell lose that strip. Clicks on the building need their own
  pick box (§5).
- Three owner questions (§9): which look, whether the tower grows with the lighthouse level, and
  whether the "L" letter goes.

## 1. What exists today [R]

- b2 (LT-128): the ground (map, ground layers, `Lighting` with its `PointLight2D`s and sea fog)
  draws in 2D inside `BoardViewport`. Its texture lies on `BoardTerrace` (LT-162: a raised mesh,
  `TerraceBuilder`), which a `Camera3D` sees at tilt 35°, fov 20° (`BoardProjection.DEFAULT_*`).
  Upright figures draw on the **root canvas over the 3D view**, darkened by `FigureDarkness` and
  lit by a CPU gain (`FigureLight`).
- The lighthouse today is (a) a yellow cell fill, `Board.COLOR_LIGHTHOUSE`, in the ground mesh
  (`board.gd:423`), and (b) a black upright "L" at the cell centre (`overlay_layer.gd:32-33`).
- Lights at the lighthouse: `LighthouseGlow` (radius `LIGHTHOUSE_GLOW_CELLS` = 3, energy = night),
  `Beam0..n` (one per `beam_count()`, rotation from `beam_directions(alpha)`, visible only at
  night) and `FlareLight`, all at the cell centre in board px (`lighting.gd:98-121`, `:200-226`).
  All of them are 2D lights on the ground texture. Nothing in 3D is lit by a 3D light: every 3D
  material is unshaded (`board_3d.gd:68-124`).
- Shipped map `data/map.json`: 57x18 hex, two fronts. The lighthouse is at text (28, 6), axial
  (25, 6), a PATH cell at height 0. Its six neighbours [M]: E (26,6) PATH, NE (26,5) ROCK, NW
  (25,5) ROCK, W (24,6) ROCK, SW (24,7) PATH, SE (25,7) ROCK. Rock tops are 0.3, land 0.2, so the
  lighthouse cell is a **pit** 0.2-0.3 below its neighbours. LT-210 redraws the spit, so this list
  may change.
- At 1280x720, by day the camera fits one front (`Board.fit_front`, about 29 of the 57 columns),
  and a hex is about 16 px wide on screen.

## 2. Primitive meshes vs an imported model

| | Primitives built in code (recommended) | Imported model (glTF from Blender) |
|---|---|---|
| Look | Clean low-poly silhouette. That matches the flat-shaded terrace and the letter-plate towers. | Any detail, but at 16-25 px wide on screen most detail is lost |
| Lighting | Face shade baked into vertex colours (as `TerraceBuilder` walls do), with an unshaded material tinted per frame. That is the same rule as every other 3D surface here. | The model's own materials would have to be converted to unshaded with vertex colours, or we would need a 3D light rig only for this one object |
| Tests | Pure builder: triangle count, bounds inside the cell, anchor positions, all headless | Only load-and-exists tests |
| Web cost | A few KB of code. The unshaded and vertex-colour shader variants already exist (sea plane, terrace), so no new compile hitch | A file in the web pack (tens to hundreds of KB) and possibly a new material variant |
| Change cost | Edit numbers | Needs an artist pass and re-export |

An imported model stays possible later. The node (`Lighthouse3D`) would just load a mesh instead
of building one, and the anchors (§7) are data on the node either way.

## 3. The two looks (prototype screenshots)

Both looks share the base rules: a hex plinth fills the pit up to land level (0.24), the body is
weathered pale stone with darker trim, there is a dark gallery and a cone roof, and the lantern is
an 8-sided glowing drum. Window 1280x720, seed 4242, sandbox, 5 towers built 2-3 cells from the
lighthouse (R, H, B, S, E plates). The camera is asked to centre on the lighthouse at one-front
zoom. By day the camera keeps to the current front, so the lighthouse sits at the left edge of the
board. At night it is centred. The "-zoom" files are 3x nearest-neighbour crops round the
lighthouse, so they show the real pixels. The night shots are taken 25 s into night 1, with
enemies on the board.

| | Before (today) | A: tall slender | B: stout short |
|---|---|---|---|
| Day | [full](LT-217/before-day.png), [zoom](LT-217/before-day-zoom.png) | [full](LT-217/a-day.png), [zoom](LT-217/a-day-zoom.png) | [full](LT-217/b-day.png), [zoom](LT-217/b-day-zoom.png) |
| Night | [full](LT-217/before-night.png), [zoom](LT-217/before-night-zoom.png) | [full](LT-217/a-night.png), [zoom](LT-217/a-night-zoom.png) | [full](LT-217/b-night.png), [zoom](LT-217/b-night-zoom.png) |

| | A: tall slender | B: stout short |
|---|---|---|
| Tower | 2.0 cells tall, radius 0.30 at the foot to 0.20 at the top, two red bands | 1.1 cells tall, radius 0.40 to 0.33, a door on the landward side |
| Total height (to the roof tip) | 2.77 cells | 1.85 cells |
| On screen by day, one-front zoom | about 30 px wide (plinth), about 48 px tall [M] | about 30 px wide, about 32 px tall [I, scaled from A] |
| Triangles (body) [M] | 268 | 184 |
| Ground hidden behind it (§4) | about 1.9 cells deep | about 1.3 cells deep |
| Inside floors that fit (§7) | 3-6 at 0.33-0.66 cells each | 3 at 0.37 each; 6 would be cramped |

Prototype verdict [M]: both read as a lighthouse at 1280x720. A is recognisable at fit zoom from
across the board: a striped tower with a light on top. B reads more like a stub or a chimney
unless you zoom in. At night both bodies go dark against the lit ground and the lantern is the
brightest point on the board, which is what a lighthouse should look like.

## 4. Readability in the tilted camera

- **Figures are never hidden.** The 3D view renders first and the root canvas draws on top
  (LT-128 §1), so towers, enemies, HP bars and fx always draw over the building, even when they
  stand behind it. In `a-day-zoom.png` the coast battery plate "B", one cell behind the lighthouse,
  draws over the lantern.
  The cost is a small depth error: a figure behind the tower draws in front of it. That is the
  same rule every upright figure already follows over the raised terrace, accepted in LT-128 Q4.
- **Ground it covers.** A vertical edge of height h hides ground h·tan(35°) ≈ 0.70·h cells behind
  it in the view direction (north on screen). Look A hides about 1.9 cells and B about 1.3 cells,
  in a strip as wide as the tower (≈0.6-0.8 cells), centred on the lighthouse column. On the
  shipped map that strip is the two rock cells NW and NE and the middle of the row beyond. Neither
  is a route cell. LT-211's north room cell (N1) is half behind the tower in look A. Its south half
  and its upright room figure stay visible.
- **Route cells.** E and SW, the route ends, are beside or in front of the building on screen, so
  nothing covers them.
- **Edge of the camera.** `BoardCamera` fit uses the terrace top (`view.top_h()`). With the
  lighthouse in row 6 of 18 the roof stays inside the play area at every zoom [M]. If LT-210 moves
  the lighthouse into the first row or two, the fit should also include the roof tip (edit map,
  optional item).

## 5. Picking

Today a click on the lighthouse cell opens the lighthouse panel (`game.gd:335-341`). With a tall
building, the player clicks the tower body, and that screen point hits the ground cell *behind*
it (N1 or the rock beyond). Proposal: a lighthouse pick box, the screen bbox of the building's
projected corners (plinth bottom to roof tip). `Board.tower_at_screen` (`board.gd:249`) checks it
alongside the tower plates, with the lighthouse depth, so a tower plate in front of it still wins.
A click on the visible part of N1 still picks N1.

## 6. How the lantern light ties to the beam

- **The lit area does not change.** Beams, glow, flare and tower lamps stay 2D lights on the ground
  texture, at the cell centre, with the same textures and energies. `lighting_test`, `beam_test`
  and `board_b2_game_test` are unaffected by construction. The beam still starts at the ground
  under the lantern, not at the lantern's height. It reads as "the patch the lamp lights", and
  lifting a 2D ground light to a 3D height is not possible without a 3D light rig (see the
  rejected option below).
- **The building follows the lights** (one call each from `Lighting`, no new state):
  - body: `albedo = vertex shade × (ambient(night) + GLOW_K × night × BEAM_COLOR + flare term)`,
    where `GLOW_K` = 0.25 in the prototype. The tower foot sits in its own glow, and the factor is
    kept low so the silhouette stays dark against the lit ground at night. The flare term reuses
    `FigureLight`'s flare maths at the lighthouse centre, so the tower lights up with the flare like
    the ground does. It must not use `FigureLight.gain` as a whole: the beam terms at the cone's
    origin would wash the tower out to white.
  - lantern: `day glass (0.32, 0.36, 0.38) × ambient` blended toward `LightLook.BEAM_COLOR` by
    `night`. That uses the same `night` ease as everything else (`NIGHT_EASE_SECONDS`).
  - lens: one bright bar per visible beam, on the lantern's side facing that beam. The yaw is
    `-beams[i].rotation`: the 2D angle is in board px with y down, and the 3D ground is (x, 0, y),
    so a turn about +Y is the negative angle [M, prototype]. The bar is hidden by day, as the beams
    are. With `beam_count()` 2-3 after an upgrade, the player sees 2-3 bright faces turning.
- Rejected: a real `OmniLight3D` in the lantern. It would need lit (shaded) materials, and the board
  is unshaded on purpose (LT-128 §7 cost). On web Compatibility each 3D light also costs per object.

## 7. Lighthouse footprint and anchors (shared with LT-210 / LT-211)

Default footprint (common brief), updated with LT-211's finding (orchestrator, 2026-12-07): of the
six neighbours, some are spine rock and some are the last cells of enemy routes. Outside rooms go
on the spine cells **directly north and south** of the lighthouse (N1, S1, optionally N2, S2), and
there are 3 inside floors plus 1 per lighthouse level.

- The building takes **only cell L**. The plinth is hex radius 0.92·(1/√3) ≈ 0.53, inside L's own
  hex (circumradius 0.577), so it never stands on the route cells (E, SW on today's map).
- On a pointy-top hex grid "directly north" is not one of the six neighbours: N1 is two rows up in
  the same column, or the NW/NE neighbour. LT-210 owns the exact cells. So the anchors are given
  as **positions and directions on the building**, and the room code picks the one facing its cell.

Anchors (`Lighthouse3D.anchors()`, positions in cells relative to L's centre on the ground,
y up, -z = north on screen):

| Id | Position | Facing | Use |
|---|---|---|---|
| `out_n` | (0, plinth_top, -0.53) | -Z (north) | the plinth's north corner (a pointy-top hex has a corner, not an edge, due north): where a path or wall to N1/N2 attaches |
| `out_s` | (0, plinth_top, +0.53) | +Z (south) | the plinth's south corner: to S1/S2. It faces the camera, so it is the most visible side |
| `edge_0..5` | the plinth's apothem 0.46 × the six neighbour directions (E, NE, NW, W, SW, SE), y = plinth_top | outward | spare: if LT-210 puts a room on a neighbour cell after all |
| `floor_1..floor_n` | (0, plinth_top + (i − 0.5)·tower_h / n, +r(y)) on the tower's south face | +Z | inside floors stacked in the tower: a lit window or a small sign per built room, readable from the camera. n = 3 + lighthouse level |
| `lantern` | (0, lantern_y, 0) | — | the lens pivot (beam bars); also the room for a lamp-related room effect |

`plinth_top` = 0.24 and `tower_h` = 2.0 (look A). r(y) is the tower radius at that height. The
`floor_*` anchors put the inside rooms on the camera-facing side. On the north face they would be
hidden (§4). With look A and 6 floors (level 3), each floor is 0.33 cells tall, about 9 px on
screen: enough for a lit window, not for a readable icon. So a room's *icon* belongs in the
lighthouse panel, and the building shows only "lit window = room built".

## 8. Web cost

- Measured in the prototype [M] (1280x720, `Performance` monitors, median of 300 frames):

| | Before | A | B |
|---|---|---|---|
| Draw calls, day | 140 | 141 | 141 |
| Draw calls, night | 169 | 174 | 166 |
| Primitives, day | 40634 | 40948 | 40864 |

  Night draw calls move with the enemies on screen (±several), so they cannot separate the arms.
  The day numbers can: +1 draw call and +230 to +315 primitives on a frame of about 41k.
- Frame time was **not** measured. The machine was overloaded during the prototype (`uptime` load
  average 13-135 between 22:36 and 22:49, the in-game FPS counter showed 1-41), and the GPU render-time query returns 0
  under Compatibility. The acceptance measure ("frame time at 1280x720 not worse than before beyond
  noise") belongs to the measure slice, on a quiet machine, plus a web export smoke at board scale
  0.5 (LT-128 Q2).
- Expected [I]: three tiny opaque meshes with existing shader variants. Fill rate is bounded by
  about 25x60 px of the screen, and the CPU work is one material colour per frame plus one yaw per
  beam. Nothing per enemy or per tower.

## 9. Owner questions

**Q1. Which look should the lighthouse have?** Today the lighthouse is a yellow cell with the
letter "L" on it. We tried two 3D buildings standing on that cell (pictures linked in §3, "before",
"A" and "B", day and night).
- **A: tall slender tower, about 3 cells high, with red bands (Recommended).** Benefit: it is
  recognisable from anywhere on the board at normal zoom, and it is tall enough to show the inside
  rooms of the base-building feature as lit windows stacked up the tower. Risk: it covers a strip of
  ground about 2 cells deep behind it (north). Enemies and towers are never covered, but a range
  circle or a room cell north of the lighthouse is partly hidden.
- **B: stout short tower, about 2 cells high.** Benefit: covers less ground behind it (about 1.3
  cells). Risk: at normal zoom it reads more like a chimney than a lighthouse, and only about 3
  inside rooms fit as windows.

**Q2. Should the tower grow when the lighthouse is upgraded?** Each lighthouse upgrade adds a beam
and (from the base-building feature) one more inside room.
- **Fixed height; upgrades show as more lit windows and more lens faces (Recommended).** Benefit: the
  board never changes shape mid-game, and the camera fit and the covered ground stay the same.
  Risk: the upgrade is visible only at night and up close.
- **Grow by one section (about 0.3 cells) per level.** Benefit: the upgrade is visible at a glance,
  day or night. Risk: at the top level the tower covers about 2.5 cells behind it, and the camera
  limits must allow for the tallest version.

**Q3. Does the letter "L" go away?** Today a black "L" marks the lighthouse.
- **Remove it; the building is the marker, and clicking anywhere on the building opens the
  lighthouse panel (Recommended).** Benefit: no letter floating on top of the building. Risk: a new
  player sees no label, only the building (the panel title names it on the first click).
- **Keep the "L" over the building's foot.** Benefit: unchanged for current players. Risk: a black
  letter pasted on a 3D building looks like a debug label.

## 10. Edit map (code slice)

Functions to change:

| File | Function (lines on cb1a178) | Change |
|---|---|---|
| `scenes/board/lighthouse_builder.gd` (new) | — | Pure statics, like `TerraceBuilder`: `build(look: Dictionary) -> Array` (one surface: plinth + body + gallery + roof, vertex colours = albedo × face shade, display-space), `lantern_mesh()`, `anchors(level) -> Dictionary`. The prototype's `_add`/`_cyl` are a working start (proto worktree `scenes/board/lighthouse_3d.gd`) |
| `scenes/board/lighthouse_3d.gd` (new) | — | `Lighthouse3D` (Node3D): body + lantern + lens pivots; `build(m)`, `apply_light(night, amb, flare)`, `set_beam_angles(angles)`, `anchors()`, `screen_box(proj)` for picking |
| `scenes/board/board_3d.gd` | `_ready` 68-124, `_sync_terrace` 135-142 | add the node in `_ready`; rebuild it on a map change next to `_build_terrace`; position = L centre at `TerraceBuilder.height_of(kind_at(L))` |
| `scenes/lighting.gd` | `_apply_night` 179-197, `_sync_beams` 200-226, `_sync_flare` 229-237 | call `apply_light` (night, ambient, flare energy); pass every beam's rotation to `set_beam_angles` |
| `scenes/board/overlay_layer.gd` | `_draw` 19-33 | drop the "L" (if Q3 = remove) and the doc comment line 8-9 |
| `scenes/board.gd` | `tower_at_screen` 249-~280 | also test the lighthouse pick box (depth of L's centre), returning `m.lighthouse` |
| `scenes/board/board_camera.gd` | `_refit` 187-203 | optional, only if LT-210 moves L to a far row: include the roof tip in `top` |

Functions to read for context: `TerraceBuilder.build` / `_wall` (`terrace_builder.gd:47-127`, the
vertex-shade convention), `FigureLight.prepare` / `gain` (`figure_light.gd:37-77`, flare maths),
`BoardProjection.to_screen` / `screen_bbox` (`board_projection.gd:48-107`), `Board.fit_front`
(`board.gd:168`), `Game._on_cell_clicked` (`game.gd:335`).

Prototype (throwaway, not committed): worktree
`~/Projects/ClaudeProjects/.worktrees/lovecraft-td/LT-217-proto`, branch `tmp/LT-217-proto`.
Env `LT217_LOOK=a|b|none LT217_NIGHT=0|1 LT217_SHOT=<png prefix>` with
`godot --path . --resolution 1280x720 -- --mute --seed=4242 --sandbox`. `scenes/lt217_shot.gd`
builds 5 towers, waits for night, centres the camera, saves the PNGs and prints draw calls. Do not
merge its hooks (`game.gd`, `lighting.gd`, `overlay_layer.gd` env checks).

## 11. Proposed slices

| Slice | Model | Work | Exit criterion |
|---|---|---|---|
| S2 code | sonnet (edit map above) | builder, node, Lighting hooks, "L" removal, pick box, the owner's look | the game shows the picked look on the shipped map in a `--mute` window; existing light tests green (targeted run) |
| S3 tests | sonnet | builder: tris ≤ 400, all vertices inside L's hex (xz) and below the roof tip; anchors: `out_n`/`out_s` on the plinth's N/S corners, `floor_i` strictly rising and on the south face; `apply_light` colours at night 0 and 1; lens yaw = −beam rotation; a pick on the roof returns L and a tower plate in front wins; overlay draws no "L". 2 reverting controls (lens sign, pick box) | the tests pass and each control fails |
| S4 measure | sonnet | frame time at 1280x720, before vs after, day and night, on a quiet machine (`uptime`, `/usr/bin/time -p`), plus a web export smoke at board scale 0.5 | after ≤ before + noise, with the noise stated |
| S5 owner look | orchestrator | a window `-- --mute` for the owner, day and night | owner approves the look |
