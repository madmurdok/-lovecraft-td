class_name FxAstray
extends FxRenderer
## LT-137: an empty astray shot: the bolt (upright) and its ring (ground).


func _init() -> void:
	upright = true
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_astray(fx, gci)
