class_name RiftLayer
extends BoardLayer
## LT-194 §5 (LT-192, LT-168 §6.2 T10, owner Q4): the rifts. Upright, drawn before EntityLayer
## (creatures stand in front of it): a count badge per row of snapshot.rifts, constant screen
## size, at the row's anchor cell. On the ground (GroundRiftLayer, right after RouteLayer): a
## zigzag crack across each site cell; while the rifts are OPEN it widens into a sliver by
## rift_progress. A lit site draws a half-length crack in the light's tint and a lit badge
## frame; its count is the snapshot's (already halved by the sim, never computed here). The
## 0-site row (LT-192/S4: {route, counts, lit: false}, no "cell") has no crack; its badge sits
## on the route's entry cell with a grey frame ("they come from the edge"). By day the rows
## are the live preview, by night the frozen ones: the same drawing. The events drive
## presentation only, as FloodLayer: RIFT_PLANNED a fresh day, RIFT_OPENED a short pulse,
## RIFT_CLOSED {cut} a fade of the rows drawn last (the dawn clears the snapshot before the
## event reaches the view). Reads the sim; writes nothing.

const COLOR_CRACK := Color(0.35, 0.10, 0.45)  ## an unlit crack, dark violet
const COLOR_CRACK_LIT := Color(0.95, 0.85, 0.55)  ## a lit crack and badge frame (light's tint)
const COLOR_BADGE_BG := Color(0.07, 0.04, 0.09, 0.85)  ## the badge plate
const COLOR_BADGE_FRAME := Color(0.55, 0.25, 0.65)  ## an unlit site's badge frame
const COLOR_BADGE_EDGE := Color(0.62, 0.62, 0.62)  ## the 0-site row's frame (never lit)
const COLOR_BADGE_TEXT := Color(0.95, 0.92, 0.98)
const CRACK_W := 3.0  ## px, an unlit crack's line
const CRACK_W_LIT := 2.0  ## px, a lit crack's line
const SLIVER_W := 10.0  ## px, an unlit crack fully open (OPEN, from progress OPEN_FULL_AT)
const OPEN_FULL_AT := 0.25  ## rift_progress at which the open sliver reaches full width
const LIT_OPEN_RATIO := 0.5  ## a lit sliver's width / an unlit one's
const RIM_W := 2.0  ## px, the light rim round a lit open sliver
const CRACK_CELLS := 0.8  ## a crack's length across the cell (cells); lit: half of it
const ZIG_CELLS := 0.12  ## the zigzag's sideways amplitude (cells)
const CRACK_POINTS := 5
const BADGE_OFFSET := Vector2(0, -18)  ## the badge centre above the anchor's centre (px)
const BADGE_FONT := 13
const BADGE_PAD := Vector2(5, 2)  ## px round the number
const BADGE_RADIUS := 4
const BADGE_FRAME_W := 2  ## px
const OPEN_PULSE_S := 0.6  ## how long the RIFT_OPENED pulse lasts (s)
const PULSE_LIGHTEN := 0.35  ## how much the pulse lightens badges and cracks at its start
const CUT_FADE_S := 0.6  ## how long cut rifts (dawn before they closed) take to fade (s)
const _SALT := 7919

var _pulse_t := 0.0  ## seconds left of the open pulse
var _fade_t := 0.0  ## seconds left of the cut fade
## The rows drawn last frame, with their phase and progress, kept for the cut fade. The array
## is the snapshot's own (replaced by the sim, never mutated), so holding it is safe.
var _held: Array[Dictionary] = []
var _held_phase := SimEnums.RiftPhase.NONE
var _held_progress := 0.0
var _badge_box := StyleBoxFlat.new()  ## reused by every badge (colours set per badge)


