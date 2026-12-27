class_name EnemyCardTest
extends GdUnitTestSuite
## LT-154 (docs/design/LT-155-enemy-sprites.md §2-§5, §7 and the owner decisions of 2026-12-17):
## an enemy kind with a sprite card (assets/enemies/<key>/sprite.json) draws it in b2 instead of
## the circle, with the marks over it; a kind without a card draws as before. Fixture cards in
## tests/fixtures/enemies (dark 26/255 bodies): cultist 32x64 (centre 16,40, glow), night_gaunt
## 48x48 (flyer, glow), shoggoth 400x300 (a big card), no_center, bad_center. Headless drawing
## renders no pixels, so a spy layer logs what a real draw pass asks for (the card layers, the
## marks, the flyer shadow, in call order) and the red blend is computed from the logged alpha
## and the fixture's pixels. Frame-driven: run 5x.

const ART_DIR := "res://tests/fixtures/enemies"
const NO_ART_DIR := "res://tests/fixtures/no_enemy_art"
const LOOKS := "res://tests/fixtures/looks/variant_looks.json"
const BODY := 26.0 / 255.0  ## the fixtures' grey body


## Logs the card layers, the marks, the flyer shadows and the call order of a real draw pass.
class SpyLayer:
	extends EntityLayer
	var layers: Array[Dictionary] = []  ## id (-1 a town walker), foot, body, glow, mad
	var marks: Array[Dictionary] = []
	var shadows: Array[Dictionary] = []
	var order: Array[String] = []
	var dip_override := -1.0  ## >= 0 replaces the flicker dip of every enemy
	var _cur := 0

	func _enemy_dip(e: EnemyRecord) -> float:
		return dip_override if dip_override >= 0.0 else super(e)

	func _draw_enemy(e: EnemyRecord, p: Vector2) -> void:
		_cur = e.id
		super(e, p)

	func _draw_walker(w: TownWalkerRecord, p: Vector2) -> void:
		_cur = -1
		super(w, p)

	func _draw_enemy_card_layers(c: BuildingArt.Card, foot: Vector2, body: Color,
			glow: Color, mad := 0.0) -> Rect2:
		layers.append({"id": _cur, "foot": foot, "body": body, "glow": glow, "mad": mad,
			"flip": _fig_flip})
		order.append("L%d" % _cur)
		return super(c, foot, body, glow, mad)

	func _draw_enemy_marks(e: EnemyRecord, centre: Vector2, r: float, ring: bool,
			color: Color, dip: float, bleed_at: Vector2, bleed_cells: float, bar: Rect2) -> void:
		marks.append({"id": e.id, "centre": centre, "r": r, "ring": ring, "color": color,
			"dip": dip, "bleed_at": bleed_at, "bleed_cells": bleed_cells, "bar": bar})
		order.append("M%d" % e.id)
		super(e, centre, r, ring, color, dip, bleed_at, bleed_cells, bar)

	func _draw_flyer_shadow(ci: CanvasItem, p: Vector2, alpha: float) -> void:
		shadows.append({"p": p, "alpha": alpha})
		super(ci, p, alpha)

	func _draw() -> void:
		layers.clear()
		marks.clear()
		order.clear()
		super()

	func draw_ground(ci: CanvasItem) -> void:
		shadows.clear()
		super(ci)

	func layers_of(id: int) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for l in layers:
			if l["id"] == id:
				out.append(l)
		return out

	func mark_of(id: int) -> Dictionary:
		for m in marks:
			if m["id"] == id:
				return m
		return {}


## A Board over the running game's view whose entity layer is the spy.
class SpyBoard:
	extends Board
	var spy := SpyLayer.new()

	func _init(v: BoardView) -> void:
		view = v
		camera = BoardCamera.new(view)
		entity_layer = spy


var _vp: SubViewport
var _game: Game
var _config: GameConfig
var _art: BuildingArt


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_config = r.config
	_game = GameFixture.make_game(_vp, r.config, 7)
	await get_tree().process_frame
	_game.sanity_fx.set_process(false)  # the tests set the madness grade and the night themselves
	_game.lighting.set_process(false)
	_game.sanity_fx.madness = 0.0
	_game.sanity_fx.flicker = 0.0
	_art = BuildingArt.new(ART_DIR)
	_game.board.entity_layer.enemy_art = _art


func after_test() -> void:
	LookCatalog.use(null)
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _enemy(def_id: String, cells := 2.0) -> int:
	var id := _game.sim.spawn_enemy(def_id, false)
	var e := _game.sim.enemy_by_id(id)
	e.distance = roundi(cells * SimTime.UNITS_PER_CELL)
	e.prev_distance = e.distance
	return id


## A Board with the spy layer over this game (enemy cards from `art`), drawn for a few frames.
func _spy_board(art: BuildingArt = _art, dip := -1.0) -> SpyBoard:
	GameFixture.sync(_game)
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.enemy_art = art
	b.spy.dip_override = dip
	await get_tree().process_frame
	b.queue_redraw()
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	return b


