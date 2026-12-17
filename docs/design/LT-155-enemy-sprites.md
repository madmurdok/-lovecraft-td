# LT-155: enemy sprite convention (design, slice S1)

The enemy counterpart of the building sprite contract (LT-213 §8, LT-242 §6). It is a
separate note, not a section in LT-213, because enemies add fields buildings do not have
(size classes, flyer placement, an overlay centre) and LT-154 builds on it alone. LT-213 §8
links here. GDD §9a points to both.

## Кратко (для владельца)

Враги будут нарисованными картинками, как башни: каждая стоит «ногами» на точке пути, а
всё, что игра рисует поверх (полоса здоровья, кольца, мерцание, красный оттенок безумия),
остаётся. Ниже размеры каждого врага в пикселях, как рисовать летуна и что выгружать из
brushwork. Три вопроса в конце: насколько крупными делать врагов, как показать высоту
полёта ночного призрака и насколько сильно безумие окрашивает нарисованных врагов.

## 0. Short answer

- Same scale as buildings: **160 art px per cell**, same files (`<key>.png`, optional
  `<key>-glow.png`, `sprite.json`), same loader (`BuildingArt`, a second instance on
  `res://assets/enemies`).
- Key = the enemy **def id** of `data/enemies.json` (`cultist`, `hybrid`, `deep_one`,
  `night_gaunt`, `shoggoth`). A fake has its real kind's def, so it draws the same card
  (GDD: fakes must be indistinguishable).
- Four size classes (§2); the art carries its size, `data/enemies.json` gets no field.
- Foot anchor = bottom centre between the feet; a flyer's anchor is a point **40 px below
  its talons** (§3), placed at the game's flight altitude.
- New optional `sprite.json` field `center` [x, y]: where rings, HP bar, pick and shot ends
  centre (§4).
- brushwork: draw at **320 units per cell**, export `--sizes 512` (§6).

## 1. What exists [R]

- `BuildingArt` (`scenes/board/building_art.gd`) loads `<dir>/<key>/sprite.json` +
  `<key>.png` + optional `<key>-glow.png`; `sprite.json` is the flat LT-213 schema
  `{"px_per_cell": 160, "canvas": [w, h], "anchor": [x, y], "muzzle"?, "placeholder"?}`;
  `canvas` must equal the PNG size; `_init(p_dir)` already takes another root.
- Enemies are circles: `_draw_enemy` (`scenes/board/entity_layer.gd:975`), radius from the
  look row (`LookCatalog` built-in `enemy`, 0.25 cell; `data/looks.json` is empty). No
  enemy has a size field; all five kinds draw at 0.25 cell.
- Flyers (`night_gaunt`, `def.flying`) are drawn at `figure_anchor(p, true)`
  (`entity_layer.gd:238`): lifted to `view.flight_h()` = max(`ROCK_H` 0.3, top map level)
  cells. They have no ground shadow.
- Scale on screen: 1 cell = 40 board px; 31 screen px at default zoom, 78 at zoom 2.5,
  156 on a 2x screen at max zoom (LT-242 §2). 160 px per cell is sharp at the top end and
  mipmapped below.
- Reference figure: `post_man` (a militia man) is 48 x 88 art px (0.3 x 0.55 cell).
- The lighthouse (LT-248) ships brushwork's schema-2 `sprite.json` unchanged, drawn at
  1 unit = 1 px (`size 1024`); the BRU-127 buildings were installed into the flat schema.
  BRU-155: brushwork's default `--sizes 64,128` gives 14 x 21 px sprites; LT used
  `--sizes 512` (0.5 px per unit = 160 px per cell at 320 units per cell).

## 2. Size classes (art px at 160 px per cell)

Box = the largest the painted figure may be; the PNG adds a 2 px transparent margin on each
side (canvas = box + 4). On screen = height at default zoom (31 px per cell).

| Class | Kinds | Figure box w x h (cells) | Max canvas | Anchor (walker) | On screen (default zoom) |
|---|---|---|---|---|---|
| S, man-size | `cultist`, `deep_one` | **64 x 96** (0.4 x 0.6) | 68 x 100 | (34, 98) | 12 x 19 px |
| M, big | `hybrid` | **80 x 112** (0.5 x 0.7) | 84 x 116 | (42, 114) | 16 x 22 px |
| F, flyer | `night_gaunt` | **128 x 80** (0.8 x 0.5), plus 40 px gap below (§3) | 132 x 124 | (66, 122) | 25 x 16 px |
| L, boss | `shoggoth` | **160 x 128** (1.0 x 0.8) | 164 x 132 | (82, 130) | 31 x 25 px |

