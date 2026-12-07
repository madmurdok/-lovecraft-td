class_name MapMeshTest
extends GdUnitTestSuite
## LT-143: the map and fog layers are one triangle-array command each, built from a cache that
## is rebuilt only when the map changes. Geometry is checked against an independent rebuild of
## the old per-polygon path (cell_polygon / outline_quads), square and hex. Pixel identity
## needs a real renderer: headless Godot runs the dummy one (no pixels), so it is not pinned here.

const FRAMES := 3
const SHADER_PATH := "res://shaders/sea_fog.gdshader"
## Git blob id of shaders/sea_fog.gdshader before LT-143 (`git rev-parse ec6f7be:shaders/sea_fog.gdshader`).
## A constant, not a git call, so a shallow clone or a squash cannot skip the check.
const SHADER_BLOB := "5acff1fece42a9a56d8d0ce4be7fb5861f9a596d"

var _vp: SubViewport
var _config: GameConfig


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	_vp = GameFixture.make_viewport(self)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _hex_map() -> MapDef:
	var m := MapDef.new()
	m.width = 4
	m.height = 3
	m.grid = GridFactory.make("hex", 4, 3)
	m._read_rows(ConfigReader.new("map.json"), [".S..", "#..~", "L..."])
	return m


## LT-184: the shipped map is hex now, so the square case is the v1 map that shipped until
## then (24x14, one hand-drawn path), parsed here as a square map of its own.
const V1_ROWS := [
	"~~~~~~~~~~~~~~~~~~~~~~~~",
	"S#####~~~~~~~~~~~~~~~~~~",
	".....#.......~~~~~~~~~~~",
	".....#................~~",
	".....#............####~~",
	".....########.....#..#~~",
	"............#.....#..#~~",
	"~~~~........#.....#..#~~",
	"~~~~........#.....#..#~~",
	"~~~~........#######..#~~",
	"~~~~~~~~~~~~~~~~~~~~~L~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~",
	"~~~~~~~~~~~~~~~~~~~~~~~~",
]


func _square_map() -> MapDef:
	var errors: Array[String] = []
	var m := MapDef.parse_root({"width": 24, "height": 14, "rows": V1_ROWS}, errors)
	assert_array(errors).is_empty()
	assert_str(m.grid.kind()).is_equal("square")
	return m


func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		s += p[i].cross(p[(i + 1) % p.size()])
	return absf(s) * 0.5


func _tile_colour(m: MapDef, c: Vector2i) -> Color:
	match m.kind_at(c):
		MapDef.Kind.BUILDABLE:
			return Board.COLOR_BUILDABLE
		MapDef.Kind.PATH:
			return Board.COLOR_PATH
	return BoardPalette.COLOR_WATER


## The old per-polygon path as [polygon, colour] pairs in draw order.
func _expected_map(view: BoardView, m: MapDef) -> Array:
	var out := []
	for c in m.grid.cells():
		out.append([view.cell_polygon(c), _tile_colour(m, c)])
		for q in view.outline_quads(c, 1.0):
			out.append([q, Board.COLOR_GRID])
	out.append([view.cell_polygon(m.spawn, 4.0), Board.COLOR_START])
	out.append([view.cell_polygon(m.lighthouse, 4.0), Board.COLOR_LIGHTHOUSE])
	return out


func _expected_fog(view: BoardView, m: MapDef) -> Array:
	var out := []
	for c in m.grid.cells():
		if m.kind_at(c) == MapDef.Kind.WATER:
			out.append([view.cell_polygon(c), Color.WHITE])
	return out


## Walks `tris` polygon by polygon: each chunk of 3 * (n - 2) vertices must be the polygon's own
## points, in the polygon's colour, covering its area.
func _assert_matches(tris: BoardView.CellTris, expected: Array) -> void:
	var total := 0
	for e in expected:
		total += (e[0] as PackedVector2Array).size() - 2
	assert_int(tris.size()).override_failure_message("triangle count").is_equal(total)
	assert_int(tris.colors.size()).is_equal(tris.verts.size())
	var at := 0
	for e in expected:
		var poly: PackedVector2Array = e[0]
		var n := (poly.size() - 2) * 3
		var chunk := PackedVector2Array()
		for i in n:
			var v := tris.verts[at + i]
			assert_bool(poly.has(v)).override_failure_message("vertex %s not in %s" % [v, poly]).is_true()
			assert_object(tris.colors[at + i]).is_equal(e[1])
			chunk.append(v)
		var area := 0.0
		for t in n / 3:
			area += _area(chunk.slice(t * 3, t * 3 + 3))
		assert_float(area).override_failure_message("area of %s" % [poly]).is_equal_approx(
			_area(poly), 1e-3)
		at += n
	assert_int(at).is_equal(tris.verts.size())


