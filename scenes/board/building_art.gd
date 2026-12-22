class_name BuildingArt
extends RefCounted
## LT-213 §6: the painted cards of towers, barricades and posts (the brushwork contract, §8):
## `<dir>/<key>/sprite.json` + `<key>.png` (body) + optional `<key>-glow.png` (white lit parts,
## tinted in game). Keys: a tower id of data/towers.json (or `<id>-l3a` / `<id>-l3b` for a
## level-3 branch, owner decision "30: плюс ветки 3-го уровня"), "barricade", "post_man"
## (LT-251: its glow layer is the men's hand lanterns; no "post_lantern"). A key without a
## sprite.json has no card: EntityLayer then draws today's marker (the fallback), so code
## ships before the art. PNGs load through their import
## (lossless texture; an export ships only the import, never the raw file), are mipmapped once
## and cached per key.
## LT-249 (docs/design/LT-249-aiming-towers.md §1.1): a card may also turn one part (barrel,
## harpoon gun, rifle, lamp): sprite.json `aim` {pivot, elevation, rest, over, arc} + `<key>-aim.png`
## (the turning part in the same canvas, at rest pointing right) + optional `<key>-aim-glow.png`;
## then `muzzle` is a pixel of the aim layer. A card without `aim` draws as before.
## LT-154: enemy cards use the same contract under ENEMY_DIR (key = the enemy def id), plus an
## optional `center` (the body's centre, art px; LT-155 §4). An enemy glow layer is painted in
## its own colour and drawn untinted.
## LT-250 (docs/design/LT-250-barricade-variants.md): barricade variants "barricade",
## "barricade-2" ... "barricade-6" (probed in order, the first missing key ends the list), each
## with an optional own "<key>-damaged" card shown below half HP. The variant of a barricade is
## fixed by its cell (variant_index), so neighbouring barricades differ and a cell never swaps.
## LT-257: annex cards use the same contract under ROOM_DIR (key = the room id; canvas 160 x 128,
## LT-226 §3); BandAnnexes draws them on the board, a hut where a room has none.

const DIR := "res://assets/buildings"
const ENEMY_DIR := "res://assets/enemies"
const ROOM_DIR := "res://assets/rooms"  ## LT-257: annex cards, keyed by room id
const PX_PER_CELL := 160  ## the contract's scale: art pixels per cell (one hex, flat to flat)
const NO_MUZZLE := Vector2(-1, -1)
const NO_GLOW := Vector2(-1, -1)  ## Card.glow_point() of a card with no (or an empty) glow layer
const KEY_BARRICADE := "barricade"
const BARRICADE_DAMAGED_SUFFIX := "-damaged"  ## LT-250: a variant's own damaged card key suffix
const BARRICADE_VARIANT_MAX := 8  ## LT-250: probe cap of barricade-2 ... barricade-<max>
const KEY_POST_MAN := "post_man"
const PICK_ALPHA := 0.25  ## a card pixel with at least this alpha takes a click (Card.mask)
const AIM_SUFFIX := "-aim"  ## LT-249: `<key>-aim.png`, `<key>-aim-glow.png`
const AIM_LEVEL_DEG := 10.0  ## LT-249: the barrel (muzzle - pivot) within this of 3 o'clock
const AIM_LEN := Vector2(16, 96)  ## LT-249: the barrel's length range, art px
const AIM_ELEVATION_DEG := Vector2(-45, 60)  ## LT-249: the elevation values' range, degrees
## LT-260 §4 B: a packed card's layers share one atlas texture, so one building's draws batch.
## ATLAS_PAD art px of each layer's edge pixels repeated round it (the clamp a lone texture
## gets), its region at a multiple of ATLAS_PAD inside an ATLAS_CELL-aligned cell: the mipmaps
## of levels up to log2(ATLAS_PAD) never mix two layers.
const ATLAS_PAD := 16
const ATLAS_CELL := 64
const ATLAS_DOT_R := 24  ## px: the white disc's radius in its ATLAS_CELL cell (state dots)


