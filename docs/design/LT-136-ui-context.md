# LT-136: ui/ takes a narrow UiContext instead of Game

Source: architecture review 2026-11-27, Opus M8 / Fable M6 (the review text is not in the repo;
its findings survive as the `G17_KNOWN_VIOLATIONS` rows of `tests/architecture_guard_test.gd:566-597`
and the LT-136 task text). Base: `release-0.18.0` after LT-135 (`6c15a7b`; `ui/` and the guard
are unchanged since `4a5d5a0`, so §1's line numbers hold). Design slice S1, docs only.

Goal: every `ui/` widget holds a `UiContext` (declared in `ui/`, implemented in `scenes/`)
instead of `game: Game`; the widgets read sim answers through a read-only `SimReader` in
`sim/view`; `Board.cast_of` moves to the def; `ConfigReader.fmt` leaves `ui/`; the sanity rule
text leaves `hud.gd`; the screen frame leaves `BoardView`. Strings, layout and behaviour stay
byte-identical; golden (sim-only) is untouched. Result: **all 20 `ui/` rows** of G17 are deleted:

| row (file, class) | removed by commit |
|---|---|
| tower_panel, tower_picker / `Board` | C1 |
| hud, lighthouse_panel / `ConfigReader` | C2 |
| hud, side_panel / `BoardView` | C4 |
| sanity_bar / `Game` | C6 |
| monster_card / `Game` | C7 |
| crew_panel / `Game`, `Simulation` | C8 |
| lighthouse_panel / `Game`, `SelectionModel`, `Simulation` | C9 |
| tower_panel / `Game`, `SelectionModel` | C10 |
| tower_picker / `Game`, `Simulation` | C11 |
| side_panel / `Game` | C12 |
| hud / `Game`, `Simulation` | C13 |

The guard's stale check makes this self-enforcing: a commit that fixes an edge must delete its
row, or the suite fails.

## 0. Owner decisions (review of the first draft, 2026-11-30)

| question | owner's answer | where |
|---|---|---|
| Selection | "Форвардеры (Recommended)" | §2.3 |
| BoardView G17 rows | "Убрать и их" (not the draft's recommendation) | §3 (screen frame), C4 |
| Query shape | "Объект чтения в sim/view" (not the draft's recommendation) | §2.2, C5; LT-138 in §5 |

## 1. Every reference from ui/ to Game, the sim and scenes/

Method: `grep -nE "\bgame\b|\bsim\.|Board|BoardView|SelectionModel|ConfigReader"` over
`ui/*.gd ui/model/*.gd ui/text/*.gd` (g-mesh has no GDScript plugin). `ui/model`, `ui/text`,
`end_screen.gd`, `stats_table.gd`, `ui_style.gd` have none. Uses of `game.sim.config.*`
are listed as **config**; every other `game.sim.X()` / `sim.X()` as a **query**.

### ui/sanity_bar.gd (`var game: Game`, :34)
- snapshot: `sanity`, `sanity_cap`, state (`fill_ratio` 64, `cap_ratio` 70, `label_text` 76, `_draw` 105-108).
- config: `sanity.max_sanity` (66, 71, 81, 102), `sanity` thresholds (`mark_ratios` 89).
- queries: `exit_target()` (79, 102), `recover_applies()` (100).
- `_draw` 106: `if game == null or game.sim == null` (a bar without a game draws nothing).

### ui/monster_card.gd (`var game: Game`, :20)
- snapshot: `enemy(id)` (`open_for` 56, `_rebuild` 91).
- selection: `show_enemy(id)` (61), `show_enemy(0)` (`close` 71).

### ui/crew_panel.gd (`var game: Game`, :29)
- config: `crew_on()`, `crew.crews` (`_ready` 43-44), `crew.crews[k].name/.hire`, `crew.post` (`_rebuild` 111-114, `count_text` 97).
- snapshot: `on_duty(snap, kind)` reads `towers` (87); passed at 107.
- queries: `crew_reserve()` (98), `can_hire(kind)` (109).
- commands: `hire(kind)` (`_on_hire_pressed` 122).
- static `count_text(sim: Simulation, snap, kind)` 96: **Simulation row**; called by `Hud.crew_tooltip` 555 and `tests/crew_ui_test.gd:78,108`.

### ui/lighthouse_panel.gd (`var game: Game`, :27)
- commands: `upgrade_lighthouse`, `buy_flare_oil` (as button Callables, `_ready` 43, 47).
- selection: `set_cell(map.lighthouse)`, `set_ring(0, "")` (`open` 54-55), `set_cell(SelectionModel.NONE)` (`close` 63): **SelectionModel row**.
- snapshot: `map.lighthouse`, `lighthouse_level`, `oil` (54, 117, 125, 150).
- config: `economy`, `economy.beam.half_width_ratio`, `economy.flare.seconds` (119, 124, 144, 166).
- queries: `beam_count()`, `lighthouse_upgrade_cost()`, `can_upgrade_lighthouse()`, `oil_cap()`, `flare_cost_oil()`, `flare_seconds()`, `can_buy_oil()`, `oil_for_flare()` (116-171).
- `ConfigReader.fmt` 134, 153: **ConfigReader row**.
- static `buy_oil_text(sim: Simulation)` 165: **Simulation row**; called by `Hud._refresh_buy_oil` 409 and `tests/hud_buy_oil_test.gd:141`.

### ui/tower_panel.gd (`var game: Game`, :49)
- config: `crew_on()` (`_ready` 119), `config` for the table (`_refresh_table` 259).
- layout: `game.side_panel.scroll` (`_ready` 125-126 resize hook; `_refresh_table` 280-281 width). Not a context concern: a sibling widget reached through Game.
- snapshot: `tower(id)` (130, 181), `sanity` (260).
- selection: `set_cell` (135, 143, 160), `set_ring` (144, 232), `SelectionModel.NONE` (143): **SelectionModel row**.
- queries: `tower_mults` (169, 277), `upgrade_branches_of` (186), `upgrade_target_of` (211, 267), `can_sell_tower` (224), `sell_refund_of` (226), `can_upgrade` (242), `would_drive_mad_upgrade` (248), `has_targeting_of` (326), `can_set_target_priority` (334).
- commands: `upgrade`, `set_target_priority`, `sell` (350-358).
- `Board.cast_of(s)` 231: **Board row**.
- `TowerPicker.post_crew_text(game.sim, kind)` 196.

### ui/tower_picker.gd (`var game: Game`, :104)
- config: `crew_on()`, `towers`, `crew.crews`, `crew.post_of(kind)` (149, 152, 220, 384, 497-498, 563); `config` for `TowerText.dps_text` (298).
- snapshot: `phase` (193, 417, 428, 487).
- queries: `crew_need` (283, 329, 415, 477), `can_build` (385), `build_price` (393), `would_drive_mad_build` (397), `crew_reserve` (480, 493), `can_deploy` (496), `post_def` (560), `frame_price` (`crew_price_text` 470).
- selection: `show_cell` (350), `clear` (358), `set_preview` (568).
- commands: `build` (529), `deploy` (535); both test the result for OK.
- `Board.cast_of(def.levels[0])` 566: **Board row**.
- statics `post_crew_text(sim, kind)` 238 (reads only `sim.config.crew`) and `crew_price_text(sim, def_id)` 458: **Simulation row**. Callers: `side_panel.gd:160`, `tower_panel.gd:196`, `tower_picker.gd:502, 422`; tests `crew_ui_test.gd:173,232`, `crew_source_ui_test.gd:163,248,257`.

### ui/side_panel.gd (`var game: Game`, :23)
- wiring: passes `game` to picker, tower_panel, lighthouse_panel, crew_panel, monster_card (`_ready` 95, 112, 116, 120, 124).
- config + queries: `post_def(kind)`, `config.towers`, `config`, `config.sanity` (`show_card` 140-155); `post_crew_text(game.sim, ...)` 160.
- snapshot: `phase`, `outcome` (`sync_visible` 217-219).
- view: `game.board.camera.set_visible_rect(...)` guarded by `game.board != null` (220-221).
- view: `game.close_panels()` on Esc (`_input` 237).
- `BoardView.HUD_H` (`panel_rect` 72), `BoardView.play_rect()` (`board_visible_rect` 226): **BoardView row**.

### ui/hud.gd (`var game: Game`, :12)
- commands as button Callables: `buy_flare_oil`, `sell_relics`, `call_wave`, `buy_sanity`, `fire_flare` (`_ready` 127-168).
- game/session: `open_crew_panel` (121), `toggle_speed` (154), `toggle_pause` (155), `chosen_speed` (319), `paused` (320), `speed_changed` signal (212), `frame_stats != null` / `.text()` (186, 439), `sandbox` (194), `sanity_fx.ui_jitter_material` (214-218).
- wiring: `sanity_bar.game = game` (158).
- config: `crew_on()`, `economy`, `economy.flare`, `economy.lighthouse_hp`, `economy.relics`, `crew.crews`, `sanity`, `sanity.madness`, `enemies` (120-167, 299, 333-357, 490-562).
- snapshot: `gold`, `relics`, `lighthouse_hp`, phase fields, `sanity*`, `oil`, flare ticks (249-428).
- queries: `relics_value`, `can_sell_relics`, `crew_reserve`, `can_call_wave`, `early_night_luck`, `recover_applies`, `exit_target`, `recover_rule`, `buyout_applies`, `can_buy_sanity`, `oil_cap`, `can_fire_flare`, `flare_seconds`, `flare_cost_oil`, `can_buy_oil`, `relic_price`.
- `ConfigReader.fmt` 380, 475, 477, 495, 500-501: **ConfigReader row**.
- statics taking `sim: Simulation`: `sanity_tooltip` 489, `relics_text` 535, `crew_text` 543, `crew_tooltip` 552, `relics_tooltip` 560: **Simulation row**.
- `BoardView.play_rect()` (`board_rect` 576): **BoardView row**.

Totals: 37 distinct queries, 12 commands, 6 selection writes, 11 game/view operations; config
reads are 43 `game.sim.config` sites.

## 2. The two objects ui/ holds

```
ui widget --ctx--> UiContext (ui/, @abstract) <-- GameUiContext (scenes/, holds Game)
                     |-- reader: SimReader (sim/view, read-only, wraps Simulation)
                     |-- snapshot, config, commands, selection, views, session
```

### 2.1 UiContext: an abstract class in ui/, implemented in scenes/

`ui/ui_context.gd`, `@abstract class_name UiContext extends RefCounted` (Godot 4.7; `@abstract`
is already used by `sim/grid/grid_topology.gd`). It names only classes `ui` may name today
(sim root, sim/api, sim/defs, sim/view): `GameConfig`, `SimSnapshot`, `SimReader`, `SimCommand`.
`scenes/game_ui_context.gd`, `class_name GameUiContext extends UiContext`, holds `game: Game` and
forwards each abstract member in one line. Game builds it at the end of `setup()`
(`ui_context = GameUiContext.new(self)`); widgets get it before they enter the tree, as they get
`game` now. With the queries on `SimReader`, the context keeps only what needs Game:
commands, selection, views and session (§2.3), about 30 members instead of the draft's ~66.

### 2.2 SimReader: the read object in sim/view

`sim/view/sim_reader.gd`, `class_name SimReader extends RefCounted`.

- **Wraps** one `Simulation` in a private `_sim`, set in `_init(sim: Simulation)`; `sim/view`
  may name `sim/core` (G17 allow table, as `SimDriver` does). Game builds it in `setup()` right
  after the sim (`reader = SimReader.new(sim)`); `GameUiContext` hands it out as `ctx.reader`
  (a plain `var reader: SimReader` on `UiContext`, set once in `_init`).
- **Members**: `config: GameConfig` (getter, `_sim.config`) and the 37 queries of §1, each a
  one-line `return _sim.<same name>(<same args>)` with the facade's signature and defaults:
  sanity `exit_target`, `recover_applies`, `recover_rule`, `buyout_applies`, `can_buy_sanity`;
  day `can_call_wave`, `early_night_luck`; relics `relics_value`, `relic_price`,
  `can_sell_relics`; lighthouse `beam_count`, `lighthouse_upgrade_cost`, `can_upgrade_lighthouse`,
  `oil_cap`, `flare_cost_oil`, `oil_for_flare`, `flare_seconds`, `can_buy_oil`, `can_fire_flare`;
  crew `crew_reserve`, `crew_need`, `frame_price`, `can_hire`, `can_deploy`, `post_def`; build
  `can_build`, `build_price`, `would_drive_mad_build`; tower `upgrade_branches_of`,
  `upgrade_target_of`, `can_upgrade`, `would_drive_mad_upgrade`, `can_sell_tower`,
  `sell_refund_of`, `tower_mults`, `has_targeting_of`, `can_set_target_priority`. All 37 move
  onto the reader; none stays a context method (every one is a pure sim answer, none needs Game).
- **Read-only by construction**: no `issue`, no `step`, no `drain_events`, no `snapshot` (Game
  keeps its own snapshot cadence), no accessor that returns the `Simulation`, its `state` or a
  `Sim*` entity. Return values are values, copies or shared config defs: `crew_reserve()` is
  `_state.crew.duplicate()` (crew_system.gd:169-170), `tower_mults()` builds a fresh
  Dictionary (sim_tower.gd:96), `post_def`/`upgrade_target_of` return the shared immutable
  `TowerDef`s the snapshot already hands out, `can_*` are checks that write nothing. Pinned by
  a test (§9, #6): the script's method list equals the 37 names plus `_init` and the `config`
  getter, and every body has the forwarding form, so adding a writer fails the suite.
- **Not stateful**, unlike `SimDriver` (which caches snapshots and issues commands for tools);
  the two coexist after LT-136, and §5 leaves their merge to LT-138.
- **Name**: `SimReader` (reads, never drives), next to `SimDriver` (drives).
- **Widgets** read `ctx.reader.can_build(id, cell)`; statics that took `sim: Simulation` take
  `reader: SimReader` (`CrewPanel.count_text`, `LighthousePanel.buy_oil_text`,
  `TowerPicker.crew_price_text`, the hud texts). Tests build one with `SimReader.new(_game.sim)`
  or read `_game.ui_context.reader`.

### 2.3 UiContext members (final)

| group | member | type | source in GameUiContext | used by |
|---|---|---|---|---|
| snapshot | `snapshot` (property, getter calls `@abstract _get_snapshot()`) | `SimSnapshot` | `game.snapshot`, read on every access | all but end screen |
| config | `config` | `GameConfig` | `reader.config`, set in `_init` | all |
| reader | `reader` | `SimReader` | `game.reader`, set in `_init` | all with queries |
| commands | `build`, `deploy`, `sell`, `upgrade`, `set_target_priority`, `call_wave`, `sell_relics`, `buy_sanity`, `upgrade_lighthouse`, `buy_flare_oil`, `fire_flare`, `hire` (args as `GameCommands`) | `CommandResult` | `game.commands.<same>` | panels, hud |
| selection | `const NO_CELL := Vector2i(-1, -1)` | | equals `SelectionModel.NONE` (pinned) | lighthouse, tower_panel |
| | `select_cell(cell)`, `set_ring(range, cast)`, `set_preview(range, glyph, cast)`, `show_cell(cell)`, `show_enemy(id)`, `clear_selection()` | `void` | `game.selection.set_cell / set_ring / set_preview / show_cell / show_enemy / clear` | panels |
| views | `close_views()` | `void` | `game.close_panels()` (LT-135: every `ViewRole.CLOSE` view) | side_panel |
| | `open_crew_view()` | `void` | `game.open_crew_panel()` | hud |
| | `set_board_visible_rect(r: Rect2)` | `void` | `game.board.camera.set_visible_rect(r)`, no-op while `game.board == null` | side_panel |
| session | `signal speed_changed` | | `game.speed_changed.connect(speed_changed.emit)` in `_init` | hud |
| | `toggle_speed()`, `toggle_pause()` | `void` | game | hud |
| | `chosen_speed()` | `int` | `game.chosen_speed` | hud |
| | `is_paused()`, `is_sandbox()` | `bool` | `game.paused`, `game.sandbox` | hud |
| | `has_frame_stats()` / `frame_stats_text()` | `bool` / `String` | `game.frame_stats != null` / `.text()` (`""` when null) | hud |
| | `ui_jitter_material()` | `ShaderMaterial` | `game.sanity_fx.ui_jitter_material`, null when no fx | hud |

Notes:
- `snapshot` must be read through the getter, never cached: `Game.refresh_snapshot()`
  (game.gd:84-85) replaces the object, and tests call it through `GameFixture.sync`.
- `ui_jitter_material()` is read in `Hud._ready`; `sanity_fx` is built before the HUD in
  `Game._ready` (game.gd:105 vs 114).
- Commands as Callables (`_button(bar, "CallWaveButton", ctx.call_wave)`) work as now; the Game
  holds the context for the run.
- Selection stays forwarders (owner Q1): `SelectionModel` stays in `scenes/board`, G7 unchanged.
- Not in the context: widget-to-widget wiring. `TowerPanel` reads `game.side_panel.scroll` today;
  after C10 `SidePanel` sets `tower_panel.scroll = scroll` before `add_child` (ui -> ui).
- Not in the context: events. LT-135's registry keeps calling `on_event`/`flush`/`close`/
  `on_stepped` on the widgets; the context is the widgets' outbound handle only.

## 3. cast_of, fmt, the hud rule text and the screen frame

**`Board.cast_of` -> `TowerDef.Level.cast_kind() -> String`** in `sim/defs/tower_def.gd`,
next to `casts_light`/`casts_shadow` (157-163): `"light"`, `"shadow"` or `""`, same order as
`board.gd:299-306`. The `null` branch moves to the callers: `tower_panel._rebuild` passes
`t.stats` (a `TowerRecord` field, non-null for a live tower; S2 checks) and
`tower_picker._set_hovered` passes `def.levels[0]`. `Board.cast_of` is deleted (no other
caller); `tests/light_shadow_render_test.gd:86-90` moves to the def. A def method is a
`sim/defs` member, so ui names no new class.

**`ConfigReader.fmt` -> `TowerText.fmt(v: float) -> String`**, a copy of the one-line body of
`sim/kernel/config_reader.gd:46-47` with its own `MAX_SAFE_INT`. `ui/text` may not name
`sim/kernel` either (G17 allow table), so a copy, not a call. TowerText already holds the
presentation number formatters (`num`, `money`, `one_decimal`); `fmt` sits beside `num`.
`TowerText.num` is not a substitute: it rounds to 2 decimals (today's data has no 3-decimal
value at these sites, but the copy keeps output identical for any future value). The parser
keeps its own `fmt` for error messages.

**Sanity rule text -> `ui/text/sanity_text.gd` (`class_name SanityText`)**: `hostile_text(m)`,
`recover_text(cfg, target)`, `regen_parts(cfg)` move verbatim; `sanity_tooltip` becomes
`sanity_tooltip(cfg: GameConfig, sanity_cap: float, recover_rule: bool, exit_target: float)`,
because `ui/text` may not name `Simulation` nor `SimSnapshot` (sim/view is not in its allow
list). The body is unchanged apart from reading the three values from its parameters. The
other hud statics (`phase_text`, `luck_text`, `relics_text`, `crew_text`, `crew_tooltip`,
`relics_tooltip`) are presentation, not rules; they stay in `hud.gd` and take the reader
in C13.


**Screen frame -> `ScreenFrame` (owner: "Убрать и их").**

The two rows: `ui/hud.gd` `board_rect` 575-577 (`BoardView.play_rect()`) and `ui/side_panel.gd`
`panel_rect` 69-74 (`BoardView.HUD_H`) and `board_visible_rect` 225-230 (`BoardView.play_rect()`).
All three read static frame geometry (`HUD_H`, `FOOTER_H`, `play_rect()` from the project's base
size), and `SidePanel.panel_rect()` / `Hud.overlay_left()` are statics used by ~20 test sites,
so a context member cannot replace them.

Design: a neutral block owns the frame. New `res://screen/screen_frame.gd`, `class_name
ScreenFrame extends RefCounted`, holds `const HUD_H := 48.0`, `const FOOTER_H := 67.0` and
`static func play_rect() -> Rect2` (the body of `board_view.gd:55-58`). It names no class.
`BoardView` keeps its names as aliases: `const HUD_H := ScreenFrame.HUD_H`,
`const FOOTER_H := ScreenFrame.FOOTER_H`, `static func play_rect() -> Rect2: return
ScreenFrame.play_rect()`, so `board.gd:434`, `board_camera.gd:55`, `game.gd:181`,
`sanity_fx.gd:131` and the tests that name `BoardView.*` stay unchanged. `hud.board_rect` and
`side_panel.panel_rect`/`board_visible_rect` name `ScreenFrame` instead.

Guard table (in the same commit): `G17_SOURCE_DIRS` += `res://screen`; `G17_BLOCK_OF_DIR`
`"res://screen": "screen"`; `G17_ALLOW` `"screen": []`, and `"screen"` added to the lists of
`ui`, `scenes/board` and `scenes`. The BoardView rows are deleted.

Why a new block, not ui or scenes/board: `scenes/board` may not name `ui` and `ui` may not name
`scenes/board`; the only shared targets today are sim blocks, and a screen size has no place in
the sim. Risk: a sixth top-level folder for one file; `scripts/test.sh` re-imports on any new
.gd (it walks the project), and export presets include all resources, so neither needs a change
(S2 checks `export_presets.cfg` for an include filter).

## 4. Interaction with LT-135 (merged, `6c15a7b`)

LT-135's registry, as merged: `enum ViewRole {EVENTS=1, FLUSH=2, CLOSE=4, STEPPED=8, TICK=16}`
(game.gd:57), `register_view(view, roles)` (157), `views(role)` returning a copy (166), and all
registrations in `_register_views()` (143-154), called from `_ready` (135) after the side panel
exists. `close_panels()` (308-311) closes every CLOSE view; `open_crew_panel()` (314-318) is
unchanged. What this means for LT-136:

1. Widgets do not register themselves: Game does, in `_register_views`. No ui file names the
   registry, so the context needs no `register_view` member.
2. `GameUiContext.close_views()` forwards to `close_panels()`; `open_crew_view()` to
   `open_crew_panel()`. A later rename touches only `GameUiContext`.
3. LT-136 renames no widget method the registry calls (`on_event`, `flush`, `close`,
   `on_stepped`), and registers nothing new (`UiContext`, `SimReader` are not views).
4. LT-135 changed no `ui/` file and no guard row; §1 holds. LT-136's game.gd edits are `setup`
   (62-82: build `reader` and `ui_context`) and `_ready` (116 `hud.game = self`, 124
   `side_panel.game = self`); no overlap with the registry functions.

## 5. What is left for LT-138

LT-138 was "QUERIES table or read-only query object". The owner chose the object here, so that
choice is made; LT-138 does not become redundant, its scope narrows to the readers LT-136 leaves:

1. **scenes/ readers onto `SimReader`**: `lighting.gd` (`beam_count`, `beam_directions`,
   `flare_burn`), `entity_layer.gd` (`debug_is_fake_id`), `figure_light.gd`/`sanity_fx.gd`
   (`game.sim.config`), and Game's own `sim.*` reads; then `Game.sim` can stop being public.
2. **tools: `SimDriver` delegates its queries to a `SimReader`** (5 of its forwarders overlap the 37:
   `upgrade_branches_of`, `upgrade_target_of`, `lighthouse_upgrade_cost`, `flare_cost_oil`,
   `crew_reserve`; its `light_at`, `light_covers`, `planned_route_cells`, `reserve_*` join the reader too), so one read surface
   serves ui, scenes and tools.
3. **Whether query bodies leave `simulation.gd`** (984 lines): after 1-2 every reader goes
   through `SimReader`, so its methods can own the bodies (the facade keeps commands and
   `step`). This is the "split" Fable M7 sized at ~20 files; LT-136 does none of it.

Owner decides whether LT-138 keeps all three or only 1-2. LT-136 builds `SimReader` with the
ui's 37 queries only; LT-138 adds what scenes/tools need.

## 6. Split?

The owner's answers add two commits to the draft's eleven (C4 ScreenFrame, C5 SimReader) and
remove ~37 abstract declarations from `UiContext`. Net code is about the same as the draft, and
both new commits are small and independent of the widgets. **No split proposed.** If one is
wanted, the natural cut is C1-C5 (preparation, no widget changes; 6 G17 rows) as one task and
C6-C13 (the widget migration) as another.

## 7. Commit order (suite green after each)

Leaves before parents; a widget migrated before its parent gets `game.ui_context` from the
still-unmigrated parent, and the parent's own commit switches that line to `ctx`. `UiContext`
grows per widget commit (only the members that widget uses); `SimReader` lands whole in C5.

| # | commit | needs |
|---|---|---|
| C1 | `refactor: LT-136 cast_of moves to TowerDef.Level` | |
| C2 | `refactor: LT-136 UI number format in ui/text (TowerText.fmt)` | |
| C3 | `refactor: LT-136 sanity rule text out of hud (SanityText)` | C2 |
| C4 | `refactor: LT-136 screen frame out of BoardView (ScreenFrame)` | |
| C5 | `refactor: LT-136 SimReader, the read-only query object in sim/view` | |
| C6 | `refactor: LT-136 UiContext + GameUiContext; SanityBar takes it` | C5 |
| C7 | `refactor: LT-136 MonsterCard takes UiContext` | C6 |
| C8 | `refactor: LT-136 CrewPanel takes UiContext` | C6 |
| C9 | `refactor: LT-136 LighthousePanel takes UiContext` | C2, C6 |
| C10 | `refactor: LT-136 TowerPanel takes UiContext` | C1, C6, **LT-169 merged** |
| C11 | `refactor: LT-136 TowerPicker takes UiContext` | C1, C10 (post_crew_text) |
| C12 | `refactor: LT-136 SidePanel takes UiContext` | C4, C7-C11 |
| C13 | `refactor: LT-136 Hud takes UiContext` | C3, C4, C6, C8, C9 |

13 commits: 8 widget commits (C6-C13), 5 preparatory. LT-169: its description names
`ui/side_panel.gd` for the sell label; the label is in `ui/tower_panel.gd:226` (`_rebuild`,
G_SELL). C10 waits for LT-169's merge; if LT-169 slips, C10 moves after C13 (C11 then changes
`post_crew_text` itself). If LT-169 adds a query the label needs, C5's reader gains it in C10.

## 8. Edit map

`ui/` line numbers are at `6c15a7b` (= `4a5d5a0` for ui/); LT-169 shifts tower_panel, so S2
finds functions by name. "Guard" = delete the named rows from `G17_KNOWN_VIOLATIONS`
(`tests/architecture_guard_test.gd:566-597`).

**C1** change: `sim/defs/tower_def.gd` `Level` (add `cast_kind` after `casts_shadow`, 161-163);
`scenes/board.gd` delete `cast_of` (find by name, ~298-306); `ui/tower_panel.gd` `_rebuild`
178-235 (231); `ui/tower_picker.gd` `_set_hovered` 548-572 (566);
`scenes/board/selection_model.gd` doc line 6; `tests/light_shadow_render_test.gd`
`test_cast_of_names_the_level_flag` 86-90. Guard: tower_panel/`Board`, tower_picker/`Board`.
Read: `tower_def.gd` 150-166; `sim/view/tower_record.gd` `stats` (15).

**C2** change: `ui/text/tower_text.gd` add `fmt` after `num` (32-36); `ui/hud.gd`
`_refresh_flare` 370-404 (380), `regen_parts` 472-488, `sanity_tooltip` 489-516;
`ui/lighthouse_panel.gd` `_refresh_upgrade` 122-141 (134), `_refresh_oil` 142-164 (153).
Guard: hud/`ConfigReader`, lighthouse_panel/`ConfigReader`. Read: `config_reader.gd` 10, 45-47.

**C3** change: new `ui/text/sanity_text.gd`; `ui/hud.gd` delete `hostile_text`..`sanity_tooltip`
440-516, update `_refresh_sanity` 325-342 (330, 333, 335); `tests/reserve_ui_test.gd`
(`Hud.hostile_text` x8, `Hud.recover_text` x4); `tests/sanity_tooltip_test.gd` 72, 87, 91 and its
`Hud.recover_text`/`Hud.regen_parts` calls. Guard: none. Read: hud 440-516.

**C4** change: new `screen/screen_frame.gd`; `scenes/board/board_view.gd` 36-39 (`HUD_H`,
`FOOTER_H` become aliases) and `play_rect` 55-58 (delegates); `ui/hud.gd` `board_rect` 575-577;
`ui/side_panel.gd` `panel_rect` 69-74, `board_visible_rect` 225-230;
`tests/architecture_guard_test.gd` `G17_SOURCE_DIRS` 521, `G17_BLOCK_OF_DIR` 522-533,
`G17_ALLOW` 536-563. Guard: hud/`BoardView`, side_panel/`BoardView`. Read: §3 (screen frame) call sites.

**C5** change: new `sim/view/sim_reader.gd` (37 forwarders + `config`). No caller yet. Read: the
37 signatures in `sim/core/simulation.gd` (by name), `sim/view/sim_driver.gd` 1-40 (house style).

**C6** change: new `ui/ui_context.gd` (snapshot, config, reader); new
`scenes/game_ui_context.gd`; `scenes/game.gd` add `var reader: SimReader` and
`var ui_context: UiContext` near `commands` (28), build both in `setup` 62-82 (reader after the
sim, context last); `ui/hud.gd` `_ready` 158 (`sanity_bar.ctx = game.ui_context`);
`ui/sanity_bar.gd` var 34, `fill_ratio` 64, `cap_ratio` 70, `label_text` 76, `mark_ratios` 87,
`exit_ratio` 99, `_draw` 105-108 (`ctx == null` replaces `game == null or game.sim == null`).
Guard: sanity_bar/`Game`. Read: `game.gd` 13-58, 84-85; `tests/sanity_feedback_test.gd:264`
(a bare `SanityBar.new()` must still construct).

**C7** change: context + `show_enemy`; `ui/monster_card.gd` var 20, `open_for` 55-64, `close`
65-74, `_rebuild` 90-111; `ui/side_panel.gd` `_ready` 124. Guard: monster_card/`Game`.

**C8** change: context + `hire`; `ui/crew_panel.gd` var 29, `_ready` 38-56, `count_text` 96-100
-> `count_text(reader: SimReader, snap: SimSnapshot, kind)`, `_rebuild` 101-120,
`_on_hire_pressed` 121-122; `ui/side_panel.gd` `_ready` 120; `ui/hud.gd` `crew_tooltip` 552-559
-> takes `reader`, its caller `_refresh_crew` 290-295 passes `game.ui_context.reader`;
`tests/crew_ui_test.gd` 78, 108. Guard: crew_panel/`Game`, `Simulation`.

**C9** change: context + `upgrade_lighthouse`, `buy_flare_oil`, `select_cell`, `set_ring`,
`NO_CELL`; `ui/lighthouse_panel.gd` var 27, `_ready` 37-51, `open` 52-58, `close` 59-70,
`_refresh_head` 114-121, `_refresh_upgrade` 122-141, `_refresh_oil` 142-164, `buy_oil_text`
165-172 -> `buy_oil_text(reader)`; `ui/side_panel.gd` `_ready` 116; `ui/hud.gd`
`_refresh_buy_oil` 405-420 (409); `tests/hud_buy_oil_test.gd:141`.
Guard: lighthouse_panel/`Game`, `SelectionModel`, `Simulation`.

**C10** change: context + `upgrade`, `set_target_priority`, `sell`; `ui/tower_panel.gd` var 49
(+ `var scroll: ScrollContainer`), `_ready` 75-128 (119; 125-126 connect `scroll.resized` when
`scroll != null`), `open_for` 129-138, `close` 139-149, `on_event` 156-167, `flush` 168-177,
`_rebuild` 178-235, `_refresh_upgrade` 240-257, `_refresh_table` 258-324 (280-281 read
`scroll`), `_refresh_priority` 325-348, `_on_*_pressed` 349-358; `ui/side_panel.gd` `_ready`
110-112 (`tower_panel.scroll = scroll`, `.ctx = game.ui_context`); `ui/tower_picker.gd`
`post_crew_text` 238-243 -> `post_crew_text(crew: CrewConfig, kind)` and its callers
`tower_panel._rebuild` 196, `side_panel.show_card` 160, `tower_picker._refresh_posts` 502;
`tests/crew_ui_test.gd` 173, 232. Guard: tower_panel/`Game`, `SelectionModel`.
Read: LT-169's diff of `_rebuild` G_SELL.

**C11** change: context + `build`, `deploy`, `show_cell`, `clear_selection`, `set_preview`;
`ui/tower_picker.gd` var 104, `_ready` 130-189, `_layout_rows` 190-215, `_make_posts` 216-237,
`_row` 264-320, `_fit_names` 321-345, `open_for` 346-352, `close` 353-361, `refresh` 376-444,
`crew_price_text` 458-475 -> `crew_price_text(reader, def_id)`, `_from_reserve` 476-485,
`_refresh_posts` 486-512, `_on_tower_pressed` 528-533, `_on_post_pressed` 534-538,
`_set_hovered` 548-572; `ui/side_panel.gd` `_ready` 95; `tests/crew_source_ui_test.gd` 163,
248, 257. Guard: tower_picker/`Game`, `Simulation`.

**C12** change: context + `close_views`, `set_board_visible_rect`; `ui/side_panel.gd` var 23,
`_ready` 76-136 (every child gets `ctx`), `show_card` 137-165, `sync_visible` 216-224, `_input`
234-237; `scenes/game.gd` `_ready` 124. Guard: side_panel/`Game`. Read: `game.gd`
`close_panels` 308-311, `_register_views` 143-154 (reads `side_panel.picker` etc. after
`add_child`, unchanged).

**C13** change: context + session members, `open_crew_view`, `call_wave`, `sell_relics`,
`buy_sanity`, `fire_flare`; `ui/hud.gd` var 12, `_ready` 89-223 (158 -> `ctx`), `on_stepped`
248-254, `_refresh_purse` 276, `_refresh_relics` 281, `_refresh_crew` 290, `_refresh_hp` 296,
`_refresh_phase` 304, `_refresh_speed` 317, `_refresh_sanity` 325, `_refresh_buyout` 353,
`_refresh_flare` 370, `_refresh_buy_oil` 405, `_flare_key` 426, `refresh_readouts` 433,
`relics_text`/`crew_text`/`crew_tooltip`/`relics_tooltip` 535-568 -> take `reader` (+ snapshot
where they read it); `scenes/game.gd` `_ready` 116. Guard: hud/`Game`, `Simulation`.
Read: `Game.toggle_speed`/`toggle_pause` 250-260.

After C13: no G17 row names a `ui/` file; `grep -nE "\bgame\b" ui/` finds only comments.

## 9. What the tests slice must pin

Eight behaviours, one control each (revert the code, never the test):

1. **The context follows the live snapshot**: after a step (or `GameFixture.sync`),
   `ui_context.snapshot` is the object `game.snapshot` holds. Control: cache the snapshot in
   `GameUiContext._init`.
2. **No ui/ handle on Game**: a text guard over `ui/` denies `var game\b` and `\bgame\.` on code
   lines (G17 sees only class names), with a planted positive and a comment negative.
   Control: put `var game` back into one widget.
3. **`cast_kind`** names light / shadow / none for searchlight / elder_sign / rifleman, and the
   picker's hover preview carries it. Control: swap the two returns.
4. **`TowerText.fmt` equals the parser's formatter** over 3.0, 2.5, 0.125, -0.0, 1e20, INF.
   Control: make `fmt` call `TowerText.num` (0.125 -> "0.13").
5. **Speed signal re-emitted**: `game.toggle_speed()` updates `Hud.speed_button.text`.
   Control: drop the `speed_changed` connect in `GameUiContext._init`.
6. **SimReader is read-only and complete**: its script method list equals the pinned 37 query
   names plus `_init`/the `config` getter, each body is the one-line forward to the same-named
   facade method, and each answer equals the facade's on a running game (a table over all 37
   with fixture args). Control: add `func issue(name, args)` to `SimReader`.
7. **One screen frame**: `BoardView.play_rect() == ScreenFrame.play_rect()`, `BoardView.HUD_H ==
   ScreenFrame.HUD_H`, `Hud.board_rect()` and `SidePanel.panel_rect().position.y` follow
   `ScreenFrame`. Control: give `BoardView.HUD_H` its own literal 50.0.
8. **Tower table width follows the side panel's scroll** after the wiring moves to SidePanel
   (LT-78 §3 row 38). Control: remove `tower_panel.scroll = scroll`.

Also asserted without a control (existing suites cover the behaviour): `UiContext.NO_CELL ==
SelectionModel.NONE`; Esc closes the open view through `close_views`. Suites whose call sites
change but whose assertions must not: `crew_ui_test`, `crew_source_ui_test`,
`hud_buy_oil_test`, `reserve_ui_test`, `sanity_tooltip_test`, `overlay_panel_test`,
`monster_card_test`, `view_registry_test`, `architecture_guard_test` (rows shrink, table grows
by the `screen` block). No timers or threads are added.

## 10. Side findings

- LT-169's description names `ui/side_panel.gd` for the sell label; it is in
  `ui/tower_panel.gd:226`.
- `docs/design/` has no copy of the 2026-11-27 review (Opus M8 / Fable M6); its findings exist
  only as G17 row comments and tracker task texts.