Rules:
- The canvas may be smaller than the max (brushwork trims); `canvas` is always the PNG's
  own size and `anchor` the foot inside it.
- S matches the militia man (0.55 cell), so a cultist reads as a person next to a post.
  A Deep One pack (4-6) must stay apart at 0.5 s spacing: 0.4 cell wide keeps them
  separable on the path.
- Height ≤ 0.8 cell keeps an enemy from hiding the tower plinth on the hex behind (the
  same reason LT-213 §8 caps a tower's upper part at 80 px wide).
- Today's circle is 0.5 cell across (15.5 px); S is a little narrower and taller. Q1 asks
  whether all classes should be 1.5x larger.

## 3. Anchor and flyers

- **Walker anchor**: bottom centre of the figure on its contact line (between the feet;
  a shoggoth: the middle of its base). It is placed on `body_anchor(p)`, the path point on
  its surface, exactly where today's circle centre is.
- **Flyer anchor** (Q2 recommended option): the canvas keeps a **40 px (0.25 cell)
  transparent gap** under the talons, and the anchor is at the bottom of that gap, centred
  on the body. The game places it at `figure_anchor(p, true)` (flight altitude 0.3 cell or
  the top map level, about 8 px up at default zoom); the gap adds about 0.25 cell more, so
  the flyer clearly floats above walkers, rocks and barricades. The gap is in the art, so
  no new constant in code.
- **Ground shadow** (Q2): a soft dark ellipse 0.4 x 0.15 cell at `body_anchor(p)` on the
  ground canvas (`_draw_enemy_ground`), alpha 0.35 times the body alpha, so the player sees
  which cell the flyer is over. Drawn by the game; never painted into the sprite.
- View, light: as the board camera sees it (straight on, 35° tilt, LT-242 §2), one light
  from the left (amber rim `#ffb347` on the left only), like the buildings.

## 4. `sprite.json` and layers

```json
{"px_per_cell": 160, "canvas": [68, 100], "anchor": [34, 98], "center": [34, 52],
 "placeholder": true}
```

| Field | Meaning |
|---|---|
| `px_per_cell` | must be 160 (`BuildingArt.PX_PER_CELL`) |
| `canvas` | [w, h] = the PNG's size (and the glow PNG's) |
| `anchor` | foot point (§3), art px |
| `center` | optional; the body's centre, art px: the centre of the rings (look ring, madness outline, vuln outline, revealed ring and slash, sealed lid, debug-fake ring), of the pick and of shot ends. Default: the canvas centre (right for S, M, L; a flyer must give it, because the gap moves the canvas centre off the body) |
| `placeholder` | optional, as for buildings |
| `muzzle` | not used by enemies |

Layers:
- `<key>.png`: body, RGBA, opaque masses, `lovecraft-flat` palette (near-black teal
  `#070d0e`-`#2e4a50`, 3-4 flat value steps, no outlines).
- `<key>-glow.png` (optional): eyes, lures, bioluminescence, **painted in their own
  colour** (unlike buildings: an enemy has no attack colour to tint with, and the glow
  colour is part of its identity), soft halo ≤ 8 px; same canvas. The game draws it
  untinted, alpha `CARD_GLOW_DAY` (0.35) by day up to 1 at night, times the flicker
  fade. Style 1 of GDD §9a ("light only from eyes") is this layer.
- Paths: `assets/enemies/<def id>/<def id>.png`, `-glow.png`, `sprite.json`.
- Import: lossless, mipmaps on, filter linear with mipmaps (same `.import` as buildings).
- Animation (walk/death cutout, GDD §9a) is out of scope: one still card per kind. The
  game's per-frame effects (flicker, torn-frame double) are the only motion for now.

## 5. What the game draws over the card

Today, `_draw_enemy` (`entity_layer.gd:975-1023`) draws in this order, all inside the
figure's scale transform round `figure_anchor(p, flying)` (`_draw_figures`, 502-520), every
colour through `_lit` (CPU light gain):

1. torn-frame double (flicker dip > 0.5): a faint copy 0.15 cell to the right;
2. body circle (look colour, madness red lerp, revealed-fake grey, flicker alpha:
   `_enemy_color` 1046);
3. look `ring` (dark rim, if the look has one);
4. bleed drops below the body (`bleed` marker);
5. madness outline (3 px, alpha × madness);
6. sealed lid (silver arc above, `sealed`);
7. vuln outline (`vuln`);
8. revealed ring + slash (`e.revealed`);
9. debug fake ring;
10. HP bar (back, then fill) 0.4 cell above the centre, faded by the flicker dip.

