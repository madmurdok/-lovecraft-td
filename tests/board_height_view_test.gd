class_name BoardHeightViewTest
extends GdUnitTestSuite
## LT-163 (docs/design/LT-149-art-direction.md §4.1, §4.2, §4.4, §7 F4): the height-aware b2
## view, pure math without a Game. One land cell (3, 3) of height TerraceBuilder.H sits in
## open water of a 7x7 map. Pinned: cell_at_screen tries the level planes top-down (a click on
## the top, on the wall, in the strip hidden behind the island, and past that strip), the
## anchors (on_surface, figure_anchor, tower_anchor via cell_centre) move with the height, a
## flyer holds flight_h across coasts, arcs start and end on their surfaces, fit bounds the
## raised far edge, and flat mode (no proj, or no map) keeps every height 0.

const ROWS: Array = [
	"S#####L",
	"~~~~~~~",
	"~~~~~~~",
	"~~~.~~~",
	"~~~~~~~",
	"~~~~~~~",
	"~~~~~~~",
]
const ISLAND := Vector2i(3, 3)
const WATER := Vector2i(3, 2)  ## the channel cell just behind (far side of) the island

var _map: MapDef


func before_test() -> void:
	_map = MapDef.new()
	_map.height = ROWS.size()
	_map.width = (ROWS[0] as String).length()
	_map.grid = GridFactory.make("square", _map.width, _map.height)
	_map._read_rows(ConfigReader.new("map.json"), ROWS)


## A b2 view over the island map, centred on the island.
func _b2() -> BoardView:
	var v := BoardView.new()
	v.grid = _map.grid
	v.map = _map
	v.proj = BoardProjection.new()
	v.proj.target = Vector2(3.5, 3.5)
	v.proj.distance = 12.0
	return v


## The screen point (what cell_at_screen takes) of world point (x, y, z).
func _scr(v: BoardView, x: float, y: float, z: float) -> Vector2:
	return v.proj.to_screen(Vector3(x, y, z))


# --- cell_at_screen: the level planes -----------------------------------------------------------

func test_the_island_has_the_land_height_and_the_channel_none() -> void:
	var v := _b2()
	assert_float(v.cell_h(ISLAND)).is_equal(TerraceBuilder.H)
	assert_float(v.cell_h(WATER)).is_equal(0.0)
	assert_float(v.cell_h(Vector2i(-1, -1))).is_equal(0.0)
	assert_float(v.top_h()).is_equal(TerraceBuilder.H)


func test_a_click_on_the_top_picks_the_island() -> void:
	var v := _b2()
	assert_vector(Vector2(v.cell_at_screen(_scr(v, 3.5, TerraceBuilder.H, 3.5)))) \
		.is_equal(Vector2(ISLAND))


func test_a_click_on_the_wall_picks_the_island() -> void:
	var v := _b2()
	# Half way up the wall of the near (z = 4) edge: the ray crosses the island's top plane
	# inside the island cell.
	var s := _scr(v, 3.5, TerraceBuilder.H * 0.5, 4.0)
	assert_vector(Vector2(v.cell_at_screen(s))).is_equal(Vector2(ISLAND))


func test_a_click_in_the_strip_hidden_behind_the_island_picks_the_island() -> void:
	var v := _b2()
	# The island's far top edge, a hair inside: the ray lands on water at y = 0 (the strip
	# the island hides, §4.2), so only the level plane at the top height finds the island.
	var s := _scr(v, 3.5, TerraceBuilder.H, 3.0 + 0.02)
	assert_vector(Vector2(v.cell_at_ground(v.unproject(s)))).is_equal(Vector2(WATER))
	assert_vector(Vector2(v.cell_at_screen(s))).is_equal(Vector2(ISLAND))


func test_a_click_past_the_hidden_strip_picks_the_channel() -> void:
	var v := _b2()
	var s := _scr(v, 3.5, 0.0, 2.5)  # water ground, well clear of the strip
	assert_vector(Vector2(v.cell_at_screen(s))).is_equal(Vector2(WATER))


func test_a_click_on_the_water_beside_the_island_picks_the_water_cell() -> void:
	var v := _b2()
	var s := _scr(v, 1.5, 0.0, 3.5)
	assert_vector(Vector2(v.cell_at_screen(s))).is_equal(Vector2(1, 3))


# --- anchors -----------------------------------------------------------------------------------

func test_on_surface_lifts_by_the_cell_height_and_project_does_not() -> void:
	var v := _b2()
	var land := Vector2(3.5, 3.5)
	var sea := Vector2(1.5, 3.5)
	assert_vector(v.on_surface(land)).is_equal(v.project(land, TerraceBuilder.H))
	assert_vector(v.on_surface(land, 0.1)).is_equal(v.project(land, TerraceBuilder.H + 0.1))
	assert_vector(v.on_surface(sea)).is_equal(v.project(sea))
	assert_float(v.on_surface(land).y).is_less(v.project(land).y)  # raised = screen-up


func test_body_and_tower_anchors_sit_on_the_raised_top() -> void:
	var v := _b2()
	var layer := EntityLayer.new()
	auto_free(layer)
	layer.view = v
	var land := Vector2(3.5, 3.5)
	assert_vector(layer.body_anchor(land)).is_equal(v.project(land, TerraceBuilder.H))
	assert_vector(layer.tower_anchor(ISLAND)).is_equal(v.project(land, TerraceBuilder.H))
	assert_vector(layer.body_anchor(Vector2(1.5, 3.5))).is_equal(v.project(Vector2(1.5, 3.5)))
	assert_float(layer.tower_anchor(ISLAND).distance_to(v.project(land))).is_greater(1.0)


