class_name FxDissolve
extends FxRenderer
## LT-137: a fake enemy dissolving (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer.view.ring(gci, fx["from"], 0.35, FxLayer.COLOR_DISSOLVE, 2.0, 24)
