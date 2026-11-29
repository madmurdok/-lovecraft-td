# LT-149: art direction for the board (Voronoi look over hex, raised islands under b2)

Design note, slice S1. Branch `docs/LT-149-art-direction` from `release-0.17.0` (bfce335).
Owner request (2026-11-28): before more view work, fix the overall style. Voronoi is a look over
hex logic (LT-77 §3, LT-18 §0/§2). Islands are drawn in 2D but stand above the channels. This
note decides what that height means for the b2 angled view (LT-128): picking on raised tops,
far channels hidden behind near islands, the tilt/fov pick (LT-128 §15 chose 40°/25° on a flat
board), figures on tops, and draw cost.

Inputs: LT-77 §3 and §8, LT-18 §0 and §2, LT-128 §0-§7 and §14-§15, LT-141 §1.1, LT-142 §0,
§2.1, §2.4, §3, §4 and §6.4. Code read at bfce335: `scenes/board/board_3d.gd`,
`board_projection.gd`, `board_view.gd` (`project`, `unproject`, `cell_at_screen`,
`cell_centre`, `figure_scale`), `board.gd` (`MapLayer`, `tower_at_screen`), `entity_layer.gd`
(`body_anchor`, `tower_anchor`), `tools/proto/map_viewer.gd` (the LT-141 jitter).

Tags: [R] read in the repo, [P] measured with the prototype, [C] computed, [I] inference.

**Prototype.** It is on the throwaway branch `proto/LT-149-style` (worktree
`.worktrees/lovecraft-td/LT-149-proto`, uncommitted, never merged) as
`tools/proto/style_proto.gd` and `.tscn`. It generates a p1 hex map with `MapGenerator` (the game
cannot load v2 maps yet; LT-128 §15). It draws the map as jittered polygons into a 2D SubViewport
and drapes that texture over a terrace mesh, seen through `BoardProjection` exactly as `Board3D`
sets it up. Dummy upright figures go on the root canvas at `to_screen(p, h)`. A probe applies
the pick rule of §4.1 to report visible tap heights. Every window ran with `-- --mute`.
Screenshots are in `docs/design/LT-149/`, cropped to the board (base 1200x675).

## 0. Short answer

- **Look:** keep hex logic. Draw each cell as its hex with **shared, seeded jitter on every
  corner plus one shared midpoint per edge**, so it becomes a 12-gon (D1). Adjacency is then
  exactly the hex adjacency, so what the player sees never contradicts a route. Corner amplitude
  is 0.15 cell and midpoint 0.08 (D2). Same-kind cells meet with no line on water and a faint
  line on land, coasts get a firm line, and each cell gets a ±5 % tint (D3). Picking uses the
  jittered polygon exactly (D4). Square maps keep plain tiles.
- **Height:** islands and rocks become a **terrace mesh** under the existing SubViewport
  texture (H3). Island tops sit at `h`, rocks at `1.5h`, and channels, sea, entries and the
  lighthouse at 0. Walls are cut along the jittered coast and sample the top's edge texels,
  darkened. Every ground draw (lights, fog, rings, plates, fx) stays in flat board px and
  drapes onto the tops without changes. The proposed `h` is **0.2 cell**.
- **Picking:** test the level planes from the top down. The first plane whose hit lies in a
  cell at least that high is the answer (§4.1). Only `cell_at_screen` changes; the camera math
  keeps the y = 0 plane.
- **Occlusion:** each island hides a strip of `h·tan θ` of the channel behind it, which is
  0.13-0.21 cell at h 0.2 and 40°/25°. No channel cell's foot point is hidden at h ≤ 0.2 (0 of
  83), and 1-5 of 83 are hidden at h 0.4 [P]. Upright figures stay on the root canvas with no
  depth test. At h ≤ 0.2 they overlap walls by a few px at most, which is accepted.
- **Tilt/fov re-pick is needed:** height eats the far-row tap target. On the hex 24x16 map at
  the shipped 40°/25° the far-row minimum is **already below the 20 px bar while flat** (island
  18.0, channel 20.0). With h 0.2 it drops to 16.2 / 15.8. Only **tilt 30°/25° at h 0.2** keeps
  both at ≥ 20 (20.2 / 20.5) [P]. The owner picks from the screenshots (Q3).
