class_name BoardPalette
extends RefCounted
## LT-151: board colours named by both the Board (block scenes) and the board layers (block
## scenes/board). One source of truth under scenes/board, the block both may name (G17).
## Static, never instanced.

const COLOR_WATER := Color(0.12, 0.20, 0.32)
## LT-174 (LT-168 §4.5, LT-18 §2): map v2 looks. ROCK, the raised filler at TerraceBuilder.ROCK_H;
## a v2 CHANNEL, the walkable network between islands, as wet sand / shoal (a v1 path keeps
## Board.COLOR_PATH); ISLAND keeps the land colour (Board.COLOR_BUILDABLE).
const COLOR_ROCK := Color(0.40, 0.40, 0.42)
const COLOR_CHANNEL := Color(0.46, 0.46, 0.40)
## LT-174: the route highlight (RouteLayer): the next wave's planned routes by day.
const COLOR_ROUTE := Color(1.0, 0.82, 0.35, 0.55)
## The leak red: FxLayer's leak flash and OverlayLayer's dead zone (LT-137: was Board.COLOR_LEAK).
const COLOR_LEAK := Color(1, 0.1, 0.1)
