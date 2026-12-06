class_name BoardCamera
extends RefCounted
## LT-66 §6.2-§6.3: turns input into the board's pan (BoardView.pan). Owned by Board, which
## forwards non-left mouse events, pan gestures and keys, and calls tick() once per frame.
## Every pan goes through BoardView.clamp_pan for the visible rect V (play_rect minus the
## overlay while it shows, set by SidePanel.sync_visible). No zoom in flat mode (§6.4).
## Inputs: arrows / WASD held (KEY_SPEED), right or middle drag (1:1), wheel (vertical) and
## Shift+wheel or wheel left/right (horizontal) one cell per notch, trackpad pan gesture, and
## edge pan: 16 px strips along the inside edges of V, after a dwell. A left click never pans.
## Ease (§6.3): when V changes the clamped target is reached over EASE_SECONDS, driven only by
## tick's delta (no Tween, no wall clock); any user pan cancels it.
## LT-128 §4 (b2, view.proj set): the pan is the camera target on the ground and the camera
## zooms (owner Q1: Ctrl/Cmd+wheel, pinch, +/-; the plain wheel still pans). fit() sets the
## zoom-1 distance for V; distance = d_fit / zoom; every target goes through
## view.clamp_target. A screen pan d at a point `at` moves the target by the ground delta
## unproject(at - d) - unproject(at), so the ground under the cursor follows a drag and keys,
## edge and wheel keep their px speeds at V's centre. Flat mode never zooms.
## LT-194 §2 (b2, two-front map): zoom 1 fits `fit_rect` (the active side plus the spine
## column, FrontView.fit_rect) instead of the whole map; pan bounds stay the whole map, so
## the player can pan over the other side. follow() moves to a new side's fit over
## DAWN_EASE_SECONDS (Board.follow_front at BUILD_STARTED, only when the side changes; the
## HUD's front button forces it). Zoom goes down to zoom_min (the whole map fits V: the
## overview); a wheel notch or key snaps zoom 1 <-> zoom_min, a pinch stays continuous.
## One-front maps keep an empty fit_rect and zoom_min 1: unchanged.

const KEY_SPEED := 640.0  ## px/s while an arrow or WASD key is held
const EDGE_SPEED := 480.0  ## px/s while the cursor dwells in an edge strip
const EDGE_PX := 16.0  ## edge strip width inside V
const EDGE_DWELL := 0.3  ## seconds in a strip before it pans (crossing it does not)
const EASE_SECONDS := 0.25  ## owner Q5
const DAWN_EASE_SECONDS := 0.8  ## LT-194 D2: the ease to a new side's fit (follow)
const WHEEL_CELLS := 1.0  ## one wheel notch pans one cell
const REVEAL_CELLS := 0.5  ## auto-reveal brings this far around the point into V
const ZOOM_MAX := 2.5  ## LT-128 §4: zoom in [1, ZOOM_MAX], distance = d_fit / zoom
const ZOOM_STEP := 1.25  ## zoom factor per wheel notch or +/- press
const ZOOM_KEYS := {KEY_EQUAL: 1, KEY_PLUS: 1, KEY_KP_ADD: 1, KEY_MINUS: -1, KEY_KP_SUBTRACT: -1}

## Held key -> the direction the view looks (Right = see more to the right).
const KEY_DIRS := {
	KEY_LEFT: Vector2.LEFT, KEY_A: Vector2.LEFT,
	KEY_RIGHT: Vector2.RIGHT, KEY_D: Vector2.RIGHT,
	KEY_UP: Vector2.UP, KEY_W: Vector2.UP,
	KEY_DOWN: Vector2.DOWN, KEY_S: Vector2.DOWN,
}

