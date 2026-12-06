class_name GroundLayer
extends BoardLayer
## LT-128 §1 (b2 layer split): a thin ground layer in the Board's GroundRoot. It owns no data
## and no drawing of its own: its _draw hands itself to `src.draw_ground(self)`, the ground
## half of its upright sibling (EntityLayer, FxLayer, OverlayLayer), which keeps the shared
## state (`board.last_pos`, the effect list, the selection). Ground statements draw on the
## passed canvas item through view.ground / view.ring / view.fill_cell, never view.project.
## In a Game, GroundRoot lives in Board3D's board SubViewport; a Board built without a Game
## keeps it under the upright layers on the same canvas.

var src: BoardLayer  ## the upright sibling whose draw_ground(ci) this layer runs


func _draw() -> void:
	if src != null:
		src.draw_ground(self)
