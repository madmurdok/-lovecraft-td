class_name FxLeak
extends FxRenderer
## LT-137: a leak: the lighthouse cell outlined (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer.view.outline_cell(gci, fx["cell"], BoardPalette.COLOR_LEAK, 4.0)  # LT-108 F4