- **Cost:** +0 draw calls (46 for the plane and for the terrace). About +7.4k triangles on the
  24x16 map and +11k on 32x18, in one unshaded mesh [P]. The SubViewport pixel budget (LT-128
  §7) is unchanged. Frame time could not be measured: load average was 450-510.

## 1. Voronoi look over hex logic

### D1. How a cell becomes a polygon

| | (a) Jittered hex corners + shared edge midpoints (Recommended) | (b) Jittered corners only (LT-77 §3, `map_viewer`) | (c) Real Voronoi of jittered sites |
|---|---|---|---|
| Shape | 12-gon; coasts wobble per edge | hexes with skewed corners; still reads as hex | 4-8 sides, truly organic |
| Adjacency vs logic | identical (same edges, moved) | identical | **differs**: logical neighbours can lose their shared edge and non-neighbours can touch, so a channel may look connected where routes cannot pass |
| Seam-free | yes: each corner and midpoint is hashed from its unjittered position and the map seed, so all cells sharing it agree | yes | yes |
| Cost | 12 tris per cell in the map array and the terrace | 6 tris | needs a Delaunay pass per map (offline or at load) |
| Risk | the midpoint push must stay small, or two pushes on one cell could pinch it (bounded in D2) | looks like "noisy hexes", which is less than the owner's "Voronoi" | look contradicts logic; picking by polygon picks a cell that is not where the sim thinks |

Recommendation (a): it is the only option that keeps look = logic and still breaks up the hex
rhythm. Compare `LT-149/look_plainhex_flat.png` (plain hex) with `look_voronoi_flat.png` (a,
flat).

Rules (a):
- Corner `v` moves by `J(v) = hash2(round(v*64), seed, 1) * A_corner`. That is the
  `map_viewer._jitter_offset` rule plus the map seed, so two maps with one layout differ.
- Edge `(a, b)` gets one midpoint `(J(a)+J(b))/2 + n * t * A_mid`. Here `n` is the normal of the
  edge with its ends in lexicographic order, so both cells push the same way, and `t` in [-1, 1]
  is hashed from the unjittered midpoint.
- Hex only. Square maps keep `polygon()` unchanged (LT-108 pixel identity, golden).
- Nothing in `sim/` reads the jittered polygon (LT-77 §3, unchanged). The decorator lives in
  `scenes/board/` (presentation, G17).

### D2. Amplitude

The hex circumradius is 0.577 and the inradius 0.5. A corner moves up to 0.15 per axis
(≤ 0.21 in length) and a midpoint a further ≤ 0.08 along the edge normal, so every corner and
midpoint stays ≥ 0.36 and ≥ 0.20 from the cell centre [C]. The centre, where towers and
enemies stand, therefore stays well inside its polygon, and no polygon self-intersects.

| | 0.08 / 0.04 | **0.15 / 0.08 (Recommended)** | 0.30 / 0.16 |
|---|---|---|---|
| Screenshot | `look_j008.png` | `t40_h0.2.png` | `look_j030.png` |
| Look | still hexy | organic coast, cells still read as tiles | very irregular; slivers, tile sizes vary ~2x |
| Risk | the "Voronoi" look is weak | none seen | a centre can sit near an edge (the 0.3 corner reaches the 0.5 inradius); tap targets vary per cell |

### D3. Seams and tint