var view: BoardView
var visible_rect: Rect2  ## V: where the map is seen (screen, base units)
var _held: Dictionary[int, bool] = {}  ## keycodes of held pan keys
var _edge_dir := Vector2.ZERO  ## the strip the cursor is in (look direction), ZERO if none
var _edge_t := 0.0  ## seconds the cursor has been in that strip
var _easing := false
var _ease_from := Vector2.ZERO
var _ease_to := Vector2.ZERO
var _ease_t := 0.0  ## 0..1 progress of the ease
var zoom := 1.0  ## LT-128 (b2): the zoom the camera is at or easing to
var d_fit := 0.0  ## LT-128 (b2): the zoom-1 distance for V (fit)
var _ease_d_from := 0.0  ## b2: the distance the ease starts from
var _ease_d_to := 0.0  ## b2: the distance it ends at
var _ease_secs := EASE_SECONDS  ## b2: the running ease's length (LT-194: follow is longer)
## LT-194 §2.1 (b2): the zoom-1 fit rect (cells); empty = the whole map (one-front).
var fit_rect := Rect2()
var zoom_min := 1.0  ## LT-194 §2.3 (b2): d_fit / d_whole, < 1 when fit_rect is narrower
var _fit_target := Vector2.ZERO  ## LT-194 (b2): the target centring fit_rect in V (_refit)
var _on_fit := false  ## LT-194 (b2): true after fit() / follow(), false after a pan or zoom


func _init(p_view: BoardView) -> void:
	view = p_view
	visible_rect = BoardView.play_rect()


## True while an ease (§6.3) is running.
func easing() -> bool:
	return _easing


## Sets V. When the clamped pan for the new V differs from the pan, eases to it.
## LT-128 §4 (b2): refits for the new V and eases the target and distance at this zoom.
func set_visible_rect(v: Rect2) -> void:
	if v == visible_rect:
		return
	visible_rect = v
	if b2():
		var goal_t := _goal_target()
		var at_min := zoom < 1.0 and zoom <= zoom_min  # LT-194: the overview stays one
		_refit()
		if at_min or zoom < zoom_min:
			zoom = zoom_min
		var d := d_fit / zoom
		if _on_fit:  # LT-194: keep the side centred in the new V
			goal_t = _fit_target
		_ease_b2(_clamp_at(goal_t, d), d)
		return
	var from := view.pan
	var target := view.clamp_pan(from, v)
	if target == from:
		_easing = false
		return
	_easing = true
	_ease_from = from
	_ease_to = target
	_ease_t = 0.0


## A user pan by `d` (screen px): cancels any ease and applies the clamp at once.
## LT-128 (b2): the ground moves by d at screen point `at` (default V's centre); a zoom ease
## it cancels ends at its distance at once.
func pan_by(d: Vector2, at := Vector2.INF) -> void:
	if b2():
		var dist := _ease_d_to if _easing else view.proj.distance
		_easing = false
		_on_fit = false
		view.set_target(_clamp_at(_moved_target(d, at, dist), dist), dist)
		return
	_easing = false
	view.set_pan(view.clamp_pan(view.pan + d, visible_rect))


## LT-128: true under the angled view (view.proj set).
func b2() -> bool:
	return view.proj != null


## LT-128 §4 (b2): zoom 1 at once: the fit distance for V and the clamped (fit) target.
## Board calls it when the map changes; Game at boot. LT-194: the target centres fit_rect
## (Board.fit_front sets it first); on a one-front map that is the whole map, as before.
func fit() -> void:
	if not b2():
		return
	_easing = false
	zoom = 1.0
	_refit()
	view.set_target(_clamp_at(_fit_target, d_fit), d_fit)
	_on_fit = true


## LT-194 §2.2 (b2 only): fits the rect `r` (cells; empty = the whole map) at zoom 1, eased
## over DAWN_EASE_SECONDS when `ease`, else at once. When `r` is the current fit_rect and not
## `force`, nothing happens (owner Q1: the same side keeps the player's pan and zoom); so a
## one-front map (both empty) never moves at dawn.
func follow(r: Rect2, ease: bool, force := false) -> void:
	if not b2():
		return
	if r == fit_rect and not force:
		return
	fit_rect = r
	zoom = 1.0
	_refit()
	var t := _clamp_at(_fit_target, d_fit)
	if ease:
		_ease_b2(t, d_fit, DAWN_EASE_SECONDS)
	else:
		_easing = false
		view.set_target(t, d_fit)
	_on_fit = true


