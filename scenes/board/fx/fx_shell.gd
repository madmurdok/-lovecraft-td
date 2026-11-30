class_name FxShell
extends FxRenderer
## LT-137: the coast battery shell: flight (upright) and impact (ground).


func _init() -> void:
	upright = true
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_shell(fx, gci)
