# LT-250: barricade variants chosen by placement (design, slice S1)

Paired with brushwork BRU-133 (the art). Base: release-0.34.0. Card contract: LT-213 §8.
Parallel design slices on the same drawing files: LT-249 (aimable tower parts, muzzle flash),
LT-257 (annexes next to the lighthouse); see §2 for the exact functions this task touches.

## Кратко (для владельца)

Сейчас каждая баррикада на поле — одна и та же картинка (рогатки с мешками). Задача: несколько
разных картинок «завала из хлама» (телега, бочки и сети, двери и скамьи…), и игра сама выбирает,
какую поставить. Предложение: картинку выбирает **место** (клетка), по простому правилу, которое
гарантирует, что **две соседние баррикады никогда не одинаковые**, а картинка на клетке **не
меняется**, пока баррикада стоит (ничего не «мигает», когда рядом строят или продают). Решено
(§6): 6 картинок, у каждой своя «повреждённая» версия (ниже половины прочности); пока брашворк их
не нарисовал, игра работает с тем, что есть (сегодня одна картинка, выглядит как сейчас).

## 0. What exists [read]

- `BuildingArt.card(key)` (`scenes/board/building_art.gd:112`) loads `assets/buildings/<key>/`
  (`sprite.json` + `<key>.png` + optional `<key>-glow.png`), cached per key, null when the key
  has no `sprite.json` (the board then draws today's code-drawn stakes).
- Barricade keys: `KEY_BARRICADE = "barricade"` and the optional `KEY_BARRICADE_DAMAGED =
  "barricade-damaged"` (shown below 50 % HP; not painted yet). Today only `barricade` exists,
  `placeholder: true`, canvas 160x96, foot (80, 90).
- Three readers pick the barricade card, each by the constant key:
  `EntityLayer.figure_card` (`entity_layer.gd:312-320`, used by `_draw_barricade:729` and the
  figure sort at `:527`), `_draw_barricade_card` (`:870-885`, the damaged swap) and
  `barricade_hit` (`:449-462`, the click mask). Note: `barricade_hit` always tests the base
  card's mask, even when the damaged card is drawn (a latent mismatch this task closes).
- `BarricadeRecord` (`sim/view/barricade_record.gd`): `id`, `cell`, `centre`, `hp`, `max_hp`,
  `built_today`. Barricades stand on any walkable cell outside the floor ban (LT-176 §6); there
  is no "road" tile: enemies follow a flow field that re-plans on every build (LT-172,
  `ROUTE_PLANNED`).
- Grids: hex (`sim/grid/hex_grid.gd`, axial `(q, r)`, neighbour offsets `(±1,0) (0,±1)
  (1,-1) (-1,1)`) and square (`(x, y)`, 4 neighbours `(±1,0) (0,±1)`).

## 1. Decisions

**D1. The rule: a fixed colouring of the cell, no neighbour or route input.**
`index = posmod(cell.x - cell.y, n)` where `n` = the number of barricade variants that exist.
- Hex: a neighbour differs by `x - y` in {±1, ±2}, never 0 mod n for n >= 3, so **two adjacent
  barricades never share a variant when n >= 3**. Shipped n = 6 (owner Q1): ±1, ±2 mod 6 are
  1, 5, 2, 4, all non-zero, so all 6 hex neighbours differ from the cell; the nearest repeat
  is 3 steps along the NE-SW line (offset (1,-1): x - y changes by 2 per step) and 6 steps along
  a row or the other diagonal (x - y changes by 1 per step). Square: neighbours differ by ±1, distinct for n >= 2 (n = 6 included).
- Pure arithmetic on the cell id: deterministic, replay-safe, no RNG, no `hash()` (its value is
  not promised stable across Godot versions), no sim state read. Same cell on any map, any run,
  any save/load gives the same variant.
- Rejected inputs: **road direction** (no road tile; the flow-field direction changes on every
  re-plan, so the picture would swap mid-wave; and a card is a front view, a direction needs
  6 painted facings), **neighbours** (built/sold towers or barricades would swap the picture:
  flicker; and the 3-colouring already gives "neighbours differ" without reading them),
  **barricade id** (a per-build look; offered as owner Q2, not the default: rebuilding on the
  same cell would show different junk, and the id comes from the sim's shared counter).

**D2. Stability.** The variant depends only on the cell, so it never changes while the barricade
stands: not on a neighbour's build/sell, HP change, day/night, re-plan or zoom. The only swap is
today's damaged swap (D4). Rebuilding on the same cell shows the same variant.

**D3. Keys and files.** Variant 0 is today's `barricade` (unchanged path, so the shipped art and
the LT-213 contract stay valid); further variants are `barricade-2` ... `barricade-6` (owner Q1: 6), each its
own folder by the existing contract: `assets/buildings/barricade-2/barricade-2.png` +
`sprite.json`. No new `sprite.json` field, no loader change. Same canvas 160x96 and foot
(80, 90) for all (the HP bar sits on the card's top edge, so it already follows each card; a
same canvas keeps the bar height steady across a row).

**D4. Damaged.** Variant key `k` uses `k + "-damaged"` below 50 % HP when it exists
(`barricade-damaged`, `barricade-2-damaged`, ...), else the variant's own body. Never another
variant's damaged card (that would swap the junk pile at half HP). Owner Q3: every variant
gets its own damaged picture (6 + 6 = 12 files); the fallback stays for a missing one.

**D5. Discovery and fallback.** `BuildingArt` probes `barricade`, then `barricade-2`,
`barricade-3`, ... and stops at the first missing key (a gap ends the list; no error, a gap is
not a broken file). Cached once per catalogue. `n` = the list size:
- `barricade` missing: no card, today's code-drawn stakes (as now), whatever else exists.
- n = 1 (today): every cell gets `barricade`, the board looks exactly as now.
- n = 2: square neighbours differ, hex neighbours may repeat (acceptable until the 3rd lands).
- n > 3: the rule still holds (neighbours differ), more variety along rows.
A broken variant file (`_load` push_error, null) ends the list at that key, as a gap.

**D6. One selection, three readers.** The card is chosen in one place
(`EntityLayer.barricade_card(b)`), used by drawing, the figure sort and the click test, so the
click mask is always the drawn picture's (also fixes the damaged-mask mismatch in §0).

**D7. Presentation only.** No file under `sim/` changes; golden replay/trace digests stay
byte-identical with any number of variants. `BuildingArt` reads only the record's `cell`.

**D8. Placeholders until BRU-133.** The acceptance needs the owner to see the rule in the game
window before the art exists, so the code slice ships throwaway cards made from today's
placeholder `barricade.png` (all `"placeholder": true`, canvas 160x96, foot (80, 90)), by pixel
operations only (no drawing), in one one-off script (not shipped):

| Key | Body = `barricade.png` ... |
|---|---|
| `barricade` | as is (today's file, untouched) |
| `barricade-2` | mirrored left-right |
| `barricade-3` | right stake frame cleared (alpha 0 for x >= 84) |
| `barricade-4` | left stake frame cleared (alpha 0 for x < 76) |
| `barricade-5` | squashed to 60 % height toward the foot (low pile) |
| `barricade-6` | stakes cleared, only the sandbag row kept (alpha 0 for y < 60) |

Each `<key>-damaged` = that variant's body with its top-right triangle cleared (alpha 0 above
the line from (40, 0) to (160, 70)) and rgb x 0.7 (darker, broken), so the half-HP swap is
visible. Six distinct silhouettes are enough to see "neighbours differ" and "fixed per cell" in
the window. The `.import` files are not committed (`.gitignore` excludes
`assets/buildings/*/*.import`); Godot regenerates them on import. BRU-133 overwrites all twelve.

## 2. Edit map (code slice)

Touched functions (for ordering against LT-249 / LT-257):
- `building_art.gd`: header doc comment (`:1-13`, add the variant keys), constants (`:21-22`,
  add `const BARRICADE_VARIANT_MAX := 8` probe cap), and **two new functions placed after
  `tower_card` (`:140-142`)**. Not touched: `Card`, `card`, `key_of`, `_load`, `meta_error`,
  `canvas_error`.
- `entity_layer.gd`: `figure_card` (`:312-320`), `barricade_hit` (`:449-462`),
  `_draw_barricade_card` (`:870-885`), one new function `barricade_card` placed next to
  `figure_card`. Not touched: `_draw_barricade`, `_draw_figures`, `_draw_building`,
  `_draw_card`, `card_rect`, muzzle/tower/post functions.

Steps:
1. `BuildingArt` (after `tower_card`):
   - `var _barricade_keys: Array[String]` + `_barricade_probed := false` (members, next to
     `_tower_keys:91`).
   - `func barricade_keys() -> Array[String]`: on first call probe `card("barricade")`, then
     `card("barricade-%d" % i)` for i in 2..BARRICADE_VARIANT_MAX, stop at the first null;
     cache; return the keys.
   - `static func variant_index(cell: Vector2i, n: int) -> int`: `posmod(cell.x - cell.y, n)`
     for n > 0, else 0. Doc comment states the hex/square neighbour guarantee.
   - `func barricade_card(cell: Vector2i, damaged: bool) -> Card`: null when the list is
     empty; else key = list[variant_index(cell, n)]; when `damaged`, `card(key + "-damaged")`
     if non-null; else `card(key)`.
2. `EntityLayer.barricade_card(b: BarricadeRecord) -> BuildingArt.Card`:
   `art.barricade_card(b.cell, _barricade_frac(b) < BARRICADE_DAMAGED_AT)`; the HP fraction
   expression moves out of `_draw_barricade_card` into a small `_barricade_frac(b)` helper.
3. `figure_card`: the `BarricadeRecord` branch returns `barricade_card(rec)`.
4. `_draw_barricade_card(b, c, k)`: drop the damaged lookup (now inside `c`); keep the frac for
   the HP bar width.
5. `barricade_hit`: `var c := barricade_card(b)` instead of the constant key.
6. `KEY_BARRICADE_DAMAGED` stays (still the damaged key of variant 0); grep its users after
   step 4 and remove it only if none remain.
7. Placeholders (D8): `assets/buildings/barricade-2/` ... `barricade-6/`, plus `barricade-damaged`
   and `barricade-N-damaged` folders (12 cards in all), then the editor import; launch the game window with `-- --mute` to see them.
8. Tests: `tests/building_art_test.gd` (fixture catalogue `tests/fixtures/buildings`: add
   `barricade-2` with a different opaque area than the existing `barricade` fixture, and
   `barricade-4` with no `barricade-3` for the gap case), `tests/visual_buildings_test.gd` for
   the board-level hit/draw checks.

Read for context: `BuildingArt.card`/`_load` (`:112-185`), `EntityLayer.card_rect`/`card_hit`
(`:327-333`, `:443-447`), `_barricade_foot`/`_barricade_bar` (`:859-868`), `HexGrid`
`NEIGHBOUR_OFFSETS`, `tests/visual_buildings_test.gd:495-514` (the existing barricade hit test).

## 3. Behaviours the tests must pin

1. `variant_index` is pure: same `(cell, n)` gives the same index on repeated calls and in a
   fresh `BuildingArt`; result in `[0, n)` for negative coordinates too.
2. Hex, n = 3 and n = 6: every cell of a `HexGrid` differs from each of its neighbours.
3. Square, n = 2 and n = 6: every cell differs from each of its 4 neighbours.
4. Discovery: `barricade` + `barricade-2` present, `barricade-3` missing, `barricade-4`
   present -> keys are exactly `["barricade", "barricade-2"]`.
5. No `barricade` card -> `barricade_card` is null and the barricade draws today's stakes, even
   with `barricade-2` present.
6. One variant (today's shipped assets) -> every cell draws `barricade` (no visual change).
7. Damaged: below 50 % HP a variant draws its own `-damaged` card when present, else its own
   body; never the damaged card of another variant.
8. Click test follows the drawn variant: a point opaque only in `barricade-2`'s fixture hits a
   barricade on a variant-2 cell and misses on a variant-0 cell.
9. Stability: building or selling a barricade/tower on a neighbouring cell does not change a
   standing barricade's card key.
10. Presentation only: golden replay/trace digests unchanged (no `sim/` diff; the existing
    golden tests cover it, no new test).

## 4. Brushwork handoff (BRU-133, ready to paste)

> **BRU-133: barricade variants (lovecraft-td LT-250).** Paint **6 barricade pictures, each with
> its own damaged version (12 files)**. The game shows a different picture on neighbouring cells
> (fixed per cell, never changes while the barricade stands; the damaged version replaces its
> own picture below half HP). All six must read as the same kind of object (a heaped barricade
> under an HP bar) with **the same visual weight**: none may look sturdier or flimsier than
> another, since all have the same HP. They differ in silhouette at 31 px per cell.
>
> | Key | Shows | `<key>-damaged` |
> |---|---|---|
> | `barricade` | overturned handcart on its side, broken wheel up, crates and sandbags against it | cart split, wheel fallen off, crates spilled |
> | `barricade-2` | harbour junk: barrels, coiled fishing nets, lobster pots, an oar across | barrels rolled apart, net torn and sagging |
> | `barricade-3` | town junk: a torn-off door and broken church pews on end, sacks, a chain across | door fallen flat, pews snapped |
> | `barricade-4` | two X-shaped stake frames (chevaux-de-frise) with sandbags in front (today's subject, repainted) | one frame broken and leaning, bags split |
> | `barricade-5` | a heap of rubble and stones with timber beams and a cart axle wedged in | beams knocked out, heap slumped lower |
> | `barricade-6` | stacked lobster-trap crates and a capsized rowing boat hull on top | hull stove in and slid off, crates crushed |
>
> Paths: `assets/buildings/<key>/<key>.png` + `sprite.json`, damaged in its own folder
> `assets/buildings/<key>-damaged/<key>-damaged.png` + `sprite.json` (e.g.
> `barricade-2-damaged/barricade-2-damaged.png`).
>
> - Contract: LT-213 §8 unchanged. Canvas **160 x 96**, foot **(80, 90)** (bottom centre),
>   `px_per_cell` 160; the junk **<= 150 px wide, <= 70 px tall** above the foot, filling most
>   of the width (it blocks the whole cell). `sprite.json`:
>   `{"px_per_cell": 160, "canvas": [160, 96], "anchor": [80, 90]}` (drop `"placeholder"`).
> - Style: `lovecraft-flat`, one dark brown range `#120c08`-`#5a4026`, 3-4 flat value steps, no
>   outlines, thin amber rim `#ffb347` on the **left** only; light from the left; no ground, no
>   shadow, no glow layer. Seen straight on, slightly from above (35° tilt).
> - One weight for all six: about the same width (120-150 px), height (50-70 px) and dark-mass
>   area; the HP bar sits 3 px above each picture's top. Roughly symmetric: enemies come from any
>   side, so nothing should point one way.
> - Distinct top line per variant (wheel / barrel humps / upright door / X stakes / beams /
>   boat hull) so the six differ at 31 px.
> - Damaged: the same pile, same footprint and foot, collapsed to about 2/3 of its height and
>   visibly broken; it must still be recognisably *its* variant (no swap of subject).
> - Import: lossless, mipmaps on, linear with mipmaps, 2 px transparent margin.
> - Check: the six side by side on a hex row at 31 px and 78 px per cell, day and night, and each
>   next to its damaged version.

## 5. Вопросы владельцу (answered, see §6)

**Вопрос 1. Сколько разных картинок баррикад рисовать?**
Баррикад на поле немного (3 на первом уровне маяка, +1 за уровень), но иногда их ставят рядом,
стеной поперёк прохода. Правило выбора гарантирует, что соседние баррикады разные, начиная с
трёх картинок.
- **3 картинки (Recommended).** Например: перевёрнутая телега, бочки с сетями, двери и скамьи.
  Плюс: соседи всегда разные, меньше всего работы художнику. Риск: в длинном ряду картинки
  повторяются через две клетки (A-B-C-A), что может быть заметно.
- **4 картинки.** Плюс: повтор реже, разнообразнее. Риск: на треть больше работы, при 3-6
  баррикадах на поле разница почти не видна.
- **6 картинок.** Плюс: почти никогда не повторяются. Риск: вдвое больше работы и сложнее
  держать их одного «веса», чтобы ни одна не выглядела крепче остальных.

**Вопрос 2. Если снести баррикаду и поставить на той же клетке заново, картинка та же?**
- **Та же (Recommended).** Картинка привязана к месту: на этой клетке всегда телега. Плюс:
  поле предсказуемо, нет «мигания». Риск: на одной и той же позиции игрок всегда видит одно и то
  же.
- **Новая при каждой постройке.** Картинка привязана к номеру постройки. Плюс: больше
  разнообразия. Риск: соседние баррикады иногда будут одинаковыми (правило «соседи разные»
  перестаёт работать).

**Вопрос 3. Рисовать ли каждой картинке «повреждённую» версию (видна ниже половины прочности)?**
Сейчас повреждённой картинки нет вообще: баррикада выглядит целой до разрушения, прочность
показывает только полоска над ней.
- **Нет, пока без них (Recommended).** Плюс: 3 картинки вместо 6, полоска прочности уже есть.
  Риск: повреждение видно только по полоске.
- **Да, у каждой своя.** Например, у телеги отваливается колесо, у бочек рассыпается куча.
  Плюс: сразу видно, какая баррикада вот-вот падёт. Риск: вдвое больше работы художнику.

## 6. Owner decisions

- Q1 (how many pictures): "6 картинок". Six variants `barricade`, `barricade-2` ... `barricade-6`;
  the rule still keeps neighbours distinct on hex and square (D1).
- Q2 (rebuild on the same cell): "Та же (Recommended)". The variant stays bound to the cell (D1,
  D2); no barricade id input.
- Q3 (damaged versions): "Да, у каждой своя". Each variant has its own `<key>-damaged`, shown
  below half HP, falling back to its own undamaged picture if missing (D4); BRU-133 paints 12.
