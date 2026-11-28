# LT-128: angled view (b2), board SubViewport on a zoom-only 3D camera (design, slice S1)

Inputs: LT-64 §1.3, §8.1, §9.1 (Q4: range ring = ground ellipse); LT-142 §6.2 points 1-10 and
§6.4 (owner, 2026-11-28: figures are a "2D-слой поверх 3D, подкраска на CPU (Recommended)", not
part of the SubViewport, which changes LT-64 §8.1 row 1; no quiet-machine A/B: "Нет, сразу
чинить"); LT-126 roles in `scenes/board/board_view.gd:15-31`; LT-143 (map and fog are one
triangle array each). Tower glow look is LT-144, out of scope. Code read at d3bd854.

Tags: [R] read in the repo, [D] Godot class docs (via LT-142), [C] computed here (script in §6), [P] probe run here, [I] inference.

## 0. Short answer

- The **ground** (map, phantom, auras, plates, ground marks, ground fx, ground overlay, Lighting
  with its lights, fog and darkness) draws unchanged in board px inside one 2D-only SubViewport.
  Its texture lies on a `PlaneMesh` seen by a tilted perspective `Camera3D` that zooms and pans
  but never rotates.
- The **upright** layer (tower glyphs, posts, enemies, allies, HP bars, shot lines, lifts, the
  ghost glyph, the lighthouse "L") draws on the root canvas over the 3D view at
  `BoardView.project`, depth-sorted and scaled by perspective. It is darkened by a root-canvas
  `CanvasModulate` with the same ambient. On top of that a CPU gain per figure adds the beams, the
  lighthouse glow, tower lights and the flare, from the same formulas the light textures use.
- Projection is **pure math** (`BoardProjection`, no nodes), and the `Camera3D` copies it each
  frame. Tests stay headless. A probe showed headless `Camera3D.unproject_position` equals the
  model to the printed digit [P], so one test pins the two together.
- **Resolution:** the SubViewport never shades more pixels than the flat game's board does at the
  same window size. That is the cost guarantee behind "FPS not below baseline". Web uses a scale of
  0.75 or less.
- **Tilt/fov:** at fit zoom on the 24x14 harbour the far row is 0.6-0.8 of the near row. The
  far-row cell height is the binding tap constraint (§6). The proposed start is tilt 40°, fov 35°.
  The sweep makes screenshots and the owner picks.
- Four owner questions (§11): the zoom input, the web fallback, who picks tilt/fov, and whether
  ground fx may draw under figures.

## 1. Node layout and draw order

Today [R]: `Game` (Node2D, root canvas) holds `Board` at `origin()`. Its children, in draw order,
are MapLayer (`show_behind_parent`), PhantomLayer, EntityLayer (auras, then figures with ground
rings inside them), FxLayer (ground and upright mixed), OverlayLayer, and Lighting (lights plus
SeaFog, drawn last, so fog covers everything on water). `Darkness` (CanvasModulate) is on Game's
canvas (`game.gd:91`, `lighting.gd:86-92`). SanityFx is CanvasLayer 1 with a rect BackBufferCopy
over `play_rect`, and the UI is CanvasLayer 2.

Under b2:

```
Game (Node2D, root viewport; stretch canvas_items 1200x675)
├─ BoardViewport (SubViewport: disable_3d, UPDATE_ALWAYS, no transparent bg, no MSAA,
│  │               size = logical*s, size_2d_override = logical, stretch on; §7)
│  ├─ Darkness (CanvasModulate, ambient(night))          moved from Game's canvas
│  └─ GroundRoot (Node2D, position = SUB_MARGIN px)      board px exactly as today
│     ├─ MapLayer          sea rect, tiles, grid (one array, LT-143); "L" moves out (U)
│     ├─ PhantomLayer      unchanged (G)
│     ├─ GroundEntityLayer auras, searchlight, ward shadow, tower plates and borders,
│     │                    slow-mark ring, leash ring, ally claw line         (LT-126 L1)
│     ├─ GroundFxLayer     death mark, dissolve, leak, wave, beam, banish, impacts, blast,
│     │                    charge shadow and radius, landing rings, astray ring
│     ├─ GroundOverlay     selected cell outline, range ring, dead zone, enemy foot ring
│     └─ Lighting          beams, glow, flare, tower lights, warm light, SeaFog (unchanged)
├─ Board3D (Node3D; transforms are not inherited from Node2D, so placement is absolute)
│  ├─ SeaPlane (MeshInstance3D, large, unshaded, COLOR_WATER*ambient, y = -0.01)
│  ├─ BoardPlane (MeshInstance3D PlaneMesh, unshaded, albedo = BoardViewport texture, linear)
│  └─ Camera (Camera3D, current; transform and fov copied from BoardProjection)
├─ FigureDarkness (CanvasModulate, same ambient(night)) root canvas: upright layer only
├─ Board (Node2D at origin(), input as today)            upright, root canvas, after the 3D
│  ├─ EntityLayer      depth-sorted towers (glyph, pips, marks), posts, enemies, allies, bars
│  ├─ FxLayer          upright fx: tracer, harpoon, astray bolt, shell flight, charge arc and
│  │                   stick, lift arc; owns the effect list and the event intake (as today)
│  └─ OverlayLayer     ghost glyph; the lighthouse "L"
├─ SanityFx (CanvasLayer 1)  unchanged if BackBufferCopy sees the 3D (§9), else moved
└─ UI (CanvasLayer 2)        unchanged
```

