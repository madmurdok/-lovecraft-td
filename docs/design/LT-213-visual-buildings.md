# LT-213: towers, barricades and posts as visual buildings (design, slice S1)

## Кратко (для владельца)

Сейчас башни на поле — это буквы на тёмных табличках («R», «H», «S»…), баррикады — нарисованные
кодом колья, а временные ночные посты — человечки из палочек. Задача — сделать из них «здания» в
том же стиле, что и маяк (LT-242: нарисованная плоская картинка, всегда повёрнутая к камере, на
объёмном основании).

Что предлагается (прототип собран и снят в игре, картинки в `docs/design/LT-213/`):

- **Башня = нарисованная картинка на низком шестиугольном постаменте.** Постамент рисует игра,
  ровно по клетке (на любой высоте острова), тёмно-бирюзовый, как основание маяка; его край
  обведён цветом атаки башни (тот же цветовой код, что у нынешней рамки). Сверху стоит
  нарисованная в брашворке картинка башни (сторожевая вышка, пушка, менгир со знаком…), ширина
  до 1 клетки, высота до ~1,25 клетки — примерно вдвое ниже маяка. Уровень башни — 1-3 золотые
  риски на передней грани постамента и буква ветки (a/b) на третьем уровне. «Освещена» /
  «в тени» — подкраска верха постамента (как сейчас табличка) и точка у картинки.
- **Баррикада = низкая широкая картинка без постамента** (рогатки и мешки с песком, коричневые),
  на тропе, с полоской прочности над ней. Без постамента — значит «не здание, а препятствие».
- **Пост = 2-3 маленькие фигурки людей и фонарь на шесте, без постамента.** Читается как
  «люди в поле, до рассвета», а не как постройка.
- **Нагрузка:** в прототипе с картинками вызовов отрисовки стало вдвое меньше, чем с нынешними
  буквами (255 против 568 при 18 башнях ночью; 387 против 725 при 38 башнях), потому что буквы
  рисуются дороже картинок. Для веб-версии это запас, а не проблема.
- Пока брашворк не нарисовал картинки, игра показывает нынешние буквы (старый вид остаётся
  запасным), так что код можно выпускать раньше рисунков.

Открытые вопросы владельцу — в §9 (стиль, сколько картинок рисовать, как выглядит пост).

---

Owner vision (2026-12-07): towers, barricades and mobile posts become visual buildings in the
tilted 3D view (b2), following the lighthouse's look and scale. The owner chose for the
lighthouse (LT-242 §8) a painted card on a 3D plinth; its art is painted by brushwork (BRU-125,
contract LT-242 §6). This note designs the same for the three building kinds, with a throwaway
in-game prototype, an edit map for the code slice and the brushwork art handoff.

Tags: [R] read in the code, [M] measured or seen in the prototype, [I] inferred.
Line numbers are on `442dba7` (release-0.26.0 base).

## 0. Short answer

- **Recommended look: a painted card standing on a procedural hex plinth, both drawn on the
  figure canvas (`EntityLayer`), not in the 3D SubViewport** (§2). On screen this is the same as
  the lighthouse's camera-facing card (LT-242 §2: a billboard under the fixed camera equals an
  upright 2D image), but it keeps the one depth-sorted figure pass, so a tower in front of an
  enemy covers it and an enemy in front of a tower covers the tower. A 3D card in the SubViewport
  would always sit under every canvas figure (the 3D view is drawn under the canvas [R],
  LT-242 §2), i.e. every enemy would draw over every tower.
- **Scale:** tower card ≤ 1.0 cell wide, ≤ 1.25 cells tall on screen (lighthouse: 2.2 × 2.6);
  plinth 0.14 cells high (lighthouse plinth 0.68), 0.88 of the hex.
- **Kinds differ by base:** tower = card on a plinth with an attack-colour rim; barricade = low
  wide brown card, no plinth, on the path, HP bar kept; post = 2-3 small men and a field lantern,
  no plinth.
