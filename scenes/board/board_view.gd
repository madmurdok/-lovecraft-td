class_name BoardView
extends RefCounted
## LT-35 (LT-65 §3.3, block B4): the coordinate layer between the sim's cell units and the
## screen. The only holder of the pixel scale (CELL) and the board origin (guard G2): game
## code and ui/ deal in cells and ask this view for pixels, rects and picking.
## Frames:
## - cell units: the sim's world frame (GridTopology.centre, SimRoute.position_at, ranges);
## - world: the board node's local canvas, where the board layers draw (cell_to_world);
## - screen: the Game's canvas in base viewport units (1200x675 before stretch), where the
##   UI lays out and input arrives (cell_at_screen, unproject, cell_to_screen, world_rect).
## The cell -> world map is linear (no offset), so it also scales offsets and directions.
## Tiles come from GridTopology.polygon (cell_polygon, LT-77 Q4); layers draw them through
## fill_cell / outline_cell and anchor text and marks to cell_centre (LT-108 F2, guard G15).
## The map scrolls by moving the b2 camera (proj.target, proj.distance; set_target); origin()
## is the fixed ORIGIN, and every screen conversion (picking and drawing) goes through the
## same projection, so they cannot disagree.
## LT-126 (LT-64 §1.3): the board-plane roles have names. Two forward maps for points, kept
## apart because b2 changes one and not the other:
## - ground (G): a point ON the board plane -> board-plane px. Tiles (cell_polygon, fill_cell,
##   outline_cell), rings (ring), the sea rect (ground_rect), lights, auras, ground discs and
##   ground fx (wave, beam, banish, blast, impacts, death mark) draw through it. They draw
##   in the board SubViewport and the 3D plane foreshortens them, so ground is p * CELL;
## - project (U/H): a point a figure, label or height stands on -> the upright layer's canvas
##   px (screen minus origin()). Enemy/ally bodies, tower glyph/pips/marks (cell_centre), the
##   HP bar and smoke lifts (project(p, h)), shot lines between figures, cell_to_screen
##   (picking, reveal, relic tokens) and the map's screen bbox (project_rect) go through it:
##   the camera's projection of the lifted ground point, minus origin().
## Plus unproject (screen -> cells on the ground plane: the ray-plane hit), depth (the
## draw-order key: minus the camera distance) and ring (a ground ring through ground).
## Never call project at a G site: it would project a ground draw twice (once by the camera
## here, once by the plane the SubViewport is drawn on).

signal panned  ## the camera target or distance changed (set_target); Board3D follows it

const CELL := 40.0  ## pixels per cell unit
const HUD_H := ScreenFrame.HUD_H  ## LT-136: alias of the screen frame's HUD bar height
const ORIGIN := Vector2(0, HUD_H)  ## the board's top-left on screen: below the HUD bar
const OFF_BOARD := Vector2i(-1, -1)
const FOOTER_H := ScreenFrame.FOOTER_H  ## LT-136: alias of the screen frame's footer height
const PAN_MARGIN := 20.0  ## LT-66 §6.1: how far past the map edge (px) a pan may show sea
const LIGHTHOUSE_FAR_ROWS := 3.0  ## LT-217: the roof term applies within this many far rows

var grid: GridTopology  ## the current map's topology; Board.sync_map keeps it current
var look: CellLook  ## LT-160: hex tiles drawn as 12-gons; null on square; MapLayer.set_map sets it
## LT-163 (LT-149 §4.4): the map whose kinds (and LT-235: ground levels) give the cell
## heights (TerraceBuilder.height_at). Board.sync_map keeps it current. Null (a view without
## its map) reads every height as 0.
var map: MapDef
var _levels_of: MapDef  ## LT-235: the map _levels_cache was built for
var _levels_cache: Array[float] = [0.0]  ## LT-235: TerraceBuilder.levels(_levels_of)
var _town_of: MapDef  ## LT-244: the map _town_h was built for
var _town_h: Dictionary[Vector2i, float] = {}  ## LT-244: TownPlan heights of _town_of
## LT-128 §2: the b2 camera, never null (LT-203: the only view). The pan lives in
## proj.target (set_target, clamp_target); Game sets tilt, fov and viewport_size.
var proj := BoardProjection.new()


## LT-66 §6.1: the fixed screen frame the board may occupy; LT-136: ScreenFrame.play_rect.
static func play_rect() -> Rect2:
	return ScreenFrame.play_rect()


## The map's rect on screen under the current camera: the bbox of the projected map (LT-126).
func world_rect() -> Rect2:
	var r := project_rect(grid.bounds())
	r.position += ORIGIN
	return r


