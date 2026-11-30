class_name FxLift
extends FxRenderer
## LT-137: LT-117 a tower carried off: the arc (upright) and the landing ring (ground).


func _init() -> void:
	upright = true
	ground = true


## LT-117: the carry arc from the old cell to the new one, drawn up to the carried point
## (upright, gci null), and a ring where it lands (ground, on gci); a lift onto its own
## cell (no free cell) is a ring only. LT-128 I1: the arc peaks LIFT_ARC_CELLS high.
func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	var view := layer.view
	var k := clampf(layer._elapsed(fx) / float(fx["dur"]), 0.0, 1.0)
	var from: Vector2 = fx["from"]
	var to: Vector2 = fx["to"]
	var fade := Color(FxLayer.LIFT_COLOR, 1.0 - k)
	if gci != null:
		view.ring(gci, to, 0.2 + 0.3 * k, fade, 2.0, 24)
		return
	if view.on_surface(from).distance_to(view.on_surface(to)) > 1.0:
		var pts := PackedVector2Array()
		var n := 12
		for i in n + 1:
			pts.append(layer.arc_point(from, to, FxLayer.LIFT_ARC_CELLS, k * float(i) / n))
		layer.draw_polyline(pts, fade, 2.0)
		layer._polyline_drawn = true
