class_name FxTracer
extends FxRenderer
## LT-137: the rifleman's tracer (upright only).


func _init() -> void:
	upright = true
	ground = false


func draw(layer: FxLayer, fx: Dictionary, _gci: CanvasItem) -> void:
	layer._draw_tracer(fx)
