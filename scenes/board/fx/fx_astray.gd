class_name FxAstray
extends FxRenderer
## LT-137: an empty astray shot: the bolt (upright) and its ring (ground).


func _init() -> void:
	upright = true
	ground = true


## A wavering bolt from the tower to an empty spot (upright, gci null), ending in a small
## fading ring (ground, on gci); from a wave tower the ring is a fizzle growing to `radius`
## (LT-25 §3).
func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	var view := layer.view
	var fade := clampf(fx["ttl"] / FxLayer.ASTRAY_SECONDS, 0.0, 1.0)
	var c := Color(FxLayer.COLOR_ASTRAY, fade)
	if gci == null:
		layer.draw_polyline(layer._waver_points(layer._tower_end(fx["from"]),
			layer._body_end(fx["to"]), fx["seed"]),
			c, 3.0)
		layer._polyline_drawn = true
	elif fx.has("radius"):
		view.ring(gci, fx["to"], float(fx["radius"]) * (0.3 + 0.7 * (1.0 - fade)), c, 2.0, 20)
	else:
		view.ring(gci, fx["to"], 0.4 - 0.2 * fade, c, 3.0, 20)
