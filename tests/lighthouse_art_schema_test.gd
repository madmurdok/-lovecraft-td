class_name LighthouseArtSchemaTest
extends GdUnitTestSuite
## LT-248: the lighthouse art reader (Lighthouse3D.parse_art) on a fixture brushwork schema-2
## sprite.json whose numbers differ from the shipped file, so a reader that hard-codes or reads
## the wrong field fails. Also the shipped files: unchanged export (no placeholder key), body and
## glow PNGs the size of png[0].px.

const FIXTURE := "res://tests/fixtures/lighthouse/sprite_schema2.json"
const SHIPPED := "res://assets/lighthouse/sprite.json"
const EPS := 1e-4


func _fixture() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))


func test_parse_art_reads_canvas_anchor_and_lantern_from_png0() -> void:
	var a := Lighthouse3D.parse_art(_fixture())
	assert_bool((a.canvas as Vector2).is_equal_approx(Vector2(200, 300))).is_true()
	assert_bool((a.anchor as Vector2).is_equal_approx(Vector2(90, 280))).is_true()
	assert_bool((a.lantern as Vector2).is_equal_approx(Vector2(95, 40))).is_true()


func test_parse_art_scale_is_the_painting_contract_not_the_file() -> void:
	var d := _fixture()
	assert_float(d.png[0].px_per_cell).is_equal(999.0)  # the fixture carries a decoy
	var a := Lighthouse3D.parse_art(d)
	assert_float(a.px_per_cell).is_equal(float(BuildingArt.PX_PER_CELL))
	assert_float(Lighthouse3D.art().px_per_cell).is_equal(float(BuildingArt.PX_PER_CELL))


## push_error in a debug run is a SCRIPT ERROR that scripts/test.sh turns into exit 3 (see
## ui_context_test), so the wrong-schema path is not called: the guard is pinned in the source.
func test_parse_art_refuses_another_schema_with_an_error_naming_file_and_schema() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/board/lighthouse_3d.gd")
	var i := src.find("static func parse_art")
	assert_int(i).is_greater(-1)
	var body := src.substr(i, 500)
	assert_bool(body.contains("!= ART_SCHEMA")).is_true()
	assert_bool(body.contains("push_error(")).is_true()
	assert_bool(body.contains("ART_META")).is_true()
	assert_int(Lighthouse3D.ART_SCHEMA).is_equal(2)
	assert_int(int(_fixture().schema_version)).is_equal(Lighthouse3D.ART_SCHEMA)


func test_lantern_apex_and_top_follow_the_art_formula_on_the_fixture() -> void:
	# look_* read the cached shipped art(); the formula is checked on the shipped numbers via
	# the fixture-independent identities: apex = lantern.y * tan(tilt), top_h from anchor.y.
	var a := Lighthouse3D.art()
	var tilt := BoardProjection.DEFAULT_TILT
	var t := deg_to_rad(tilt)
	var lamp_h: float = (a.anchor.y - a.lantern.y) / float(BuildingArt.PX_PER_CELL)
	var plinth := LighthouseBuilder.PLINTH_H * 2.0
	var lp := Lighthouse3D.look_lantern_point(LighthouseLook.PAINTED, tilt)
	assert_float(lp.y).is_equal_approx(plinth + lamp_h / sin(t), EPS)
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, tilt)).is_equal_approx(
		lp.y * tan(t), EPS)
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, tilt)).is_equal_approx(
		2.8414, 0.001)
	assert_float(Lighthouse3D.look_top_h(LighthouseLook.PAINTED, tilt)).is_equal_approx(
		plinth + (a.anchor.y / float(BuildingArt.PX_PER_CELL)) / sin(t), EPS)
	# another tilt moves the apex: the formula takes the tilt, it is not a constant
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, 30.0)).is_not_equal(
		Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, 45.0))


