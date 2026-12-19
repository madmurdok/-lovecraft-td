# LT-249: aiming tower parts and muzzle flash (design, slice S1)

Paired with brushwork **BRU-132** (draws the art). Towers: `coast_battery`, `harpooner`,
`searchlight`, `rifleman` and their L3 keys (`-l3a`, `-l3b`): 12 card keys.
Extends the building card contract of `LT-213-visual-buildings.md` §8.

## Кратко (для владельца)

Сейчас ствол пушки, гарпун, винтовка и прожектор нарисованы прямо на картинке башни и всегда
смотрят вправо-вверх, куда бы башня ни стреляла. После задачи подвижная часть — отдельная
картинка, которую игра поворачивает к цели: пушка, гарпун и винтовка следят за врагом, прожектор
поворачивается вслед за своим лучом на земле. Ствол береговой батареи приподнимается тем
сильнее, чем дальше цель. В момент выстрела на конце ствола вспыхивает короткая вспышка, ствол
чуть откатывается назад. Светится у батареи только амбразура (щель в бункере). Всё это чистая
картинка: на игру, на сохранения и повторы не влияет. Пока брашворк рисует, в игре стоят простые
заглушки тех же форм. Вопросы — в §6.

## 1. Decisions

### 1.1 Layer format (sprite.json + files)

**One frame for every layer.** The aimable part is a separate PNG painted **in the same
160 x 224 canvas as the body**, already in place, at rest pose. So the body, the glow and the
aim layer stacked unrotated give exactly the picture the artist painted (identity check,
ghost preview and the "rest" look need no maths), and the converter frames all layers the same
way (BRU-127 §3 `frame.py`).

Files in `assets/buildings/<key>/`:

