class_name FxTracer
extends FxRenderer
## LT-137: the rifleman's tracer (upright only).


func _init() -> void:
	upright = true
	ground = false


func shape(layer: FxLayer, fx: Dictionary, _t: TowerRecord, _data: Dictionary) -> void:
	fx["ttl"] = FxLayer.TRACER_SECONDS
	if fx["miss"]:
		fx["end"] = layer._miss_end(fx["from"], fx["to"])


## Rifleman (LT-25 §1.1): muzzle flash (LT-249 §1.6), a short dash racing to `end`, then a
## spark of 4 rays on each hit enemy. A miss ends off target with no spark.
func draw(layer: FxLayer, fx: Dictionary, _gci: CanvasItem) -> void:
	var view := layer.view
	var col: Color = fx.get("color", fallback_color)
	var el := layer._elapsed(fx)
	var a := layer.shot_origin(fx)  # LT-249: latched at the first frame
	var b := layer._body_end(fx["end"], FxLayer._air(fx) or fx.get("target_air", false))
	var dir := (b - a).normalized()
	if el < FxLayer.TRACER_MUZZLE:
		layer.draw_muzzle_flash(a, dir, FxLayer.TRACER_FLASH_CELLS, col,
			1.0 - el / FxLayer.TRACER_MUZZLE)
	if el < FxLayer.TRACER_TRAVEL:
		var head := a.lerp(b, clampf(el / FxLayer.TRACER_TRAVEL, 0.0, 1.0))
		var tail := head - dir * minf(view.cells_to_px(FxLayer.TRACER_DASH_CELLS),
			head.distance_to(a))
		layer.draw_line(tail, head, col, 2.0)
		layer._line_drawn = true
	elif not fx["miss"]:
		var fade := clampf(1.0 - (el - FxLayer.TRACER_TRAVEL)
			/ (FxLayer.TRACER_SECONDS - FxLayer.TRACER_TRAVEL), 0.0, 1.0)
		var ray := FxLayer.CRIT_SPARK_SCALE if fx.get("crit", false) else 1.0  # LT-29
		var hp: Array = fx["hit_pos"]
		for j in hp.size():
			var p: Vector2 = hp[j]
			# LT-163
			var lift := view.flight_h() - view.surface_h(p) if FxLayer._air(fx, j) else 0.0
			for i in 4:
				var v := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
				layer.draw_line(view.on_surface(p + v * 0.05, lift),
					view.on_surface(p + v * 0.2 * ray, lift), Color(col, fade), 2.0)