func test_the_shipped_sprite_json_is_brushworks_unchanged_export() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SHIPPED))
	assert_bool(d.has("placeholder")).is_false()
	assert_int(int(d.schema_version)).is_equal(2)
	assert_str(str(d.kind)).is_equal("brushwork-sprite")
	assert_bool(d.has("px_per_cell")).is_false()
	var a := Lighthouse3D.parse_art(d)
	assert_bool((a.canvas as Vector2).is_equal_approx(Vector2(334, 396))).is_true()
	assert_bool((a.anchor as Vector2).is_equal_approx(Vector2(164, 394))).is_true()
	assert_bool((a.lantern as Vector2).is_equal_approx(Vector2(164, 84))).is_true()


func test_body_and_glow_pngs_are_the_canvas_size() -> void:
	var canvas: Vector2 = Lighthouse3D.art().canvas
	for path in [Lighthouse3D.ART_BODY, Lighthouse3D.ART_GLOW]:
		var tex := ResourceLoader.load(path, "Texture2D") as Texture2D
		assert_object(tex).is_not_null()
		assert_bool(Vector2(tex.get_size()).is_equal_approx(canvas)).override_failure_message(
			"%s is %s, canvas %s" % [path, tex.get_size(), canvas]).is_true()
	var m := Lighthouse3D.pick_mask()
	assert_object(m).is_not_null()
	assert_bool(Vector2(m.get_size()).is_equal_approx(canvas)).is_true()


## LT-248: with a ground-height callable the apex is the lamp projected to the ground height
## under it: s = (lamp - h) x tan(tilt), h read at centre - (0, s) (the flat value first).
func test_apex_north_with_ground_is_the_lamp_height_above_the_ground_times_tan_tilt() -> void:
	var tilt := BoardProjection.DEFAULT_TILT
	var lamp_y := Lighthouse3D.look_lantern_point(LighthouseLook.PAINTED, tilt).y
	var t := tan(deg_to_rad(tilt))
	var centre := Vector2(10.0, 12.0)
	var asked: Array[Vector2] = []
	var ground := func(p: Vector2) -> float:
		asked.append(p)
		return 0.62
	var s := Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, tilt, ground, centre)
	assert_float(s).is_equal_approx((lamp_y - 0.62) * t, EPS)
	assert_float(s).is_less(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, tilt))
	# the first height is read under the flat apex, from the given centre
	assert_vector(asked[0]).is_equal_approx(centre + Vector2(0.0, -lamp_y * t), Vector2(EPS, EPS))
	# a constant ground is settled by the second read: no further refits
	assert_int(asked.size()).is_equal(2)


## LT-248: a ground that moves s onto another terrace is refitted (the second height wins).
func test_apex_north_refits_when_the_landing_cell_changes_height() -> void:
	var tilt := 45.0  # tan = 1, so s = lamp - h
	var lamp_y := Lighthouse3D.look_lantern_point(LighthouseLook.PAINTED, tilt).y
	var centre := Vector2.ZERO
	var s0 := lamp_y
	# a low terrace (0.3) far from the tower, a high one (0.6) from 0.1 short of the flat apex on
	var ground := func(p: Vector2) -> float:
		return 0.3 if -p.y > s0 - 0.1 else 0.6
	var s := Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, tilt, ground, centre)
	assert_float(s).is_equal_approx(lamp_y - 0.6, 1e-3)


## LT-248: the instance form takes the lighthouse's own (x, z) as the centre.
func test_instance_apex_north_cells_reads_the_ground_at_the_lighthouses_own_cell() -> void:
	var lh: Lighthouse3D = auto_free(Lighthouse3D.new())
	lh.look = LighthouseLook.PAINTED
	lh.position = Vector3(26.0, 0.0, 9.0)
	var asked: Array[Vector2] = []
	var ground := func(p: Vector2) -> float:
		asked.append(p)
		return 0.0
	lh.apex_north_cells(ground)
	assert_float(asked[0].x).is_equal_approx(26.0, EPS)
	assert_float(asked[0].y).is_less(9.0)
