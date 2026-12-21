extends Control
## LT-219 (docs/design/LT-219-map-editor.md §2.4, §4.7): the map editor's rule list at the right
## edge of the window. The check report of the shown edit (MapSheet.draw_report: PASS/FAIL,
## the failing checks with their findings and a NEW tag, the passing ones on one line, routes/
## flood changed against report.txt), and under it the tool lines and the message (a save
## refusal in red, the played map reminder, the quit guard). Stops the mouse: a click on it never
## paints. No class_name.

const MapSheet := preload("res://tools/proto/map_sheet.gd")
const BG := Color(0.08, 0.09, 0.10, 0.94)
const PAD := 8.0
const LINE_H := 16.0
const FONT := 13
const TOOL_LINES := 4  ## the bottom block's tool lines (the message goes under them)
const MESSAGE_LINES := 3  ## at most, wrapped
const TEXT := Color(0.88, 0.88, 0.85)
const DIM := Color(0.6, 0.6, 0.6)
const BAD := Color(1.0, 0.45, 0.45)
const GOOD := Color(0.6, 1.0, 0.6)

var sheet: MapSheet  ## the check of the shown edit
var new_fails: Array = []  ## codes tagged NEW
var tool_lines := PackedStringArray()
var message := ""
var message_bad := false  ## red (a refusal) or plain


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## The y where the report stops and the bottom block (tool lines, message) starts.
func report_bottom() -> float:
	return size.y - PAD - LINE_H * (TOOL_LINES + MESSAGE_LINES) - PAD


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	var bottom := report_bottom()
	if sheet != null:
		sheet.draw_report(self, Vector2(PAD, PAD - 6.0), new_fails, size.x - PAD, bottom, true)
	draw_line(Vector2(PAD, bottom + PAD * 0.5), Vector2(size.x - PAD, bottom + PAD * 0.5), DIM)
	var f := ThemeDB.fallback_font
	var y := bottom + PAD + LINE_H - 3.0
	var w := size.x - 2.0 * PAD
	for i in mini(tool_lines.size(), TOOL_LINES):
		draw_string(f, Vector2(PAD, y), tool_lines[i], HORIZONTAL_ALIGNMENT_LEFT, w, FONT, TEXT)
		y += LINE_H
	if message == "":
		return
	var col := BAD if message_bad else GOOD
	var pieces := MapSheet._wrap(f, message, w)
	for i in mini(pieces.size(), MESSAGE_LINES):
		draw_string(f, Vector2(PAD, y), pieces[i], HORIZONTAL_ALIGNMENT_LEFT, w, FONT, col)
		y += LINE_H