## One building card: its textures and the art-pixel points the board places it by.
class Card:
	extends RefCounted
	var key := ""
	var texture: Texture2D
	var glow: Texture2D  ## null when the art has no glow layer
	var size := Vector2.ZERO  ## canvas, art px
	var foot := Vector2.ZERO  ## sprite.json `anchor`, art px: stands on the plinth top centre
	var muzzle := NO_MUZZLE  ## sprite.json `muzzle`, art px; NO_MUZZLE when not given
	## LT-154: sprite.json `center`, art px: the body's centre (enemy overlay rings, pick, shot
	## ends); the canvas centre when not given
	var center := Vector2.ZERO
	var px_per_cell := float(PX_PER_CELL)
	var placeholder := false
	## LT-213/S10: the body's opaque pixels (alpha >= PICK_ALPHA), built once at load: a click
	## on the transparent canvas round the building falls through to what is behind it.
	var mask: BitMap
	## LT-249 §1.1: the turning layer (null: the card has no `aim`), its optional lit layer,
	## and the sprite.json `aim` fields (angles in radians, headings on the ground).
	var aim: Texture2D
	var aim_glow: Texture2D
	var pivot := Vector2.ZERO  ## `aim.pivot`, art px
	var aim_rest := 0.0  ## `aim.rest`, rad (0 = board right, PI/2 = towards the viewer)
	var aim_elevation := Vector2.ZERO  ## `aim.elevation` [at min_range, at range], rad
	var aim_over := false  ## `aim.over`: the aim layer always over the body
	var aim_arc := Vector2(NAN, NAN)  ## `aim.arc` [from, to], rad, clockwise; NAN: full turn
	## LT-260 §4 B: the one atlas texture every layer above is a region of (null: the card is
	## not packed, its layers are lone textures), a white region (notches) and a white disc
	## region (state dots) of the same atlas, both null when not packed.
	var atlas: Texture2D
	var white: Texture2D
	var dot: Texture2D
	var _glow_point := Vector2(INF, INF)  ## glow_point()'s cache; INF until first asked
	var _silhouette: Texture2D  ## silhouette()'s cache; null until first asked

	## LT-154: the body's shape in white (the body PNG's alpha, rgb 1), mipmapped like the body;
	## drawn over an enemy card with a colour modulate it blends the art toward that colour (the
	## madness red). Built once on first use, then cached.
	func silhouette() -> Texture2D:
		if _silhouette == null and texture != null:
			var img := texture.get_image().duplicate() as Image
			img.clear_mipmaps()
			if img.is_compressed():
				img.decompress()
			img.convert(Image.FORMAT_RGBA8)
			for y in img.get_height():
				for x in img.get_width():
					img.set_pixel(x, y, Color(1, 1, 1, img.get_pixel(x, y).a))
			_silhouette = BuildingArt._texture(img)
		return _silhouette

	func has_muzzle() -> bool:
		return muzzle != NO_MUZZLE

	## LT-249: whether the card turns a part (sprite.json `aim` and its `-aim.png` loaded).
	func has_aim() -> bool:
		return aim != null

	## LT-249: whether `aim.arc` limits the heading.
	func has_arc() -> bool:
		return not is_nan(aim_arc.x)

	## LT-249: the barrel at rest, art px: muzzle - pivot.
	func barrel() -> Vector2:
		return muzzle - pivot

	## LT-251: the alpha-weighted centre of the glow layer, art px (a post man's hand lantern),
	## or NO_GLOW when the card has no glow layer or it is fully transparent. Derived from the
	## glow PNG (no sprite.json point, so no art change), once on first use, then cached.
	func glow_point() -> Vector2:
		if _glow_point.x == INF:
			_glow_point = BuildingArt.alpha_centroid(glow.get_image()) if glow != null else NO_GLOW
		return _glow_point

	## Whether art pixel `q` (art px from the canvas top left) is an opaque body pixel.
	func opaque_at(q: Vector2) -> bool:
		var x := floori(q.x)
		var y := floori(q.y)
		if x < 0 or y < 0 or x >= int(size.x) or y >= int(size.y):
			return false
		return mask == null or mask.get_bit(x, y)


static var _shared: BuildingArt
static var _enemies: BuildingArt
static var _rooms: BuildingArt

var dir := DIR
## LT-260 §4 B: pack each card's layers into one atlas (pack_card). Off for the enemy and
## annex catalogues: an annex card is a 3D material texture, which an AtlasTexture is not.
var pack := true
var _cards: Dictionary[String, Card] = {}  ## key -> card, or null when the key has none
## LT-213/S10: tower id -> {branch -> resolved key_of}, so a frame's key_of formats no string
var _tower_keys: Dictionary[String, Dictionary] = {}
## LT-250: the barricade variant keys found by barricade_keys(), probed once per catalogue
var _barricade_keys: Array[String] = []
var _barricade_probed := false


func _init(p_dir := DIR, p_pack := true) -> void:
	dir = p_dir
	pack = p_pack


