class_name CutawayView
extends Control
## LT-226 (docs/design/LT-226-cutaway-art.md §3.6, §4.1, §5): the painted cut-away of the base
## screen. Draws a BaseLayout plan by slot id with the BaseArt kit: scenery in screen.json order,
## each slot right after the scenery picture it stands in (a slot no picture holds: last), the
## tower composite (closed picture, cut picture from the top open floor down, back-wall tints
## per room, seam band), furniture per room (cut items or the whole picture, the person, the
## glow) and the marks (LT-290: one padlock per closed group, on the slot its caption sits on).
## Draws in kit screen px under one transform (§5 frame); no text (captions are BaseScreen
## labels), no input (mouse ignore), nothing read from the sim (G16): BaseScreen hands it the
## plan, which rooms show their person and where the group padlocks go. LT-292 §4.5: the relic
## buyer who came (BaseScreen.set_buyer) and its arrival progress: scenery "buyer <id>" is drawn
## only for that buyer, moved, scaled and faded by the progress (RelicBuyers.ROSTER `enter`);
## "no buyer <id>" is drawn unless that buyer is there, fading out while it comes.

## Segments per glow ring (the ellipses are drawn as quad strips).
const GLOW_SEGMENTS := 32

var art: BaseArt
var plan: Dictionary = {}  ## BaseLayout.plan(): slot id -> state
var people_on: Dictionary = {}  ## room id -> true when its person shows (§4.1)
var locks: Dictionary = {}  ## LT-290 §6: closed slot id -> its group's caption: draws a padlock
var base_width := 1200.0  ## the base viewport width (frame scale = base_width / kit width)
var top := 0.0  ## the base y of this control's origin (the HUD height)
var draws := 0  ## _draw() runs so far (tests: one redraw per set_plan)
var buyer := ""  ## LT-292 §4.5: the relic buyer shown, "" none
var buyer_p := 0.0  ## its arrival progress, 0 (not in) .. 1 (in place), already eased


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	clip_contents = true


## Shows `p_plan` with the persons of `p_people_on` (room id -> bool) and a padlock on each
## closed slot of `p_locks` (slot id -> anything) on the next frame.
func set_plan(p_plan: Dictionary, p_people_on: Dictionary, p_locks := {}) -> void:
	plan = p_plan
	people_on = p_people_on
	locks = p_locks
	queue_redraw()


## LT-292 §4.5: shows buyer `id` at arrival progress `p` (0..1) on the next frame.
func set_buyer(id: String, p: float) -> void:
	buyer = id
	buyer_p = clampf(p, 0.0, 1.0)
	queue_redraw()


## LT-292 §4.6: no buyer shown (the screen closed or reopened).
func clear_buyers() -> void:
	set_buyer("", 0.0)


## LT-292 §4.5: the scenery picture names drawn now, in draw order ("buyer <id>" pictures while
## that buyer is shown, "no buyer <id>" ones while it is not fully in); [] with no usable art.
func scenery_shown() -> Array[String]:
	var out: Array[String] = []
	if art == null or not art.ok():
		return out
	for q: Dictionary in art.scenery():
		if _buyer_alpha(q["when"]) > 0.0:
			out.append(q["name"])
	return out


## The alpha a scenery `when` is drawn at now: 1 for every non-buyer entry; a "buyer <id>" entry
## its buyer's progress (0 when another or none is shown); a "no buyer <id>" entry 1 - that.
func _buyer_alpha(when: String) -> float:
	if when.begins_with("buyer "):
		return buyer_p if when.trim_prefix("buyer ") == buyer else 0.0
	if when.begins_with("no buyer "):
		return 1.0 - buyer_p if when.trim_prefix("no buyer ") == buyer else 1.0
	return 1.0


## LT-292 §4.5: where a "buyer <id>" picture of `r` stands at progress buyer_p: slid in from the
## roster's `from` offset (lifted by `arc` mid-way), or grown about `centre` from GROW_FROM.
func _buyer_rect(r: Rect2, centre: Vector2) -> Rect2:
	var enter: Dictionary = RelicBuyers.of(buyer).get("enter", {})
	var p := buyer_p
	if enter.get("grow", false):
		var k := lerpf(RelicBuyers.GROW_FROM, 1.0, p)
		return Rect2(centre + (r.position - centre) * k, r.size * k)
	var from: Vector2 = enter.get("from", Vector2.ZERO)
	var off := from * (1.0 - p) + Vector2(0.0, -float(enter.get("arc", 0.0)) * sin(PI * p))
	return Rect2(r.position + off, r.size)