## LT-160: a copy of triangles [from, to) of `t`.
func _slice(t: BoardView.CellTris, from: int, to: int) -> BoardView.CellTris:
	var out := BoardView.CellTris.new()
	out.verts = t.verts.slice(from * 3, to * 3)
	out.colors = t.colors.slice(from * 3, to * 3)
	return out


## LT-160 (LT-149 D3), written from the spec and not from CellLook.seam_of: the number of hex
## edges with a faint and with a firm seam. Land is BUILDABLE; PATH counts as sea level.
## Every shared edge counts once; a land cell's edge off the map is a coast, water's is none.
func _seam_edges(m: MapDef) -> Dictionary:
	var out := {"faint": 0, "coast": 0}
	for c in m.grid.cells():
		var a := m.kind_at(c)
		var ns := m.grid.neighbours(c)
		if a == MapDef.Kind.BUILDABLE:
			out.coast += 6 - ns.size()
		for n in ns:
			if m.grid.index(n) < m.grid.index(c):
				continue
			var b := m.kind_at(n)
			var land := int(a == MapDef.Kind.BUILDABLE) + int(b == MapDef.Kind.BUILDABLE)
			if land == 2:
				out.faint += 1
			elif land == 1:
				out.coast += 1
			elif a != b:
				out.faint += 1
	return out


## The hex look's triangles: each cell's tinted 12-gon fill, then the seams, then the start and
## lighthouse insets. No grid-line quads (the seams replace them).
func _assert_hex_tris(layer: Board.MapLayer) -> void:
	var m := layer.map
	var view := layer.view
	assert_object(view.look).is_not_null()
	var fills := []
	var n_fill := 0
	for c in m.grid.cells():
		var poly := view.cell_polygon(c)
		assert_int(poly.size()).is_equal(12)
		var base := _tile_colour(m, c)
		var col := view.look.tint(c, base)
		assert_float(col.r / base.r).is_between(0.95 - 1e-5, 1.05 + 1e-5)
		fills.append([poly, col])
		n_fill += poly.size() - 2
	var tail := [[view.cell_polygon(m.spawn, 4.0), Board.COLOR_START],
		[view.cell_polygon(m.lighthouse, 4.0), Board.COLOR_LIGHTHOUSE]]
	var n_tail := 2 * 10
	var tris := layer.tris
	_assert_matches(_slice(tris, 0, n_fill), fills)
	_assert_matches(_slice(tris, tris.size() - n_tail, tris.size()), tail)
	var faint := 0
	var coast := 0
	for i in range(n_fill, tris.size() - n_tail):
		var col := tris.colors[i * 3]
		assert_bool(col == CellLook.SEAM_FAINT or col == CellLook.SEAM_COAST) \
			.override_failure_message("middle triangle %d is neither seam: %s" % [i, col]).is_true()
		if col == CellLook.SEAM_FAINT:
			faint += 1
		else:
			coast += 1
	# a seam along one 12-gon edge is two segments (corner-midpoint, midpoint-corner) of one
	# quad (two triangles) each
	var edges := _seam_edges(m)
	assert_int(faint).override_failure_message("faint seam triangles").is_equal(edges.faint * 4)
	assert_int(coast).override_failure_message("coast seam triangles").is_equal(edges.coast * 4)
	assert_int(edges.faint).is_greater(0)
	assert_int(edges.coast).is_greater(0)
	for col in tris.colors:
		assert_bool(col == Board.COLOR_GRID).is_false()


func _layer(m: MapDef) -> Board.MapLayer:
	var layer := Board.MapLayer.new()
	_vp.add_child(layer)
	layer.set_map(m)
	return layer


# --- 1. the cache -----------------------------------------------------------------------

