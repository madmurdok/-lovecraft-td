class_name FxDeath
extends FxRenderer
## LT-137: an enemy death mark (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	gci.draw_circle(layer.view.ground(fx["from"]), layer.view.cells_to_px(0.35),
		FxLayer.COLOR_DEATH)