## LT-194 (b2): the rect zoom 1 fits: fit_rect when it has an area, else the whole map.
func _fit_bounds() -> Rect2:
	return fit_rect if fit_rect.has_area() else view.grid.bounds()


## LT-128 §4 (b2): multiplies the zoom by `factor` (clamped to [1, ZOOM_MAX]) towards the
## screen point `at`: the ground under it stays under it. Eased over EASE_SECONDS unless
## `ease` is false (a pinch). No-op in flat mode.
## LT-194 §2.3: the lower bound is zoom_min (1 on a one-front map). A notch or key (`ease`)
## out from zoom <= 1 snaps to zoom_min (the overview), in from zoom < 1 snaps to 1; a pinch
## stays continuous in [zoom_min, ZOOM_MAX].
func zoom_by(factor: float, at: Vector2, ease := true) -> void:
	if not b2():
		return
	var z := clampf(zoom * factor, zoom_min, ZOOM_MAX)
	if ease and factor < 1.0 and zoom <= 1.0:
		z = zoom_min
	elif ease and factor > 1.0 and zoom < 1.0:
		z = 1.0
	if z == zoom:
		return
	_on_fit = false
	var p := view.proj
	var keep_t := p.target
	var keep_d := p.distance
	p.target = _goal_target()  # zoom from where the running ease ends
	p.distance = d_fit / zoom
	var before := view.unproject(at)
	p.distance = d_fit / z
	var t := p.target + before - view.unproject(at)
	p.target = keep_t
	p.distance = keep_d
	zoom = z
	var d := d_fit / z
	if ease:
		_ease_b2(_clamp_at(t, d), d)
	else:
		_easing = false
		view.set_target(_clamp_at(t, d), d)


## b2: the target the camera is at, or easing to.
func _goal_target() -> Vector2:
	return _ease_to if _easing else view.proj.target


## b2: d_fit for V (BoardProjection.fit); the target and distance are restored.
## LT-194: fits _fit_bounds() (fit_rect or the whole map) and keeps the target that centres
## it (_fit_target); zoom_min is d_fit over the whole map's fit distance (1 when the same).
func _refit() -> void:
	var p := view.proj
	var keep_t := p.target
	var keep_d := p.distance
	var top := view.top_h()  # LT-163: the raised edge too
	p.fit(_fit_bounds(), visible_rect, top)
	d_fit = p.distance
	_fit_target = p.target
	zoom_min = 1.0
	if fit_rect.has_area():
		p.fit(view.grid.bounds(), visible_rect, top)
		zoom_min = minf(1.0, d_fit / p.distance)
	p.target = keep_t
	p.distance = keep_d


## b2: `t` clamped for V at distance `d` (the projection is restored).
func _clamp_at(t: Vector2, d: float) -> Vector2:
	var p := view.proj
	var keep := p.distance
	p.distance = d
	var out := view.clamp_target(t, visible_rect)
	p.distance = keep
	return out


## b2: the target after a screen pan `d` arriving at `at` (V's centre when INF), at distance
## `dist`, from the current target: the ground at at - d comes to at.
func _moved_target(d: Vector2, at: Vector2, dist: float) -> Vector2:
	if at == Vector2.INF:
		at = visible_rect.get_center()
	var p := view.proj
	var keep := p.distance
	p.distance = dist
	var t := p.target + view.unproject(at - d) - view.unproject(at)
	p.distance = keep
	return t


## b2: eases from the current target and distance to (`t`, `d`) over `secs` (LT-194: the
## dawn follow is longer); none when already there.
func _ease_b2(t: Vector2, d: float, secs := EASE_SECONDS) -> void:
	var p := view.proj
	if t == p.target and d == p.distance:
		_easing = false
		return
	_easing = true
	_ease_secs = secs
	_ease_from = p.target
	_ease_to = t
	_ease_d_from = p.distance
	_ease_d_to = d
	_ease_t = 0.0


