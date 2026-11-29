# LT-142: do we use Godot well for a 2.5D game? (rendering spike, slice S1)

Status: research only. No production or test code changed. The measurement probe is a
throwaway `-s` script kept outside the repo (appendix A).

Build: branch `docs/LT-142-godot-rendering-spike` @e4b9d40 (0.16.0), Godot 4.7.2 stable,
GL Compatibility, Intel Iris Plus (OpenGL 4.1 INTEL-24.5.8), boot-fit window 2400x1350 px.

Every claim below carries one of these tags:

- **[R]** read in this repo (file:line given).
- **[S]** read in the Godot 4.7-stable source (file given).
- **[D]** read in the official Godot docs or release notes (URL given).
- **[M]** measured in this slice (section 2.2).
- **[I]** inference from the above; not measured.
- **[O]** opinion.

## 0. Short answer

1. **The suspicion "we imitate 2D through 3D" is wrong for today's game.** The shipped code
   has no 3D node, no SubViewport, no sprite, no texture asset: it is pure 2D immediate-mode
   drawing (`_draw`) plus 2D lights and three canvas shaders [R, section 1]. The 3D plane
   exists only in the unmerged prototype branch `proto/LT-64-views`.
2. **But we do use the 2D renderer badly, in two specific ways:**
   - **~89 % of the draw calls are the static map and the fog**, because they are drawn as
     one `draw_colored_polygon` per tile and per grid-line segment, and Godot never batches
     polygons. Measured: 2087 draw calls a frame, 1683 of them the map layer, ~176 the fog
     [M]. This came with LT-108 (rect tiles became polygons); before it the same board was
     ~720-835 draws (LT-62).
   - **Every lit pixel of the board runs a loop over up to 15 lights, at full Retina
     resolution**, because each board layer is one canvas item spanning the board, and Godot
     assigns lights per item, not per pixel [S]. Twelve of the 15 are small tower glows.
3. **Which of the two costs the frames is not settled.** Both timing runs of this slice ran
   on a machine at load 72-420 (other agents), and their fps hints contradict each other
   (section 2.2, appendix B). The draw-call numbers do not depend on load and are firm. Also
   firm in direction: with the board hidden the same run went from ~5 to 48 fps, so the board,
   not the UI, is the cost.
4. **LT-128: keep (b2), with changes** (section 6). The most important one: the SubViewport's
   pixel size is the main cost lever of the whole board, and the LT-64 section 8.1 plan to
   draw upright figures inside the SubViewport does not work as written.

## 1. What the repo does today, per layer

Scene tree, all built in code (`scenes/main.tscn` is one `Node2D` with a script):

```
Main (Node2D)
  Game (Node2D)                          scenes/game.gd:80-127
    Darkness (CanvasModulate)            scenes/lighting.gd:88-92
    Board (Node2D)                       scenes/board.gd:96-113
      MapLayer (Node2D, _draw)           scenes/board.gd:285-321
      PhantomLayer / EntityLayer / FxLayer / OverlayLayer (Node2D, _draw)
      Lighting (Node2D)                  scenes/lighting.gd:105-127
        SeaFog (Node2D, _draw + ShaderMaterial)
        PointLight2D x up to 15
    SanityFx (Node)
      SanityScreen (CanvasLayer 1): BackBufferCopy + ColorRect with ShaderMaterial
    UI (CanvasLayer): Hud, RelicTokens, SidePanel, EndScreen (Control nodes)
```

