extends RefCounted
## LT-219 (docs/design/LT-219-map-editor.md §4.5): the map editor's headless model. Holds one
## map folder's map.json object, paints terrain and heights cell by cell, keeps undo / redo per
## stroke and saves only a map MapCheck accepts. Headless, no RNG. Preload it; no class_name.
##
## Paint rules (§2.3): the lighthouse is locked (never paints `L`, never repaints an `L` cell);
## painting `~` on a map with heights also sets the height to 0 in the same step; heights only on
## a v3 map and never on `~` / `L` cells; a paint that changes nothing records nothing.
## The model changes only characters of `rows[y]` / `heights[y]`; every other key is written back
## as read (ExportMap.json_text, the writer of every library map).

const MapCheck := preload("res://tools/mapgen/map_check.gd")
const ExportMap := preload("res://tools/mapgen/export_map.gd")
const KINDS := ".#^~S"  ## the terrain characters a stroke may paint (no `L`)

static var open_error := ""  ## why the last open() returned null

var dir := ""
var root: Dictionary = {}  ## map.json's object, ints restored (ExportMap._ints)
var grid: GridTopology
var dirty := false  ## text() differs from the last loaded / saved text
var undo_stack: Array = []  ## one Array of _stroke records per stroke, oldest first
var redo_stack: Array = []
var error := ""  ## the last refusal or failure, for the panel
## The open stroke's records [tx, ty, old_row_ch, old_h_ch, new_row_ch, new_h_ch] (h "" without
## heights), in paint order; null between strokes.
var _stroke: Variant = null
var _quit_armed := false
var _clean_text := ""


## The model of `<p_dir>/map.json`, or null when it cannot be edited (open_error says why). Refuses
## a missing file, a non-object, rows that are not `height` strings of `width` characters, heights
## of another size, an unknown grid.
static func open(p_dir: String) -> RefCounted:
	var d := p_dir.trim_suffix("/")
	var why := ""
	var text := FileAccess.get_file_as_string("%s/map.json" % d)
	var parsed: Variant = JSON.parse_string(text) if text != "" else null
	if text == "":
		why = "no %s/map.json" % d
	elif not parsed is Dictionary:
		why = "map.json is not a JSON object"
	else:
		why = _shape_error(ExportMap._ints(parsed))
	open_error = why
	if why != "":
		return null
	var e := new()
	e.dir = d
	e.root = parsed
	e.grid = GridFactory.make(str(parsed.get("grid", "square")), parsed["width"], parsed["height"])
	e._clean_text = e.text()
	return e


## "" when `r` has the shape the model edits, else why not.
static func _shape_error(r: Dictionary) -> String:
	var w: Variant = r.get("width")
	var h: Variant = r.get("height")
	if not w is int or not h is int or w < 1 or h < 1:
		return "width and height must be positive integers"
	if GridFactory.make(str(r.get("grid", "square")), w, h) == null:
		return "unknown grid \"%s\"" % str(r.get("grid"))
	for key: String in ["rows", "heights"]:
		if key == "heights" and not r.has(key):
			continue
		var rows: Variant = r.get(key)
		if not rows is Array or rows.size() != h:
			return "%s must be %d strings" % [key, h]
		for row: Variant in rows:
			if not row is String or row.length() != w:
				return "%s must be strings of %d characters" % [key, w]
	return ""


## True on a v3 map (the only one with heights).
func has_heights() -> bool:
	return int(root.get("version", 1)) == 3 and root.has("heights")


## The terrain character of `cell` (`~#.^SL`).
func kind_char(cell: Vector2i) -> String:
	var t := grid.text_of(cell)
	return (root["rows"][t.y] as String)[t.x]


## The height digit of `cell` as an int, 0 on a map without heights.
func level(cell: Vector2i) -> int:
	if not has_heights():
		return 0
	var t := grid.text_of(cell)
	return int((root["heights"][t.y] as String)[t.x])


## Opens a stroke (mouse press); the paints until end_stroke() are one undo step.
func begin_stroke() -> void:
	end_stroke()
	_stroke = []


## Paints terrain `ch` on `cell`. False when refused (error set) or when nothing changes.
func paint_kind(cell: Vector2i, ch: String) -> bool:
	if ch.length() != 1 or not KINDS.contains(ch):
		error = "cannot paint \"%s\" (the lighthouse is locked)" % ch if ch == "L" \
			else "unknown terrain \"%s\"" % ch
		return false
	if not grid.contains(cell):
		return false
	var old := kind_char(cell)
	if old == "L":
		error = "the lighthouse is locked"
		return false
	var old_h := _h_char(cell)
	var new_h := "0" if ch == "~" and old_h != "" else old_h
	if old == ch and old_h == new_h:
		return false
	_record(cell, old, old_h, ch, new_h)
	return true


## Paints height `d` (0-9) on `cell`. False when refused (error set) or when nothing changes.
func paint_level(cell: Vector2i, d: int) -> bool:
	if not has_heights():
		error = "no heights (version 2 map)"
		return false
	if d < 0 or d > 9 or not grid.contains(cell):
		return false
	var ch := kind_char(cell)
	if ch == "~" or ch == "L":
		return false
	var old_h := _h_char(cell)
	if old_h == str(d):
		return false
	_record(cell, ch, old_h, ch, str(d))
	return true


