extends RefCounted
## LT-230 (LT-210 §2.7): one saved or candidate map folder as the map viewer's review sheet, not
## part of the game. Six panels (cells, heights, flood levels, footprint, routes, check results)
## beside the check_map report and the provenance. Everything shown comes from the game's and
## the check's own code: MapCheck.analyse (parse, thresholds, C1-C12, the failing cells), the
## MapDef (footprint, routes through route_provider, rift_cells), FloodRules (the sea-level
## flood with no barricades, as FloodSystem._level_plan) and ChokepointMetric.c9_rift_picks.
## Preload it; no class_name. map_viewer.gd's --map mode owns the window and the PNG.

const MapCheck := preload("res://tools/mapgen/map_check.gd")
const SIZE := Vector2i(2400, 1000)  ## the sheet, in canvas pixels (also the PNG size)
const REPORT_W := 620.0  ## the report column on the right
const FOOTER_H := 24.0
const TITLE_H := 22.0
const LEGEND_H := 62.0  ## below each panel's map
const FONT := 13
const BG := Color(0.08, 0.08, 0.09)
const DIM := 0.55  ## how much the cells darken under an overlay
const LOW_GROUND := Color(0.20, 0.26, 0.17)
const HIGH_GROUND := Color(0.80, 0.76, 0.56)
const CONTOUR := Color(0.0, 0.0, 0.0, 0.75)
const CLIFF := Color(1.0, 0.15, 0.15)
const FLOOD_LOW := Color(0.10, 0.35, 0.95)  ## the lowest sea level (floods the fewest cells)
const FLOOD_HIGH := Color(0.55, 0.90, 1.0)
const BAND := Color(0.95, 0.55, 0.15)
const PATH := Color(1.0, 0.95, 0.30)
const RIFT := Color(1.0, 0.25, 0.95)
const ROUTE_SIDE := {
	"land": [Color.ORANGE_RED, Color.GOLD, Color.DEEP_PINK, Color.CORAL],
	"sea": [Color.DEEP_SKY_BLUE, Color.SPRING_GREEN, Color.MEDIUM_PURPLE, Color.AQUAMARINE],
	"": [Color.ORANGE_RED, Color.LIME_GREEN, Color.DODGER_BLUE, Color.MAGENTA],
}
## One colour per failing check, in check order (cycled).
const FAIL_COLOURS: Array[Color] = [Color(1.0, 0.15, 0.15), Color(1.0, 0.55, 0.0),
	Color(1.0, 0.2, 0.85), Color(1.0, 1.0, 0.2)]
const PASS_TEXT := Color(0.6, 1.0, 0.6)
const FAIL_TEXT := Color(1.0, 0.45, 0.45)
const SKIP_TEXT := Color(0.6, 0.6, 0.6)
const TEXT := Color(0.88, 0.88, 0.85)

var dir := ""
var label := ""  ## the folder name
var a := {}  ## MapCheck.analyse(dir)
var m: GenMap  ## the drawn map (null: nothing to draw)
## Per sea level 1..TOP-1: {"level", "cells": Array[Vector2i], "check": the check's flood
## table count (-1 = none)}. Empty without a MapDef with heights (flood_note says why).
var flood: Array = []
var flood_note := ""
var routes: Array = []  ## {"id", "side", "cells"} per MapDef.route_ids, from route_provider()
var entries: Array[Vector2i] = []
var rift_listed: Array[Vector2i] = []  ## MapDef.rift_cells
var rift_picks: Array[Vector2i] = []  ## C9's picks (two-front maps with thresholds)
var footprint := {}  ## "lighthouse", "band", "paths" (empty: a map without heights)
## Failing cell -> index into fails; fails = the failing check entries of a["checks"].
var bad := {}
var fails: Array = []
var level_sel := 0  ## flood panel: 0 = every level stacked, k = sea level k only
var hover := GenMap.NO_CELL
var _panels: Array = []  ## [Rect2, scale, offset] per panel, set by draw()


