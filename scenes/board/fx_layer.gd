class_name FxLayer
extends BoardLayer
## LT-84 (LT-65 §3.4): short-lived effects, drawn each board redraw above the entities and
## below the selection overlay. Fed by sim events only (Board.on_event forwards them here):
## the 12 attack looks (LT-25 and later), death / dissolve / leak flashes. Owns the effect
## list and its own presentation RNG (never the sim's).
## LT-62 P1 / LT-90 F1: the first-use warm-up draw lives here, on this same canvas item, as
## the effect draws whose first-use stall it pays; the effect draws set _line_drawn,
## _polyline_drawn and _polygon_drawn.
## LT-92 / LT-123: the warm-up stays inside WARMUP_RECT. Lighting chooses lit or unlit per
## canvas item, and this layer's rect meets Lighting's WarmLight: hidden in the first
## Lighting.UNLIT_FRAMES game frames (boot iteration 2, after the Loading frame), so this
## layer draws unlit and its unlit variants compile there; shown in the next
## Lighting.WARM_FRAMES (iterations 3-5), so it draws lit and the lit variants compile then;
## freed before iteration 6. Without the light, the beam's rect reaching this corner ~1 s
## into the first night compiled the lit set then (LT-92 frame C), and a light lit from the
## first frame left the unlit set to the frame after its free (LT-123 iteration 5,
## docs/design/LT-92-startup-frames.md).
## LT-128 §1 / §8: each effect's ground half (death mark, dissolve, leak, wave, beam, banish,
## shell impact, charge shadow and radius, blast, astray and landing rings) draws in
## draw_ground on the GroundFxLayer, under every figure; the upright half (tracer, harpoon,
## astray bolt, shell flight, charge arc and stick, lift arc) in _draw. A function holding
## both halves of one effect takes `gci`: the ground canvas in the ground pass, null in the
## upright pass, so the two halves share one timing and cannot drift apart. Shot lines run
## from EntityLayer.tower_anchor to EntityLayer.body_anchor (I2). Arcs are heights in cells
## (arc_point, I1). The warm-up runs on this item and, under b2 (S11 F3), on the ground canvas
## too: the WarmLight lies on the ground in the board SubViewport, so the lit variants compile
## there, while this upright item on the root canvas compiles the unlit ones.

