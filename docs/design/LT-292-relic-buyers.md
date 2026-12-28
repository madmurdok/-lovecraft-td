# LT-292: relic buyers on the lighthouse screen (design, S1 2026-12-28, revised S1b)

Read at ad78da9 (the LT-290 tip); S1b merged release-0.38.0 (12e38d9: no change to the files
below, line numbers hold). Sources: `ui/hud.gd`, `ui/base_screen.gd`, `ui/lighthouse_panel.gd`,
`ui/crew_panel.gd`, `ui/cutaway_view.gd`, `ui/base_art.gd`, `ui/base_layout.gd`,
`ui/text/command_text.gd`, `scenes/game.gd`, `sim/core/systems/economy_system.gd`,
`tools/art/import_base_screen.py`, `docs/art/lighthouse-screen/` (the BRU-165 kit: `export.py`,
`layers/layout.json`, the accepted renders `mocks/u_day`, `u_yith`, `u_other`),
`docs/design/LT-226-cutaway-art.md` (§3, §5), `docs/design/LT-290-free-building.md` (§6, §14).

## 0. Short answer

- **Two parts.** Part A moves every floating plate off the painting into the right column (no
  buyers yet). Part B adds the buyers, removes the HUD sell button and adds the hint.
- **Right column, recommended layout L2** (§3): a pinned compact LIGHTHOUSE strip, a
  fixed-height info card (selected room, place prompt, filtered place, hint), a SELL RELICS row
  of three buttons, then BUILD / PEOPLE tabs over one list. Build, beam upgrade, buy oil and
  selling are one click in every state; no state change or mouse move changes any block's height.
- On the painting only "< Back to map" stays (a plate x 0-134 base); "BASE" goes and "Rooms N
  of M places" moves to the tab row. Nodens' messenger hovers at its painted place left of the
  lantern, fully visible.
