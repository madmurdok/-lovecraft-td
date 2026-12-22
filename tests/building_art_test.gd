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


func test_the_shipped_post_has_the_men_with_a_glow_layer_and_no_lantern() -> void:
	var shipped := BuildingArt.new()
	assert_object(shipped.card("post_lantern")).is_null()
	var man := shipped.card(BuildingArt.KEY_POST_MAN)
	assert_object(man).is_not_null()
	assert_object(man.glow).is_not_null()


# --- LT-251: the glow point (a post man's hand lantern) ------------------------------------------------

func test_alpha_centroid_is_the_alpha_weighted_centre_at_pixel_centres() -> void:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.set_pixel(2, 3, Color(1, 1, 1, 1.0))
	img.set_pixel(6, 3, Color(1, 1, 1, 0.2))  # unequal alphas: an unweighted centre would be x 4.5
	var a := img.get_pixel(6, 3).a  # as stored (RGBA8)
	var x := (2.5 * 1.0 + 6.5 * a) / (1.0 + a)
	assert_vector(BuildingArt.alpha_centroid(img)).is_equal_approx(Vector2(x, 3.5), Vector2(0.01, 0.01))


func test_alpha_centroid_of_nothing_is_no_glow() -> void:
	assert_vector(BuildingArt.alpha_centroid(null)).is_equal(BuildingArt.NO_GLOW)
	assert_vector(BuildingArt.alpha_centroid(Image.new())).is_equal(BuildingArt.NO_GLOW)
	var clear := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	assert_vector(BuildingArt.alpha_centroid(clear)).is_equal(BuildingArt.NO_GLOW)


func test_a_card_without_a_glow_layer_or_with_a_clear_one_has_no_glow_point() -> void:
	var man := _art.card(BuildingArt.KEY_POST_MAN)
	assert_object(man.glow).is_null()
	assert_vector(man.glow_point()).is_equal(BuildingArt.NO_GLOW)
	var c := BuildingArt.Card.new()
	c.glow = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGBA8))
	assert_vector(c.glow_point()).is_equal(BuildingArt.NO_GLOW)


func test_the_shipped_post_mans_glow_point_lies_inside_his_canvas() -> void:
	var man := BuildingArt.new().card(BuildingArt.KEY_POST_MAN)
	var p := man.glow_point()
	assert_vector(p).is_not_equal(BuildingArt.NO_GLOW)
	assert_bool(Rect2(Vector2.ZERO, man.size).has_point(p)).is_true()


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


# --- export-like: only the import ships, not the raw PNG (LT-213/S14) -----------------------------

const EXPORT_DIR := "res://tests/fixtures/_export_like_tmp"


func after_test() -> void:
	var d := EXPORT_DIR.path_join("alpha_probe")
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	DirAccess.remove_absolute(d)
	DirAccess.remove_absolute(EXPORT_DIR)


## Builds, under res://, a card dir like an exported pck holds it: sprite.json and
## alpha_probe.png.import (which points at the .ctex in .godot/imported) but NO raw PNG.
func _export_like_dir() -> String:
	var src := DIR.path_join("alpha_probe")
	var dst := EXPORT_DIR.path_join("alpha_probe")
	assert_int(DirAccess.make_dir_recursive_absolute(dst)).is_equal(OK)
	for f in ["sprite.json", "alpha_probe.png.import"]:
		assert_int(DirAccess.copy_absolute(src.path_join(f), dst.path_join(f))).is_equal(OK)
	assert_bool(FileAccess.file_exists(dst.path_join("alpha_probe.png"))).is_false()
	return EXPORT_DIR


func test_art_loads_from_the_import_when_the_raw_png_is_absent() -> void:
	var art := BuildingArt.new(_export_like_dir())
	var c := art.card("alpha_probe")
	assert_object(c).override_failure_message("card must load from the import alone").is_not_null()
	assert_vector(c.size).is_equal(Vector2(4, 4))
	assert_object(c.texture).is_not_null()


func test_the_mask_from_the_import_matches_the_raw_fixture_mask() -> void:
	var c := BuildingArt.new(_export_like_dir()).card("alpha_probe")
	var ref := _art.card("alpha_probe")  # same fixture through the normal dir
	assert_object(c).is_not_null()
	for y in 4:
		for x in 4:
			var p := Vector2(x + 0.5, y + 0.5)
			assert_bool(c.opaque_at(p)).override_failure_message("pixel %s" % p) \
				.is_equal(ref.opaque_at(p))
	# columns of alpha 1.0, 0.3, 0.2, 0.0: only the first two are from PICK_ALPHA (0.25) up
	assert_bool(c.opaque_at(Vector2(1.5, 1.5))).is_true()
	assert_bool(c.opaque_at(Vector2(2.5, 1.5))).is_false()


