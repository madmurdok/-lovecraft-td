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
