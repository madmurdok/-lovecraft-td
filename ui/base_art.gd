class_name BaseArt
extends RefCounted
## LT-226 (docs/design/LT-226-cutaway-art.md §3): the painted base screen's art. Pictures and
## `screen.json` under DIR are made by tools/art/import_base_screen.py from the kit in
## docs/art/lighthouse-screen/ (never edited by hand). `screen.json` is art layout, not a game
## rule: scenery places, the tower rule, slot geometry and marks keyed by slot id, and per room
## id (data, so no id is written here: G19) its furniture, person, back-wall tint and glow.
## Places are screen px of the 1280x720 kit frame; picture sizes and item boxes are kit art px
## (3.5 per screen px). A texture is always drawn into a rect computed from those numbers, so its
## own pixel size (scaled on import, §3.3) never matters.
## Loaded once per process (shared(), §3.5): warmed by the Game after its first frame when rooms
## are on, else on the first BaseScreen.open(); never unloaded.
## A broken file: push_error once, ok() false, no textures; the screen's lists and buttons work
## without the art.

const DIR := "res://assets/base"
const LAYOUT := DIR + "/screen.json"
const VERSION := 1
const SCREEN := Vector2i(1280, 720)
const TOWER_SLOTS := 6
## §5: the kit frame is moved this many screen px down so the lantern spire clears the HUD.
const FRAME_SHIFT_Y := 8.0
## slot_rect(): the caption band below a slot's floor line, screen px (label point = floor + 4).
const CAPTION_BAND := 12.0
const SLOT_KINDS: PackedStringArray = ["tower", "house", "water", "under"]
const ALIGNS: PackedStringArray = ["c", "r"]
const HEIGHT_RULES: PackedStringArray = ["slot", "cap", "fixed"]
const PERSON_PLACES: PackedStringArray = ["beside", "beside_scaled", "behind"]
const MARKS: PackedStringArray = ["plus", "lock", "boards"]
const TOWER_NUMBERS: PackedStringArray = ["centre_x", "floor1_y", "step"]
const TINT_NUMBERS: PackedStringArray = ["pad_top", "pad_bottom", "w0", "y0", "dw", "dy", "inset",
	"factor"]
const FURNITURE_NUMBERS: PackedStringArray = ["item_h", "max_gap", "wide_fill", "person_drop"]
const SLOT_NUMBERS: PackedStringArray = ["cx", "floor", "w", "h", "wide"]
const PERSON_SCALE_NUMBERS: PackedStringArray = ["cap", "per"]
## The person numbers CutawayView reads for each place (on the whole picture); "h" also for a
## room with cut items unless the place is beside_scaled.
const PERSON_NUMBERS := {
	"beside": ["h", "gap", "drop"],
	"beside_scaled": ["overlap", "whole_drop"],
	"behind": ["stack", "dx"],
}
const GLOW_NUMBERS: PackedStringArray = ["x", "y", "whole_x", "whole_y"]
const GLOW_SHAPE_NUMBERS: PackedStringArray = ["rings", "half_w", "up", "down", "alpha_step"]

static var _shared: BaseArt
## How many layouts were loaded in this process (tests pin "once, on the first open").
static var loads := 0

## layout_error() of the loaded file, or why it did not load; "" when the art is usable.
var error := ""
var _root: Dictionary = {}
var _textures: Dictionary[String, Texture2D] = {}
var _slots: Dictionary[String, Dictionary] = {}


## The one catalogue of the shipped base art, loaded on the first call (§3.5: the Game's warm-up
## after its first frame, or the first BaseScreen.open() when that has not run yet).
static func shared() -> BaseArt:
	if _shared == null:
		_shared = BaseArt.load_from(LAYOUT)
	return _shared


## Whether shared() has loaded the art in this process.
static func is_loaded() -> bool:
	return _shared != null


## Tests only: forget the shared catalogue, so the next shared() loads again.
static func forget_shared() -> void:
	_shared = null