func _draw() -> void:
	draws += 1
	if art == null or not art.ok():
		return
	var s := art.frame_scale(base_width)
	draw_set_transform(Vector2(0.0, BaseArt.FRAME_SHIFT_Y * s - top), 0.0, Vector2(s, s))
	var scenery := art.scenery()
	var hosted := {}  ## scenery index -> slot ids drawn right after it
	var late: Array[String] = []
	for sid: String in art.slot_ids():
		if not plan.has(sid):
			continue
		var host := _host(scenery, art.slot_rect(sid).get_center())
		if host < 0:
			late.append(sid)
			continue
		if not hosted.has(host):
			hosted[host] = []
		hosted[host].append(sid)
	var centre := Vector2.ZERO  # LT-292 §4.5: a growing buyer grows about its first picture's
	for q: Dictionary in scenery:
		if q["when"] == "buyer " + buyer:
			centre = _rect(q["rect"]).get_center()
			break
	for i in scenery.size():
		var q: Dictionary = scenery[i]
		var w: String = q["when"]
		match w:
			"closed floors":
				_draw_tower()
			"open floors":
				pass  # part of the tower composite
			_:  # "always", "buyer <id>", "no buyer <id>" (LT-292)
				var a := _buyer_alpha(w)
				var r := _rect(q["rect"])
				if w.begins_with("buyer "):
					r = _buyer_rect(r, centre)
				if a > 0.0:
					_put(art.texture(q["name"]), r, a)
		for sid: String in hosted.get(i, []):
			_draw_slot(sid)
	for sid in late:
		_draw_slot(sid)
	draw_set_transform(Vector2.ZERO)


## The index of the last scenery picture (the topmost) whose rect holds `p`; the tower's
## "open floors" entry counts as its "closed floors" entry, where the composite is drawn.
func _host(scenery: Array, p: Vector2) -> int:
	var host := -1
	for i in scenery.size():
		var q: Dictionary = scenery[i]
		if q["when"] == "open floors" or not _rect(q["rect"]).has_point(p) \
				or "buyer " in q["when"]:  # LT-292: a buyer picture comes and goes
			continue
		host = i
	return host


func _draw_slot(sid: String) -> void:
	var st: Dictionary = plan[sid]
	var sl := art.slot(sid)
	match st["show"]:
		BaseLayout.ROOM:
			_furnish(st["room"], sl, people_on.get(st["room"], false))
		BaseLayout.PLUS:
			_mark("plus", sl.get("plus"))
		BaseLayout.LOCKED:
			_mark("lock", sl.get("lock"))
		BaseLayout.CLOSED:
			_mark("boards", sl.get("boards"))  # houses and cellars: tower slots have none
			if locks.has(sid):
				_mark("lock", sl.get("lock"))


func _mark(kind: String, r: Variant) -> void:
	if r is Array:
		_put(art.texture(art.mark(kind)), _rect(r))


# --- tower ---------------------------------------------------------------------------------

## §3.6 step 4: the closed tower, the cut picture from the top open floor down, a back-wall
## tint per built room (the cut picture's pixels times the room tint, a trapezoid inside the
## walls), the seam band of the closed picture where the kit has one for this open count.
func _draw_tower() -> void:
	var tw := art.tower()
	var r := _rect(tw["rect"])
	var closed := art.texture(tw["closed"])
	var cut := art.texture(tw["cut"])
	var kit_h := art.picture_size(tw["closed"]).y
	if closed == null or cut == null or kit_h <= 0.0:
		return
	var k := kit_h / r.size.y  # kit art px per screen px
	var row := func(i: int) -> int:
		return int((float(tw["floor1_y"]) - i * float(tw["step"]) - r.position.y) * k)
	draw_texture_rect(closed, r, false)
	var opened := 0
	for i in BaseLayout.TOWER.size():
		var st: Dictionary = plan.get(BaseLayout.TOWER[i], {})
		if not st.is_empty() and st["show"] != BaseLayout.LOCKED \
				and st["show"] != BaseLayout.CLOSED:
			opened = i + 1
	if opened == 0:
		return
	var ry: int = row.call(opened)
	_put_band(cut, r, ry, int(kit_h), kit_h)
	var ti: Dictionary = tw["tint"]
	for i in BaseLayout.TOWER.size():
		var st: Dictionary = plan.get(BaseLayout.TOWER[i], {})
		if st.is_empty() or st["show"] != BaseLayout.ROOM or not art.has_room(st["room"]):
			continue
		var tint: Array = art.room(st["room"])["tint"]
		var ya := r.position.y + (int(row.call(i + 1)) + float(ti["pad_top"])) / k
		var yb := r.position.y + (int(row.call(i)) - float(ti["pad_bottom"])) / k
		var cx := r.position.x + r.size.x / 2.0
		var ha := _wall(ti, ya) - float(ti["inset"])
		var hb := _wall(ti, yb) - float(ti["inset"])
		var pts := PackedVector2Array([Vector2(cx - ha, ya), Vector2(cx + ha, ya),
			Vector2(cx + hb, yb), Vector2(cx - hb, yb)])
		var uvs := PackedVector2Array()
		for p in pts:
			uvs.append((p - r.position) / r.size)
		var f := float(ti["factor"])
		var col := Color(float(tint[0]) * f, float(tint[1]) * f, float(tint[2]) * f)
		draw_polygon(pts, PackedColorArray([col]), uvs, cut)
	for sm: Dictionary in tw["seams"]:
		if int(sm["open"]) == opened:
			_put_band(closed, r, ry + int(sm["rows"][0]), ry + int(sm["rows"][1]), kit_h)


