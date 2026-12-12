extends Node2D
## LT-130 §6: throwaway grey viewer for the P1 map generator, not part of the game (deleted when
## the generator enters it; excluded from exports). 20 seeds side by side (5 x 4) for one preset.
## Launch: godot --path . res://tools/proto/map_viewer.tscn -- --mute [--preset small|large|two_front]
##   [--from 1] [--params f.json] [--share N] [--screenshot out.png]
## Keys: H plain / jittered hexes, N / P next / previous 20 seeds.
## Marks (LT-141): closed seams = rock colour, the required network Rq a shade lighter than the
## optional open channels, routes = polylines (one colour per entry), chokepoint segment
## representatives = rings, pockets = hatched, required loop links = dashed, F = diamond,
## L = white dot.
## LT-188 (LT-168 §4.2): two_front shows 6 seeds (2 x 3) per page; each side's channel network is
## tinted (west warm, east cool) and its routes drawn in that side's palette; drowned islands
## (LT-168 §1.3, sunk to SEA) are a lighter teal sea.
## LT-230 (LT-210 §2.7): --map <folder or map.json> reviews saved / candidate maps instead of
## generating: a folder holding map.json is one map, any other folder pages through its
## sub-folders that hold one. Each map is one sheet (MapSheet): cells, heights, flood levels,
## footprint, routes, check results, beside the check_map report and the provenance (meta.json).
##   godot --path . res://tools/proto/map_viewer.tscn -- --mute --map <dir> [--png <out.png>]
## Keys: N / P next / previous map, 1-9 one flood level, 0 every level; hover a cell for its
## coordinates and level. --png writes each sheet (several maps: <out>_<folder>.png) and quits;
## it renders offscreen in a SubViewport but needs a renderer, so not --headless.

const SCREEN := Vector2i(1900, 1050)
## One-front pages: 5 x 4 seeds; two-front pages (57 columns wide): 2 x 3.
const GRID_ONE_FRONT := Vector2i(5, 4)
const GRID_TWO_FRONT := Vector2i(2, 3)
const LABEL_H := 22.0
const JITTER := 0.14  ## in cell units
const KIND_COLOUR := {
	GenMap.Terrain.SEA: Color(0.13, 0.20, 0.30),
	GenMap.Terrain.CHANNEL: Color(0.34, 0.42, 0.52),
	GenMap.Terrain.ISLAND: Color(0.50, 0.50, 0.46),
	GenMap.Terrain.ROCK: Color(0.26, 0.26, 0.26),
	GenMap.Terrain.ENTRY: Color(0.62, 0.52, 0.30),
	GenMap.Terrain.LIGHTHOUSE: Color(0.85, 0.85, 0.60),
}
const ROUTE_COLOURS: Array[Color] = [Color.ORANGE_RED, Color.LIME_GREEN, Color.DODGER_BLUE,
	Color.MAGENTA]
const CHOKE_COLOUR := Color(1.0, 1.0, 0.3)
const POCKET_COLOUR := Color(0.18, 0.18, 0.16)
const REQUIRED_COLOUR := Color(0.46, 0.56, 0.68)  ## Rq channels, lighter than CHANNEL
## LT-188: two-front side tints (west = land side warm, east = sea side cool), mixed into the
## channel colours, and per-side route palettes; keyed by GenMap.side_of (-1 west, 1 east).
const SIDE_TINT := {-1: Color(0.85, 0.45, 0.20), 1: Color(0.20, 0.55, 0.90)}
const SIDE_TINT_WEIGHT := 0.35
const SIDE_ROUTE_COLOURS := {
	-1: [Color.ORANGE_RED, Color.GOLD, Color.DEEP_PINK, Color.CORAL],
	1: [Color.DEEP_SKY_BLUE, Color.SPRING_GREEN, Color.MEDIUM_PURPLE, Color.AQUAMARINE],
}
const DROWNED_COLOUR := Color(0.16, 0.38, 0.44)  ## LT-188: islands step 11 sank, lighter than SEA
const MapSheet := preload("res://tools/proto/map_sheet.gd")

var _params: MapGenParams
var _preset := "large"
var _first := 1
var _jitter := true
var _results: Array[MapGenerator.GenResult] = []
var _drowned: Array[PackedByteArray] = []  ## per result, by grid.index (empty: none / one-front)
var _grid := GRID_ONE_FRONT  ## seeds per page, columns x rows
var _tile_size := Vector2(380.0, 255.0)
## LT-230 --map mode: the map folders, the one shown, its sheet and the node that draws it.
var _map_dirs := PackedStringArray()
var _map_index := 0
var _sheet: MapSheet = null
var _canvas: Node2D = null