## Mouse and gesture input (in the board's screen frame, base units). Returns true when it
## panned or took the event (right/middle press and release, drag, wheel, gesture).
func input(event: InputEvent) -> bool:
	var mb := event as InputEventMouseButton
	if mb != null:
		match mb.button_index:
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				return true  # drag is read from the motion's button mask
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, \
					MOUSE_BUTTON_WHEEL_RIGHT:
				if mb.pressed:
					if b2() and (mb.ctrl_pressed or mb.meta_pressed):  # LT-128 Q1: zoom
						var dir := _wheel_look(mb).y
						if dir != 0.0:
							zoom_by(pow(ZOOM_STEP, -dir * _notches(mb)), mb.position)
						return true
					pan_by(_wheel_look(mb) * -view.cells_to_px(WHEEL_CELLS) * _notches(mb))
				return true
		return false
	var mm := event as InputEventMouseMotion
	if mm != null:
		if mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			pan_by(mm.relative, mm.position)  # 1:1 with the mouse (b2: grabs the ground)
			return true
		return false
	var pg := event as InputEventPanGesture
	if pg != null:
		pan_by(-pg.delta * view.cells_to_px(WHEEL_CELLS))
		return true
	var mg := event as InputEventMagnifyGesture
	if mg != null and b2():  # LT-128 Q1: pinch zooms at once, towards the fingers
		zoom_by(mg.factor, mg.position, false)
		return true
	return false


## The look direction of a wheel notch: vertical wheel, Shift turns it horizontal.
static func _wheel_look(mb: InputEventMouseButton) -> Vector2:
	var d := Vector2.ZERO
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			d = Vector2.UP
		MOUSE_BUTTON_WHEEL_DOWN:
			d = Vector2.DOWN
		MOUSE_BUTTON_WHEEL_LEFT:
			d = Vector2.LEFT
		MOUSE_BUTTON_WHEEL_RIGHT:
			d = Vector2.RIGHT
	if mb.shift_pressed and d.x == 0.0:
		d = Vector2(d.y, 0.0)  # up -> left, down -> right
	return d


## Notches in one wheel event (a smooth wheel or trackpad reports fractions; 0 means one).
static func _notches(mb: InputEventMouseButton) -> float:
	return mb.factor if mb.factor > 0.0 else 1.0