## The one catalogue of the shipped art (cached across boards).
static func shared() -> BuildingArt:
	if _shared == null:
		_shared = BuildingArt.new()
	return _shared


## LT-154: the one catalogue of the shipped enemy art (keyed by enemy def id, cached).
static func enemies() -> BuildingArt:
	if _enemies == null:
		_enemies = BuildingArt.new(ENEMY_DIR, false)
	return _enemies


## LT-257: the one catalogue of the shipped annex art (keyed by room id, cached).
static func rooms() -> BuildingArt:
	if _rooms == null:
		_rooms = BuildingArt.new(ROOM_DIR, false)
	return _rooms


## The card of `key`, or null when it has no art (no sprite.json) or its files are broken
## (reported with push_error, never a silent default).
func card(key: String) -> Card:
	if _cards.has(key):
		return _cards[key]
	var c := _load(key)
	_cards[key] = c
	return c


## LT-213 Q2 (owner: 30 sets): the art key of tower `t`: `<id>-l3<branch>` for a level-3
## branch tower when that art exists, else the base `<id>`. "" for a record without a def.
func key_of(t: TowerRecord) -> String:
	if t == null or t.def == null:
		return ""
	var id := t.def.id
	if t.branch.is_empty():
		return id
	if not _tower_keys.has(id):
		_tower_keys[id] = {}
	var by_branch: Dictionary = _tower_keys[id]
	if by_branch.has(t.branch):
		return by_branch[t.branch]
	var branch_key := "%s-l3%s" % [id, t.branch]
	var key := branch_key if card(branch_key) != null else id
	by_branch[t.branch] = key
	return key


## The card of tower `t` (key_of), or null: the tower draws its marker.
func tower_card(t: TowerRecord) -> Card:
	var key := key_of(t)
	return card(key) if not key.is_empty() else null


## LT-250 D5: the barricade variant keys with art, in order: "barricade", then "barricade-2",
## "barricade-3", ... up to BARRICADE_VARIANT_MAX, stopping at the first key without a card
## (missing or broken: a gap ends the list). Empty when "barricade" itself has no card.
## Probed once per catalogue.
func barricade_keys() -> Array[String]:
	if _barricade_probed:
		return _barricade_keys
	_barricade_probed = true
	if card(KEY_BARRICADE) == null:
		return _barricade_keys
	_barricade_keys.append(KEY_BARRICADE)
	for i in range(2, BARRICADE_VARIANT_MAX + 1):
		var key := "%s-%d" % [KEY_BARRICADE, i]
		if card(key) == null:
			break
		_barricade_keys.append(key)
	return _barricade_keys


## LT-250 D1: the variant of a barricade on `cell` among `n` variants: posmod(x - y, n), 0 when
## n <= 0. Pure arithmetic on the cell (no RNG, no sim state). A hex neighbour (axial offsets
## (+-1,0) (0,+-1) (1,-1) (-1,1)) changes x - y by +-1 or +-2, so with n >= 3 no two adjacent
## hex cells share a variant; a square neighbour changes it by +-1, distinct for n >= 2.
static func variant_index(cell: Vector2i, n: int) -> int:
	return posmod(cell.x - cell.y, n) if n > 0 else 0


## LT-250 D4/D6: the card of a barricade on `cell`: its variant's card (variant_index over
## barricade_keys), or, when `damaged`, that variant's own "<key>-damaged" card if it has one
## (never another variant's). Null when there is no barricade art: today's stakes are drawn.
func barricade_card(cell: Vector2i, damaged: bool) -> Card:
	var keys := barricade_keys()
	if keys.is_empty():
		return null
	var key := keys[variant_index(cell, keys.size())]
	if damaged:
		var d := card(key + BARRICADE_DAMAGED_SUFFIX)
		if d != null:
			return d
	return card(key)


