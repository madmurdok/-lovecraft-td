# LT-136: ui/ takes a narrow UiContext instead of Game

Source: architecture review 2026-11-27, Opus M8 / Fable M6 (the review text is not in the repo;
its findings survive as the `G17_KNOWN_VIOLATIONS` rows of `tests/architecture_guard_test.gd:566-597`
and the LT-136 task text). Base: `release-0.18.0` (`4a5d5a0`). Design slice S1, docs only.

Goal: every `ui/` widget holds a `UiContext` (declared in `ui/`, implemented in `scenes/`)
instead of `game: Game`; `Board.cast_of` moves to the def; `ConfigReader.fmt` leaves `ui/`;
the sanity rule text leaves `hud.gd`. Strings, layout and behaviour stay byte-identical; golden
(sim-only) is untouched. Result: these G17 rows are deleted (18 of the 20 `ui/` rows):

| row (file, class) | removed by commit |
|---|---|
| tower_panel, tower_picker / `Board` | C1 |
| hud, lighthouse_panel / `ConfigReader` | C2 |
| sanity_bar / `Game` | C4 |
| monster_card / `Game` | C5 |
| crew_panel / `Game`, `Simulation` | C6 |
| lighthouse_panel / `Game`, `SelectionModel`, `Simulation` | C7 |
| tower_panel / `Game`, `SelectionModel` | C8 |
| tower_picker / `Game`, `Simulation` | C9 |
| side_panel / `Game` | C10 |
| hud / `Game`, `Simulation` | C11 |
| hud, side_panel / `BoardView` | **stay** (owner Q2) |

The guard's stale check makes this self-enforcing: a commit that fixes an edge must delete its
row, or the suite fails.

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

## 2. UiContext

### 2.1 Shape: an abstract class in ui/, implemented in scenes/

`ui/ui_context.gd`, `@abstract class_name UiContext extends RefCounted` (Godot 4.7; `@abstract`
is already used by `sim/grid/grid_topology.gd`). It names only classes `ui` may name today
(sim root, sim/api, sim/defs, sim/view): `GameConfig`, `SimSnapshot`, `TowerDef`,
`SimCommand`. `scenes/game_ui_context.gd`, `class_name GameUiContext extends UiContext`, holds
`game: Game` and forwards each method in one line. Game builds it at the end of `setup()`
(`ui_context = GameUiContext.new(self)`); widgets get it before they enter the tree, as they
get `game` now.

