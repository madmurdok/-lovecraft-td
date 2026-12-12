class_name BuildingArtTest
extends GdUnitTestSuite
## LT-213 §6 items 7 and 9 (+ the pick mask of S10): BuildingArt on the tiny fixtures of
## tests/fixtures/buildings (no game, no shipped art): sprite.json validation, the canvas ==
## PNG size check, the level-3 branch key fallback and the card's opaque-pixel mask.

const DIR := "res://tests/fixtures/buildings"
const GOOD := {"px_per_cell": 160, "canvas": [4, 4], "anchor": [2, 4]}

var _art: BuildingArt


func before_test() -> void:
	_art = BuildingArt.new(DIR)


func _meta(over := {}) -> Dictionary:
	var d := GOOD.duplicate(true)
	for k: String in over:
		if over[k] == null:
			d.erase(k)
		else:
			d[k] = over[k]
	return d


func _tower(id: String, level := 0, branch := "") -> TowerRecord:
	var t := TowerRecord.new()
	t.def = TowerDef.new()
	t.def.id = id
	t.level = level
	t.branch = branch
	return t


# --- 7. sprite.json validation -----------------------------------------------------------------

func test_a_complete_sprite_json_is_accepted() -> void:
	assert_str(BuildingArt.meta_error(_meta())).is_empty()
	assert_str(BuildingArt.meta_error(_meta({"muzzle": [1, 2]}))).is_empty()


func test_a_sprite_json_without_anchor_or_canvas_is_an_error() -> void:
	assert_str(BuildingArt.meta_error(_meta({"anchor": null}))).contains("anchor")
	assert_str(BuildingArt.meta_error(_meta({"canvas": null}))).contains("canvas")
	assert_str(BuildingArt.meta_error([1, 2])).is_not_empty()


func test_a_wrong_px_per_cell_is_an_error() -> void:
	assert_str(BuildingArt.meta_error(_meta({"px_per_cell": 128}))).contains("px_per_cell")
	assert_str(BuildingArt.meta_error(_meta({"px_per_cell": null}))).contains("px_per_cell")


func test_a_canvas_that_is_not_whole_positive_numbers_is_an_error() -> void:
	for bad: Variant in [[160.5, 224], [0, 224], [160], "160x224"]:
		assert_str(BuildingArt.meta_error(_meta({"canvas": bad}))).override_failure_message(
			"canvas %s" % [bad]).contains("canvas")


func test_canvas_error_compares_the_png_size_with_the_canvas() -> void:
	assert_str(BuildingArt.canvas_error(_meta(), Vector2i(4, 4))).is_empty()
	assert_str(BuildingArt.canvas_error(_meta(), Vector2i(4, 5))).is_not_empty()
	assert_str(BuildingArt.canvas_error(_meta(), Vector2i(5, 4))).is_not_empty()


func test_a_body_png_that_is_not_the_canvas_gives_no_card_and_an_error() -> void:
	var r := {"c": "unset"}
	await assert_error(func() -> void: r["c"] = _art.card("bad_canvas")) \
		.is_push_error("BuildingArt res://tests/fixtures/buildings/bad_canvas/sprite.json: "
			+ "bad_canvas.png is 4x4, sprite.json canvas is 100x100")
	assert_object(r["c"]).is_null()


func test_a_glow_png_that_is_not_the_canvas_gives_no_card_and_an_error() -> void:
	var r := {"c": "unset"}
	await assert_error(func() -> void: r["c"] = _art.card("bad_glow")) \
		.is_push_error("BuildingArt res://tests/fixtures/buildings/bad_glow/sprite.json: "
			+ "bad_glow-glow.png is 2x2, sprite.json canvas is 4x4")
	assert_object(r["c"]).is_null()


func test_a_key_without_a_sprite_json_has_no_card_and_no_error() -> void:
	assert_object(_art.card("harpooner")).is_null()  # no push_error: a missing key is the fallback
	assert_object(BuildingArt.new("res://tests/no_building_art").card("rifleman")).is_null()