func _per_page() -> int:
	return _grid.x * _grid.y


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	DebugArgs.apply_mute(args)
	var map_arg := _opt(args, "--map", "")
	if map_arg != "":
		_ready_map(map_arg, _opt(args, "--png", ""))
		return
	_preset = _opt(args, "--preset", "large")
	match _preset:
		"large":
			_params = MapGenParams.p1_large()
		"two_front":
			_params = MapGenParams.two_front()
		_:
			_params = MapGenParams.p1_small()
	var pf := _opt(args, "--params", "")
	if pf != "":
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(pf))
		var r := MapGenParams.from_dict(d if d is Dictionary else {}, _params)
		if r["params"] == null:
			printerr("--params errors: ", "; ".join(r["errors"]))
			get_tree().quit(2)
			return
		_params = r["params"]
	var share := _opt(args, "--share", "")
	if share != "":
		_params.rock_share_pct = clampi(int(share), 0, 100)
	_first = int(_opt(args, "--from", "1"))
	_grid = GRID_TWO_FRONT if _params.fronts == 2 else GRID_ONE_FRONT
	_tile_size = Vector2(float(SCREEN.x) / _grid.x, float(SCREEN.y - 30) / _grid.y)
	var w := get_window()
	w.content_scale_size = SCREEN  # the whole sheet fits whatever the window size
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	w.size = Vector2i(1500, 900)
	get_window().title = "LT-141 map viewer (%s, share %d)" % [_preset, _params.rock_share_pct]
	_load_page()
	var shot := _opt(args, "--screenshot", "")
	if shot != "":
		_screenshot_and_quit(shot)


func _screenshot_and_quit(path: String) -> void:
	for i in 20:
		await get_tree().process_frame
	var err := get_viewport().get_texture().get_image().save_png(path)
	if err != OK:
		printerr("cannot save screenshot ", path, ": ", err)
	get_tree().quit(0 if err == OK else 1)


## LT-230: --map mode. Paging and the window, or (png != "") every sheet to a file, then quit.
func _ready_map(path: String, png: String) -> void:
	_map_dirs = MapSheet.map_dirs(path)
	if _map_dirs.is_empty():
		printerr("--map: no map.json in %s or its sub-folders" % path)
		get_tree().quit(2)
		return
	_canvas = Node2D.new()
	_canvas.draw.connect(_draw_sheet)
	if png == "":
		var w := get_window()
		w.content_scale_size = MapSheet.SIZE
		w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
		w.size = Vector2i(1600, 900)
		add_child(_canvas)
		_show_map(0)
		return
	if DisplayServer.get_name() == "headless":
		printerr("--png needs a renderer: run without --headless (with -- --mute)")
		get_tree().quit(2)
		return
	get_window().size = Vector2i(320, 180)
	var vp := SubViewport.new()
	vp.size = MapSheet.SIZE
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	vp.add_child(_canvas)
	_write_pngs(vp, png)


func _write_pngs(vp: SubViewport, png: String) -> void:
	var failed := 0
	for i in _map_dirs.size():
		_show_map(i)
		# force_draw, not frame_post_draw: an occluded window may not draw for minutes (macOS)
		await get_tree().process_frame
		for f in 2:
			RenderingServer.force_draw(false)
		var out := png
		if _map_dirs.size() > 1:
			out = "%s_%s.png" % [png.trim_suffix(".png"), _map_dirs[i].get_file()]
		var err := vp.get_texture().get_image().save_png(out)
		if err != OK:
			printerr("cannot save ", out, ": ", err)
			failed += 1
		else:
			print("map_viewer: %s -> %s (%s)" % [_map_dirs[i], out, "PASS" if _sheet.a["ok"] else "FAIL"])
	get_tree().quit(0 if failed == 0 else 1)


func _show_map(i: int) -> void:
	_map_index = clampi(i, 0, _map_dirs.size() - 1)
	var level := _sheet.level_sel if _sheet != null else 0
	_sheet = MapSheet.new()
	_sheet.load_dir(_map_dirs[_map_index])
	_sheet.level_sel = level if level < _sheet.flood.size() + 1 else 0
	get_window().title = "LT-230 map viewer: %s" % _map_dirs[_map_index]
	_canvas.queue_redraw()