## RIFT_PLANNED: a fresh day (no pulse, no fade, nothing held). RIFT_OPENED: the open pulse.
## RIFT_CLOSED: cut with rows held -> fade them; else drop them. Every other event is ignored.
func on_event(ev: SimEvent) -> void:
	match ev.type:
		SimEvent.Type.RIFT_PLANNED:
			_pulse_t = 0.0
			_fade_t = 0.0
			_clear_held()
		SimEvent.Type.RIFT_OPENED:
			_pulse_t = OPEN_PULSE_S
		SimEvent.Type.RIFT_CLOSED:
			_pulse_t = 0.0
			var cut: bool = ev.data.get("cut", false)
			_fade_t = CUT_FADE_S if cut and not _held.is_empty() else 0.0
			if _fade_t <= 0.0:
				_clear_held()


## Ages the pulse and the fade by `delta` seconds and holds the rows shown now (for a cut fade
## on a later frame). Board.tick_effects calls it once per frame.
func tick(delta: float) -> void:
	_pulse_t = maxf(_pulse_t - delta, 0.0)
	if _fade_t > 0.0:
		_fade_t = maxf(_fade_t - delta, 0.0)
		if _fade_t <= 0.0:
			_clear_held()
		return
	if not has_sim():
		return
	var s := game.snapshot
	if s.rifts.is_empty():
		_clear_held()
		return
	_held = s.rifts
	_held_phase = s.rift_phase
	_held_progress = s.rift_progress


## The rows drawn now: the snapshot's while it has any, else the held ones during a cut fade,
## else none.
func rows_shown() -> Array[Dictionary]:
	if has_sim() and not game.snapshot.rifts.is_empty():
		return game.snapshot.rifts
	if _fade_t > 0.0:
		return _held
	return []


## The cell a row's badge sits on: its site cell, or (the 0-site row) the entry of its route
## (entries[i] <-> route_ids[i]); BoardView.OFF_BOARD when the route is unknown (skipped).
static func anchor_cell(m: MapDef, row: Dictionary) -> Vector2i:
	if row.has("cell"):
		return row["cell"]
	var i := m.route_ids.find(String(row.get("route", "")))
	if i < 0 or i >= m.entries.size():
		return BoardView.OFF_BOARD
	return m.entries[i]


## The badge's number: the sum of the row's counts (type -> int), as the snapshot gives them.
static func badge_text(row: Dictionary) -> String:
	var n := 0
	var counts: Dictionary = row.get("counts", {})
	for k: Variant in counts:
		n += int(counts[k])
	return str(n)


## The crack's width (px) for a lit or unlit site at rift `phase` and `progress`: a line
## (CRACK_W, lit CRACK_W_LIT) while planned or frozen; OPEN widens it to SLIVER_W by
## progress OPEN_FULL_AT and holds it (lit: LIT_OPEN_RATIO of that, never under its line);
## no rift (closed): 0.
static func crack_width(lit: bool, phase: int, progress: float) -> float:
	match phase:
		SimEnums.RiftPhase.PLANNED, SimEnums.RiftPhase.FROZEN:
			return CRACK_W_LIT if lit else CRACK_W
		SimEnums.RiftPhase.OPEN:
			var f := clampf(progress / OPEN_FULL_AT, 0.0, 1.0)
			var w := lerpf(CRACK_W, SLIVER_W, f)
			return maxf(CRACK_W_LIT, w * LIT_OPEN_RATIO) if lit else w
	return 0.0


## The crack's points (cells) across `cell` centred on `centre`: CRACK_POINTS points along a
## hashed direction, alternately offset sideways by a hashed amount; `length` cells long.
static func crack_points(cell: Vector2i, centre: Vector2, length: float) -> PackedVector2Array:
	var a := _unit(cell, 0) * PI
	var dir := Vector2(cos(a), sin(a))
	var side := Vector2(-dir.y, dir.x)
	var out := PackedVector2Array()
	for i in CRACK_POINTS:
		var t := float(i) / (CRACK_POINTS - 1) - 0.5
		var zig := 0.0
		if i > 0 and i < CRACK_POINTS - 1:
			zig = ZIG_CELLS * (0.5 + 0.5 * _unit(cell, i)) * (1.0 if i % 2 == 1 else -1.0)
		out.append(centre + dir * (t * length) + side * zig)
	return out