| Layer | Nodes | How it draws | Redraw | Shader / light | Evidence [R] |
|---|---|---|---|---|---|
| Map | 1 `Node2D` | per cell: 1 `draw_colored_polygon` fill + 4 `draw_colored_polygon` outline quads; 336 cells | only when the map changes | lit by all lights | `scenes/board.gd:297-321`, `scenes/board/board_view.gd:238-246` |
| Sea fog | 1 `Node2D` | 1 polygon per water cell | never after the first draw | `sea_fog.gdshader`: 2 x 4-octave value noise per pixel, lit | `scenes/lighting.gd:110-117, 362-369`, `shaders/sea_fog.gdshader:34-50` |
| Entities | 1 `Node2D` | `draw_circle`, `draw_arc`, `draw_rect`, `draw_line`, `draw_string`, depth-sorted in one `_draw` | every frame | lit | `scenes/board/entity_layer.gd:98-143, 221-424` |
| Fx | 1 `Node2D` | `draw_line`, `draw_polyline`, `draw_circle`, `draw_colored_polygon` | every frame | lit | `scenes/board/fx_layer.gd:343-748` |
| Phantom, overlay | 1 `Node2D` each | same primitives | every frame | lit | `scenes/board/phantom_layer.gd:21`, `scenes/board/overlay_layer.gd:14` |
| Lighting | `CanvasModulate` + `PointLight2D`: 1+ beams, lighthouse glow, flare, up to 12 tower lights (`MAX_TOWER_LIGHTS`), all additive, no shadows, no occluders | engine | positions synced every frame | beam texture rect is 32x32 cells (reach 16), so it covers the whole 24x14 board | `scenes/lighting.gd:40, 130-136, 203-296`, `data/economy.json:19` |
| Sanity fx | `CanvasLayer` + `BackBufferCopy` (board rect) + `ColorRect` | 1 quad | engine | `sanity_screen.gdshader`: 3 screen-texture reads per pixel, blending off | `scenes/sanity_fx.gd:55-77`, `shaders/sanity_screen.gdshader:39-41` |
| UI | `Control` tree on a `CanvasLayer` | theme drawing; `SanityBar._draw` | event-driven (LT-78) | `ui_jitter.gdshader` (vertex only) on 11 HUD controls | `scenes/game.gd:98-121`, `ui/hud.gd:214-218` |

Facts that matter for the rest of the note:

- **Whole-board redraw every frame.** `Game.advance` calls `board.queue_redraw()` each frame
  (`scenes/game.gd:182`), and `Board._draw` queues all four dynamic layers
  (`scenes/board.gd:272-279`). Static towers are re-issued with the moving enemies. [R]
- **No 3D, no SubViewport, no sprites.** `grep` for `SubViewport|Camera3D|Node3D|Sprite3D|
  MeshInstance|MultiMesh|CanvasGroup|Sprite2D|TileMap|Particles|LightOccluder|Camera2D` over
  `scenes ui io sim` finds only three comments in `board_view.gd`. The repo tracks no image
  asset outside `docs/` and `addons/`. Light textures are generated at run time. [R]
- **Resolution.** Stretch mode is `canvas_items` (`project.godot`), so the 1200x675 canvas is
  rasterised at window resolution: 2400x1350 px in the boot-fit window, 4x the base pixel
  count. All lighting and shader cost is paid per window pixel [D, "The engine computes 2D
  lighting and shadows at the Viewport's pixel resolution",
  https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html].
- **A misleading comment.** `scenes/board.gd:282-283` says the map's "draw commands are cached
  by the engine and re-issued only on set_map". True for the command list (GDScript runs
  once), but the renderer still executes every cached command every frame: a static `_draw`
  saves script time, not draw calls and not pixels. [S, `_record_item_commands` walks
  `p_item->commands` each frame, `drivers/gles3/rasterizer_canvas_gles3.cpp`]

## 2. Where the frame time goes

### 2.1 Why ~1950 draw calls

Godot's batching rules, read from the 4.7-stable source [S]
(`drivers/gles3/rasterizer_canvas_gles3.cpp`, `_record_item_commands`;
`servers/rendering/renderer_canvas_cull.cpp`; `scene/main/canvas_item.cpp`):

| `_draw` call | Canvas command | Batched? |
|---|---|---|
| `draw_rect` (filled), `draw_texture*`, `draw_string` glyphs | `CommandRect` | yes, while the texture, filter, repeat, blend mode and command type stay the same |
| `draw_line` (also each dash of `draw_dashed_line`) | `CommandPrimitive` | yes, with neighbours of the same point count and texture |
| `draw_colored_polygon`, `draw_polygon` | `CommandPolygon` | **never**: "Polygon's can't be batched, so always create a new batch" |
| `draw_circle` | `canvas_item_add_circle` -> `canvas_item_add_ellipse` -> `CommandPolygon` | **never** |
| `draw_polyline`, `draw_arc` (a polyline) | `CommandPolygon` | **never** |
| `draw_mesh`, `draw_multimesh` | `CommandMesh` / `CommandMultiMesh` | never, but a whole mesh is 1 call |

Other batch breakers in the same function: a change of texture, texture filter or repeat,
blend mode, material/shader, clip, and a switch between lit and unlit (`DISABLE_LIGHTING`
specialization). The light *set* is per-instance data and does not break a batch. The same
"Polygon's can't be batched" line is in the RenderingDevice renderer
(`servers/rendering/renderer_rd/renderer_canvas_render_rd.cpp`), so Mobile and Forward+ do
not help here. [S]