- **One press** on a buyer sells the whole stash (`sell_relics("")`, today's fixed prices) and
  the buyer comes in (0.7 s, nothing waits for it). One buyer comes a day: after the sale the
  stash is empty and every button is grey until new relics come at night.
- **No sim, config, price, command or replay change.** The buyer is a picture and a button state
  in `BaseScreen`.
- **Hint**: footer "Base: sell relics" by day with relics, the counter tooltip, and a one-time
  line under the relic counter ("Buyers come to the lighthouse: press B"), once per game
  process, never with rooms off.
- Five kit pictures imported (+0.75 Mpx, +4.0 MB texture memory with mipmaps, +0.48 MB
  download); no kit change (the messenger keeps its painted rect and direction).

## 1. What exists today

- **HUD** (`ui/hud.gd:160`): `SellRelicsButton` in the top bar, "Sell relics (+$N)" from
  `reader.relics_value()`, disabled unless `reader.can_sell_relics() == OK` (`_refresh_relics`
  314-319); pressing calls `ctx.sell_relics()` (UiContext -> `GameCommands.sell_relics` ->
  `issue("sell_relics", [""])`). Group `G_RELICS`, refreshed on `RELICS_CHANGED` and the phase
  events. Footer `BaseButton` (`_ready` 138, `_refresh_base` 330-335).
- **Sim** (`economy_system.gd:53-90`): `can_sell_relics(kind)` = OUTCOME_REACHED, else
  NOT_BUILD_PHASE (night), else NO_RELICS, else OK; `sell_relics("")` sells every stack at the
  fixed `relic_price`, logs `[tick, "sell_relics", ""]`, emits RELICS_CHANGED per kind and one
  GOLD_CHANGED. Relics come only at night.
- **Base screen** (`ui/base_screen.gd`): built only when `reader.rooms_on()`; opens by day only
  (`Game.can_open_base`), closes at dusk and the outcome. Base viewport 1200 x 675 (stretch
  `canvas_items`, x 1.0667 at 1280 x 720); the screen spans y 48-675 (`ScreenFrame.HUD_H` 48),
  627 base tall. Left x 0-872: the cut-away. Three plates float on it:
  - `HeaderPlate` (x 0-319+, y 0-32): `BackButton`, `Title` "BASE", `FloorsLabel`
    "Rooms N of M places" (`_make_header` 172-194, `_fit_header_plate` 519-524);
  - `LighthousePlate` + `lighthouse` (`LighthousePanel`, `embedded = true`, x 12-312,
    y 40-~243): title, beams, coverage, lamp line, upgrade, oil, flare, buy oil
    (`_make_header`, `_fit_lighthouse_plate` 527-531);
  - `InfoPlate` (kit rect `INFO_KIT` 690,336 235x110, grows upwards): `info_title`,
    `info_label`, `sell_button` (`_make_info` 337-349, `_info_rect` 352-355, `_refresh_info`
    721-738, `_refresh_room_info` 741-760, `_layout_info` 779-802).
  Right x 872-1200: BUILD (`BUILD_H` 360: `build_title`, `show_all_button`, `BuildScroll`) over
  PEOPLE (`PeopleTitle`, `PeopleScroll` with a `CrewPanel`, `in_base`). `at_people` is set by
  the crew button and only recorded. Esc: place mode, then filter, then close. No `_process` in
  `ui/` (guard G6c); no Tween in `ui/` yet. Slot buttons already show the room's name and effect
  as a tooltip on hover; hover changes nothing else.
- **Storage**: the game has no settings file, no save file and no `user://` use at all.
- **Art**: `screen.json` scenery carries `rift_crack` with `when: "yith not called"` (drawn as
  "always"); `smugglers`, `rift`, `rift_ledge`, `yith`, `nodens_envoy` are in the import script's
  `LATER` list. The painted messenger rect is kit x 166-347, y 72-189; at kit y 72-80 its wing
  tip spans x 167-225, so today's header plate (to x 340) covers that tip and the lighthouse
  plate covers the rest.
- No tutorial, hint, toast or reduced-motion setting exists.

### 1.1 Who uses the sell button and the sell command (grep; g-mesh indexes only Python here)

| Site | Role | LT-292 |
|---|---|---|
| `ui/hud.gd` 5, 23, 67, 160, 247, 314-319 | the button, its group, jitter list | Part B: kept only with rooms off (§4.8) |
| `tests/relic_ui_test.gd` 151-180 | HUD sells by day, not at night | Part B: rooms-on case rewritten against the buyers |
| `tests/ui_polish_test.gd` 11 | `BAR_NAMES` fit check lists `SellRelicsButton` | Part B: name dropped |
| `tests/ui_event_refresh_test.gd` 565 | `ctx.sell_relics()` drives a refresh | unchanged |
| `tests/game_commands_test.gd` 62, `ui_context_test.gd` 12, 220 | command / reader surface | unchanged |
| `tools/bot/bot_strategies.gd` 148, `tools/bot_runs.gd` 55 | bot sells via `sim.issue` | unchanged |
| sim tests (`relic_test`, `sim_economy_test`, `sim_boundary_api_test`, `build_phase_test`, `madness_test`) | the command | unchanged |
| `docs/GDD.md` 58, 237 | rule table and HUD list | Part B: text |
| `scenes/game.gd` 236-249 | keys N, B; no sell key | unchanged |

### 1.2 Who uses the floating plates (grep)

| Site | Role | Part A |
|---|---|---|
| `ui/base_screen.gd` consts 45-55 (`HEADER_H`, `HEADER_PLATE_W`, `FLOORS_X`, `STRIP_W`, `PLATE_PAD`, `INFO_KIT`, `INFO_PAD`) | plate geometry | replaced by the column constants (§7.1) |
| `ui/base_screen.gd` `_make_header`, `_fit_header_plate`, `_fit_lighthouse_plate`, `_make_info`, `_info_rect`, `_layout_info`, `_rebuild` 467 | build and size the plates | rewritten or removed |
| `tests/base_cutaway_test.gd` 240-270 | nothing on the painting crosses x 872; right-panel nodes start at 872 | lists swap: strip and card now on the right; the painting keeps `BackButton`, `HeaderPlate`, slots, captions, overflow |
| `tests/base_cutaway_test.gd` 170, 309-314; `tests/base_screen_test.gd` 298-454 | `sell_button` presses and texts | unchanged (node kept) |
| `tests/base_place_mode_test.gd` 163-175, 293, 308-334 | `info_title` / `info_label` texts | unchanged ("Pick a room on the right" -> "below" is read by no test) |
| `tests/base_screen_test.gd` 255-256, 541-560 | `lighthouse` visible, embedded; strip buttons act; "Lamp oil: N /" | unchanged |
| `tests/base_screen_test.gd` 262-349, 560; `room_rows_test.gd` 94-99 | `floors_label` text | unchanged (label moves, text kept) |
| `tests/base_place_mode_test.gd` 213, 283; `base_screen_test.gd` 306-316, 571-577 | `build_title` "BUILD" / "BUILD in X", `show_all_button` | unchanged (both move into the Build tab) |
| `docs/design/LT-226-cutaway-art.md` §5 | plate positions | one line pointing here |
| `ui/side_panel.gd` 117-133 | the map's own `LighthousePanel` (not embedded) | unchanged |

## 2. Owner decisions (2026-12-28)

| Topic | Owner's words | What it means |
|---|---|---|
| Messenger place | "Оставляем посланника слева от фонаря, панель нам не нужна вообще - пусть вся информация будет обновляться на панели спрвва - где и информация и кнопки управления" | The messenger keeps its painted place; the beam/oil plate goes for good; all information and control buttons live in the right column. Read as covering the info plate over the water hut too. |
| Presses per buyer | "Одно: пришёл и купил" | One press: the buyer comes and buys the whole stash. |
| Buyers per day | "В день приходит один (Recommended)" | The buyer who bought is the one who came; the others are grey until new relics. Replaces "any number a day". |
| Hint | "Надпись и разовое сообщение" | Footer "Base: sell relics", counter tooltip, and a one-time line under the relic counter. |
| The rest | "Да, утверждаю (Recommended)" | 0.7 s arrival that nothing waits for; buyers leave when the screen closes; grey buttons with no relics; same prices; the whole stash at once. |
| Right column layout | "1: маяк сверху и вкладки (Recommended)" | L2 (§3): pinned lighthouse strip, fixed info card, buyers row, BUILD / PEOPLE tabs. |
| Earlier, given | one rule for all three buyers | Same price, command and availability from day 1; favour, gifts, arrival days are LT-277. |

## 3. Right column layouts

The column is x 872-1200 base (328 wide, 312 inside), y 0-627 below the HUD. It has to hold the
lighthouse (level, beams, coverage, lamp, upgrade, oil, flare, buy oil), the selected room with
Sell, the place prompt and the filtered place, the build list (up to 12 rooms), the three
buyers, and the people list (up to 5 crew kinds, three lines each). Today's pieces at today's
sizes need about 950 base px; the column has 627. Sizes below are base px; a build row is 46
(42 + gap), a crew kind 78.

### L1. One context card over stacked lists

- Card (fixed 210): the full lighthouse panel as today by default; a selected room, the place
  prompt or the filtered place replace it, with a "< Lighthouse" button; clicking the lantern or
  Esc brings the lighthouse back.
- Under it, stacked: BUILD (title + 3 rows), SELL RELICS (62), PEOPLE (rest, about 1.5 kinds).
- Good: the lighthouse text and `LighthousePanel` stay as they are; one area that "updates"
  with what is chosen, close to the owner's words.
- Bad: upgrade and buy oil are hidden whenever a room is selected or place mode is on, which is
  after every build (a build selects the new room): two clicks then. Build list 3 rows, people
  1.5 kinds: both scroll constantly.

### L2. Pinned compact lighthouse, fixed card, buyers row, Build/People tabs (recommended)

| Part | y | Content |
|---|---|---|
| LIGHTHOUSE strip | 0-112 | "LIGHTHOUSE  L1" + right "Beams 1 · Coverage 8 %"; Upgrade button; "Lamp oil: 0 / 16 · Flare: 12 oil, 5 s"; Buy oil button. The lamp line and the long flare text go to the title's tooltip; a refusal reason goes to the button's tooltip (the button greys; "Max level" stays as text). Every button one line. |
| Info card | 114-222 (fixed 108) | place mode: "Choose a place for Lamp shed ($20)", "Click a lit place. Esc to cancel." (+ madness warning), a Cancel button (= Esc's first step); selected room: name, effect, "Built today · <place>", Sell (two lines when refused); filtered place: name, "Empty place. Pick a room below, or Esc to cancel.", places open, next beam; nothing chosen: the hint and "Places open now: N of M". |
| SELL RELICS (Part B) | 224-286 | title + right note ("7 relics for $96" / "no relics to sell" / "Nodens' messenger paid $96" in amber); three equal buttons "Smugglers", "The Yith", "Messenger" (full name and the buyer's line in the tooltip; "Nodens' messenger" does not fit a third of the width). |
| Tabs | 288-320 | [BUILD] [PEOPLE] + right `floors_label` "Rooms N of M places". |
| List | 322-627 (305) | Build tab: with a filter, a row "BUILD in <place>" + Show all, then the rows; about 6.5 rows visible. People tab: the crew panel copy, about 4 kinds visible. |

- Part A has no buyers row: tabs at 224, list 258-627 (8 rows).
- Good: build, upgrade, buy oil, sell relics one click in every state; the build list is twice
  L1's; every block has a fixed height, so nothing under the mouse moves.
- Bad: hiring is one click more when the screen was opened with B (the crew button opens it on
  the People tab); the lighthouse's long lines move to tooltips; a compact mode in
  `LighthousePanel`.

### L3. Everything stacked, no tabs

- Same strip, card and buyers row as L2, then BUILD (title + 3.5 rows) and PEOPLE (title + about
  1.3 kinds), both visible at once.
- Good: no hidden section; hiring and building both one click.
- Bad: both lists are a few rows tall and scroll on every use; the busiest early-game state (11
  build rows, 3 crew kinds) shows a third of the build list and one crew kind.

### Busiest real states checked (mocks, 1280 x 720, game font and sizes)

| State | L1 | L2 | L3 |
|---|---|---|---|
| Day 1 place mode, 11 build rows, 3 crew kinds | build 3 rows; upgrade hidden | build 6.5 rows; all actions visible | build 3.5, people 1 |
| Late, room selected with a refused Sell (2 lines) | lighthouse hidden | card fits | card fits |
| Filtered place (title + 4 lines) | fits | fits in 108 | fits |

**Recommendation: L2.** It is the only one that keeps the three most used actions at one click in
every state, and its list is the longest. Hover: slot tooltips already show name and effect; the
panel does not react to hover at all. L1's lantern click is not needed in L2 (the lighthouse is
always shown).

## 4. Decisions

### 4.1 One rule for all three buyers
Same price, command and availability; they differ only in picture, place, motion and wording.

### 4.2 Where the buyers live in code
A new `ui/relic_buyers.gd` (`class_name RelicBuyers`, static) holds the roster in order: id,
name, short name, tooltip line, entry motion. Ids `smugglers`, `yith`, `nodens`. Not in
`screen.json` (the section must work with a broken art file, LT-226) and not in `data/` (no
rule uses it until LT-277; a config row would mean parser, validation and OpenData work for
text). Not shipped content ids of `data/`, so G19 does not apply.

### 4.3 Part A: the panel move
- `HeaderPlate` shrinks to the Back button (x 0-134, y 0-32 base, ends at 143 screen px; the
  messenger's wing tip starts at 167); `Title` goes; `FloorsLabel` goes to the tab row.
- `LighthousePlate` goes; `lighthouse` sits at the top of the column, compact (`embedded`
  already marks the base copy; the compact layout keys on it). The map's side-panel copy is
  untouched.
- `InfoPlate` becomes the info card at y 114-222 of the column (`info_plate` kept as its
  background, `info_title`, `info_label`, `sell_button` kept by name); fixed height, text wraps
  inside; the effect wraps to two lines at most and the Sell reason is one line with the full
  text in its tooltip. New `cancel_button` (place mode only) runs Esc's first step.
- Tabs: `tab: String` ("build" / "people"); `open(at_people)` sets "people" when at_people,
  else "build"; a "+" click (filter) switches to "build". `BuildScroll` and `PeopleScroll` share
  the list rect; only the active one is visible. `build_title` and `show_all_button` sit in a row
  at the list top, shown only with a filter (`build_title.text` keeps "BUILD" / "BUILD in X").

### 4.4 Part B: one press
`_on_buyer_pressed(id)`: `value := reader.relics_value()`; `r := ctx.sell_relics()`; if
`r != OK` only `refresh()` (no motion, no mark). On OK: `came = id`, `paid = value`, start the
motion, `refresh()`. The sale is done before the motion starts; gold and stash update at once.

| State | Buttons | Note (title row, right) |
|---|---|---|
| day, stash | all enabled | "7 relics for $96" |
| after a sale (this screen visit) | all grey; the buyer who came has an amber outline | "<full name> paid $96" (amber) |
| no stash (day 1, after a reopen) | all grey | "no relics to sell" |
| LT-277 says not arrived | button hidden; all hidden: "No buyers come yet." | - |

Enabled iff `reader.can_sell_relics() == OK` (the query the HUD used). "One a day" is the
consequence of relics coming only at night, not a separate counter; in a mod that gives relics by
day the buttons light again and a new sale replaces the shown buyer (`came` holds one id).

### 4.5 Arrival motion and its edge cases
- 0.7 s (`ARRIVE_S`), ease-out, one Tween on `BaseScreen` (process mode ALWAYS, so it runs while
  the game is paused, as the screen does) driving 0..1 that `CutawayView` draws (redraw per frame
  only while it runs; no `_process`, G6c holds).
- Smugglers: the boat slides in from 150 kit px right and fades in. Yith: the crack fades out
  while rift, ledge and Yith grow from 0.2 to 1 about the rift's centre. Messenger: flies in
  from 150 kit px left of its painted place along a short arc and fades in (the painted
  direction).
- Nothing waits for it: build, upgrade, Esc and Back all work during the motion.
- Second press during the motion: every buyer button is grey after the sale (the same handler's
  refresh), so it cannot fire; a press that still arrives is refused by the sim (NO_RELICS) and
  changes nothing.
- Screen closed mid-motion (Back, B, Esc, dusk, the outcome): `close()` kills the tween and
  clears `came`; the sale already happened. Reopening the same day shows nobody and "no relics to
  sell".
- `BaseScreen.arrive_seconds` (default `ARRIVE_S`) is the one switch: tests set 0, a later
  reduced-motion setting can too.

### 4.6 When buyers leave
`close()` and `open()` clear `came` and kill the tween. No departure motion. Night cannot reach
the buttons: the screen opens by day only and the sim refuses at night.

### 4.7 The hint (Part B)
- Footer `BaseButton` reads "Base: sell relics" by day when `can_sell_relics() == OK`, else
  "Base"; tooltip "Buyers for your relics come to the lighthouse (B)".
- Relic counter tooltip gets a last line "Sold to buyers at the lighthouse (B)" (rooms on).
- One-time line `SellHint` (a label on a small plate under the purse, just below the HUD bar):
  "Buyers come to the lighthouse: press B".
  - Shown when rooms are on (`base_button != null`), by day, no outcome, stash not empty, and
    not yet seen. Showing it marks it seen.
  - Hidden at dusk (WAVE_STARTED), at the outcome, when the stash empties (a sale), and when the
    base screen opens (`Game.open_base` calls `hud.dismiss_sell_hint()`). Never shown again.
  - Only showing the line marks it seen: opening the base before the first relics (day 1, to
    build) does not use it up.
  - "Seen" lives in the session: `static var sell_hint_seen` on `Hud`, once per game process.
    Reason: the game has no settings or save file; adding one for one flag is a new system, and
    a per-run flag would repeat the line every run. Cost: it shows again after the game is
    restarted. No sim, snapshot or replay change. The hint tests reset it in `before_test`.
  - Never with rooms off: there is no base button, so the condition fails.

### 4.8 Rooms off
No base screen, so the HUD keeps `SellRelicsButton` only then (created only when
`base_button == null`); no buyers, no footer cue, no one-time line.

### 4.9 Place mode, Esc, filter, selection
Independent of the buyers. A sale changes none of `placing`, `filter`, `selected`, `tab`; the
rebuild after GOLD_CHANGED re-runs `_settle`, so place mode gains places the new money pays for.
Esc keeps its order (place mode, filter, close); buyers add no Esc step.

### 4.10 LT-277 hook
`BaseScreen.buyer_arrived: Callable` (default: every id -> true); `_refresh_buyers` hides a
button whose call returns false.

### 4.11 Art
- The import script maps the kit's `when` to `buyer <id>` / `no buyer <id>` ("smugglers called"
  -> `buyer smugglers`, "yith called" -> `buyer yith`, "yith not called" -> `no buyer yith`,
  "messenger called" -> `buyer nodens`).
- The messenger keeps its painted rect (kit 166,72 181x117) and direction: no kit change, no
  mirrored export, `--check` byte-exact as now. With nothing floating on the painting it is fully
  visible (mock L2-a). With one buyer a day it never shares the sky with the Yith's rift.

### 4.12 Sim
No change.

## 5. Screen states (mocks)

Static 1280 x 720 mocks over the real LT-290 screenshots (plates painted over with the same
pixels of the accepted render), right column drawn with the game's font (Open Sans SemiBold,
Godot's default) at the game's sizes; not committed, kept in the slice's scratch dir:

1. `L2-a-default-messenger.png`: late game, nothing selected, just sold to Nodens' messenger: it
   hovers left of the lantern, its button outlined, "Nodens' messenger paid $96".
2. `L2-b-selected-room.png`: Library selected (Sell refused, "In use: ..."), 7 relics for $96,
   three buyers enabled.
3. `L2-c-place-mode.png`: day 1 place mode for the Lamp shed, Cancel in the card, buyers grey
   ("no relics to sell"), 6.5 build rows.
4. `L1-context-card-selected-room.png`: L1 with a room selected: the lighthouse is gone until
   "< Lighthouse".
5. `L3-all-stacked-place-mode.png`: L3 in the day 1 place mode: 3.5 build rows, one crew kind.

## 6. Art

| Picture | Drawn (kit screen px) | Imported px (density 2) | PNG |
|---|---|---|---|
| `smugglers` | 86 x 56 | 172 x 111 | 22 KB |
| `rift` | 440 x 284 | 881 x 569 | 273 KB |
| `rift_ledge` | 307 x 86 | 615 x 173 | 66 KB |
| `yith` | 79 x 112 | 158 x 224 | 58 KB |
| `nodens_envoy` | 181 x 117 (painted place) | 361 x 234 | 63 KB |
| **total** | | **0.75 Mpx** | **0.48 MB** |

Measured with Pillow 13.0.0 and the import script's resize rule (LANCZOS, optimize). Texture
memory +3.0 MB RGBA8, +4.0 MB with mipmaps (LT-226 §3.3: 17.8 -> about 21.8 MB); web download
1.70 -> about 2.2 MB. Lossless and mipmapped (`.import` from `IMPORT_STUB`), loaded in the same
`BaseArt.shared()` warm-up. If memory matters, `rift` can join `sky` at density 1.25.

## 7. Edit map

Line numbers at ad78da9 (unchanged at 12e38d9).

### 7.1 Part A: the panel move (no buyers; the HUD button stays)

| File | Function / lines | Change |
|---|---|---|
| `ui/base_screen.gd` | doc 3-23 | plates paragraph -> the column (strip, card, tabs) |
| | consts 44-55 | drop `HEADER_PLATE_W`, `FLOORS_X`, `STRIP_W`, `PLATE_PAD`, `INFO_KIT`, `BUILD_H`; add `BACK_PLATE_W := 134.0`, `STRIP_H := 112.0`, `CARD_H := 108.0`, `TABS_H := 32.0`; the list top follows from them (Part B adds `BUYERS_H`) |
| | vars 78-106 | add `tab := "build"`, `cancel_button: Button`, `tab_buttons: Dictionary[String, Button]`, `build_scroll`, `people_scroll` |
| | `_make_header` 172-194 | plate `BACK_PLATE_W` wide with `BackButton` only; no `Title`; lighthouse at (LEFT_W + 8, 4), width 312, no plate, no `resized` hook |
| | `_make_info` 337-349, `_info_rect` 352-355 | card rect (LEFT_W, STRIP_H + 2, 328, CARD_H), `InfoPlate` its background (panel colour), add `CancelButton`; `_info_rect` removed |
| | `_make_build_list` 358-381 | dividers; tab row (`Tab_build`, `Tab_people`, `FloorsLabel` right); filter row (`build_title`, `show_all_button`) at the list top; `BuildScroll` below it |
| | `_make_people` 384-405 | `PeopleScroll` on the list rect, no `PeopleTitle` (the tab names it) |
| | `open` 408-415 | `tab = "people" if at_people else "build"` |
| | `_rebuild` 459-482 | drop `_fit_header_plate()`; call `_refresh_tabs()` |
| | `_fit_header_plate` 519-524, `_fit_lighthouse_plate` 527-531 | removed |
| | `_refresh_build_list` 690-711 | filter row visible only with a filter |
| | `_refresh_info` 721-738 | "Pick a room below"; `cancel_button.visible = placing != ""`; hint + `_places_text()` when nothing chosen |
| | `_refresh_room_info` 741-760 | Sell reason one line, the full reason in the tooltip |
| | `_layout_info` 779-802 | fixed card: labels from the top, Sell / Cancel anchored to the card bottom; no height change |
| | `_on_slot_pressed` 835-849 | a filter sets `tab = "build"` |
| | new `_refresh_tabs()`, `_on_tab_pressed(t)`, `_on_cancel_pressed()` | tab visibility and marks; Cancel = `placing = ""; refresh()` |
| `ui/lighthouse_panel.gd` | `_ready` 40-54 | embedded: title and stats in one HBox row |
| | `_refresh_head` 118-123 | embedded: "LIGHTHOUSE  L%d", "Beams %d · Coverage %d %%"; the lamp line and the long flare text as the title's tooltip |
| | `_refresh_upgrade` 126-143, `_refresh_oil` 146-160 | embedded: refusal reason to `tooltip_text`, never a second line; oil text "Lamp oil: N / M · Flare: K oil, S s" |
| `docs/design/LT-226-cutaway-art.md` | §5 | one line: plates moved to the right column by LT-292 |

### 7.2 Part B: the buyers, the HUD, the hint, the art

| File | Function / lines | Change |
|---|---|---|
| `ui/relic_buyers.gd` (new) | - | `RelicBuyers.ROSTER`: `[{id, name, short, line, enter}]`; `enter` = `{"from": Vector2(dx, dy)}` or `{"grow": true}`; static `ids()` |
| `ui/base_screen.gd` | `REFRESH_ON` 27-41 | add `RELICS_CHANGED: G_ALL` |
| | consts | `BUYERS_H := 62.0`, `ARRIVE_S := 0.7`; the list top includes `BUYERS_H` |
| | vars | `buyers_note: Label`, `buyer_buttons: Dictionary[String, Button]`, `came := ""`, `paid := 0`, `arrive_seconds := ARRIVE_S`, `buyer_arrived: Callable`, `_tween: Tween` |
| | `_ready` 113-138 | `_make_buyers()` after `_make_info()` |
| | new `_make_buyers()` | divider, `BuyersTitle`, `BuyersNote`, `Buyer_<id>` buttons side by side |
| | `open`, `close` 418-421, new `_exit_tree` | `_dismiss_buyer()`: kill the tween, `came = ""`, `view.clear_buyers()` |
| | `_rebuild` | call `_refresh_buyers()` |
| | new `_refresh_buyers()` | note text, disabled, hidden, amber outline on `came` (§4.4) |
| | new `_on_buyer_pressed(id)` | §4.4; `_arrive(id)` on OK |
| | new `_arrive(id)` | `view.set_buyer(id, 0)`, tween to 1 over `arrive_seconds` (0: set 1 at once), process mode ALWAYS |
| `ui/cutaway_view.gd` | vars 16-22 | `buyer := ""`, `buyer_p := 0.0`, `enters: Dictionary` (from the roster) |
| | new `set_buyer(id, p)`, `clear_buyers()` | store, `queue_redraw()` |
| | new `scenery_shown() -> Array[String]` | names drawn now (`buyer X` when X shown, `no buyer X` while X not fully in) |
| | `_draw` 40-74 | `buyer ` / `no buyer ` prefixes: offset, scale and alpha by progress |
| | `_host` 77-85 | skip buyer entries |
| `ui/base_art.gd` | `_scenery_error` 289-297 | `when` must be `always`, `closed floors`, `open floors` or match `^(no )?buyer [a-z_]+$` |
| `tools/art/import_base_screen.py` | `SCENERY` 41-43, `LATER` 46-47, `build` 113-121 | add the five, drop `LATER`, `WHEN` map rewriting `when` |
| `assets/base/` | - | 5 PNGs + `.import`, regenerated `screen.json` (`--check` clean) |
| `ui/hud.gd` | doc 3-6, 23, 67 | wording |
| | `_ready` 160, 247 | `SellRelicsButton` only when `base_button == null`; jitter list null-safe; `SellHint` label + plate under the purse, hidden |
| | `_refresh_relics` 314-319 | button lines guarded; `_refresh_base()` and `_refresh_sell_hint()` when `base_button` |
| | `_refresh_base` 330-335 | "Base: sell relics" / "Base", tooltip (§4.7) |
| | new `static var sell_hint_seen`, `_refresh_sell_hint()`, `dismiss_sell_hint()` | §4.7; the phase refresh (305-306) calls `_refresh_sell_hint()` too |
| | `relics_tooltip` 562-568 | last line when rooms on |
| `scenes/game.gd` | `open_base` 389-393 | `hud.dismiss_sell_hint()` after the screen opens |
| `docs/GDD.md` | 58, 237 | "sold to a buyer on the lighthouse screen"; HUD list without the button |

## 8. Tests

Always with `sim_boundary_test.gd` and `architecture_guard_test.gd` (G6c no `_process`, G19). No
test waits on a timer (motion tests set `arrive_seconds` 0 or check state right after the press),
so no 5x repeat. The import script's `--check` runs once in verify.

### 8.1 Part A (`base_cutaway_test`, `base_screen_test`, `base_place_mode_test`)

1. Right-panel test rewritten: `lighthouse`, `info_plate`, `info_title`, `info_label`,
   `sell_button`, `cancel_button`, `floors_label`, the tabs and both scrolls start at x >= 872;
   on the painting only `HeaderPlate`, `BackButton`, slots, captions and overflow; `HeaderPlate`
   ends at x <= 156 base (the messenger's left edge).
2. Card fixed: `info_plate` rect equal for the hint, a selected room with a refused Sell, a
   filtered place and place mode with the madness warning; its labels and buttons inside it.
3. Tabs: `open()` -> Build visible, People hidden; `open(true)` -> People; a tab press swaps; a
   "+" click from the People tab switches to Build with `build_title` "BUILD in <place>".
4. Cancel: visible only in place mode; a press ends place mode, filter and screen untouched.
5. Strip: existing strip test (upgrade and oil act); an embedded refusal goes to the tooltip and
   the button text has no newline; the map's own lighthouse panel keeps the two-line text.
6. Existing info, floors and filter text tests pass unchanged.

### 8.2 Part B (new `tests/relic_buyers_test.gd`, Game fixture, rooms on, `arrive_seconds = 0`)

7. By day with a stash: three buttons in roster order, enabled, note "N relics for $V" from
   `relics_value()`.
8. One press sells: gold + V, stash empty, last log `[tick, "sell_relics", ""]`, `came` = id,
   `view.scenery_shown()` holds its pictures, all buttons grey, note "<name> paid $V".
9. The Yith: the crack leaves `scenery_shown()`; rift, ledge and Yith come in.
10. Two presses in one frame (two buyers): one sale, one log entry, the first buyer shown.
11. Motion running (`arrive_seconds = 10`): gold already + V right after the press; `close()`
    kills the tween and clears the picture; `open()` the same day: nobody, all grey "no relics to
    sell"; dusk closes the screen and clears it (WAVE_STARTED path).
12. Empty stash: all grey, a press changes nothing (no log, no picture).
13. Esc with a buyer shown and place mode on: Esc ends place mode, then the filter, then closes;
    the buyer gone.
14. LT-277 hook: `buyer_arrived` false for `yith` hides its button; all false: "No buyers come
    yet."
15. Broken art (`base_cutaway_test` pattern): the buttons still sell.
16. HUD (`relic_ui_test` 151-180 rewritten): rooms on: no `SellRelicsButton`; footer "Base: sell
    relics" by day with a stash, "Base" without; rooms-off fixture: the old button sells by day,
    not at night.
17. Hint: `sell_hint_seen = false`; dawn with relics shows `SellHint` and sets the flag; opening
    the base hides it; the next dawn with relics does not show it; with rooms off it never shows.
18. `base_art`: the committed `screen.json` passes `layout_error`; a `when` of "yith called"
    fails; every `buyer <id>` is a `RelicBuyers` id and every id has a picture.
19. `ui_polish_test`: the bar fits without `SellRelicsButton`; the footer fits "Base: sell relics".

### 8.3 Controls (revert code, the named test must fail)

| # | Part | Revert | Fails |
|---|---|---|---|
| C1 | A | lighthouse back at (12, 40) on the painting | 1 |
| C2 | A | `_layout_info` sizes the card to its text again | 2 |
| C3 | A | `open()` ignores `at_people` for the tab | 3 |
| C4 | B | `_on_buyer_pressed` marks and starts the motion without checking the sale's result | 12 |
| C5 | B | `close()` keeps `came` | 11 |
| C6 | B | HUD creates `SellRelicsButton` with rooms on | 16 |
| C7 | B | showing the hint does not set `sell_hint_seen` | 17 |
| C8 | B | `_scenery_error` accepts any `when` | 18 |

## 9. Risks

- **Clicks per day**: selling goes from 1 HUD click to open base + 1 press (+ Back). Hiring is
  one click more when the screen is opened with B (People tab).
- **Lighthouse detail in tooltips**: the lamp line, the long flare text and refusal reasons move
  to tooltips in the base strip. Prices stay on the buttons, so "not enough money" stays obvious.
- **Discoverability**: a player who ignores the one-time line and the footer keeps relics unsold
  (the end screen counts them). The line shows again only after a game restart.
- **Static flag in tests**: `Hud.sell_hint_seen` outlives a test; only the hint tests read it and
  they reset it in `before_test`.
- **First Tween in `ui/`**: a tween on a freed screen; `close()` and `_exit_tree` kill it.
  Redraws of the cut-away for 0.7 s per sale; verify watches frame time once in the 1280 x 720
  window (`-- --mute`).
- **Web**: +0.48 MB download and +4 MB texture memory; verify measures the warm-up frame in the
  web build as LT-226 did.
- **Card overflow**: a modded room with a long effect and a long "In use" list could exceed the
  fixed card; the effect wraps to two lines at most and the Sell reason is one line with the full
  text in its tooltip.

## 10. Open for the owner

Closed: the owner chose L2 (§2, "1: маяк сверху и вкладки (Recommended)"), with its Cancel
button in place mode, "BASE" gone from the painting and the lamp and long flare lines in the
title's tooltip.
