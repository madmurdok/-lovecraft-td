extends Node2D
## LT-219 (docs/design/LT-219-map-editor.md §2.3, §2.4, §4.6): the map editor's marks on the
## board's ground texture (a child of the ground root above MapLayer, so they lie on the tiles
## and on the terrace tops, which sample that texture): every cell a failing check names, filled
## in the check's colour with an outline (thicker for a check that is NEW since load), the stroke
## preview (the new terrain's tile colour or the new level digit, flat on the cell's current
## top) and the hovered cell. Not part of the game: no class_name.

const MapSheet := preload("res://tools/proto/map_sheet.gd")
const FAIL_ALPHA := 0.45
const FAIL_OUTLINE := 2.0  ## px on the ground texture
const NEW_OUTLINE := 4.0  ## a check that passed at load and fails now
const HOVER_FILL := Color(1, 1, 1, 0.3)
const HOVER_OUTLINE := 4.0
const HOVER_COLOR := Color.WHITE
const PREVIEW_ALPHA := 0.9  ## a terrain preview: the tile colour, nearly opaque
const LEVEL_FILL := Color(0, 0, 0, 0.45)  ## under a level digit
const LEVEL_FONT := 0.6  ## a level digit's size, in cells

var view: BoardView
var hover := BoardView.OFF_BOARD
var bad := {}  ## cell -> index into fails (MapSheet.bad)
var fails: Array = []  ## MapSheet.fails: the failing checks' entries
var new_codes: Array = []  ## codes of the checks that passed at load and fail now
var preview := {}  ## cell -> Color (terrain) or int (level) painted by the open stroke


## The marks to draw, in drawing order, as [cell, fill: Color, outline_px: float, outline:
## Color]: failing cells (check colour at FAIL_ALPHA; outline FAIL_OUTLINE, NEW_OUTLINE when the
## check is in `new_codes`), then the stroke preview (no outline; a level gets LEVEL_FILL under
## its digit), then the hovered cell (HOVER_FILL, HOVER_OUTLINE) on top. Pure: what tests pin.
static func marks(p_bad: Dictionary, p_fails: Array, p_new_codes: Array, p_hover: Vector2i,
		p_preview: Dictionary) -> Array:
	var out: Array = []
	for c: Vector2i in p_bad:
		var i := int(p_bad[c])
		var col: Color = MapSheet.FAIL_COLOURS[i % MapSheet.FAIL_COLOURS.size()]
		var is_new := i < p_fails.size() and p_new_codes.has(str(p_fails[i]["code"]))
		out.append([c, Color(col, FAIL_ALPHA), NEW_OUTLINE if is_new else FAIL_OUTLINE, col])
	for c: Vector2i in p_preview:
		var v: Variant = p_preview[c]
		var fill := LEVEL_FILL
		if v is Color:
			fill = Color(v as Color, PREVIEW_ALPHA)
		out.append([c, fill, 0.0, Color.TRANSPARENT])
	if p_hover != BoardView.OFF_BOARD:
		out.append([p_hover, HOVER_FILL, HOVER_OUTLINE, HOVER_COLOR])
	return out


## Shows a check: MapSheet.bad and .fails, with the checks in `p_new_codes` tagged NEW.
func set_check(p_bad: Dictionary, p_fails: Array, p_new_codes: Array) -> void:
	bad = p_bad
	fails = p_fails
	new_codes = p_new_codes
	queue_redraw()


func _draw() -> void:
	if view == null or view.grid == null:
		return
	for mk: Array in marks(bad, fails, new_codes, hover, preview):
		var c: Vector2i = mk[0]
		if not view.grid.contains(c):
			continue
		view.fill_cell(self, c, mk[1])
		if mk[2] > 0.0:
			view.outline_cell(self, c, mk[3], mk[2])
	var f := ThemeDB.fallback_font
	var size := int(view.cells_to_px(LEVEL_FONT))
	for c: Vector2i in preview:
		var v: Variant = preview[c]
		if v is Color or not view.grid.contains(c):
			continue
		var s := str(v)
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		var at := view.ground(view.grid.centre(c)) + Vector2(-w.x * 0.5, size * 0.35)
		draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