## The board node's position on screen: the fixed ORIGIN (LT-128 §2: the camera holds the
## pan, so the upright canvas never moves).
func origin() -> Vector2:
	return ORIGIN


## LT-128 §4 (b2): the camera target `t` (cells) clamped for the visible rect `visible` at
## the current distance: BoardProjection.clamp_target with PAN_MARGIN as cells of slack.
## LT-217: with the lighthouse roof in play (lighthouse_top() > 0) its tip is kept inside V too,
## so the fit, a pan, a zoom back to 1 and a V change all show the roof.
func clamp_target(t: Vector2, visible: Rect2) -> Vector2:
	if grid == null:
		return t
	var roof := Vector3.INF
	var top := lighthouse_top()
	if top > 0.0:
		var c := map.lighthouse_centre()
		roof = Vector3(c.x, top, c.y)
	return proj.clamp_target(t, pan_bounds(), visible, px_to_cells(PAN_MARGIN), roof)


## LT-244 (§5): the pan bounds (cells): the map grown west by the town (TownPlan.pan_bounds)
## when the view's map has one, else the grid bounds. The same at every zoom.
func pan_bounds() -> Rect2:
	if not _raised():
		return grid.bounds()
	return TownPlan.pan_bounds(map)


## LT-244 (§6): the ground the board texture covers (cells): the map plus the whole town
## (TownPlan.ground_bounds) when the view's map has one, else the grid bounds.
func ground_bounds() -> Rect2:
	if not _raised():
		return grid.bounds()
	return TownPlan.ground_bounds(map)


## LT-244 (§2.1): the surface height (cells) of off-map town cell `cell` (TownPlan.top_h,
## cached per map), or -1 when it is not a town cell (or the view has no map).
func town_h(cell: Vector2i) -> float:
	if not _raised():
		return -1.0
	if _town_of != map:
		_town_h = TownPlan.heights(map, TownPlan.of(map))
		_town_of = map
	return _town_h.get(cell, -1.0)


## LT-217 (§10, board_camera row): the lighthouse roof tip's height (cells) when the building
## stands (a hex map: Board3D._build_lighthouse) within LIGHTHOUSE_FAR_ROWS rows of the far
## edge, where its roof would be clipped; else 0 (fit and clamp unchanged).
func lighthouse_top() -> float:
	if map == null or map.grid == null or map.grid.kind() != "hex":
		return 0.0
	if map.lighthouse_cells().is_empty():
		return 0.0
	if map.lighthouse_centre().y >= LIGHTHOUSE_FAR_ROWS:
		return 0.0
	return Lighthouse3D.look_top_h(LighthouseLook.DEFAULT, proj.tilt_deg)  # LT-243: the look's own top (the painted card's)


## LT-128 §4 (b2): stores the camera target (cells) and distance (callers clamp first) and
## emits `panned` when either changed.
func set_target(t: Vector2, distance: float) -> void:
	if t == proj.target and distance == proj.distance:
		return
	proj.target = t
	proj.distance = distance
	panned.emit()


## The in-bounds cell under a screen point, or OFF_BOARD. The only input path to a cell.
## LT-163 (LT-149 §4.1): the level planes (LT-235: levels(), the map's surfaces) are tried from the top
## down; the first plane whose hit lies in a cell at least that high is the pick (a top, an
## island seen through its wall, else the ground cell). A view without its map: all heights
## are 0, so only the ground plane is tried. unproject (camera math) stays the y = 0 hit.
func cell_at_screen(screen_pos: Vector2) -> Vector2i:
	if grid == null:
		return OFF_BOARD
	if not _raised():
		return cell_at_ground(unproject(screen_pos))
	for lv: float in levels():
		var hit := proj.plane_hit(screen_pos, lv)
		var c := cell_at_ground(hit)
		if lv <= 0.0 or (c != OFF_BOARD and cell_h(c) >= lv):
			return c
		if c == OFF_BOARD and town_h(grid.cell_at(hit)) >= lv:
			return OFF_BOARD  # LT-244: a town top is in front; the town picks nothing
	return OFF_BOARD