## The art of the layout at `path` (pictures under its folder). A broken file or picture:
## push_error once and an art with ok() false and no textures.
static func load_from(path: String) -> BaseArt:
	var art := BaseArt.new()
	loads += 1
	var root: Variant = null
	if FileAccess.file_exists(path):
		root = JSON.parse_string(FileAccess.get_file_as_string(path))
	else:
		art.error = "no file"
	if art.error == "":
		art.error = layout_error(root, path.get_base_dir())
	if art.error == "":
		art._root = root
		# §3.5: all requests first, then collect: the decodes run on the worker pool (about half
		# the serial time on desktop); a build without threads loads them in turn.
		var dir := path.get_base_dir()
		for name: String in art._root["pictures"]:
			ResourceLoader.load_threaded_request(art._path(name, dir), "Texture2D")
		for name: String in art._root["pictures"]:
			var tex := ResourceLoader.load_threaded_get(art._path(name, dir)) as Texture2D
			if tex == null and art.error == "":
				art.error = "picture %s does not load" % name
			art._textures[name] = tex
	if art.error != "":
		push_error("BaseArt: %s: %s" % [path, art.error])
		art._root = {}
		art._textures.clear()
		return art
	for s: Dictionary in art._root["slots"]:
		art._slots[s["id"]] = s
	return art


## Why the parsed `screen.json` `root` is not a usable layout, or "" when it is (the
## BuildingArt.meta_error pattern): version, screen size, required fields and types, picture
## names known and their files present under `dir`, unique slot ids, six tower slots with
## orders 1-6, at least one water slot, every slot id of BaseLayout.PAINTED, every room's pictures
## known and the person, glow and glow_shape numbers CutawayView reads.
static func layout_error(root: Variant, dir := DIR) -> String:
	if not root is Dictionary:
		return "not a JSON object"
	var d: Dictionary = root
	if not _is_number(d.get("version")) or int(d["version"]) != VERSION:
		return "version is %s, want %d" % [str(d.get("version")), VERSION]
	if not _is_numbers(d.get("screen"), 2) or Vector2i(int(d["screen"][0]),
			int(d["screen"][1])) != SCREEN:
		return "screen is %s, want [%d, %d]" % [str(d.get("screen")), SCREEN.x, SCREEN.y]
	if not _is_number(d.get("density")) or float(d["density"]) <= 0.0:
		return "density is not a positive number"
	if not d.get("pictures") is Dictionary or (d["pictures"] as Dictionary).is_empty():
		return "no pictures"
	var pics: Dictionary = d["pictures"]
	for name: Variant in pics:
		if not name is String or not _is_numbers(pics[name], 2) \
				or float(pics[name][0]) <= 0.0 or float(pics[name][1]) <= 0.0:
			return "picture %s: size is not [w, h] of positive numbers" % str(name)
		if not ResourceLoader.exists(_path(name, dir)):
			return "picture %s: no file %s" % [name, _path(name, dir)]
	var e := _scenery_error(d.get("scenery"), pics)
	if e == "":
		e = _tower_error(d.get("tower"), pics)
	if e == "":
		e = _marks_error(d.get("marks"), pics)
	if e == "":
		e = _slots_error(d.get("slots"))
	if e == "":
		e = _rooms_error(d.get("rooms"), pics)
	if e == "":
		e = _furniture_error(d.get("furniture"))
	return e


## Whether the art loaded and validated.
func ok() -> bool:
	return error == ""


## The texture of picture `name` ("tower", "rooms/<room id>/whole", ...), or null.
func texture(name: String) -> Texture2D:
	return _textures.get(name)


## The kit size (art px) of picture `name`, or Vector2.ZERO when unknown.
func picture_size(name: String) -> Vector2:
	if not ok() or not _root["pictures"].has(name):
		return Vector2.ZERO
	var s: Array = _root["pictures"][name]
	return Vector2(float(s[0]), float(s[1]))


