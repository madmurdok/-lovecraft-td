class_name FxWave
extends FxRenderer
## LT-137: the wave blast (ground only).


func _init() -> void:
	upright = false
	ground = true


func shape(_layer: FxLayer, fx: Dictionary, t: TowerRecord, _data: Dictionary) -> void:
	fx["radius"] = t.stats.effects.get("aoe_radius", 0.0)
	fx["ttl"] = FxLayer.WAVE_SECONDS


## An empty astray wave fizzles with a small ring, not a full blast (LT-25 §3).
func fizzle_radius() -> float:
	return FxLayer.WAVE_FIZZLE_CELLS


## Necronomicon (LT-25 §1.4): an S-bent tendril to `to`, then a dark disc with a bright rim
## growing to `radius` and a flash on each hit enemy. Astray: wavering tendril, astray rim.
## Ground, on `ci`.
func draw(layer: FxLayer, fx: Dictionary, ci: CanvasItem) -> void:
	var view := layer.view
	var col: Color = fx.get("color", fallback_color)
	var fill: Color = fx.get("accent", fallback_accent)
	var el := layer._elapsed(fx)
	var a: Vector2 = view.ground(fx["from"])  # G: the tendril and disc lie on the ground
	var b: Vector2 = view.ground(fx["to"])
	var rim := FxLayer.COLOR_ASTRAY if fx["astray"] else col
	if el < FxLayer.WAVE_TENDRIL + 0.05:
		var pts := layer._waver_points(a, b, fx["seed"]) if fx["astray"] \
			else layer._wave_points(a, b, 0.0, 2.0, 6.0, 12)
		var ta := clampf(1.0 - (el - FxLayer.WAVE_TENDRIL) / 0.05, 0.0, 1.0)
		ci.draw_polyline(pts, Color(rim, ta), 3.0)
		layer._polyline_drawn = true
	var be := el - FxLayer.WAVE_TENDRIL
	if be < 0.0:
		return
	var k := clampf(be / FxLayer.WAVE_BLAST, 0.0, 1.0)
	var rc := lerpf(FxLayer.WAVE_START_CELLS, fx["radius"], k)
	ci.draw_circle(b, view.cells_to_px(rc),
		Color(fill, fill.a * (1.0 - k)))
	view.ring(ci, fx["to"], rc, Color(rim, 1.0 - k * k), 3.0, 48)
	if be < FxLayer.WAVE_FLASH:
		for p: Vector2 in fx["hit_pos"]:
			view.ring(ci, p, 0.3, Color(rim, 1.0 - be / FxLayer.WAVE_FLASH), 2.0, 20)