## The in-bounds cell whose tile holds ground point `u` (cells), or OFF_BOARD: the grid cell,
## or on hex (LT-161) the cell whose drawn polygon holds it.
func cell_at_ground(u: Vector2) -> Vector2i:
	var c := grid.cell_at(u)
	if look == null or look.grid != grid:
		return c if grid.contains(c) else OFF_BOARD
	# LT-161 (LT-149 D4): hex maps pick the cell whose drawn (jittered) polygon holds the
	# point: the hex cell and its in-bounds neighbours, in board-plane px like cell_polygon.
	var p := ground(u)
	var cands: Array[Vector2i] = grid.neighbours(c)
	if grid.contains(c):
		cands.push_front(c)
	for cand in cands:
		if Geometry2D.is_point_in_polygon(p, cell_polygon(cand)):
			return cand
	return c if grid.contains(c) else OFF_BOARD


## LT-126 (LT-64 §1.3, role U/H): the ground point `p_cells`, lifted `h_cells` screen-up, as
## seen by the viewer -> the upright layer's canvas px. Upright sites (a figure or label
## anchored at p) call it with h 0, height sites with h. Its frame is screen minus origin():
## cell_to_screen adds origin() once and unproject removes it once, so a camera-based body
## (b2: camera.unproject_position returns screen px with the pan already in it) must
## subtract origin() here, or the pan is added twice. Not for G sites: use ground.
## LT-128 §2 (b2): proj.to_screen of the lifted ground point, minus origin(); h is a real
## height in cells.
func project(p_cells: Vector2, h_cells := 0.0) -> Vector2:
	return proj.to_screen(Vector3(p_cells.x, h_cells, p_cells.y)) - origin()


## LT-163 (LT-149 §4.4): whether cells have heights: the current map is known. A view
## without its map keeps every height 0.
func _raised() -> bool:
	return map != null and map.grid == grid


## LT-163: the surface height (cells) of `cell` (LT-235: TerraceBuilder.height_at, ground
## level plus terrace), 0 off the map and in a view without its map.
func cell_h(cell: Vector2i) -> float:
	if not _raised() or not grid.contains(cell):
		return 0.0
	return TerraceBuilder.height_at(map, cell)


## LT-235 (LT-210 §3.3): the map's distinct surface heights, top down, ending at 0
## (TerraceBuilder.levels, cached per map); [0.0] in a view without its map.
func levels() -> Array[float]:
	if not _raised():
		var flat: Array[float] = [0.0]
		return flat
	if _levels_of != map:
		_levels_cache = TerraceBuilder.levels(map)
		_levels_of = map
	return _levels_cache


## LT-163 (LT-149 §4.4): the surface height (cells) under ground point `p_cells`: the height of
## the cell whose tile holds it (cell_at_ground), 0 in a view without its map. LT-244: off the
## map, the town cell's top (town_h) where the town is, else 0.
func surface_h(p_cells: Vector2) -> float:
	if not _raised():
		return 0.0
	var c := cell_at_ground(p_cells)
	if c == OFF_BOARD:  # LT-244: a town walker stands on its street, not at y 0
		return maxf(0.0, town_h(grid.cell_at(p_cells)))
	return cell_h(c)


## LT-163 (LT-149 §4.4): the highest surface of the map (cells): BoardProjection.fit bounds
## the board at this height too, so the raised far edge is not clipped. 0 without a map.
func top_h() -> float:
	return levels()[0]


## LT-163 (LT-149 §4.4): the absolute altitude (cells) a flyer is drawn at: the top level, so
## it does not hop at coasts. 0 without a map. LT-235 (LT-210 §3.3): the map's top surface,
## never below ROCK_H (LT-163's fixed altitude, so v1/v2 flyers fly as before).
func flight_h() -> float:
	return maxf(TerraceBuilder.ROCK_H, top_h()) if _raised() else 0.0


## LT-163 (LT-149 §4.4, role U on the surface): what stands on the ground at `p_cells` (a
## figure, a mark, an arc end), lifted `h_cells` above that surface: project at
## surface_h(p) + h. project itself stays absolute (flyers, arc peaks). Equal to project in
## a view without its map.
func on_surface(p_cells: Vector2, h_cells := 0.0) -> Vector2:
	return project(p_cells, surface_h(p_cells) + h_cells)


## LT-126 (LT-64 §1.3, role G): a point on the board plane (cell units) -> board-plane px,
## where every ground draw lands (see the header). Never lifted: heights are project(p, h).
## The ground draws at CELL scale in the board SubViewport; the 3D plane does the rest.
func ground(p_cells: Vector2) -> Vector2:
	return p_cells * CELL


## LT-126 (LT-64 §1.3, LT-66 §4): a screen point -> cell units on the ground plane, the one
## inverse of project (+ origin) for points. Picking: cell_at_screen = grid.cell_at(this).
## LT-128 §2 (b2): the ray-plane hit at y = 0 (a point off the plane is still returned;
## cell_at_screen rejects it through grid.contains).
func unproject(screen_pos: Vector2) -> Vector2:
	return proj.ground_hit(screen_pos)


