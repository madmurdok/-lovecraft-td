class_name FxBeam
extends FxRenderer
## LT-137: the resonator beam (ground only).
## LT-50 Tillinghast Resonator (LT-46 P14): one held beam per tower, a violet glow with a bright
## quivering core from the tower to its (moving) target, a pulsing node at the tower and a crackling
## ring on the target. SHOT every 6 ticks refreshes it instead of adding a new effect; it fades
## BEAM_FADE seconds after the last SHOT's interval ran out. Thicker and brighter as sanity falls
## (the SHOT's sanity_factor). (LT-137: moved from Board.)


func _init() -> void:
	upright = false
	ground = true


func shape(_layer: FxLayer, fx: Dictionary, _t: TowerRecord, data: Dictionary) -> void:
	# Sim time: on_shot sets end_tick; tick_effects keeps ttl to it.
	fx["factor"] = data.get("sanity_factor", 1.0)
	fx["target"] = data.get("target", -1)
	fx["ttl"] = FxLayer.BEAM_FADE


## LT-50: held in sim time until the next SHOT is due (+ grace), so pause and x2 follow the
## clock; one beam per tower, the new one replaces it.
func on_shot(layer: FxLayer, fx: Dictionary, tick: int, t: TowerRecord) -> void:
	fx["end_tick"] = tick + SimTime.ticks(t.stats.fire_interval) + FxLayer.BEAM_GRACE_TICKS
	layer._drop_beam(t.id)


## LT-50 Resonator: the held beam. Its end follows the target's drawn position while that
## enemy is live (else the shot's `to`); width and glow grow with `factor` (sanity_factor).
## Ground, on `ci`.
func draw(layer: FxLayer, fx: Dictionary, ci: CanvasItem) -> void:
	var view := layer.view
	var board := layer.board
	var game := layer.game
	var alpha := layer.alpha
	var col: Color = fx.get("color", fallback_color)
	var core: Color = fx.get("accent", fallback_accent)
	var a: Vector2 = view.ground(fx["from"])  # G: the beam lies on the ground
	var end: Vector2 = fx["to"]
	var e := game.snapshot.enemy(fx["target"]) if game != null and game.snapshot != null \
		else null
	if e != null:  # the snapshot holds live enemies only
		end = e.position(alpha)
	var b := view.ground(end)
	# From the tile's rim, not its centre, so the glyph stays readable under the beam.
	a += (b - a).normalized() * minf(view.cells_to_px(FxLayer.BEAM_RIM_CELLS), a.distance_to(b))
	var fade := clampf(fx["ttl"] / FxLayer.BEAM_FADE, 0.0, 1.0)
	var f: float = fx.get("factor", 1.0)
	var w := FxLayer.BEAM_WIDTH + FxLayer.BEAM_WIDTH_PER_FACTOR * maxf(0.0, f - 1.0)
	var ph := board.time * TAU * FxLayer.BEAM_QUIVER_HZ + float(fx["seed"] % 1000) * 0.01
	var glow := Color(col, 0.35 * fade)
	ci.draw_line(a, b, glow, w * 3.5)
	ci.draw_polyline(layer._wave_points(a, b, ph, 5.0, 1.5 + 0.5 * f, 16), Color(col, fade), w)
	ci.draw_line(a, b, Color(core, fade), maxf(1.0, w * 0.4))
	layer._line_drawn = true
	layer._polyline_drawn = true
	var pulse := 0.5 + 0.5 * sin(ph * 0.5)
	ci.draw_circle(a, view.cells_to_px(0.06 + 0.03 * pulse), Color(core, fade))
	view.ring(ci, end, 0.18 + 0.08 * pulse, Color(col, fade), 2.0, 16)
	for i in 3:
		var v := Vector2.from_angle(ph * 0.3 + i * TAU / 3.0)
		ci.draw_line(view.ground(end + v * 0.1), view.ground(end + v * (0.22 + 0.06 * pulse)),
			Color(core, fade), 1.5)
