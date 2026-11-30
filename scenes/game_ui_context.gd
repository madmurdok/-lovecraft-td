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
