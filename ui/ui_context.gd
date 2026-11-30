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


func _init(p_reader: SimReader) -> void:
	reader = p_reader


@abstract func _get_snapshot() -> SimSnapshot


# Selection (owner Q1: forwarders onto the board's SelectionModel, which stays in scenes/).
## The monster view's enemy (0: none).
@abstract func show_enemy(id: int) -> void


# Commands (same arguments and results as GameCommands).
@abstract func hire(kind: String) -> SimCommand.CommandResult