func _look_radius(def_id: String) -> float:
	var look := LookCatalog.enemy_row(LookCatalog.enemy_look_of(_config.enemies[def_id]))
	return look["radius"]


# --- the catalogue: loading, centre, broken cards -------------------------------------------------------

func test_the_enemy_catalogue_is_one_cached_instance_apart_from_the_building_one() -> void:
	assert_object(BuildingArt.enemies()).is_same(BuildingArt.enemies())
	assert_object(BuildingArt.enemies()).is_not_same(BuildingArt.shared())
	assert_str(BuildingArt.enemies().dir).is_equal(BuildingArt.ENEMY_DIR)
	assert_str(BuildingArt.ENEMY_DIR).is_equal("res://assets/enemies")


func test_center_is_read_from_sprite_json_and_defaults_to_the_canvas_centre() -> void:
	var c := _art.card("cultist")
	assert_object(c).is_not_null()
	assert_vector(c.size).is_equal(Vector2(32, 64))
	assert_vector(c.foot).is_equal(Vector2(16, 62))
	assert_vector(c.center).is_equal(Vector2(16, 40))
	assert_object(c.glow).is_not_null()
	var d := _art.card("no_center")
	assert_object(d).is_not_null()
	assert_vector(d.center).is_equal(d.size / 2.0)


func test_a_center_that_is_not_a_point_is_an_error_and_gives_no_card() -> void:
	var meta := {"px_per_cell": 160, "canvas": [16, 16], "anchor": [8, 16]}
	assert_str(BuildingArt.meta_error(meta)).is_empty()
	for good: Variant in [[1, 2], [0.5, 3.5]]:
		meta["center"] = good
		assert_str(BuildingArt.meta_error(meta)).is_empty()
	for bad: Variant in ["middle", [1], [1, 2, 3], ["a", "b"], 5]:
		meta["center"] = bad
		assert_str(BuildingArt.meta_error(meta)).override_failure_message("center %s" % [bad]) \
			.is_equal("center is not [x, y]")
	var r := {"c": "unset"}
	await assert_error(func() -> void: r["c"] = _art.card("bad_center")) \
		.is_push_error("BuildingArt %s/bad_center/sprite.json: center is not [x, y]" % ART_DIR)
	assert_object(r["c"]).is_null()


func test_a_kind_without_a_card_folder_has_no_card_and_no_error() -> void:
	assert_object(_art.card("hybrid")).is_null()
	assert_object(BuildingArt.new(NO_ART_DIR).card("cultist")).is_null()


func test_the_shipped_man_size_cards_load_with_their_contract_numbers() -> void:
	for key: String in ["cultist", "deep_one"]:
		var c := BuildingArt.enemies().card(key)
		assert_object(c).override_failure_message("no card: " + key).is_not_null()
		assert_vector(c.size).is_equal(Vector2(100, 148))
		assert_vector(c.foot).is_equal(Vector2(50, 146))
		assert_vector(c.center).is_equal(Vector2(50, 76))
		assert_bool(c.placeholder).is_false()
	# The cultist's face hides in the hood: no glow layer. The Deep One's eye glows.
	assert_object(BuildingArt.enemies().card("cultist").glow).is_null()
	assert_object(BuildingArt.enemies().card("deep_one").glow).is_not_null()


func test_the_shipped_big_flying_and_boss_cards_load_with_their_contract_numbers() -> void:
	var expected := {  # size, foot, has a glow layer
		"hybrid": [Vector2(124, 172), Vector2(62, 170), false],
		"night_gaunt": [Vector2(196, 164), Vector2(98, 162), true],
		"shoggoth": [Vector2(244, 138), Vector2(122, 136), true],
	}
	for key: String in expected:
		var c := BuildingArt.enemies().card(key)
		assert_object(c).override_failure_message("no card: " + key).is_not_null()
		assert_vector(c.size).is_equal(expected[key][0])
		assert_vector(c.foot).is_equal(expected[key][1])
		assert_bool(c.placeholder).is_false()
		assert_bool(c.glow != null).is_equal(expected[key][2])
	# LT-155 §3: the flyer's body floats above its foot, so its centre is not the canvas centre.
	assert_float(BuildingArt.enemies().card("night_gaunt").center.y).is_less(82.0)


## LT-261 / LT-284 (LT-155 §3): a mirrored card keeps its marks on the body, and the HP bar, just
## above the canvas top, sits just above the figure.
func test_every_shipped_card_is_centred_on_its_foot_and_has_no_empty_rows_above_the_figure() -> void:
	for key: String in _config.enemies:
		var c := BuildingArt.enemies().card(key)
		if c == null:
			continue
		assert_float(c.center.x).override_failure_message(key + ": centre").is_equal(c.foot.x)
		assert_int(c.texture.get_image().get_used_rect().position.y).override_failure_message(
			key + ": empty rows above the figure").is_less_equal(4)