func _draw_sheet() -> void:
	_sheet.draw(_canvas, KIND_COLOUR, "map %d/%d  %s  |  N/P: map, 1-9: one flood level, 0: all, hover: cell" % [
		_map_index + 1, _map_dirs.size(), _map_dirs[_map_index]])


func _unhandled_input(event: InputEvent) -> void:
	if _sheet == null or not event is InputEventMouseMotion:
		return
	var c := _sheet.cell_at(_canvas.get_local_mouse_position())
	if c != _sheet.hover:
		_sheet.hover = c
		_canvas.queue_redraw()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if _sheet != null:
		_map_key(k.keycode)
		return
	match k.keycode:
		KEY_H:
			_jitter = not _jitter
		KEY_N:
			_first += _per_page()
			_load_page()
		KEY_P:
			_first = maxi(1, _first - _per_page())
			_load_page()
	queue_redraw()


func _map_key(key: Key) -> void:
	match key:
		KEY_N:
			_show_map((_map_index + 1) % _map_dirs.size())
		KEY_P:
			_show_map((_map_index - 1 + _map_dirs.size()) % _map_dirs.size())
		_:
			if key >= KEY_0 and key <= KEY_9 and key - KEY_0 <= _sheet.flood.size():
				_sheet.level_sel = key - KEY_0
				_canvas.queue_redraw()


func _load_page() -> void:
	_results.clear()
	_drowned.clear()
	for i in _per_page():
		var res := MapGenerator.generate(_first + i, _params)
		_results.append(res)
		_drowned.append(_drowned_cells(_first + i, res))
	queue_redraw()


## LT-188: the cells the accepted two-front map sank (GenMap keeps no record: they are SEA).
## Replays the accepted attempt with sink_pct 0: _sink draws once per eligible island whatever
## sink_pct and is the last RNG user, everything before it ignores sink_pct, and _c7 after it
## only writes ROCK; so the replay matches up to _sink and differs in SEA cells exactly by the
## sunk islands. 1 = drowned; empty for a one-front or failed result.
func _drowned_cells(s: int, res: MapGenerator.GenResult) -> PackedByteArray:
	if _params.fronts != 2 or res.map == null:
		return PackedByteArray()
	var dry: MapGenParams = MapGenParams.from_dict({"sink_pct": 0}, _params)["params"]
	var replay := MapGenerator.attempt(MapRng.attempt_seed(s, res.attempts - 1), dry)
	var out := PackedByteArray()
	out.resize(res.map.terrain.size())
	for i in out.size():
		if res.map.terrain[i] == GenMap.Terrain.SEA and replay.terrain[i] != GenMap.Terrain.SEA:
			out[i] = 1
	return out


func _draw() -> void:
	if _canvas != null:
		return  # --map mode: the canvas draws the sheet
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, Vector2(SCREEN)), Color(0.08, 0.08, 0.09))
	for i in _results.size():
		var origin := Vector2(i % _grid.x, i / _grid.x) * _tile_size
		_draw_tile(origin, _first + i, _results[i], _drowned[i], font)
	draw_string(font, Vector2(6.0, SCREEN.y - 8.0),
		"%s %dx%d share %d | H: %s hexes | N/P: seeds %d-%d | light = Rq, rings = chokepoint segments, hatched = pockets, dashed = loops" % [
			_preset, _params.width, _params.height, _params.rock_share_pct,
			"jittered" if _jitter else "plain", _first, _first + _per_page() - 1]
			+ (" | west warm, east cool, teal = drowned" if _params.fronts == 2 else ""),
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13)


