# LT-242: how the lighthouse looks on the board (design, slice S1)

Owner, 2026-12-09, after seeing the 3D lighthouse of LT-217: "Ну у тебя тут 3д маяк, и при этом
луч идет не сверху из лампы, а снизу из-под маяка. + идея была в том что он будет занимать сразу
несколько гексов, а тут умещается в один. Я думал рисовать маяк в брашворке в стиле
lovecraft-flat, как и башни, и размещать их на таком квази-3д поле. Давай подумаем как сделать
это лучше?" The owner chose a design note first.

- The beam part is done: LT-217 S26 (merged) sends the beam from the lantern down to the ground at
  `LightLook.BEAM_LAND` (0.4) of the cone, and the ground near the base stays dark (accepted).
- The 4-hex lighthouse comes with the spit map (`maps/spit_01`, approved; it becomes
  `data/map.json` in LT-236). The screenshots here use that map (copied into the worktree only).

Tags: [R] read in the code, [M] measured or seen in the throwaway prototype, [I] inferred.

## 0. Short answer

- **Why it "fits in one hex" today [M].** The plinth does cover the 4 hexes, but it is only 0.34
  cells high and the same grey as the rock band round it, so it disappears. What the eye reads is
  the tower, which is 1.1 cells wide (radius 0.54). The fix in every option below is the same:
  **a building about 2.2-2.5 cells wide** (a tower plus a keeper's house and an annex) and a base
  that stands out from the rocks.
- Three looks and three beams were prototyped on the spit map, day and night, default zoom and zoomed (§3):
  - **(a) Whole painted picture**: the building *and* its rock base painted as one image, the way
    tower sprites will be drawn. No 3D base.
  - **(b) The 3D model** of LT-217 (look A), as merged.
  - **(c) Painted building on the 3D base (recommended)**: the 4-hex plinth stays 3D (it follows
    the map, darkened to the palette teal and raised to 0.68), and a painted card stands on it,
    facing the camera. The pick box is the card's screen rect.
- **Beam (owner, after the prototype: the 3D beam looks wrong next to a flat lighthouse; "может
  просто сделать луч плоский как раньше просто из верха маяка?").** Recommended: **the old flat 2D
  ground cone, with its apex at the painted lamp on screen** (a shear of the cone along the beam,
  §4.2), no 3D shaft, no 3D lens bars. With the game's lit test unchanged, ~37% of each beam's lit
  cells would look wrong (13 drawn dark + 13 drawn lit of 35); so the recommendation includes
  **making the game's lit test follow the same cone** (0 mismatch; path coverage per beam
  6.04 → 6.11). Owner question 3.
- **Recommendation: (c) + flat cone from the lamp.** The look is the LT-217 §9.1 seam as planned:
  one function (`Lighthouse3D._make_visual`) returns the card; the beam change is in `Lighting`,
  `FigureLight` and the sim's `_lit_by`, driven by one config value (§5). brushwork paints one flat image with a "feet on a line" anchor, exactly what its sprite
  mode already does for units; the base, which must match the map's hex shape in perspective, is
  not painted. Cost is lower than (b): 4 triangles and one texture instead of ~450 triangles.
- The main risk of any painted card: it is flat, so it cannot turn with the camera. The camera
  never turns (fixed yaw, fixed tilt 35°, only zoom and pan [R]), so that costs nothing today; a
  future camera rotation would need several painted angles.

## 1. What exists [R]

- **Board (b2, LT-128).** The ground is drawn in 2D into a texture that lies on the 3D terrace;
  a `Camera3D` sees it at tilt 35° from vertical, fov 20° (`BoardProjection.DEFAULT_*`). The
  camera only zooms (1 to `ZOOM_MAX` 2.5) and pans (`board_camera.gd:34`, `zoom_by` 151-178).
- **Upright figures** (towers, enemies, barricades) are not in 3D: `EntityLayer._draw_figures`
  (`entity_layer.gd:194-246`) draws them on the root canvas **over** the whole 3D view, sorted by
  depth among themselves, each scaled round its anchor by `view.figure_scale` (the screen width of
  one ground cell there, `board_view.gd:239`). At night they are tinted on the CPU
  (`FigureLight.gain`, `figure_light.gd:62`), not by the 2D lights.
- **Towers today are still letter plates** (`_draw_tower`, `entity_layer.gd:374`). The brushwork
  sprites (rifleman L1, Deep One, `lovecraft-flat`, made by the sprite mode with a feet anchor:
  `sprite.json` has `anchor`, trimmed PNGs at 64/128 px) exist outside the game; the sprite seam
  in the game (LT-153 G7) is not in this branch. So "like the towers" means *like the planned tower
  sprites*: a flat image drawn upright, scaled with the board.
- **The lighthouse (LT-217)** is `Lighthouse3D` in the 3D view (`board_3d.gd:114`, built per map in
  `_build_lighthouse` 170-174): a procedural plinth (the union of the 4 hexes, 0.34 high), and the
  visual from `_make_visual` (`lighthouse_3d.gd:66-81`): tower, lantern, lens pivots. The beams
  (`_make_beams` 85-101, one MultiMesh) sit at `lantern_point()`. Callers use only the interface:
  `apply_light` (`lighting.gd:206`), `set_beam_size` / `set_beam_angles` (`lighting.gd:238-242`),
  `screen_box` (`board.gd:280`), `is_built`. The camera fit reads `LighthouseBuilder.top_h()`
  directly (`board_view.gd:92-99`), not through the node.
- `lovecraft-flat` (brushwork user style pack): near-black masses of one dark hue (the rifleman
  uses teal `#070d0e`-`#2e4a50`), 3-4 flat value steps per form, no outlines, a thin bright rim on
  one side only (amber `#ffb347` on the rifleman), a little dull gold.

## 2. How a flat image stands on the tilted board

A painted image is flat. Three ways to stand it up were checked:

| Way | On screen | Verdict |
|---|---|---|
| Upright quad, facing +Z (a wall) | squashed to sin 35° = 0.57 of its height: the painting looks crushed | no |
| Card facing the camera (`BILLBOARD_ENABLED`; with a fixed camera it is just a quad tilted back 35°) | the image exactly as painted, `figure_scale`-like size change with zoom for free (perspective) | **yes, used in (a) and (c)** |
| 2D figure on the root canvas (how towers are drawn) | the same as the card on screen | possible for (a); loses the 3D beam/lens anchoring (§4) |

Consequences of the camera-facing card [M/I]:
- **Pixel scale.** One ground cell is 31 px on screen at default zoom (1280x720, one front) and
  78 px at zoom 2.5; on a 2x (retina) window 156 px. So the art is painted at **160 px per cell**
  (sharp at max zoom on a 2x screen, mipmapped below).
- **Lamp anchor.** The card leans back, so a painted point `h` cells above the foot (on screen) is
  not straight above the foot in the world. The beam and lens pivot go to the **vertical point
  that projects onto the painted lamp**: `(0, plinth + h / sin 35°, 0)` above the diamond centre.
  That point is in front of the card (towards the camera), so the beam and the lens bars draw over
  the painted lamp, never behind it [M]. That holds for a 3D shaft or flat wedge. The recommended
  flat 2D cone instead puts its apex on the ground point that lies under the lamp on screen, `s =
  (plinth + h / sin 35°) · tan 35°` cells north of the centre (§4.2).
- **Ground it hides.** A card `H` cells tall on screen hides ground up to `H / cos 35° = 1.22·H`
  cells north of the foot. The rock band ends 3.2 cells north (LT-217 §4), so the painted
  building is at most **2.6 cells tall on screen** (416 px at 160 px per cell), the same as A's
  roof (4.4 · sin 35° = 2.5).
- **Depth.** The card's foot is on the plinth top (0.34), above the rock tops (0.30), and the card
  leans away from the camera, so the terrace never cuts into it. Figures still draw over it (the
  3D view is under the canvas), so it never hides a tower, a room or an enemy (LT-217 §4 holds).

## 3. The three looks (prototype screenshots)

Setup [M]: the spit map (`maps/spit_01/map.json` copied over `data/map.json` in the worktree
only), window 1280x720 `-- --mute --sandbox --seed=4242`, the camera centred on the lighthouse.
Each sheet is 2x2, half size: **top left** day at default zoom, **top right** day at zoom 2.5,
**bottom left** night at default zoom, **bottom right** night at zoom 2.5 (night 1, a few seconds
after the lamp is lit). Sheets are scaled to 960 px wide.

The painted images are **placeholders** written by hand as SVG in the `lovecraft-flat` palette of
the rifleman sprite (teal `#070d0e`-`#2e4a50`, amber rim `#ffb347`, two dark crimson bands, a
keeper's house left, an annex right). They show size, anchoring and lighting, not the final art.

Machine load during the runs was very high (`uptime` load 240-390). Under it the game window
sometimes stopped getting frames while the game clock kept going, so some night shots are from
night 2-3, or after "The lighthouse has fallen" (marked below). They still show the look; they are
not a gameplay record.

| File | Lighthouse | Beam | Notes |
|---|---|---|---|
| [a-whole-shaft.png](LT-242/a-whole-shaft.png) | (a) whole painted picture, painted rock base, no 3D plinth | 3D shaft (LT-217 S26) | |
| [b-3d-shaft.png](LT-242/b-3d-shaft.png) | (b) 3D model, look A (as merged) | 3D shaft | today's game |
| [c-mixed-shaft.png](LT-242/c-mixed-shaft.png) | (c) painted building on the 3D plinth (darker, twice as high) | 3D shaft | night shots late (stalled window); shows the clash the owner saw |
| [c-mixed-flatwedge.png](LT-242/c-mixed-flatwedge.png) | (c) | flat wedge: one hard-edged 2-tone sheet from the lamp to the landing patch | |
| [c-mixed-flat2d-1.png](LT-242/c-mixed-flat2d-1.png) | (c) | **flat 2D ground cone, apex at the lamp** (§4.2), 1 beam | recommended pairing |
| [c-mixed-flat2d-4.png](LT-242/c-mixed-flat2d-4.png) | (c) | the same, 4 beams (lighthouse level 3) | night only (default, zoom): taken on a quiet machine (load 9). All four wedges start at the lamp; the south one runs down across the plinth, under the painted card, and the four together read as a flat star of light |
| [b-3d-flat2d.png](LT-242/b-3d-flat2d.png) | (b) | flat 2D cone, apex at the 3D lamp | night shots late (stalled window) |

What the shots show [M]:
- **(b)** reads as a 3D object among flat-shaded ground; its plinth is lost in the grey rocks, so
  the building reads as one cell wide (the owner's point). By night the beam shaft is the most 3D
  thing on screen.
- **(a)** reads best as "a building that owns the 4 hexes": the painted base is one strong shape.
  But the painted rhombus is not the hexes: it overhangs the W and E path ends by ~0.35 cell each
  side, and it has to be drawn over the terrain in front (no depth test), so a raised cell in
  front of the lighthouse would be covered.
- **(c)** keeps the exact hex outline of the base (3D, from the map) and the painted building on
  it. With the base darkened to the palette's teal and raised to 0.68, the 4 hexes read as one
  plinth at zoom 2.5 and as a dark footprint at default zoom.
- **The 3D shaft on a painted card** (c-mixed-shaft) looks pasted on: a soft volumetric sheet next to
  hard-edged flat art (owner: "с 2д маяком - 3д луч света выглядит странно").
- **The flat wedge** is flatter but still a separate sheet standing in the air.
- **The flat ground cone from the lamp** (c-mixed-flat2d-1) reads as one light: the bright wedge
  starts at the painted lamp and lies on the ground, as the old 2D beam did, with no shaft.


## 4. Comparison

### 4.1 The lighthouse looks

| | (a) whole painted picture | (b) 3D model (today) | (c) painted building on 3D plinth (recommended) |
|---|---|---|---|
| What the player sees | a flat painted lighthouse on a painted rock, like a big tower sprite | a grey-white 3D tower, plinth lost in the rocks | a flat painted lighthouse standing on a dark 4-hex stone base |
| Draw calls, day, default zoom [M] | 61 | 62 | 62 |
| Primitives in the frame [M] | 40514 | 40706 | 40558 (card: 2+2 triangles vs ~450 for the 3D tower) |
| Texture memory [M] | +4.1 MB (512x760 + glow, mipmaps) | 0 | +2.7 MB (448x560 + glow, mipmaps) |
| Work | card node + base art; the art must match the hex diamond in perspective | done | card node in `_make_visual`, plinth colour/height, art |
| Footprint follows the map | no: a new map shape needs new art | yes | yes (the plinth is built from the cells) |
| Camera tilt / rotation | tilt fixed at 35°, so OK; a tilt change breaks the painted base | any | card always faces the camera; base is 3D, so OK. A camera rotation (none planned) would need painted angles for (a) and (c) |
| Zoom | sharp to zoom 2.5 at 160 px/cell | sharp | same as (a) |
| Readability of the 4 hexes and rooms | strong base shape; overhangs path ends; covers raised ground in front | hexes lost in rock; figures always on top | hexes exact; figures always on top (3D view is under the canvas) |
| Night | flat image tinted by ambient + glow (material colour), lit windows and lamp from an additive glow layer | vertex colours tinted | as (a) |
| Picking | pick box from the card rect | pick box from the tower | pick box from the card rect |

Frame time was not measured (machine load 240-390); the counts above are from `Performance`
monitors in the same frame of each run (day 1, default zoom, no enemies).

### 4.2 The beam looks (with a painted lighthouse)

| Beam | How | Fits flat art | Lit ground matches the game? |
|---|---|---|---|
| 3D shaft (LT-217 S26, today) | two crossed soft sheets from the lamp down to the lit patch at 0.4 of the reach; the ground cone is dark before it | no (owner) | 7.9 of 34.8 lit cells per beam are drawn dark (the dark stretch near the base), none drawn lit wrongly |
| Flat wedge | one level 2-tone hard-edged sheet from the lamp to the lit patch | partly: still a sheet in the air | same as the shaft |
| **Flat 2D cone from the lamp** (owner: "может просто сделать луч плоский как раньше просто из верха маяка?") | the old 2D ground cone (lit from its apex, no shaft, no 3D lens bars), with its apex moved to the ground point that lies under the lamp on screen, and its far end left where the game's cone ends: a shear along the beam, `Transform2D(d - off/R, perp(d), L + off)`, `off` = s cells north | yes | see below |

The apex offset is `s = lamp height in the world × tan 35°`. For the prototype card (lamp 2.44 cells
above the foot on screen, plinth 0.68) s = 3.45 cells; for the size limit in §6, s ≈ 3.0.

**Lit-cell match [M]** (`scratchpad` script on the spit map: every land cell centre, the game's lit
test of `light_system.gd:_lit_by`, reach 16, half width ratio 0.245; beam angle swept in 2° steps;
counts per beam; the same per beam with 1 and 4 beams within ±0.5):

| Drawn beam | Lit cells per beam | Lit in the game, drawn dark | Drawn lit, dark in the game | Path cells: lit / drawn dark / drawn lit wrongly |
|---|---|---|---|---|
| 3D shaft, today | 34.8 | 7.9 | 0 | 6.0 / 0.8 / 0 |
| Flat cone, origin simply moved north 3.5 | 34.8 | 24.1 | 23.0 | 6.0 / 4.1 / 3.8 (fails) |
| Flat cone from the lamp (shear), s = 3.45 | 34.8 | 13.1 | 13.2 | 6.0 / 1.7 / 1.8 |
| same, s = 3.0 | 34.8 | 11.7 | 12.0 | |
| same, s = 1.5 (a squat lighthouse) | 34.8 | 6.7 | 6.7 | 6.0 / 1.0 / 1.0 |
| **Flat cone from the lamp, and the game's lit test uses the same cone** | 34.8 avg (12.6-19.4 cells long by direction) | 0 | 0 | 0 / 0 |

So with the game's lit test unchanged, about **37% of a beam's lit cells look wrong** (13 drawn dark
+ 13 drawn lit out of 35), most of them within ~6 cells of the lighthouse, where the shear is
largest; on the paths ~1.7 of 6. That is a readability failure: a lit tower gets its bonus and a lit
enemy is revealed on a cell that looks dark. If the **lit test follows the drawn cone** (the same
shear, with `s` a config value both read), nothing is mismatched and coverage barely changes:
path cells lit per beam, averaged over a full turn, 6.04 → 6.11 (within 4 cells of the lighthouse
0.51 → 0.54, within 8 cells 1.33 → 1.38). What changes: the lit wedge near the lighthouse leans
north (into the rock band), and a beam is longer pointing south (R + s·sin) than north (R − s·sin).

**Recommendation: (c) + the flat 2D cone from the lamp, with the game's lit test following the
same cone.** If the owner wants no gameplay change at all, the fallback is (c) + flat wedge (exact
match as today, but a sheet in the air).


## 5. Recommended: (c) + flat cone from the lamp, edit map

Lines are on 595f5af.

| File | Function (lines) | Change |
|---|---|---|
| `scenes/board/lighthouse_look.gd` | consts 7-8 | add `PAINTED := 1`; `DEFAULT := PAINTED` once the art lands |
| `scenes/board/lighthouse_3d.gd` | `_make_visual` 66-81 | `PAINTED`: one MeshInstance3D with a `QuadMesh` (size = image px / 160, `center_offset` so the foot point is the origin), unshaded, `BILLBOARD_ENABLED`, alpha scissor, mipmapped texture; a second quad for the night layer (additive, alpha = night, `no_depth_test`, priority 1). Lantern point = `(0, plinth_top + lamp_h / sin(tilt), 0)` from the art's lantern pixel and `BoardProjection.tilt_deg` |
| | `build` 41-62 | painted look: plinth material of its own (palette teal), plinth height 2 × `PLINTH_H`; card at the plinth top |
| | `apply_light` 113-126 | card colour = ambient + glow + flare (as `_body_mat` today); glow alpha = night; no lens bars, no 3D beams for the flat-cone beam |
| | `_make_beams` 85-101, `_beam_mesh` 104-109 | not built for the flat-cone beam (kept for `PROCEDURAL`) |
| | `lantern_point` 173-175, `top_h` 168-170, `screen_box` 179-188 | read the look's lantern / height; pick box = the card's screen rect |
| `scenes/board/lighthouse_builder.gd` | `lantern_point` 101-103, `top_h` 106-108 | take the painted look's values (or move them into `Lighthouse3D`) |
| `scenes/board/board_view.gd` | `lighthouse_top` 92-99 | ask the node / look, not `LighthouseBuilder.top_h()` |
| `scenes/board/light_look.gd` | `beam_value` 65-75 | flat-cone beam: no landing fade (`smoothstep(BEAM_LAND…)` off), lit from the apex as before S26 |
| `scenes/lighting.gd` | `_sync_beams` 213-245 | each `Beam` light: `transform = Transform2D(d − off/R, perp(d), L + off)` instead of `position` + `rotation` (`off` = (0, −s) in px, R = reach in px) |
| `scenes/board/figure_light.gd` | `prepare` 37-60, `gain` 62-75 | the same shear when testing a figure against a beam (figures lit where the ground is lit) |
| `sim/core/systems/light_system.gd` | `_lit_by` 438-458 | if the owner picks "the game follows the drawn cone": invert the shear (`u = (v·d + s·d_y) / (1 + s·d_y/R)`, `v' = v + (0, s(1 − u/R))`), then today's test on `v'`. `s` from config |
| `data/economy.json` + its def | `beam` | new `apex_north_cells` (s); 0 = today's cone. Set from the art (§6) |

Tests (tests slice): card foot at the plinth top; lantern point projects onto the art's lantern
pixel (±2 px) at zoom 1 and 2.5; the 2D beam apex projects to the same pixel; sim `_lit_by` and
`FigureLight.gain` agree on a grid of points for 1 and 4 beams and s = 0 equals today. Controls: drop
the shear in the sim (cells disagree), drop `/ sin(tilt)` (apex off the lamp).

Prototype (throwaway, not committed): env hooks `LT242_LOOK=a|c`, `LT242_BEAM=flat|flat2d|none` in
`lighthouse_3d.gd`, `lighting.gd`, `light_look.gd`, a shot driver `tools/lt242_shot.gd` hooked from
`main.gd`. The SVG placeholders and the mismatch script are in the S1 scratchpad, not in the repo.


## 6. brushwork handoff (for the lighthouse painting task)

For the brushwork painting task (sprite mode, `lovecraft-flat`, owner: "в paint режиме"):

| Item | Value |
|---|---|
| What | the lighthouse building only (tower, gallery, lantern, roof, keeper's house, annex). **No ground, no base**: the 3D plinth is the base |
| Scale | **160 px per cell** (one hex, flat to flat) |
| Size | building ≤ **2.2 cells wide** (352 px) so it stays on the diamond and off the W/E path ends; top ≤ **2.6 cells above the foot** (416 px), so it hides only the rock band (§2); canvas with margin, e.g. 448x512 |
| Foot point | bottom centre of the tower's base line, in image px (sprite mode's `anchor`), e.g. (224, 480); it is placed on the diamond centre at the plinth top |
| Lantern point | centre of the lantern glass in image px, e.g. (224, 100); it sets the beam apex (s) |
| View | drawn as seen by the board camera: straight on, slightly from above (35° tilt); one light from the left (rim on the left), like the rifleman |
| Layers | `lighthouse.png` (body, RGBA, opaque masses, dark-keyed palette) and `lighthouse-glow.png` (night layer: lantern glass bright, a soft round glow ≤ 96 px radius, lit windows; black/transparent elsewhere; added on top at night) |
| Metadata | `sprite.json` (canvas, `anchor`, plus `lantern` [x, y] in px) |
| Paths | `assets/lighthouse/lighthouse.png`, `assets/lighthouse/lighthouse-glow.png`, `assets/lighthouse/sprite.json` |
| Import | lossless (not VRAM compressed), mipmaps on, filter linear with mipmaps, no fix-alpha-border issues: keep 2 px transparent margin |
| Check | the brushwork backdrop preview on a night board crop at 31 px and 78 px per cell |


## 7. Вопросы владельцу

**Вопрос 1. Как выглядит маяк на поле?**
Сейчас маяк сделан объёмной 3D-моделью: на экране он читается как узкая башня в одну клетку, а
каменное основание на 4 клетки сливается с серыми скалами. Варианты (картинки в
`docs/design/LT-242/`):
- **(c) Нарисованный маяк на объёмном каменном основании (Recommended).** Сам маяк (башня, домик
  смотрителя, пристройка) рисуется в брашворке в стиле lovecraft-flat, как башни, и стоит плоской
  картинкой, всегда повёрнутой к камере. Под ним тёмное каменное основание ровно по 4 гексам,
  которое строит игра. Плюс: стиль совпадает с башнями, основание всегда точно по клеткам карты
  (поменяем форму маяка на карте, картинку перерисовывать не надо). Минус: на стыке плоского рисунка
  и объёмного основания виден переход стилей (на скриншотах это почти не заметно).
- **(a) Всё нарисовано одной картинкой, вместе со скалой.** Красивее всего читается как «маяк на
  своём утёсе». Минус: нарисованная скала не совпадает с гексами (заезжает на концы тропинок на
  треть клетки), и при любой смене формы маяка на карте её надо перерисовать.
- **(b) Оставить 3D-модель.** Ничего не делать сейчас. Минус: стиль не совпадает с будущими
  нарисованными башнями, и маяк по-прежнему выглядит «в одну клетку».

**Вопрос 2. Как выглядит луч при нарисованном маяке?**
- **Плоский луч, как раньше, но из лампы (Recommended).** Тот же плоский световой конус по земле,
  что был до 3D-луча, только его вершина на экране начинается прямо в лампе маяка. Никакого
  объёмного «столба света». Плюс: один плоский стиль, свет идёт из лампы. Минус: см. вопрос 3.
- **Плоский клин.** Плоская полоса света с чёткими краями от лампы до освещённого пятна на земле,
  дальше конус по земле, как сейчас. Плюс: освещённые клетки совпадают с игрой, как сейчас. Минус:
  полоса всё равно «висит в воздухе», это не совсем плоский стиль.
- **Оставить нынешний 3D-луч.** Минус: рядом с плоским рисунком выглядит чужеродно (ваш отзыв).

**Вопрос 3. Если луч идёт из лампы по земле, должна ли игра считать «освещено» по нарисованному
лучу?** Лампа на экране выше основания, поэтому вершина плоского конуса оказывается на земле
примерно в 3 клетках севернее центра маяка. Игра же сейчас считает освещённые клетки от центра
маяка. Пример на карте «коса», один луч: из ~35 клеток, которые игра считает освещёнными, ~13
нарисованы тёмными, и ещё ~13 нарисованы светлыми, хотя игра их не освещает (около 37%). На
тропинках это ~2 из 6 клеток. То есть башня может получать бонус «освещена», стоя в темноте, а
враг-подделка раскрывается на тёмной клетке.
- **Да, игра считает по нарисованному лучу (Recommended).** Освещено ровно то, что светло на экране.
  В среднем за оборот луча освещается почти столько же клеток на тропинках (6,04 → 6,11 на луч;
  в 4 клетках от маяка 0,51 → 0,54). Меняется форма: рядом с маяком конус немного уходит на север, в
  скалы, а луч, смотрящий на юг, на ~3 клетки длиннее луча, смотрящего на север. Минус: это
  изменение правил, баланс света стоит проверить в лаборатории баланса.
- **Нет, правила не трогать, принять расхождение.** Минус: каждая третья освещённая клетка выглядит
  неправильно, особенно рядом с маяком.
- **Нет, тогда луч — плоский клин из вопроса 2.** Совпадение как сейчас, но луч не чисто плоский.


## 8. Owner decisions (2026-12-10)

- Look: "(c) Рисунок на 3D-основании (Recommended)".
- Beam: "Плоский из лампы (Recommended)".
- Lit test: "Да, по нарисованному (Recommended)" (a rule change: the balance lab re-checks light).