func test_the_silhouette_is_white_with_the_body_alpha_and_is_built_once() -> void:
	var c := _art.card("cultist")
	var s := c.silhouette()
	assert_object(s).is_not_null()
	assert_object(c.silhouette()).is_same(s)
	var img := s.get_image()
	assert_int(img.get_width()).is_equal(32)
	assert_int(img.get_height()).is_equal(64)
	var px := img.get_pixel(5, 5)
	assert_float(px.r).is_equal_approx(1.0, 0.01)
	assert_float(px.g).is_equal_approx(1.0, 0.01)
	assert_float(px.b).is_equal_approx(1.0, 0.01)
	assert_float(px.a).is_equal_approx(1.0, 0.01)
	var body := c.texture.get_image().get_pixel(5, 5)  # the body itself stays dark
	assert_float(body.r).is_equal_approx(BODY, 0.02)


# --- the card of a kind, its body centre, the pick reach --------------------------------------------------

func test_enemy_card_is_the_catalogue_card_of_the_def_id_or_null() -> void:
	var el := _game.board.entity_layer
	assert_object(el.enemy_card(_config.enemies["cultist"])).is_same(_art.card("cultist"))
	assert_object(el.enemy_card(_config.enemies["hybrid"])).is_null()
	assert_object(el.enemy_card(null)).is_null()


func test_the_body_centre_of_a_kind_without_a_card_is_the_figure_anchor() -> void:
	var el := _game.board.entity_layer
	var p := Vector2(5.5, 3.5)
	var hybrid: EnemyDef = _config.enemies["hybrid"]
	assert_vector(el.enemy_centre(hybrid, p)).is_equal(el.figure_anchor(p, false))
	assert_vector(el.enemy_centre(null, p)).is_equal(el.figure_anchor(p, false))


func test_the_body_centre_of_a_carded_kind_is_the_anchor_plus_centre_minus_foot_at_card_scale() -> void:
	var el := _game.board.entity_layer
	var view := _game.board.view
	var p := Vector2(5.5, 3.5)
	for id in ["cultist", "night_gaunt", "shoggoth"]:
		var def: EnemyDef = _config.enemies[id]
		var c := _art.card(id)
		var want := el.figure_anchor(p, def.flying) \
			+ (c.center - c.foot) * el.card_scale(c, view.figure_scale(p))
		assert_vector(el.enemy_centre(def, p)).override_failure_message(id).is_equal(want)
		assert_float(el.enemy_centre(def, p).y).is_less(el.figure_anchor(p, def.flying).y)


func test_a_flyer_card_stands_higher_than_a_walker_at_the_same_point() -> void:
	var el := _game.board.entity_layer
	var p := Vector2(5.5, 3.5)
	assert_float(el.figure_anchor(p, true).y).is_less(el.figure_anchor(p, false).y)


func test_enemy_reach_is_the_farthest_canvas_edge_from_the_centre_in_cells() -> void:
	var el := _game.board.entity_layer
	assert_float(el.enemy_reach(_config.enemies["shoggoth"])).is_equal_approx(1.25, 0.0001)
	assert_float(el.enemy_reach(_config.enemies["cultist"])).is_equal_approx(0.25, 0.0001)
	assert_float(el.enemy_reach(_config.enemies["hybrid"])).is_equal(0.0)
	assert_float(el.enemy_reach(null)).is_equal(0.0)


# --- pick ---------------------------------------------------------------------------------------------------

func _pick_setup(def_id: String) -> Array:
	var id := _enemy(def_id)
	GameFixture.sync(_game)
	var at := Vector2(10.5, 3.5)
	_game.board.last_pos[id] = at
	return [id, at]


func test_a_big_card_is_picked_out_to_its_far_edge_from_its_body_centre() -> void:
	var r := _pick_setup("shoggoth")
	var id: int = r[0]
	var at: Vector2 = r[1]
	var board := _game.board
	var o := board.view.origin()
	var k := board.view.figure_scale(at)
	var centre := o + board.entity_layer.enemy_centre(_config.enemies["shoggoth"], at)
	var reach := maxf(board.view.cells_to_px(1.25) * k, Board.PICK_FLOOR_PX)
	assert_int(board.enemy_at_screen(centre)).is_equal(id)
	assert_int(board.enemy_at_screen(centre + Vector2(reach - 2.0, 0))).is_equal(id)
	assert_int(board.enemy_at_screen(centre + Vector2(reach + 3.0, 0))).is_equal(0)
	assert_int(board.enemy_at_screen(centre + Vector2(0, -(reach - 2.0)))).is_equal(id)