## The map folders `path` names: itself when it holds map.json (or is a map.json file), else
## every sub-folder holding map.json, names ascending. Empty when there is none.
static func map_dirs(path: String) -> PackedStringArray:
	var p := path.trim_suffix("/")
	if p.get_file() == "map.json" or p.ends_with(".json"):
		p = p.get_base_dir()
	var out := PackedStringArray()
	if FileAccess.file_exists("%s/map.json" % p):
		out.append(p)
		return out
	var names := Array(DirAccess.get_directories_at(p))
	names.sort()
	for n: String in names:
		if FileAccess.file_exists("%s/%s/map.json" % [p, n]):
			out.append("%s/%s" % [p, n])
	return out


func load_dir(p_dir: String) -> void:
	load_root(p_dir, null)


## LT-219: load_dir with the check run on `root` (a map.json object) instead of the folder's
## map.json (MapCheck.analyse(p_dir, root)); null reads the file. A sheet is single-use: the
## fields append, so make a new one per check.
func load_root(p_dir: String, root: Variant) -> void:
	dir = p_dir
	label = p_dir.get_file()
	a = MapCheck.analyse(p_dir, root)
	m = a["map"]
	var def: MapDef = a["def"]
	var p: MapGenParams = a["params"]
	_load_fails()
	if def != null:
		entries = def.entries.duplicate()
		rift_listed = def.rift_cells.duplicate()
		var all := def.route_provider().all_cells(PackedInt64Array())
		for id in def.route_ids:
			routes.append({"id": id, "side": def.route_side(id), "cells": all.get(id, [])})
		if def.version >= 3:
			footprint = {"lighthouse": def.lighthouse_cells(), "band": def.band_cells(),
				"paths": def.band_paths()}
		_load_flood(def, p)
	else:
		flood_note = "no flood: the map does not parse"
		if m != null and not m.levels.is_empty() and m.lighthouse != GenMap.NO_CELL:
			footprint = LighthouseFootprint.of(m.grid, m.lighthouse)
	if m != null and m.two_front and p != null and a["report"] != null:
		rift_picks = ChokepointMetric.c9_rift_picks(m, RouteField.build(m), p)


func _load_fails() -> void:
	for e: Dictionary in a["checks"]:
		if e["status"] != "fail":
			continue
		fails.append(e)
		for c: Vector2i in e["cells"]:
			if not bad.has(c):
				bad[c] = fails.size() - 1


## The sea-level floods the game plays (FloodSystem._level_plan with no barricade): the
## passable mask at the check's floor_cells, every level 1..TOP-1 filled from the sea with no
## volume limit.
func _load_flood(def: MapDef, p: MapGenParams) -> void:
	var top := def.max_height()
	if top == 0:
		flood_note = "no flood levels: the map has no heights"
		return
	var floor_cells := p.floor_cells if p != null else SimDriver.default_floor_cells()
	var floods := SimDriver.sea_level_floods(def, floor_cells)
	var rep: ChokepointMetric.MetricReport = a["report"]
	for level in range(1, top):
		var check := -1
		if rep != null:
			for row: Array in rep.flood_table:
				if row[0] == level:
					check = row[1]
		flood.append({"level": level, "cells": floods[level - 1], "check": check})
	flood_note = "floor %d cells (%s)" % [floor_cells,
		"check thresholds" if p != null else "default"]


## The lowest sea level that floods `c`, 0 = none (or only level_sel when one is picked).
func flood_level_of(c: Vector2i) -> int:
	for row: Dictionary in flood:
		if level_sel != 0 and row["level"] != level_sel:
			continue
		if (row["cells"] as Array).has(c):
			return row["level"]
	return 0


## The cell under canvas point `pt` in any panel, GenMap.NO_CELL when none.
func cell_at(pt: Vector2) -> Vector2i:
	if m == null:
		return GenMap.NO_CELL
	for pan: Array in _panels:
		var r: Rect2 = pan[0]
		if r.has_point(pt):
			var c := m.grid.cell_at((pt - pan[2]) / pan[1])
			return c if m.grid.contains(c) else GenMap.NO_CELL
	return GenMap.NO_CELL