func _load(key: String) -> Card:
	var base := dir.path_join(key)
	var meta_path := base.path_join("sprite.json")
	if not FileAccess.file_exists(meta_path):
		return null
	var meta: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_path))
	var err := meta_error(meta)
	if not err.is_empty():
		push_error("BuildingArt %s: %s" % [meta_path, err])
		return null
	var img := _image(base.path_join(key + ".png"))
	if img == null:
		push_error("BuildingArt %s: no readable %s.png" % [base, key])
		return null
	err = canvas_error(meta, img.get_size())
	if not err.is_empty():
		push_error("BuildingArt %s: %s.png %s" % [meta_path, key, err])
		return null
	var glow_img := _image(base.path_join(key + "-glow.png"))
	if glow_img != null:
		err = canvas_error(meta, glow_img.get_size())
		if not err.is_empty():
			push_error("BuildingArt %s: %s-glow.png %s" % [meta_path, key, err])
			return null
	var aim_img: Image = null
	var aim_glow_img: Image = null
	if meta.has("aim"):  # LT-249: the block decides; an -aim.png without it is not loaded
		aim_img = _image(base.path_join(key + AIM_SUFFIX + ".png"))
		if aim_img == null:
			push_error("BuildingArt %s: aim without a readable %s%s.png" % [base, key, AIM_SUFFIX])
			return null
		err = canvas_error(meta, aim_img.get_size())
		if not err.is_empty():
			push_error("BuildingArt %s: %s%s.png %s" % [meta_path, key, AIM_SUFFIX, err])
			return null
		aim_glow_img = _image(base.path_join(key + AIM_SUFFIX + "-glow.png"))
		if aim_glow_img != null:
			err = canvas_error(meta, aim_glow_img.get_size())
			if not err.is_empty():
				push_error("BuildingArt %s: %s%s-glow.png %s" % [meta_path, key, AIM_SUFFIX, err])
				return null
	var c := Card.new()
	c.key = key
	c.mask = BitMap.new()
	c.mask.create_from_image_alpha(img, PICK_ALPHA)  # before the mipmaps: level 0 only
	if pack:
		pack_card(c, img, glow_img, aim_img, aim_glow_img)
	else:
		c.texture = _texture(img)
		c.glow = _texture(glow_img) if glow_img != null else null
		if aim_img != null:
			c.aim = _texture(aim_img)
			c.aim_glow = _texture(aim_glow_img) if aim_glow_img != null else null
	c.size = img.get_size()
	c.foot = _vec(meta["anchor"])
	c.px_per_cell = float(meta["px_per_cell"])
	if meta.has("muzzle"):
		c.muzzle = _vec(meta["muzzle"])
	c.center = _vec(meta["center"]) if meta.has("center") else c.size / 2.0
	c.placeholder = bool(meta.get("placeholder", false))
	if aim_img != null:
		var a: Dictionary = meta["aim"]
		c.pivot = _vec(a["pivot"])
		if a.has("elevation"):
			c.aim_elevation = Vector2(deg_to_rad(float(a["elevation"][0])),
				deg_to_rad(float(a["elevation"][1])))
		c.aim_rest = deg_to_rad(float(a.get("rest", 0.0)))
		c.aim_over = bool(a.get("over", false))
		if a.has("arc"):
			c.aim_arc = Vector2(deg_to_rad(float(a["arc"][0])), deg_to_rad(float(a["arc"][1])))
	return c


## LT-213 §6 item 7: why the parsed sprite.json `meta` is not a usable card ("" when it is):
## it must be an object with `px_per_cell` equal to PX_PER_CELL, a `canvas` [w, h] of positive
## whole numbers and an `anchor` [x, y]; `muzzle` and `center`, when present, must be [x, y] too.
static func meta_error(meta: Variant) -> String:
	if not meta is Dictionary:
		return "not a JSON object"
	var d: Dictionary = meta
	if not d.has("px_per_cell"):
		return "no px_per_cell"
	if not (d["px_per_cell"] is float or d["px_per_cell"] is int) \
			or int(d["px_per_cell"]) != PX_PER_CELL or float(d["px_per_cell"]) != PX_PER_CELL:
		return "px_per_cell is %s, the contract is %d" % [str(d["px_per_cell"]), PX_PER_CELL]
	if not d.has("canvas"):
		return "no canvas"
	if not _is_point(d["canvas"]) or not _is_whole(d["canvas"][0]) \
			or not _is_whole(d["canvas"][1]):
		return "canvas is not [w, h] of positive whole numbers"
	if not d.has("anchor"):
		return "no anchor"
	if not _is_point(d["anchor"]):
		return "anchor is not [x, y]"
	if d.has("muzzle") and not _is_point(d["muzzle"]):
		return "muzzle is not [x, y]"
	if d.has("center") and not _is_point(d["center"]):
		return "center is not [x, y]"
	if d.has("aim"):
		return aim_error(d)
	return ""