func test_a_card_is_picked_by_its_centre_not_by_its_feet() -> void:
	var r := _pick_setup("shoggoth")
	var id: int = r[0]
	var at: Vector2 = r[1]
	var board := _game.board
	var k := board.view.figure_scale(at)
	var o := board.view.origin()
	var foot := o + board.entity_layer.figure_anchor(at, false)
	# 1.2 cells above the feet: 0.275 from the centre (picked), but over twice the plain pick circle
	assert_int(board.enemy_at_screen(foot + Vector2(0, -board.view.cells_to_px(1.2) * k))).is_equal(id)
	# 0.9 cells below the feet: 1.825 from the centre
	assert_int(board.enemy_at_screen(foot + Vector2(0, board.view.cells_to_px(0.9) * k))).is_equal(0)


func test_a_kind_without_a_card_keeps_the_plain_pick_reach_round_its_figure_anchor() -> void:
	var r := _pick_setup("hybrid")
	var id: int = r[0]
	var at: Vector2 = r[1]
	var board := _game.board
	var k := board.view.figure_scale(at)
	var foot := board.view.origin() + board.entity_layer.figure_anchor(at, false)
	var reach := maxf(board.view.cells_to_px(Board.PICK_RADIUS) * k, Board.PICK_FLOOR_PX)
	assert_int(board.enemy_at_screen(foot + Vector2(reach - 2.0, 0))).is_equal(id)
	assert_int(board.enemy_at_screen(foot + Vector2(reach + 3.0, 0))).is_equal(0)


func test_a_small_card_never_reaches_less_than_the_plain_pick_circle() -> void:
	var r := _pick_setup("cultist")  # card reach 0.25 cells < PICK_RADIUS
	var id: int = r[0]
	var at: Vector2 = r[1]
	var board := _game.board
	var k := board.view.figure_scale(at)
	var centre := board.view.origin() \
		+ board.entity_layer.enemy_centre(_config.enemies["cultist"], at)
	var reach := maxf(board.view.cells_to_px(Board.PICK_RADIUS) * k, Board.PICK_FLOOR_PX)
	assert_int(board.enemy_at_screen(centre + Vector2(reach - 2.0, 0))).is_equal(id)
	assert_int(board.enemy_at_screen(centre + Vector2(reach + 3.0, 0))).is_equal(0)


# --- the draw: the card, the marks over it, the uncarded circle --------------------------------------------

func test_a_carded_enemy_draws_its_card_at_the_feet_and_a_kind_without_one_draws_no_card() -> void:
	var cult := _enemy("cultist", 2.0)
	var hyb := _enemy("hybrid", 4.0)
	var b := await _spy_board()
	var el := b.spy
	var ls := el.layers_of(cult)
	assert_int(ls.size()).is_equal(1)
	assert_vector(ls[0]["foot"]).is_equal(el.figure_anchor(b.last_pos[cult], false))
	assert_array(el.layers_of(hyb)).is_empty()
	assert_dict(el.mark_of(hyb)).is_not_empty()  # the uncarded one still gets its marks and bar


func test_the_card_is_drawn_before_its_marks_and_the_hp_bar() -> void:
	var cult := _enemy("cultist", 2.0)
	var shog := _enemy("shoggoth", 5.0)
	var b := await _spy_board()
	for id in [cult, shog]:
		var l := b.spy.order.find("L%d" % id)
		var m := b.spy.order.find("M%d" % id)
		assert_int(l).is_greater_equal(0)
		assert_int(m).override_failure_message("marks of %d" % id).is_greater(l)


func test_the_card_marks_centre_on_the_body_centre_with_the_ring_radius_rule() -> void:
	var cult := _enemy("cultist", 2.0)
	var shog := _enemy("shoggoth", 5.0)
	var b := await _spy_board()
	var el := b.spy
	for id: int in [cult, shog]:
		var def: EnemyDef = _game.sim.enemy_by_id(id).def
		var c := _art.card(def.id)
		var m := el.mark_of(id)
		var foot := el.figure_anchor(b.last_pos[id], def.flying)
		assert_vector(m["centre"]).is_equal(foot + (c.center - c.foot) * el.card_scale(c, 1.0))
		var want := minf(maxf(_look_radius(def.id), c.size.x * 0.5 / c.px_per_cell), 0.5)
		assert_float(m["r"]).override_failure_message(def.id).is_equal_approx(want, 0.0001)
		# bleed drops start 0.05 cell below the feet
		assert_vector(m["bleed_at"]).is_equal(foot)
		assert_float(m["bleed_cells"]).is_equal_approx(0.05, 0.0001)
	assert_float(el.mark_of(shog)["r"]).is_equal_approx(0.5, 0.0001)  # a wide card is capped