Applied to the map: 336 cells x (1 fill + 4 outline quads) = 1680 polygons, plus 2 inset
fills, the sea rect and one glyph. Predicted ~1684; measured 1683 [M]. LT-108 (commit
1659efd, 2026-11-21) replaced `draw_rect` tiles with these polygons [R, `git show 1659efd --
scenes/board.gd`]. Before it, LT-62 saw 720-835 draws; that older number fits the old code's
filled rect + outline alternation breaking the batch twice per cell (336 x 2 = 672) [I].

Draw calls by layer, 24 towers, wave 1, night [M]:

| Arm | Draw calls (median) | Delta vs base |
|---|---|---|
| base | 2087 | - |
| map layer hidden | 404 | -1683 (81 %) |
| fog hidden | 1911 | -176 (8 %; the map has 174 water cells [R, `data/map.json`], the rest is enemies coming and going) |
| map and fog hidden | 221 | -1866 (89 %) |

The remaining ~220 are entities, fx, UI and lights. Each enemy is 2-6 unbatchable polygons
(body circle, outline arcs, markers) plus batched HP rects [R, `entity_layer.gd:341-393`].

LT-64 section 7.3 called ~1950 "the firm number" and noted that the 3D plane adds none.
Both are true, but the number itself is a regression from LT-108 that no one questioned.

### 2.2 The timing run of this slice (weak: machine under heavy load)

Method: `godot --path . -s probe142.gd -- --mute --sandbox --seed=4242 --towers=24`. The
probe builds 24 towers (rifleman/harpooner alternating on the buildable cells nearest the
path), calls the wave, waits until t = 10 s, then toggles one thing per arm (1 s settle + 3 s
sample) by `visible` only. No code is patched. It records the wall-clock frame interval,
`RENDER_TOTAL_DRAW_CALLS_IN_FRAME` and window focus.

Machine state: `uptime` load averages **196.24 / 59.85 / 24.77** at the start and
**116.67 / 71.01 / 32.63** at the end (other agents' runs). `/usr/bin/time -p`:
real 88.54, user 32.08, sys 15.31, so the process ran ~47 s of 88 s and waited the rest;
at this load the wait cannot be split between GPU and CPU starvation.

| Arm | Focused share | fps median | p90 ms | Draws | Window |
|---|---|---|---|---|---|
| base | 1.00 | 6.6 | 275 | 2087 | 2400x1350 |
| map hidden | 1.00 | 4.6 | 256 | 404 | 2400x1350 |
| fog hidden | 1.00 | 6.7 | 311 | 1911 | 2400x1350 |
| map and fog hidden | 1.00 | 18.4 | 64 | 221 | 2400x1350 |
| window halved | 1.00 | 13.8 | 122 | 2074 | 1200x674 |
| base (repeat, end) | 1.00 | 6.8 | 242 | 2074 | 2400x1350 |

Discarded: five arms (lights off, sanity screen off, entities/fx off, UI off, board off) lost
window focus (share 0.00-0.15) and ran in macOS's non-presenting "fast mode" (69-145 fps,
draw counter frozen at 2079), the LT-62 effect. Also not recorded: the day/night factor per
arm; the wave may have ended before the last arms (live enemies 0), so the two base arms may
not have the same lights on.

What this run can and cannot say:

- Firm [M]: the draw-call table of 2.1.
- Hint only [M, load 117-196, 24-52 frames per arm]: hiding the map alone (1683 fewer draw
  calls) did **not** raise fps; a quarter of the pixels gave ~2x; hiding map and fog together
  gave ~2.7x. Taken at face value that points at per-pixel cost (lit fill) more than at
  draw-call count, which is the Godot docs' own test: "compare the frames per second when
  running with a large window, to running with a very small window ... if there is little to
  no increase in FPS, then your bottleneck lies elsewhere" [D,
  https://docs.godotengine.org/en/stable/tutorials/performance/gpu_optimization.html].
- Not explained: why "map hidden" and "fog hidden" each change nothing while both together
  change a lot. It may be noise at this load. It needs a quiet rerun before anyone builds on
  it.
- The rerun (appendix B) did **not** reproduce these hints: there the half window was not
  faster and an unlit map and fog changed nothing. Treat every fps number of this slice as
  noise except the board-hidden arm.

### 2.3 What the earlier notes already established (not re-measured)

- Script time is small: `Board._draw` 1.0-4.3 ms, all node `_process` ~2 ms, of a 25 ms
  frame; "the rest is render + present (render CPU 11-16 ms per frame)" (LT-38, LT-62).
