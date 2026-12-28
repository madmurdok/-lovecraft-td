# LT-292: relic buyers on the lighthouse screen (design, S1 2026-12-28)

Read at ad78da9 (the LT-290 tip). Sources: `ui/hud.gd`, `ui/base_screen.gd`, `ui/cutaway_view.gd`,
`ui/base_art.gd`, `ui/base_layout.gd`, `scenes/game.gd`, `sim/core/systems/economy_system.gd`,
`tools/art/import_base_screen.py`, `docs/art/lighthouse-screen/` (the BRU-165 kit: `export.py`,
`layers/layout.json`, the accepted renders `mocks/u_day`, `u_yith`, `u_other`),
`docs/design/LT-226-cutaway-art.md` (§3, §5), `docs/design/LT-290-free-building.md` (§6, §14).

## 0. Short answer

- The HUD "Sell relics (+$96)" button goes. The base screen's right column gets a **SELL RELICS**
  section between BUILD and PEOPLE with three rows: Smugglers, The Yith, Nodens' messenger.
- A row's first press **calls** the buyer (a view action: the picture comes in, about 0.7 s); the
  same row then reads "Sell 7 relics for $96" and its second press issues the existing
  `sell_relics("")` command (the whole stash, today's fixed prices). Owner Q2 may make it one press.
- The buyer is a picture and a row state in `BaseScreen` only: **no sim, config, price, command
  or replay change**. The bot already sells through the sim and is untouched.
- Any number of buyers may be here at once; each stays until the screen closes (Back, B, Esc,
  dusk, the outcome). Night cannot reach the section: the base screen opens by day only and the
  sim refuses `sell_relics` at night anyway.
- The painted messenger place (top left) lies under the beam/oil plate in the game; owner Q1
  chooses where it hovers instead.
- Five kit pictures are imported (+0.75 Mpx, +4.0 MB texture memory with mipmaps, +0.48 MB
  download).

## 1. What exists today

- **HUD** (`ui/hud.gd:160`): `SellRelicsButton` in the top bar, text "Sell relics (+$N)" from
  `reader.relics_value()`, disabled unless `reader.can_sell_relics() == OK`
  (`_refresh_relics`, 314-319), pressing calls `ctx.sell_relics()` (UiContext ->
  `GameCommands.sell_relics` -> `issue("sell_relics", [""])`). Field group `G_RELICS`, refreshed
  on `RELICS_CHANGED` and the phase events.
- **Sim** (`economy_system.gd:53-90`): `can_sell_relics(kind)` = OUTCOME_REACHED, else
  NOT_BUILD_PHASE (night), else NO_RELICS, else OK; `sell_relics("")` sells every stack at the
  fixed `relic_price`, logs `[tick, "sell_relics", ""]`, emits RELICS_CHANGED per kind and one
  GOLD_CHANGED. Prices never change by day ("today's price" = the fixed config price).
- **Base screen**: exists only when `reader.rooms_on()` (shipped `data/rooms.json` has rooms
  on; rooms off only in tests and mods). Opens by day only (`Game.can_open_base`), closes at
  dusk and the outcome (CLOSE view role). Right column x 872-1200 base: BUILD (`BUILD_H` 360)
  over PEOPLE. Esc: place mode, then filter, then close. No `_process` in `ui/` (guard G6c); no
  Tween anywhere in `ui/` yet.
- **Art**: `screen.json` scenery already carries `rift_crack` with `when: "yith not called"`
  (drawn as "always" today); `smugglers`, `rift`, `rift_ledge`, `yith`, `nodens_envoy` are in
  the import script's `LATER` list, not imported.
- **No** tutorial, hint or toast system and **no** reduced-motion setting exist in the game.

### Who uses the sell button and the sell command (grep; g-mesh indexes only Python here)

| Site | Role | LT-292 |
|---|---|---|
| `ui/hud.gd` 5, 23, 67, 160, 247, 314-319 | the button, its group, jitter list | goes (kept only with rooms off, §2.9) |
| `tests/relic_ui_test.gd` 151-180 | HUD sells by day, not at night | rewritten against the buyer rows |
| `tests/ui_polish_test.gd` 11 | `BAR_NAMES` fit check lists `SellRelicsButton` | name dropped |
| `tests/ui_event_refresh_test.gd` 565 | `ctx.sell_relics()` drives a refresh | unchanged (UiContext call) |
| `tests/game_commands_test.gd` 62, `ui_context_test.gd` 12, 220 | command / reader surface | unchanged |
| `tools/bot/bot_strategies.gd` 148, `tools/bot_runs.gd` 55 | bot sells via `sim.issue` | unchanged |
| sim tests (`relic_test`, `sim_economy_test`, `sim_boundary_api_test`, `build_phase_test`, `madness_test`) | the command | unchanged |
| `docs/GDD.md` 58, 237 | rule table and HUD list | text updated |
| keyboard (`scenes/game.gd` 236-249) | N (sandbox skip), B (base); no sell key | unchanged |
| translations, tutorial, hints | none exist | - |

## 2. Decisions

### 2.1 One rule for all three buyers (owner, given)
Same price, same command, same availability (every day from day 1). They differ only in
picture, place, motion and wording. Reason: the owner's decision; favour, gifts, teaching and
arrival days are LT-277.

### 2.2 Where the buyers live in code
A new `ui/relic_buyers.gd` (`class_name RelicBuyers`, static) holds the roster in order:
id, name, the call line, the entry motion. Ids `smugglers`, `yith`, `nodens`. Not in
`screen.json`: the section must work with a broken art file (LT-226 rule: the screen works on
plain buttons), and a broken file has no scenery. Not in `data/`: no rule uses it until LT-277,
and a config row would mean parser, validation and OpenData work for text. The ids are not
shipped content ids of `data/`, so G19 does not apply; LT-277 moves the roster into its story
data when buyers get rules.

### 2.3 Panel (right column)
Base px; the right column keeps x 872-1200.

| Part | y (base) | Content |
|---|---|---|
| BUILD | 0-272 (`BUILD_H` 360 -> 272) | as today, about 5 rows visible, scrolls |
| SELL RELICS | 272-432 (`BUYERS_H` 160) | divider, title, three rows (two-line buttons, `SidePanel.make_button`) |
| PEOPLE | 432-627 | as today, shorter, scrolls |

Title: "SELL RELICS   7 for $96" with a stash, "SELL RELICS   none to sell" without.
Row states (first line / second line):

| State | Row | Press |
|---|---|---|
| day, stash, buyer away | "Smugglers  ... Call" / "their boat comes into the grotto" (Yith: "the rift opens above the ledge"; messenger: "flies to the lantern gallery") | calls |
| buyer here, stash | "Smugglers - here" / "Sell 7 relics for $96", amber outline | sells |
| buyer here, sold to this buyer | greyed "Smugglers - here" / "bought your relics: +$96" | - |
| buyer here, stash empty otherwise | greyed "... - here" / "nothing left to sell" | - |
| buyer away, stash empty (day 1 too) | greyed "Smugglers" / "no relics to sell" | - |
| night or outcome (never on screen: the screen is closed) | greyed, refusal from `CommandText` ("only by day", "run over") | - |
| LT-277 says not arrived | row hidden; all hidden: "No buyers come yet." | - |

Reasons: a call with nothing to sell is a dead end today, so it is greyed; LT-277 can relax
that when a buyer has gifts or lessons. The amount shown is `reader.relics_value()`, the same
query the HUD used, so the panel cannot disagree with the sale.

### 2.4 Call and sell: two presses on one row (owner Q2)
First press: view action, no command. Second press: `ctx.sell_relics()`; on OK the buyer is
marked SOLD (for the "bought your relics" line, the amount kept from before the sale). Sell is
enabled the moment the buyer is called (no waiting for the motion). Whole stash as today: the
LT-27 owner decision "one button, fixed prices"; the per-kind argument stays unused.

### 2.5 Arrival motion
- 0.7 s (`ARRIVE_S`), ease-out, one Tween per buyer on `BaseScreen` driving a progress 0..1 that
  `CutawayView` draws (redraw per frame only while a tween runs). No `_process` (G6c holds).
- Smugglers: the boat slides in from 150 kit px right (over the sea, behind the hut, as the
  scenery order already draws it) and fades in. Yith: the crack fades out while rift, ledge and
  Yith grow from 0.2 to 1 about the rift's centre and fade in. Messenger: flies in along a short
  arc from off its side (direction per Q1) and fades in.
- Skippable: the second press (sell) snaps the motion to its end; closing the screen kills it.
- Reduced motion: the game has no such setting; none is added. `BaseScreen.arrive_seconds`
  (default `ARRIVE_S`) is the one switch: tests set 0, a later setting can too.
- Pause: the motion is UI and runs in real time while the game is paused (the screen works
  while paused today).

### 2.6 When buyers leave
- A buyer stays after a sale (a record of today's deal); there is no departure motion.
- Calling another buyer adds it; any combination may be here (the accepted render `u_other`
  shows two at once). After one sale the others read "nothing left to sell" (no relics come by
  day).
- `close()` (Back, B, Esc as the last step, dusk, the outcome) and `open()` clear every buyer
  and kill the tweens: reopening the same day shows nobody, and the rows are callable again.
- Night: the Game closes the screen at WAVE_STARTED; the sim's NOT_BUILD_PHASE is the second
  guard.

### 2.7 Place mode, Esc, filter, selection
Independent. A call or sale changes none of `placing`, `filter`, `selected`; the rebuild after
a sale (GOLD_CHANGED) re-runs `_settle`, so place mode gains places the new money pays for.
Esc keeps its order (place mode, filter, close); buyers add no Esc step and leave with the close.
The filter limits only the build list.

### 2.8 How a player who never opens the base screen learns (owner Q3)
Recommended: by day with a non-empty stash the HUD footer's Base button reads
"Base: sell relics" (tooltip "Buyers for your relics come to the lighthouse (B)"), otherwise
"Base"; the relic counter's tooltip gets a last line "Sold to buyers at the lighthouse (B)".
Persistent, no one-time state, no new system.

### 2.9 Rooms off
Without rooms there is no base screen, so the HUD keeps today's `SellRelicsButton` only then
(created only when `base_button` is null). The shipped game never shows it. Reason: otherwise a
rooms-off mod or test config could not sell at all. Cost: one condition and the old test kept
on a rooms-off fixture.

### 2.10 LT-277 hook
`BaseScreen.buyer_arrived: Callable` (default: every id -> true). `_refresh_buyers` hides a
row whose call returns false. LT-277 points it at a reader query (its sim state: arrival days,
favour). Nothing else is prepared.

### 2.11 Art and the messenger's place (owner Q1)
- The import script maps the kit's `when` to `buyer <id>` / `no buyer <id>`
  ("smugglers called" -> `buyer smugglers`, "yith called" -> `buyer yith`,
  "yith not called" -> `no buyer yith`, "messenger called" -> `buyer nodens`).
- The painted messenger rect (kit x 166-347, y 72-189) lies inside the beam/oil plate (x 8-338,
  y 92-308) and the header plate: the accepted render had no plate there (LT-290 §14). Mock 3
  shows it hidden. Recommended (Q1 A): hover right of the lantern, mirrored to face the tower,
  kit rect about x 498-652, y 52-152 (h 100), arriving from the right. A kit change: the rect in
  `docs/art/lighthouse-screen/layers/layout.json` (and `mocks/rift_art.py`), the mirror in
  `export.py`, so `--check` stays byte-exact; no runtime flip. With the Yith here too it hovers in
  front of the rift (checked in a render; reads as one scene).

### 2.12 Sim
No change. If owner Q2 picks one press, still none: the row calls `ctx.sell_relics()` and starts
the motion in the same handler.

## 3. Screen states (mocks)

Static 1280x720 mocks (game UI drawn over the accepted renders, buyers pasted from `export/`;
not committed, kept in the slice's scratch dir):

1. `mock-1-yith-here.png`: day, 7 relics; the Yith called (rift open), its row amber "Sell 7
   relics for $96"; Smugglers and messenger "Call".
2. `mock-2-smugglers-and-messenger.png`: smugglers sold to (boat in the grotto, "bought your
   relics: +$96"), messenger here at the Q1 A place ("nothing left to sell"), Yith greyed "no
   relics to sell".
3. `mock-3-no-relics.png`: day 1 state, every row greyed "no relics to sell"; the messenger drawn
   at its painted place to show the plate hiding it (Q1).

## 4. Art

| Picture | Drawn (kit screen px) | Imported px (density 2) | PNG |
|---|---|---|---|
| `smugglers` | 86 x 56 | 172 x 111 | 22 KB |
| `rift` | 440 x 284 | 881 x 569 | 273 KB |
| `rift_ledge` | 307 x 86 | 615 x 173 | 66 KB |
| `yith` | 79 x 112 | 158 x 224 | 58 KB |
| `nodens_envoy` | 181 x 117 painted; ~154 x 100 at the Q1 A place | 361 x 234 (less at Q1 A) | 63 KB |
| **total** | | **0.75 Mpx** | **0.48 MB** |

Measured with Pillow 13.0.0, the import script's resize rule (LANCZOS, optimize). Texture memory
+3.0 MB RGBA8, +4.0 MB with mipmaps (LT-226 §3.3: 17.8 -> about 21.8 MB); web download 1.70 ->
about 2.2 MB. Lossless and mipmapped like the rest (`.import` from `IMPORT_STUB`). They load in
the same `BaseArt.shared()` warm-up (threaded); `rift` is the largest single decode. If memory
matters, `rift` can join `sky` at density 1.25 (0.20 Mpx instead of 0.50; softer ink edge).

## 5. Edit map

Line numbers at ad78da9.

| File | Function / lines | Change |
|---|---|---|
| `ui/relic_buyers.gd` (new) | - | `RelicBuyers.ROSTER`: `[{id, name, call_line, enter}]` for smugglers, yith, nodens; `enter` = `{"from": Vector2(dx, dy)}` or `{"grow": true}`; static `ids()` |
| `ui/base_screen.gd` | doc 3-23 | add the buyers paragraph |
| | `REFRESH_ON` 27-41 | add `RELICS_CHANGED: G_ALL` |
| | consts 44-50 | `BUILD_H` 360 -> 272; new `BUYERS_H := 160.0`, `ARRIVE_S := 0.7` |
| | vars 78-106 | `buyers_title: Label`, `buyer_rows: Dictionary[String, Button]`, `buyers: Dictionary[String, int]` (id -> HERE / SOLD), `_sold_for: int`, `arrive_seconds := ARRIVE_S`, `buyer_arrived: Callable`, `_tweens: Dictionary[String, Tween]` |
| | `_ready` 113-138 | `_make_buyers()` after `_make_build_list()` |
| | `_make_people` 384-405 | its divider, title and scroll start at `BUILD_H + BUYERS_H` |
| | new `_make_buyers()` | divider, `BuyersTitle`, one `Buyer_<id>` row per roster entry |
| | `open` 408-415, `close` 418-421 | `_dismiss_buyers()`: kill tweens, clear `buyers`, `view.clear_buyers()` |
| | `_rebuild` 459-482 | call `_refresh_buyers()` |
| | new `_refresh_buyers()` | title and row texts / disabled / hidden per §2.3 |
| | new `_on_buyer_pressed(id)` | away: `_call(id)`; here with OK: snap the tween, `ctx.sell_relics()`, on OK mark SOLD; `refresh()` |
| | new `_call(id)` | mark HERE, `view.set_buyer(id, 0)`, tween `view.set_buyer` to 1 over `arrive_seconds` (0: set 1 at once) |
| `ui/cutaway_view.gd` | vars 16-22 | `buyers: Dictionary[String, float]`, `enters: Dictionary` (from the roster, set by BaseScreen) |
| | new `set_buyer(id, p)`, `clear_buyers()` | store, `queue_redraw()` |
| | new `scenery_shown() -> Array[String]` | pure: names drawn now (`buyer X` when X here, `no buyer X` while X not fully here) |
| | `_draw` 40-74 | match `buyer `/`no buyer ` prefixes: offset, scale about the rect centre and alpha by progress; doc line 66 |
| | `_host` 77-85 | skip buyer entries (a slot never hosts on a buyer picture) |
| `ui/base_art.gd` | `_scenery_error` 289-297 | `when` must be `always`, `closed floors`, `open floors` or match `^(no )?buyer [a-z_]+$` |
| `tools/art/import_base_screen.py` | `SCENERY` 41-43, `LATER` 46-47, `build` 113-121 | add the five, drop `LATER`, add `WHEN` map and rewrite `when` |
| `docs/art/lighthouse-screen/` | `layers/layout.json` 25-29, `mocks/rift_art.py` 94, `export.py` 76 | only if Q1 moves the messenger: new rect, mirrored export |
| `assets/base/` | - | the 5 PNGs + `.import`, regenerated `screen.json` (script output, `--check` clean) |
| `ui/hud.gd` | doc 3-6, 23, 67 | wording |
| | `_ready` 160, 247 | create `SellRelicsButton` only when `base_button == null`; jitter list null-safe |
| | `_refresh_relics` 314-319 | button lines guarded; call `_refresh_base()` when `base_button` (the cue) |
| | `_refresh_base` 330-335 | text "Base: sell relics" by day with a stash (Q3 A), tooltip |
| | `relics_tooltip` 562-568 | last line when rooms on (Q3 A) |
| `docs/GDD.md` | 58, 237 | "sold to a buyer on the lighthouse screen"; HUD list without the button |
| tests | §6 | |

## 6. Tests

New `tests/relic_buyers_test.gd` (Game fixture, rooms on, `arrive_seconds = 0` unless said):

1. By day with a stash the section lists the three buyers in roster order, each enabled "Call",
   title "7 for $N" from `relics_value()`.
2. A first press calls: the buyer is here, `view.scenery_shown()` holds its pictures, gold and
   stash unchanged, `command_log` unchanged.
3. Calling the Yith swaps the crack for rift, ledge and Yith in `scenery_shown()`.
4. The second press sells: gold + value, stash empty, last log `[tick, "sell_relics", ""]`, row
   greyed "bought your relics: +$N", the buyer still shown.
5. Several buyers: call smugglers and messenger, both shown; sell to the messenger; the smugglers
   row reads "nothing left to sell".
6. `close()` then `open()` the same day: nobody shown, rows callable again; dusk closes the screen
   and clears them (WAVE_STARTED path).
7. Empty stash: rows greyed "no relics to sell", a press changes nothing; at night (refresh forced
   on a hidden-then-shown screen in WAVE) rows greyed "only by day" and the sim refuses.
8. Esc with a buyer here and place mode on: Esc ends place mode, then the filter, then closes;
   buyers gone after the close.
9. Skip: `arrive_seconds = 10`, call, press again at once: progress 1 and sold (no waiting).
10. LT-277 hook: `buyer_arrived` false for `yith` hides its row; all false shows "No buyers come
    yet."
11. Broken art (`base_cutaway_test` pattern): rows still call and sell.
12. HUD (rewritten `relic_ui_test` 151-180): rooms on: no `SellRelicsButton`; footer Base reads
    "Base: sell relics" by day with a stash, "Base" without; rooms-off fixture: the old button
    works by day, not at night.
13. `base_art`: the committed `screen.json` passes `layout_error`; a `when` of "yith called"
    fails it; every `buyer <id>` in the file is a `RelicBuyers` id and every id has a picture.
14. `ui_polish_test`: bar fits without `SellRelicsButton`.

Always with `sim_boundary_test.gd` and `architecture_guard_test.gd` (G6c no `_process`, G19).
Test 9 is the only one touching a Tween and it does not wait; no 5x repeat needed. The
import script's `--check` runs once in verify.

### Controls (revert code, the named test must fail)

| # | Revert | Fails |
|---|---|---|
| C1 | `_on_buyer_pressed` always calls (never sells) | 4 |
| C2 | `close()` keeps `buyers` | 6 |
| C3 | `scenery_shown()` ignores `no buyer` (crack always drawn) | 3 |
| C4 | rows enabled without the `can_sell_relics` / stash check | 7 |
| C5 | HUD creates `SellRelicsButton` with rooms on | 12 |
| C6 | `_refresh_buyers` ignores `buyer_arrived` | 10 |
| C7 | the sell press does not snap the tween | 9 |
| C8 | `_scenery_error` accepts any `when` string | 13 |

## 7. Risks

- **Clicks per day**: selling goes from 1 HUD click to open base + call + sell (3, plus Back).
  Q2 B cuts one. The B key and the footer cue keep the path short.
- **Discoverability**: a player who never opens the base screen keeps relics unsold (the end
  screen counts them). Mitigated by Q3; a stronger cue (one-time message) needs a hint system the
  game does not have.
- **Right column room**: BUILD shows about 5 rows instead of 8, PEOPLE about 195 base px instead
  of 233; both scroll. Checked in the mocks at 1280x720.
- **Messenger place**: any place but the painted one changes accepted art (Q1). Option A covers the
  crack's top half, and the rift's left part when the Yith is here too.
- **First Tween in `ui/`**: a tween left running on a freed screen; `close()` and `_exit_tree`
  kill them. Redraws of the whole cut-away for 0.7 s per call; the verify slice watches frame time
  once in the 1280x720 window (`-- --mute`).
- **Web**: +0.48 MB download and +4 MB texture memory; the warm-up decode grows (rift); verify
  measures the warm-up frame in the web build as LT-226 did.

## 8. Owner questions

### Q1. Where does Nodens' messenger hover?
The painting puts the messenger in the sky left of the lighthouse top. In the game that corner
holds the dark panel with the beam upgrade and lamp oil buttons, so the messenger would be almost
entirely hidden behind it (mock 3 shows this). It has to go somewhere else, or the panel has to
move out of its way.
- **A. Right of the lantern, facing the tower, flying in from the right (Recommended).** Benefit:
  fully visible at the lantern's height, no button covered (mock 2). Risk: it hovers in front of
  the crack in the sky (and in front of the open rift when the Yith is here too), and it no
  longer comes from the left as painted.
- **B. Perched on the big house roof, below the panel, from the left.** Benefit: keeps the
  painted direction, covers only roof. Risk: far below the lantern gallery, so the "to the
  gallery" idea is lost, and it sits near the chimney.
- **C. Keep the painted place; the beam/oil panel folds to one line while the messenger is here.**
  Benefit: the accepted picture exactly. Risk: the beam upgrade and oil purchase are one click
  further away while it is here, and the panel's height jumps.

### Q2. Call and sell: two presses or one?
Selling used to be one click on the top bar. Now the player opens the lighthouse and picks a buyer.
- **A. Two presses on the same row: the first calls the buyer, the second sells (Recommended).**
  Benefit: the player sees who comes before the money changes, and LT-277 (story mode) will need
  a buyer who is present to give gifts or lessons. Risk: one more click every day than B (three
  in all: open, call, sell).
- **B. One press: the buyer comes and buys at once.** Benefit: the fewest clicks; the buyer's
  arrival is the receipt. Risk: no moment to change one's mind, and LT-277 may have to split it
  later.

### Q3. How does a player learn that selling moved to the lighthouse?
The top bar button goes, and the game has no tutorial or message system.
- **A. The footer's "Base" button reads "Base: sell relics" by day whenever there are relics, and
  the relic counter's tooltip says where to sell (Recommended).** Benefit: always visible when it
  matters, no new system. Risk: easy to overlook at the bottom of the screen.
- **B. A, plus a one-time line under the relic counter at the first dawn with relics ("Buyers come
  to the lighthouse: press B").** Benefit: hard to miss. Risk: a small new message element and a
  "seen once" flag to keep.
- **C. Only the tooltip.** Benefit: nothing changes on screen. Risk: players who never hover the
  counter keep their relics unsold.
