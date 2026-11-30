class_name SanityBar
extends Control
## LT-14 HUD sanity bar (GDD §9): fill = sanity / max, a mark at each threshold boundary
## from sanity.json, the value and state name on top. While Fraying (and in Madness) the
## bar is drawn distorted: torn slices, a wobbling fill edge and glitch stripes. Only the
## drawing moves; the control's rect never does. Reads sim state, never changes it.
## LT-23: the part of the bar held by occult reserves (cap..max) is a dark hatched block at
## the right end, and the label reads "Sanity n / cap" while the cap is below max.
## LT-121: in madness under exit rule "recover" an exit mark sits at exit_target() and the
## label reads "Sanity n / target to recover".

const SIZE := Vector2(190, 26)
const STATE_NAMES: PackedStringArray = ["Lucid", "Whispers", "Fraying", "Madness"]
const COLOR_BACK := Color(0.05, 0.05, 0.07)
const COLOR_FRAME := Color(0.55, 0.55, 0.6)
const COLOR_MARK := Color(0.9, 0.9, 0.95, 0.85)
const COLOR_EXIT_MARK := Color(0.35, 0.95, 0.55)  ## LT-121: the recover target mark
const MARK_TICK := 5.0  ## LT-28: px a threshold tick reaches into the bar from each edge
const COLOR_RESERVED := Color(0.13, 0.07, 0.16)  ## LT-23: reserved block
const COLOR_HATCH := Color(0.42, 0.28, 0.48, 0.9)  ## LT-23: its hatching
const HATCH_STEP := 6.0  ## px between hatch lines
const STATE_COLORS: Array[Color] = [
	Color(0.55, 0.75, 0.95),  # Lucid
	Color(0.80, 0.78, 0.45),  # Whispers
	Color(0.85, 0.45, 0.20),  # Fraying
	Color(0.65, 0.05, 0.10),  # Madness
]
const SLICES := 12
## Visual tunables for the Fraying look.
@export var tear_px := 1.5  ## vertical slice offset
@export var edge_wobble_px := 4.5  ## fill edge wobble
@export var glitch_rate := 9.0  ## new glitch pattern per second

var ctx: UiContext  ## LT-136: set by the Hud before the bar enters the tree
var redraw_count := 0  ## LT-78 §8 B1: redraws asked for (Hud groups and the torn animation)
var _time := 0.0
var _rng := RandomNumberGenerator.new()  ## presentation-only


func _ready() -> void:
	custom_minimum_size = SIZE
	mouse_filter = Control.MOUSE_FILTER_PASS  # LT-120: hovered for the Hud's tooltip
	set_process(false)  # LT-78 Q3: the Hud turns the animation on (set_distorted)


## LT-78 Q3: the torn-fill animation; processing only while Fraying or mad (set_distorted).
func _process(delta: float) -> void:
	_time += delta
	redraw()


## LT-78: the Hud's sanity group runs the animation only while the bar is drawn torn.
func set_distorted(on: bool) -> void:
	set_process(on)


## LT-78: a redraw, counted (§8 B1).
func redraw() -> void:
	redraw_count += 1
	queue_redraw()


## Sanity as a 0..1 fill.
func fill_ratio() -> float:
	var s := ctx.snapshot
	return clampf(s.sanity / ctx.config.sanity.max_sanity, 0.0, 1.0)


## The sanity cap (LT-23) as a 0..1 position: the reserved block starts here.
func cap_ratio() -> float:
	return clampf(ctx.snapshot.sanity_cap / ctx.config.sanity.max_sanity, 0.0, 1.0)


## "Sanity n  State", or "Sanity n / cap  State" while reserves hold part of the bar;
## "Sanity n / target to recover" while recovering from madness (LT-121; not at cap 0).
func label_text() -> String:
	var s := ctx.snapshot
	if exit_ratio() > 0.0:
		return "Sanity %d / %d to recover" % [roundi(s.sanity), roundi(ctx.reader.exit_target())]
	var st := STATE_NAMES[int(s.sanity_state)]
	if s.sanity_cap < ctx.config.sanity.max_sanity:
		return "Sanity %d / %d  %s" % [roundi(s.sanity), roundi(s.sanity_cap), st]
	return "Sanity %d  %s" % [roundi(s.sanity), st]


## Threshold boundaries to mark, as 0..1 positions (each state's `min`, except 0).
func mark_ratios() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var cfg := ctx.config.sanity
	for st in SanityConfig.STATES:
		var m := cfg.thresholds[st].min_sanity / cfg.max_sanity
		if m > 0.02:
			out.append(m)
	return out