- The process is CPU-busy, not waiting, in quiet focused runs: user+sys ~123 s of 197 s
  (LT-62), ~70-85 s of ~108 s (LT-127). A frame dominated by driver CPU time fits the docs'
  description of too many API calls ("a large proportion of CPU time is being spent in the
  graphics driver", https://docs.godotengine.org/en/stable/tutorials/performance/cpu_optimization.html)
  but also fits Apple's OpenGL driver doing work per lit pixel setup; the notes do not
  separate them. [I]
- fps fell from 37-46 (LT-62, 720-835 draws, 5-15 towers) to 15-19 (LT-127, ~1950 draws, more
  towers). Two things changed between them: LT-108's polygons and the tower count (more tower
  lights, up to the cap of 12). The notes cannot tell which did it. [I]
- The sanity screen pass costs 2-3 fps in madness; everything else sanity-related is noise
  (LT-62).

### 2.4 The per-pixel light loop

[S] `drivers/gles3/shaders/canvas.glsl`: the fragment shader loops `for (i < light_count)`
with "Max 16 lights"; for each light it transforms the vertex into light space and, if the
pixel is inside the light's texture rect, samples the light atlas. `light_count` is set per
canvas item from every light whose rect intersects **the item's** rect
(`rasterizer_canvas_gles3.cpp`, `_record_item_commands`).

Consequence [I]: the map, fog, entity and fx layers are each one board-sized item, so every
pixel of each of them iterates over all visible lights (2 + flare + up to 12 tower lights at
night), although a tower light (radius 2.2 cells) reaches under 2 % of the board. The beam's
texture rect covers the whole board, so it costs one atlas read on every lit pixel. Overdraw
multiplies it: sea rect, then tile, then grid quad, then fog, then entities, each lit, at
2400x1350.