func test_the_card_hp_bar_is_centred_on_the_body_and_sits_just_above_the_card() -> void:
	var ids := {"cultist": _enemy("cultist", 2.0), "shoggoth": _enemy("shoggoth", 5.0)}
	var b := await _spy_board()
	var el := b.spy
	for key: String in ids:  # the tall shoggoth card puts its top far from the body centre
		var id: int = ids[key]
		var c := _art.card(key)
		var m := el.mark_of(id)
		var foot := el.figure_anchor(b.last_pos[id], false)
		var top := el.card_rect(c, foot, 1.0).position.y
		var bar: Rect2 = m["bar"]
		assert_float(bar.size.x).is_equal_approx(_game.board.view.cells_to_px(0.6), 0.001)
		assert_float(bar.size.y).is_equal(4.0)
		assert_float(bar.get_center().x).is_equal_approx((m["centre"] as Vector2).x, 0.001)
		assert_float(bar.end.y).override_failure_message(key).is_equal_approx(top - 2.0, 0.001)


func test_an_uncarded_enemy_keeps_the_circle_marks_and_the_bar_at_04_above_its_centre() -> void:
	var hyb := _enemy("hybrid", 4.0)
	var b := await _spy_board()
	var el := b.spy
	var view := _game.board.view
	var m := el.mark_of(hyb)
	var px := el.figure_anchor(b.last_pos[hyb], false)
	var r := _look_radius("hybrid")
	var dr := r - LookCatalog.ENEMY_RADIUS
	assert_vector(m["centre"]).is_equal(px)
	assert_float(m["r"]).is_equal_approx(r, 0.0001)
	assert_vector(m["bleed_at"]).is_equal(px)
	assert_float(m["bleed_cells"]).is_equal_approx(0.3 + dr, 0.0001)
	var w := view.cells_to_px(0.6)
	var bar: Rect2 = m["bar"]
	assert_vector(bar.position).is_equal(px + Vector2(-w * 0.5, -view.cells_to_px(0.4 + dr)))
	assert_vector(bar.size).is_equal(Vector2(w, 4.0))


func test_without_any_enemy_art_nothing_draws_a_card_and_a_flyer_casts_no_shadow() -> void:
	var cult := _enemy("cultist", 2.0)
	var gaunt := _enemy("night_gaunt", 5.0)
	var b := await _spy_board(BuildingArt.new(NO_ART_DIR))
	assert_array(b.spy.layers).is_empty()
	assert_array(b.spy.shadows).is_empty()
	assert_dict(b.spy.mark_of(cult)).is_not_empty()
	assert_dict(b.spy.mark_of(gaunt)).is_not_empty()
	assert_vector(b.spy.mark_of(gaunt)["centre"]).is_equal(b.spy.figure_anchor(b.last_pos[gaunt], true))


func test_a_look_row_with_a_ring_draws_the_rim_on_a_card_enemy_too() -> void:
	var r := TextLoader.read_json(LOOKS)
	assert_array(LookCatalog.use(r["data"])).is_empty()  # shoggoth -> big_body, ring true
	var shog := _enemy("shoggoth", 5.0)
	var cult := _enemy("cultist", 2.0)
	var b := await _spy_board()
	assert_bool(b.spy.mark_of(shog)["ring"]).is_true()
	assert_bool(b.spy.mark_of(cult)["ring"]).is_false()


# --- flicker, torn frame, glow, revealed ---------------------------------------------------------------------

func test_a_torn_frame_draws_a_ghost_copy_first_and_a_lucid_frame_draws_none() -> void:
	var cult := _enemy("cultist", 2.0)
	var b := await _spy_board(_art, 0.8)
	var ls := b.spy.layers_of(cult)
	assert_int(ls.size()).is_equal(2)
	var view := _game.board.view
	assert_vector(ls[0]["foot"]).is_equal(ls[1]["foot"] + Vector2(view.cells_to_px(0.15), 0))
	assert_float((ls[0]["body"] as Color).a).is_equal_approx(0.35, 0.0001)  # 0.35 x full ramp
	assert_float((ls[1]["body"] as Color).a).is_equal_approx(0.2, 0.0001)  # 1 - dip
	assert_float(b.spy.mark_of(cult)["dip"]).is_equal_approx(0.8, 0.0001)
	var lucid := await _spy_board(_art, 0.4)  # dip below 0.5: no ghost, body alpha 0.6
	var l2 := lucid.spy.layers_of(cult)
	assert_int(l2.size()).is_equal(1)
	assert_float((l2[0]["body"] as Color).a).is_equal_approx(0.6, 0.0001)


func test_the_ghost_alpha_ramps_in_over_dip_05_to_07() -> void:
	var cult := _enemy("cultist", 2.0)
	var b := await _spy_board(_art, 0.6)
	var ls := b.spy.layers_of(cult)
	assert_int(ls.size()).is_equal(2)
	assert_float((ls[0]["body"] as Color).a).is_equal_approx(0.35 * 0.5, 0.0001)


