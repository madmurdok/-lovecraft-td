class_name FxDynamite
extends FxRenderer
## LT-137: the dynamite charge: arc and stick (upright), shadow and radius (ground).


func _init() -> void:
	upright = true
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_charge(fx, gci)
