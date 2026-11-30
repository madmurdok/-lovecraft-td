class_name FxWave
extends FxRenderer
## LT-137: the wave blast (ground only).


func _init() -> void:
	upright = false
	ground = true


func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	layer._draw_wave(fx, gci)