# --- LT-249 §3 items 1-2: the `aim` block and its layer --------------------------------------------

const AIM_DIR := "res://tests/fixtures/aim_buildings"
const AIM_GOOD := {"pivot": [76, 80]}


## GOOD plus a 52 px level barrel from pivot (76, 80) to the muzzle, and `aim` = AIM_GOOD with
## `over` applied (a null value erases the key; `muzzle` null drops the muzzle).
func _aim_meta(aim_over := {}, muzzle: Variant = [128, 80]) -> Dictionary:
	var a := AIM_GOOD.duplicate(true)
	for k: String in aim_over:
		if aim_over[k] == null:
			a.erase(k)
		else:
			a[k] = aim_over[k]
	var d := GOOD.duplicate(true)
	if muzzle != null:
		d["muzzle"] = muzzle
	d["aim"] = a
	return d


func test_a_complete_aim_block_is_accepted() -> void:
	assert_str(BuildingArt.meta_error(_aim_meta())).is_empty()
	var full := {"elevation": [5, 30], "rest": 20, "over": true, "arc": [-60, 60]}
	assert_str(BuildingArt.meta_error(_aim_meta(full))).is_empty()
	assert_str(BuildingArt.meta_error(_aim_meta({"rest": 12.5}))).is_empty()
	assert_str(BuildingArt.meta_error(_aim_meta({"elevation": [-45, 60]}))).is_empty()
	assert_str(BuildingArt.meta_error(_aim_meta({"elevation": [-15, -15]}))).is_empty()


func test_each_aim_fault_is_rejected_with_its_own_message() -> void:
	var cases := [
		[_aim_meta({"pivot": null}), "aim.pivot"],
		[_aim_meta({"pivot": [76]}), "aim.pivot"],
		[_aim_meta({"pivot": "x"}), "aim.pivot"],
		[_aim_meta({}, null), "aim without a muzzle"],
		[_aim_meta({}, [86, 80]), "px long"],  # 10 px: under the 16..96 contract
		[_aim_meta({}, [190, 80]), "px long"],  # 114 px: over the 96
		[_aim_meta({}, [128, 120]), "off level"],  # 37 deg off level
		[_aim_meta({}, [24, 80]), "off level"],  # points left
		[_aim_meta({"elevation": [30, 10]}), "aim.elevation"],
		[_aim_meta({"elevation": [-50, 10]}), "aim.elevation"],
		[_aim_meta({"elevation": [0, 70]}), "aim.elevation"],
		[_aim_meta({"elevation": "x"}), "aim.elevation"],
		[_aim_meta({"elevation": [1]}), "aim.elevation"],
		[_aim_meta({"rest": "up"}), "aim.rest"],
		[_aim_meta({"over": 1}), "aim.over"],
		[_aim_meta({"arc": [1]}), "aim.arc"],
	]
	var seen := {}
	for c: Array in cases:
		var err := BuildingArt.meta_error(c[0])
		assert_str(err).override_failure_message("%s" % [c[1]]).contains(c[1])
		seen[err] = true
	assert_int(seen.size()).is_greater(8)  # the messages differ, not one generic text
	var not_object := GOOD.duplicate(true)
	not_object["muzzle"] = [128, 80]
	not_object["aim"] = 5
	assert_str(BuildingArt.meta_error(not_object)).contains("aim is not an object")


func test_a_card_with_aim_and_its_png_has_an_aim_layer_with_its_fields_in_radians() -> void:
	var art := BuildingArt.new(AIM_DIR)
	var c := art.card("aim_plain")
	assert_bool(c.has_aim()).is_true()
	assert_object(c.aim).is_not_null()
	assert_object(c.aim_glow).is_null()  # -aim-glow.png is optional
	assert_vector(c.pivot).is_equal(Vector2(76, 80))
	assert_vector(c.barrel()).is_equal(Vector2(52, 0))
	assert_float(c.aim_rest).is_equal(0.0)
	assert_bool(c.aim_over).is_false()
	assert_bool(c.has_arc()).is_false()
	var g := art.card("aim_glow")
	assert_object(g.aim_glow).is_not_null()
	assert_float(g.aim_rest).is_equal_approx(deg_to_rad(30.0), 0.0001)
	assert_bool(g.aim_over).is_true()
	assert_vector(g.aim_elevation).is_equal_approx(Vector2(deg_to_rad(10.0), deg_to_rad(40.0)),
		Vector2(0.0001, 0.0001))
	assert_bool(g.has_arc()).is_true()
	assert_vector(g.aim_arc).is_equal_approx(Vector2(deg_to_rad(-45.0), deg_to_rad(45.0)),
		Vector2(0.0001, 0.0001))