- In the root viewport 3D renders first and the root canvas draws on top, so the plane is
  always under the figures. No SubViewportContainer is used, which avoids a second full-window
  render target.
- **SeaPlane.** Under perspective the far rows are narrower than the near row (§6), so at fit
  zoom the screen corners above the far row look past the board plane. A flat-colour sea plane
  covers them with one draw. The SubViewport then needs only a small margin (`SUB_MARGIN` = 1
  cell, for light spill and fog at the edge) instead of today's sea rect "map grown by the play
  rect" (`board.gd:323-327`), which would cost pixels. Lighting `_apply_night` also sets its
  colour (`COLOR_WATER * ambient`).
- **Layer split pattern.** The ground and upright halves of one concern share their data
  (`EntityLayer` keeps `last_pos`, FxLayer keeps `effects`). Each ground layer is a thin
  `BoardLayer` in GroundRoot whose `_draw` calls `src.draw_ground(self)` on its upright
  sibling. The ground statements draw on the passed `ci` (`ci.draw_circle`,
  `view.ring(ci, ...)`); `view.ring` already takes a `ci`. One function per effect can still
  hold both halves: `_draw_charge(fx, gci)` draws the shadow and radius on `gci` and the arc on
  `self`. Then the ground and upright parts of one effect cannot drift apart.
- **Flat mode stays** as the identity view (`view.proj == null`). In it GroundRoot is Board's
  first child, under `show_behind_parent`, with no SubViewport and no 3D. All headless tests
  and the LT-108 pixel-identity checks run on it. `--view=flat` (debug args) keeps it runnable
  for A/B and as the (a) fallback base. Visible order changes in flat mode too: leash, ground fx
  and fog now draw under the figures. This is accepted (§11 Q4).
- **Order changes under b2** [I]. Fog now lies under upright figures (it covers water cells
  only, so this matters only for flying allies and fx over water). Ground fx (wave, beam,
  banish, blast) lie under the bodies they used to cover. The leash ring lies under enemies.
  These follow from "figures over the plane" and are not fixable without a per-figure warp
  (LT-142 §6.2 point 2).

## 2. Coordinate roles under b2 (BoardView)

`BoardView.proj: BoardProjection` (new, `scenes/board/board_projection.gd`, RefCounted, pure
math) holds tilt (from vertical), fov (vertical, over the 675 base height, KEEP_HEIGHT like
Camera3D), the target (a ground point in cells), the distance, and the viewport size in base
units. 1 world unit is 1 cell. A ground point `p` is `Vector3(p.x, 0, p.y)`, the near row is
larger y, and the camera sits at `target + d*(0, cos t, sin t)` looking at the target with
up `-Z`. This is the prototype's camera (`proto/LT-64-views:scenes/proto_view.gd:158-167`).

| Role | Identity (today) | b2 |
|---|---|---|
| `ground(p)` | `p*CELL` | unchanged; GroundRoot adds SUB_MARGIN in the SubViewport |
| `project(p, h)` | `p*CELL + (0,-h*CELL)` | `proj.to_screen(Vector3(p.x, h, p.y)) - origin()`; `h` becomes a real height |
| `unproject(s)` | `(s - origin())/CELL` | ray-plane hit of `proj.ray(s)` at y = 0, in cells (outside the plane it still returns a point; `cell_at_screen` rejects it via `grid.contains`) |
| `depth(p)` | 0 | `-proj.distance(Vector3(p.x,0,p.y))` |
| `figure_scale(p)` (new) | 1 | projected length of 1 cell at `p` / CELL (prototype `figure_matrix`) |
| `origin()` | `ORIGIN + pan` | `ORIGIN` (the pan lives in the camera target, §4) |
| `project_rect`, `world_rect` | bbox of projected corners | the same code; it is the projected trapezoid's bbox |
| `world_rect_for` (static) | `ORIGIN + bounds*CELL` | stays the flat formula. Only tests call it (`board_camera_test.gd:96,120`, `board_view_test.gd:144,151`) [R]; production layout uses `play_rect`. Its doc comment says "flat-frame map rect; for the drawn rect use `world_rect()`", which resolves the review item "static cannot call project" |

`project` subtracts `origin()`: `to_screen` returns screen px, Board sits at `origin()`, and
`cell_to_screen` adds it back once (the rule at `board_view.gd:110-115`).

**Exactness.** The Python model in §6 reproduced a headless `Camera3D.unproject_position` for
tilt 45, fov 40, d 22, target (12, 7) and point (12, 14): `(600.0, 606.6908)` from both [P][C].
`BoardProjection` is that model in GDScript. `Board3D` copies `proj.camera_transform()` and
`fov` into the Camera3D. A test compares `to_screen` with a real Camera3D in a SubViewport of
the same size over a grid of points (≤ 0.01 px).

Open point for verify [I]: under `canvas_items` stretch the root viewport renders 3D at window
resolution with base aspect. `to_screen` works in base units. A screenshot at a 1600x1000
window must show a figure's foot on its cell (the letterbox and scale are the same for 3D and
canvas, but that is not proven).

## 3. Upright figures: scale, anchors, CPU tint

