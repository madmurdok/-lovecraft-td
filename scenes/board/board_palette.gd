class_name BoardPalette
extends RefCounted
## LT-151: board colours named by both the Board (block scenes) and the board layers (block
## scenes/board). One source of truth under scenes/board, the block both may name (G17).
## Static, never instanced.

const COLOR_WATER := Color(0.12, 0.20, 0.32)
## The leak red: FxLayer's leak flash and OverlayLayer's dead zone (LT-137: was Board.COLOR_LEAK).
const COLOR_LEAK := Color(1, 0.1, 0.1)