## Arrow / WASD press and release. Returns true when the key is a pan key.
## LT-128 Q1 (b2): + / - (also on the keypad) zoom in / out towards V's centre.
func key_input(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k != null and b2() and ZOOM_KEYS.has(k.keycode):
		if k.pressed and not (k.ctrl_pressed or k.meta_pressed or k.alt_pressed):
			zoom_by(pow(ZOOM_STEP, ZOOM_KEYS[k.keycode]), visible_rect.get_center())
			return true
		return false
	if k == null or not KEY_DIRS.has(k.keycode):
		return false
	if k.pressed and (k.ctrl_pressed or k.meta_pressed or k.alt_pressed):
		return false  # a shortcut (Cmd+S, Ctrl+A), not a pan; releases still count below
	if k.pressed:
		_held[k.keycode] = true
	else:
		_held.erase(k.keycode)
	return true


## Forgets held keys and the edge dwell (the window lost focus or the mouse left it).
func release_all() -> void:
	_held.clear()
	_edge_dir = Vector2.ZERO
	_edge_t = 0.0


## One frame: held keys and edge pan, then the ease. `mouse_pos` is the cursor in base
## units; `edge_ok` is false while the cursor is over a Control, outside the window, the
## window is unfocused or a mouse button is held (Board decides).
func tick(delta: float, mouse_pos: Vector2, edge_ok := true) -> void:
	var look := Vector2.ZERO
	for code: int in _held:
		look += KEY_DIRS[code]
	var d := -look * KEY_SPEED * delta
	var edge := edge_look(mouse_pos) if edge_ok else Vector2.ZERO
	if edge != _edge_dir:
		_edge_dir = edge
		_edge_t = 0.0
	if edge != Vector2.ZERO:
		var before := _edge_t
		_edge_t += delta
		var moving := _edge_t - maxf(before, EDGE_DWELL)  # only the time past the dwell
		if moving > 0.0:
			d -= edge * EDGE_SPEED * moving
	if d != Vector2.ZERO:
		if b2():
			var dist := view.proj.distance
			if _clamp_at(_moved_target(d, Vector2.INF, dist), dist) != view.proj.target \
					or not _easing:
				pan_by(d)
		else:
			var target := view.clamp_pan(view.pan + d, visible_rect)
			if target != view.pan or not _easing:
				pan_by(d)  # a pan that moves (or no ease to keep) cancels the ease
	if _easing and b2():
		_ease_t = minf(_ease_t + delta / _ease_secs, 1.0)
		var e := smoothstep(0.0, 1.0, _ease_t)
		if _ease_t >= 1.0:
			_easing = false
			view.set_target(_ease_to, _ease_d_to)
		else:
			view.set_target(_ease_from.lerp(_ease_to, e), lerpf(_ease_d_from, _ease_d_to, e))
	elif _easing:
		_ease_t = minf(_ease_t + delta / EASE_SECONDS, 1.0)
		if _ease_t >= 1.0:
			_easing = false
			view.set_pan(_ease_to)
		else:
			view.set_pan(_ease_from.lerp(_ease_to, smoothstep(0.0, 1.0, _ease_t)))


## The look direction of the edge strip under `p` (16 px inside V's edges), ZERO when the
## cursor is outside V or in no strip. Corners give both axes.
func edge_look(p: Vector2) -> Vector2:
	var v := visible_rect
	if not v.has_point(p):
		return Vector2.ZERO
	var d := Vector2.ZERO
	if p.x < v.position.x + EDGE_PX:
		d.x = -1.0
	elif p.x >= v.end.x - EDGE_PX:
		d.x = 1.0
	if p.y < v.position.y + EDGE_PX:
		d.y = -1.0
	elif p.y >= v.end.y - EDGE_PX:
		d.y = 1.0
	return d


## LT-66 §6.1 auto-reveal: pans by the least amount that brings the point `p_cells` (with
## REVEAL_CELLS around it) inside V, at once. Does nothing when it is already inside.
## LT-128 §4 (b2): the reach is REVEAL_CELLS times figure_scale at the point, and the pan
## grabs the point itself; repeated once, since the perspective is not linear.
func reveal(p_cells: Vector2) -> void:
	if b2():
		for i in 2:
			var d := _reveal_delta(view.cell_to_screen(p_cells),
				view.cells_to_px(REVEAL_CELLS) * view.figure_scale(p_cells))
			if d == Vector2.ZERO:
				return
			pan_by(d, view.cell_to_screen(p_cells) + d)
		return
	var c := view.cell_to_screen(p_cells)
	var r := view.cells_to_px(REVEAL_CELLS)
	var v := visible_rect
	var d := Vector2.ZERO
	for axis in 2:
		var lo := c[axis] - r
		var hi := c[axis] + r
		if lo < v.position[axis]:
			d[axis] = v.position[axis] - lo
		elif hi > v.end[axis]:
			d[axis] = v.end[axis] - hi
	if d != Vector2.ZERO:
		pan_by(d)


## b2: the least screen move that brings the square of half-size `r` round `c` inside V.
func _reveal_delta(c: Vector2, r: float) -> Vector2:
	var v := visible_rect
	var d := Vector2.ZERO
	for axis in 2:
		var lo := c[axis] - r
		var hi := c[axis] + r
		if lo < v.position[axis]:
			d[axis] = v.position[axis] - lo
		elif hi > v.end[axis]:
			d[axis] = v.end[axis] - hi
	return d