## The scenery in draw order: {name, rect [x, y, w, h], when}.
func scenery() -> Array:
	return _root.get("scenery", [])


## The tower rule: closed / cut picture names, rect, centre_x, floor1_y, step, seams, tint.
func tower() -> Dictionary:
	return _root.get("tower", {})


## The furniture rules: item_h, max_gap, wide_fill, person_drop, person_scale, glow_shape.
func furniture() -> Dictionary:
	return _root.get("furniture", {})


## The picture name of a mark ("plus", "lock" or "boards").
func mark(kind: String) -> String:
	return _root.get("marks", {}).get(kind, "")


## Slot `id`'s entry (id, kind, order, cx, align, floor, w, h, wide, label, plus, lock, boards;
## boards), or {} when unknown.
func slot(id: String) -> Dictionary:
	return _slots.get(id, {})


## Ids of the slots of `kind` ("" = every slot) in fill order (kind first when "").
func slot_ids(kind := "") -> Array[String]:
	var list: Array[Dictionary] = []
	for s: Dictionary in _slots.values():
		if kind == "" or s["kind"] == kind:
			list.append(s)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["kind"] != b["kind"]:
			return SLOT_KINDS.find(a["kind"]) < SLOT_KINDS.find(b["kind"])
		return int(a["order"]) < int(b["order"]))
	var out: Array[String] = []
	for s in list:
		out.append(s["id"])
	return out


## The box of slot `id` (kit screen px) that holds its furniture and caption: the slot's
## width (wide, else w) centred on cx, or ending at cx for a right-aligned slot; from h above
## the floor line to CAPTION_BAND below it. Rect2() when unknown.
func slot_rect(id: String) -> Rect2:
	var s := slot(id)
	if s.is_empty():
		return Rect2()
	var w := float(s["w"]) if s["align"] == "r" else maxf(float(s["wide"]), float(s["w"]))
	var x := float(s["cx"]) - (w if s["align"] == "r" else w / 2.0)
	return Rect2(x, float(s["floor"]) - float(s["h"]), w, float(s["h"]) + CAPTION_BAND)


## Whether room `id` has an entry (furniture to draw).
func has_room(id: String) -> bool:
	return _root.get("rooms", {}).has(id)


## Room `id`'s entry (whole, whole_h, tint, optional items_h / items_size / main / items,
## person, glow), or {} when it has none.
func room(id: String) -> Dictionary:
	return _root.get("rooms", {}).get(id, {})