- **Readability [M]:** at zoom 2.5 every tower kind reads by silhouette; at default zoom by
  silhouette plus the rim colour. The state (lit / shadowed / BUILD preview) moves from today's
  ground plate to the plinth top. Level: 1-3 notches on the plinth front plus the L3 branch letter
  (small; see §4 and Q2).
- **Performance [M]:** draw calls per frame fall, not rise: 568 → 255 (18 towers, 2 posts,
  3 barricades, night) and 725 → 387 (38 towers, day). Primitives are equal (~42k, the ground
  dominates).
- **Art seam:** a `BuildingArt` catalogue reads `assets/buildings/<key>/sprite.json`; a missing
  key falls back to today's marker, so the code can ship before brushwork paints.

## 1. What exists [R]

- **Figures.** `EntityLayer._draw_figures` (`entity_layer.gd:194-245`) sorts towers (and posts),
  enemies, allies and barricades by `view.depth`, then `Fig`, then index (`figure_before`
  286-294) and draws each scaled by `view.figure_scale` round its anchor. Night tint is on the CPU
  (`FigureLight.gain`, `_lit` 277-282). The canvas is over the whole 3D view.
- **Towers.** Ground part `_draw_tower_ground` (361-371): a plate on the tile tinted by
  `plate_color` (lit amber / shadowed violet / preview mix, darker when disabled), a state border
  and an attack-colour outline. Upright part `_draw_tower` (374-396): a dark letter plate, the
  `def.glyph` letter in the attack colour, the lit / shadow dot, level pips, the L3 branch letter.
  Ten kinds in `data/towers.json`: rifleman, harpooner, elder_sign, necronomicon_reader,
  dynamite_crew, coast_battery, searchlight, resonator, silver_key, summoning_circle; each L1, L2
  and L3 branch a / b.
- **Barricades (LT-176/177).** Ground bed `_draw_barricade_ground` (399-403); upright stakes, rail
  and HP bar `_draw_barricade` (419-443); pick box `barricade_box` (407-414). On path cells; max 3
  at lighthouse L1 (`data/barricades.json`).
- **Posts (LT-32).** `TowerRecord.post`; 2 men of one crew kind deployed at night on a free
  buildable cell, removed at dawn (`CrewSystem.on_dawn`). Never sold or upgraded; no ground part.
  Drawn by `_draw_post` (446-478): stick men in the attack colour, the lit / shadow dot. "Mobile"
  = temporary: they appear at night and leave at dawn; they do not move while placed.
- **Picking.** `Board.tower_at_screen` (`board.gd:253-288`): the letter plate rect scaled round
  `tower_anchor`, barricades by `barricade_box`, the lighthouse by `screen_box`. Posts are not
  picked (skipped at 259).
- **Other readers of the tower anchor.** `FxLayer._tower_end` (`fx_layer.gd:381-382`) starts shot
  lines at `tower_anchor` (the cell centre on the surface); `OverlayLayer._draw`
  (`overlay_layer.gd:19-31`) draws the hovered build-list tower's ghost letter at the same place.
- **Lighthouse (LT-242/243).** `Lighthouse3D` in the SubViewport; LT-243 is implementing the
  painted card now in `lighthouse_look.gd` / `lighthouse_3d.gd` (not touched here). The brushwork
  contract (LT-242 §6): 160 px per cell, a foot anchor, a separate glow layer, `sprite.json`.

## 2. Where the building is drawn: canvas, not SubViewport

| Way | Depth against enemies | Night tint | Cost | Verdict |
|---|---|---|---|---|
| **(A) Card + plinth on the figure canvas** (EntityLayer, in the sorted pass) | correct both ways (one sorted pass) | `FigureLight.gain`, as every figure | 1 texture rect + 4-5 polygons per tower | **recommended** |
| (B) Card billboard + plinth mesh in the 3D SubViewport (like `Lighthouse3D`) | every enemy draws over every tower, even one behind it | 3D material, a second light path to keep in step | one MultiMesh, cheap | no: breaks the figure order |
| (C) 3D meshes per tower (procedural models like LT-217 look A) | as (B) | as (B) | ~450 tris per kind, 10 models to build | no: the owner chose painted for the lighthouse; 3D next to painted reads pasted on (LT-242 §3) |