func test_the_glow_is_dim_by_day_keeps_its_painted_colour_at_night_and_follows_the_body_alpha() -> void:
	var cult := _enemy("cultist", 2.0)
	_game.lighting.night = 0.0
	var day := await _spy_board()
	var g: Color = day.spy.layers_of(cult)[0]["glow"]
	assert_float(g.r).is_equal_approx(1.0, 0.0001)
	assert_float(g.g).is_equal_approx(1.0, 0.0001)
	assert_float(g.b).is_equal_approx(1.0, 0.0001)
	assert_float(g.a).is_equal_approx(EntityLayer.CARD_GLOW_DAY, 0.0001)
	_game.lighting.night = 1.0
	var full := await _spy_board()
	var gf: Color = full.spy.layers_of(cult)[0]["glow"]
	assert_float(gf.a).is_equal_approx(1.0, 0.01)  # CARD_GLOW_DAY rises to 1 at full night
	var amb := Lighting.AMBIENT_NIGHT  # the gain cancels the night ambient: painted colour stays
	assert_float(gf.r * amb.r).is_equal_approx(1.0, 0.02)
	assert_float(gf.g * amb.g).is_equal_approx(1.0, 0.02)
	assert_float(gf.b * amb.b).is_equal_approx(1.0, 0.02)
	var torn := await _spy_board(_art, 0.8)
	var gn: Color = torn.spy.layers_of(cult)[1]["glow"]  # [0] is the ghost
	assert_float(gn.a).is_equal_approx(gf.a * 0.2, 0.0005)  # x the body alpha (1 - dip)


func test_a_revealed_fake_is_grey_and_faint_and_takes_no_red_overlay() -> void:
	var cult := _enemy("cultist", 2.0)
	_game.sanity_fx.madness = 1.0
	GameFixture.sync(_game)
	var plain := await _spy_board()
	var pl := plain.spy.layers_of(cult)[0]
	assert_float(pl["mad"]).is_greater(0.0)
	_game.snapshot.enemy(cult).revealed = true
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.enemy_art = _art
	await get_tree().process_frame
	b.queue_redraw()
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var rl := b.spy.layers_of(cult)[0]
	assert_float(rl["mad"]).is_equal(0.0)
	var body: Color = rl["body"]
	var base: Color = pl["body"]
	assert_float(body.a).is_equal_approx(EntityLayer.REVEALED_ALPHA, 0.0001)
	assert_float(body.r).is_equal_approx(base.r * EntityLayer.REVEALED_BODY.r, 0.0001)
	assert_float(body.b).is_equal_approx(base.b * EntityLayer.REVEALED_BODY.b, 0.0001)


func test_a_revealed_fakes_glow_gets_no_night_gain_while_a_real_enemys_does() -> void:
	var fake := _enemy("cultist", 2.0)
	var real := _enemy("cultist", 5.0)
	_game.lighting.night = 1.0
	var b := await _spy_board()
	_game.snapshot.enemy(fake).revealed = true
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var gf: Color = b.spy.layers_of(fake)[0]["glow"]
	var gr: Color = b.spy.layers_of(real)[0]["glow"]
	assert_float(gf.r).is_equal_approx(1.0, 0.0001)
	assert_float(gf.g).is_equal_approx(1.0, 0.0001)
	assert_float(gf.b).is_equal_approx(1.0, 0.0001)
	assert_float(gr.r).is_greater(2.0)


# --- madness: a real blend toward red --------------------------------------------------------------------------

func _blend(art_px: Color, mad: float) -> Color:
	# alpha-over of the white silhouette tinted COLOR_ENEMY_MAD at alpha `mad` on the body pixel
	var red := EntityLayer.COLOR_ENEMY_MAD
	return Color(art_px.r * (1.0 - mad) + red.r * mad, art_px.g * (1.0 - mad) + red.g * mad,
		art_px.b * (1.0 - mad) + red.b * mad)


func test_full_madness_moves_a_dark_card_halfway_to_red_and_lucid_leaves_it_alone() -> void:
	var cult := _enemy("cultist", 2.0)
	_game.sanity_fx.madness = 1.0
	var b := await _spy_board()
	var l := b.spy.layers_of(cult)[0]
	assert_float(l["mad"]).is_equal_approx(0.5, 0.0001)  # ENEMY_CARD_MAD_WEIGHT at full madness
	var dark := _art.card("cultist").texture.get_image().get_pixel(5, 5)
	var sil := _art.card("cultist").silhouette().get_image().get_pixel(5, 5)
	# the overlay is the silhouette (alpha 1 on the body) at alpha mad: the red channel rises
	# from ~0.1 to about the middle of the art and the red
	var out := _blend(dark, (l["mad"] as float) * sil.a)
	assert_float(out.r).is_greater(dark.r + 0.3)
	assert_float(out.r).is_equal_approx((dark.r + EntityLayer.COLOR_ENEMY_MAD.r) * 0.5, 0.01)
	assert_float(out.g).is_equal_approx((dark.g + EntityLayer.COLOR_ENEMY_MAD.g) * 0.5, 0.01)
	# the body itself is not multiplied toward red any more: its rgb equals a lucid frame's
	_game.sanity_fx.madness = 0.0
	var calm := await _spy_board()
	var c := calm.spy.layers_of(cult)[0]
	assert_float(c["mad"]).is_equal(0.0)
	assert_object(c["body"]).is_equal(l["body"])