const FLASH_SECONDS := 0.25
const COLOR_DEATH := Color(1, 0.5, 0.2)
const COLOR_DISSOLVE := Color(0.6, 0.6, 0.75)
const COLOR_ASTRAY := Color(2.0, 1.5, 2.6)  ## over 1: stays bright under the darkness
const ASTRAY_SECONDS := 0.3
const ASTRAY_MIN_CELLS := 0.7  ## how far off the aim point an empty astray shot lands
const ASTRAY_MAX_CELLS := 1.4
## LT-25 attack looks (spec docs/design/LT-25-tower-attack-visuals.md). Colours use
## channels over 1 to stay bright under the world's CanvasModulate darkness.
const MAX_FX_PER_TOWER := 2  ## live attack effects per tower; a third replaces the oldest
const TRACER_TRAVEL := 0.08  ## seconds for the dash to reach its end
const TRACER_MUZZLE := 0.05
const TRACER_SECONDS := 0.18  ## travel + hit spark
const WARMUP_ALPHA := 0.01  ## invisible over the board, but still a real draw
## LT-92: board-local area holding every _draw_warmup draw (widths included); Lighting
## sizes its WarmLight from it, so moving the warm-up moves the light with it.
const WARMUP_RECT := Rect2(0, 0, 10, 10)
const TRACER_DASH_CELLS := 0.35
const TRACER_MISS_SIDE_CELLS := 0.4  ## a miss ends this far to the side of the aim point
const TRACER_MISS_PAST_CELLS := 0.5  ## and this far past it
const HARPOON_TRAVEL := 0.22
const HARPOON_SECONDS := 0.32  ## travel + rope fade
const HARPOON_FADE := 0.1
const HARPOON_TICK_SECONDS := 0.3  ## a cross tick stays this long on each pierced enemy
## LT-249 §1.6: the muzzle flash (draw_muzzle_flash): sizes (core radius, cells) per shot kind,
## the harpoon's flash time and the powder colour of the harpoon and shell flashes.
const HARPOON_MUZZLE := 0.06
const HARPOON_PUFF_SECONDS := 0.3  ## the harpoon gun's small grey puff
const FLASH_POWDER := Color(3.0, 2.4, 1.4)
const TRACER_FLASH_CELLS := 0.10
const HARPOON_FLASH_CELLS := 0.12
const SHELL_FLASH_CELLS := 0.22
const FLASH_TONGUE := 2.2  ## the forward tongue's length, of the flash radius
const FLASH_TONGUE_BASE := 1.2  ## its base width, of the flash radius
const WAVE_FILL := Color(0.05, 0, 0.08, 0.55)
const WAVE_TENDRIL := 0.15
const WAVE_BLAST := 0.45
const WAVE_SECONDS := 0.6  ## tendril + blast
const WAVE_START_CELLS := 0.2  ## blast radius at its start
const WAVE_FLASH := 0.2
const WAVE_FIZZLE_CELLS := 0.5  ## max ring of an empty astray wave (not aoe_radius)
const CHAIN_SECONDS := 0.3  ## LT-29: the pull chain, one shot
const CHAIN_DASH := 6.0  ## px per dash and per gap
const CRIT_SPARK_SCALE := 2.0  ## a crit's hit spark rays are this much longer
const DYN_STICK_COLOR := Color(0.85, 0.12, 0.08)
const DYN_SMOKE := Color(0.55, 0.52, 0.5)
const DYN_FLIGHT_TICKS := 12
const DYN_ARC_BASE := 0.5  ## cells: the throw arc's peak height at zero range
const DYN_ARC_PER_CELL := 0.3  ## cells of peak height per cell of range
const DYN_DUD_TICKS := 12
const DYN_STICK_PX := 7.0  ## half length of the stick
const BLAST_SECONDS := 0.5
const BLAST_FLASH := 0.08
const BLAST_DEBRIS := 8
const SHELL_SMOKE := Color(0.7, 0.68, 0.65)
const SHELL_TRAVEL := 0.14
const SHELL_SECONDS := 0.55  ## travel + impact
const SHELL_MUZZLE := 0.09
const SHELL_IMPACT_CELLS := 0.45  ## burst radius of a shell without aoe_radius
const BEAM_CORE := Color(2.6, 2.0, 2.9)
const BEAM_GRACE_TICKS := 4  ## held this long past the next SHOT's due tick (3 dimmed it at 5 Hz)
const BEAM_FADE := 0.12
const BEAM_WIDTH := 2.0  ## core px at factor 1; + BEAM_WIDTH_PER_FACTOR per factor above 1
const BEAM_WIDTH_PER_FACTOR := 1.2
const BEAM_QUIVER_HZ := 9.0
const BEAM_RIM_CELLS := 0.42  ## the beam leaves the tower tile this far from its centre
const BANISH_GHOST := Color(0.75, 0.8, 1.0)
const BANISH_SECONDS := 0.9
const BANISH_REACH := 0.3  ## the thread from the gate fades out over this long
const BANISH_FOLD := 0.45  ## the old spot collapses in this long; the new ring opens after
const LIFT_COLOR := Color(0.55, 0.5, 0.7)  ## LT-117: a night-gaunt carries a tower off
const LIFT_SECONDS := 0.5
const LIFT_ARC_CELLS := 0.8  ## the carry arc's peak height (cells)

## Short-lived effects: {kind, from, to, ttl, ...} in cell units. Attack effects (LT-25)
## also carry tower, end, hits, hit_pos, miss, astray, dur (initial ttl), seed; a leak
## carries the lighthouse `cell` its frame outlines (LT-108 F4).
var effects: Array[Dictionary] = []
## LT-90 F1: per primitive kind _draw_warmup warms, true once an effect drew it for real.
## Only effect draws (shots) set them: those come after the window is up, while board draws
## in the startup frames would set them before the first-use cost could be paid.
var _line_drawn := false  ## draw_line with a width
var _polyline_drawn := false  ## draw_polyline with a width
var _polygon_drawn := false  ## draw_colored_polygon
var _warm_ci: CanvasItem = null  ## LT-128: the canvas _draw_warmup draws on (null: this item)
var _fx_rng := RandomNumberGenerator.new()  ## presentation-only; never the sim's RNG
## LT-137 §2.3: the shared fx renderers of each pass, by kind (FxRegistry, scenes/board/fx).
var _up := FxRegistry.upright()
var _ground := FxRegistry.ground()
var _all := FxRegistry.all()  ## every kind: the SHOT builders (C4)