Under every figure, on the ground canvas: the dashed slow ring (`_draw_enemy_ground`,
1056) and the selection ring (`overlay_layer.gd:55`, at `board.last_pos`).

With a card, the order stays; step 1 draws the card (offset, ghost alpha) instead of a
circle, step 2 draws the card instead of the circle, steps 3-9 centre on `center` with
radius `max(look radius, half the card width in cells)` capped at 0.5 (S, M: 0.25 as
today; F: 0.4; L: 0.5), bleed drops start at the anchor, the HP bar sits 2 px above the
card's top edge (width 0.6 cell as today).

Card modulate: `_card_gain()` (light) × madness tint `WHITE.lerp(COLOR_ENEMY_MAD, madness ×
w)` (w per Q3) × alpha `1 - dip`; a revealed fake: `Color(REVEALED_BODY, REVEALED_ALPHA)`
instead of the madness tint. The look colour does not tint a card (it is the circle's
colour, not the painting's).

## 6. brushwork export settings

- Work in sprite mode, `lovecraft-flat`, subject `figure` (walkers, flyer) or `building`
  (shoggoth: no person-size line).
- **Scale: 320 canvas units per cell** (2 units per game px), so brushwork's unit rules
  (64-unit margin, 96-unit anchor drop, strokes) work at sizes it is tuned for. Canvas
  sides are multiples of 64, at least 256, and hold figure + 64-unit margin on each side
  + the 96-unit drop below the anchor (W ≥ box w + 128, H ≥ box h + 160):

| Class | Figure box (units) | `--canvas` |
|---|---|---|
| S | 128 x 192 | `256x384` |
| M | 160 x 224 | `320x384` |
| F | 256 x 160 + 80 gap | `384x448` |
| L | 320 x 256 | `448x448` |

- Feet on brushwork's anchor line (`y = H - 96`, `x = W / 2`); a flyer's talons 80 units
  above it (the gap of §3).
- Glow: parts with `data-layer="glow"` (exported as `png/glow-512.png`, same crop as the
  body). `center`: a `data-points` mark named `center` (exported as `points_px.center`).
- **Export: `--sizes 512`** (0.5 px per unit = 160 px per cell), until BRU-155 changes the
  default. The PNG is trimmed with a 2 px margin (the contract's margin).
- Install (conversion, as for BRU-127): copy `png/sprite-512.png` to `<id>.png` and
  `png/glow-512.png` to `<id>-glow.png`; write the flat `sprite.json` from brushwork's
  `png[0]`: `canvas` = `px`, `anchor` = `anchor_px`, `center` = `points_px.center`,
  `px_per_cell` = 160. LT-154 keeps the flat schema (one reader for all `BuildingArt`
  cards); reading schema 2 directly, as the lighthouse does, is a later option.
- Check: brushwork backdrop preview on a night board crop at 31 px and 78 px per cell; the
  five kinds side by side at 31 px (each must be told apart by silhouette alone).

## 7. Edit map for LT-154 (line numbers on release-0.30.0 / this branch)

Change:

| File:line | Function | Change |
|---|---|---|
| `scenes/board/building_art.gd:13` | consts | `ENEMY_DIR := "res://assets/enemies"` |
| `building_art.gd:23-58` | `class Card` | `var center := Vector2.ZERO` (canvas centre when absent) |
| `building_art.gd:72` | `shared()` | add `static func enemies()`: a second cached instance on `ENEMY_DIR` (the `_init(p_dir)` seam exists) |
| `building_art.gd:113` | `_load` | read optional `center` |
| `building_art.gd:155` | `meta_error` | `center`, when present, must be a point (`_is_point`) |
| `scenes/board/entity_layer.gd:156` | `var art` | add `var enemy_art := BuildingArt.enemies()` |
| `entity_layer.gd:238` | next to `figure_anchor` | new `enemy_card(def) -> Card` (key = `def.id`) and `enemy_centre(e or def, p) -> Vector2`: `figure_anchor` + (`center` - `anchor`) × `card_scale(c, 1)`, else `figure_anchor`; the one point draw, pick and shot ends share (LT-128 I2) |
| `entity_layer.gd:785` | `_draw_card` | optional body modulate (light gain × tint × alpha) and glow modulate, or a sibling `_draw_enemy_card`; draw at k = 1 (enemies stay inside the figure transform) |
| `entity_layer.gd:975` | `_draw_enemy` | card branch per §5; no card: unchanged |
| `entity_layer.gd:1026` | `_draw_walker` | same card for a town walker (same kind, same picture), madness tint, no overlays |
| `entity_layer.gd:1046` | `_enemy_color` | keep for circles; the card modulate is derived next to it |
| `entity_layer.gd:1056` | `_draw_enemy_ground` | flyer ground shadow (Q2) |
| `scenes/board.gd:232` | `enemy_at_screen` | distance to `enemy_centre`, reach `max(PICK_RADIUS, card radius)` × scale |
| `scenes/board/fx_layer.gd:388` | `_body_end` | optional in LT-154: aim shot ends at `enemy_centre` (callers pass position and `flying`; the def is known while the enemy is in the snapshot, else keep `figure_anchor`) |

No change: `_draw_figures` (`entity_layer.gd:463`): enemies are not cell figures, so they
keep the scale transform (`own` is only for towers and barricades, line 502); `LookCatalog`
(cards are keyed by def id, not look id; a looks.json `radius` still sizes circles and the
overlay radius floor).

Read for context: `figure_card` / `card_scale` / `card_rect` (`entity_layer.gd:289-308`),
`_card_gain` / `_glow_color` (771-781), `_draw_post_card` (866, a small card inside the
same scale), `BuildingArt._load` (113) and `canvas_error` (180), `Board.flicker_dip`
(`scenes/board.gd:368`), tests `tests/building_art_test.gd` (loader fixtures),
`tests/figure_order_test.gd`, `tests/golden_replay_test.gd` (must stay unchanged:
drawing only).

Placeholder card for LT-154: `deep_one`, class S, 68 x 100, anchor (34, 98), center
(34, 52), `"placeholder": true`, green-teal hunched silhouette with two glow eyes.

## Owner questions

**Вопрос 1. Насколько крупными рисовать врагов?**
Сейчас каждый враг на поле — кружок диаметром полклетки (около 15 пикселей на экране при
обычном масштабе). Нарисованному врагу нужен размер: от него зависит, видно ли, кто идёт,
и не закрывают ли враги башни.
- **Как в §2 (Recommended).** Культист и глубоководный ростом с ополченца на посту
  (0,6 клетки, ~19 px на экране), гибрид чуть выше (0,7), ночной призрак с размахом крыльев
  0,8 клетки, шоггот на всю клетку. Плюс: люди и чудовища соразмерны постам и башням, стая
  глубоководных не сливается в пятно. Минус: на обычном масштабе мелкий враг — 12 px в
  ширину, детали видны только при приближении.
- **В 1,5 раза крупнее.** Культист 0,9 клетки (~28 px). Плюс: силуэт читается без
  приближения. Минус: крупные враги закрывают башню на клетке позади, стая из 6 глубоководных
  сливается, шоггот (1,5 клетки) перекрывает соседние клетки.
- **Все одного размера (как кружки сейчас).** Плюс: проще рисовать. Минус: шоггот-босс
  выглядит как культист, размер больше не подсказывает опасность.

**Вопрос 2. Как показать, что ночной призрак летит?**
Летун сейчас рисуется чуть выше дороги (на 0,3 клетки, ~8 px на экране), тени у него нет.
Нарисованный призрак на такой высоте выглядит идущим по земле, а без тени непонятно, над
какой клеткой он находится (это важно: из волны 16 он поднимает башни).
- **Выше на четверть клетки и тень на земле (Recommended).** Картинка призрака
  рисуется с пустым зазором снизу, так он висит ~16 px над дорогой; игра рисует под ним
  мягкую тёмную тень. Плюс: сразу видно «летит» и «над этой клеткой». Минус: тень — новый
  элемент на поле, его надо будет проверить в тумане.
- **Только тень, высота как сейчас.** Плюс: меньше перекрывает башни позади. Минус: полёт
  читается слабо.
- **Как сейчас (без тени, низко).** Плюс: ничего не менять. Минус: призрак не отличить от
  пешего врага по положению.

**Вопрос 3. Насколько безумие окрашивает нарисованных врагов?**
Сейчас при безумии кружки врагов краснеют полностью и получают тёмную обводку. Если так же
залить картинку, рисунок превратится в красное пятно и детали пропадут.
- **Наполовину (Recommended).** Картинка смещается к красному на 50 % в полном безумии,
  плюс тёмное кольцо, как сейчас. Плюс: угроза видна, силуэт читается. Минус: слабее, чем
  нынешний эффект у кружков.
- **Полностью, как кружки.** Плюс: самый сильный сигнал. Минус: в безумии все враги —
  одинаковые красные силуэты, тип врага не разобрать.
- **Не красить, только кольцо.** Плюс: рисунок не меняется. Минус: безумие почти не видно
  на врагах; остаются только экранные эффекты.
