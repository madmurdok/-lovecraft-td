class_name FxBanish
extends FxRenderer
## LT-137: the silver key banish (ground only).
## LT-51 Silver Key Gate: per banished enemy, a silver thread from the gate to the enemy's old spot,
## a keyhole there while the enemy "folds" (arcs collapsing on a fading ghost), a dotted trail back
## to where it reappears and a ring opening around it there. Banish immunity shows as a silver lid
## arc over the body. (LT-137: moved from Board.)


func _init() -> void:
	upright = false
	ground = true


## LT-51: `from` / `to` are the banished enemy's spots before and after the move.
func shot_fx(layer: FxLayer, t: TowerRecord, data: Dictionary, look: String,
		row: Dictionary) -> Dictionary:
	return {"kind": "banish", "look": look, "color": row["color"],
		"accent": row.get("accent", fallback_accent), "tower": t.id,
		"origin": t.centre, "from": data["from"],
		"to": data["to"], "hits": data.get("hits", []).duplicate(),
		"astray": data.get("astray", false), "seed": layer._fx_rng.randi(),
		"ttl": FxLayer.BANISH_SECONDS, "dur": FxLayer.BANISH_SECONDS}


## LT-51: one SHOT per banished enemy; a Pure cast moves 3 at once.
func cap(t: TowerRecord, row_cap: int) -> int:
	return maxi(row_cap, t.stats.banish_targets())


## LT-51 Silver Key Gate, one banished enemy: a silver thread from the gate to its old
## spot; there a keyhole and four arcs collapsing on a fading ghost body (the fold); a
## dotted trail to the new spot, where a ring opens around the enemy (it is already drawn
## there: the sim moved it without a slide). Ground, on `ci`.
func draw(layer: FxLayer, fx: Dictionary, ci: CanvasItem) -> void:
	var view := layer.view
	var col: Color = fx.get("color", fallback_color)
	var ghost: Color = fx.get("accent", fallback_accent)
	var el := layer._elapsed(fx)
	var dur: float = fx["dur"]
	var k := clampf(el / dur, 0.0, 1.0)
	var o: Vector2 = view.ground(fx["origin"])  # G: thread, fold and trail lie on the ground
	var a: Vector2 = view.ground(fx["from"])
	var b: Vector2 = view.ground(fx["to"])
	if el < FxLayer.BANISH_REACH:
		var rf := 1.0 - el / FxLayer.BANISH_REACH
		o += (a - o).normalized() * minf(view.cells_to_px(FxLayer.BEAM_RIM_CELLS), o.distance_to(a))
		ci.draw_line(o, a, Color(col, 0.9 * rf), 2.0)
		layer._line_drawn = true
	if a.distance_to(b) > 1.0:
		ci.draw_dashed_line(a, b, Color(col, 0.7 * (1.0 - k)), 2.5, 6.0)
	var fold := clampf(el / FxLayer.BANISH_FOLD, 0.0, 1.0)
	if fold < 1.0:
		var left := 1.0 - fold
		ci.draw_circle(a, view.cells_to_px(0.3) * left, Color(ghost, 0.6 * left))
		for i in 4:
			var st := i * TAU / 4.0 + fold * PI
			view.ring(ci, fx["from"], 0.22 + 0.4 * left, Color(col, 0.4 + 0.6 * left), 3.0, 6,
				st, st + TAU / 7.0)
	# The keyhole outlasts the fold: the gate's mark on the old spot.
	var kc := Color(col, 1.0 - k)
	var hole := view.cells_to_px(0.14)
	ci.draw_circle(a + Vector2(0, -hole * 0.6), hole, kc)
	ci.draw_colored_polygon(PackedVector2Array([a + Vector2(-hole * 0.45, 0),
		a + Vector2(hole * 0.45, 0), a + Vector2(hole * 0.8, hole * 1.9),
		a + Vector2(-hole * 0.8, hole * 1.9)]), kc)
	layer._polygon_drawn = true
	if el >= FxLayer.BANISH_FOLD * 0.5:
		var open := clampf((el - FxLayer.BANISH_FOLD * 0.5) / (dur - FxLayer.BANISH_FOLD * 0.5),
			0.0, 1.0)
		view.ring(ci, fx["to"], 0.25 + 0.35 * open, Color(col, 1.0 - open), 3.0, 24)