## LT-126 (LT-64 §1.3): the draw-order key of a ground point: its nearness to the viewer
## along the view axis, larger is nearer and drawn later (EntityLayer.figure_before breaks
## ties by figure kind, then snapshot order). Visual only. LT-128 §8.1: minus the camera
## distance of the point on its surface.
func depth(p_cells: Vector2) -> float:
	return -proj.distance_to(Vector3(p_cells.x, surface_h(p_cells), p_cells.y))


## LT-128 §2, §3.1: how much larger than at CELL scale an upright figure at ground point
## `p_cells` is drawn: the projected length of 1 cell across the view at p, over CELL.
func figure_scale(p_cells: Vector2) -> float:
	var g := Vector3(p_cells.x, surface_h(p_cells), p_cells.y)  # LT-163: on the surface
	var half := Vector3(0.5, 0, 0)
	return proj.to_screen(g - half).distance_to(proj.to_screen(g + half)) / CELL


## LT-126 (LT-64 §1.3, role S over U): the bbox of a ground rect (cell units) as the viewer
## sees it, in project's frame: the min/max of its four projected corners (a quad under an
## angled view). world_rect uses it. A draw on the board plane
## takes ground_rect instead.
func project_rect(r_cells: Rect2) -> Rect2:
	var lo := project(r_cells.position)
	var hi := lo
	for q: Vector2 in [Vector2(r_cells.end.x, r_cells.position.y), r_cells.end,
			Vector2(r_cells.position.x, r_cells.end.y)]:
		var w := project(q)
		lo = lo.min(w)
		hi = hi.max(w)
	return Rect2(lo, hi - lo)


## LT-126 (LT-64 §1.3, role G): a ground rect (cell units) in board-plane px (the MapLayer sea
## backdrop): a plain scale, the bbox of ground's corners.
func ground_rect(r_cells: Rect2) -> Rect2:
	var lo := ground(r_cells.position)
	var hi := lo
	for q: Vector2 in [Vector2(r_cells.end.x, r_cells.position.y), r_cells.end,
			Vector2(r_cells.position.x, r_cells.end.y)]:
		var w := ground(q)
		lo = lo.min(w)
		hi = hi.max(w)
	return Rect2(lo, hi - lo)


## LT-126 (LT-64 §1.3, role G): a ring on the ground (a range, aura or blast rim) of
## radius `r_cells` around `centre_cells`, a `width` px line of `points` segments on `ci`;
## `start`/`end` (radians) draw an arc of it. Through ground: a circle on the board plane,
## which b2's plane foreshortens to an ellipse.
func ring(ci: CanvasItem, centre_cells: Vector2, r_cells: float, color: Color, width: float,
		points := 48, start := 0.0, end := TAU) -> void:
	ci.draw_arc(ground(centre_cells), cells_to_px(r_cells), start, end, points, color, width)


## Cell units (a point or an offset; the caller applies GridTopology.centre) -> world.
func cell_to_world(p_cells: Vector2) -> Vector2:
	return p_cells * CELL


## A ground point in cell units -> screen, where the viewer sees it (role P/S over U: picking,
## reveal, relic tokens). origin() is added here once; project's frame excludes it.
## LT-165: on the surface under p (on_surface), so marks sit on a raised top.
func cell_to_screen(p_cells: Vector2) -> Vector2:
	return origin() + on_surface(p_cells)


## A length in cell units (radius, ring, mark size) -> pixels.
func cells_to_px(len_cells: float) -> float:
	return len_cells * CELL


## A length in pixels -> cell units.
func px_to_cells(len_px: float) -> float:
	return len_px / CELL


## The tile of `cell` in board-plane px (role G, through ground), from GridTopology.polygon,
## shrunk by `inset_px` towards the centre (LT-108 F2): each corner moves by (a - inset) / a
## with a the apothem (half the neighbour spacing, the same on square and hex). Multiply
## first, divide second, so square is exactly the tile rect grown by -inset.
## LT-160: on hex the tile is the CellLook 12-gon (when `look` belongs to `grid`), so plates,
## the selection and hover outlines and the fog follow the drawn shape.
func cell_polygon(cell: Vector2i, inset_px := 0.0) -> PackedVector2Array:
	var poly := look.polygon(cell) if look != null and look.grid == grid else grid.polygon(cell)
	var c := ground(grid.centre(cell))
	var a := cells_to_px(0.5)
	for i in poly.size():
		poly[i] = c + (ground(poly[i]) - c) * (a - inset_px) / a
	return poly