func test_an_aim_png_without_an_aim_block_is_not_loaded() -> void:
	var c := BuildingArt.new(AIM_DIR).card("aim_unused")
	assert_object(c).is_not_null()
	assert_bool(c.has_aim()).is_false()
	assert_object(c.aim).is_null()


func test_an_aim_block_without_its_png_gives_no_card_and_an_error() -> void:
	var art := BuildingArt.new(AIM_DIR)
	var r := {"c": "unset"}
	await assert_error(func() -> void: r["c"] = art.card("aim_missing")) \
		.is_push_error("BuildingArt res://tests/fixtures/aim_buildings/aim_missing: "
			+ "aim without a readable aim_missing-aim.png")
	assert_object(r["c"]).is_null()


func test_an_aim_png_of_the_wrong_size_gives_no_card_and_an_error() -> void:
	var art := BuildingArt.new(AIM_DIR)
	var r := {"c": "unset"}
	await assert_error(func() -> void: r["c"] = art.card("aim_badsize")) \
		.is_push_error("BuildingArt res://tests/fixtures/aim_buildings/aim_badsize/sprite.json: "
			+ "aim_badsize-aim.png is 64x64, sprite.json canvas is 160x224")
	assert_object(r["c"]).is_null()


func test_an_aim_glow_png_of_the_wrong_size_gives_no_card_and_an_error() -> void:
	var art := BuildingArt.new(AIM_DIR)
	var r := {"c": "unset"}
	await assert_error(func() -> void: r["c"] = art.card("aim_badglow")) \
		.is_push_error("BuildingArt res://tests/fixtures/aim_buildings/aim_badglow/sprite.json: "
			+ "aim_badglow-aim-glow.png is 64x64, sprite.json canvas is 160x224")
	assert_object(r["c"]).is_null()


# --- LT-260 option B: the per-card atlas (pack_card) --------------------------------------

const AW := 20
const AH := 30


## A w x h image whose pixel (x, y) is unique (r from x, g from y, b from `seed`), alpha 0.5.
func _layer(seed_v: float) -> Image:
	var img := Image.create(AW, AH, false, Image.FORMAT_RGBA8)
	for y in AH:
		for x in AW:
			img.set_pixel(x, y, Color(x / 32.0, y / 32.0, seed_v, 0.5))
	return img


func _packed(glow: bool, aim: bool, aim_glow: bool) -> BuildingArt.Card:
	var c := BuildingArt.Card.new()
	BuildingArt.pack_card(c, _layer(0.1), _layer(0.3) if glow else null,
		_layer(0.5) if aim else null, _layer(0.7) if aim_glow else null)
	return c


func _same_pixels(a: Image, b: Image) -> bool:
	if a.get_size() != b.get_size():
		return false
	for y in a.get_height():
		for x in a.get_width():
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				return false
	return true


func _region_image(tex: Texture2D) -> Image:
	var at := tex as AtlasTexture
	return at.atlas.get_image().get_region(Rect2i(at.region))


func test_a_packed_cards_layers_are_regions_of_one_atlas_with_their_own_pixels() -> void:
	var c := _packed(true, true, true)
	assert_object(c.atlas).is_not_null()
	var seeds := [0.1, 0.3, 0.5, 0.7]
	var texs: Array[Texture2D] = [c.texture, c.glow, c.aim, c.aim_glow]
	for i in 4:
		var at := texs[i] as AtlasTexture
		assert_object(at).is_not_null()
		assert_object(at.atlas).is_same(c.atlas)
		assert_vector(at.region.size).is_equal(Vector2(AW, AH))
		assert_bool(_same_pixels(_region_image(at), _layer(seeds[i]))).is_true()