### 3.1 Scale and anchors (LT-126 I2)

- Each figure is drawn in local px around `Vector2.ZERO` under
  `draw_set_transform(anchor, 0, Vector2(k, k))`, where `k = view.figure_scale(p)`. The
  transform is reset after the figure. Text is drawn without the scale (at
  `anchor + k*offset`, font size `maxi(9, roundi(16*k))`), so glyphs stay raster-sharp.
- **One anchor expression per kind**, used by draw, pick and fx endpoints:
  `EntityLayer.body_anchor(view, p) = view.project(p)` (body centred at the foot, as today)
  and `tower_anchor(view, cell) = view.cell_centre(cell)`. `Board.enemy_at_screen` and the
  shot endpoints call these, not their own `cell_to_screen`/`project`. A test moves the anchor
  (for example to `project(p, r)`) and checks that the pick follows. That pins I2.
- Batching risk [I]: one transform command per figure (about 150) may break Compatibility
  batching. The measure slice reads the draw calls. The fallback is multiplying sizes by `k`
  with no transform (more edits, same look).

### 3.2 CPU tint (owner: "подкраска на CPU")

Model: Godot 2D additive lights give `albedo * (ambient + Σ light)` [I, matches what the game
shows]. Ambient comes for free from `FigureDarkness` (same `Lighting.ambient(night)`). The CPU
part is a per-figure **gain** `g = (ambient + L(p)) / ambient`, per channel, applied to the rgb
of every colour the figure draws (alpha kept; HDR colours are already in use, e.g.
`LIT_BORDER`).

`FigureLight` (new, `scenes/board/figure_light.gd`, RefCounted), with inputs per frame from
Lighting and the snapshot:

| Light | Input (existing code) | Per-figure work |
|---|---|---|
| Ambient | `Lighting.ambient(night)` (`lighting.gd:101`) | none (CanvasModulate) |
| Lighthouse glow | `LIGHTHOUSE_GLOW_CELLS`, energy `night`, `_glow_texture` gradient (`:301`) | static grid |
| Tower lights (≤ 12) | tower cells, `TOWER_LIGHT_*`, `_sync_tower_lights` (`:266`) | static grid |
| Beams (`beam_count`) | `sim.beam_directions(alpha)`, `economy.beam` half-width ratio and reach, `BEAM_*`, `_beam_texture` (`:338`) | one cone test per beam |
| Flare | `flare_strength(sim)`, `flare_cover_cells` (`:241-264`), `_flare_texture` (`:319`) | one radial falloff |

