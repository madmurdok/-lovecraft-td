@abstract
class_name UiContext
extends RefCounted
## LT-136 (§2.3): the narrow handle every ui/ widget holds instead of `game: Game`. Declared
## here, implemented in scenes/ (GameUiContext), so ui/ names no scenes/ class. It names only
## classes ui may name: the config, the snapshot, the read-only SimReader and the command
## result. Sim answers come through `reader`; the context adds only what needs the Game:
## commands, selection, views and session. Widgets get it before they enter the tree.

## The live read model. Read through this getter on every access, never cached: the Game
## replaces the object on refresh_snapshot (GameFixture.sync in tests).
var snapshot: SimSnapshot:
	get:
		return _get_snapshot()
## The shared immutable config the sim was built with.
var config: GameConfig:
	get:
		return reader.config
## The read-only query object on the running sim (sim/view).
var reader: SimReader

## The chosen speed or the pause changed (re-emits Game.speed_changed).
signal speed_changed


func _init(p_reader: SimReader) -> void:
	reader = p_reader


@abstract func _get_snapshot() -> SimSnapshot


# Selection (owner Q1: forwarders onto the board's SelectionModel, which stays in scenes/).
## No selected cell; equals SelectionModel.NONE.
const NO_CELL := Vector2i(-1, -1)

## Selects `cell` (ring and preview cleared).
@abstract func select_cell(cell: Vector2i) -> void
## The selected cell's range ring and its light / shadow cast ("" for none).
@abstract func set_ring(range_cells: float, cast: String) -> void
## The build list's hover preview at the shown cell: range ring, glyph and cast.
@abstract func set_preview(range_cells: float, glyph: String, cast: String) -> void
## Shows `cell` (the build list's target) without a ring.
@abstract func show_cell(cell: Vector2i) -> void
## No selection at all.
@abstract func clear_selection() -> void
## The monster view's enemy (0: none).
@abstract func show_enemy(id: int) -> void


# Commands (same arguments and results as GameCommands).
@abstract func build(def_id: String, cell: Vector2i) -> SimCommand.CommandResult
@abstract func deploy(kind: String, cell: Vector2i) -> SimCommand.CommandResult
@abstract func sell(tower_id: int) -> SimCommand.CommandResult
@abstract func upgrade(tower_id: int, branch := "") -> SimCommand.CommandResult
@abstract func set_target_priority(tower_id: int, mode: String) -> SimCommand.CommandResult
@abstract func hire(kind: String) -> SimCommand.CommandResult
@abstract func call_wave() -> SimCommand.CommandResult
@abstract func sell_relics() -> SimCommand.CommandResult
@abstract func buy_sanity() -> SimCommand.CommandResult
@abstract func fire_flare() -> SimCommand.CommandResult
@abstract func upgrade_lighthouse() -> SimCommand.CommandResult
@abstract func buy_flare_oil() -> SimCommand.CommandResult
@abstract func build_barricade(cell: Vector2i) -> SimCommand.CommandResult  ## LT-177
@abstract func repair_barricade(id: int) -> SimCommand.CommandResult  ## LT-177
@abstract func remove_barricade(id: int) -> SimCommand.CommandResult  ## LT-177
## LT-223; LT-290: `slot` a rooms.json slot id, "" = the first free slot that takes the room
@abstract func build_room(id: String, slot: String) -> SimCommand.CommandResult
@abstract func sell_room(id: String) -> SimCommand.CommandResult  ## LT-223


# Views (LT-135's registry stays on the Game; widgets never register themselves).
## Closes every side panel view (Esc).
@abstract func close_views() -> void
## The board's visible rect (the camera eases its pan to the clamp); no-op without a board.
@abstract func set_board_visible_rect(r: Rect2) -> void
## LT-194 §3: eases the board back to the active front at zoom 1, even when the side did not
## change (the HUD's front button); no-op without a board.
@abstract func show_front() -> void
## LT-194 §1: the active front (-1 land, 1 sea, 0 one-front or no sim), the one rule
## FrontView.active_side keeps (ui/ may not name FrontView, G17).
@abstract func front_side() -> int
## The crew view replaces whatever the side panel shows (the HUD's crew button).
@abstract func open_crew_view() -> void
## LT-223: opens the base screen over the board (by day, rooms on, no outcome; else no-op).
## `at_people` is the crew button's entry (the People section).
@abstract func open_base(at_people := false) -> void
## LT-223: closes the base screen; the board shows again.
@abstract func close_base() -> void
## LT-223: whether the base screen is shown.
@abstract func base_open() -> bool


# Session (the run's speed, pause and debug state; the HUD only).
@abstract func toggle_speed() -> void
@abstract func toggle_pause() -> void
## x1 / x2.
@abstract func chosen_speed() -> int
@abstract func is_paused() -> bool
@abstract func is_sandbox() -> bool
## LT-38: frame stats are on (`--frame-stats` in a debug build).
@abstract func has_frame_stats() -> bool
## The frame stats readout; "" while they are off.
@abstract func frame_stats_text() -> String
## LT-14: the Whispers UI jitter material; null without the screen fx.
@abstract func ui_jitter_material() -> ShaderMaterial