func test_a_missing_layer_stays_null_and_the_body_alone_still_packs() -> void:
	var c := _packed(false, false, false)
	assert_object(c.glow).is_null()
	assert_object(c.aim).is_null()
	assert_object(c.aim_glow).is_null()
	assert_object((c.texture as AtlasTexture).atlas).is_same(c.atlas)
	var d := _packed(true, false, true)
	assert_object(d.aim).is_null()
	assert_object(d.glow).is_not_null()
	assert_object(d.aim_glow).is_not_null()


func test_the_atlas_pads_each_region_with_its_nearest_edge_pixel() -> void:
	var c := _packed(true, false, false)
	var atlas := c.atlas.get_image()
	var p := BuildingArt.ATLAS_PAD
	for tex: Texture2D in [c.texture, c.glow]:
		var r := Rect2i((tex as AtlasTexture).region)
		assert_int(r.position.x % p).is_equal(0)
		assert_int(r.position.y % p).is_equal(0)
		var src := _region_image(tex)
		# four edges and the four corners of the pad band
		for d in [1, p]:
			assert_bool(atlas.get_pixel(r.position.x - d, r.position.y + 7) == src.get_pixel(0, 7)).is_true()
			assert_bool(atlas.get_pixel(r.end.x - 1 + d, r.position.y + 7) == src.get_pixel(AW - 1, 7)).is_true()
			assert_bool(atlas.get_pixel(r.position.x + 5, r.position.y - d) == src.get_pixel(5, 0)).is_true()
			assert_bool(atlas.get_pixel(r.position.x + 5, r.end.y - 1 + d) == src.get_pixel(5, AH - 1)).is_true()
			assert_bool(atlas.get_pixel(r.position.x - d, r.position.y - d) == src.get_pixel(0, 0)).is_true()
			assert_bool(atlas.get_pixel(r.end.x - 1 + d, r.end.y - 1 + d) == src.get_pixel(AW - 1, AH - 1)).is_true()
	assert_int(atlas.get_width() % BuildingArt.ATLAS_CELL).is_equal(0)
	assert_int(atlas.get_height() % BuildingArt.ATLAS_CELL).is_equal(0)


func test_the_atlas_is_mipmapped() -> void:
	var c := _packed(true, false, false)
	assert_bool(c.atlas.get_image().has_mipmaps()).is_true()


func test_white_is_opaque_white_and_dot_is_a_disc_of_the_same_atlas() -> void:
	var c := _packed(true, false, false)
	assert_object((c.white as AtlasTexture).atlas).is_same(c.atlas)
	assert_object((c.dot as AtlasTexture).atlas).is_same(c.atlas)
	var w := _region_image(c.white)
	for q in [Vector2i(0, 0), Vector2i(w.get_width() - 1, w.get_height() - 1), Vector2i(5, 9)]:
		assert_bool(w.get_pixelv(q) == Color.WHITE).is_true()
	var d := _region_image(c.dot)
	var mid := d.get_width() / 2
	assert_float(d.get_pixel(mid, mid).a).is_equal(1.0)
	assert_float(d.get_pixel(0, 0).a).is_equal(0.0)
	assert_float(d.get_pixel(d.get_width() - 1, 0).a).is_equal(0.0)
	assert_bool(d.get_pixel(mid, mid) == Color.WHITE).is_true()


func test_the_default_catalogue_packs_and_enemies_and_rooms_do_not() -> void:
	var c := _art.card("rifleman")
	assert_bool(_art.pack).is_true()
	assert_object(c.atlas).is_not_null()
	assert_object(c.white).is_not_null()
	assert_object(c.dot).is_not_null()
	for lone in [BuildingArt.enemies(), BuildingArt.rooms()]:
		assert_bool(lone.pack).is_false()
	var plain := BuildingArt.new(DIR, false)
	var q := plain.card("rifleman")
	assert_object(q.atlas).is_null()
	assert_object(q.white).is_null()
	assert_object(q.dot).is_null()
	assert_bool(q.texture is AtlasTexture).is_false()
	assert_bool(q.glow is AtlasTexture).is_false()


func test_packing_does_not_change_size_foot_mask_or_glow_point() -> void:
	var a := _art.card("rifleman")
	var b := BuildingArt.new(DIR, false).card("rifleman")
	assert_vector(a.size).is_equal(b.size)
	assert_vector(a.foot).is_equal(b.foot)
	assert_vector(a.glow_point()).is_equal(b.glow_point())
	assert_bool(a.mask.get_size() == b.mask.get_size()).is_true()
	for q in [Vector2(10, 10), Vector2(150, 100), Vector2(160, 50)]:
		assert_bool(a.opaque_at(q)).is_equal(b.opaque_at(q))