func _ready() -> void:
	_fx_rng.randomize()


func _draw() -> void:
	if not has_sim():
		return
	if not (_line_drawn and _polyline_drawn and _polygon_drawn):
		_draw_warmup()
	_draw_effects()


func on_event(ev: SimEvent) -> void:
	match ev.type:
		SimEvent.Type.SHOT:
			var t := game.snapshot.tower(ev.id)
			if t != null:
				var fx := _shot_fx(t, ev.data)
				if fx.is_empty():
					return
				var cap: int = LookCatalog.row(fx["look"])["cap"]  # LT-104 §2.4
				# LT-137: the effect's own kind (an empty astray shot is "astray").
				var r: FxRenderer = _all[fx["kind"]]
				r.on_shot(self, fx, ev.tick, t)
				_add_attack_fx(fx, r.cap(t, cap))
		SimEvent.Type.BLAST:  # LT-47: the charge explodes (hits real and fake alike)
			var hits: Array = ev.data.get("hits", [])
			# LT-104 §2.5: in the throwing tower def's FUSE look (a sold tower's too).
			effects.append({"kind": "blast", "from": ev.data["at"],
				"color": LookCatalog.blast_color(ev.data.get("def", "")),
				"accent": LookCatalog.blast_accent(ev.data.get("def", "")),  # LT-137 §3.1
				"radius": ev.data.get("radius", 0.0), "hit_pos": _hit_positions(hits),
				"seed": _fx_rng.randi(), "ttl": BLAST_SECONDS, "dur": BLAST_SECONDS})
		SimEvent.Type.DIED:
			if board.last_pos.has(ev.id):
				effects.append({"kind": "death", "from": board.last_pos[ev.id], "ttl": FLASH_SECONDS})
		SimEvent.Type.FAKE_DISSOLVED:
			if board.last_pos.has(ev.id):
				effects.append({"kind": "dissolve", "from": board.last_pos[ev.id],
					"ttl": FLASH_SECONDS})
		SimEvent.Type.TOWER_LIFTED:
			# LT-117: an arc from the old to the new cell centre; a Resonator beam keeps its
			# origin in the effect, so it is dropped (the tower is off for a while anyway).
			var grid := game.snapshot.map.grid
			effects.append({"kind": "lift", "from": grid.centre(ev.data["from"]),
				"to": grid.centre(ev.data["to"]), "ttl": LIFT_SECONDS, "dur": LIFT_SECONDS})
			_drop_beam(ev.id)
		SimEvent.Type.LEAKED:
			var lh := game.snapshot.map.lighthouse
			effects.append({"kind": "leak", "from": game.snapshot.map.lighthouse_centre(),
				"cell": lh, "ttl": FLASH_SECONDS})




## Ages the effects by `delta` seconds (a lobbed charge and a held beam follow sim time)
## and drops the expired ones. Board.tick_effects calls it once per frame.
func tick(delta: float) -> void:
	for fx in effects:
		if fx.has("end_tick") and game != null and game.snapshot != null:
			# LT-47: a lobbed charge lives in sim time (pause and x2 follow the clock).
			fx["ttl"] = delta + (float(fx["end_tick"] - game.snapshot.tick) - alpha) \
				/ SimTime.TICK_RATE
		fx["ttl"] -= delta
	effects = effects.filter(func(fx: Dictionary) -> bool: return fx["ttl"] > 0.0)


## The effect for one SHOT, or {} for a tower that draws no shot. Uses only the SHOT
## fields (to, hits, miss, astray) and the tower's stats, never what was hit (LT-12 §1).
## LT-104 §2.5: `kind` is the look row's `fx` (the builder and renderer pair, "" = none),
## `look` the look id (its cap), `color` the row's colour and `accent` its second colour
## when it has one (the renderers read them).
func _shot_fx(t: TowerRecord, data: Dictionary) -> Dictionary:
	var look := Board.shot_kind(t)
	var row := LookCatalog.row(look)
	var r: FxRenderer = _all.get(row["fx"])
	if r == null:
		return {}
	return r.shot_fx(self, t, data, look, row)


