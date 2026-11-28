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

const DEFAULT_TILT := 40.0  ## degrees from vertical (§0 proposed start; the sweep picks)
const DEFAULT_FOV := 35.0  ## vertical degrees (§0 proposed start; the sweep picks)
const NEAR := 0.05
const FAR := 2000.0
const UP := Vector3(0, 0, -1)  ## screen-up is the far row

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
	var r := ray(s)
	var o: Vector3 = r[0]
	var d: Vector3 = r[1]
	var k := -o.y / d.y if d.y < -1e-6 else 1e6
	var h := o + d * k
	return Vector2(h.x, h.z)


## The depth of a world point along the view axis (cells; larger is farther).
func distance_to(p: Vector3) -> float:
	return -(camera_transform().affine_inverse() * p).z


## The screen bbox (base units) of the ground rect `r` (cells): its four projected corners.
func screen_bbox(r: Rect2) -> Rect2:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for c: Vector2 in [r.position, Vector2(r.end.x, r.position.y), r.end,
			Vector2(r.position.x, r.end.y)]:
		var s := to_screen(Vector3(c.x, 0, c.y))
		lo = lo.min(s)
		hi = hi.max(s)
	return Rect2(lo, hi - lo)


## A fixed boot fit (S3; the camera slice replaces it): the smallest distance at which the
## ground rect `bounds` (cells) fits inside `rect` (base units), its bbox centred there.
func fit(bounds: Rect2, rect: Rect2) -> void:
	var lo := 1.0
	var hi := 1000.0
	for i in 40:
		distance = (lo + hi) * 0.5
		_centre_on(bounds, rect.get_center())
		var bb := screen_bbox(bounds)
		if rect.grow(0.01).encloses(bb):
			hi = distance
		else:
			lo = distance
	distance = hi
	_centre_on(bounds, rect.get_center())


## Moves the target so the bbox of `bounds` is centred on screen point `c`: a pan by v
## shows ground point g where g - v was, so v = (point under the bbox centre) - (under c).
func _centre_on(bounds: Rect2, c: Vector2) -> void:
	target = bounds.get_center()
	for i in 6:
		target += ground_hit(screen_bbox(bounds).get_center()) - ground_hit(c)