The lighthouse can stay in 3D because nothing stands in front of its 4 hexes that it would wrongly
cover: figures always draw over it, which is what LT-217 §4 wanted. Towers stand among enemies, so
they must join the sorted pass.

The plinth is drawn exactly as the 3D plinth would look: each hex corner is projected with
`view.project(p, h)` at the cell's surface height and at `+ PLINTH_H`; the faces whose outward
normal points to the camera (`+y`, the near rows) are filled, then the top. Being on the canvas,
it is sorted with the card: a tower's plinth covers an enemy behind it, and an enemy in front
covers the plinth.

## 3. The prototype [M]

Throwaway (worktree `.worktrees/lovecraft-td/LT-213-proto`, branch `proto/LT-213`, not
merged; a copy with the placeholder SVG generator is in `.data/lovecraft-td/LT-213/`): an env
switch `LT213_LOOK=cards` in `EntityLayer` (two hooks: skip the tower plate in `draw_ground`,
draw cards instead of markers for towers and barricades in `_draw_figures`), the drawing code in
`tools/lt213_proto/cards.gd`, and a shot driver `tools/lt213_proto/shot.gd` hooked from
`main.gd`. The driver builds 18 towers round a focus 3.5 cells west of the lighthouse (all
mundane kinds at L1, L2, L3 a/b; three occult kinds at L1, so sanity stays Lucid), 3 barricades
on the path, takes the day shots, calls the night, deploys 2 posts, pauses, takes the night
shots, then measures, ends the night, adds 20 towers and measures again. Each shot is taken twice
in the same frame state: today's markers, then the cards.

Run: `-- --mute --sandbox --seed=4242`, window 1280x720, Godot 4.7.2, GL Compatibility, this
Intel Mac. Load during the final run 6.7-15 (`uptime`).

Placeholder art: hand-written SVG in the `lovecraft-flat` palette of the rifleman sprite
(teal `#070d0e`-`#2e4a50`, amber rim `#ffb347` on the left), one body + one white glow layer per
kind, tinted in game by the attack colour. They show size, anchoring and readability, not the
final art.

| File | What |
|---|---|
| [art-sheet.png](LT-213/art-sheet.png) | the 13 placeholder cards at 160 px per cell (10 towers, barricade, post man, post lantern), glow layer shown amber |
| [cards-day-z1.png](LT-213/cards-day-z1.png) / [markers-day-z1.png](LT-213/markers-day-z1.png) | day, default zoom (one cell ≈ 31 px) |
| [cards-day-z25.png](LT-213/cards-day-z25.png) / [markers-day-z25.png](LT-213/markers-day-z25.png) | day, zoom 2.5 |
| [cards-night-z1.png](LT-213/cards-night-z1.png) / [markers-night-z1.png](LT-213/markers-night-z1.png) | night 1, lamp lit, 2 posts, 3 enemies on the board |
| [cards-night-z25.png](LT-213/cards-night-z25.png) / [markers-night-z25.png](LT-213/markers-night-z25.png) | the same at zoom 2.5 |
| [cards-day-late-z1.png](LT-213/cards-day-late-z1.png) / [markers-day-late-z1.png](LT-213/markers-day-late-z1.png) | day 2, 38 towers (late-game density) |

What the shots show [M]:

- **Kinds read by silhouette** at zoom 2.5 (watchtower, harpoon gun, menhir, shed, cannon,
  lattice searchlight, coil, arch). At default zoom the silhouettes are 25-35 px tall and still
  differ in outline; the attack-colour rim on the plinth is what tells two dark shapes apart
  fastest, as the plate frame does today.
- **The plinth gives the "building" read** the owner asked for: the cluster reads as a fortified
  village round the lighthouse, not as tiles with letters.