func test_madness_scales_the_overlay_linearly_and_follows_the_flicker_alpha() -> void:
	var cult := _enemy("cultist", 2.0)
	_game.sanity_fx.madness = 0.4
	var b := await _spy_board()
	assert_float(b.spy.layers_of(cult)[0]["mad"]).is_equal_approx(0.2, 0.0001)
	var dim := await _spy_board(_art, 0.4)
	assert_float(dim.spy.layers_of(cult)[0]["mad"]).is_equal_approx(0.2 * 0.6, 0.0001)
	var torn := await _spy_board(_art, 0.8)
	var ls := torn.spy.layers_of(cult)
	assert_float(ls[0]["mad"]).is_equal_approx(0.2 * 0.35, 0.0001)  # the ghost's overlay
	assert_float(ls[1]["mad"]).is_equal_approx(0.2 * 0.2, 0.0001)


# --- flyer shadow ----------------------------------------------------------------------------------------------

func test_a_card_flyer_casts_a_ground_shadow_at_its_ground_point_a_walker_card_does_not() -> void:
	var gaunt := _enemy("night_gaunt", 5.0)
	var cult := _enemy("cultist", 2.0)
	var b := await _spy_board()
	assert_int(b.spy.shadows.size()).is_equal(1)
	var s: Dictionary = b.spy.shadows[0]
	assert_vector(s["p"]).is_equal(b.last_pos[gaunt])
	assert_float(s["alpha"]).is_equal_approx(EntityLayer.FLYER_SHADOW_ALPHA, 0.0001)
	assert_vector(b.spy.layers_of(gaunt)[0]["foot"]).is_equal(
		b.spy.figure_anchor(b.last_pos[gaunt], true))
	assert_bool(cult != 0).is_true()
	assert_vector(EntityLayer.FLYER_SHADOW_CELLS).is_equal(Vector2(0.6, 0.2))


func test_the_shadow_alpha_follows_the_body_alpha() -> void:
	_enemy("night_gaunt", 5.0)
	var b := await _spy_board(_art, 0.4)
	assert_int(b.spy.shadows.size()).is_equal(1)
	assert_float(b.spy.shadows[0]["alpha"]).is_equal_approx(EntityLayer.FLYER_SHADOW_ALPHA * 0.6, 0.0001)


# --- town walkers ------------------------------------------------------------------------------------------------

func _walker(def_id: String) -> void:
	var pts := PackedVector2Array([Vector2(3.5, 2.5), Vector2(4.5, 2.5)])
	_game.snapshot.town_walkers.append(
		TownWalkerRecord.make(_config.enemies[def_id], "land", 0, 100, pts))


func test_a_town_walker_of_a_carded_kind_draws_the_card_with_madness_and_no_marks() -> void:
	_game.sanity_fx.madness = 1.0
	GameFixture.sync(_game)
	_walker("cultist")
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.enemy_art = _art
	await get_tree().process_frame
	b.queue_redraw()
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var ls := b.spy.layers_of(-1)
	assert_int(ls.size()).is_equal(1)
	assert_float((ls[0]["body"] as Color).a).is_equal(1.0)
	assert_float(ls[0]["mad"]).is_equal_approx(0.5, 0.0001)
	var w := _game.snapshot.town_walkers[0]
	assert_vector(ls[0]["foot"]).is_equal(b.spy.body_anchor(w.position(_game.snapshot.tick, b.spy.alpha)))
	assert_array(b.spy.marks).is_empty()


func test_a_town_walker_of_a_kind_without_a_card_draws_no_card() -> void:
	GameFixture.sync(_game)
	_walker("hybrid")
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.enemy_art = _art
	await get_tree().process_frame
	b.queue_redraw()
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_array(b.spy.layers).is_empty()


# --- LT-261: facing ------------------------------------------------------------------------------------------------

## A record `cells` along a route through `points` (cell units), every step 1 cell long.
func _record_on(points: PackedVector2Array, cells: float) -> EnemyRecord:
	var route := SimRoute.new()
	route._points = points
	for i in points.size():
		route._cumulative.append(i * SimTime.UNITS_PER_CELL)
	route.length = (points.size() - 1) * SimTime.UNITS_PER_CELL
	var e := EnemyRecord.new()
	e._route = route
	e.distance = roundi(cells * SimTime.UNITS_PER_CELL)
	e.prev_distance = e.distance
	return e