func _draw_tile(origin: Vector2, s: int, res: MapGenerator.GenResult, drowned: PackedByteArray,
		font: Font) -> void:
	var ok := res.map != null
	draw_string(font, origin + Vector2(8.0, 15.0), "seed %d  %s  attempts %d%s" % [
		s, "PASS" if ok else "FAIL", res.attempts,
		"" if ok else "  " + res.error.substr(0, 60)], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13,
		Color(0.6, 1.0, 0.6) if ok else Color(1.0, 0.45, 0.45))
	if not ok:
		return
	var m := res.map
	var rep := res.report
	var b := m.grid.bounds()
	var room := _tile_size - Vector2(8.0, LABEL_H + 6.0)
	var sc := minf(room.x / b.size.x, room.y / b.size.y)
	var off := origin + Vector2(4.0, LABEL_H) - b.position * sc
	var pocket_set := {}
	for c in m.pocket_cells():
		pocket_set[c] = true
	for c in m.grid.cells():
		var poly := _tile(m.grid, c, sc, off)
		var col: Color = POCKET_COLOUR if pocket_set.has(c) else KIND_COLOUR[m.kind_at(c)]
		if not pocket_set.has(c) and m.kind_at(c) == GenMap.Terrain.CHANNEL \
				and not m.required.is_empty() and m.required[m.grid.index(c)] == 1:
			col = REQUIRED_COLOUR
		if not pocket_set.has(c) and m.kind_at(c) == GenMap.Terrain.CHANNEL \
				and SIDE_TINT.has(m.side_of(c)):
			col = col.lerp(SIDE_TINT[m.side_of(c)], SIDE_TINT_WEIGHT)
		if not drowned.is_empty() and drowned[m.grid.index(c)] == 1:
			col = DROWNED_COLOUR
		draw_colored_polygon(poly, col)
		if pocket_set.has(c):
			var mid := m.grid.centre(c) * sc + off
			draw_line(mid - Vector2(sc * 0.3, sc * 0.3), mid + Vector2(sc * 0.3, sc * 0.3),
				Color(0.8, 0.5, 0.2), 1.0)
			draw_line(mid - Vector2(sc * 0.3, -sc * 0.3), mid + Vector2(sc * 0.3, -sc * 0.3),
				Color(0.8, 0.5, 0.2), 1.0)
		var loop := poly.duplicate()
		loop.append(poly[0])
		draw_polyline(loop, Color(0.0, 0.0, 0.0, 0.35), 1.0)
	for ri in rep.routes.size():
		var pts := PackedVector2Array()
		for c: Vector2i in rep.routes[ri]:
			pts.append(m.grid.centre(c) * sc + off)
		draw_polyline(pts, _route_colour(rep, ri), 2.0)
		for c: Vector2i in rep.chokepoints[ri]:
			draw_arc(m.grid.centre(c) * sc + off, sc * 0.26, 0.0, TAU, 10, CHOKE_COLOUR, 1.0)
	for li in range(0, m.links.size() - 1, 2):
		draw_dashed_line(m.grid.centre(m.links[li]) * sc + off,
			m.grid.centre(m.links[li + 1]) * sc + off, Color.WHITE, 1.5, 4.0)
	if m.funnel != GenMap.NO_CELL:
		var f := m.grid.centre(m.funnel) * sc + off
		var d := sc * 0.4
		draw_colored_polygon(PackedVector2Array([f + Vector2(0.0, -d), f + Vector2(d, 0.0),
			f + Vector2(0.0, d), f + Vector2(-d, 0.0)]), Color(0.9, 0.3, 0.9))
	draw_circle(m.grid.centre(m.lighthouse) * sc + off, sc * 0.35, Color.WHITE)


## A route's colour: one-front maps cycle ROUTE_COLOURS by entry; two-front maps cycle the
## route's side palette by its rank among that side's routes.
static func _route_colour(rep: ChokepointMetric.MetricReport, ri: int) -> Color:
	var side: int = rep.sides[ri] if ri < rep.sides.size() else 0
	if not SIDE_ROUTE_COLOURS.has(side):
		return ROUTE_COLOURS[ri % ROUTE_COLOURS.size()]
	var rank := 0
	for k in ri:
		if rep.sides[k] == side:
			rank += 1
	var pal: Array = SIDE_ROUTE_COLOURS[side]
	return pal[rank % pal.size()]


## The cell polygon scaled and placed; jittered when on: every vertex moves by an offset hashed
## from its rounded position (no RNG), so the neighbours that share a vertex still meet.
func _tile(grid: GridTopology, c: Vector2i, sc: float, off: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for v in grid.polygon(c):
		out.append((v + (_jitter_offset(v) if _jitter else Vector2.ZERO)) * sc + off)
	return out


static func _jitter_offset(v: Vector2) -> Vector2:
	var h := hash(Vector2i((v * 64.0).round()))
	return Vector2(float(h & 0xFFFF) / 65535.0 - 0.5,
		float((h >> 16) & 0xFFFF) / 65535.0 - 0.5) * 2.0 * JITTER


static func _opt(args: PackedStringArray, key: String, fallback: String) -> String:
	var i := args.find(key)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback
