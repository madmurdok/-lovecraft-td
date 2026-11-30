class_name FxBlast
extends FxRenderer
## LT-137: a dynamite BLAST (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_blast(fx, gci)
