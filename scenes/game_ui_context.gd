class_name GameUiContext
extends UiContext
## LT-136 (§2.1): the UiContext of a running Game. Each member forwards to the Game in one
## line; the Game builds it at the end of setup() and hands it to its widgets.

var game: Game


func _init(p_game: Game) -> void:
	super(p_game.reader)
	game = p_game
	game.speed_changed.connect(speed_changed.emit)


func _get_snapshot() -> SimSnapshot:
	return game.snapshot


func show_enemy(id: int) -> void:
	game.selection.show_enemy(id)


func hire(kind: String) -> SimCommand.CommandResult:
	return game.commands.hire(kind)


func upgrade_lighthouse() -> SimCommand.CommandResult:
	return game.commands.upgrade_lighthouse()


func buy_flare_oil() -> SimCommand.CommandResult:
	return game.commands.buy_flare_oil()


func select_cell(cell: Vector2i) -> void:
	game.selection.set_cell(cell)


func set_ring(range_cells: float, cast: String) -> void:
	game.selection.set_ring(range_cells, cast)


func sell(tower_id: int) -> SimCommand.CommandResult:
	return game.commands.sell(tower_id)


func upgrade(tower_id: int, branch := "") -> SimCommand.CommandResult:
	return game.commands.upgrade(tower_id, branch)


func set_target_priority(tower_id: int, mode: String) -> SimCommand.CommandResult:
	return game.commands.set_target_priority(tower_id, mode)


func build(def_id: String, cell: Vector2i) -> SimCommand.CommandResult:
	return game.commands.build(def_id, cell)


func deploy(kind: String, cell: Vector2i) -> SimCommand.CommandResult:
	return game.commands.deploy(kind, cell)


func build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	return game.commands.build_barricade(cell)


func repair_barricade(id: int) -> SimCommand.CommandResult:
	return game.commands.repair_barricade(id)


func remove_barricade(id: int) -> SimCommand.CommandResult:
	return game.commands.remove_barricade(id)


func set_preview(range_cells: float, glyph: String, cast: String) -> void:
	game.selection.set_preview(range_cells, glyph, cast)


func show_cell(cell: Vector2i) -> void:
	game.selection.show_cell(cell)


func clear_selection() -> void:
	game.selection.clear()


func close_views() -> void:
	game.close_panels()


func set_board_visible_rect(r: Rect2) -> void:
	if game.board != null:
		game.board.camera.set_visible_rect(r)


func show_front() -> void:
	if game.board != null:
		game.board.follow_front(true)


func front_side() -> int:
	if game.snapshot == null or game.reader == null:
		return 0
	return FrontView.active_side(game.snapshot, game.reader.config.waves)


func call_wave() -> SimCommand.CommandResult:
	return game.commands.call_wave()


func sell_relics() -> SimCommand.CommandResult:
	return game.commands.sell_relics()


func buy_sanity() -> SimCommand.CommandResult:
	return game.commands.buy_sanity()


func fire_flare() -> SimCommand.CommandResult:
	return game.commands.fire_flare()


func open_crew_view() -> void:
	game.open_crew_panel()


func open_base(at_people := false) -> void:
	game.open_base(at_people)


func close_base() -> void:
	game.close_base()


func base_open() -> bool:
	return game.base_open()


func build_room(id: String, slot: String) -> SimCommand.CommandResult:
	return game.commands.build_room(id, slot)


func sell_room(id: String) -> SimCommand.CommandResult:
	return game.commands.sell_room(id)


func toggle_speed() -> void:
	game.toggle_speed()


func toggle_pause() -> void:
	game.toggle_pause()


func chosen_speed() -> int:
	return game.chosen_speed


func is_paused() -> bool:
	return game.paused


func is_sandbox() -> bool:
	return game.sandbox


func has_frame_stats() -> bool:
	return game.frame_stats != null


func frame_stats_text() -> String:
	return game.frame_stats.text() if game.frame_stats != null else ""


func ui_jitter_material() -> ShaderMaterial:
	return game.sanity_fx.ui_jitter_material if game.sanity_fx != null else null