- **State on the plinth top:** lit plinths at night (amber) are very loud at 0.55 tint over the
  whole top (cards-night-z25): the lit set is obvious, but it pulls the eye from enemies. The
  code slice should use a weaker top tint (≈ 0.3) plus the state colour on the rim (§4).
- **Level notches are too small at default zoom** (3 px) and only just readable at zoom 2.5.
  Today's pips have the same problem; the honest fix is level-specific art (Q2).
- **Barricades** (brown, low, no plinth) read as a different thing from towers at both zooms.
- **Posts** (two men + lantern, top left in cards-night-z25) read as people, not buildings. At
  default zoom they are tiny (~15 px); the lantern glow is what marks them at night.
- **Occlusion:** a card 1.2 cells tall (watchtower, searchlight) hides part of the hex behind
  it; an enemy there shows its head and HP bar only. With the 1.25-cell cap and narrow tops
  (§8) this is acceptable; no enemy was fully hidden in the shots, but the shots had only 3
  enemies, so this is a watch item for the verify slice (a measure, not a decision).
- **The 3D lighthouse** in these shots is still LT-217's look A; LT-243 replaces it.

## 4. Look rules (for the code slice)

| Item | Tower | Barricade | Post |
|---|---|---|---|
| Base | hex plinth, `PLINTH_H` 0.14 cells, 0.88 of the hex, top `#2b4549`, sides `#14262a` / `#0b1618` (left / right faces) | none (today's ground bed stays) | none |
| Base rim | attack colour, 1.5 px; state colour (lit amber / shadow violet / preview tint) replaces it while a state is on | — | — |
| Plinth top | `plate_color` mixed into the top at 0.3 (disabled: darkened as today) | — | — |
| Card | `<tower id>` (later `<id>-l2`, `<id>-l3a`, `<id>-l3b` if Q2 picks them), foot on the plinth top centre | `barricade` (and `barricade-damaged` below 50 % HP if painted), foot 0.12 cells south of the centre | `post_man` × `crew` side by side (11 px apart at scale 1) + `post_lantern` left of them |
| Glow layer | `<key>-glow`, tinted by the attack colour, alpha 0.35 by day → 1.0 at night | none | the men's `post_man-glow` (hand lanterns), attack colour (LT-251; was a pole lantern); plus a game-drawn additive halo of 0.3 cells round each lantern (the glow layer's alpha centroid), attack colour, none by day, full at night |
| Level | `level + 1` notches on the plinth front, the branch letter after them (fallback when no level art) | — | — |
| Lit / shadow dot | at the card's top right | — | beside the men |
| HP bar | — | above the card | — |
| Pick area | the card's opaque pixels (alpha ≥ 0.25, a mask built at load) ∪ the plinth's top and drawn faces (S10: the transparent canvas does not pick, see the review LT-213/S7) | the card's opaque pixels ∪ the HP bar | not picked (as today) |
| Shot origin | the art's `muzzle` point (if given), else the plinth top centre | — | the men's chest height |
| Night tint | `FigureLight.gain` on body and plinth; glow untinted | gain | gain |

Missing art for a key (no `sprite.json`) draws today's marker for that building, so mixed sets
work while brushwork paints.

## 5. Performance [M]

Per frame, averaged over 60 frames, same frame state, both arms in one run:

| State | Markers: draw calls | Cards: draw calls | Primitives (markers / cards) |
|---|---|---|---|
| night, 18 towers + 2 posts + 3 barricades, zoom 1 | 568 | 255 | 42 668 / 41 414 |
| day, 38 towers + 3 barricades | 725 | 387 | 42 795 / 42 069 |

Today's letters cost a draw call each per glyph string (the plate, letter, pips and branch are
separate primitives with font textures); a card is one texture rect plus a few untextured
polygons. Process time was also logged but the machine was loaded (6.7-24 over the runs), so it
is not used. The web build has the same canvas renderer (Compatibility); fewer draw calls is a
gain there. For the shipped art: put all building cards in **one atlas texture** (or a few) so
consecutive card draws batch; mipmaps on (`TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` on the
EntityLayer) because cards are drawn at 31-78 px per cell from 160 px art.

