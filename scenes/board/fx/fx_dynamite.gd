class_name FxDynamite
extends FxRenderer
## LT-137: the dynamite charge: arc and stick (upright), shadow and radius (ground).
## LT-47 Dynamite crew: the charge flies DYN_FLIGHT_TICKS (or the whole fuse if shorter) on an arc
## DYN_ARC_BASE + DYN_ARC_PER_CELL x distance cells high, then lies with a burning fuse until its
## detonate_tick; a dud fizzles out in grey smoke for DYN_DUD_TICKS more. (LT-137: moved from
## Board.)


func _init() -> void:
	upright = true
	ground = true


func shape(_layer: FxLayer, fx: Dictionary, _t: TowerRecord, data: Dictionary) -> void:
	# Sim time: tick_effects keeps ttl at what is left until detonate_tick
	# (+ DYN_DUD_TICKS for a dud); the BLAST event draws the explosion.
	fx["radius"] = data.get("radius", 0.0)
	fx["detonate_tick"] = data.get("detonate_tick", 0)
	fx["end_tick"] = fx["detonate_tick"] + (FxLayer.DYN_DUD_TICKS if fx["miss"] else 0)
	fx["ttl"] = FxLayer.BLAST_SECONDS


func on_shot(_layer: FxLayer, fx: Dictionary, tick: int, _t: TowerRecord) -> void:
	fx["throw_tick"] = tick


## LT-47 Dynamite crew: the stick flies on an arc to `to` (a dotted trail behind it, its
## fuse spitting sparks), then lies there under a pulsing ring of the blast radius until
## detonate_tick; the BLAST event takes over. A dud's fuse dies and it smokes instead.
## LT-128: upright (gci null): the arc, trail, stick and dud smoke; ground (on gci): the
## flying stick's shadow and the lying charge's blast radius. The arc is a height in cells
## (arc_point, I1): its peak is DYN_ARC_BASE + DYN_ARC_PER_CELL per cell of range.
func draw(layer: FxLayer, fx: Dictionary, gci: CanvasItem) -> void:
	var view := layer.view
	var board := layer.board
	var game := layer.game
	var alpha := layer.alpha
	var col: Color = fx.get("color", fallback_color)
	var el := float(game.snapshot.tick - int(fx["throw_tick"])) + alpha  # ticks
	var fuse := maxf(1.0, float(int(fx["detonate_tick"]) - int(fx["throw_tick"])))
	var flight := minf(float(FxLayer.DYN_FLIGHT_TICKS), fuse)
	var from: Vector2 = fx["from"]
	var to: Vector2 = fx["to"]
	var h := FxLayer.DYN_ARC_BASE + FxLayer.DYN_ARC_PER_CELL * from.distance_to(to)
	var k := clampf(el / flight, 0.0, 1.0)
	if k < 1.0:
		if gci != null:  # its shadow on the ground
			gci.draw_circle(view.ground(from.lerp(to, k)), 3.0, Color(0, 0, 0, 0.35))
			return
		var pos := layer.arc_point(from, to, h, k)
		var n := 10
		for i in n:
			var kk := k * float(i) / n
			layer.draw_circle(layer.arc_point(from, to, h, kk), 1.5,
				Color(col, 0.15 + 0.5 * float(i) / n))
		var dir := (layer.arc_point(from, to, h, minf(1.0, k + 0.05)) - pos).normalized()
		var spin := dir.rotated(el * 0.6)
		_draw_stick(layer, pos, spin, true, el, col)
		return
	var b := view.on_surface(to)
	var lying := el - flight
	var left := fuse - el  # ticks to detonation
	if left > 0.0:
		if gci != null:  # G: the blast radius on the ground
			var urgency := 1.0 - clampf(left / maxf(1.0, fuse - flight), 0.0, 1.0)
			var pulse := 0.5 + 0.5 * sin(board.time * TAU * (2.0 + 6.0 * urgency))
			gci.draw_circle(view.ground(to), view.cells_to_px(float(fx["radius"])),
				Color(col, 0.04 + 0.06 * urgency))
			view.ring(gci, to, float(fx["radius"]),
				Color(col, 0.25 + 0.35 * pulse * urgency + 0.1), 1.5, 40)
			return
		_draw_stick(layer, b, Vector2.RIGHT.rotated(0.35), not fx["miss"] or left > fuse * 0.3,
			lying, col)
	elif gci == null:
		# A dud: the stick lies dead and a grey puff rises.
		var dk := clampf(-left / FxLayer.DYN_DUD_TICKS, 0.0, 1.0)
		_draw_stick(layer, b, Vector2.RIGHT.rotated(0.35), false, lying, col)
		layer.draw_circle(view.on_surface(to, 0.3 * dk), view.cells_to_px(0.15 + 0.2 * dk),
			Color(fx.get("accent", fallback_accent), 0.6 * (1.0 - dk)))


## One stick of dynamite at `p` along `dir`, its fuse end spitting a flickering spark.
func _draw_stick(layer: FxLayer, p: Vector2, dir: Vector2, burning: bool, el: float,
		col: Color) -> void:
	var board := layer.board
	var half := dir * FxLayer.DYN_STICK_PX
	layer.draw_line(p - half, p + half, Color(0.05, 0.02, 0.02), 7.0)
	layer.draw_line(p - half * 0.9, p + half * 0.9, FxLayer.DYN_STICK_COLOR, 5.0)
	var tip := p + half + dir * 3.0
	layer.draw_line(p + half, tip, Color(0.9, 0.85, 0.7), 1.5)
	if not burning:
		return
	var flick := 0.6 + 0.4 * absf(sin(el * 2.3 + board.time * 31.0))
	layer.draw_circle(tip, 2.0 + 2.0 * flick, Color(col, flick))
	for i in 3:
		var v := Vector2.from_angle(board.time * 17.0 + i * TAU / 3.0)
		layer.draw_line(tip + v * 2.0, tip + v * (4.0 + 4.0 * flick), Color(2.4, 2.2, 1.2, flick),
			1.0)