## The ids among `ids` that have no room entry (each gets its caption only).
func missing_rooms(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for id: String in ids:
		if not has_room(id):
			out.append(id)
	return out


## Base px per kit screen px for a base `base_width` wide (1200 / 1280 = 0.9375).
func frame_scale(base_width: float) -> float:
	return base_width / float(SCREEN.x)


## A kit screen point in the base frame (§5): (x, y + FRAME_SHIFT_Y) x frame_scale - (0, top),
## `top` = the base y the kit frame's local origin sits at (the HUD height).
func to_base(p: Vector2, base_width: float, top := 0.0) -> Vector2:
	return (p + Vector2(0.0, FRAME_SHIFT_Y)) * frame_scale(base_width) - Vector2(0.0, top)


## A kit screen rect in the base frame (see to_base).
func rect_to_base(r: Rect2, base_width: float, top := 0.0) -> Rect2:
	return Rect2(to_base(r.position, base_width, top), r.size * frame_scale(base_width))


## slot_rect(id) in the base frame.
func slot_rect_base(id: String, base_width: float, top := 0.0) -> Rect2:
	return rect_to_base(slot_rect(id), base_width, top)


static func _path(name: String, dir: String) -> String:
	return "%s/%s.png" % [dir, name]


static func _is_number(v: Variant) -> bool:
	return v is float or v is int


static func _is_numbers(v: Variant, n: int) -> bool:
	if not v is Array or (v as Array).size() != n:
		return false
	for x: Variant in v:
		if not _is_number(x):
			return false
	return true


static func _has_numbers(d: Dictionary, keys: PackedStringArray) -> String:
	for k in keys:
		if not _is_number(d.get(k)):
			return k
	return ""


static func _is_picture(v: Variant, pics: Dictionary) -> bool:
	return v is String and pics.has(v)


static func _scenery_error(v: Variant, pics: Dictionary) -> String:
	if not v is Array or (v as Array).is_empty():
		return "no scenery"
	for q: Variant in v:
		if not q is Dictionary or not _is_picture(q.get("name"), pics):
			return "scenery: %s is not a known picture" % str(q)
		if not _is_numbers(q.get("rect"), 4) or not q.get("when") is String:
			return "scenery %s: no rect [x, y, w, h] or when" % q["name"]
		if not _when_ok(q["when"]):
			return "scenery %s: unknown when \"%s\"" % [q["name"], q["when"]]
	return ""


## LT-292 §4.11: a scenery `when` the cut-away knows: "always", the tower's "closed floors" /
## "open floors", or a buyer's "buyer <id>" / "no buyer <id>" (ui/relic_buyers.gd ids).
static func _when_ok(when: String) -> bool:
	if when in ["always", "closed floors", "open floors"]:
		return true
	var re := RegEx.create_from_string("^(no )?buyer [a-z_]+$")
	return re.search(when) != null


static func _tower_error(v: Variant, pics: Dictionary) -> String:
	if not v is Dictionary:
		return "no tower"
	var t: Dictionary = v
	if not _is_picture(t.get("closed"), pics) or not _is_picture(t.get("cut"), pics):
		return "tower: closed / cut is not a known picture"
	if not _is_numbers(t.get("rect"), 4):
		return "tower: no rect"
	var k := _has_numbers(t, TOWER_NUMBERS)
	if k != "":
		return "tower: %s is not a number" % k
	if not t.get("seams") is Array:
		return "tower: no seams"
	for s: Variant in t["seams"]:
		if not s is Dictionary or not _is_number(s.get("open")) \
				or not _is_numbers(s.get("rows"), 2):
			return "tower: a seam is not {open, rows [from, to]}"
	if not t.get("tint") is Dictionary:
		return "tower: no tint"
	k = _has_numbers(t["tint"], TINT_NUMBERS)
	if k != "":
		return "tower tint: %s is not a number" % k
	return ""


static func _marks_error(v: Variant, pics: Dictionary) -> String:
	if not v is Dictionary:
		return "no marks"
	for m in MARKS:
		if not _is_picture(v.get(m), pics):
			return "mark %s is not a known picture" % m
	return ""


static func _slots_error(v: Variant) -> String:
	if not v is Array or (v as Array).is_empty():
		return "no slots"
	var seen := {}
	var tower_orders: Array[int] = []
	var water := 0
	for s: Variant in v:
		if not s is Dictionary or not s.get("id") is String or (s["id"] as String).is_empty():
			return "slots: an entry has no id"
		var id: String = s["id"]
		if seen.has(id):
			return "slot %s: id twice" % id
		seen[id] = true
		if not SLOT_KINDS.has(s.get("kind")):
			return "slot %s: kind %s is not one of %s" % [id, str(s.get("kind")), SLOT_KINDS]
		if not _is_number(s.get("order")) or not ALIGNS.has(s.get("align")):
			return "slot %s: no order or align" % id
		var k := _has_numbers(s, SLOT_NUMBERS)
		if k != "":
			return "slot %s: %s is not a number" % [id, k]
		if not _is_numbers(s.get("label"), 2):
			return "slot %s: label is not [x, y]" % id
		for m in MARKS:
			if s.get(m) != null and not _is_numbers(s[m], 4):
				return "slot %s: %s is not null or [x, y, w, h]" % [id, m]
		if s["kind"] == "tower":
			tower_orders.append(int(s["order"]))
		elif s["kind"] == "water":
			water += 1
	tower_orders.sort()
	var orders_ok := tower_orders.size() == TOWER_SLOTS
	for i in tower_orders.size():
		orders_ok = orders_ok and tower_orders[i] == i + 1
	if not orders_ok:
		return "tower slots have orders %s, want 1-%d" % [tower_orders, TOWER_SLOTS]
	if water == 0:
		return "no water slot"
	for id: String in BaseLayout.PAINTED:
		if not seen.has(id):
			return "no slot %s" % id
	return ""


static func _rooms_error(v: Variant, pics: Dictionary) -> String:
	if not v is Dictionary:
		return "no rooms"
	for id: Variant in v:
		var r: Variant = v[id]
		if not r is Dictionary or not _is_picture(r.get("whole"), pics):
			return "room %s: whole is not a known picture" % str(id)
		var hr: Variant = r.get("whole_h")
		if not hr is Dictionary or not HEIGHT_RULES.has(hr.get("rule")) \
				or (hr["rule"] != "slot" and not _is_number(hr.get("h"))):
			return "room %s: whole_h is not {rule slot | cap h | fixed h}" % id
		if not _is_numbers(r.get("tint"), 3):
			return "room %s: tint is not [r, g, b]" % id
		if r.has("items"):
			var e := _items_error(id, r, pics)
			if e != "":
				return e
		if r.has("person"):
			var p: Variant = r["person"]
			if not p is Dictionary or not _is_picture(p.get("picture"), pics) \
					or not PERSON_PLACES.has(p.get("place")):
				return "room %s: person is not {picture, place}" % id
			var k := _has_numbers(p, PackedStringArray(PERSON_NUMBERS[p["place"]]))
			if k == "" and r.has("items") and p["place"] != "beside_scaled":
				k = _has_numbers(p, PackedStringArray(["h"]))
			if k != "":
				return "room %s: person %s is not a number" % [id, k]
		if r.has("glow"):
			var g: Variant = r["glow"]
			if not g is Dictionary:
				return "room %s: glow is not an object" % id
			var k := _has_numbers(g, GLOW_NUMBERS)
			if k != "":
				return "room %s: glow %s is not a number" % [id, k]
			if r.has("items") and not (r["items"] as Array).any(
					func(it: Dictionary) -> bool: return it["name"] == g.get("item")):
				return "room %s: glow item %s is not one of its items" % [id, str(g.get("item"))]
	return ""


static func _items_error(id: String, r: Dictionary, pics: Dictionary) -> String:
	if not r["items"] is Array or (r["items"] as Array).is_empty() \
			or not _is_numbers(r.get("items_size"), 2) or not _is_number(r.get("items_h")):
		return "room %s: items need items_size [w, h] and items_h" % id
	var main_found := false
	for it: Variant in r["items"]:
		if not it is Dictionary or not it.get("name") is String \
				or not _is_picture(it.get("picture"), pics) or not _is_numbers(it.get("box"), 4):
			return "room %s: an item is not {name, picture, box}" % id
		main_found = main_found or it["name"] == r.get("main")
	if not main_found:
		return "room %s: main %s is not one of its items" % [id, str(r.get("main"))]
	return ""


static func _furniture_error(v: Variant) -> String:
	if not v is Dictionary:
		return "no furniture"
	var k := _has_numbers(v, FURNITURE_NUMBERS)
	if k != "":
		return "furniture: %s is not a number" % k
	if not v.get("person_scale") is Dictionary \
			or _has_numbers(v["person_scale"], PERSON_SCALE_NUMBERS) != "":
		return "furniture: person_scale is not {cap, per}"
	if not v.get("glow_shape") is Dictionary:
		return "furniture: no glow_shape"
	k = _has_numbers(v["glow_shape"], GLOW_SHAPE_NUMBERS)
	if k != "":
		return "furniture: glow_shape %s is not a number" % k
	if not _is_numbers(v["glow_shape"].get("color"), 3):
		return "furniture: glow_shape color is not [r, g, b]"
	return ""