Late-game count: the sandbox reached 38 towers on one front without trying; with 20 waves a
realistic ceiling is ~40 towers + 6 barricades + ~6 posts. The measured 38-tower frame is that.

## 6. Edit map (code slice)

| File | Function (lines on 442dba7) | Change |
|---|---|---|
| `scenes/board/building_art.gd` (new) | — | `class_name BuildingArt`: loads `res://assets/buildings/<key>/sprite.json` + `<key>.png` + `<key>-glow.png` once; `card(key) -> Card` (`texture`, `glow`, `foot: Vector2` px, `muzzle: Vector2` px or `(-1,-1)`, `px_per_cell` 160) or null; `key_of(t: TowerRecord) -> String` (level art first, then the base id; Q2) |
| `scenes/board/entity_layer.gd` | `draw_ground` 138-158 | skip `_draw_tower_ground` for a tower that has a card |
| | `_draw_figures` 194-245 | towers / barricades with a card: draw through `_draw_building` / `_draw_barricade_card` without the figure transform (they project their own points; scale `k` passed in) |
| | `_draw_tower` 374-396 | dispatch: card → new `_draw_building(t, k)` (plinth, card, glow, notches, branch, dot); no card → today's code (fallback) |
| | `_draw_barricade` 419-443, `barricade_box` 407-414 | card → card + HP bar above it; the box from the card rect |
| | `_draw_post` 446-478 | card → men with their lantern glow (§4; LT-251: no pole lantern); else today's stick men |
| | `tower_anchor` 179-181 | unchanged (cell centre on the surface: plinth, pick fallback); add `building_top(cell) -> Vector2` (plinth top centre) and `muzzle_anchor(t) -> Vector2` (art's muzzle, else `building_top`) |
| | new `building_hit(t, p) -> bool` (S10; was `building_box`) | `p` on an opaque card pixel (`BuildingArt.Card.mask`) or in the plinth top / a drawn face, board px at the figure's own scale |
| | `plate_color` 317-319, `state_border` 337-350 | reused for the plinth top tint (weight 0.3) and rim |
| `scenes/board.gd` | `tower_at_screen` 253-288 | towers with a card: `entity_layer.building_hit(t, p)` instead of the scaled `LETTER_PLATE`; barricades: `barricade_hit` |
| `scenes/board/fx_layer.gd` | `_tower_end` 381-382 | `entity_layer.muzzle_anchor` of the tower on that cell |
| `scenes/board/overlay_layer.gd` | `_draw` 19-31 | the hovered build-list tower: the card at alpha 0.55 on a ghost plinth, else the ghost letter |
| `scenes/board.gd` | `_ready` near 124-127 (EntityLayer creation) | `entity_layer.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` |
| `assets/buildings/` (new, from brushwork) | — | §8; the code slice adds one placeholder set (the prototype's SVG rendered to PNG) so the look can be reviewed before the real art |

Read, do not change: `BoardView.project` 155-157, `cell_h` 167-171, `figure_scale` 239-243,
`depth` 233-234; `FigureLight.gain` (`figure_light.gd:62-75`); `LookCatalog.color` / `tower_look`
(`look_catalog.gd:162`); `Lighthouse3D` (LT-243 owns it; reuse nothing at code level, only the
palette and the 160 px contract).

Tests (tests slice) must pin:
1. The card's foot is drawn at `view.project(centre, cell_h + PLINTH_H)` (±1 px) on a flat and a
   raised cell.
2. Only near-facing plinth faces are filled (a hex has 3; the count per tower is 4 polygons).
3. `building_hit` is true on an opaque card pixel and on the plinth, false on the card's
   transparent corners; `tower_at_screen` on an opaque point of the card above the cell picks
   that tower, a click on the rear tower's plinth or card picks the rear tower, an empty cell's
   centre is not taken by a neighbour's canvas, and of two overlapping opaque areas the nearer
   (larger depth) wins.
4. A key without art draws today's marker (no crash, the letter plate path runs).
5. A post never gets a plinth; a barricade never gets a plinth and its HP bar is above its card.
6. `muzzle_anchor` projects to the art's muzzle pixel (±2 px) at zoom 1 and 2.5.
7. `BuildingArt` rejects a `sprite.json` without `anchor` or `canvas`, with a wrong `px_per_cell`,
   or whose `canvas` is not the PNG's (or glow PNG's) size (error, not a silent default).
8. The figure order (`figure_before`) is unchanged: a tower and an enemy at equal depth draw
   tower first.

Controls (6): drop `+ PLINTH_H` from the foot (1 fails); fill all faces (2 fails); keep the
`LETTER_PLATE` pick (3 fails); remove the fallback (4 fails); give posts a plinth (5 fails);
ignore `muzzle` (6 fails).

## 7. Placeholder plan

Until BRU paints: the code slice converts the prototype SVGs (`.data/lovecraft-td/LT-213/
lt213_proto/art/*.svgsrc`, generator `lt213_svg.py`) to PNG + `sprite.json` under
`assets/buildings/` and ships them behind the same `BuildingArt` seam, so the owner can approve
the look in the game. Real art replaces files, no code change.

## 8. brushwork handoff (towers, barricades, posts)

Same contract as the lighthouse (LT-242 §6), so one sprite-mode setup paints all of them.
Enemies: same scale and files, plus size classes and flyers, in `LT-155-enemy-sprites.md`.

| Item | Value |
|---|---|
| Style | `lovecraft-flat`: near-black teal masses (`#070d0e`-`#2e4a50`), 3-4 flat value steps, no outlines, thin amber rim `#ffb347` on the **left** only; barricades in one dark brown (`#120c08`-`#5a4026`) |
| Scale | **160 px per cell** (one hex, flat to flat) |
| What | the building only: **no ground, no base, no plinth** (the game draws the plinth) |
| View | as the board camera sees it: straight on, slightly from above (35° tilt); one light from the left |
| Tower size | canvas **160 x 224**; building ≤ **160 px wide** (1 cell) at the foot line and ≤ **200 px tall** above the foot (1.25 cells); anything above 96 px (0.6 cell) ≤ **80 px wide**, so enemies on the hex behind stay visible |
| Tower foot | bottom centre of the building, e.g. **(80, 216)**; it is placed on the plinth top centre |
| Tower muzzle | the point a shot leaves from (gun muzzle, lamp lens, rune centre), in px; optional |
| Barricade | canvas **160 x 96**, ≤ 150 px wide, ≤ 70 px tall, foot **(80, 90)**; optional `barricade-damaged` (same size) shown below 50 % HP |
| Post | `post_man` canvas **48 x 88**, foot **(24, 84)**, one standing militia man with a long gun and a hand lantern, plus `post_man-glow` (the lantern, white; tinted by the attack colour, faded in at night like a tower's glow). LT-251 (owner, BRU-127 review): no `post_lantern`, "Убрать, хватит фонаря в руках". The game draws the night halo round the lantern itself, centred on the glow layer's alpha centroid, so no lantern point is needed in `sprite.json` |
| Identity | each tower's silhouette must differ at 30 px tall (default zoom): one dominant shape per kind (watchtower, harpoon gun, menhir, shrine, shed, cannon, lattice lamp, coil, arch, obelisks) — see `art-sheet.png` |
| Layers | `<key>.png` (body, RGBA) and `<key>-glow.png` (the lit parts only — window, lens, rune, flame — in **white**, plus a soft halo ≤ 40 px radius; the game tints it with the tower's attack colour and fades it in at night); transparent elsewhere |
| Levels | per Q2: `<id>.png` only (10 sets), or also `<id>-l3a.png` / `<id>-l3b.png` (30), or `<id>-l2.png` too (40); same canvas and foot as the base |
| Metadata | `sprite.json`: `{"px_per_cell": 160, "canvas": [w, h], "anchor": [x, y], "muzzle": [x, y]}` (muzzle optional) |
| Aim (LT-249) | optional: a tower whose part turns towards its target (coast battery barrel, harpoon gun, searchlight lamp, rifleman's rifle) adds `"aim": {"pivot": [x, y], "elevation": [lo, hi], "rest": deg, "over": bool}` to `sprite.json` and `<key>-aim.png` (the turning part only, same canvas, painted at rest pointing right, level; `muzzle` is then its tip), optional `<key>-aim-glow.png` (its lit parts); the body must look whole without it. Full contract and checks: `LT-249-aiming-towers.md` §1.1, §4 |
| Paths | `assets/buildings/<key>/<key>.png`, `<key>-glow.png`, `sprite.json`; keys = tower ids of `data/towers.json`, `barricade`, `post_man` |
| Import | lossless, mipmaps on, filter linear with mipmaps, 2 px transparent margin |
| Check | the brushwork backdrop preview on a board crop at 31 px and 78 px per cell, day and night; the set side by side at 31 px (identity row) |

## 9. Вопросы владельцу

**Вопрос 1. Каким стилем рисовать башни, баррикады и посты?**
Сейчас башни на поле — буквы на табличках. Маяк вы решили делать нарисованной картинкой на
объёмном основании. Варианты (скриншоты «cards-…» против «markers-…» в `docs/design/LT-213/`):
- **Картинка на низком постаменте, как маяк (Recommended).** Каждая башня — нарисованная в
  брашворке плоская картинка, стоящая на тёмном шестиугольном постаменте по своей клетке; край
  постамента в цвете атаки башни. Баррикады и посты — без постамента. Плюс: один стиль с маяком,
  поле читается как «укреплённая деревня», в прототипе отрисовка даже дешевле нынешней. Минус:
  нужно нарисовать минимум 13 картинок; высокая башня частично закрывает врага на клетке позади.
- **Картинка без постамента.** То же, но картинка стоит прямо на земле. Плюс: проще. Минус:
  башня теряет «вес» здания и хуже отличается от баррикады; состояние «освещена» негде показать,
  кроме таблички на земле, как сейчас.
- **Объёмные 3D-модели башен.** Минус: не совпадает с нарисованным маяком (на скриншотах LT-242
  такое смешение выглядело «наклеенным»), 10 моделей строить кодом, и враги всегда рисовались бы
  поверх башен, даже стоя за ними.

**Вопрос 2. Сколько картинок рисовать на одну башню (как видно уровень)?**
У каждой из 10 башен есть уровни 1, 2 и две ветки третьего (a / b). На обычном масштабе клетка
~31 пиксель, и маленькие риски уровня на постаменте почти не видны (сейчас с точками-пипсами то
же самое).
- **Одна картинка на башню, уровень — риски и буква ветки на постаменте (Recommended для
  начала).** 10 картинок. Плюс: быстро, можно выпустить и посмотреть в игре. Минус: уровень
  читается только при приближении.
- **Плюс отдельные картинки для веток 3 уровня.** 30 картинок. Плюс: прокачанная башня заметно
  меняется («a» и «b» выглядят по-разному). Минус: втрое больше работы брашворку.
- **Своя картинка на каждый уровень.** 40 картинок. Плюс: уровень виден всегда. Минус: вчетверо
  больше работы; разница 1→2 уровня мала по смыслу.

**Вопрос 3. Как выглядит ночной пост?**
Пост — 2 человека из резерва, которых ставят ночью и которые уходят на рассвете.
- **Фигурки людей и фонарь на шесте, без постамента (Recommended).** Плюс: сразу видно «люди в
  поле, временно», отличается от построек. Минус: на обычном масштабе мелко (~15 пикселей),
  ночью заметен в основном фонарь.
- **Маленькая палатка / бивак картинкой.** Плюс: крупнее и заметнее. Минус: выглядит как
  ещё одна постройка, путается с башнями.
- **Оставить нынешних человечков из линий.** Минус: выбивается из нарисованного стиля.