| File | Required | What |
|---|---|---|
| `<key>.png` | yes | body: everything that stays still (casemate, post, mast, hut). Must look whole with the aim layer removed (no hole where the barrel was) |
| `<key>-glow.png` | as today | the still lit parts, white (coast battery: the embrasure slit; rifleman: the hut window). Optional for the searchlight (its lit part turns) |
| `<key>-aim.png` | when `aim` is given | the turning part only (barrel + its axle hub, harpoon gun, rifle, lamp drum), painted **pointing right (3 o'clock), level, in full side view** |
| `<key>-aim-glow.png` | optional | lit parts that turn (the searchlight lens), white, same canvas; tinted and night-faded like `-glow` |

`sprite.json` gets one optional object, `aim`; the existing top-level `muzzle` becomes the
muzzle **on the aim layer** (a pixel of the aim PNG at rest) when `aim` is present:

```json
{"px_per_cell": 160, "canvas": [160, 224], "anchor": [80, 216], "muzzle": [154, 170],
 "aim": {"pivot": [80, 170], "elevation": [5, 30], "rest": 20, "over": false}}
```

| Field | Required | Meaning |
|---|---|---|
| `aim.pivot` | yes | [x, y] canvas px: the axle the aim layer turns round (the same point on body and aim layer, since they share a frame) |
| `muzzle` | yes when `aim` | [x, y] canvas px on the aim layer at rest; the game uses `muzzle - pivot` (the barrel vector). Must be right of the pivot and level: its angle within ±10° of 3 o'clock, length 16..96 px (0.1..0.6 cell) |
| `aim.elevation` | no, default [0, 0] | degrees the barrel tip rises above level: [at min_range, at range]; negative = points down. Coast battery [5, 30]; searchlight [-15, -15] (the lamp looks down at the ground) |
| `aim.rest` | no, default 0 | heading in degrees on the ground before the tower first aims: 0 = board right, 90 = board down (towards the viewer), 180 = left, 270 = away |
| `aim.over` | no, default false | true: the aim layer is always drawn over the body (searchlight lamp on top of its mast); false: drawn behind the body while it points away from the viewer (§1.3) |
| `aim.arc` | no, default none (full turn) | [from, to] heading limits in degrees, clockwise from `from`; the heading is clamped into it. None of the four uses it; it exists for a fixed casemate gun later |

`meta_error` rejects (card null, push_error, marker fallback, as for every broken card today):
`aim` not an object; no/invalid `pivot`; `aim` without `muzzle`; muzzle off level by more than
10° or its length outside 16..96 px; `elevation` not two numbers in [-45, 60] with lo <= hi;
`rest` not a number; `over` not a bool; `arc` not two numbers. `_load` rejects a missing or
wrong-size `<key>-aim.png` and a wrong-size `-aim-glow.png` (`canvas_error`). An `-aim.png`
without an `aim` block is not loaded (the block decides).

**Fallback.** A card without `aim` is drawn exactly as today (one picture, fixed `muzzle`),
so the other six towers, posts, barricades and any old art keep working unchanged.

### 1.2 Where the tower aims (presentation only)

New `TowerAim` (`scenes/board/tower_aim.gd`, RefCounted), owned by `EntityLayer` (`aims`).
Per tower id: heading (ground radians), elevation (radians), tracked target id, last shot time.
It reads only `SimSnapshot` records, `board.last_pos` (drawn enemy positions, cells) and SHOT
events; it holds no `Simulation`, uses no sim RNG, writes nothing back, never reads `is_fake`
(the render isolation scan covers `scenes/`). Replays and the sim hash are therefore untouched;
the aim is rebuilt from events like every other effect.

- **On SHOT** (`Board.on_event` -> `EntityLayer.on_event` -> `aims.on_shot`): snap the heading
  to `(data.to - t.centre).angle()`, elevation from that distance (§1.4), track `data.target`,
  stamp the shot time (recoil). The snap makes the shot line leave along the barrel; with the
  tracking below it is usually a few degrees.
- **Each frame** (`aims.update(s, board.last_pos, board.time)`, called in `_draw_figures` once
  `last_pos` is filled): desired heading =
  1. the tracked target's drawn position while it is in the snapshot and within `range + 0.5`
     cells; else
  2. **pre-aim**: the nearest enemy (drawn position) within `[min_range, range]` of the centre
     that the tower can target (`TowerAim.can_target`: not a revealed fake, not a flyer for a
     ground-only tower, as the sim targets; an unrevealed fake is aimed at like a real enemy,
     so the aim never gives a fake away); else
  3. **return to rest** (owner Q1, "Возвращается в исходное"): once the tower has had no
     target (no tracked target, no pre-aim candidate) for `AIM_REST_DELAY` = 1.0 s, it turns
     back to `rest` at `AIM_REST_TURN` = 90 deg/s (a half turn takes 2 s; never faster than its
     own `turn`), and the elevation eases to `elevation[0]` at the same pace. Any tracked or
     pre-aim target, or a SHOT, interrupts it at once (the idle timer resets). Before the
     first aim the heading is `rest`. A disabled tower neither tracks nor returns.
  Turn towards it at most `turn` deg/s, `turn = clamp(360 / fire_interval, 90, 1080)` (half a
  turn in half a shot interval: coast battery 120, harpooner 240, rifleman 450, Gangsters 1080),
  so the heavy gun swings slowly and the rifle snaps. Elevation follows the desired distance at
  the same pace (§1.4). `dt` = `board.time` delta, clamped to 0.1 s.
- A **disabled** tower holds its heading. A **sold** tower's entry is dropped in `update`
  (ids not in the snapshot). A lifted tower keeps its id and heading.
- **Searchlight** (look area `"searchlight"`): no shots; its heading is the sweep angle of the
  ground wedge, `board.time * TAU / SEARCH_SWEEP_SECONDS`, from one new helper
  `searchlight_heading()` that `_draw_searchlight` uses too, so lamp and wedge always agree.

### 1.3 How the turned layer is drawn (oblique view)

The board camera looks down at 35°, so a barrel turned towards the viewer must look shorter
and one turned away must go behind the building. One rule for all four, from the projection
(no per-tower drawing code):

- `p` = screen pivot = `building_top + (pivot - foot) * s` (`s` = `card_scale`).
- `h0` = pivot height in cells = surface + `PLINTH_H` + `(foot.y - pivot.y) / px_per_cell`.
- `v` = `view.project(centre + U*cos(e)*(cos φ, sin φ), h0 + U*sin(e)) - view.project(centre, h0)`
  with `U` = 0.5 cell, heading `φ`, elevation `e`; `ref` = the same for `φ = 0, e = 0`.
- Screen angle `θ = v.angle()`; length factor `f = clamp(|v| / |ref|, AIM_SHORTEST = 0.45, 1)`.
- Transform (art px -> board px):
  `X = T(p) · R(θ) · S(f, m) · R(-α) · S(s) · T(-pivot)`, `α` = angle of `muzzle - pivot` in the
  art (≈ 0), `m = -1` when the barrel points left (`cos θ < 0`) so its lit top stays on top
  (the barrel is mirrored across its own axis, never drawn upside down), else `+1`.
  Recoil: `p` moves back along `θ` by `r · 0.1 · |muzzle - pivot| · s`, `r` from 1 at the shot
  to 0 after `recoil = min(0.25, 0.3 · fire_interval)` s (ease-out).
- Draw: `draw_set_transform_matrix(X)`, the aim texture at (0, 0) with `_card_gain()`, then
  `-aim-glow` with the glow colour, then reset to identity (card figures draw without a
  transform, `own` in `_draw_figures`).
- Order: aim layer **behind** the body when the flat heading points away (`ref`-scaled ground
  vector `y < -0.35`, about 20° past level) and `over` is false; else **over** the body.
  Body glow stays with the body.
- `muzzle_anchor(t)` for a card with aim = `X(muzzle)` (recoil included), so tracer, harpoon
  rope, shell and flash all start at the turned barrel tip. Without aim: today's code.
- Picking stays the body mask (a thin barrel is not a click target). Ghost preview
  (`draw_ghost_building`) draws `-aim.png` in the body rect (the painted rest pose).
- At rest (`φ = 0`, `e = 0`) `X` reduces to the plain card placement, so a level barrel at
  rest is drawn exactly as painted (pinned).

### 1.4 Coast battery elevation by range

`e = lerp(elevation[0], elevation[1], clamp((d - min_range) / (range - min_range), 0, 1))`,
`d` = distance to the aimed point (cells). Coast battery `[5, 30]`: a target at 2 cells gets a
nearly level barrel, one at 8 cells a barrel raised 30°. In the view this comes out of the
same projection: aiming right, the barrel tilts up on screen; aiming at the viewer, it gets
shorter and points less steeply down; aiming away, it rises higher above the roof. Harpooner
and rifleman `[0, 0]` (flat); searchlight fixed `[-15, -15]`.

### 1.5 Embrasure glow

Coast battery body: a low casemate with a horizontal **embrasure slit** facing the viewer; the
barrel comes out of it (pivot at the slit centre). `coast_battery-glow.png` = the slit only
(white, soft halo ≤ 24 px), tinted with the attack colour and night-faded like every tower
glow. The barrel has no glow. When the barrel points away it goes behind the casemate and the
lit slit remains as the night mark.

### 1.6 Muzzle flash

One shared helper `FxLayer.draw_muzzle_flash(at, dir, r_cells, col, k)` (k: 1 at the shot,
0 at the end): a core disc `r·(0.6 + 0.4k)` plus a forward tongue (triangle, length `2.2r`,
base `1.2r`) along `dir`, alpha `k`. `at` = `_tower_end` (the turned muzzle), `dir` = towards
the shot's body end, so it works for cards without aim too (the glyph tower flashes towards
its target).