## The tower wall's half width (screen px) at screen y `y` (the kit's tint rule).
func _wall(ti: Dictionary, y: float) -> float:
	return float(ti["w0"]) + (y - float(ti["y0"])) / float(ti["dy"]) * float(ti["dw"])


## Rows `a`..`b` (kit art px from the picture's top) of a tower picture into the tower rect.
func _put_band(tex: Texture2D, r: Rect2, a: int, b: int, kit_h: float) -> void:
	var f := tex.get_height() / kit_h  # texture px per kit art px
	var k := kit_h / r.size.y
	var dst := Rect2(r.position.x, r.position.y + a / k, r.size.x, (b - a) / k)
	draw_texture_rect_region(tex, dst, Rect2(0, a * f, tex.get_width(), (b - a) * f))


# --- furniture -----------------------------------------------------------------------------

## §3.6 furnish(): room `id`'s furniture in slot `sl`, with its person when `person_on`.
func _furnish(id: String, sl: Dictionary, person_on: bool) -> void:
	var rm := art.room(id)
	if rm.is_empty() or sl.is_empty():
		return
	var cx := float(sl["cx"])
	var y := float(sl["floor"])
	var mw := float(sl["w"])
	var mh := float(sl["h"])
	var wide := float(sl["wide"])
	var align: String = sl["align"]
	var fu := art.furniture()
	var person: Dictionary = rm.get("person", {}) if person_on else {}
	if rm.has("items"):
		var isz: Array = rm["items_size"]
		var s := minf(float(rm["items_h"]), mh) / float(isz[1])
		var pw := 0.0
		var ph := 0.0
		if not person.is_empty():
			var m := art.picture_size(person["picture"])
			if person["place"] == "beside_scaled":
				pw = m.x * s
				ph = m.y * s
			else:
				ph = float(person["h"])
				pw = m.x * ph / m.y
		var items: Array = []  # [picture, w, h, bottom, name]
		var total := pw
		for it: Dictionary in rm["items"]:
			var bx: Array = it["box"]
			var w := (float(bx[2]) - float(bx[0])) * s
			items.append([it["picture"], w, (float(bx[3]) - float(bx[1])) * s,
				(float(isz[1]) - float(bx[3])) * s, it["name"]])
			total += w
		var n := items.size() - 1 + (0 if person.is_empty() else 1)
		var spare := (wide * float(fu["wide_fill"]) - total) / n if n > 0 else 0.0
		if wide > 0.0 and n > 0 and spare >= 1.5:
			_row(rm, items, minf(float(fu["max_gap"]), spare), "c", cx, y, s, person, pw, ph)
			return
		if float(isz[0]) * s + pw - (0.0 if person.is_empty() else 4.0) > mw + 1.0:
			var main: Array = items.filter(func(l: Array) -> bool: return l[4] == rm["main"])
			_row(rm, main, 1.0, align, cx, y, s, person, pw, ph)
			return
	_whole(rm, cx, y, mw, mh, align, person)


## A row of cut items (then the person) on the floor line at `y`, centred on or ending at `cx`.
func _row(rm: Dictionary, items: Array, gap: float, align: String, cx: float, y: float,
		s: float, person: Dictionary, pw: float, ph: float) -> void:
	var total := pw + gap * (items.size() - 1 + (0 if person.is_empty() else 1))
	for l: Array in items:
		total += l[1]
	var x := cx - total / 2.0 if align == "c" else cx - total
	var glow: Dictionary = rm.get("glow", {})
	for l: Array in items:
		var w: float = l[1]
		var h: float = l[2]
		var b: float = l[3]
		_put(art.texture(l[0]), Rect2(x, y - b - h, w, h))
		if not glow.is_empty() and glow["item"] == l[4]:
			_glow(Vector2(x + float(glow["x"]) * s, y - b - h + float(glow["y"]) * s))
		x += w + gap
	if not person.is_empty():
		var d := float(art.furniture()["person_drop"])
		_put(art.texture(person["picture"]), Rect2(x, y - ph + d, pw, ph))