func test_an_enemy_faces_the_side_its_route_leads_to_whatever_it_faced_before() -> void:
	var right := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(3, 0)])
	var left := PackedVector2Array([Vector2(3, 0), Vector2(2, 0), Vector2(1, 0), Vector2(0, 0)])
	for at: float in [0.0, 1.5, 3.0]:  # the entry, the middle, the end
		for last: int in [-1, 0, 1]:
			var msg := "at %.1f, was %d" % [at, last]
			assert_int(_record_on(right, at).facing(last)).override_failure_message(msg).is_equal(1)
			assert_int(_record_on(left, at).facing(last)).override_failure_message(msg).is_equal(-1)


func test_an_enemy_keeps_its_side_on_a_vertical_stretch_and_on_a_half_cell_zigzag() -> void:
	var up := PackedVector2Array()
	var zigzag := PackedVector2Array()
	for i in 9:
		up.append(Vector2(2, i))
		zigzag.append(Vector2(2.0 + 0.5 * (i % 2), i))
	for route: PackedVector2Array in [up, zigzag]:
		for tenth in range(0, 81, 5):
			for last: int in [-1, 1]:
				assert_int(_record_on(route, tenth / 10.0).facing(last)).override_failure_message(
					"at %.1f, was %d" % [tenth / 10.0, last]).is_equal(last)


func test_a_first_draw_on_a_vertical_stretch_takes_the_side_of_the_next_sideways_one() -> void:
	var pts := PackedVector2Array([Vector2(2, 0), Vector2(2, 1), Vector2(2, 2), Vector2(2, 3),
		Vector2(3, 3), Vector2(4, 3)])
	assert_int(_record_on(pts, 1.0).facing(0)).is_equal(1)
	assert_int(_record_on(pts.slice(0, 4), 1.0).facing(0)).is_equal(-1)  # nowhere: as painted


func test_a_mirrored_card_is_drawn_about_its_foot_with_a_negative_width() -> void:
	var el: EntityLayer = _game.board.entity_layer
	var c := BuildingArt.Card.new()
	c.px_per_cell = 160
	c.size = Vector2(100, 148)
	c.foot = Vector2(30, 146)  # off the middle, so a mirror about the canvas centre is wrong
	var foot := Vector2(400, 300)
	var plain := el.enemy_draw_rect(c, foot, false)
	var flipped := el.enemy_draw_rect(c, foot, true)
	assert_that(plain).is_equal(el.card_rect(c, foot, 1.0))
	assert_float(flipped.size.x).is_equal(-plain.size.x)
	assert_float(flipped.size.y).is_equal(plain.size.y)
	assert_float(flipped.position.y).is_equal(plain.position.y)
	# the left edge is as far left of the foot as the plain right edge was right of it
	assert_float(foot.x - flipped.position.x).is_equal_approx(plain.end.x - foot.x, 0.001)


func test_the_drawn_side_follows_each_enemys_route_and_is_remembered_per_enemy() -> void:
	var cult := _enemy("cultist", 2.0)
	var shog := _enemy("shoggoth", 5.0)
	GameFixture.sync(_game)
	for id: int in [cult, shog]:
		var rec := _game.snapshot.enemy(id)
		var left := id == cult
		rec._route = _record_on(PackedVector2Array([Vector2(6, 3), Vector2(5, 3), Vector2(4, 3)]
			if left else [Vector2(4, 5), Vector2(5, 5), Vector2(6, 5)]), 1.0)._route
		rec.distance = SimTime.UNITS_PER_CELL
		rec.prev_distance = rec.distance
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.enemy_art = _art
	await _redraw(b)
	assert_bool(b.spy.layers_of(cult)[0]["flip"]).is_false()
	assert_bool(b.spy.layers_of(shog)[0]["flip"]).is_true()
	# both now walk straight down: each keeps its own side
	for id: int in [cult, shog]:
		_game.snapshot.enemy(id)._route = _record_on(
			PackedVector2Array([Vector2(5, 3), Vector2(5, 4), Vector2(5, 5)]), 1.0)._route
	await _redraw(b)
	assert_bool(b.spy.layers_of(cult)[0]["flip"]).is_false()
	assert_bool(b.spy.layers_of(shog)[0]["flip"]).is_true()


func test_a_town_walker_faces_the_end_of_its_street() -> void:
	GameFixture.sync(_game)
	_walker("cultist")  # west to east
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.enemy_art = _art
	await _redraw(b)
	assert_bool(b.spy.layers_of(-1)[0]["flip"]).is_true()
	var w := _game.snapshot.town_walkers[0]
	w.points = PackedVector2Array([w.points[1], w.points[0]])
	await _redraw(b)
	assert_bool(b.spy.layers_of(-1)[0]["flip"]).is_false()


func _redraw(b: SpyBoard) -> void:
	await get_tree().process_frame
	b.queue_redraw()
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