- **One formula.** The texture builders' per-texel maths moves into statics
  (`Lighting.beam_value(u, v, half)`, `glow_value(d)`, `flare_value(d)`). The textures and
  `FigureLight` both call them, and a test samples texture against static. So the second
  lighting model cannot drift from the first (LT-142's stated risk).
- **Static grid.** Glow and tower lights are summed at cell centres into a
  `PackedColorArray` of about 24x16. It is rebuilt only when the tower set or the map changes
  (key: tower ids and cells) and read bilinearly at `p`, so moving enemies have no steps.
- **Cost** [I]: by day `night == 0`, so `g = 1` and there is no work (fast path). At night,
  each figure costs one bilinear read, plus `beam_count` cone tests, plus one flare term:
  about 40 GDScript operations, or about 5 µs. 150 figures cost about 0.75 ms. Budget: ≤ 0.5 ms
  at 150 figures on Iris Plus, timed in the code slice (`Time.get_ticks_usec` around
  `prepare` plus all gains). If it is over, cache `g` per id and refresh it at the sim tick,
  not per frame.
- What is lost (accepted by the owner's pick): a soft light edge across one figure (the whole
  figure gets one gain), and fog over figures.
- What is tinted: EntityLayer figures (towers' glyph, pips, marks, posts, bodies, bars) get the
  gain. Upright fx and the overlay glyph get only the ambient (FigureDarkness), which matches
  how bright emissive fx look today at night [I].

## 4. Camera: fit, zoom, pan bounds, input

- **Fit (zoom 1).** The largest distance at which the projected map's four corners fit
  `play_rect` (1200x560 at y 48). The vertical centring is solved by the target. It is
  computed on `sync_map`, on resize, and on `set_visible_rect` (the side overlay narrows V). §6
  shows the fit is width-bound for both map sizes, so the near row spans the width.
- **Zoom.** `zoom` in [1, ZOOM_MAX = 2.5]; distance = `d_fit / zoom`. It zooms towards the
  cursor: the ground point under the cursor stays under it (adjust the target by
  `unproject(cursor)` before minus after). The ease reuses `EASE_SECONDS`.
- **Pan = target move on the ground**, clamped. The allowed target rect is the map bounds
  shrunk by half the visible ground footprint per axis (from unprojecting V's edge midpoints),
  floored at the centre. At zoom 1 that is the fit target alone, so there is no pan, as today
  when the map fits. `PAN_MARGIN` becomes `PAN_MARGIN / CELL` cells of slack.
  - Drag (right/middle): grab the ground. `target += unproject(prev) - unproject(cur)`, so the
    point under the cursor follows it.
  - Keys, edge and wheel give screen-px speeds. They are converted at V's centre by the local
    scale `1 / (CELL * figure_scale(unproject(centre)))` cells per px, so near and far feel
    alike.
  - `reveal(p)`: if `project(p) ± REVEAL_CELLS*k` leaves V, move the target by the least
    ground delta that brings it in (iterate twice; perspective is not linear).
  - `set_visible_rect`: re-clamp the target and ease to it, as today.
- **API.** `BoardCamera` keeps its public calls (`pan_by(d_screen)`, `tick`, `reveal`,
  `set_visible_rect`, `input`, `key_input`). Under b2 `pan_by` moves `proj.target`, and
  `view.set_pan` becomes `view.set_target` (it still emits `panned`, so redraws and
  `Board._on_panned` work). `view.pan` stays the identity-mode screen offset, so flat mode and
  its tests are unchanged.
- **Zoom input**: an owner question (§11 Q1). Today the wheel pans (`board_camera.gd:85-89`).

## 5. Picking (upright first, then ray-plane)

`Board._unhandled_input` (`board.gd:136-167`) keeps its order, now in three steps:

1. **Enemy body.** `enemy_at_screen(p)` uses the distance to `body_anchor(last_pos[id])` within
   `PICK_RADIUS * CELL * k`, floored at 14 base px, so far-row enemies stay tappable [I].
2. **Tower glyph** (new). A tower whose upright glyph plate (`LETTER_PLATE * k` around
   `tower_anchor`) contains `p` gives `cell_clicked(t.cell)`. It is needed because on the far
   row the 19 px glyph is taller than the cell (§6: far-row cell height 16-21 px), so a click on
   a glyph would otherwise hit the cell behind. Ties are broken by depth: the nearest, last
   drawn, wins.
3. **Ground cell.** `view.cell_at_screen(p)` gives the ray-plane hit, then `grid.cell_at`, then
   `contains`.

SubViewports get no input [D, LT-142 §6.2 point 4], and none is routed into them: Board is on
the root canvas. `outside_clicked` stays as it is.

## 6. Tilt/fov sweep vs the far-row tap target [C]

Model: the camera of §2 in 1200x675 base, fit to `play_rect`, map corners inside. Script:
the session scratchpad `sweep.py` (it matched Camera3D exactly, §2). Columns: near-row cell
width, and far-row cell width and height, in base px at fit zoom. Today's flat cell is 40x40.

| Map | tilt | fov 30 | fov 40 | fov 50 |
|---|---|---|---|---|
| 24x14 harbour | 30° | near 49.5, far 39.4 x 30.1 | 49.3, 36.7 x 26.8 | 49.2, 34.1 x 23.9 |
| | 40° | 49.4, 37.2 x 24.2 | 49.1, 34.1 x 21.1 | 48.9, 31.3 x 18.3 |
| | 45° | 49.3, 36.3 x 21.5 | 49.1, 33.0 x 18.5 | 48.8, 30.1 x 15.9 |
| | 50° | 49.3, 35.4 x 18.8 | 49.0, 32.1 x 16.0 | 48.7, 29.2 x 13.7 |
| | 60° | 49.2, 34.2 x 13.7 | 48.9, 30.7 x 11.5 | 48.5, 27.7 x 9.7 |
| 32x18 (Map v2 Q1 c) | 30° | 37.2, 29.7 x 22.8 | 37.1, 27.7 x 20.3 | 37.0, 25.8 x 18.1 |
| | 45° | 37.1, 27.4 x 16.3 | 37.0, 25.0 x 14.0 | 36.8, 22.8 x 12.1 |
| | 60° | 37.0, 25.8 x 10.4 | 36.9, 23.2 x 8.8 | 36.7, 21.0 x 7.4 |

- The far-row cell **height** binds; the widths stay ≥ 21. Proposed tap target: the far-row
  cell's smaller side ≥ 20 base px at fit zoom on the harbour, and at ZOOM_MAX on a 32x18 map
  (at zoom 2.5 every row is ≥ 2x larger). Twenty base px is half of today's cell, about 27
  physical px in a 1600-wide window.
- Settings that pass on the harbour: tilt ≤ 40° at fov ≤ 40°, and 45° only at fov 30°. **Start
  value: tilt 40°, fov 35°.** The prototype's 45°/50° gives 15.9 and fails.
- **Sweep plan** (in the tilt/fov slice, `--tilt=`/`--fov=` debug args):
  - tilt {35, 40, 45} x fov {30, 40}.
  - Each setting gets a screenshot at fit and at zoom 2 (`-- --mute`, hard timeout).
  - Each also gets a 3 s pan capture to check far-row shimmer with a moving camera (point 8
    of LT-142 §6.2), with the 1 px grid lines in view.
  - The table of far-row px is regenerated from `BoardProjection` in a test, not by hand.
  - The owner picks the shipped pair (§11 Q3).
- **Shimmer fixes**, only if seen: grid line width 1 → 1.5 px in board px, or a higher scale
  `s`. ViewportTexture has no mipmaps (LT-142 §6.2 point 8).

## 7. SubViewport resolution policy (decided here)

- `logical = (bounds + 2*SUB_MARGIN) * CELL` board px. `size = logical * s`.
  `size_2d_override = logical` with `size_2d_override_stretch = true`, so board coordinates
  never change [D, LT-142 §6.2 point 1].
- **Cap = pixel parity with the flat game.** The SubViewport's pixel count is at most the flat
  board's at the same window: `s = stretch * sqrt(map_area / logical_area)`, where `stretch` is
  the root viewport's final scale (`SanityFx.screen_scale`'s formula). On the harbour that is
  `s ≈ 0.90 * stretch` (24x14 against 26x16 with the margin) [C]. Lit-pixel work, which LT-142
  §2.4 names as the cost, is then never above baseline by construction.
- At fit zoom the near row shows 49 px per cell [C] from 40*0.90 = 36 texels: texels are
  magnified 1.36x on the near row and minified about 0.7x on the far row. Upright text and
  figures are on the root canvas, so they stay sharp; the ground is mildly soft, and more so
  when zoomed in.
- **Fixed under zoom.** `s` is recomputed only on resize and map change, never per zoom step
  (a reallocation hitches). Zoomed-in softness is accepted; text is not on the plane.
- **Web:** `s = min(parity, 0.75)`, so it is always ≤ 1 (LT-142 §6.2 point 9).
- `--board-scale=<f>` (debug) overrides `s` for the measure slice. It is not a player setting
  now; LT-142 §6.3 asked about one, and a setting can be added later on top of this rule.

## 8. Fx endpoints, lifts, rings

- **Endpoints.** Shot lines (tracer, harpoon, astray bolt, chain) run from
  `tower_anchor(t.cell)` to `body_anchor(hit pos)`, the same anchors the figures are drawn at,
  in the upright FxLayer. `_hit_positions` and `_miss_end` stay in cells (`fx_layer.gd:272-
  290`). Only the drawing converts.
- **Lifts become heights.** `project(p, h)` lifts by `h` cells in 3D, so a lift foreshortens by
  the tilt. The HP bar (`entity_layer.gd:390`), shell flight (`fx_layer.gd:587-606`) and dud
  smoke (`:668`) keep their `h` values; the look is tuned in the sweep screenshots.
- **LT-126 I1 (arc height on projected points).** `_draw_charge` (`fx_layer.gd:631-670`) and
  `_draw_lift` (`:674-689`) build the arc from `_arc_lift(a, b)` on projected points, with the
  height `DYN_ARC_PER_CELL * a.distance_to(b)` in screen px, so it would change with depth.
  New version:
  - `arc_point(from, to, h_peak, k) = view.project(from.lerp(to, k), h_peak*4k(1-k))`, with
    `h_peak = DYN_ARC_BASE + DYN_ARC_PER_CELL_CELLS * from.distance_to(to)` in **cells**.
  - At identity this is a pure screen-up bulge; today's sideways bend for vertical throws goes
    away, because a 3D height is never sideways. This is a small look change in flat mode,
    accepted with Q4.
  - `_arc_lift` and `_arc_point` are deleted.
  - The charge's ground shadow (`:644`, today `a.lerp(b, k)` on projected points) becomes
    `ground(from.lerp(to, k))` in GroundFxLayer.
- **Rings** are already `view.ring` through `ground` (`board_view.gd:177-180`). Drawn in the
  SubViewport they become ground ellipses for free (Q4 decided: "Эллипс на земле"). Ward and
  searchlight auras, the dead-zone dashes, the select foot ring and blast rings all go the same
  way. No code change beyond moving them to ground layers.

## 9. SanityFx under 3D

Recommended: keep it as it is (CanvasLayer 1, BackBufferCopy of `play_rect` in render-target
px). The 3D plane and the root canvas both draw into the root render target before layer 1, so
the copy should hold both [I, not probed: rendering needs a window]. Check in the first code
slice: a screenshot at `--sanity=<low>` (`debug_args.gd:53`) with the wave visible on the
plane, `-- --mute`, hard timeout.

Fallback if the copy shows only the canvas: move the distortion rect into BoardViewport, over
GroundRoot. It then runs at board resolution and cannot touch the HUD (LT-142 §6.2 point 7).
Figures are then undistorted, which is a look change to report.

## 10. Hex tile check and web

- **Hex.** Tiles come from `GridTopology.polygon` through `cell_polygon` (`board_view.gd:207`)
  in the SubViewport, so hexes foreshorten with the plane and need no hex-specific code.
  - The check is a test: on a HexGrid fixture (`GridFactory` "hex", `tests/hex_grid_test.gd`
    style), every cell centre and every inset corner (inset 2 px) goes `project`, then
    `unproject`, then `cell_at` back to its cell, at the chosen tilt/fov, at zoom 1 and
    ZOOM_MAX.
  - Plus one screenshot of a generated hex map in b2.
  - Far-row hex row spacing is 0.866 of a cell, so the §6 target is checked on it too.
- **Web.**
  - Compatibility/WebGL2 rendered b2 in LT-127/S3, at about 3x the cost of flat (1-3 fps
    against 7, busy machine).
  - The re-smoke runs at `s` = 0.75 and 1.0 with the full view (lit figures, auras, allies),
    by `scripts/export-web.sh` and `scripts/serve-web.py`.
  - No WebGL-specific code: no mipmaps, no MSAA, no transparent background, one render target.
  - If the web stays far below flat: §11 Q2.

## 11. Owner questions

**Q1. Zoom input.** Today the wheel pans (LT-66 §6.2).
1. **Ctrl/Cmd + wheel, trackpad pinch (`InputEventMagnifyGesture`), and the +/- keys zoom; the
   wheel keeps panning (Recommended).** Benefit: no LT-66 behaviour changes, and the trackpad
   feels natural (two-finger pan, pinch zoom). Risk: a mouse-only player must find Ctrl+wheel;
   it needs a HUD hint.
2. The wheel zooms and Shift+wheel pans. Benefit: the usual strategy-game mouse. Risk: it
   breaks the LT-66 wheel pan and its tests, and two-finger trackpad scrolling then zooms.
3. Keys and pinch only. Benefit: the least input code. Risk: a mouse user cannot zoom smoothly.

**Q2. Web, if b2 stays far below flat in the web smoke.**
1. **The web build ships the flat view (`--view=flat` as the web default), and desktop ships b2
   (Recommended).** Benefit: the web stays playable now; the two views share every role, so the
   cost is a flag. Risk: two looks to screenshot and support; web players never see the angle.
2. The web ships b2 at `s` 0.5. Benefit: one look everywhere. Risk: a soft board on web, and the
   fps may still be poor.
3. Block web until b2 is fast there. Benefit: no split. Risk: no web build for an unknown time.

**Q3. Who picks the shipped tilt/fov.**
1. **The sweep slice makes the 6 screenshots plus pan captures with the far-row px table, and
   the owner picks (Recommended).** Benefit: the look is the owner's, as with balance ("the
   lab proposes"). Risk: one more round-trip before verify.
2. The agent ships the start value (40°/35°) if it passes the tap target, and the owner can
   change it later. Benefit: no wait. Risk: a look decided by a rule.

**Q4. Ground fx, leash and fog under the figures** (a consequence of the 2D layer over 3D,
§1; also in flat mode).
1. **Accept them under the figures (Recommended).** Benefit: one consistent rule: what lies on
   the ground is under what stands on it. Risk: a blast or wave no longer flashes over the
   enemy body; fog no longer veils allies over water.
2. Also draw a faint upright copy of blasts over the figures. Benefit: the flash reads on the
   body. Risk: more draws, and a second look to tune.

## 12. Edit map

Functions to **change** (file:line at d3bd854):

| File:line | Function | Change |
|---|---|---|
| `scenes/board/board_view.gd:62` | `world_rect` | unchanged code; doc only |
| `:55` | `world_rect_for` | doc: flat frame, tests only (§2) |
| `:70` | `origin` | `ORIGIN` when `proj != null` |
| `:77`, `:94` | `clamp_pan`, `set_pan` | identity only; add `set_target`, `clamp_target` for b2 |
| `:116` | `project` | the b2 branch through `proj.to_screen` minus `origin()` |
| `:131` | `unproject` | the b2 branch: ray-plane |
| `:140` | `depth` | the b2 branch: minus the distance |
| new | `figure_scale(p)` | §2 |
| `scenes/board.gd:96` | `_ready` | build GroundRoot plus ground layers; under b2 hand them to `Board3D` |
| `:132` | `_on_panned` | position `origin()` (constant under b2), queue all layers in both canvases |
| `:136` | `_unhandled_input` | three-step pick (§5); zoom input → camera |
| `:174` | `enemy_at_screen` | `body_anchor`, k-scaled reach with a floor |
| new | `tower_at_screen(p)` | glyph-plate hit (§5) |
| `:272` | `_draw` | queue ground layers too |
| `:319` | `MapLayer._draw` | sea rect → small margin under b2; the "L" moves to OverlayLayer (it is U, via `cell_centre`) |
| `scenes/board/board_camera.gd:67,74,145,193,51` | `pan_by`, `input`, `tick`, `reveal`, `set_visible_rect` | the b2 branches of §4; add `zoom_by`, `fit` |
| `scenes/board/entity_layer.gd:98` | `_draw` | auras move to `draw_ground` |
| `:112` | `_draw_figures` | per-figure `figure_scale`, `FigureLight` gain, transform |
| `:215,221` | `tower_anchors`, `_draw_tower` | plate and borders → `draw_ground`; glyph, pips and marks local under the transform |
| `:256` | `_draw_post` | local px, gain |
| `:294,319` | `_draw_auras`, `_draw_searchlight` | → ground (`ci` parameter) |
| `:341` | `_draw_enemy` | slow-mark ring → ground; body local, gain; bar `project(p, h)` |
| `:399` | `_draw_leash` | → ground |
| `:408` | `_draw_ally` | claw line → ground; body local, gain |
| `scenes/board/fx_layer.gd:101,329,343` | `_draw`, `_draw_warmup`, `_draw_effects` | split into `draw_ground(ci)` and upright; the warm-up runs on both canvases (the lit variants live in the SubViewport) |
| `:376,411,437` | `_draw_astray`, `_draw_tracer`, `_draw_harpoon` | endpoints via anchors; the astray ring → ground |
| `:476,502,536,729` | `_draw_wave`, `_draw_beam`, `_draw_banish`, `_draw_blast` | → ground (`ci`) |
| `:576` | `_draw_shell` | flight upright; impact (`:612-625`) → ground |
| `:631,674` | `_draw_charge`, `_draw_lift` | `arc_point` in cells and height (§8); shadow, radius and landing ring → ground |
| `:692,701` | `_arc_point`, `_arc_lift` | delete |
| `scenes/board/overlay_layer.gd:14` | `_draw` | rings and outline → ground; ghost glyph and "L" stay upright |
| `scenes/lighting.gd:86` | `setup` | Darkness into BoardViewport; create FigureDarkness and drive the SeaPlane colour |
| `:186` | `_apply_night` | set FigureDarkness and the SeaPlane colour |
| `:301,319,338` | `_glow_texture`, `_flare_texture`, `_beam_texture` | per-texel maths → statics shared with FigureLight |
| `scenes/game.gd:80-96` | `_ready` | create Board3D and BoardViewport under b2; Lighting parent = GroundRoot |
| `scenes/sanity_fx.gd:52` | `_ready` | only if §9's check fails |
| `scenes/debug_args.gd:33` | `parse` | `--view=flat`, `--tilt=`, `--fov=`, `--board-scale=` |

**New files:**
- `scenes/board/board_projection.gd` (pure camera math: `to_screen`, `ray`, `distance`,
  `camera_transform`, `fit`).
- `scenes/board/board_3d.gd` (builds BoardViewport, the planes and the Camera3D, applies `s`,
  syncs the camera from `proj` each frame).
- `scenes/board/figure_light.gd`.
- Ground layer classes (in the files of their upright siblings, or in
  `scenes/board/ground_layers.gd`).

**Functions to read, not change:**
- `relic_tokens.gd:86` (via `cell_to_screen`).
- `ui/side_panel.gd:221-230` (`set_visible_rect` caller).
- `ui/hud.gd:574` (`play_rect`).
- `sim/rules/light_rules.gd` (`covers`, `in_cast_radius`).
- `Simulation.beam_directions` and `flare_burn`.
- `sim/grid/hex_grid.gd:110` (`bounds`).
- `tests/architecture_guard_test.gd:68-105` (G2, to extend).

**Guard (extends G2/LT-126):**
- No `view.project(` or `cell_centre(` in a ground draw (`draw_ground` bodies,
  `scenes/board/ground_layers.gd`, MapLayer, Lighting).
- No `view.ground(` in upright draw functions, except `view.ring` through `ci`.

## 13. Proposed slicing

One kind of work per slice. The code slices each end with targeted tests only.

| Slice | Kind | Scope |
|---|---|---|
| S1 | design | this note |
| S2 | code: ground/upright split (flat only) | GroundRoot and ground layers; L1 moves (plates, slow mark, leash, claw, auras, ground fx, overlay rings, the "L"); anchors (I2); arc in cells and height (I1); flat mode visually identical except the accepted order (Q4) |
| S3 | code: projection and 3D | `BoardProjection`, the BoardView b2 branches, `figure_scale`; Board3D (SubViewport with size policy, BoardPlane, SeaPlane, Camera3D); `--view`, `--tilt`, `--fov`, `--board-scale`; the §9 SanityFx check |
| S4 | code: camera and picking | fit, zoom (per Q1), pan as a ground target with clamp, drag/keys/edge/wheel/reveal/set_visible_rect; three-step pick |
| S5 | code: figure lighting | statics shared by the textures and FigureLight, the static grid, FigureDarkness, the SeaPlane colour, the per-figure gain, the micro-timing (≤ 0.5 ms at 150 figures) |
| S6 | tilt/fov sweep | screenshots and pan captures (`-- --mute`, hard timeout), the far-row px table from a test, the hex screenshot; the owner picks (Q3) |
| S7 | tests, 6-8 controls | see below |
| S8 | review | fresh opus agent on the diff, roles and order |
| S9 | verify | full suite (one background script), controls in a throwaway worktree, 5x for any new timer/process test, a 1600x1000 screenshot of a foot on its cell |
| S10 | measure | focused FPS on Iris Plus: b2 at boot-fit against the release-0.16.0 baseline, by the LT-62 method (two rounds, `uptime`, `/usr/bin/time -p`), draw calls and the tint time; web smoke at `s` 0.75 and 1.0 (Q2 if it fails) |

**Controls for S7** (revert code, never the test; each must fail its test):
1. `project` b2 branch without `- origin()`: the projection/Camera3D equality test, and the
   cell_to_screen round trip, fail.
2. `unproject` returning the identity formula under b2: the ray-plane round trip (square and
   hex) fails.
3. `body_anchor` not used by `enemy_at_screen` (it reverts to its own `cell_to_screen`), with
   the anchor test moving the anchor: the pick-follows-anchor test fails (I2).
4. Tower-glyph pick step removed: a far-row glyph click returns the cell behind.
5. `arc_point` built from projected points again: the arc peak height at depth test fails (I1).
6. FigureLight reading its own beam formula instead of `Lighting.beam_value`: the texture vs
   static sample test fails.
7. Pan clamp removed (target unclamped): the "zoom 1 → no pan" and corner-visible-at-max-zoom
   tests fail.
8. Resolution cap removed (`s = stretch`): the "SubViewport px ≤ flat board px" test fails.

Group 1/2/8 and 3/4/7 into single builds (each group's reverts land in different test files).

Dependencies: S2 → S3 → S4 and S5 (S4 and S5 independent) → S6 → S7 → S8 → S9 → S10.

## 14. Owner decisions (2026-11-28)

- Q1 zoom input: "Ctrl/Cmd+колесо, пинч, +/- (Recommended)".
- Q2 web: "b2 в вебе на масштабе 0,5" (not the recommended flat web): the web build runs b2 with
  the board SubViewport at scale 0.5; the measure slice smokes the web export at `s` 0.5.
- Q3 tilt/fov: "Я выберу по скриншотам (Recommended)": S6 produces the sweep; the owner picks.
- Q4 ground fx under figures: "Принять (Recommended)".
- Slicing change by the orchestrator: the review runs right after the code slices (before the
  sweep and the tests), so its findings are fixed before tests are written.

## 15. Tilt/fov sweep (S17)

Measured on branch tip f8bb51d, 1200x675 window, `-- --mute --seed=4242 --view=b2 --tilt=T --fov=F`,
harbour 24x14 (square), day, a 250-tick mid-game with 14 towers and enemies on the board, camera at
fit (zoom 1). Probe: session scratchpad `lt128s17/probe_sweep.gd`; the numbers come from
`BoardProjection.to_screen` of the live game camera. Machine: load average 3-7 at the start of the
grid run (`uptime` 20:33), 37-107 for the hex run; the fps in the HUD is meaningless here and this
slice measures geometry only. Cell sizes are base px, taken at the map's middle column: far row =
row 0, near row = row 13 (height = the row's top-to-bottom edge distance, width = one cell).

| tilt | fov | far-row h | near-row h | far/near h | far w | near w | board bbox | vs flat | far >= 20 |
|---|---|---|---|---|---|---|---|---|---|
| 30° | 25° | 25.6 | 34.3 | 0.75 | 31.9 | 37.3 | 896 x 415 | 69% | pass |
| 30° | 35° | 23.4 | 35.1 | 0.67 | 30.0 | 37.3 | 896 x 401 | 67% | pass |
| 30° | 50° | 20.4 | 36.1 | 0.56 | 27.4 | 37.3 | 896 x 381 | 63% | pass |
| 40° | 25° | 21.3 | 30.8 | 0.69 | 30.6 | 37.3 | 896 x 359 | 60% | pass |
| 40° | 35° | 19.0 | 31.5 | 0.60 | 28.4 | 37.3 | 896 x 344 | 57% | FAIL |
| 40° | 50° | 16.0 | 32.5 | 0.49 | 25.5 | 37.3 | 896 x 321 | 54% | FAIL |
| 55° | 25° | 14.8 | 23.4 | 0.63 | 29.1 | 37.3 | 896 x 260 | 43% | FAIL |
| 55° | 35° | 12.8 | 24.0 | 0.54 | 26.7 | 37.3 | 896 x 247 | 41% | FAIL |
| 55° | 50° | 10.5 | 24.8 | 0.42 | 23.5 | 37.3 | 896 x 227 | 38% | FAIL |

- "vs flat": bbox area over the flat board at 40 px cells (960 x 560 = 537600 px^2). The b2 board
  is width-bound at fit (896 px wide in every row of the table: the play rect left of the side
  panel), so a flatter tilt only buys height.
- **The current start value 40°/35° gives 19.0 px, below the §6 target of 20.** §6's table
  (21.1 at 40°/fov 40) used the full 1200 px width (near cell 49); the real fit rect excludes the
  side panel (near cell 37.3), which is smaller, so every far row here is about 10% shorter than in §6.
- Passing points: tilt 30° at all three fov, and tilt 40° only at fov 25°. Nothing at 55° passes
  (10.5 to 14.8 px); 55° is the steepest look but the far row is about a third of a flat cell.
- Hex check (24x14 hex, one straight path row, 40°/35°, a throwaway map from `--config-dir`;
  the generated hex maps carry v2 routes the v1 loader refuses): far row 19.6, near 32.7, bbox
  909 x 355. The hex far row (19.6) is close to the square one (19.0); it fails the 20 px bar at 40°/35°, by 0.4 px.
- Not measured here: zoom 2 captures and the 3 s pan shimmer capture of §6's sweep plan; no
  shimmer is visible in the stills, but a still cannot show it.

**Recommendation.** 40°/25° keeps the angled look of the current start value and passes
(21.3 px), at the cost of a flatter, more orthographic perspective (far/near 0.69). If the owner
prefers a perceptible perspective, 30°/35° passes with margin (23.4 px) but is more top-down, with a taller board (401 against 359 px). The owner picks (§11 Q3).

Screenshots (800 px wide, downscaled from 1200 x 675):

| | fov 25° | fov 35° | fov 50° |
|---|---|---|---|
| tilt 30° | ![](LT-128/s17_t30_f25.png) | ![](LT-128/s17_t30_f35.png) | ![](LT-128/s17_t30_f50.png) |
| tilt 40° | ![](LT-128/s17_t40_f25.png) | ![](LT-128/s17_t40_f35.png) | ![](LT-128/s17_t40_f50.png) |
| tilt 55° | ![](LT-128/s17_t55_f25.png) | ![](LT-128/s17_t55_f35.png) | ![](LT-128/s17_t55_f50.png) |

Hex map at 40°/35°:

![](LT-128/s17_hex_t40_f35.png)

**Owner pick (2026-11-28):** "40° / fov 25° (Recommended)". `BoardProjection.DEFAULT_FOV` 25, tilt stays 40. F2 (HP bar as a local offset, not `project(p,h)`): owner "Принять смещение (Recommended)".