func test_map_cache_is_built_once_per_map_and_survives_redraws() -> void:
	var layer := _layer(_square_map())
	var first := layer.tris
	assert_object(first).is_not_null()
	layer.queue_redraw()
	await _frames(FRAMES)
	layer.queue_redraw()
	await _frames(FRAMES)
	assert_object(layer.tris).is_same(first)
	layer.set_map(layer.map)
	assert_object(layer.tris).is_same(first)


func test_map_cache_is_rebuilt_for_a_new_map_square_to_hex() -> void:
	var layer := _layer(_square_map())
	var sq := layer.tris
	var hex := _hex_map()
	layer.set_map(hex)
	await _frames(FRAMES)
	assert_object(layer.tris).is_not_same(sq)
	assert_object(sq).is_not_null()
	_assert_hex_tris(layer)


func test_fog_cache_is_built_once_per_map_and_rebuilt_for_a_new_one() -> void:
	var fog := Lighting.SeaFog.new()
	var m1 := _square_map()
	fog.map = m1
	fog.view = BoardView.new()
	fog.view.grid = m1.grid
	_vp.add_child(fog)
	await _frames(FRAMES)
	var first := fog.tris
	assert_object(first).is_not_null()
	fog.queue_redraw()
	await _frames(FRAMES)
	fog.queue_redraw()
	await _frames(FRAMES)
	assert_object(fog.tris).is_same(first)
	var hex := _hex_map()
	fog.view.grid = hex.grid
	fog.map = hex
	fog.queue_redraw()
	await _frames(FRAMES)
	assert_object(fog.tris).is_not_same(first)
	_assert_matches(fog.tris, _expected_fog(fog.view, hex))


# --- 2. geometry equivalence -------------------------------------------------------------

func test_map_triangles_cover_the_old_per_polygon_path_on_square() -> void:
	var layer := _layer(_square_map())
	_assert_matches(layer.tris, _expected_map(layer.view, layer.map))


func test_map_triangles_are_the_tinted_twelve_gons_with_seams_on_hex() -> void:
	_assert_hex_tris(_layer(_hex_map()))


func test_grid_lines_are_one_pixel_wide_quads() -> void:
	for m in [_square_map(), _hex_map()]:
		var view := BoardView.new()
		view.grid = m.grid
		var c: Vector2i = m.grid.cells()[0]
		var line := BoardView.CellTris.new()
		view.mesh_outline_cell(line, c, Board.COLOR_GRID, 1.0)
		var ring := _area(view.cell_polygon(c, -0.5)) - _area(view.cell_polygon(c, 0.5))
		var area := 0.0
		for t in line.size():
			area += _area(line.verts.slice(t * 3, t * 3 + 3))
		assert_float(area).is_equal_approx(ring, 1e-2)
		assert_int(line.size()).is_equal(view.outline_quads(c, 1.0).size() * 2)


func test_an_empty_cell_tris_adds_no_command() -> void:
	var t := BoardView.CellTris.new()
	assert_int(t.size()).is_equal(0)
	var item := Node2D.new()
	_vp.add_child(item)
	t.draw(item)  # returns before RenderingServer is touched
	assert_int(t.verts.size()).is_equal(0)


# --- 3. fog layer ------------------------------------------------------------------------

func test_fog_triangles_are_the_white_water_tiles_on_square_and_hex() -> void:
	for m in [_square_map(), _hex_map()]:
		var fog := Lighting.SeaFog.new()
		fog.map = m
		fog.view = BoardView.new()
		fog.view.grid = m.grid
		_assert_matches(fog.build_tris(), _expected_fog(fog.view, m))
		fog.free()


func test_the_fog_shader_is_the_unchanged_shader_file() -> void:
	assert_str(Lighting.FOG_SHADER.resource_path).is_equal(SHADER_PATH)
	var game := GameFixture.make_game(_vp, _config, 7)
	await _frames(2)
	var fog: Node2D = game.lighting.fog
	assert_object((fog.material as ShaderMaterial).shader).is_same(Lighting.FOG_SHADER)
	# the file's git blob id equals the one committed before LT-143
	var bytes := FileAccess.get_file_as_bytes(SHADER_PATH)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA1)
	ctx.update(("blob %d" % bytes.size()).to_utf8_buffer() + PackedByteArray([0]) + bytes)
	assert_str(ctx.finish().hex_encode()).is_equal(SHADER_BLOB)
