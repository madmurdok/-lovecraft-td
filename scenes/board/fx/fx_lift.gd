class_name FxLift
extends FxRenderer
## LT-137: LT-117 a tower carried off: the arc (upright) and the landing ring (ground).


func _init() -> void:
	upright = true
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_lift(fx, gci)
