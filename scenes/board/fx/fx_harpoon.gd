class_name FxHarpoon
extends FxRenderer
## LT-137: the harpoon line (upright only).


func _init() -> void:
	upright = true
	ground = false


func shape(layer: FxLayer, fx: Dictionary, _t: TowerRecord, _data: Dictionary) -> void:
	fx["pass_t"] = layer._pass_times(fx["from"], fx["to"], fx["hit_pos"])
	var last := 0.0
	for p: float in fx["pass_t"]:
		last = maxf(last, p)
	fx["ttl"] = maxf(FxLayer.HARPOON_SECONDS, last + FxLayer.HARPOON_TICK_SECONDS)


## Harpooner (LT-25 §1.2): a head flying the whole line on a rope, a cross tick on each
## pierced enemy as it passes. A miss leaves no ticks and the head drops at the end. LT-249
## §1.6: a small powder flash and a grey puff at the gun's muzzle.
func draw(layer: FxLayer, fx: Dictionary, _gci: CanvasItem) -> void:
	var view := layer.view
	var board := layer.board
	var col: Color = fx.get("color", fallback_color)
	var el := layer._elapsed(fx)
	var a := layer.shot_origin(fx)  # LT-249: latched at the first frame
	var b := layer._body_end(fx["to"], FxLayer._air(fx))
	var dir := (b - a).normalized()
	if el < FxLayer.HARPOON_PUFF_SECONDS:  # U: the puff rises a little in screen px
		var pk := el / FxLayer.HARPOON_PUFF_SECONDS
		var rise := Vector2.UP * view.cells_to_px(0.1 * pk)
		layer.draw_circle(a + dir * view.cells_to_px(0.08) + rise,
			view.cells_to_px(0.08 + 0.08 * pk), Color(FxLayer.SHELL_SMOKE, 0.4 * (1.0 - pk)))
	if el < FxLayer.HARPOON_MUZZLE:
		layer.draw_muzzle_flash(a, dir, FxLayer.HARPOON_FLASH_CELLS, FxLayer.FLASH_POWDER,
			1.0 - el / FxLayer.HARPOON_MUZZLE)
	var fade := clampf(1.0 - (el - (FxLayer.HARPOON_SECONDS - FxLayer.HARPOON_FADE))
		/ FxLayer.HARPOON_FADE, 0.0, 1.0)
	if fade > 0.0:
		var head := a.lerp(b, clampf(el / FxLayer.HARPOON_TRAVEL, 0.0, 1.0))
		# H: the spent head drops below its end point
		if fx["miss"] and el > FxLayer.HARPOON_TRAVEL:
			head = view.on_surface(fx["to"], -0.3 * (1.0 - fade))
		var base := head - dir * view.cells_to_px(0.3)  # U: the head's shape in screen px
		layer.draw_line(a, base, Color(col, 0.6 * fade), 1.0)
		var w := dir.orthogonal() * view.cells_to_px(0.09)
		layer.draw_colored_polygon(PackedVector2Array([head, base + w, base - w]),
			Color(col, fade))
		layer._polygon_drawn = true
	if el < FxLayer.CHAIN_SECONDS:  # LT-29: dashed steel chain from each pulled enemy to the tower
		var cc := Color(col, 1.0 - el / FxLayer.CHAIN_SECONDS * 0.7)
		var chain: Dictionary = fx.get("chain", {})
		for id: int in chain:
			var p: Vector2 = board.last_pos.get(id, chain[id])
			layer.draw_dashed_line(layer._body_end(p, board.last_air.has(id)), a, cc, 2.0,
				FxLayer.CHAIN_DASH)
	var pos: Array = fx["hit_pos"]
	var passes: Array = fx.get("pass_t", [])
	for i in mini(pos.size(), passes.size()):
		var since: float = el - passes[i]
		if since < 0.0 or since >= FxLayer.HARPOON_TICK_SECONDS:
			continue
		var p := layer._body_end(pos[i], FxLayer._air(fx, i))
		var c := Color(col, 1.0 - since / FxLayer.HARPOON_TICK_SECONDS * 0.6)
		var h := view.cells_to_px(0.125)
		layer.draw_line(p + Vector2(-h, -h), p + Vector2(h, h), c, 3.0)
		layer.draw_line(p + Vector2(-h, h), p + Vector2(h, -h), c, 3.0)
		layer._line_drawn = true