func test_a_good_fixture_loads_with_its_anchors() -> void:
	var c := _art.card("rifleman")
	assert_object(c).is_not_null()
	assert_vector(c.size).is_equal(Vector2(320, 224))
	assert_vector(c.foot).is_equal(Vector2(160, 216))
	assert_vector(c.muzzle).is_equal(Vector2(190, 80))
	assert_bool(c.has_muzzle()).is_true()
	assert_object(c.glow).is_not_null()
	assert_bool(_art.card("barricade").has_muzzle()).is_false()


# --- pick mask: opaque pixels only (S10) ---------------------------------------------------------------

func test_the_mask_is_the_pixels_with_alpha_from_a_quarter() -> void:
	var c := _art.card("alpha_probe")  # columns of alpha 1.0, 0.3, 0.2, 0.0
	assert_bool(c.opaque_at(Vector2(0.5, 1.5))).is_true()
	assert_bool(c.opaque_at(Vector2(1.5, 1.5))).is_true()
	assert_bool(c.opaque_at(Vector2(2.5, 1.5))).is_false()
	assert_bool(c.opaque_at(Vector2(3.5, 1.5))).is_false()


func test_a_point_outside_the_canvas_is_not_opaque() -> void:
	var c := _art.card("alpha_probe")
	for q: Vector2 in [Vector2(-0.5, 1), Vector2(1, -0.5), Vector2(4, 1), Vector2(1, 4)]:
		assert_bool(c.opaque_at(q)).override_failure_message("%s" % q).is_false()


func test_card_hit_maps_a_board_point_through_the_rect_to_an_art_pixel() -> void:
	var c := _art.card("alpha_probe")
	var r := Rect2(Vector2(100, 50), Vector2(40, 40))  # 10 board px per art px
	assert_bool(EntityLayer.card_hit(c, r, Vector2(105, 60))).is_true()  # art (0.5, 1)
	assert_bool(EntityLayer.card_hit(c, r, Vector2(115, 60))).is_true()  # art (1.5, 1)
	assert_bool(EntityLayer.card_hit(c, r, Vector2(125, 60))).is_false()  # art (2.5, 1), alpha 0.2
	assert_bool(EntityLayer.card_hit(c, r, Vector2(135, 60))).is_false()  # art (3.5, 1)
	assert_bool(EntityLayer.card_hit(c, r, Vector2(95, 60))).is_false()  # outside the rect


# --- 9. the level-3 branch keys ----------------------------------------------------------------------------

func test_a_branch_tower_uses_its_l3_art_when_it_exists() -> void:
	assert_str(_art.key_of(_tower("rifleman", 2, "a"))).is_equal("rifleman-l3a")
	assert_vector(_art.tower_card(_tower("rifleman", 2, "a")).muzzle).is_equal(Vector2(200, 50))


func test_a_branch_tower_without_its_l3_art_falls_back_to_the_base_art() -> void:
	# the fixtures hold rifleman-l3a only: branch b has no art
	assert_str(_art.key_of(_tower("rifleman", 2, "b"))).is_equal("rifleman")
	assert_vector(_art.tower_card(_tower("rifleman", 2, "b")).muzzle).is_equal(Vector2(190, 80))


func test_a_tower_below_level_3_uses_the_base_art() -> void:
	for level in [0, 1]:
		assert_str(_art.key_of(_tower("rifleman", level))).is_equal("rifleman")


func test_the_key_is_stable_across_calls_and_empty_without_a_def() -> void:
	var t := _tower("rifleman", 2, "a")
	assert_str(_art.key_of(t)).is_equal(_art.key_of(t))
	assert_str(_art.key_of(TowerRecord.new())).is_empty()
	assert_str(_art.key_of(null)).is_empty()
	assert_object(_art.tower_card(TowerRecord.new())).is_null()
