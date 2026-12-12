class_name BuildingArt
extends RefCounted
## LT-213 §6: the painted cards of towers, barricades and posts (the brushwork contract, §8):
## `<dir>/<key>/sprite.json` + `<key>.png` (body) + optional `<key>-glow.png` (white lit parts,
## tinted in game). Keys: a tower id of data/towers.json (or `<id>-l3a` / `<id>-l3b` for a
## level-3 branch, owner decision "30: плюс ветки 3-го уровня"), "barricade", "post_man",
## "post_lantern". A key without a sprite.json has no card: EntityLayer then draws today's
## marker (the fallback), so code ships before the art. PNGs are read raw (as LT-238's map
## art), mipmapped once and cached per key.

const DIR := "res://assets/buildings"
const PX_PER_CELL := 160  ## the contract's scale: art pixels per cell (one hex, flat to flat)
const NO_MUZZLE := Vector2(-1, -1)
const KEY_BARRICADE := "barricade"
const KEY_BARRICADE_DAMAGED := "barricade-damaged"  ## optional, shown below 50 % HP
const KEY_POST_MAN := "post_man"
const KEY_POST_LANTERN := "post_lantern"


## One building card: its textures and the art-pixel points the board places it by.
class Card:
	extends RefCounted
	var key := ""
	var texture: Texture2D
	var glow: Texture2D  ## null when the art has no glow layer
	var size := Vector2.ZERO  ## canvas, art px
	var foot := Vector2.ZERO  ## sprite.json `anchor`, art px: stands on the plinth top centre
	var muzzle := NO_MUZZLE  ## sprite.json `muzzle`, art px; NO_MUZZLE when not given
	var px_per_cell := float(PX_PER_CELL)
	var placeholder := false

	func has_muzzle() -> bool:
		return muzzle != NO_MUZZLE


static var _shared: BuildingArt

var dir := DIR
var _cards: Dictionary[String, Card] = {}  ## key -> card, or null when the key has none


func _init(p_dir := DIR) -> void:
	dir = p_dir


## The one catalogue of the shipped art (cached across boards).
static func shared() -> BuildingArt:
	if _shared == null:
		_shared = BuildingArt.new()
	return _shared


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
	if not t.branch.is_empty():
		var branch_key := "%s-l3%s" % [id, t.branch]
		if card(branch_key) != null:
			return branch_key
	return id


## The card of tower `t` (key_of), or null: the tower draws its marker.
func tower_card(t: TowerRecord) -> Card:
	var key := key_of(t)
	return card(key) if not key.is_empty() else null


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
	var tex := _texture(base.path_join(key + ".png"))
	if tex == null:
		push_error("BuildingArt %s: no readable %s.png" % [base, key])
		return null
	var c := Card.new()
	c.key = key
	c.texture = tex
	c.glow = _texture(base.path_join(key + "-glow.png"))
	c.size = tex.get_size()
	c.foot = _vec(meta["anchor"])
	c.px_per_cell = float(meta["px_per_cell"])
	if meta.has("muzzle"):
		c.muzzle = _vec(meta["muzzle"])
	c.placeholder = bool(meta.get("placeholder", false))
	return c


## LT-213 §6 item 7: why the parsed sprite.json `meta` is not a usable card ("" when it is):
## it must be an object with `px_per_cell` equal to PX_PER_CELL and an `anchor` [x, y];
## `muzzle`, when present, must be [x, y] too.
static func meta_error(meta: Variant) -> String:
	if not meta is Dictionary:
		return "not a JSON object"
	var d: Dictionary = meta
	if not d.has("px_per_cell"):
		return "no px_per_cell"
	if not (d["px_per_cell"] is float or d["px_per_cell"] is int) \
			or int(d["px_per_cell"]) != PX_PER_CELL or float(d["px_per_cell"]) != PX_PER_CELL:
		return "px_per_cell is %s, the contract is %d" % [str(d["px_per_cell"]), PX_PER_CELL]
	if not d.has("anchor"):
		return "no anchor"
	if not _is_point(d["anchor"]):
		return "anchor is not [x, y]"
	if d.has("muzzle") and not _is_point(d["muzzle"]):
		return "muzzle is not [x, y]"
	return ""


static func _is_point(v: Variant) -> bool:
	return v is Array and v.size() == 2 and (v[0] is float or v[0] is int) \
		and (v[1] is float or v[1] is int)


static func _vec(v: Array) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))


static func _texture(path: String) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	# the raw bytes (as LT-238's map art; export_presets includes them): no import resource
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK or img.is_empty():
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