## The centre of `cell` as the viewer sees it (role U, through project): the anchor of text
## and marks on a tile (glyph, pips, corner marks, "L"). The tile itself is G (cell_polygon).
## LT-163: at the cell's surface height (cell_h), so marks sit on a raised top.
func cell_centre(cell: Vector2i) -> Vector2:
	return project(grid.centre(cell), cell_h(cell))


## A centred outline of width `width_px` along the tile inset by `inset_px`, as n
## non-overlapping quads [outer i, outer i+1, inner i+1, inner i] (mitred corners on any
## polygon): outer at inset - w/2, inner at inset + w/2.
func outline_quads(cell: Vector2i, width_px: float, inset_px := 0.0) -> Array[PackedVector2Array]:
	var outer := cell_polygon(cell, inset_px - width_px * 0.5)
	var inner := cell_polygon(cell, inset_px + width_px * 0.5)
	var out: Array[PackedVector2Array] = []
	var n := outer.size()
	for i in n:
		var j := (i + 1) % n
		out.append(PackedVector2Array([outer[i], outer[j], inner[j], inner[i]]))
	return out


## Fills the tile of `cell` (inset by `inset_px`) on `ci`. Takes a CanvasItem because
## MapLayer and SeaFog are plain Node2D, not BoardLayers.
func fill_cell(ci: CanvasItem, cell: Vector2i, color: Color, inset_px := 0.0) -> void:
	ci.draw_colored_polygon(cell_polygon(cell, inset_px), color)


## Outlines the tile of `cell` (inset by `inset_px`) on `ci`: a centred `width_px` line.
func outline_cell(ci: CanvasItem, cell: Vector2i, color: Color, width_px: float,
		inset_px := 0.0) -> void:
	for q in outline_quads(cell, width_px, inset_px):
		ci.draw_colored_polygon(q, color)


## LT-143: fill_cell's tile appended to `tris` as triangles (one command, one draw call).
func mesh_fill_cell(tris: CellTris, cell: Vector2i, color: Color, inset_px := 0.0) -> void:
	tris.add_polygon(cell_polygon(cell, inset_px), color)


## LT-143: outline_cell's quads appended to `tris` as triangles, in the same order.
func mesh_outline_cell(tris: CellTris, cell: Vector2i, color: Color, width_px: float,
		inset_px := 0.0) -> void:
	for q in outline_quads(cell, width_px, inset_px):
		tris.add_polygon(q, color)


## LT-160 (LT-149 D3): a seam along segment a-b (cells), `width_px` wide and centred on it,
## appended to `tris`.
func mesh_seam(tris: CellTris, a_cells: Vector2, b_cells: Vector2, width_px: float,
		color: Color) -> void:
	var a := ground(a_cells)
	var b := ground(b_cells)
	var n := (b - a).orthogonal().normalized() * width_px * 0.5
	tris.add_polygon(PackedVector2Array([a + n, b + n, b - n, a - n]), color)


## LT-143 (LT-142 §2.1): vertex-coloured triangles for one static layer, drawn as ONE
## triangle-array command (one draw call) instead of a draw_colored_polygon per tile and per
## grid-line quad (each its own draw call: polygons never batch). Not an ArrayMesh: a mesh
## stores vertex colours as 8-bit, shifting the board by 1-2/255; this command keeps the
## float colours, so the frame is pixel-identical. Triangles draw in the order added, so
## blending (the translucent grid line under the next tile) matches the per-polygon order.
## Each polygon is split by Geometry2D.triangulate_polygon, the triangulation
## draw_colored_polygon uses, so even the fog shader's interpolated VERTEX is unchanged (a
## fan put a few hex fog pixels 1/255 off).
class CellTris:
	var verts := PackedVector2Array()
	var colors := PackedColorArray()

	## Appends `poly` as draw_colored_polygon would triangulate it, every vertex `color`.
	func add_polygon(poly: PackedVector2Array, color: Color) -> void:
		for i in Geometry2D.triangulate_polygon(poly):
			verts.append(poly[i])
			colors.append(color)

	## The triangle count.
	func size() -> int:
		return verts.size() / 3

	## Adds the triangles to `ci` as one command; call from `ci`'s _draw.
	func draw(ci: CanvasItem) -> void:
		if verts.is_empty():
			return
		var indices := PackedInt32Array()
		indices.resize(verts.size())
		for i in verts.size():
			indices[i] = i
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), indices, verts,
			colors)