## A value in [0, 1) hashed from `cell` and `k` (presentation only, no sim RNG).
static func _unit(cell: Vector2i, k: int) -> float:
	return float(hash([cell.x, cell.y, k, _SALT]) % 10007) / 10007.0


## The ground half (GroundRiftLayer): a crack on each site row's cell.
func draw_ground(ci: CanvasItem) -> void:
	if not has_sim():
		return
	var rows := rows_shown()
	if rows.is_empty():
		return
	var live := not game.snapshot.rifts.is_empty()
	var phase: int = game.snapshot.rift_phase if live else _held_phase
	var progress: float = game.snapshot.rift_progress if live else _held_progress
	var a := 1.0 if live else _fade_t / CUT_FADE_S
	var lighten := _lighten()
	var grid := view.grid
	for row in rows:
		if not row.has("cell"):
			continue
		var cell: Vector2i = row["cell"]
		if not grid.contains(cell):
			continue
		var lit: bool = row.get("lit", false)
		var w := crack_width(lit, phase, progress)
		if w <= 0.0:
			continue
		var length := CRACK_CELLS * (0.5 if lit else 1.0)
		var pts := PackedVector2Array()
		for p in crack_points(cell, grid.centre(cell), length):
			pts.append(view.ground(p))
		var col := (COLOR_CRACK_LIT if lit else COLOR_CRACK).lightened(lighten)
		col.a *= a
		if lit and phase == SimEnums.RiftPhase.OPEN:  # the light rim round a lit sliver
			var rim := COLOR_CRACK_LIT.lightened(lighten)
			rim.a *= a
			ci.draw_polyline(pts, rim, w + 2.0 * RIM_W, true)
			col = COLOR_CRACK.lightened(lighten)
			col.a *= a
		ci.draw_polyline(pts, col, w, true)


## Upright: a count badge per row at its anchor (constant screen size, readable at the
## overview).
func _draw() -> void:
	if not has_sim():
		return
	var rows := rows_shown()
	if rows.is_empty():
		return
	var m := game.snapshot.map
	var a := 1.0 if not game.snapshot.rifts.is_empty() else _fade_t / CUT_FADE_S
	var lighten := _lighten()
	var font := ThemeDB.fallback_font
	for row in rows:
		var cell := anchor_cell(m, row)
		if not m.grid.contains(cell):
			continue
		var text := badge_text(row)
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT)
		var box := Rect2(view.cell_centre(cell) + BADGE_OFFSET - (size * 0.5 + BADGE_PAD),
			size + BADGE_PAD * 2.0)
		var frame := COLOR_BADGE_FRAME
		if not row.has("cell"):
			frame = COLOR_BADGE_EDGE
		elif row.get("lit", false):
			frame = COLOR_CRACK_LIT
		var sb := _badge_box
		sb.bg_color = Color(COLOR_BADGE_BG.lightened(lighten), COLOR_BADGE_BG.a * a)
		sb.border_color = Color(frame.lightened(lighten), frame.a * a)
		sb.set_border_width_all(BADGE_FRAME_W)
		sb.set_corner_radius_all(BADGE_RADIUS)
		sb.anti_aliasing = true
		draw_style_box(sb, box)
		var base := Vector2(box.position.x + BADGE_PAD.x,
			box.position.y + BADGE_PAD.y + font.get_ascent(BADGE_FONT))
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, BADGE_FONT,
			Color(COLOR_BADGE_TEXT, COLOR_BADGE_TEXT.a * a))


## The open pulse's lightening now (PULSE_LIGHTEN at its start, 0 when over).
func _lighten() -> float:
	return PULSE_LIGHTEN * (_pulse_t / OPEN_PULSE_S)


func _clear_held() -> void:
	_held = []
	_held_phase = SimEnums.RiftPhase.NONE
	_held_progress = 0.0