## LT-249 §1.1: why the `aim` block of the (otherwise meta_error-clean) sprite.json `d` is not
## usable ("" when it is): an object with a `pivot` [x, y], a `muzzle` on the card whose barrel
## (muzzle - pivot) points right within AIM_LEVEL_DEG and is AIM_LEN long, and the optional
## `elevation` [lo, hi] (numbers in AIM_ELEVATION_DEG, lo <= hi), `rest` (number), `over`
## (bool) and `arc` [from, to] (numbers).
static func aim_error(d: Dictionary) -> String:
	if not d["aim"] is Dictionary:
		return "aim is not an object"
	var a: Dictionary = d["aim"]
	if not a.has("pivot") or not _is_point(a["pivot"]):
		return "aim.pivot is not [x, y]"
	if not d.has("muzzle"):
		return "aim without a muzzle"
	var barrel := _vec(d["muzzle"]) - _vec(a["pivot"])
	if barrel.length() < AIM_LEN.x or barrel.length() > AIM_LEN.y:
		return "aim barrel (muzzle - pivot) is %.1f px long, the contract is %d..%d" \
			% [barrel.length(), int(AIM_LEN.x), int(AIM_LEN.y)]
	if absf(rad_to_deg(barrel.angle())) > AIM_LEVEL_DEG:
		return "aim barrel (muzzle - pivot) is %.1f deg off level, the contract is %d" \
			% [absf(rad_to_deg(barrel.angle())), int(AIM_LEVEL_DEG)]
	if a.has("elevation"):
		var e: Variant = a["elevation"]
		if not _is_point(e) or float(e[0]) > float(e[1]) \
				or float(e[0]) < AIM_ELEVATION_DEG.x or float(e[1]) > AIM_ELEVATION_DEG.y:
			return "aim.elevation is not [lo, hi] degrees in %d..%d with lo <= hi" \
				% [int(AIM_ELEVATION_DEG.x), int(AIM_ELEVATION_DEG.y)]
	if a.has("rest") and not (a["rest"] is float or a["rest"] is int):
		return "aim.rest is not a number"
	if a.has("over") and not a["over"] is bool:
		return "aim.over is not a bool"
	if a.has("arc") and not _is_point(a["arc"]):
		return "aim.arc is not [from, to]"
	return ""


## LT-213/S10: why a PNG of `size` px does not fit the (meta_error-clean) `meta`'s `canvas`
## ("" when it does): the art would be placed by anchors of another canvas.
static func canvas_error(meta: Dictionary, size: Vector2i) -> String:
	var want := Vector2i(int(meta["canvas"][0]), int(meta["canvas"][1]))
	if size != want:
		return "is %dx%d, sprite.json canvas is %dx%d" % [size.x, size.y, want.x, want.y]
	return ""


static func _is_whole(v: Variant) -> bool:
	return float(v) >= 1.0 and float(v) == floorf(float(v))


static func _is_point(v: Variant) -> bool:
	return v is Array and v.size() == 2 and (v[0] is float or v[0] is int) \
		and (v[1] is float or v[1] is int)


## LT-251: the alpha-weighted centroid of `img` (level 0), in pixels from its top left,
## measured at pixel centres; NO_GLOW for a null or fully transparent image.
static func alpha_centroid(img: Image) -> Vector2:
	if img == null or img.is_empty():
		return NO_GLOW
	var sum := Vector2.ZERO
	var total := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var a := img.get_pixel(x, y).a
			if a > 0.0:
				sum += Vector2(x + 0.5, y + 0.5) * a
				total += a
	return sum / total if total > 0.0 else NO_GLOW


static func _vec(v: Array) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))


## LT-213/S13: the image of the PNG at `path`, or null. An imported PNG loads through
## ResourceLoader (the import is lossless, so get_image() gives the art pixels): an exported
## build has only `<png>.import` + the .ctex, not the raw file. A PNG without an import (added
## while no editor ran) falls back to its raw bytes, which only works outside an export.
static func _image(path: String) -> Image:
	var img: Image = null
	if ResourceLoader.exists(path, "Texture2D"):
		var tex := ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) \
				as Texture2D
		if tex != null:
			img = tex.get_image()
			if img != null:
				img = img.duplicate() as Image  # mipmaps are added in place: not the texture's own
	elif FileAccess.file_exists(path):
		img = Image.new()
		if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
			return null
	if img == null or img.is_empty():
		return null
	if img.is_compressed() and img.decompress() != OK:
		return null
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


