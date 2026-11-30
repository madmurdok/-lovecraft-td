class_name FxBlast
extends FxRenderer
## LT-137: a dynamite BLAST (ground only).


func _init() -> void:
	upright = false
	ground = true


## LT-47: a white flash, an orange ring racing out to the blast radius over a fading smoke
## disc, flying debris, and a flash ring on each hit enemy. Ground, on `ci`.
func draw(layer: FxLayer, fx: Dictionary, ci: CanvasItem) -> void:
	var view := layer.view
	var col: Color = fx.get("color", fallback_color)
	var el := layer._elapsed(fx)
	var c: Vector2 = view.ground(fx["from"])  # G: the whole blast lies on the ground
	var rc := float(fx["radius"])
	var r := view.cells_to_px(rc)
	var k := clampf(el / FxLayer.BLAST_SECONDS, 0.0, 1.0)
	var grow := 1.0 - (1.0 - k) * (1.0 - k) * (1.0 - k)  # fast out, slow end
	ci.draw_circle(c, r * (0.6 + 0.4 * grow), Color(fx.get("accent", fallback_accent), 0.45 * (1.0 - k)))
	if el < FxLayer.BLAST_FLASH:
		ci.draw_circle(c, r * 0.7, Color(3.0, 2.6, 1.6, 1.0 - el / FxLayer.BLAST_FLASH))
	view.ring(ci, fx["from"], rc * (0.2 + 0.8 * grow), Color(col, 1.0 - k * k), 4.0, 48)
	var sd: int = fx["seed"]
	for i in FxLayer.BLAST_DEBRIS:
		var ang := float((sd >> i) % 628) * 0.01 + i * TAU / FxLayer.BLAST_DEBRIS
		var d := r * (0.3 + 0.9 * grow)
		ci.draw_circle(c + Vector2.from_angle(ang) * d, 2.0, Color(col, 1.0 - k))
	if el < FxLayer.WAVE_FLASH:
		for p: Vector2 in fx["hit_pos"]:
			view.ring(ci, p, 0.3, Color(col, 1.0 - el / FxLayer.WAVE_FLASH), 2.0, 20)
