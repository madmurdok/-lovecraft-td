class_name GameUiContext
extends UiContext
## LT-136 (§2.1): the UiContext of a running Game. Each member forwards to the Game in one
## line; the Game builds it at the end of setup() and hands it to its widgets.

var game: Game


func _init(p_game: Game) -> void:
	super(p_game.reader)
	game = p_game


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