| Shot kind | Size `r` | Time | Colour | Extra |
|---|---|---|---|---|
| tracer (rifleman) | 0.10 cell (~3 px at 31 px/cell) | `TRACER_MUZZLE` 0.05 s | the look colour (hot white-yellow) | replaces today's round dot |
| harpoon | 0.12 cell | new `HARPOON_MUZZLE` 0.06 s | `FLASH_POWDER` (3.0, 2.4, 1.4) | small grey puff, 0.3 s |
| shell (coast battery) | 0.22 cell (~7 px; tongue ~15 px) | `SHELL_MUZZLE` 0.09 s | `FLASH_POWDER` (today's shell flash) | today's smoke puff, moved to the muzzle |

The shell's flight and flash today start at the tower's base on the ground
(`view.on_surface(fx["from"])`); both move to `_tower_end`, like the tracer and harpoon.
No new `PointLight2D` (LT-8 light cap untouched; owner Q3). Searchlight: no shots, no flash.

### 1.7 Placeholders until the art lands

Code slice draws them (SVG via the LT-213 generator `.data/lovecraft-td/LT-213/lt213_svg.py`,
or a small Godot script writing PNGs), same palette as today's placeholders; the L3 keys get
copies of the base. `"placeholder": true` stays.

| Key | Body (`<key>.png`) | Glow | Aim layer at rest | pivot | muzzle | aim extras |
|---|---|---|---|---|---|---|
| coast_battery | today's casemate without the barrel; a dark slit 44 x 6 in its front centred on the pivot (x 58..102, y 167..173) | the slit | hub disc r 10 + barrel 74 x 12, level, right, out of the slit (§1.5) | (80, 170) | (154, 170) | elevation [5, 30], rest 20 |
| harpooner | today's crate + post without the gun | none (tip moves) | hub r 8 + gun bar from x 48 to the barbed head, level | (80, 122) | (150, 122) | rest 20 |
| searchlight | today's mast and platform without the lamp | none | lamp drum 42 x 32 centred on the pivot, lens face at the right end | (80, 48) | (104, 48) | `-aim-glow`: the lens ellipse; elevation [-15, -15]; over true |
| rifleman | today's hut and legs, window kept | the window | rifle 52 x 4 from the window | (76, 80) | (128, 80) | rest 20 |

Current placeholders: `assets/buildings/<key>/` (barrels painted into the body today).

## 2. Edit map

Line ranges at `648e9a7` (release-0.34.0). Ordering with the parallel slices: **LT-250**
(barricade variants) and **LT-257** (annexes by the lighthouse) also edit these files. LT-249
touches only the functions listed; where two slices touch the same function it is marked (*).

### Change

| File | Function / place | Lines | Change |
|---|---|---|---|
| `scenes/board/building_art.gd` | header doc + consts | 1-24 | contract note; `AIM_SUFFIX := "-aim"`, `AIM_LEVEL_DEG := 10.0`, `AIM_LEN := Vector2(16, 96)` |
| | `class Card` | 28-83 | fields `aim`, `aim_glow`, `pivot`, `aim_rest`, `aim_elevation` (Vector2, rad), `aim_over`, `aim_arc`; `has_aim()`, `barrel()` (`muzzle - pivot`) |
| | `_load` (*) | 145-184 | load `-aim.png` / `-aim-glow.png` when `meta.aim`; `canvas_error` on both |
| | `meta_error` (*) | 188-212 | call new static `aim_error(d)` when `d.has("aim")` |
| | new `aim_error` | after 212 | the §1.1 checks |
| `scenes/board/entity_layer.gd` | vars | 160-166 | `var aims := TowerAim.new()` |
| | new `on_event(ev)` | after `_draw` (189-194) | SHOT -> `aims.on_shot` |
| | `muzzle_anchor` | 285-299 | card with aim: `aim_transform(...) * muzzle` |
| | `draw_ghost_building` (*) | 466-475 | draw `c.aim` in the same rect when `has_aim()` |
| | `_draw_figures` (*) | 488-548 | one line after the figure list is built: `aims.update(s, board.last_pos, board.time)` |
| | `_draw_building` | 833-854 | replace the single `_draw_card` call with: aim behind -> `_draw_aim`, `_draw_card`, aim over -> `_draw_aim` (rect `r` for the state dot unchanged) |
| | new `aim_transform(t, c, k) -> Transform2D`, `_draw_aim(t, c, k, glow)`, `searchlight_heading()` | after `_draw_card` (810-815) | §1.3 |
| | `_draw_searchlight` | 977-996 | `dir := searchlight_heading()` |
| `scenes/board/tower_aim.gd` | new | | §1.2 (incl. idle timer + rest return: `AIM_REST_DELAY`, `AIM_REST_TURN`) |
| `scenes/board.gd` | `on_event` | 336-341 | add `entity_layer.on_event(ev)` |
| `scenes/board/fx_layer.gd` | consts | 40-80 | `HARPOON_MUZZLE`, `FLASH_POWDER`, flash sizes |
| | new `draw_muzzle_flash` | after `_tower_end` (382-383) | §1.6 |
| `scenes/board/fx/fx_tracer.gd` | `draw` | 19-39 | muzzle dot -> `draw_muzzle_flash` |
| `scenes/board/fx/fx_harpoon.gd` | `draw` | 21-60 | add flash + puff at `a` |
| `scenes/board/fx/fx_shell.gd` | `draw` | 24-60 | `a` = `_tower_end`; flash + smoke at `a` |
| `assets/buildings/<12 keys>/` | sprite.json, PNGs | | §1.7 |
| `docs/design/LT-213-visual-buildings.md` | §8 table | 257-279 | add the `aim` row pointing here |

Not touched by LT-249: `_draw_card`, `card_rect`, `figure_card`, `building_hit`, `card_hit`,
every barricade, post, enemy and plinth function. Suggested slice order: LT-249 is independent
of the barricade functions; it conflicts with LT-250 only if LT-250 changes `_load` /
`meta_error` / `draw_ghost_building`, and with LT-257 only in `_draw_figures` /
`draw_ghost_building` — whichever lands second rebases those few lines.

### Read for context

`entity_layer.gd`: `building_top` 278-280, `card_scale` 324-326, `card_rect` 329-332,
`_card_gain` 796-797, `_glow_color` 802-805, `_draw_card` 810-815, `_draw_auras` 952-975;
`board_view.gd`: `project` 187-188, `figure_scale` 275, `cells_to_px` 331;
`fx_layer.gd`: `on_event` 124-166, `_tower_end` 382-383, `_body_end` 388-389;
`sim/core/systems/combat_system.gd` 329 (SHOT payload: `target`, `to`, `hits`, `miss`);
`sim/defs/tower_def.gd` 127-132 (`range_cells`, `min_range`, `fire_interval`);
`tests/building_art_test.gd`, `tests/visual_buildings_test.gd` 519-545 (muzzle pins),
`tests/render_isolation_test.gd`.

## 3. Behaviours the tests must pin

1. `meta_error` accepts a valid `aim` block and rejects each §1.1 fault with its own message.
2. `_load`: `aim` + `-aim.png` -> `has_aim()`; missing or wrong-size `-aim.png` -> null card +
   push_error; `-aim-glow.png` optional; no `aim` block -> `has_aim()` false.
3. A card without aim: `muzzle_anchor` unchanged (existing pins pass untouched).
4. At heading 0, elevation 0, no recoil: `muzzle_anchor` = the plain art muzzle pixel (±1 px).
5. Heading 180: muzzle left of the pivot, and the aim transform's y basis flips (not upside down).
6. Heading towards the viewer: drawn barrel shorter than at 0 and at least `AIM_SHORTEST` of it.
7. Coast battery: same heading, target at `range` -> muzzle higher on screen than at `min_range`.
8. A SHOT snaps the heading: `muzzle_at` lies on the screen ray to the shot's end (±2°).
9. Between shots the heading turns towards the tracked target by at most `turn · dt`.
10. No target and no enemy in range: heading held for `AIM_REST_DELAY`, then turns towards
    `rest` at no more than `AIM_REST_TURN · dt` until it reaches it; a new enemy in range (or a
    SHOT) during the return turns it back to the enemy at once; before any aim: `rest`.
11. Pre-aim: an enemy within range turns the gun before any shot; one outside range or inside
    `min_range` does not.
12. A sold tower's aim entry is dropped; a disabled tower does not turn.
13. Searchlight: lamp heading == the ground wedge's sweep angle at the same `board.time`.
14. Heading away and `over` false: aim drawn before the body; `over` true: always after.
15. Each of tracer, harpoon, shell draws a flash at `muzzle_at` in its first frame and none
    after its muzzle time (draw spy).
16. The shell's flight starts at `muzzle_at`, not at the tower base.
17. Recoil: right after a shot the muzzle is ~10 % of the barrel closer to the pivot; back after
    the recoil time.
18. Ghost preview draws the aim layer for a key with aim.
19. Isolation: `tower_aim.gd` references no `Simulation`/`game.sim`; a scripted run's sim hash is
    the same with `aims` updating and with it disabled.
20. Shipped art: the 12 keys load with `has_aim()`; no other tower key has one.

## 4. brushwork handoff (BRU-132, ready to paste)

> **BRU-132: aimable parts for 4 lovecraft-td towers (12 keys).** Contract: lovecraft-td
> `docs/design/LT-249-aiming-towers.md` §1 (extends LT-213 §8 / BRU-127 §1).
>
> Keys: `coast_battery`, `harpooner`, `searchlight`, `rifleman`, each also `-l3a`, `-l3b`
> (branch looks as in BRU-127 §4: AP = longer thinner barrel, HE = short thick mortar barrel,
> Barbed = huge barbed head, Chain = winch drum on the body + chain, Signal lamp = shutter
> vanes, Blinding = double lamp dish, Marksman = long scoped rifle, Gangsters = drum-magazine
> gun).
>
> Per key, all in the tower frame **160 x 224 px, foot (80, 216)**, same style, scale, light and
> limits as BRU-127 (the limits apply to body + aim layer at rest):
> - `<key>.png` — the body: everything that does not turn. It must look whole without the aim
>   layer (paint the casemate wall / post top / platform behind where the barrel sits).
> - `<key>-aim.png` — the turning part only, painted **pointing right (3 o'clock), level, in
>   full side view**, in its place on the body. Include the axle hub; no mount, no post.
> - `<key>-glow.png` — still lit parts, white. coast_battery: **the embrasure slit only** (a
>   horizontal slit in the casemate front the barrel comes out of; halo ≤ 24 px). rifleman:
>   the hut window. harpooner: none needed (send an empty layer if the converter requires one).
>   searchlight: none.
> - `<key>-aim-glow.png` — searchlight only: the lens on the lamp's right face, white, halo ≤ 24 px.
> - Points (canvas px, whole numbers): `pivot` = the axle (coast battery: slit centre; harpooner:
>   swivel top; searchlight: lamp centre; rifleman: window centre, the rifle's grip); `muzzle` =
>   barrel tip / harpoon tip / lens centre / rifle tip, on a drawn aim-layer pixel, right of the
>   pivot, within ±10° of level, 16-96 px from the pivot.
> - `sprite.json`: `{"px_per_cell": 160, "canvas": [160, 224], "anchor": [80, 216],
>   "muzzle": [x, y], "aim": {"pivot": [x, y], ...extras}}` with extras per key:
>   coast_battery* `"elevation": [5, 30], "rest": 20`; harpooner* `"rest": 20`;
>   searchlight* `"elevation": [-15, -15], "over": true`; rifleman* `"rest": 20`.
>   Drop `"placeholder"`.
>
> In the SVG: the aim part as its own layer (e.g. `<g id="aim" data-layer="aim">`, and
> `aim-glow` for the lens), points `data-points="pivot X Y muzzle X Y"`; `frame.py` pastes
> every layer into the same frame and writes the fields above. How brushwork exports a second
> layer is BRU-132's call; the game only needs the files and fields.
>
> Check: the preview at 31 and 78 px per cell, day and night, with the aim layer composited at
> rest and turned to 0°, 90° (towards the viewer), 180° and 270° (the game's rule:
> lovecraft-td LT-249 §1.3; a rough rotate + horizontal squash is enough for the check). The
> body must not show a gap at 180° / 270°.
>
> Placeholders in lovecraft-td until then: `assets/buildings/<key>/` (LT-249 §1.7).

## 5. Out of scope

Aim layers for the other six towers and posts; a light at the flash; turning sounds; enemies
reacting to the aim. A tower without aim art keeps today's picture.

## 6. Owner decisions

- Q1: "Возвращается в исходное" — with no enemy in range the part returns slowly (~2 s) to
  its rest angle (§1.2 item 3).
- Q2: "Да, следит заранее (Recommended)" — pre-aim at the nearest enemy in range (§1.2).
- Q3: "Маленькая + откат (Recommended)" — small flash + recoil (§1.3, §1.6).

## 7. Вопросы владельцу (asked, answered in §6)

**Вопрос 1. Куда смотрит ствол, когда врагов рядом нет?**
Ствол поворачивается к цели, пока враг в зоне. Когда враг убит или ушёл, а новых нет, нужно
решить, что делает ствол. Это видно всё время между волнами, на каждой из ~4 видов башен.
- **Остаётся, куда стрелял последним.** Плюс: поле спокойное, видно «откуда
  пришла последняя волна». Минус: после волны стволы смотрят в разные стороны, немного
  беспорядочно.
- **Медленно возвращается в исходное положение (вправо-вниз) за ~2 секунды.** Плюс: между
  волнами всё аккуратно, одинаково. Минус: все башни разом поворачиваются, выглядит
  механически; следующая волна снова начинается с поворота.
- **Медленно осматривается влево-вправо.** Плюс: башни «живые». Минус: 20-30 шевелящихся
  стволов отвлекают от врагов и мешают читать поле.

**Вопрос 2. Поворачиваться к врагу до первого выстрела?**
Башня стреляет в момент, когда игра так решила; картинка узнаёт о выстреле только в момент
выстрела.
- **Да: ствол заранее следит за ближайшим врагом в зоне (Recommended).** Плюс: первый выстрел
  уже идёт из наведённого ствола, видно, что башня «готовится». Минус: если у башни выбран
  приоритет «самый сильный» или «первый», она может вести одного врага, а выстрелить в другого —
  ствол в момент выстрела рывком перескочит (обычно на несколько градусов, иногда на 90°).
- **Нет: ствол поворачивается только на выстреле.** Плюс: ствол никогда не смотрит «не туда».
  Минус: первый выстрел — резкий скачок ствола из исходного положения, между выстрелами ствол
  стоит, пушка батареи (выстрел раз в 3 секунды) выглядит неживой.

**Вопрос 3. Насколько заметной делать вспышку выстрела?**
На обычном масштабе клетка ~31 пиксель.
- **Короткая вспышка на конце ствола + небольшой откат ствола (Recommended).** Винтовка: точка
  ~3 пикселя на 1/20 секунды; пушка батареи: вспышка ~7 пикселей с языком ~15 пикселей и дымком,
  ствол откатывается на 1/10 длины. Плюс: видно, кто выстрелил, дёшево. Минус: ночью вспышка
  не освещает землю вокруг.
- **Только вспышка, без отката.** Плюс: проще, меньше движения на поле. Минус: выстрел
  тяжёлой пушки ощущается слабее.
- **Крупная вспышка, которая ночью освещает землю вокруг башни.** Плюс: эффектно ночью.
  Минус: в игре лимит в 12 источников света от башен; при 20-30 стреляющих башнях вспышки будут
  то появляться, то нет, и это дороже по кадрам.
