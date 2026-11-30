class_name FxBeam
extends FxRenderer
## LT-137: the resonator beam (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_beam(fx, gci)