## Closes the open stroke (mouse release). True when it changed a cell (one new undo step; the
## redo stack is cleared).
func end_stroke() -> bool:
	var s: Variant = _stroke
	_stroke = null
	if s == null or (s as Array).is_empty():
		return false
	undo_stack.append(s)
	redo_stack.clear()
	return true


## The cells a brush of `size` (1 or 7) covers around `cell`: the cell, plus its in-grid
## neighbours for 7. Off-grid cells are dropped.
func brush_cells(cell: Vector2i, size: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if grid.contains(cell):
		out.append(cell)
	if size > 1:
		for n in grid.neighbours(cell):
			if grid.contains(n) and not out.has(n):
				out.append(n)
	return out


## Reverts the last stroke. False when there is none.
func undo() -> bool:
	end_stroke()
	if undo_stack.is_empty():
		return false
	var s: Array = undo_stack.pop_back()
	for i in range(s.size() - 1, -1, -1):
		var rec: Array = s[i]
		_set_chars(rec[0], rec[1], rec[2], rec[3])
	redo_stack.append(s)
	_changed()
	return true


## Re-applies the last undone stroke. False when there is none.
func redo() -> bool:
	end_stroke()
	if redo_stack.is_empty():
		return false
	var s: Array = redo_stack.pop_back()
	for rec: Array in s:
		_set_chars(rec[0], rec[1], rec[4], rec[5])
	undo_stack.append(s)
	_changed()
	return true


## The map.json text the model would save (the library writer's format).
func text() -> String:
	return ExportMap.json_text(root)


## Saves when MapCheck.analyse(dir, root) passes. {"ok", "written" (map.json rewritten),
## "svg_written" (map_art/islands.svg rewritten), "fails" (the failing check codes), "lines" (the
## check's report)}. FAIL: nothing written, still dirty. PASS: map.json written when text()
## differs from the file (dirty cleared as soon as it is on disk), then islands.svg rewritten when
## its outlines changed; an svg write failure returns ok=false with map.json already saved.
func save() -> Dictionary:
	end_stroke()
	var a := MapCheck.analyse(dir, root.duplicate(true))
	var out := {"ok": false, "written": false, "svg_written": false, "fails": PackedStringArray(),
		"lines": a["lines"]}
	if not a["ok"]:
		for e: Dictionary in a["checks"]:
			if e["status"] == "fail":
				out["fails"].append(e["code"])
		error = "NOT SAVED: fails %s" % ", ".join(out["fails"])
		return out
	var t := text()
	var path := "%s/map.json" % dir
	if FileAccess.get_file_as_string(path) != t:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			error = "cannot write %s: %s" % [path, error_string(FileAccess.get_open_error())]
			return out
		f.store_string(t)
		f.close()
		out["written"] = true
	# map.json is on disk: the edit is saved even if the svg below fails
	_clean_text = t
	dirty = false
	_quit_armed = false
	error = ""
	var svg := "%s/map_art/%s" % [dir, IslandArt.SVG_NAME]
	if FileAccess.get_file_as_string(svg) != IslandArt.svg(a["def"]):
		if not IslandArt.write_svg(a["def"], svg):
			error = "map.json saved, islands.svg not: cannot write %s" % svg
			return out
		out["svg_written"] = true
	out["ok"] = true
	return out


## True when the editor may close: clean, or the second request in a row while dirty (the first
## arms, any paint in between disarms).
func request_quit() -> bool:
	if not dirty or _quit_armed:
		return true
	_quit_armed = true
	return false


## True when `dir` is the played map (res://maps/<maps/current.txt>): saving it changes the game
## only after promote_map.
func is_played_map() -> bool:
	var cur := FileAccess.get_file_as_string("res://maps/current.txt").strip_edges()
	if cur == "":
		return false
	return ProjectSettings.globalize_path(dir).simplify_path() \
		== ProjectSettings.globalize_path("res://maps/" + cur).simplify_path()


func _h_char(cell: Vector2i) -> String:
	if not has_heights():
		return ""
	var t := grid.text_of(cell)
	return (root["heights"][t.y] as String)[t.x]


func _record(cell: Vector2i, old: String, old_h: String, ch: String, h: String) -> void:
	if _stroke == null:
		_stroke = []
	var t := grid.text_of(cell)
	(_stroke as Array).append([t.x, t.y, old, old_h, ch, h])
	_set_chars(t.x, t.y, ch, h)
	_changed()


func _set_chars(tx: int, ty: int, ch: String, h: String) -> void:
	var rows: Array = root["rows"]
	rows[ty] = _with_char(rows[ty], tx, ch)
	if h != "":
		var heights: Array = root["heights"]
		heights[ty] = _with_char(heights[ty], tx, h)


func _changed() -> void:
	dirty = text() != _clean_text
	_quit_armed = false


static func _with_char(s: String, i: int, ch: String) -> String:
	return s.substr(0, i) + ch + s.substr(i + 1)
