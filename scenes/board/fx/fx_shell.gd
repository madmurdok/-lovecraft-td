class_name FxShell
extends FxRenderer
## LT-137: the coast battery shell: flight (upright) and impact (ground).
## LT-48 Coast battery: a muzzle flash and smoke puff at the gun, a heavy shell racing to `to` in
## SHELL_TRAVEL with a smoke trail, then an impact: a dust burst (AP) or a ring out to aoe_radius
## (HE). A miss lands off target and only throws up dust. (LT-137: moved from Board.)


func _init() -> void:
	upright = true
	ground = true


func shape(layer: FxLayer, fx: Dictionary, t: TowerRecord, _data: Dictionary) -> void:
	fx["radius"] = t.stats.effects.get("aoe_radius", 0.0)
	fx["ttl"] = FxLayer.SHELL_SECONDS
	if fx["miss"]:
		fx["end"] = layer._miss_end(fx["from"], fx["to"])


## LT-48 Coast battery: a muzzle flash and a smoke puff drifting off the gun, the shell (a
## bright slug with a smoke trail) racing to `end`, then the impact: a ring to the HE
## `radius` (or a small burst) with debris and a flash on each hit enemy. A miss lands
## beside the aim point and throws up only grey dust. Upright (gci null): smoke puff, muzzle,
## flight, dust; ground (on gci): the impact.
func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	var view := layer.view
	var col: Color = fx.get("color", fallback_color)
	var smoke: Color = fx.get("accent", fallback_accent)
	var el := layer._elapsed(fx)
	var ie := el - FxLayer.SHELL_TRAVEL
	var k := clampf(ie / (FxLayer.SHELL_SECONDS - FxLayer.SHELL_TRAVEL), 0.0, 1.0)
	var grow := 1.0 - (1.0 - k) * (1.0 - k)
	if gci != null:
		if ie >= 0.0 and not fx["miss"]:
			_draw_shell_impact(layer, fx, gci, col, smoke, ie, k, grow)
		return
	var a: Vector2 = view.on_surface(fx["from"])  # LT-163: gun and impact on their surfaces
	var b: Vector2 = view.on_surface(fx["end"])
	var dir := (b - a).normalized()
	var gun: Vector2 = fx["from"]  # cells; the muzzle sits on the ground towards the aim
	var end_cells: Vector2 = fx["end"]
	var aim := (end_cells - gun).normalized()
	var k_all := clampf(el / FxLayer.SHELL_SECONDS, 0.0, 1.0)
	# Smoke puff at the gun, rising (H) and fading over the whole effect.
	layer.draw_circle(view.on_surface(gun + aim * 0.35, 0.25 * k_all),
		view.cells_to_px(0.18 + 0.22 * k_all), Color(smoke, 0.5 * (1.0 - k_all)))
	if el < FxLayer.SHELL_MUZZLE:
		var mk := 1.0 - el / FxLayer.SHELL_MUZZLE
		layer.draw_circle(view.on_surface(gun + aim * 0.3),
			view.cells_to_px(0.2) * (0.6 + 0.4 * mk),
			Color(3.0, 2.4, 1.4, mk))
	if ie < 0.0:
		var kk := clampf(el / FxLayer.SHELL_TRAVEL, 0.0, 1.0)
		var head := a.lerp(b, kk)
		var tail := head - dir * minf(view.cells_to_px(1.2), head.distance_to(a))
		layer.draw_line(tail, head, Color(smoke, 0.45), 4.0)
		# U: the slug in screen px
		layer.draw_line(head - dir * view.cells_to_px(0.3), head, col, 4.0)
		layer._line_drawn = true
		layer.draw_circle(head, 3.5, Color(3.0, 2.6, 2.0))
		return
	if fx["miss"]:
		layer.draw_circle(view.on_surface(fx["end"], 0.2 * k), view.cells_to_px(0.15 + 0.25 * grow),
			Color(smoke, 0.6 * (1.0 - k)))


## The shell's impact on the ground (`ci`), `ie` seconds after it lands: a smoke disc, a
## flash, a ring to the HE radius, debris and a flash ring on each hit enemy.
func _draw_shell_impact(layer: FxLayer, fx: Dictionary, ci: CanvasItem, col: Color,
		smoke: Color, ie: float, k: float, grow: float) -> void:
	var view := layer.view
	var radius: float = fx.get("radius", 0.0)
	var rc := radius if radius > 0.0 else FxLayer.SHELL_IMPACT_CELLS
	var r := view.cells_to_px(rc)
	var g := view.ground(fx["end"])  # G: the impact lies on the ground (the flight is U)
	ci.draw_circle(g, r * (0.5 + 0.5 * grow), Color(smoke, 0.4 * (1.0 - k)))
	if ie < FxLayer.BLAST_FLASH:
		ci.draw_circle(g, r * 0.5, Color(3.0, 2.6, 1.6, 1.0 - ie / FxLayer.BLAST_FLASH))
	view.ring(ci, fx["end"], rc * (0.3 + 0.7 * grow), Color(col, 1.0 - k * k), 3.0, 40)
	var sd: int = fx["seed"]
	for i in 6:
		var ang := float((sd >> i) % 628) * 0.01 + i * TAU / 6.0
		ci.draw_circle(g + Vector2.from_angle(ang) * r * (0.3 + 0.8 * grow), 2.0,
			Color(col, 1.0 - k))
	if ie < FxLayer.WAVE_FLASH:
		var ray := FxLayer.CRIT_SPARK_SCALE if fx.get("crit", false) else 1.0
		for p: Vector2 in fx["hit_pos"]:
			view.ring(ci, p, 0.3 * ray, Color(col, 1.0 - ie / FxLayer.WAVE_FLASH), 2.0, 20)