@warning_ignore("integer_division")
func draw(ci: CanvasItem, kind_colour: Dictionary, footer: String) -> void:
	var font := ThemeDB.fallback_font
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(SIZE)), BG)
	_panels.clear()
	var map_w := SIZE.x - REPORT_W
	var pan_size := Vector2(map_w / 2.0, (SIZE.y - FOOTER_H) / 3.0)
	var titles := ["Cells", "Heights (contours; red = cliff > 1 step)",
		"Flood levels (no barricades)", "Footprint: 4 L cells, rock band, two paths",
		"Routes per side, entries, rift candidates", "Check results: failing cells"]
	for i in 6:
		var origin := Vector2(i % 2, i / 2) * pan_size
		_draw_panel(ci, font, i, Rect2(origin, pan_size), titles[i], kind_colour)
	_draw_report(ci, font, Vector2(map_w + 8.0, 0.0), [])
	ci.draw_string(font, Vector2(6.0, SIZE.y - 7.0), footer, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		FONT, TEXT)


func _draw_panel(ci: CanvasItem, font: Font, i: int, r: Rect2, title: String,
		kind_colour: Dictionary) -> void:
	ci.draw_rect(r.grow(-2.0), Color(0.12, 0.12, 0.13))
	ci.draw_string(font, r.position + Vector2(8.0, 16.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		FONT + 1, TEXT)
	if m == null:
		ci.draw_string(font, r.position + Vector2(8.0, 40.0), "nothing to draw: the rows do not load",
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT, FAIL_TEXT)
		return
	var b := m.grid.bounds()
	var room := r.size - Vector2(12.0, TITLE_H + LEGEND_H)
	var sc := minf(room.x / b.size.x, room.y / b.size.y)
	var off := r.position + Vector2(6.0, TITLE_H) - b.position * sc
	_panels.append([Rect2(r.position + Vector2(6.0, TITLE_H), b.size * sc), sc, off])
	var legend := Vector2(r.position.x + 8.0, r.position.y + TITLE_H + b.size.y * sc + 16.0)
	var top := m.top_level()
	for c in m.grid.cells():
		var col: Color = kind_colour[m.kind_at(c)]
		match i:
			1:
				col = _height_colour(c, top, kind_colour)
			2:
				var lv := flood_level_of(c)
				col = col.darkened(DIM) if lv == 0 else _flood_colour(lv)
			3, 4:
				col = col.darkened(DIM)
			5:
				col = col.darkened(DIM) if not bad.has(c) else \
					FAIL_COLOURS[int(bad[c]) % FAIL_COLOURS.size()]
		ci.draw_colored_polygon(_poly(c, sc, off), col)
		var loop := _poly(c, sc, off)
		loop.append(loop[0])
		ci.draw_polyline(loop, Color(0.0, 0.0, 0.0, 0.35), 1.0)
	match i:
		0:
			_legend(ci, font, legend, ["terrain kinds in the game palette; hover a cell for its coordinates"])
		1:
			_draw_heights(ci, font, sc, off, top)
			_legend(ci, font, legend, ["levels 0-%d, the digit per cell; light = high" % top])
		2:
			_legend_flood(ci, font, legend)
		3:
			_draw_footprint(ci, sc, off)
			_legend(ci, font, legend, ["white = L cells, orange = rock band, yellow = path cells (west outer, inner | east inner, outer)"
				if not footprint.is_empty() else "no footprint: the map has no heights"])
		4:
			_draw_routes(ci, font, sc, off, legend)
		5:
			_draw_fail_marks(ci, sc, off)
			_legend_fails(ci, font, legend)
	if hover != GenMap.NO_CELL and m.grid.contains(hover):
		var loop := _poly(hover, sc, off)
		loop.append(loop[0])
		ci.draw_polyline(loop, Color.WHITE, 2.0)


func _height_colour(c: Vector2i, top: int, kind_colour: Dictionary) -> Color:
	if m.kind_at(c) == GenMap.Terrain.SEA:
		return kind_colour[GenMap.Terrain.SEA]
	var t := float(m.level_at(c)) / float(maxi(top, 1))
	return LOW_GROUND.lerp(HIGH_GROUND, t)


func _flood_colour(level: int) -> Color:
	var n := maxi(flood.size() - 1, 1)
	return FLOOD_LOW.lerp(FLOOD_HIGH, float(level - 1) / float(n))


## Contour lines on the edges between cells of different levels (red: two walkable cells more
## than one level apart, C11's cliff) and the level digit in every cell.
func _draw_heights(ci: CanvasItem, font: Font, sc: float, off: Vector2, top: int) -> void:
	if m.levels.is_empty():
		return
	var g := m.grid
	for c in g.cells():
		var h := m.level_at(c)
		for nb in g.neighbours(c):
			if not g.contains(nb) or g.index(nb) < g.index(c) or m.level_at(nb) == h:
				continue
			var edge := _shared_edge(c, nb)
			if edge.size() != 2:
				continue
			var cliff := absi(m.level_at(nb) - h) > 1 and m.is_walkable(c) and m.is_walkable(nb)
			ci.draw_line(edge[0] * sc + off, edge[1] * sc + off, CLIFF if cliff else CONTOUR,
				3.0 if cliff else 1.5)
	var fs := clampi(int(sc * 0.6), 7, 14)
	for c in g.cells():
		if m.kind_at(c) == GenMap.Terrain.SEA:
			continue
		var mid := g.centre(c) * sc + off
		var h := m.level_at(c)
		ci.draw_string(font, mid + Vector2(-sc * 0.5, fs * 0.35), str(h),
			HORIZONTAL_ALIGNMENT_CENTER, sc, fs,
			Color.BLACK if float(h) / float(maxi(top, 1)) > 0.5 else Color.WHITE)


## The two polygon vertices `a` and `b` share (grid units), empty when they share no edge.
func _shared_edge(c1: Vector2i, c2: Vector2i) -> PackedVector2Array:
	var out := PackedVector2Array()
	var pb := m.grid.polygon(c2)
	for v in m.grid.polygon(c1):
		for w in pb:
			if v.distance_to(w) < 0.01:
				out.append(v)
				break
	return out


func _draw_footprint(ci: CanvasItem, sc: float, off: Vector2) -> void:
	if footprint.is_empty():
		return
	for c: Vector2i in footprint["band"]:
		ci.draw_colored_polygon(_poly(c, sc, off), BAND)
	for c: Vector2i in footprint["lighthouse"]:
		ci.draw_colored_polygon(_poly(c, sc, off), Color.WHITE)
	var paths: Array = footprint["paths"]
	for c: Vector2i in paths:
		ci.draw_colored_polygon(_poly(c, sc, off), PATH)
	for k in range(0, paths.size() - 1, 2):
		ci.draw_line(m.grid.centre(paths[k]) * sc + off, m.grid.centre(paths[k + 1]) * sc + off,
			Color.BLACK, 2.0)


func _draw_routes(ci: CanvasItem, font: Font, sc: float, off: Vector2, at: Vector2) -> void:
	var lines := PackedStringArray()
	var rank := {}
	var cols: Array[Color] = []
	for ri in routes.size():
		var side: String = routes[ri]["side"]
		var k: int = rank.get(side, 0)
		rank[side] = k + 1
		var pal: Array = ROUTE_SIDE.get(side, ROUTE_SIDE[""])
		var col: Color = pal[k % pal.size()]
		cols.append(col)
		var pts := PackedVector2Array()
		for c: Vector2i in routes[ri]["cells"]:
			pts.append(m.grid.centre(c) * sc + off)
		if pts.size() >= 2:
			ci.draw_polyline(pts, col, 2.5)
		lines.append("%s%s: %d steps" % [routes[ri]["id"], " (%s)" % side if side != "" else "",
			maxi((routes[ri]["cells"] as Array).size() - 1, 0)])
	for ei in entries.size():
		var mid := m.grid.centre(entries[ei]) * sc + off
		var col: Color = cols[ei] if ei < cols.size() else Color.WHITE
		ci.draw_circle(mid, sc * 0.45, col, false, 2.5)
		ci.draw_string(font, mid + Vector2(sc * 0.5, -sc * 0.3), str(ei + 1),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT, col)
	for c in rift_picks:
		ci.draw_arc(m.grid.centre(c) * sc + off, sc * 0.32, 0.0, TAU, 12, RIFT, 2.0)
	for c in rift_listed:
		var f := m.grid.centre(c) * sc + off
		var d := sc * 0.35
		ci.draw_colored_polygon(PackedVector2Array([f + Vector2(0.0, -d), f + Vector2(d, 0.0),
			f + Vector2(0.0, d), f + Vector2(-d, 0.0)]), RIFT)
	var x := at.x
	for li in lines.size():
		ci.draw_string(font, Vector2(x, at.y), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT,
			cols[li])
		x += font.get_string_size(lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT).x + 16.0
	var rift := "rift cells listed: %d (diamonds); C9 candidate picks: %d (rings)" % [
		rift_listed.size(), rift_picks.size()]
	_legend(ci, font, at + Vector2(0.0, 18.0), ["circles = entries (numbered)", rift])


func _draw_fail_marks(ci: CanvasItem, sc: float, off: Vector2) -> void:
	for c: Vector2i in bad:
		var loop := _poly(c, sc, off)
		loop.append(loop[0])
		ci.draw_polyline(loop, Color.WHITE, 2.0)


func _legend_flood(ci: CanvasItem, font: Font, at: Vector2) -> void:
	if flood.is_empty():
		_legend(ci, font, at, [flood_note])
		return
	var x := at.x
	for row: Dictionary in flood:
		var lv: int = row["level"]
		var n := (row["cells"] as Array).size()
		var t := "level %d: %d cells" % [lv, n]
		if row["check"] >= 0 and row["check"] != n:
			t += " (check says %d!)" % row["check"]
		var on := level_sel == 0 or level_sel == lv
		ci.draw_rect(Rect2(Vector2(x, at.y - 10.0), Vector2(12.0, 12.0)), _flood_colour(lv))
		ci.draw_string(font, Vector2(x + 16.0, at.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT,
			TEXT if on else SKIP_TEXT)
		x += 16.0 + font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT).x + 18.0
	_legend(ci, font, at + Vector2(0.0, 18.0), [
		"%s; each cell coloured by the lowest level that floods it (%s)" % [flood_note,
		"all levels" if level_sel == 0 else "level %d only" % level_sel]])


func _legend_fails(ci: CanvasItem, font: Font, at: Vector2) -> void:
	if fails.is_empty():
		_legend(ci, font, at, ["every check passes: no cell highlighted"])
		return
	var x := at.x
	for fi in fails.size():
		var e: Dictionary = fails[fi]
		var t := "%s: %d cells" % [e["code"], (e["cells"] as Array).size()]
		ci.draw_rect(Rect2(Vector2(x, at.y - 10.0), Vector2(12.0, 12.0)),
			FAIL_COLOURS[fi % FAIL_COLOURS.size()])
		ci.draw_string(font, Vector2(x + 16.0, at.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT, TEXT)
		x += 16.0 + font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT).x + 18.0
	_legend(ci, font, at + Vector2(0.0, 18.0),
		["a cell named by two checks takes the first one's colour; 0 cells = a map-wide finding"])


func _legend(ci: CanvasItem, font: Font, at: Vector2, lines: Array) -> void:
	for k in lines.size():
		ci.draw_string(font, at + Vector2(0.0, 18.0 * k), str(lines[k]), HORIZONTAL_ALIGNMENT_LEFT,
			-1.0, FONT, SKIP_TEXT)


## LT-219: the report column at `at` (the map editor's rule panel); a check whose code is in
## `new_fails` gets a " NEW" tag (passed at load, fails now). `width` wraps the lines (default:
## the sheet's column), `bottom` is the y where the lines stop ("… N more" below it). `brief`
## (the editor's narrow panel) leaves out the provenance and lists the passing and skipped checks
## on one line each, so the failing checks and their findings come first.
func draw_report(ci: CanvasItem, at: Vector2, new_fails: Array = [], width := REPORT_W,
		bottom := float(SIZE.y) - FOOTER_H - 4.0, brief := false) -> void:
	_draw_report(ci, ThemeDB.fallback_font, at, new_fails, width, bottom, brief)


## The right column: provenance, per-check verdicts, the findings, the check_map lines.
func _draw_report(ci: CanvasItem, font: Font, at: Vector2, new_fails: Array = [],
		width := REPORT_W, bottom := float(SIZE.y) - FOOTER_H - 4.0, brief := false) -> void:
	var y := at.y + 20.0
	var w := width - 16.0
	ci.draw_string(font, Vector2(at.x, y), label, HORIZONTAL_ALIGNMENT_LEFT, w, FONT + 5,
		PASS_TEXT if a["ok"] else FAIL_TEXT)
	y += 22.0
	var out: Array = []  # [text, colour]
	var meta: Dictionary = a["meta"]
	if not brief and meta.is_empty():
		out.append(["provenance: no meta.json", SKIP_TEXT])
	elif not brief:
		out.append(["preset %s, seed %s" % [meta.get("preset", "?"), _num(meta.get("seed", "?"))],
			TEXT])
		out.append(["params %s" % JSON.stringify(meta.get("params", {})), TEXT])
		for k: String in meta:
			if not ["preset", "seed", "params"].has(k):
				out.append(["%s: %s" % [k, str(meta[k])], TEXT])
	out.append(["thresholds: %s" % (a["preset"] if a["preset"] != "" else "-"), SKIP_TEXT])
	out.append(["result: %s" % ("PASS" if a["ok"] else "FAIL"), PASS_TEXT if a["ok"] else FAIL_TEXT])
	out.append(["checks:", TEXT])
	if brief:
		for st: String in ["pass", "skip"]:
			var codes := PackedStringArray()
			for e: Dictionary in a["checks"]:
				if e["status"] == st:
					codes.append(e["code"])
			if not codes.is_empty():
				out.append(["  %s: %s" % [st, " ".join(codes)],
					PASS_TEXT if st == "pass" else SKIP_TEXT])
	for e: Dictionary in a["checks"]:
		if brief and e["status"] != "fail":
			continue
		var st: String = e["status"]
		var col := PASS_TEXT if st == "pass" else (FAIL_TEXT if st == "fail" else SKIP_TEXT)
		out.append(["  %-6s %s%s" % [e["code"], st.to_upper(),
			" NEW" if new_fails.has(e["code"]) else ""], col])
		for f: String in e["findings"]:
			out.append(["      " + f, FAIL_TEXT])
	out.append(["check_map:", TEXT])
	for l: String in a["lines"]:
		if l.begins_with("route ") or l.begins_with("flood ") or l.ends_with("changed (against report.txt)"):
			out.append(["  " + l, SKIP_TEXT])
	if hover != GenMap.NO_CELL and m != null and m.grid.contains(hover):
		var t := m.grid.text_of(hover)
		out.append(["hover (%d,%d): %s, level %d%s" % [t.x, t.y,
			GenMap.Terrain.keys()[m.kind_at(hover)], m.level_at(hover),
			", fails %s" % fails[bad[hover]]["code"] if bad.has(hover) else ""], Color.WHITE])
	var pieces: Array = []  # [text, colour] after wrapping
	for row: Array in out:
		for piece in _wrap(font, row[0], w):
			pieces.append([piece, row[1]])
	var rows_fit := int((bottom - y) / 17.0) + 1
	var shown := pieces.size()
	if pieces.size() > rows_fit:
		shown = maxi(rows_fit - 1, 0)  # the last row says how many lines were cut
	for i in shown:
		ci.draw_string(font, Vector2(at.x, y), pieces[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT, pieces[i][1])
		y += 17.0
	if shown < pieces.size():
		ci.draw_string(font, Vector2(at.x, y), "… %d more" % (pieces.size() - shown),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT, FAIL_TEXT)


## A JSON number as written: 1.0 -> "1".
static func _num(v: Variant) -> String:
	if v is float and float(v) == floorf(v):
		return str(int(v))
	return str(v)


static func _wrap(font: Font, text: String, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	var rest := text
	while font.get_string_size(rest, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT).x > w and rest.length() > 8:
		var cut := rest.length() - 1
		while cut > 8 and font.get_string_size(rest.substr(0, cut), HORIZONTAL_ALIGNMENT_LEFT,
				-1.0, FONT).x > w:
			cut -= 4
		var sp := rest.substr(0, cut).rfind(" ")
		if sp > 8:
			cut = sp
		out.append(rest.substr(0, cut))
		rest = "        " + rest.substr(cut).strip_edges()
	out.append(rest)
	return out


func _poly(c: Vector2i, sc: float, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in m.grid.polygon(c):
		out.append(v * sc + off)
	return out