This is the inversion the task asks for: ui declares what it needs, scenes supply it. It keeps
the sim side unchanged, so LT-138 (read surface: QUERIES table vs query object, "decide after
UI-context task") stays free: whatever LT-138 picks, only `GameUiContext`'s bodies change.

Why not the alternatives (owner Q3):
- *UiContext holds a sim/view read object* (`SimDriver` or a new `SimQueries`): one declaration
  per query instead of two, but it is LT-138's decision taken early, and `SimDriver` also steps
  and issues.
- *Callable fields* (`ctx.can_build.call(...)`): no types on returns, no parse-time check.
- *Untyped `var sim`*: hides the edge from G17 instead of removing it.

### 2.2 Fields and methods

The context's contents grow per commit (§4): each widget commit adds the members that widget
uses and no others. Final surface:

| group | member | type | source in GameUiContext | used by |
|---|---|---|---|---|
| snapshot | `snapshot` (property, getter `_get_snapshot()`) | `SimSnapshot` | `game.snapshot` read on every access | all but end screen |
| config | `config` | `GameConfig` | `game.sim.config`, set in `_init` (immutable after setup) | all |
| queries: sanity | `exit_target()` | `float` | `sim.exit_target()` | sanity_bar, hud |
| | `recover_applies()`, `recover_rule()`, `buyout_applies()` | `bool` | sim | sanity_bar, hud |
| | `can_buy_sanity()` | `SimCommand.CommandResult` | sim | hud |
| queries: day | `can_call_wave()` | `CommandResult` | sim | hud |
| | `early_night_luck()` | `float` | sim | hud |
| queries: relics | `relics_value()`, `relic_price(kind: String)` | `int` | sim | hud |
| | `can_sell_relics()` | `CommandResult` | sim | hud |
| queries: lighthouse | `beam_count()`, `lighthouse_upgrade_cost()`, `oil_cap()`, `flare_cost_oil()`, `oil_for_flare()` | `int` | sim | lighthouse, hud |
| | `flare_seconds()` | `float` | sim | lighthouse, hud |
| | `can_upgrade_lighthouse()`, `can_buy_oil()`, `can_fire_flare()` | `CommandResult` | sim | lighthouse, hud |
| queries: crew | `crew_reserve()` | `Dictionary` | sim | crew, picker, hud |
| | `crew_need(def_id)`, `frame_price(def_id)` | `int` | sim | picker |
| | `can_hire(kind)`, `can_deploy(kind, cell)` | `CommandResult` | sim | crew, picker |
| | `post_def(kind)` | `TowerDef` | sim | picker, side_panel |
| queries: build | `can_build(def_id, cell)` | `CommandResult` | sim | picker |
| | `build_price(def_id)` | `int` | sim | picker |
| | `would_drive_mad_build(def_id)` | `bool` | sim | picker |
| queries: tower | `upgrade_branches_of(id)` | `PackedStringArray` | sim | tower_panel |
| | `upgrade_target_of(id, branch := "")` | `TowerDef.Level` | sim | tower_panel |
| | `can_upgrade(id, branch := "")`, `can_sell_tower(id)`, `can_set_target_priority(id, mode)` | `CommandResult` | sim | tower_panel |
| | `would_drive_mad_upgrade(id, branch := "")`, `has_targeting_of(id)` | `bool` | sim | tower_panel |
| | `sell_refund_of(id)` | `int` | sim (LT-169 may change its body, not its signature) | tower_panel |
| | `tower_mults(id)` | `Dictionary` | sim | tower_panel |
| commands | `build`, `deploy`, `sell`, `upgrade`, `set_target_priority`, `call_wave`, `sell_relics`, `buy_sanity`, `upgrade_lighthouse`, `buy_flare_oil`, `fire_flare`, `hire` (same args as `GameCommands`) | `CommandResult` | `game.commands.<same>` | panels, hud |
| selection | `const NO_CELL := Vector2i(-1, -1)` | | equals `SelectionModel.NONE` (pinned) | lighthouse, tower_panel |
| | `select_cell(cell)`, `set_ring(range, cast)`, `set_preview(range, glyph, cast)`, `show_cell(cell)`, `show_enemy(id)`, `clear_selection()` | `void` | `game.selection.set_cell / set_ring / set_preview / show_cell / show_enemy / clear` | panels |
| views | `close_views()` | `void` | `game.close_panels()` (or LT-135's equivalent) | side_panel |
| | `open_crew_view()` | `void` | `game.open_crew_panel()` | hud |
| | `set_board_visible_rect(r: Rect2)` | `void` | `game.board.camera.set_visible_rect(r)`, no-op while `game.board == null` | side_panel |
| session | `signal speed_changed` | | re-emitted: `game.speed_changed.connect(speed_changed.emit)` in `_init` | hud |
| | `toggle_speed()`, `toggle_pause()` | `void` | game | hud |
| | `chosen_speed()` | `int` | `game.chosen_speed` | hud |
| | `is_paused()`, `is_sandbox()` | `bool` | `game.paused`, `game.sandbox` | hud |
| | `frame_stats_text()` | `String` | `game.frame_stats.text()`, `""` when null | hud |
| | `has_frame_stats()` | `bool` | `game.frame_stats != null` | hud |
| | `ui_jitter_material()` | `ShaderMaterial` | `game.sanity_fx.ui_jitter_material`, null when no fx | hud |

Notes:
- `snapshot` must be read through the getter, never cached: `Game.refresh_snapshot()` replaces
  the object (`sim.snapshot(prev)` returns a new `SimSnapshot`), and tests call it through
  `GameFixture.sync`.
- `ui_jitter_material()` is read in `Hud._ready`; `sanity_fx` is built before the HUD in
  `Game._ready` (game.gd:93-96 vs 107), so it is set by then.
- Commands as Callables (`_button(bar, "CallWaveButton", ctx.call_wave)`) work as now: the
  Game holds the only strong reference to the context, and it outlives its widgets.
- Not in the context: widget-to-widget wiring. `TowerPanel` reads `game.side_panel.scroll`
  today; after C8 `SidePanel` sets `tower_panel.scroll = scroll` before `add_child` (ui -> ui).
- Not in the context: events. Game (or LT-135's registry) keeps calling `on_event`/`flush`/
  `close`/`on_stepped` on the widgets; the context is the widgets' outbound handle only.
- The size (~66 abstract members, each forwarded once) is the price of typing and of leaving
  LT-138 open. A single `issue(name, args)` would cut the 12 commands to 2 (`issue` plus the
  composite `buy_flare_oil`), at the cost of string names at call sites; not proposed.

## 3. cast_of, fmt and the hud rule text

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
`relics_tooltip`) are presentation, not rules; they stay in `hud.gd` and take `ctx: UiContext`
in C11.

## 4. Interaction with LT-135 (view/event-sink registry)

LT-135 runs its code first and replaces the hand-kept lists of `scenes/game.gd`
(`_consume_events` 238-271, `_flush_ui` 274-281, `close_panels` 284-290; the panel aliases in
`_ready` 118-122 may change too). LT-136 assumes:

1. **Registration is done in scenes/, not by widgets calling Game.** If LT-135 makes widgets
   register themselves, the registry handle must be a ui-side type or reach them through the
   context (`ctx.register_view(self)`); a new `game.` call in `ui/` would undo this task.
2. **Game keeps public entry points for "close every view" and "open the crew view"** (today
   `close_panels()`, `open_crew_panel()`). `GameUiContext.close_views()` / `open_crew_view()`
   forward to whatever LT-135 names them; nothing in `ui/` changes if they are renamed.
3. **The registry calls the widget methods that exist now** (`on_event`, `flush`, `close`,
   `on_stepped`); LT-136 renames none of them.
4. **Overlap in game.gd:** LT-136 touches only `setup` (55-75: build `ui_context`) and `_ready`
   (107-117: `hud.game = self` / `side_panel.game = self` become `.ctx = ui_context`). S2 rebases
   on the merged LT-135 first and re-runs the §1 grep; any new `game.` use in `ui/` gets a
   context member in the commit of its widget.

## 5. Commit order (suite green after each)

Leaves before parents; a widget migrated before its parent gets `game.ui_context` from the
still-unmigrated parent, and the parent's own commit switches that line to `ctx`. Each commit
adds to `UiContext`/`GameUiContext` only what its widget uses and deletes its G17 rows.

| # | commit | needs |
|---|---|---|
| C1 | `refactor: LT-136 cast_of moves to TowerDef.Level` | |
| C2 | `refactor: LT-136 UI number format in ui/text (TowerText.fmt)` | |
| C3 | `refactor: LT-136 sanity rule text out of hud (SanityText)` | C2 |
| C4 | `refactor: LT-136 UiContext + GameUiContext; SanityBar takes it` | |
| C5 | `refactor: LT-136 MonsterCard takes UiContext` | C4 |
| C6 | `refactor: LT-136 CrewPanel takes UiContext` | C4 |
| C7 | `refactor: LT-136 LighthousePanel takes UiContext` | C4 |
| C8 | `refactor: LT-136 TowerPanel takes UiContext` | C1, C4, **LT-169 merged** |
| C9 | `refactor: LT-136 TowerPicker takes UiContext` | C1, C8 (post_crew_text) |
| C10 | `refactor: LT-136 SidePanel takes UiContext` | C5-C9 |
| C11 | `refactor: LT-136 Hud takes UiContext` | C3, C4, C6, C7 |

Eight widget commits (C4-C11) plus three preparatory ones. LT-169: the task text says its sell
label is in `ui/side_panel.gd`; it is in `ui/tower_panel.gd:226` (`_rebuild`, G_SELL). C8 waits
for LT-169's merge; if LT-169 slips, C8 moves after C11 (C9 then changes `post_crew_text` itself).

## 6. Edit map

Line numbers are at `4a5d5a0`; LT-135/LT-169 shift them, so S2 finds functions by name.
"Guard" = delete the named rows from `G17_KNOWN_VIOLATIONS` (`tests/architecture_guard_test.gd`).

**C1** change: `sim/defs/tower_def.gd` `Level` (add `cast_kind` after `casts_shadow`, 161-163);
`scenes/board.gd` delete `cast_of` 298-306; `ui/tower_panel.gd` `_rebuild` 178-235 (line 231);
`ui/tower_picker.gd` `_set_hovered` 548-572 (line 566); `scenes/board/selection_model.gd` doc
line 6 (`Board.cast_of` -> `TowerDef.Level.cast_kind`); `tests/light_shadow_render_test.gd`
`test_cast_of_names_the_level_flag` 86-90. Guard: tower_panel/`Board`, tower_picker/`Board`.
Read: `tower_def.gd` 150-166; `sim/view/tower_record.gd` `stats` (15).

**C2** change: `ui/text/tower_text.gd` add `fmt` after `num` (32-36); `ui/hud.gd`
`_refresh_flare` 370-404 (380), `regen_parts` 472-488, `sanity_tooltip` 489-516;
`ui/lighthouse_panel.gd` `_refresh_upgrade` 122-141 (134), `_refresh_oil` 142-164 (153).
Guard: hud/`ConfigReader`, lighthouse_panel/`ConfigReader`. Read: `config_reader.gd` 10, 45-47.

**C3** change: new `ui/text/sanity_text.gd`; `ui/hud.gd` delete `hostile_text`..`sanity_tooltip`
440-516, update `_refresh_sanity` 325-342 (330, 333, 335) to `SanityText.*`;
`tests/reserve_ui_test.gd` (`Hud.hostile_text` x8, `Hud.recover_text` x4);
`tests/sanity_tooltip_test.gd` 72, 87, 91 and its `Hud.recover_text`/`Hud.regen_parts` calls.
Guard: none (hud keeps `Simulation` until C11). Read: hud 440-516.

**C4** change: new `ui/ui_context.gd` (snapshot, config, `exit_target`, `recover_applies`);
new `scenes/game_ui_context.gd`; `scenes/game.gd` add `var ui_context: UiContext` near
`commands` (28) and build it at the end of `setup` 55-75; `ui/hud.gd` `_ready` line 158
(`sanity_bar.ctx = game.ui_context`); `ui/sanity_bar.gd` var 34 and `fill_ratio` 64,
`cap_ratio` 70, `label_text` 76, `mark_ratios` 87, `exit_ratio` 99, `_draw` 105-108.
Guard: sanity_bar/`Game`. Read: `game.gd` 13-51, 77-79 (`refresh_snapshot`);
`tests/sanity_feedback_test.gd:264` (a bare `SanityBar.new()`, no context: must still construct).

**C5** change: context + `show_enemy`; `ui/monster_card.gd` var 20, `open_for` 55-64, `close`
65-74, `_rebuild` 90-111; `ui/side_panel.gd` `_ready` line 124. Guard: monster_card/`Game`.

**C6** change: context + `crew_reserve`, `can_hire`, `hire`; `ui/crew_panel.gd` var 29,
`_ready` 38-56, `count_text` 96-100 -> `count_text(ctx: UiContext, kind)`, `_rebuild` 101-120,
`_on_hire_pressed` 121-122; `ui/side_panel.gd` `_ready` line 120; `ui/hud.gd` `crew_tooltip`
552-559 -> `crew_tooltip(ctx)` and its caller `_refresh_crew` 290-295 (passes
`game.ui_context`); `tests/crew_ui_test.gd` 78, 108. Guard: crew_panel/`Game`, `Simulation`.
Read: `on_duty` 87-95.

**C7** change: context + lighthouse queries, `upgrade_lighthouse`, `buy_flare_oil`,
`select_cell`, `set_ring`, `NO_CELL`; `ui/lighthouse_panel.gd` var 27, `_ready` 37-51, `open`
52-58, `close` 59-70, `_refresh_head` 114-121, `_refresh_upgrade` 122-141, `_refresh_oil`
142-164, `buy_oil_text` 165-172 -> `buy_oil_text(ctx)`; `ui/side_panel.gd` `_ready` line 116;
`ui/hud.gd` `_refresh_buy_oil` 405-420 (409: `game.ui_context`); `tests/hud_buy_oil_test.gd:141`.
Guard: lighthouse_panel/`Game`, `SelectionModel`, `Simulation`.

**C8** change: context + tower queries, `upgrade`, `set_target_priority`, `sell`;
`ui/tower_panel.gd` var 49 (+ `var scroll: ScrollContainer`), `_ready` 75-128 (119, 125-126:
connect `scroll.resized` when `scroll != null`), `open_for` 129-138, `close` 139-149,
`on_event` 156-167, `flush` 168-177, `_rebuild` 178-235, `_refresh_upgrade` 240-257,
`_refresh_table` 258-324 (280-281 read `scroll`), `_refresh_priority` 325-348, the three
`_on_*_pressed` 349-358; `ui/side_panel.gd` `_ready` 110-112 (`tower_panel.scroll = scroll`,
`tower_panel.ctx = game.ui_context`); `ui/tower_picker.gd` `post_crew_text` 238-243 ->
`post_crew_text(crew: CrewConfig, kind)` and its callers `tower_panel._rebuild` 196,
`side_panel.show_card` 160, `tower_picker._refresh_posts` 502;
`tests/crew_ui_test.gd` 173, 232. Guard: tower_panel/`Game`, `SelectionModel`. Read: LT-169's
diff of `_rebuild` G_SELL.

**C9** change: context + build/crew queries, `post_def`, `build`, `deploy`, `show_cell`,
`clear_selection`, `set_preview`; `ui/tower_picker.gd` var 104, `_ready` 130-189,
`_layout_rows` 190-215, `_make_posts` 216-237, `_row` 264-320, `_fit_names` 321-345,
`open_for` 346-352, `close` 353-361, `refresh` 376-444, `crew_price_text` 458-475 ->
`crew_price_text(ctx, def_id)`, `_from_reserve` 476-485, `_refresh_posts` 486-512,
`_on_tower_pressed` 528-533, `_on_post_pressed` 534-538, `_set_hovered` 548-572;
`ui/side_panel.gd` `_ready` line 95; `tests/crew_source_ui_test.gd` 163, 248, 257.
Guard: tower_picker/`Game`, `Simulation`.

**C10** change: context + `close_views`, `set_board_visible_rect`; `ui/side_panel.gd` var 23,
`_ready` 76-136 (every child gets `ctx`), `show_card` 137-165, `sync_visible` 216-224,
`_input` 234-237; `scenes/game.gd` `_ready` line 117. Guard: side_panel/`Game`.
Read: `game.gd` `close_panels` (or LT-135's), `_add_board_3d` 136-154 (board exists before the
side panel's `_ready`).

**C11** change: context + session members, remaining hud queries, `open_crew_view`,
`call_wave`, `sell_relics`, `buy_sanity`, `fire_flare`; `ui/hud.gd` var 12, `_ready` 89-223
(158 -> `ctx`), `on_stepped` 248-254, `_refresh_purse` 276, `_refresh_relics` 281,
`_refresh_crew` 290, `_refresh_hp` 296, `_refresh_phase` 304, `_refresh_speed` 317,
`_refresh_sanity` 325, `_refresh_buyout` 353, `_refresh_flare` 370, `_refresh_buy_oil` 405,
`_flare_key` 426, `refresh_readouts` 433, `relics_text`/`crew_text`/`crew_tooltip`/
`relics_tooltip` 535-568 -> take `ctx`; `scenes/game.gd` `_ready` line 109.
Guard: hud/`Game`, `Simulation`. Read: `Game.toggle_speed`/`toggle_pause` 212-226.

After C11: `grep -nE "\bgame\b" ui/` finds only comments; `Game` names nothing in `ui/` and
`scenes/game.gd` keeps `hud`, `side_panel` and the panel aliases for tests.

## 7. What the tests slice must pin

Behaviours (each with one control that reverts the code, not the test):

1. **The context follows the live snapshot**: after a step (or `GameFixture.sync`),
   `ui_context.snapshot` is the object `game.snapshot` holds. Control: cache the snapshot in
   `GameUiContext._init`.
2. **No ui/ handle on Game**: a text guard over `ui/` denies `var game\b` and `\bgame\.` on code
   lines (G17 sees only class names, so an untyped `var game` would escape it), with a planted
   positive and a comment negative. Control: put `var game` back into one widget.
3. **`cast_kind`** names light / shadow / none for searchlight / elder_sign / rifleman, and the
   picker's hover preview and the tower panel's ring carry it (existing light/shadow tests
   retargeted). Control: swap the two returns.
4. **`TowerText.fmt` equals the parser's formatter** over 3.0, 2.5, 0.125, -0.0, 1e20, INF.
   Control: make `fmt` call `TowerText.num` (0.125 -> "0.13").
5. **Speed signal re-emitted**: `game.toggle_speed()` updates `Hud.speed_button.text` without a
   direct Game connection. Control: drop the `speed_changed` connect in `GameUiContext._init`.
6. **Selection through the context**: closing the tower and lighthouse views resets
   `game.selection.cell` to `SelectionModel.NONE` and the ring to 0; `UiContext.NO_CELL ==
   SelectionModel.NONE`. Control: `NO_CELL := Vector2i(0, 0)`.
7. **Tower table width follows the side panel's scroll** after the wiring moves to SidePanel
   (LT-78 §3 row 38). Control: remove `tower_panel.scroll = scroll`.
8. **Esc and the board camera through the context**: Esc with an open view closes it; a view
   opening at night changes the camera's visible rect. Control: make `close_views()` a no-op.

Existing suites that must stay green unchanged in assertions (only call sites change):
`crew_ui_test`, `crew_source_ui_test`, `hud_buy_oil_test`, `reserve_ui_test`,
`sanity_tooltip_test`, `overlay_panel_test`, `monster_card_test`, `architecture_guard_test`
(its rows shrink). No timers or threads are added, so no 5x repeat rule applies beyond the
existing suites.

## 8. Owner questions

- **Q1 Selection.** (a) *Forwarding methods on UiContext, SelectionModel stays in scenes/board
  (Recommended)*: no allow-table change; risk: a new SelectionModel method needs a forwarder.
  (b) *Move SelectionModel to `ui/model/` and allow `scenes/board -> ui/model`*: ui holds the
  model itself; risk: a new presentation-internal edge, G7's home path moves.
- **Q2 BoardView rows (hud, side_panel).** (a) *Keep them out of LT-136, follow-up task for a
  screen-frame module both blocks may name (Recommended)*: the uses are static frame constants
  (`HUD_H`, `play_rect`), and `SidePanel.panel_rect()` is a static used by ~20 test sites, so a
  context member cannot replace it; risk: 2 ui rows remain. (b) *Add `play_rect`/`hud_h` to the
  context*: removes the rows; risk: `panel_rect` and `Hud.overlay_left` stop being static and
  every test call site changes.
- **Q3 Query shape.** (a) *Abstract UiContext with per-query forwarders in scenes/ (Recommended)*:
  typed, leaves LT-138 open; risk: ~66 members declared twice. (b) *Context holds a sim/view read
  object*: one declaration each; risk: decides LT-138 in advance.

## 9. Side findings

- LT-169's description names `ui/side_panel.gd` for the sell label; the label is in
  `ui/tower_panel.gd:226`.
- `docs/design/` has no copy of the 2026-11-27 review (Opus M8 / Fable M6); its findings exist
  only as G17 row comments and tracker task texts.
