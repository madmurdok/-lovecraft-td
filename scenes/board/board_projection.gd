class_name BoardProjection
extends RefCounted
## LT-128 (§2): the b2 camera as pure math, no nodes, so tests stay headless. Board3D copies
## camera_transform() and fov_deg into its Camera3D each frame; to_screen is then the
## Camera3D's unproject_position (perspective, KEEP_HEIGHT: fov is vertical over the base
## height) in base viewport units.
## World frame: 1 unit is 1 cell; a ground point p (cells) is Vector3(p.x, 0, p.y), so the
## near row (larger y) is +Z. The camera sits at target + distance * (0, cos t, sin t) with
## t the tilt from vertical, looks at the target and has up -Z: it zooms and pans (target,
## distance) but never rotates.

const DEFAULT_TILT := 35.0  ## degrees from vertical (owner pick "35°/20°", LT-164 sweep with the terrace)
const DEFAULT_FOV := 20.0  ## vertical degrees (owner pick "35°/20°", LT-164; was 25 from LT-128 §15)
const NEAR := 0.05
const FAR := 2000.0
const UP := Vector3(0, 0, -1)  ## screen-up is the far row
const FIT_EPS := 1e-3  ## cells: a map this much wider than the footprint still fits (fit's tolerance)

var tilt_deg := DEFAULT_TILT
var fov_deg := DEFAULT_FOV
var target := Vector2.ZERO  ## the ground point (cells) at the screen centre
var distance := 20.0  ## camera to target, in cells
var viewport_size := Vector2(1200, 675)  ## base units (the root viewport's visible rect)


## The base viewport size from the project settings (the root's visible rect under
## canvas_items stretch, aspect keep).
static func base_size() -> Vector2:
	return Vector2(float(ProjectSettings.get_setting("display/window/size/viewport_width")),
		float(ProjectSettings.get_setting("display/window/size/viewport_height")))


## The camera position in world units.
func camera_position() -> Vector3:
	var t := deg_to_rad(tilt_deg)
	return Vector3(target.x, 0, target.y) + distance * Vector3(0, cos(t), sin(t))


## The Camera3D transform: at camera_position, -Z towards the target, up UP.
func camera_transform() -> Transform3D:
	var eye := camera_position()
	var basis := Basis.looking_at(Vector3(target.x, 0, target.y) - eye, UP)
	return Transform3D(basis, eye)


## A world point -> base viewport units, as Camera3D.unproject_position computes it. A point
## behind the camera has no image; it returns the mirrored one (callers keep to the board).
func to_screen(p: Vector3) -> Vector2:
	var q := camera_transform().affine_inverse() * p
	var f := tan(deg_to_rad(fov_deg) * 0.5)
	var aspect := viewport_size.x / viewport_size.y
	var w := -q.z
	var nx := q.x / (w * f * aspect)
	var ny := q.y / (w * f)
	return Vector2((nx * 0.5 + 0.5) * viewport_size.x, (-ny * 0.5 + 0.5) * viewport_size.y)


## The view ray through screen point `s` (base units): [origin, unit direction] in world.
func ray(s: Vector2) -> Array[Vector3]:
	var xf := camera_transform()
	var f := tan(deg_to_rad(fov_deg) * 0.5)
	var aspect := viewport_size.x / viewport_size.y
	var nx := s.x / viewport_size.x * 2.0 - 1.0
	var ny := 1.0 - s.y / viewport_size.y * 2.0
	var d := xf.basis * Vector3(nx * f * aspect, ny * f, -1.0)
	return [xf.origin, d.normalized()]


## Where the ray through `s` meets the ground (y = 0), in cells. A ray at or above the
## horizon still returns a point, far along its ground direction.
func ground_hit(s: Vector2) -> Vector2:
	return plane_hit(s, 0.0)


## LT-163 (LT-149 §4.1): where the ray through `s` meets the level plane y = `y` (cells), as
## ground_hit does for y = 0.
func plane_hit(s: Vector2, y: float) -> Vector2:
	var r := ray(s)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	var k := (y - o.y) / d.y if d.y < -1e-6 else 1e6
	var h := o + d * k
	return Vector2(h.x, h.z)


## The depth of a world point along the view axis (cells; larger is farther).
func distance_to(p: Vector3) -> float:
	return -(camera_transform().affine_inverse() * p).z


## The screen bbox (base units) of the ground rect `r` (cells): its four projected corners;
## LT-163: with `top` > 0 also the four corners raised to y = `top` (a raised board's box).
func screen_bbox(r: Rect2, top := 0.0) -> Rect2:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	var ys: Array[float] = [0.0]
	if top > 0.0:
		ys.append(top)
	for y in ys:
		for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end,
				Vector2(r.position.x, r.end.y)]:
			var s := to_screen(Vector3(c.x, y, c.y))
			lo = lo.min(s)
			hi = hi.max(s)
	return Rect2(lo, hi - lo)