## LT-137: the generic effect of one SHOT of renderer `r` (kind `row.fx`): the shared fields,
## the LT-29 chain, then the astray substitution or the kind's own shape.
func base_shot_fx(t: TowerRecord, data: Dictionary, look: String, row: Dictionary,
		r: FxRenderer) -> Dictionary:
	var hits: Array = data.get("hits", [])
	var to: Vector2 = data["to"]
	var fx := {"kind": row["fx"], "look": look, "color": row["color"], "tower": t.id,
		"from": t.centre, "to": to, "end": to,
		"hits": hits.duplicate(), "hit_pos": _hit_positions(hits), "hit_air": _hit_air(hits),
		"target_air": _flies(data.get("target", 0)),  # LT-163: a miss ends at a flyer's altitude
		"miss": data.get("miss", false), "astray": data.get("astray", false),
		"seed": _fx_rng.randi(), "crit": data.get("crit", false)}
	if row.has("accent"):  # LT-137 §3.1: the look's second colour, copied once per SHOT
		fx["accent"] = row["accent"]
	var pulled: Array = data.get("pulled", [])
	if not pulled.is_empty():  # LT-29: chain from each pulled enemy back to the tower
		var chain := {}
		for id: int in pulled:
			var e := game.snapshot.enemy(id)
			if e != null:
				chain[id] = e.pos
		fx["chain"] = chain
	if fx["astray"] and hits.is_empty():
		# An empty astray shot lands off its aim point (LT-14); a wave tower fizzles there
		# with a small ring, not a full blast (LT-25 §3: fizzle_radius).
		fx["kind"] = "astray"
		fx["aim"] = to
		fx["to"] = astray_end(to)
		fx["end"] = fx["to"]
		fx["ttl"] = ASTRAY_SECONDS
		var fizzle := r.fizzle_radius()
		if fizzle >= 0.0:
			fx["radius"] = fizzle
	else:
		r.shape(self, fx, t, data)
	fx["dur"] = fx["ttl"]
	return fx


## LT-50: removes tower `tower_id`'s held beam, if any (a new SHOT replaces it).
func _drop_beam(tower_id: int) -> void:
	effects = effects.filter(func(fx: Dictionary) -> bool:
		return not (fx["kind"] == "beam" and fx.get("tower", -1) == tower_id))


## Appends an attack effect, keeping at most `cap` (MAX_FX_PER_TOWER by default; LT-104: the
## look row's cap) live ones per tower.
func _add_attack_fx(fx: Dictionary, cap := MAX_FX_PER_TOWER) -> void:
	if fx.is_empty():
		return
	var mine: Array[int] = []
	for i in effects.size():
		if effects[i].get("tower", -1) == fx["tower"]:
			mine.append(i)
	var drop := mine.size() - (cap - 1)
	for k in range(drop - 1, -1, -1):
		effects.remove_at(mine[k])
	effects.append(fx)


## LT-163: per entry of _hit_positions(hits), whether that enemy flies (_flies), so a
## shot's body end meets it at its altitude.
func _hit_air(hits: Array) -> Array[bool]:
	var out: Array[bool] = []
	for id: int in hits:
		if game.snapshot.enemy(id) != null or board.last_pos.has(id):
			out.append(_flies(id))
	return out


## LT-163: whether enemy `id` flies: its def while it is in the snapshot; once gone (killed by
## this shot), whether it was last drawn as a flyer (board.last_air).
func _flies(id: int) -> bool:
	var e := game.snapshot.enemy(id)
	return e.def.flying if e != null else board.last_air.has(id)


## Whether the `i`-th hit of `fx` flies (false past the list, or for fx without one).
static func _air(fx: Dictionary, i := 0) -> bool:
	var air: Array = fx.get("hit_air", [])
	return i < air.size() and air[i]