## The whole picture (with its person beside, beside_scaled or behind) in the slot.
func _whole(rm: Dictionary, cx: float, y: float, mw: float, mh: float, align: String,
		person: Dictionary) -> void:
	var a := art.picture_size(rm["whole"])
	var tex := art.texture(rm["whole"])
	if a.x <= 0.0 or a.y <= 0.0:
		return
	var rule: Dictionary = rm["whole_h"]
	var h := mh
	if rule["rule"] == "cap":
		h = minf(mh, float(rule["h"]))
	elif rule["rule"] == "fixed":
		h = float(rule["h"])
	var place: String = person.get("place", "")
	if place == "beside_scaled":
		var m := art.picture_size(person["picture"])
		var wd := a.x + m.x - float(person["overlap"])
		var s := minf(mw / wd, h / a.y)
		var x := cx - wd * s / 2.0 if align == "c" else cx - wd * s
		_put(tex, Rect2(x, y - a.y * s, a.x * s, a.y * s))
		var d := float(person["whole_drop"])
		_put(art.texture(person["picture"]), Rect2(x + (a.x - float(person["overlap"])) * s,
			y - m.y * s + d, m.x * s, m.y * s))
		return
	if place == "behind":
		var m := art.picture_size(person["picture"])
		var stack := float(person["stack"])
		var s := minf(mw / a.x, h / stack)
		var x := cx - a.x * s / 2.0 if align == "c" else cx - a.x * s
		_put(art.texture(person["picture"]), Rect2(x + float(person["dx"]) * s, y - stack * s,
			m.x * s, m.y * s))
		_put(tex, Rect2(x, y - a.y * s, a.x * s, a.y * s))
		return
	var pw := 0.0
	var ph := 0.0
	var gap := 0.0
	if place == "beside":
		var m := art.picture_size(person["picture"])
		var ps: Dictionary = art.furniture()["person_scale"]
		ph = float(person["h"]) * minf(h, float(ps["cap"])) / float(ps["per"])
		pw = m.x * ph / m.y
		gap = float(person["gap"])
	var s := minf(h / a.y, (mw - pw - gap) / a.x)
	var wd := a.x * s + pw + gap
	var x := cx - wd / 2.0 if align == "c" else cx - wd
	_put(tex, Rect2(x, y - a.y * s, a.x * s, a.y * s))
	if rm.has("glow"):
		var g: Dictionary = rm["glow"]
		_glow(Vector2(x + float(g["whole_x"]) * s, y - a.y * s + float(g["whole_y"]) * s))
	if place == "beside":
		var d := float(person["drop"])
		_put(art.texture(person["picture"]), Rect2(x + a.x * s + gap, y - ph + d, pw, ph))


## §3.6 step 5: the glow at `p`: rings from the outside in, each ring's band in its own alpha
## (a point takes the alpha of the smallest ring holding it, not a sum).
func _glow(p: Vector2) -> void:
	var g: Dictionary = art.furniture()["glow_shape"]
	var rings := int(g["rings"])
	var c: Array = g["color"]
	for r in range(rings, 0, -1):
		var col := Color8(int(c[0]), int(c[1]), int(c[2]),
			int((rings + 1 - r) * float(g["alpha_step"])))
		var cols := PackedColorArray([col, col, col, col])
		for j in GLOW_SEGMENTS:
			var a0 := TAU * j / GLOW_SEGMENTS
			var a1 := TAU * (j + 1) / GLOW_SEGMENTS
			draw_primitive(PackedVector2Array([_ellipse(g, p, r, a0), _ellipse(g, p, r, a1),
				_ellipse(g, p, r - 1, a1), _ellipse(g, p, r - 1, a0)]), cols,
				PackedVector2Array())


## The point at angle `a` on glow ring `r` round `p` (up above the point, down below it).
func _ellipse(g: Dictionary, p: Vector2, r: int, a: float) -> Vector2:
	var dy := sin(a)
	var ry := float(g["up"]) if dy > 0.0 else float(g["down"])
	return p + Vector2(cos(a) * r * float(g["half_w"]), -dy * r * ry)


func _put(tex: Texture2D, r: Rect2, alpha := 1.0) -> void:
	if tex != null and r.size.x > 0.0 and r.size.y > 0.0:
		draw_texture_rect(tex, r, false, Color(1, 1, 1, alpha))


static func _rect(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