## §4 fit (zoom 1): the smallest distance at which the ground rect `bounds` (cells) fits
## inside `rect` (base units, V), its bbox centred there. BoardCamera.fit calls it, then
## sets the target through clamp_target. LT-163 (LT-149 §4.4): `top` (cells, the map's
## highest surface) bounds the raised far edge as well as y = 0.
func fit(bounds: Rect2, rect: Rect2, top := 0.0) -> void:
	var lo := 1.0
	var hi := 1000.0
	for i in 40:
		distance = (lo + hi) * 0.5
		_centre_on(bounds, rect.get_center(), top)
		var bb := screen_bbox(bounds, top)
		if rect.grow(0.01).encloses(bb):
			hi = distance
		else:
			lo = distance
	distance = hi
	_centre_on(bounds, rect.get_center(), top)


## LT-128 §4 pan bounds: the target `t` clamped, at the current distance, for the map
## `bounds` (cells), the visible rect `v` (base units) and `margin` cells of sea slack. Pure
## (the target is restored). The camera has no yaw, so a screen row of V sees one ground z
## and a target move slides the footprint rigidly; per axis:
## - z: when the map's depth fits V's rows it is centred (its far and near rows centred on
##   V's centre row); otherwise the ground under V's top/bottom stays within the map grown
##   by `margin`;
## - x, at the lowest row of V that shows the map (the narrowest footprint, so a near
##   corner can still be reached): when the map's width fits that row it is centred;
##   otherwise the row's ends stay within the map grown by `margin`.
## At zoom 1 (fit) both axes fit, so every t gives the fit target: no pan.
## LT-217: `keep_in` (world, x/y/z = cells, height, cells; INF = none) is a raised point (the
## lighthouse roof near the far edge) that the far rows' rule would cut off at V's top: when
## the rows fit V, the centred z is lowered just enough to bring it to V's top row (never
## past the near row on V's bottom); when they do not, the far pan bound reaches it.
func clamp_target(t: Vector2, bounds: Rect2, v: Rect2, margin: float,
		keep_in := Vector3.INF) -> Vector2:
	var keep := target
	target = Vector2.ZERO
	var a_top := ground_hit(Vector2(v.get_center().x, v.position.y)).y
	var a_bot := ground_hit(Vector2(v.get_center().x, v.end.y)).y
	var out := t
	# LT-217: at target 0 the plane y = keep_in.y meets V's top row at z_top; a target z
	# moves every point by -z, so keep_in is on or below that row while z <= its z - z_top
	var z_in := INF
	if keep_in != Vector3.INF:
		var z_top := plane_hit(Vector2(v.get_center().x, v.position.y), keep_in.y).y
		z_in = keep_in.z - z_top
	if bounds.size.y <= a_bot - a_top + FIT_EPS:
		out.y = _centre_rows(bounds, v, a_top, a_bot)
		if z_in < out.y:  # the rows fit: lower to show keep_in, the near row kept in V
			out.y = maxf(z_in, minf(out.y, bounds.end.y - a_bot))
	else:
		var lo := bounds.position.y - margin - a_top
		if z_in < lo:  # the pan may go just far enough to reach keep_in, no further
			lo = z_in
		out.y = clampf(t.y, lo, bounds.end.y + margin - a_bot)
	target = Vector2(0, out.y)
	var y_row := v.end.y
	if bounds.end.y < out.y + a_bot:  # the near row is above V's bottom (in front of us)
		y_row = to_screen(Vector3(0, 0, bounds.end.y)).y
	var l := ground_hit(Vector2(v.position.x, y_row)).x
	var r := ground_hit(Vector2(v.end.x, y_row)).x
	if bounds.size.x <= r - l + FIT_EPS:
		out.x = bounds.get_center().x - (l + r) * 0.5
	else:
		out.x = clampf(t.x, bounds.position.x - margin - l, bounds.end.x + margin - r)
	target = keep
	return out


## The target z that centres the far and near rows of `bounds` on V's centre row (they fit
## between V's top and bottom, whose ground z at target 0 are a_top, a_bot). Bisection: a
## larger target z moves every row up the screen.
func _centre_rows(bounds: Rect2, v: Rect2, a_top: float, a_bot: float) -> float:
	var lo := bounds.end.y - a_bot  # the near row on V's bottom
	var hi := bounds.position.y - a_top  # the far row on V's top
	if hi <= lo:
		return (lo + hi) * 0.5
	var cy := v.get_center().y
	for i in 40:
		var m := (lo + hi) * 0.5
		target = Vector2(0, m)
		var mid := (to_screen(Vector3(0, 0, bounds.position.y)).y
			+ to_screen(Vector3(0, 0, bounds.end.y)).y) * 0.5
		if mid > cy:
			lo = m
		else:
			hi = m
	return (lo + hi) * 0.5


## Moves the target so the bbox of `bounds` is centred on screen point `c`: a pan by v
## shows ground point g where g - v was, so v = (point under the bbox centre) - (under c).
func _centre_on(bounds: Rect2, c: Vector2, top := 0.0) -> void:
	target = bounds.get_center()
	for i in 6:
		target += ground_hit(screen_bbox(bounds, top).get_center()) - ground_hit(c)
