class_name FxBanish
extends FxRenderer
## LT-137: the silver key banish (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_banish(fx, gci)
