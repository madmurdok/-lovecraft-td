class_name FxHarpoon
extends FxRenderer
## LT-137: the harpoon line (upright only).


func _init() -> void:
	upright = true
	ground = false


func draw(layer: FxLayer, fx: Dictionary, _gci: CanvasItem) -> void:
	layer._draw_harpoon(fx)