## LT-121: the recover target as a 0..1 position while recovering from madness; 0 (no
## mark) otherwise, and at cap 0 where there is no target to climb to.
func exit_ratio() -> float:
	if not ctx.reader.recover_applies():
		return 0.0
	return clampf(ctx.reader.exit_target() / ctx.config.sanity.max_sanity, 0.0, 1.0)


func _draw() -> void:
	if ctx == null:
		return
	var s := ctx.snapshot
	var st := int(s.sanity_state)
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, COLOR_BACK)
	var fill := r.size.x * fill_ratio()
	var color := STATE_COLORS[st]
	var torn := st >= SimEnums.SanityState.FRAYING
	if torn:
		_draw_torn_fill(r, fill, color, st == SimEnums.SanityState.MADNESS)
	else:
		draw_rect(Rect2(r.position, Vector2(fill, r.size.y)), color)
	_draw_reserved(r, r.size.x * cap_ratio())
	for m in mark_ratios():
		var x := r.size.x * m
		# LT-28: edge ticks only, so a mark never crosses the label in the middle.
		draw_line(Vector2(x, -3), Vector2(x, MARK_TICK), COLOR_MARK, 2.0)
		draw_line(Vector2(x, r.size.y - MARK_TICK), Vector2(x, r.size.y + 3), COLOR_MARK, 2.0)
	var exit := exit_ratio()
	if exit > 0.0:
		# LT-121: taller than a threshold tick and in its own colour, edges only as LT-28.
		var xe := r.size.x * exit
		draw_line(Vector2(xe, -5), Vector2(xe, MARK_TICK + 2), COLOR_EXIT_MARK, 3.0)
		draw_line(Vector2(xe, r.size.y - MARK_TICK - 2), Vector2(xe, r.size.y + 5),
			COLOR_EXIT_MARK, 3.0)
	draw_rect(r, COLOR_FRAME, false, 1.0)
	var text := label_text()
	var font := ThemeDB.fallback_font
	var pos := Vector2(6, r.size.y * 0.5 + 5)
	# A black outline keeps the label readable where threshold marks and hatching cross it.
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


## LT-23: the reserved part (x_cap..right end) as a dark block with diagonal hatching,
## drawn over the fill so a wobbling torn edge never shows inside it.
func _draw_reserved(r: Rect2, x_cap: float) -> void:
	if x_cap >= r.size.x - 0.5:
		return
	var h := r.size.y
	draw_rect(Rect2(Vector2(x_cap, 0), Vector2(r.size.x - x_cap, h)), COLOR_RESERVED)
	var x0 := x_cap - h
	while x0 < r.size.x:
		# Line from (x0, h) to (x0 + h, 0), clipped to x_cap..r.size.x.
		var a := Vector2(x0, h)
		var b := Vector2(x0 + h, 0)
		if a.x < x_cap:
			a = Vector2(x_cap, h - (x_cap - x0))
		if b.x > r.size.x:
			b = Vector2(r.size.x, h - (r.size.x - x0))
		if b.x > a.x:
			draw_line(a, b, COLOR_HATCH, 1.5)
		x0 += HATCH_STEP
	draw_line(Vector2(x_cap, 0), Vector2(x_cap, h), COLOR_FRAME, 1.0)


## Fraying / Madness: the fill is drawn as vertical slices that tear up and down, its end
## wobbles, and a few glitch stripes cross it. Seeded per glitch step: steady for ~0.1 s.
func _draw_torn_fill(r: Rect2, fill: float, color: Color, mad: bool) -> void:
	_rng.seed = int(floor(_time * glitch_rate)) + 7919
	var strength := 1.6 if mad else 1.0
	var edge := clampf(fill + _rng.randf_range(-1.0, 1.0) * edge_wobble_px * strength,
		0.0, r.size.x)
	var w := r.size.x / SLICES
	for i in SLICES:
		var x0 := i * w
		if x0 >= edge:
			break
		var dy := _rng.randf_range(-1.0, 1.0) * tear_px * strength
		var c := color
		if _rng.randf() < 0.18:
			c = c.lightened(0.35)
		draw_rect(Rect2(Vector2(x0, dy), Vector2(minf(w, edge - x0), r.size.y)), c)
	var stripes := 4 if mad else 2
	for i in stripes:
		var y := _rng.randf_range(0.0, r.size.y)
		var gx := _rng.randf_range(0.0, r.size.x * 0.8)
		draw_rect(Rect2(Vector2(gx, y), Vector2(_rng.randf_range(10, 50), 2)),
			Color(0.9, 0.1, 0.3, 0.7) if mad else Color(0.3, 0.9, 0.8, 0.6))