## Positions (cells) of the hit enemies at the shot's tick; real and fake alike.
func _hit_positions(hits: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for id: int in hits:
		var e := game.snapshot.enemy(id)
		if e != null:
			out.append(e.pos)
		elif board.last_pos.has(id):
			out.append(board.last_pos[id])
	return out


## A missed tracer ends beside its aim point and runs past it (LT-25 §3).
func _miss_end(from: Vector2, aim: Vector2) -> Vector2:
	var dir := (aim - from).normalized()
	var side := 1.0 if _fx_rng.randf() < 0.5 else -1.0
	return aim + dir.orthogonal() * side * TRACER_MISS_SIDE_CELLS + dir * TRACER_MISS_PAST_CELLS


## Seconds after the shot at which the harpoon head passes each hit position.
func _pass_times(from: Vector2, to: Vector2, pos: Array[Vector2]) -> Array[float]:
	var out: Array[float] = []
	var d := to - from
	var l2 := maxf(d.length_squared(), 0.0001)
	for p in pos:
		out.append(clampf((p - from).dot(d) / l2, 0.0, 1.0) * HARPOON_TRAVEL)
	return out


## An empty astray shot (LT-13 "hits an empty cell") lands next to its aim point, on a
## spot no drawn enemy covers, so it reads as "went astray". Presentation RNG only.
func astray_end(aim: Vector2) -> Vector2:
	var best := aim
	for attempt in 8:
		var p: Vector2 = aim + Vector2.from_angle(_fx_rng.randf() * TAU) \
			* _fx_rng.randf_range(ASTRAY_MIN_CELLS, ASTRAY_MAX_CELLS)
		best = p
		var clear := true
		for q: Vector2 in board.last_pos.values():
			if q.distance_to(p) < 0.6:
				clear = false
				break
		if clear:
			break
	return best


## LT-62 P1 / LT-90 F1: invisible (alpha WARMUP_ALPHA) draws in the board corner of each
## primitive the effects use with a width or as a polygon, so the renderer's first-use cost
## (a 350-1000 ms stall at the first tower shot) is paid before a shot needs it. _draw calls
## this on every frame until an effect has drawn each of these primitive kinds for real
## (_line_drawn, _polyline_drawn, _polygon_drawn), and it draws only the kinds still cold.
## Not timed: the startup frames, before the window is up, do not pay the cost (LT-90), so
## the warm-up must still be running once the window is presented. Presentation only.
## LT-92 / LT-123: every draw lies inside WARMUP_RECT. It draws unlit in the first game frame
## (Lighting's WarmLight still hidden) and lit in the next Lighting.WARM_FRAMES (the light
## shown over that rect), so both variant sets compile at boot, not when the beam's rect
## first reaches this corner at night (frame C) nor in the frame after the light is freed.
## LT-128 (S11 F3): it draws on _warm_ci when set (draw_ground under b2), else on this item.
func _draw_warmup() -> void:
	var ci: CanvasItem = self if _warm_ci == null else _warm_ci
	var c := Color(LookCatalog.color("tracer"), WARMUP_ALPHA)
	if not _line_drawn:
		ci.draw_line(Vector2(2, 2), Vector2(6, 2), c, 2.0)
	if not _polyline_drawn:
		ci.draw_polyline(PackedVector2Array([Vector2(2, 4), Vector2(4, 5), Vector2(6, 4)]), c, 3.0)
	if not _polygon_drawn:
		ci.draw_colored_polygon(PackedVector2Array([Vector2(2, 6), Vector2(6, 6), Vector2(4, 8)]), c)


## LT-126 (LT-64 §1.2) roles: shots between figures (astray, tracer, harpoon, the shell's
## flight, smoke and muzzle, the charge arc and stick, the LT-117 lift arc) are U/H and take
## view.project (or the anchors); this is the upright pass, over the figures. The ground
## halves are draw_ground's.
func _draw_effects() -> void:
	for fx in effects:
		var r: FxRenderer = _up.get(fx["kind"])
		if r != null:
			r.draw(self, fx, null)


## LT-128 §1 / §8: the ground pass on `ci` (the GroundFxLayer), under every figure: ground
## fx (death mark, dissolve, leak, wave, beam, banish, blast; every view.ring) take
## view.ground only, and the ground halves of the mixed effects (astray ring, shell impact,
## charge shadow and radius, lift landing ring). It runs after EntityLayer._draw in a frame
## (Board._draw). LT-128 (S11 F3): it first runs the warm-up on `ci`, inside WARMUP_RECT of
## the ground (under the WarmLight in the SubViewport), when `ci` is in another viewport
## than this layer (a Game's Board3D); a Board without one shares this canvas, so the one
## warm-up in _draw covers it.
func draw_ground(ci: CanvasItem) -> void:
	if not has_sim():
		return
	if ci.get_viewport() != get_viewport() \
			and not (_line_drawn and _polyline_drawn and _polygon_drawn):
		_warm_ci = ci
		_draw_warmup()
		_warm_ci = null
	for fx in effects:
		var r: FxRenderer = _ground.get(fx["kind"])
		if r != null:
			r.draw(self, fx, ci)


## LT-128 I2: the tower end of a shot line, where the shooting tower's glyph is drawn
## (EntityLayer.tower_anchor of the cell holding `from_cells`, the tower's centre). LT-213:
## the muzzle of its card (EntityLayer.muzzle_at), tower_anchor without art.
func _tower_end(from_cells: Vector2) -> Vector2:
	return board.entity_layer.muzzle_at(view.grid.cell_at(from_cells))


## LT-249 §1.6: a muzzle flash at `at` (board px) firing along `dir`: a core disc of radius
## r * (0.6 + 0.4 k) and a forward tongue (FLASH_TONGUE r long, FLASH_TONGUE_BASE r wide) in
## `col` at alpha `k` (1 at the shot, 0 at its end; nothing at 0). `r_cells`: the core radius.
## LT-258: the tongue is the polygon kind _draw_warmup warms, so it marks _polygon_drawn; the
## filled disc is not a warmed kind (LT-90 `tracercircle`: a muzzle draw_circle does not stall).
func draw_muzzle_flash(at: Vector2, dir: Vector2, r_cells: float, col: Color, k: float) -> void:
	if k <= 0.0:
		return
	var r := view.cells_to_px(r_cells)
	var c := Color(col, k)
	draw_circle(at, r * (0.6 + 0.4 * k), c)
	var d := dir.normalized()
	if d == Vector2.ZERO:
		return
	var w := d.orthogonal() * r * FLASH_TONGUE_BASE * 0.5
	draw_colored_polygon(PackedVector2Array([at + w, at + d * r * FLASH_TONGUE, at - w]), c)
	_polygon_drawn = true


## LT-249 (review M1): the muzzle shot effect `fx` leaves from: _tower_end at the effect's
## first draw, latched in `fx` (as an offset from the cell's tower_anchor in cells at figure
## scale, so zoom keeps it on the tower), so smoke, flight and rope stay where the shot was fired
## while the barrel turns on towards the next target.
func shot_origin(fx: Dictionary) -> Vector2:
	var el := board.entity_layer
	var cell := view.grid.cell_at(fx["from"])
	var unit := view.cells_to_px(view.figure_scale(fx["from"]))
	var base := el.tower_anchor(cell)
	if not fx.has("muzzle_off"):
		fx["muzzle_off"] = (_tower_end(fx["from"]) - base) / unit if unit > 0.0 else Vector2.ZERO
	return base + (fx["muzzle_off"] as Vector2) * unit


## LT-128 I2: the body end of a shot line at ground point `p` (cells), where the hit body is
## drawn (EntityLayer.body_anchor; LT-163: figure_anchor, at its altitude when `flying`).
func _body_end(p: Vector2, flying := false) -> Vector2:
	return board.entity_layer.figure_anchor(p, flying)


## The LT-14 astray waver (5 px, 3 half-waves) from a to b (pixels), phase from `key`.
func _waver_points(a: Vector2, b: Vector2, key: int) -> PackedVector2Array:
	return _wave_points(a, b, float(key % 1000) * 0.01, 3.0, 5.0, 8)


## A polyline from a to b bent by `half_waves` half-sines of `amp` px, pinned at both ends.
func _wave_points(a: Vector2, b: Vector2, phase: float, half_waves: float, amp: float,
		segs: int) -> PackedVector2Array:
	var n := (b - a).orthogonal().normalized()
	var pts := PackedVector2Array()
	for i in segs + 1:
		var k := float(i) / segs
		var off := sin(k * PI * half_waves + phase) * amp * sin(k * PI)
		pts.append(a.lerp(b, k) + n * off)
	return pts


func _elapsed(fx: Dictionary) -> float:
	return fx["dur"] - fx["ttl"]


## LT-128 I1: a point of an arc at k in [0, 1] from ground point `from` to `to` (cells),
## lifted by a parabola peaking `h_peak` cells high at the middle: a real height through
## view.project, so it foreshortens with the view and never bends sideways.
## LT-163 (LT-149 §4.4): it starts and ends on the surfaces under `from` and `to` (the lift
## is over the straight line between them), not on the surface under each point, so it does
## not jump at a coast. A view without its map: both are 0.
func arc_point(from: Vector2, to: Vector2, h_peak: float, k: float) -> Vector2:
	var base := lerpf(view.surface_h(from), view.surface_h(to), k)
	return view.project(from.lerp(to, k), base + h_peak * 4.0 * k * (1.0 - k))