| | (a) Faint on land, none on water, firm coast (Recommended) | (b) Every edge 1 px (today's grid) | (c) Coast only |
|---|---|---|---|
| Screenshot | `t40_h0.2.png` | `seams_all.png` | `seams_none.png` |
| Benefit | islands read as landmass and still show "one tower per cell"; channels read as water | the build grid is always explicit | cleanest, most "painted" |
| Risk | the faint line (alpha 0.16) may vanish at night, which LT-152 checks | mosaic look; channels look tiled | the build grid shows only through the per-cell tint, so placement relies on the hover outline |

Each cell's fill is its kind colour × (1 ± 0.05), hashed. That gives the facet look even
without lines. On a selected or hovered cell the outline follows the jittered polygon.

## 2. What stays hex, and picking (D4)

Stays hex: ids, neighbours, `steps`, centres (positions of towers, enemies, route points),
ranges, routes, chokepoints and the generator. Only `polygon`, as used for drawing and picking,
is jittered.

Picking options:
- **(a) Exact by polygon (Recommended):** run `grid.cell_at(p)`, then a point-in-polygon test on
  that cell and its 6 neighbours (`Geometry2D.is_point_in_polygon`, 7 native calls per click).
  What you click is what is drawn.
- **(b)** Hex `cell_at` only (LT-18 §2's default). Near a jittered edge up to 0.15 cell, a
  click picks the neighbour of the drawn cell.
- **(c)** Hex `cell_at` with a dead band near edges. This adds rejections and is worse than (a)
  at the same cost.

## 3. Height model

### D5. How islands stand above channels

| | H1 painted cliff, flat logic | H2 painted oblique shift | **H3 terrace mesh under the board texture (Recommended)** |
|---|---|---|---|
| How | MapLayer draws a dark band (cliff face) on the near side of each coast; everything stays at y = 0 | island tops are drawn shifted toward the far row by `h·tan(tilt)` in board px, the cliff band fills the gap | `Board3D.BoardPlane` (a `PlaneMesh`) becomes an `ArrayMesh`: each cell's jittered polygon as a fan at its height, walls on height drops; UV = the ground point's place in the SubViewport, so the same texture drapes over it |
| Ground draws (plates, rings, lights, fog, fx) | unchanged and correct | **every ground site on an island must add the shift** (plates, auras, tower lights, rings), or it lands 0.84h cell off its top | unchanged: they draw at the flat xz and the mesh lifts them |
| Perspective | exact (nothing is raised) | exact only for parallel projection; at fov 25 the local view angle varies ±6.6° over the fit board, ±12.5° over the screen, so the shift error is up to ±0.3h when zoomed [C] | exact |
| Picking | unchanged | needs a shifted lookup per kind | level-plane rule (§4.1), exact |
| Figures | at h 0 | at `project(p, h)` with a small mismatch vs the painted shift | at `project(p, h)`, exact |
| Height read | weak: reads as a drop shadow; the band eats the far strip of the 1-cell channel | good at fit, drifts when zooming | good; walls change with zoom like real geometry (`zoom2_h02.png`) |
| Flat mode | same picture | same | flat mode stays h 0 (no 3D in flat mode); tests and LT-108 identity unchanged |
| Cost | 0 | 0 | +1 mesh of ~7-11k tris, 0 draw calls (§4.5) |

Recommendation: H3. It is the only option where height is real for picking, figures and every
existing ground draw at once, and it touches one node (`Board3D`) plus the pick and anchor
helpers. H1 stays the flat-mode look if the owner wants flat mode to hint at height. It is
optional, because flat mode is debug and test only.

**Heights per kind:**

| Kind | Height | Why |
|---|---|---|
| ISLAND | `h` (0.2) | buildable high ground (LT-18 §2) |
| ROCK | `1.5 h` (0.3) | filler; a little taller so rock reads apart from land |
| CHANNEL, ENTRY, SEA | 0 | walkable water/flood level; flood never covers islands (LT-18 §2), so a rising flood stays below the cliffs |
| LIGHTHOUSE | 0 | it is a walkable goal; the lighthouse figure is upright |
| today's square kinds | BUILDABLE = `h`, PATH = WATER = 0 | lets the terrace land before MapDef v2 (LT-109) |

Walls: one quad per polygon segment where a cell is higher than its neighbour across that edge.
Its UV samples the top 0.05 cell inside the edge, so the wall carries the top's lit colour
(night, beams and glows included). Vertex colour runs from 0.62 at the top to 0.38 at the foot,
multiplied by the texture. No wall art is needed (see LT-153 in §5).

**h, double/halve** (`t40_h0.1.png`, `t40_h0.2.png`, `t40_h0.4.png`): 0.1 reads as a bevel, 0.2
as low cliffs, and 0.4 as plateaus that hide channel cells (§4.2). 0.2 is proposed; the owner
picks (Q2).

## 4. Consequences under b2

### 4.1 Picking on raised tops

Today: `BoardView.unproject` intersects the ray with y = 0, and `cell_at_screen = grid.cell_at`
of that point [R].

Rule (H3): the levels `L` in descending order are `{1.5h, h, 0}`. For each, hit = ray ∩
`y = L`, and `c` = the polygon-exact cell at the hit (D4). The first `c` with `height(c) ≥ L` is
the pick. It returns the top if the ray landed on one. It returns the island if the ray entered
through a wall, because the y = 0 hit is then inside that island. Otherwise it returns the
ground cell. The rule is exact for vertical walls, except for a corner clip shorter than
`Δh·tan θ` ≈ 0.08 cell. Cost: at most 3 rays and 21 point-in-polygon tests per click.

- Only `cell_at_screen` uses it. `unproject` stays the y = 0 hit, because zoom-to-cursor, drag
  and pan clamps are camera math on the ground plane and must not jump at coasts.
- Enemy and tower-glyph picks (LT-128 §5 steps 1-2) are unchanged, since they use anchors, and
  anchors gain the height (§4.4).
- Flat mode: all heights are 0, so the rule reduces to today's.

Alternatives:
- (b) Pick on y = h for island cells only, ignoring walls. A click on a wall then picks the
  channel in front of it, which looks wrong.
- (c) Render an id buffer. This costs a pass and is not needed for 3 levels.

### 4.2 Far channels hidden by near islands

An island of height `h` hides a strip `h·tan θ` deep of the channel behind it, where θ is the
local view angle from vertical. At 40°/25° fit, θ is 34-47° over the board, so at h 0.2 that is
0.13-0.21 cell [C]. Measured over all walkable cells of seed 3 (24x16) [P]:

| h | feet hidden (centre point not visible) | strip at θ 47° |
|---|---|---|
| 0.1 | 0 / 83 | 0.11 |
| 0.2 | 0 / 83 | 0.21 |
| 0.4 | 5 / 83 (tilt 40), 4 (35), 1 (30) | 0.43 |

At zoom 2.5 on 32x18 with h 0.2, 2 of 115 feet are hidden. Those are cells off the top of the
screen, at view angles above 47°. Once panned into view their angle drops, so this count is a
pessimistic bound.

- **Figures** are on the root canvas after the 3D pass, with no depth test (LT-128 §1, LT-142
  §6.4). An enemy in a channel just behind an island is drawn over the island's top edge. The
  body is centred at the foot, ≥ 0.5 cell behind the wall, while the hidden strip is ≤ 0.21. The
  overlap is therefore a few px of the body's lower edge over the cliff lip, which reads as
  "standing behind a low wall". Accepted for h ≤ 0.2.
- **Ground marks in the hidden strip** (foot ring, slow mark, route line) are hidden by the
  mesh, as real geometry would hide them. The route line runs through cell centres and stays
  visible (0 hidden feet at h ≤ 0.2).
- Alternatives:
  - Depth-tested figures (Sprite3D) were rejected by LT-142 (draw calls, CPU tint).
  - Fade or outline figures behind cliffs. This is not needed at h 0.2. Revisit only if
    `h ≥ 0.3` is chosen.

### 4.3 Tilt/fov re-pick

The probe measures each cell's visible pick run along the screen column through its centre,
using the §4.1 rule. That is the vertical tap target. It is taken over the 3 farthest text rows
with walkable cells, on seed 3, p1_small 24x16 hex, at fov 25 and fit zoom, in base px. LT-128
§6's bar is ≥ 20.

| tilt | h | channel min / median | island min / median | feet hidden |
|---|---|---|---|---|
| 30° | 0 | 24.2 / 29.0 | 21.8 / 28.5 | 0 |
| 30° | 0.1 | 22.2 / 29.0 | 21.2 / 28.5 | 0 |
| **30°** | **0.2** | **20.5 / 29.0** | **20.2 / 28.5** | 0 |
| 30° | 0.4 | 16.8 / 29.0 | 18.2 / 27.5 | 1 |
| 35° | 0 | 22.2 / 26.2 | 19.8 / 26.0 | 0 |
| 35° | 0.1 | 20.0 / 26.2 | 19.5 / 26.0 | 0 |
| 35° | 0.2 | 18.0 / 26.2 | 18.5 / 25.8 | 0 |
| 35° | 0.4 | 14.0 / 26.2 | 16.2 / 25.0 | 4 |
| 40° (shipped) | 0 | 20.0 / 23.8 | **18.0** / 23.5 | 0 |
| 40° | 0.1 | 18.0 / 23.8 | 17.5 / 23.5 | 0 |
| 40° | 0.2 | 15.8 / 23.8 | 16.2 / 23.0 | 0 |
| 40° | 0.4 | 11.2 / 23.8 | 14.0 / 23.0 | 5 |

Other maps and zooms [P]:
- 32x18 (p1_large) at 40°/25°: flat 15.8 / 19.2, h 0.2 12.5 / 16.0. At zoom 2.5 with h 0.2 it
  is 24.2 / 30.8, so it passes the LT-128 bar for 32x18, which is set at ZOOM_MAX.
- 24x16 at 40° with h 0.2: zoom 2 gives 24.2 / 38.8 and zoom 2.5 gives 26.8 / 44.0.

Findings:
- **The shipped 40°/25° fails the bar on hex 24x16 even flat** (island minimum 18.0).
  LT-128 §15 measured 21.3 on the 24x14 *square* harbour. A hex row is 0.866 cell tall and the
  map has 16 rows, so the board is smaller. This is new and independent of height.
- Height costs about 2 px of far-row minimum per 0.1 cell at 40°. Medians do not move: only
  channel cells directly behind an island lose height.
- Islands lose less, because a top gains its own wall as pick area.

Options (Q3):
- **(a) 30°/25°, h 0.2 (Recommended):** the only measured pair that keeps both minima ≥ 20 on
  24x16 at fit. Risk: more top-down. Walls are ~22 % shorter on screen (sin 30 / sin 40), so
  height reads a bit weaker (`t30_h0.2.png` against `t40_h0.2.png`). The board is taller at fit,
  401 against 359 px on the square harbour (LT-128 §15).
- **(b) Keep 40°/25°, h 0.2, lower the far-row bar to 16 px at fit** and rely on zoom
  (Ctrl+wheel, pinch, +/-, LT-128 Q1) for far-row barricades. Risk: the far row is ~16 px at
  fit, below what LT-128 set as tappable. 32x18 needs zoom in any case.
- **(c) 35°/25°, h 0.1:** 20.0 / 19.5, at the bar. Risk: the height is subtle (bevel-like).

### 4.4 Figures on tops

- One surface rule for everything that stands on the ground:
  `BoardView.surface_h(p)` = the height of the cell under `p`, and always 0 in flat mode. A new
  `on_surface(p, h := 0.0)` returns `project(p, surface_h(p) + h)`. `project(p, h)` stays
  absolute for flyers and arcs.
- `EntityLayer.tower_anchor(cell)` (through `BoardView.cell_centre`) and `body_anchor(p)` call
  `on_surface`. Draw, pick (`Board.tower_at_screen`, `enemy_at_screen`) and fx endpoints already
  share these anchors (LT-128 §3.1, I2), so one change moves all three together.
- FxLayer calls `view.project(...)` directly at 13 sites [R, fx_layer.gd 484-767]. Endpoints at
  a tower or an enemy go through the anchors. Arcs (lift, shell) start and end at
  `on_surface` and peak in absolute height.
- Flyers keep an absolute altitude ≥ `1.5h`, so they do not hop at coasts.
- `depth` and `figure_scale` take the 3D point (`p`, `surface_h(p)`). The sort barely changes,
  but it stays consistent.
- `BoardProjection.fit` bounds the map at `y = 1.5h` as well as `y = 0`, so the raised far edge
  is not clipped at the top of the fit rect (~5 px at h 0.2) [C].
- `fig_h0.png` shows the error this rule removes: towers drawn at h 0 stand 0.2 cell below
  their plates.

Alternative: make `project(p, h)` add `surface_h(p)` itself. That is one edit instead of about
6, but it silently lifts flyers and every absolute arc over islands. Rejected: an explicit role
is easier to review (LT-126 roles).

### 4.5 Draw cost

Prototype [P]:
- 46 draw calls with the flat `PlaneMesh` and 46 with the terrace. The terrace is 1 mesh.
- Primitives go from 9.5k to 16.9k on 24x16 (terrace 7,374 tris) and to 24.5k on 32x18
  (terrace 10,978).
- The map array in the SubViewport also grows: 4-6 → 12 tris per cell with D1 (a), and
  stays 1 draw (LT-143).
- Frame time was not measured. Both bench rounds ran at load average 452-512
  (`uptime` 20:46-20:48). The arms read plane 9.18 / 9.71 and terrace 12.91 / 7.73 ms per frame:
  the noise is larger than any difference. The whole batch took real 797 s for user 219 s,
  sys 36 s, so the process was waiting most of the time.

Estimate [I]:
- The terrace adds no draw call, no texture and no shader.
- Fragment work: about one board footprint at window resolution, as the plane today, plus the
  wall faces (≈ +5-10 % of the board's screen area at h 0.2), all unshaded with one texture
  fetch.
- The SubViewport's 2D pixel budget, the light loop that LT-142 names as the cost, is
  unchanged (LT-128 §7).
- Expected: within noise of the plane on every target, web at s 0.5 included.

## 5. Constraints for parallel work

**LT-144 (tower glow as additive sprites):**
- Ground glows draw in the SubViewport at flat board px around `grid.centre(cell)`. **Never add
  a height offset by hand**: the terrace lifts them onto the top, and walls pick up glow from
  the edge texels.
- A glow that is upright (on the root canvas, around the figure) anchors at
  `EntityLayer.tower_anchor`, which will include `surface_h` (§4.4). Do not call
  `view.project(centre)` directly.
- Keep the glow sprites in one atlas or texture, drawn in one layer pass, so the batching of
  LT-142 §3 holds.

**LT-153 (brushwork art):**
- Ground art is drawn top-down, flat, not angled: the plane and terrace foreshorten it.
- Tile art cannot be per-cell squares or hexes. Cells are jittered 12-gons, so terrain texture
  is sampled in world space (UV = ground xz × scale) per terrain kind. The polygon then only
  clips it, and seams do not show.
- Walls need no art. They reuse the top's edge texels × shade. A wall strip texture is a
  possible later addition (UV u along the coast length, v down the wall); keep it optional.
- Upright figure art has its foot anchor at the bottom centre. It is drawn as seen from about
  30-40° elevation, the tilt chosen in Q3, and the base must not depend on the cell's shape.
- Colour: island top and channel values must keep their contrast at night ambient. The faint
  land seam (alpha 0.16) is the first thing to vanish, so LT-152 checks it.

## 6. Owner questions

1. **D1/D2 polygon look:** "Hex + shared jitter of corners and edge midpoints, 0.15 / 0.08
   (Recommended)". Other options: corners only; real Voronoi of jittered sites.
2. **D5 height model and h:** "Terrace mesh, h 0.2, rock 0.3 (Recommended)". Other options:
   painted cliff band (H1); terrace at h 0.1; terrace at h 0.4.
3. **Tilt/fov with height (§4.3):** "30°/25°, h 0.2 (Recommended)". Other options: keep
   40°/25° and relax the far-row bar to 16 px with zoom; 35°/25° with h 0.1.
4. **D3 seams:** "Faint on land, none on water, firm coast (Recommended)". Other options: every
   edge 1 px; coast only.
5. **D4 picking:** "Exact by jittered polygon (Recommended)". Other option: hex `cell_at`.

**Owner decisions (2026-11-29)**, after the full screenshot gallery:
1. D1/D2: "(a) углы + середины рёбер (Recommended)", "0.15 / 0.08 (Recommended)".
2. D5: "Terrace, h 0.2, скалы 0.3 (Recommended)".
3. Tilt/fov: "Решить после F5". 30°/25° is provisional; F5 re-runs the sweep in the game and
   the owner picks then.
4. D3: "(a) бледные на суше (Recommended)".
5. D4: "Точно по полигону (Recommended)".
6. Board art beyond this note (owner, LT-153): these islands are approximate; the final design
   is drawn (islands exported as tiles/sprites and refined in brushwork after map formats are
   approved, LT-158 / BRU-98).

## 7. Follow-up implementation cut (draft; no tracker tasks created)

Each task gets one design-free code slice from this note, plus tests and verify.

| # | Task | Code footprint | Tests | Verify |
|---|---|---|---|---|
| F1 | **Jittered cell look** (D1-D3): `scenes/board/cell_look.gd` (polygon per cell, seeded, hex only); `MapLayer.build_tris` uses it; seams and tint rules; selection/hover outlines follow it | ~150 lines new, ~40 changed in `board.gd`, `board_view.gd`, `overlay_layer.gd` | shared corners and midpoints equal across neighbours; every corner/midpoint ≥ 0.20 from the centre; deterministic per seed; square maps byte-identical (LT-108 identity); controls: drop the shared-midpoint sign rule, seed ignored | screenshot hex map, flat + b2 |
| F2 | **Polygon-exact picking** (D4) in `BoardView.cell_at_screen` | ~25 lines | a point just inside a jittered bulge picks the drawn cell, not the hex one; control: revert to `grid.cell_at` | headless only |
| F3 | **Terrace mesh** (D5): `Board3D` builds an `ArrayMesh` from the cell look and per-kind heights (BUILDABLE/ISLAND/ROCK raised); walls with edge-texel UV and shade; `BoardPlane` kept for h = 0 | ~140 lines in `board_3d.gd` + a pure `terrace_builder.gd` | vertex heights per kind; a top vertex's UV equals the plane UV at that xz; walls only on drops and only once; tri count formula; control: walls on both sides, UV unshifted | screenshot b2 day and night; draw calls equal to the plane |
| F4 | **Height-aware view** (§4.1, §4.4): `surface_h`, `on_surface`, multi-level `cell_at_screen`, anchors, fx endpoints and arcs, flyer altitude, `depth`/`figure_scale` with h, `fit` with the raised edge | ~60 lines over `board_view.gd`, `entity_layer.gd`, `fx_layer.gd`, `board_projection.gd`, `board.gd` | pick on a top, on a wall (gives the island), on the visible strip behind an island (gives the channel); anchor moves with h and the pick follows (the I2 test); flat mode unchanged; controls: one level only, anchors at h 0 | screenshot b2 zoom 2: figures on plates |
| F5 | **Sweep + pick** (Q3 re-run in the game): the §4.3 table regenerated from the real game on a hex map (needs a v2-loadable map or a hex fixture), plus a 3 s pan capture for shimmer at the picked tilt | measure only | none | owner picks tilt/fov/h |

Order: F1 → F2 (F2 needs F1's polygons). F3 needs F1. F4 needs F3. F5 runs after F4.
F1-F4 do not need MapDef v2 (LT-109): heights map from today's kinds. They show on the hex
v2 maps once those load.

Dependencies:
- **LT-150 (measure b2 FPS)** does not depend on this cut for draw calls: the terrace adds 0
  draw calls and the SubViewport budget is unchanged. It should still run **after F3**, so the
  number it pins includes the mesh the game will ship. If it runs before, F3's verify adds a
  plane-vs-terrace A/B on a quiet machine. The A/B is cheap, and it needs an observation where
  the arms differ (primitives 9.5k against 16.9k).
- **LT-152 (pin light values)** depends on **F1 and F3**. Pinned light values should be judged
  on the final tops, wall shade and seams, and the night contrast of the faint seam and of the
  walls (0.38-0.62 shade) is part of what it pins. If LT-152 runs first, its values are
  re-checked after F3.

## 8. Method and limits

- Probe: for each cell, step the screen column through its projected centre at 0.25 px over
  ±60 px, apply §4.1 with polygon-exact cells, and count the run that picks the cell. "Flat" is
  the same scan with one level at 0. Seed 3 only (p1_small) and seed 3 large. The minima depend
  on the map; the medians and the trend per 0.1 h are the robust part.
- The prototype's camera is `BoardProjection` with `fit(bounds, Rect2(0, 48, 896, 560))`, the
  game's fit rect left of the side panel, and `distance /= zoom` with no re-target.
- Not verified: shimmer under pan (ViewportTexture has no mipmaps, LT-128 §6), night lighting
  on walls, a real game frame (the game cannot load v2 maps), and frame time (the machine was
  under load).

## Screenshots

All at base 1200x675, cropped to the board. Seed 3, p1_small 24x16 hex, fov 25.

| | |
|---|---|
| Plain hex, flat | ![](LT-149/look_plainhex_flat.png) |
| D1 (a), flat (h 0) | ![](LT-149/look_voronoi_flat.png) |
| D2 jitter 0.08 / 0.04 | ![](LT-149/look_j008.png) |
| D2 jitter 0.30 / 0.16 | ![](LT-149/look_j030.png) |
| D3 every edge | ![](LT-149/seams_all.png) |
| D3 coast only | ![](LT-149/seams_none.png) |
| **Proposed: 40°, h 0.2, seams (a)** | ![](LT-149/t40_h0.2.png) |
| 40°, h 0.1 | ![](LT-149/t40_h0.1.png) |
| 40°, h 0.4 | ![](LT-149/t40_h0.4.png) |
| 35°, h 0.2 | ![](LT-149/t35_h0.2.png) |
| **30°, h 0.2 (Q3 recommended)** | ![](LT-149/t30_h0.2.png) |
| 30°, h 0.4 | ![](LT-149/t30_h0.4.png) |
| Figures at h 0 on raised tops (the error §4.4 removes) | ![](LT-149/fig_h0.png) |
| 40°, h 0.2, zoom 2 (drape: ring steps at cliffs, plates on tops) | ![](LT-149/zoom2_h02.png) |
| D1 (a), flat: this is `look_voronoi_flat.png` above (corners 0.15, midpoints 0.08, h 0) | ![](LT-149/look_voronoi_flat.png) |
| D1 (a), 40°, h 0.2 (same proto build as the D1 (b)/(c) rows; differs from `t40_h0.2.png` only in seams on the map border) | ![](LT-149/d1a_h02.png) |
| D1 (b) corners only (0.15, no midpoints), flat | ![](LT-149/d1b_flat.png) |
| D1 (b) corners only, 40°, h 0.2 | ![](LT-149/d1b_h02.png) |
| D1 (c) real Voronoi of jittered sites (site jitter 0.2 per axis; bisectors of sites within 2 steps; edge cells bounded at 0.75), flat | ![](LT-149/d1c_flat.png) |
| D1 (c) real Voronoi, 40°, h 0.2 | ![](LT-149/d1c_h02.png) |
| D3 (a) faint on land, none on water, firm coast, at night tone (proto ambient 0.42/0.47/0.62, not the game's value) | ![](LT-149/night_seams_faint.png) |
| D3 (b) every edge 1 px, night tone | ![](LT-149/night_seams_all.png) |
| D3 (c) coast only, night tone | ![](LT-149/night_seams_none.png) |
| D4 pick, zoom 2.5, h 0: cyan = hex outline (what hex `cell_at` picks), white = jittered polygon (what is drawn), red = screen points where the two picks differ (D4 (b) picks the wrong cell there; D4 (a) does not) | ![](LT-149/d4_pick.png) |
| p1_large 32x18, 40°, h 0.2 | ![](LT-149/large_t40_h02.png) |