## LT-260 §4 B: card `c`'s layers (body `img`, the optional `glow`, `aim`, `aim_glow` images,
## one canvas size) packed side by side into one mipmapped atlas, plus an ATLAS_CELL column
## holding a white square and a white disc; c.texture / glow / aim / aim_glow / white / dot
## become AtlasTextures of it (null for a missing layer) and c.atlas the atlas itself. Each
## layer sits in an ATLAS_CELL-aligned cell, ATLAS_PAD from its corner, with its edge pixels
## repeated ATLAS_PAD px round it: linear filtering and the mipmaps up to level
## log2(ATLAS_PAD) read what a lone (edge-clamped) texture of the layer would.
static func pack_card(c: Card, img: Image, glow: Image, aim: Image, aim_glow: Image) -> void:
	var layers: Array[Image] = [img, glow, aim, aim_glow]
	var w := img.get_width()
	var h := img.get_height()
	var cell := Vector2i(_cell_len(w + 2 * ATLAS_PAD), _cell_len(h + 2 * ATLAS_PAD))
	var used := 0
	for l in layers:
		if l != null:
			used += 1
	var atlas_img := Image.create(cell.x * used + ATLAS_CELL, maxi(cell.y, 2 * ATLAS_CELL),
		false, Image.FORMAT_RGBA8)
	var at: Array[Vector2i] = []  # each layer's region origin; (-1, -1) when missing
	var x := 0
	for l in layers:
		if l == null:
			at.append(Vector2i(-1, -1))
			continue
		atlas_img.blit_rect(_padded(l), Rect2i(0, 0, w + 2 * ATLAS_PAD, h + 2 * ATLAS_PAD),
			Vector2i(x, 0))
		at.append(Vector2i(x + ATLAS_PAD, ATLAS_PAD))
		x += cell.x
	atlas_img.fill_rect(Rect2i(x, 0, ATLAS_CELL, ATLAS_CELL), Color.WHITE)
	var r := float(ATLAS_DOT_R)
	var o := Vector2(x + ATLAS_CELL * 0.5, ATLAS_CELL * 1.5)
	var o_px := o - Vector2.ONE * 0.5  # the disc centre, measured to pixel corners
	for py in range(ATLAS_CELL, 2 * ATLAS_CELL):
		for px in range(x, x + ATLAS_CELL):
			var d := Vector2(px, py).distance_to(o_px)
			atlas_img.set_pixel(px, py, Color(1, 1, 1, clampf(r + 0.5 - d, 0.0, 1.0)))
	c.atlas = _texture(atlas_img)
	var tex: Array[Texture2D] = []
	for i in layers.size():
		tex.append(_region(c.atlas, Rect2(at[i], Vector2(w, h))) if at[i].x >= 0 else null)
	c.texture = tex[0]
	c.glow = tex[1]
	c.aim = tex[2]
	c.aim_glow = tex[3]
	# the white square's middle: its mipmaps stay white down to an ATLAS_CELL-wide texel
	c.white = _region(c.atlas, Rect2(x + ATLAS_CELL * 0.25, ATLAS_CELL * 0.25,
		ATLAS_CELL * 0.5, ATLAS_CELL * 0.5))
	c.dot = _region(c.atlas, Rect2(o - Vector2(r, r), Vector2(r, r) * 2.0))


## LT-260: `n` rounded up to a whole number of ATLAS_CELLs.
static func _cell_len(n: int) -> int:
	return ceili(float(n) / ATLAS_CELL) * ATLAS_CELL


## LT-260: `img` with ATLAS_PAD px round it, each filled with the nearest edge pixel.
static func _padded(img: Image) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var p := ATLAS_PAD
	var out := Image.create(w + 2 * p, h + 2 * p, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(p, p))
	for i in p:  # rows first (body width), then whole padded columns (fills the corners)
		out.blit_rect(img, Rect2i(0, 0, w, 1), Vector2i(p, i))
		out.blit_rect(img, Rect2i(0, h - 1, w, 1), Vector2i(p, p + h + i))
	var left := out.get_region(Rect2i(p, 0, 1, h + 2 * p))
	var right := out.get_region(Rect2i(p + w - 1, 0, 1, h + 2 * p))
	for i in p:
		out.blit_rect(left, Rect2i(0, 0, 1, h + 2 * p), Vector2i(i, 0))
		out.blit_rect(right, Rect2i(0, 0, 1, h + 2 * p), Vector2i(p + w + i, 0))
	return out


static func _region(atlas: Texture2D, r: Rect2) -> AtlasTexture:
	var t := AtlasTexture.new()
	t.atlas = atlas
	t.region = r
	return t


static func _texture(img: Image) -> Texture2D:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