The docs name the cheap alternative: additive sprites "are much faster to render, since they
don't need to go through a separate rendering pipeline", at the price of not casting shadows
and not lighting dark areas accurately [D,
https://docs.godotengine.org/en/stable/tutorials/2d/2d_lights_and_shadows.html]. This game
uses no shadows or normal maps [R], so only the look differs.

## 3. What Godot 4 offers for this kind of game

| Topic | What holds | Tag | Use here |
|---|---|---|---|
| Canvas batching | rects and same-shape primitives batch; polygons, circles, arcs, polylines and meshes never do (2.1) | [S] | the central fact of this note |
| `_draw` vs `Sprite2D` nodes | a `Sprite2D` is a `CommandRect`; so is `draw_texture_rect_region`. Batching depends on command type and texture, not on node vs `_draw` | [S] | keep the one-`_draw`-per-layer design; when art arrives, draw from one atlas so a whole layer is a few batches. Nodes per enemy would add scene-tree cost and need Y-sort, with no batching gain [O] |
| Texture atlas | a texture change breaks a batch | [S] | one atlas per layer for enemies, towers, markers, glyph plates |
| 2D meshes | `draw_mesh` / `MeshInstance2D` draw an `ArrayMesh` in one call | [S], [D] https://docs.godotengine.org/en/stable/tutorials/2d/2d_meshes.html | the static map and the fog: 1 call each instead of ~1870 |
| `MultiMeshInstance2D` | one call for many instances of one mesh | [D] https://docs.godotengine.org/en/stable/classes/class_multimeshinstance2d.html | not needed at ~60 enemies; an option for thousands |
| `CanvasGroup` | draws its children into a buffer, then that buffer with a shader | [D] https://docs.godotengine.org/en/stable/classes/class_canvasgroup.html | an extra full pass; no use for performance here [O] |
| `Light2D` | lights are chosen per item (max 16), looped per pixel; cost grows with light size and viewport pixels | [S], [D] | few big lights are fine; many small lights on a board-sized item are the worst case |
| `LightOccluder2D`, shadows | not used today | [R] | keep it that way unless the design asks for cast shadows |
| Canvas shaders | per-pixel cost at viewport resolution; "Reading textures is an expensive operation" | [D] gpu_optimization | the fog's 32 hash evaluations per water pixel could be 2 reads of a tiling noise texture [O, unmeasured] |
| Screen-reading shaders | `hint_screen_texture` needs a back-buffer copy; `BackBufferCopy` with a rect limits it | [D] https://docs.godotengine.org/en/stable/tutorials/shaders/screen-reading_shaders.html | already done (LT-62 P3) |
| `queue_redraw` | a redraw re-runs GDScript and rebuilds the command list; it does not change the GPU work of an unchanged list | [S] | splitting static towers from moving enemies saves ~1-2 ms of script, no draw calls |
| Culling | canvas items are culled by their rect as a whole | [S] | irrelevant at this board size; relevant only if the map is chunked for light culling |
| Renderer | Compatibility: "Older or low-end", OpenGL, the only choice for web; Mobile on old hardware is "slower than Compatibility"; MSAA 2D and HDR 2D are not in Compatibility | [D] https://docs.godotengine.org/en/stable/tutorials/rendering/renderers.html | stay on Compatibility |
| Metal on macOS | the 4.4 Metal backend was "currently limited to Apple Silicon (ARM) devices" | [D] https://godotengine.org/releases/4.4/ | on the Intel Mac, Mobile/Forward+ would run over Vulkan/MoltenVK; whether 4.7 changed that was not checked |
| RD 2D batching | since 4.4 the other backends batch too ("Previously ... only available in the Compatibility renderer") | [D] same page | no gain from switching: polygons are unbatched there as well [S] |
| SubViewport | renders every frame it is shown unless `UPDATE_ONCE`/`NEVER`; "Disabling 3D is slightly faster and uses less memory"; gets no input unless under a `SubViewportContainer` | [D] https://docs.godotengine.org/en/stable/tutorials/rendering/viewports.html | section 6 |
| 3D in Compatibility | no decals ("Not supported"); 8 omni + 8 spot lights per mesh; automatic instancing "is only implemented in the Forward+ renderer" | [D] renderers page, https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html | each `Sprite3D` is its own draw call; decals are not an option for ground rings |

## 4. Options for the angled view

| | (b2) 2D board in a SubViewport on a plane, `Camera3D` | (a) 2D canvas transform (LT-110) | (b1) real 3D scene: `Sprite3D` billboards, 3D lights | (c) isometric/oblique `TileMapLayer` + angled art |
|---|---|---|---|---|
| Perspective | yes | no (affine only) | yes | no |
| Board cost | board pixels = SubViewport size, **independent of the window**; plus one textured quad | unchanged from today (window pixels) | 3D lights and materials; no 2D batching; 1 draw call per sprite in Compatibility [D] | 2D, batched tiles |
| Lights, fog, sanity | 2D versions kept inside the SubViewport | kept (lights foreshorten, verified in LT-64 7.1) | rebuilt; no decals in Compatibility [D] | kept |
| Ground rings, auras | free: drawn flat, the plane foreshortens them | free under the transform | decals (unsupported) or mesh rings | stay circles unless drawn as ellipses by hand |
| Upright figures | must live **outside** the board texture (section 6.2) | a sibling layer through `project()` | native billboards | sprites with foot anchors, Y-sort |
| Picking | ray-plane hit -> board px -> cell; figure rects first | affine inverse | ray-plane; figure rects first | `local_to_map` |
| Text and thin lines | resampled by the plane; soft when the SubViewport is smaller than its screen footprint; no documented mipmaps for the viewport texture | sharp | sharp (screen-space labels) | sharp |
| Art needed | upright sprites only | upright sprites only | models or billboards, 3D materials | most: angled tiles for generated islands |
| Code cost | medium (LT-64 8.1) | medium (~60 ground sites) | presentation rewrite | low code, high art |
| Web | works; indicative ~3x slower than flat (LT-127), cause not found | same as today | heaviest | same as today |

[O] (b2) stays the best fit: it is the only cheap option with real perspective, and it is the
only one that lowers the board's pixel cost instead of keeping or raising it. (a) is the
fallback if the web check fails. (b1) loses the 2D look pipeline and batching on the weakest
target. (c) pays in art what it saves in code.

## 5. Analogues

| Project | How it renders | Source | Tag |
|---|---|---|---|
| Godot demo "2.5D" (official, Compatibility) | 3D nodes "only exist for math - the camera is 2D and all sprites are 2D"; a 2.5D basis of three `Vector2`s projects positions; custom Y-sort | https://github.com/godotengine/godot-demo-projects/tree/master/misc/2.5d | [D] |
| Godot demo "2D in 3D" (official, Compatibility) | a 2D scene in a `Viewport`, its `ViewportTexture` on a quad's material: the (b2) pattern | https://github.com/godotengine/godot-demo-projects/tree/master/viewport/2d_in_3d | [D] |
| Halls of Torment (shipped, Godot) | "pre rendered" look; per the developer the game is 2D with sprites rendered from Blender models by scripts | https://godotengine.org/showcase/halls-of-torment/ , https://steamcommunity.com/app/2218750/discussions/0/3803901984159893279 (developer statement as summarised by a search result, page not opened), talk: https://media.ccc.de/v/godotfest2025-a-peek-under-the-hood-technical-learnings-from-halls-of-torment (not watched) | showcase [D]; the rest unverified |
| YouTD 2 (open source TD, Godot 4.3) | 2D project, stretch mode `canvas_items`; map/unit technique not read | https://github.com/Praytic/youtd2 (`project.godot` read) | [D] partial |
| Quiver tower-defense template (Godot 4) | "2D tile-based" | https://github.com/quiver-dev/tower-defense-godot4 (search result only) | unverified |
| Billboard `Sprite3D` in 2.5D | forum reports of depth-order swaps and edge clipping with billboards; workarounds are fixed-tilt quads | https://forum.godotengine.org/t/occlusion-confusion-with-billboard-sprites-in-2-5d/136900 (search result only) | unverified |

From general knowledge, not checked in this slice [O]: the common shipped tower-defense look
(Kingdom Rush and its followers) is option (c): a flat logic grid under painted or tiled 3/4
art with foot-anchored sprites; "HD-2D" games put billboard sprites in a real 3D scene, which
is option (b1) and depends on a renderer with cheap 3D lights and post-processing. No shipped
Godot title using the (b2) pattern for a whole playfield was found in the time spent; the
official demo is the only reference.

## 6. Recommendations

### 6.1 Ranked

| # | Change | Benefit | Risk | Cost |
|---|---|---|---|---|
| 1 | **Quiet-machine A/B before any rendering work**: rerun the appendix A probe (focus held, night held, load1 < 15) with the arms: base, map+fog hidden, map+fog unlit (`light_mask = 0`), tower lights off, half window | tells draw-call cost from lit-fill cost; items 2-6 are ranked by mechanism, not by measured gain, until then | needs a quiet machine and a focused window for ~3 min; this slice waited 25 min for load1 < 15 and never got it | 1 measure slice, no code |
| 2 | **Map and fog as one mesh each** (`ArrayMesh` built on `set_map`, drawn with `draw_mesh`; tile fills and grid lines as vertex-coloured triangles; hex tiles as fans) | 2087 -> ~225 draw calls [M for the count]; fps gain unknown (the weak run says small) | pixel-identical check for 1 px grid lines; tests that count map draw commands (`map_layer_test`, `look_render_test`) need a look; fog shader reads `VERTEX`, unchanged | low (2 sites) |
| 3 | **Tower glows as additive sprites, not `PointLight2D`** (one atlas texture, one batched `draw_texture_rect` layer); keep real lights for beams, lighthouse glow and flare | per-item light count 15 -> 3-4 on every lit board pixel [S for the mechanism; gain unmeasured]; also lifts the 12-light cap | look change: an additive glow brightens by a flat colour instead of revealing the surface colour; owner must see a before/after | low-medium |
| 4 | **Render the board at a chosen resolution** (the SubViewport of (b2), section 6.2) | lit pixels 4x fewer at scale 0.5 of the Retina window; a setting the web export can turn down | softer board at low scale; needs an owner look at 0.5 / 0.75 / 1.0 | comes with LT-128 |
| 5 | **Fog from a tiling noise texture** (2 reads) instead of 2 x 4-octave procedural noise | fewer ALU operations on 52 % of the board (174 of 336 cells are water [R, `data/map.json`]) | unmeasured; could be nothing | low |
| 6 | **Textured primitives for entities** (circle, ring and marker textures from one atlas via `draw_texture_rect`) until real art lands | the last ~200 draw calls -> ~30; real sprites later drop in the same way | effort spent on placeholder art | medium; do only if item 1 shows draw calls matter |
| 7 | Split static towers from moving figures (redraw towers on events) | ~1-2 ms of script per frame | depth sort between towers and enemies needs both in one pass under an angled view; likely not worth it | medium |

Not recommended [O]: switching to Mobile or Forward+ (no batching gain for polygons [S], web
needs Compatibility [D], older hardware is slower there [D]); `CanvasGroup`; a node per
enemy; full 3D (b1).

### 6.2 LT-128: keep (b2), change these points

1. **Treat the SubViewport size as the board's quality/cost setting, and decide it on
   purpose.** The prototype's SubViewport was the map's logical size plus a margin,
   1040x640 px at `--ss=1` [R, `proto/LT-64-views:scenes/proto_view.gd:116-121`], while the
   flat game rasterises the same board at ~2x that per axis in the boot-fit window. So the
   prototype shaded ~4x fewer lit board pixels than the baseline. That, together with unlit
   figures and no auras, is the likely reason (b2) measured "free" in LT-127 [I]. The design
   slice must fix: scale relative to the plane's on-screen footprint, a cap, behaviour under
   zoom (zooming the camera in magnifies a fixed texture), and a lower default for web.
   `SubViewport.size_2d_override` with `size_2d_override_stretch` renders the same 2D
   content at a different pixel size without touching board coordinates [D, class docs].
2. **Upright figures cannot be drawn inside the board SubViewport.** LT-64 section 8.1 prefers
   "draw the U layer inside the board SubViewport ... under the same CanvasModulate and
   lights". Anything drawn into that texture lies on the plane: the camera foreshortens it
   like a floor decal. A figure would need an inverse-perspective warp per figure, would be
   lit by the ground lights under its body instead of at its foot, and would be cut at the
   texture edge on the far row [I]. Options for the design slice:
   - **(Recommended) one 2D canvas layer over the 3D view**, figures at
     `camera.unproject_position`, depth-sorted, scaled by distance, tinted on the CPU: ambient
     (the `CanvasModulate` colour) plus the few lights that matter (beam cone test, flare,
     tower/searchlight radius), which the sim-side light rules already compute for gameplay.
     Benefit: stays batched 2D, sharp at window resolution, labels crisp, no 3D draw calls.
     Risk: a second lighting model to keep in step with the board's; soft light edges across
     one figure are lost (a figure is tinted as a whole).
   - `Sprite3D`/quads in the 3D scene. Benefit: depth and perspective scale for free. Risk:
     one draw call each in Compatibility [D], unlit unless 3D lights duplicate the 2D ones,
     billboard depth-order reports (section 5).
3. **`disable_3d = true`** on the board SubViewport (it is 2D only) [D]; `UPDATE_ALWAYS` is
   needed while the board animates; no transparent background, no MSAA.
4. **Picking stays out of the SubViewport's input path**: SubViewports get no input by
   themselves [D]; keep the prototype's ray-plane -> board px -> `cell_at_screen` route and hit
   figure rects first (LT-64 1.3).
5. **Recommendation 2 (map and fog meshes) goes first or with it**: the board's draw calls
   move into the SubViewport unchanged.
6. **Lights inside the SubViewport cost per SubViewport pixel**: recommendation 3 (additive
   tower glows) applies there just the same and should be decided before the lit upright
   pass is designed, because it removes most lights that figures would need to sample.
7. **Sanity screen pass**: either keep it on the root canvas (check that `BackBufferCopy`
   captures the 3D layer under Compatibility; LT-64 8.1 lists it as unmeasured) or move the
   distortion into the SubViewport, where it runs at board resolution and cannot touch the
   HUD by construction [O].
8. **Thin lines and text on the plane**: the 1 px grid and tile glyphs are minified on far
   rows. The 4.7 class docs of `Viewport`, `SubViewport` and `ViewportTexture` list no option
   to generate mipmaps for a viewport's texture [D, `doc/classes/*.xml` at 4.7-stable]; that
   it truly has none was not tested. Without mipmaps far rows shimmer when the camera moves. Check with a moving camera, not a still screenshot; fixes
   are thicker ground lines, labels in the upright layer, or a higher SubViewport scale.
9. **Web is not covered by "b2 goes".** LT-127's web smoke read 1-3 fps for b2 against 7 for
   flat on a busy machine. Rerun it with the SubViewport scale at or below 1 before promising
   web; (a) remains the fallback.
10. **Re-measure after the gaps are closed**: LT-127 compared a (b2) without lit figures,
    auras or allies. The gate for LT-128's verify slice is the full view against today's
    baseline, focused, quiet machine.

### 6.3 Owner decisions needed

- Whether tower glows may become additive sprites (look change, recommendation 3).
- How figures are lit under (b2): CPU tint on a 2D layer (recommended) or 3D sprites
  (6.2 point 2). This changes LT-64 section 8.1.
- Board resolution policy under (b2): the default scale and whether it is a player setting.
- Whether a quiet-machine measure slice (recommendation 1) runs before LT-128's design slice.

### 6.4 Owner decisions (2026-11-28)

Chosen option labels, quoted verbatim (asked in Russian):

| Question | Owner answer (verbatim) | Effect |
|---|---|---|
| Quiet-machine A/B before LT-128 design | "Нет, сразу чинить" | Recommendation 1 is dropped; fixes go ahead by mechanism. |
| Map and fog as one mesh each | "В 0.16.0, перед LT-128 (Recommended)" | New task in 0.16.0; LT-128 depends on it. |
| Tower glows as additive sprites | "Сначала скриншоты до/после (Recommended)" | Backlog task: prototype + before/after screenshots, owner picks. |
| Figure lighting under (b2) | "2D-слой поверх 3D, подкраска на CPU (Recommended)" | LT-128 design follows 6.2 point 2 (recommended option); changes LT-64 §8.1. |

Board resolution policy (6.2 point 1) is left to LT-128's design slice.

## 7. What the task description got wrong

- "Imitating pseudo-2D through 3D": not in the shipped game (section 1). The 3D plane is the
  planned LT-128 view, and it is the cheaper direction for the board, not the dearer one.
- "Shaders and drawing cost more than they should": true, but the cause is unbatchable 2D
  polygons since LT-108 and many small 2D lights on board-sized items, not 3D.
- "Draws ~1950 everywhere" was read as a property of the game. It is 89 % static map and
  fog [M].
- LT-127's "b2 costs nothing" compared a board rendered at about a quarter of the baseline's
  pixels with unlit figures; it does not show the plane is free at equal quality [I].

## 8. Not verified

- Any fps effect of recommendations 2, 3, 5 and 6 (only draw counts are measured).
- Whether the frame is bound by draw-call CPU or by lit fill (the two runs disagree).
- `ViewportTexture` mipmaps in practice (the docs list none); `BackBufferCopy` over a 3D layer; Metal availability on Intel
  Macs in 4.7; Mobile renderer speed on this Mac (one `--rendering-method mobile` run would
  tell).
- The analogues marked "unverified" in section 5.
- Web behaviour of anything here.

## Appendix A: the probe

Throwaway, not committed: a `SceneTree` script run with
`godot --path . -s <probe>.gd -- --mute --sandbox --seed=4242 --towers=24`. It instantiates
`res://scenes/main.tscn`, builds through `game.commands.build`, calls
`game.commands.call_wave()`, and per arm sets one of: `board.map_layer.visible`,
`lighting.fog.visible`, `light_mask = 0` on both, `PointLight2D.enabled` on the children of
`lighting`, `sanity_fx.screen_layer.visible`, the four dynamic layers' `visible`, the UI
`CanvasLayer.visible`, `board.visible`, `DisplayServer.window_set_size(size / 2)`. Per arm it
prints the median and p90 frame interval over focused frames,
`Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME`, the focused share and `lighting.night`.

## Appendix B: rerun (gate timed out, load 72-420)

The runner waited 1500 s for load1 < 15 and gave up at 71.83; the run then went ahead.
`uptime` before: 71.83 / 121.74 / 134.48; after: **418.19 / 250.91 / 185.16**.
`/usr/bin/time -p`: real 170.68, user 45.14, sys 23.96 (the process ran 69 s of 171 s).
Changes vs the first run: focus re-taken when lost, only focused frames counted, the wave
re-called to hold night (night 0.99-1.00 in every arm), four interleaved base arms, 1.5 s
settle + 4 s sample. Window 2390x1344.

| Arm | Focused | fps median | p90 ms | Draws |
|---|---|---|---|---|
| base_a | 1.00 | 5.9 | 255 | 2087 |
| map and fog hidden | 1.00 | 11.4 | 147 | 249 |
| map and fog unlit (`light_mask = 0`) | 1.00 | 5.8 | 222 | 2079 |
| base_b | 1.00 | 5.7 | 237 | 2075 |
| lights disabled | 1.00 | 3.3 | 365 | 2083 |
| map hidden | 1.00 | 6.0 | 226 | 408 |
| fog hidden | 1.00 | 3.7 | 325 | 1944 |
| base_c | 1.00 | 6.6 | 210 | 2083 |
| window halved (1194x672) | 0.97 | 3.8 | 408 | 2092 |
| entities, fx, phantom, overlay hidden | 1.00 | 5.8 | 211 | 1879 |
| UI hidden | 1.00 | 2.3 | 602 | 2067 |
| board hidden | 1.00 | 47.7 | 31 | 24 |
| base_d | 1.00 | 4.4 | 320 | 2096 |

Reading:

- The base arms span 4.4-6.6 fps and arms that remove work come out slower than base
  (lights disabled 3.3, UI hidden 2.3), so differences under ~2x are noise here.
- Firm [M]: draw calls. Board 2063 of 2087 (UI 24); map 1679-1683; fog ~140-176 (enemy
  count moves it); the four dynamic layers ~200.
- Clear in direction [M]: the board hidden gives 48 fps against 4-7, at the same load. The
  cost is in the board; the UI and the frame's fixed overhead are small.
- Suggestive only: map and fog hidden gave ~2x in both runs (18.4 vs 6.7; 11.4 vs 5.8).
- Not reproduced: the first run's "half window is ~2x faster". Unlit map and fog changed
  nothing here, which, if it held on a quiet machine, would speak against recommendation 3.
