class_name LighthouseCameraTest
extends GdUnitTestSuite
## LT-217 S9 (docs/design/LT-217-lighthouse-3d.md §10, board_camera row): "include top_h() in
## `top` only if the lighthouse is within 3 rows of the far edge; on LT-210's map it is in the
## middle rows, so expected: no change". Pure math, no Game, no frames.
##
## Pinned: (1) on v3_diamond the fit is exactly the fit of the terrain alone (BoardView.top_h())
## and the roof tip lies inside the visible rect; (2) with the lighthouse within 3 rows of the
## far edge the roof tip is still inside the visible rect, as the note says it must be.

const DIAMOND := "res://tests/fixtures/maps/v3_diamond"
const RECT := Rect2(0, 48, 1200, 560)
## A hex map, L on the second row from the far edge (row index 1), sea and a start around it.
const NEAR_FAR_EDGE: Array = [
	"~~~~~~~~~~",
	"~~~L~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"S.........",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
]
const NEAR_NEAR_EDGE: Array = [
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"S.........",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~~~~~~~~",
	"~~~L~~~~~~",
]


func _diamond() -> MapDef:
	var root: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("%s/map.json" % DIAMOND))
	var errors: Array[String] = []
	var m := MapDef.parse_root(root, errors)
	assert_array(errors).is_empty()
	return m


func _map(rows: Array) -> MapDef:
	var m := MapDef.new()
	m.height = rows.size()
	m.width = (rows[0] as String).length()
	m.grid = GridFactory.make("hex", m.width, m.height)
	m._read_rows(ConfigReader.new("map.json"), rows)
	return m


func _camera(m: MapDef) -> BoardCamera:
	var v := BoardView.new()
	v.grid = m.grid
	v.map = m
	v.look = CellLook.for_map(m)
	v.proj = BoardProjection.new()
	var cam := BoardCamera.new(v)
	cam.set_visible_rect(RECT)
	cam.fit()
	return cam


func _tip_screen(cam: BoardCamera, m: MapDef) -> Vector2:
	var c := m.lighthouse_centre()
	var lh := Lighthouse3D.new()
	var top := lh.top_h()
	lh.free()
	return cam.view.proj.to_screen(Vector3(c.x, top, c.y))


func test_the_roof_is_taller_than_any_terrain() -> void:
	var lh := Lighthouse3D.new()
	var top := lh.top_h()
	lh.free()
	assert_float(top).is_equal_approx(4.40, 1e-3)
	assert_float(top).is_greater(TerraceBuilder.LEVELS.max())


func test_on_the_diamond_map_the_fit_is_the_terrains_alone() -> void:
	var m := _diamond()
	var cam := _camera(m)
	var ref := BoardProjection.new()
	ref.fit(m.grid.bounds(), RECT, cam.view.top_h())
	assert_float(cam.d_fit).is_equal_approx(ref.distance, 1e-4)
	assert_float(cam.view.top_h()).is_less(1.0)  # the terrain's own top, not the roof


func test_on_the_diamond_map_the_roof_tip_is_inside_the_visible_rect() -> void:
	var m := _diamond()
	var cam := _camera(m)
	var tip := _tip_screen(cam, m)
	assert_bool(RECT.grow(0.5).has_point(tip)).override_failure_message(
		"roof tip %s outside %s" % [tip, RECT]).is_true()


func test_within_three_rows_of_the_far_edge_the_roof_tip_is_inside_the_visible_rect() -> void:
	# The note: the fit includes top_h() when the lighthouse is within 3 rows of the far edge.
	var m := _map(NEAR_FAR_EDGE)
	assert_float(m.lighthouse_centre().y).is_less(3.0)
	var cam := _camera(m)
	var tip := _tip_screen(cam, m)
	assert_bool(RECT.grow(0.5).has_point(tip)).override_failure_message(
		"roof tip %s outside %s (d_fit %s)" % [tip, RECT, cam.d_fit]).is_true()


func test_near_the_near_edge_the_roof_tip_is_inside_the_visible_rect() -> void:
	var m := _map(NEAR_NEAR_EDGE)
	var cam := _camera(m)
	var tip := _tip_screen(cam, m)
	assert_bool(RECT.grow(0.5).has_point(tip)).override_failure_message(
		"roof tip %s outside %s" % [tip, RECT]).is_true()