func test_a_flyer_stays_at_flight_height_over_land_and_water() -> void:
	var v := _b2()
	var layer := EntityLayer.new()
	auto_free(layer)
	layer.view = v
	var top := TerraceBuilder.LEVELS[0]
	assert_float(v.flight_h()).is_equal(top)
	for p: Vector2 in [Vector2(3.5, 3.5), Vector2(1.5, 3.5)]:
		assert_vector(layer.figure_anchor(p, true)).is_equal_approx(v.project(p, top), Vector2(1e-3, 1e-3))
	# a walker still follows the surface
	assert_vector(layer.figure_anchor(Vector2(3.5, 3.5), false)) \
		.is_equal(v.project(Vector2(3.5, 3.5), TerraceBuilder.H))
	# flying above land is above (smaller y than) the walker standing on it
	assert_float(layer.figure_anchor(Vector2(3.5, 3.5), true).y) \
		.is_less(layer.figure_anchor(Vector2(3.5, 3.5), false).y)


# --- arcs -----------------------------------------------------------------------------------

func test_an_arc_starts_and_ends_on_its_surfaces() -> void:
	var v := _b2()
	var fx := FxLayer.new()
	auto_free(fx)
	fx.view = v
	var land := Vector2(3.5, 3.5)
	var sea := Vector2(1.5, 3.5)
	assert_vector(fx.arc_point(land, sea, 1.0, 0.0)).is_equal(v.project(land, TerraceBuilder.H))
	assert_vector(fx.arc_point(land, sea, 1.0, 1.0)).is_equal(v.project(sea, 0.0))
	assert_vector(fx.arc_point(sea, land, 1.0, 0.0)).is_equal(v.project(sea, 0.0))
	assert_vector(fx.arc_point(sea, land, 1.0, 1.0)).is_equal(v.project(land, TerraceBuilder.H))
	# the peak lifts the middle over the straight line between the two surfaces
	var mid := land.lerp(sea, 0.5)
	assert_vector(fx.arc_point(land, sea, 1.0, 0.5)) \
		.is_equal(v.project(mid, TerraceBuilder.H * 0.5 + 1.0))


# --- fit -----------------------------------------------------------------------------------

func test_fit_with_top_h_keeps_the_raised_far_edge_inside_the_rect() -> void:
	var bounds := _map.grid.bounds()
	var rect := Rect2(0, 48, 1200, 560)
	var raised := BoardProjection.new()
	raised.fit(bounds, rect, TerraceBuilder.H)
	assert_bool(rect.grow(0.01).encloses(raised.screen_bbox(bounds, TerraceBuilder.H))).is_true()
	var flat := BoardProjection.new()
	flat.fit(bounds, rect)
	# the same distance would clip the raised edge: that is why the fit backs off
	assert_bool(rect.grow(0.01).encloses(flat.screen_bbox(bounds, TerraceBuilder.H))).is_false()
	assert_float(raised.distance).is_greater(flat.distance)


func test_the_camera_fits_the_map_with_its_top_height() -> void:
	var v := _b2()
	var rect := Rect2(0, 48, 1200, 560)
	var cam := BoardCamera.new(v)
	cam.set_visible_rect(rect)
	cam.fit()
	var ref := BoardProjection.new()
	ref.fit(_map.grid.bounds(), rect, v.top_h())
	assert_float(cam.d_fit).is_equal_approx(ref.distance, 1e-4)
	var ref0 := BoardProjection.new()
	ref0.fit(_map.grid.bounds(), rect)
	assert_float(cam.d_fit).is_greater(ref0.distance)


# --- flat mode -----------------------------------------------------------------------------

func test_without_a_projection_every_height_is_zero_and_picking_is_flat() -> void:
	var v := BoardView.new()
	v.grid = _map.grid
	v.map = _map
	var land := Vector2(3.5, 3.5)
	assert_float(v.cell_h(ISLAND)).is_equal(0.0)
	assert_float(v.surface_h(land)).is_equal(0.0)
	assert_float(v.top_h()).is_equal(0.0)
	assert_float(v.flight_h()).is_equal(0.0)
	assert_vector(v.on_surface(land)).is_equal(land * BoardView.CELL)
	assert_vector(v.on_surface(land, 0.5)).is_equal(v.project(land, 0.5))
	var layer := EntityLayer.new()
	auto_free(layer)
	layer.view = v
	assert_vector(layer.figure_anchor(land, true)).is_equal(land * BoardView.CELL)
	assert_vector(Vector2(v.cell_at_screen(v.origin() + land * BoardView.CELL))) \
		.is_equal(Vector2(ISLAND))
	assert_vector(Vector2(v.cell_at_screen(Vector2(-5, -5)))).is_equal(Vector2(BoardView.OFF_BOARD))


func test_with_a_projection_but_no_map_every_height_is_zero() -> void:
	var v := _b2()
	v.map = null
	var land := Vector2(3.5, 3.5)
	assert_float(v.cell_h(ISLAND)).is_equal(0.0)
	assert_float(v.top_h()).is_equal(0.0)
	assert_float(v.flight_h()).is_equal(0.0)
	assert_vector(v.on_surface(land)).is_equal(v.project(land))
	var layer := EntityLayer.new()
	auto_free(layer)
	layer.view = v
	assert_vector(layer.figure_anchor(land, true)).is_equal(v.project(land))
	# the island is just a cell here: a click on its top's strip gives the ground cell
	var s := _scr(v, 3.5, TerraceBuilder.H, 3.02)
	assert_vector(Vector2(v.cell_at_screen(s))).is_equal(Vector2(v.cell_at_ground(v.unproject(s))))
