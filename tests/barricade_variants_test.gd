class_name BarricadeVariantsTest
extends GdUnitTestSuite
## LT-250 (docs/design/LT-250-barricade-variants.md §3, owner decisions §6): barricade picture
## variants chosen by cell. Part 1: the pure rule BuildingArt.variant_index (posmod(x - y, n)):
## range, negative cells, no equal neighbours on a hex grid for n >= 3 and a square grid for
## n >= 2. Part 2: discovery of barricade, barricade-2, ... over fixture catalogues
## (tests/fixtures/barricade_art/<set>: gap, many, single, orphan, three), the damaged card
## and its fallback, a single-picture set. Part 3: EntityLayer with a bare layer over fixture
## art: one selection (barricade_card) for figure_card, the draw and the click test, stability
## per cell. Pure functions and objects: no frames, no clocks.
##
## Fixture cards are 16x16 art px (anchor 8,16). Each card has one opaque 4x4 block, so a point
## tells which card was used: `three`: barricade (0,0), barricade-2 (4,0), barricade-3 (8,0),
## barricade-damaged (0,12), barricade-3-damaged (8,12); barricade-2 has NO damaged card.

const DIR := "res://tests/fixtures/barricade_art/"
const CARD_BLOCK := {
	"barricade": Vector2i(0, 0), "barricade-2": Vector2i(4, 0), "barricade-3": Vector2i(8, 0),
	"barricade-damaged": Vector2i(0, 12), "barricade-3-damaged": Vector2i(8, 12)}


## Logs the card each barricade is drawn with, draws nothing.
class SpyLayer:
	extends EntityLayer
	var drawn: Array = []

	func _draw_barricade_card(_b: BarricadeRecord, c: BuildingArt.Card, _k: float) -> void:
		drawn.append(c)


func _art(set_name: String) -> BuildingArt:
	return BuildingArt.new(DIR + set_name)


## The key of a card of the `three` set by its opaque block (-1 for none): which picture is it.
func _key_of(c: BuildingArt.Card) -> String:
	if c == null:
		return "<null>"
	for k: String in CARD_BLOCK:
		var p: Vector2i = CARD_BLOCK[k]
		if c.opaque_at(Vector2(p) + Vector2(2, 2)):
			return k
	return "<unknown>"


func _layer(set_name: String) -> SpyLayer:
	var el := SpyLayer.new()
	el.art = _art(set_name)
	el.view = StillView.new()
	auto_free(el)
	return el


func _rec(cell: Vector2i, hp := 10.0, max_hp := 10.0) -> BarricadeRecord:
	var b := BarricadeRecord.new()
	b.id = 1
	b.cell = cell
	b.centre = Vector2(cell.x + 0.5, cell.y + 0.5)
	b.hp = hp
	b.max_hp = max_hp
	return b


# --- 1. the pure rule ---------------------------------------------------------------------------------------

func test_variant_index_is_x_minus_y_modulo_n_and_in_range_for_negative_cells() -> void:
	for n in range(1, 9):
		for y in range(-12, 13):
			for x in range(-12, 13):
				var i := BuildingArt.variant_index(Vector2i(x, y), n)
				assert_int(i).is_equal(posmod(x - y, n))
				assert_bool(i >= 0 and i < n).is_true()
	# explicit values, negative on both axes
	assert_int(BuildingArt.variant_index(Vector2i(-1, 0), 3)).is_equal(2)
	assert_int(BuildingArt.variant_index(Vector2i(0, 4), 6)).is_equal(2)
	assert_int(BuildingArt.variant_index(Vector2i(-7, -2), 6)).is_equal(1)


func test_variant_index_is_stable_and_zero_without_variants() -> void:
	var c := Vector2i(-5, 9)
	assert_int(BuildingArt.variant_index(c, 5)).is_equal(BuildingArt.variant_index(c, 5))
	assert_int(BuildingArt.variant_index(c, 0)).is_equal(0)
	assert_int(BuildingArt.variant_index(c, -2)).is_equal(0)
	assert_int(BuildingArt.variant_index(c, 1)).is_equal(0)


func test_no_two_hex_neighbours_share_a_variant_for_three_to_six_variants() -> void:
	# axial cells incl. negative q / r: every cell against each of its 6 neighbour offsets
	for n in range(3, 7):
		for r in range(-10, 11):
			for q in range(-10, 11):
				var c := Vector2i(q, r)
				for d in HexGrid.NEIGHBOUR_OFFSETS:
					assert_bool(BuildingArt.variant_index(c, n) != BuildingArt.variant_index(c + d, n)) \
						.override_failure_message("hex n=%d: %s and %s share a variant" % [n, c, c + d]).is_true()
	# and on a real grid object, text cells converted to axial
	var g := HexGrid.new(15, 11)
	for c in g.cells():
		for nb in g.neighbours(c):
			assert_bool(BuildingArt.variant_index(c, 3) != BuildingArt.variant_index(nb, 3)).is_true()


func test_two_variants_do_clash_on_a_hex_grid_so_three_is_the_floor() -> void:
	var clash := 0
	for c in HexGrid.new(10, 10).cells():
		for nb in HexGrid.new(10, 10).neighbours(c):
			if BuildingArt.variant_index(c, 2) == BuildingArt.variant_index(nb, 2):
				clash += 1
	assert_int(clash).is_greater(0)


func test_no_two_square_neighbours_share_a_variant_for_two_to_six_variants() -> void:
	var g := SquareGrid.new(14, 12)
	for n in range(2, 7):
		for c in g.cells():
			for nb in g.neighbours(c):
				assert_bool(BuildingArt.variant_index(c, n) != BuildingArt.variant_index(nb, n)) \
					.override_failure_message("square n=%d: %s and %s" % [n, c, nb]).is_true()
	for n in range(2, 7):  # negative cells too
		for d in SquareGrid.NEIGHBOUR_OFFSETS:
			var c := Vector2i(-6, -9)
			assert_bool(BuildingArt.variant_index(c, n) != BuildingArt.variant_index(c + d, n)).is_true()


# --- 2. discovery and the damaged card ---------------------------------------------------------------------

func test_discovery_lists_barricade_then_numbered_keys_in_order() -> void:
	assert_array(_art("three").barricade_keys()).is_equal(["barricade", "barricade-2", "barricade-3"])


func test_discovery_stops_at_the_first_gap() -> void:
	# barricade-4 has art but barricade-3 has none: it is not a variant
	assert_array(_art("gap").barricade_keys()).is_equal(["barricade", "barricade-2"])


func test_discovery_is_capped_at_the_variant_maximum() -> void:
	assert_int(BuildingArt.BARRICADE_VARIANT_MAX).is_equal(8)
	var keys := _art("many").barricade_keys()  # barricade ... barricade-9 have art
	assert_int(keys.size()).is_equal(8)
	assert_str(keys[7]).is_equal("barricade-8")


func test_discovery_is_cached_per_catalogue() -> void:
	var a := _art("three")
	assert_bool(a.barricade_keys() == a.barricade_keys()).is_true()
	assert_object(a.barricade_card(Vector2i(1, 0), false)).is_same(a.barricade_card(Vector2i(1, 0), false))


func test_no_barricade_card_means_no_variants_even_with_barricade_2_present() -> void:
	var a := _art("orphan")
	assert_array(a.barricade_keys()).is_empty()
	assert_object(a.barricade_card(Vector2i(0, 0), false)).is_null()
	assert_object(a.barricade_card(Vector2i(1, 0), true)).is_null()


func test_each_cell_gets_the_variant_of_its_index() -> void:
	var a := _art("three")
	assert_str(_key_of(a.barricade_card(Vector2i(0, 0), false))).is_equal("barricade")
	assert_str(_key_of(a.barricade_card(Vector2i(1, 0), false))).is_equal("barricade-2")
	assert_str(_key_of(a.barricade_card(Vector2i(2, 0), false))).is_equal("barricade-3")
	assert_str(_key_of(a.barricade_card(Vector2i(0, 1), false))).is_equal("barricade-3")  # posmod(-1, 3)
	assert_str(_key_of(a.barricade_card(Vector2i(-1, 0), false))).is_equal("barricade-3")


func test_a_single_picture_set_gives_every_cell_the_one_card() -> void:
	var a := _art("single")
	assert_array(a.barricade_keys()).is_equal(["barricade"])
	var one := a.barricade_card(Vector2i(0, 0), false)
	for c in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-3, 7), Vector2i(5, -2)]:
		assert_object(a.barricade_card(c, false)).is_same(one)
		assert_object(a.barricade_card(c, true)).is_same(one)  # no damaged card: the body


func test_a_damaged_card_is_the_variants_own_and_falls_back_to_its_own_body() -> void:
	var a := _art("three")
	assert_str(_key_of(a.barricade_card(Vector2i(0, 0), true))).is_equal("barricade-damaged")
	assert_str(_key_of(a.barricade_card(Vector2i(2, 0), true))).is_equal("barricade-3-damaged")
	# variant 2 has no damaged card: its own body, never barricade-damaged / barricade-3-damaged
	assert_str(_key_of(a.barricade_card(Vector2i(1, 0), true))).is_equal("barricade-2")


# --- 3. EntityLayer: one selection, stability, click test ---------------------------------------------------

func test_below_half_hp_draws_the_damaged_card_and_exactly_half_is_intact() -> void:
	var el := _layer("three")
	var c := Vector2i(0, 0)
	assert_str(_key_of(el.barricade_card(_rec(c, 10.0, 10.0)))).is_equal("barricade")
	assert_str(_key_of(el.barricade_card(_rec(c, 5.0, 10.0)))).is_equal("barricade")  # exactly 50 %
	assert_str(_key_of(el.barricade_card(_rec(c, 4.9, 10.0)))).is_equal("barricade-damaged")
	assert_str(_key_of(el.barricade_card(_rec(c, 0.0, 10.0)))).is_equal("barricade-damaged")
	assert_float(EntityLayer.BARRICADE_DAMAGED_AT).is_equal(0.5)


func test_a_barricade_without_max_hp_counts_as_damaged() -> void:
	var el := _layer("three")
	assert_str(_key_of(el.barricade_card(_rec(Vector2i(0, 0), 3.0, 0.0)))).is_equal("barricade-damaged")


func test_the_card_is_stable_per_cell_across_rebuilds_and_neighbours() -> void:
	var el := _layer("three")
	var first := el.barricade_card(_rec(Vector2i(4, 2)))  # variant 2
	# a new record on the same cell (sold and rebuilt, other id and hp) gets the same card
	var again := _rec(Vector2i(4, 2), 7.0, 10.0)
	again.id = 99
	assert_object(el.barricade_card(again)).is_same(first)
	# records on other cells, whatever their number, do not change it
	for c in [Vector2i(3, 2), Vector2i(5, 2), Vector2i(4, 1), Vector2i(4, 3)]:
		el.barricade_card(_rec(c))
	assert_object(el.barricade_card(_rec(Vector2i(4, 2)))).is_same(first)
	# an hp change on one side of half does not change it either
	assert_object(el.barricade_card(_rec(Vector2i(4, 2), 9.0, 10.0))).is_same(first)
	assert_object(el.barricade_card(_rec(Vector2i(4, 2), 6.0, 10.0))).is_same(first)


func test_figure_card_and_the_draw_use_the_barricade_card() -> void:
	var el := _layer("three")
	for hp in [10.0, 6.0, 2.0]:
		var b := _rec(Vector2i(1, 0), hp, 10.0)
		assert_object(el.figure_card(b)).is_same(el.barricade_card(b))
		el.drawn.clear()
		el._draw_barricade(b)
		assert_int(el.drawn.size()).is_equal(1)
		assert_object(el.drawn[0]).is_same(el.barricade_card(b))
	var d := _rec(Vector2i(2, 0), 1.0, 10.0)  # variant 3, damaged
	el.drawn.clear()
	el._draw_barricade(d)
	assert_str(_key_of(el.drawn[0])).is_equal("barricade-3-damaged")


func test_without_barricade_art_there_is_no_card_and_the_stakes_are_drawn() -> void:
	var el := _layer("orphan")
	var b := _rec(Vector2i(1, 0))
	assert_object(el.barricade_card(b)).is_null()
	assert_object(el.figure_card(b)).is_null()
	assert_bool(el.art.barricade_keys().is_empty()).is_true()


## The board-px point at the middle of art block `blk` of card `c` of barricade `b`.
func _block_point(el: EntityLayer, b: BarricadeRecord, c: BuildingArt.Card, blk: Vector2i) -> Vector2:
	var k := el.view.figure_scale(b.centre)
	var foot := el.view.project(b.centre + Vector2(0, EntityLayer.BARRICADE_FOOT_CELLS), el.view.cell_h(b.cell))
	var r := el.card_rect(c, foot, k)
	return r.position + (Vector2(blk) + Vector2(2, 2)) * el.card_scale(c, k)


func test_the_click_test_uses_the_drawn_variants_mask() -> void:
	var el := _layer("three")
	var on_v1 := _rec(Vector2i(1, 0))  # variant 2 = barricade-2, opaque block (4, 0)
	var on_v0 := _rec(Vector2i(0, 0))  # variant 1 = barricade, opaque block (0, 0)
	var p := _block_point(el, on_v1, el.barricade_card(on_v1), CARD_BLOCK["barricade-2"])
	assert_bool(el.barricade_hit(on_v1, p)).is_true()
	# the same board-px offset from the foot on a variant-0 cell is transparent in barricade
	var p0 := p  # same card geometry (StillView: same scale), shifted below
	var shift := el.view.project(on_v0.centre, el.view.cell_h(on_v0.cell)) \
		- el.view.project(on_v1.centre, el.view.cell_h(on_v1.cell))
	assert_bool(el.barricade_hit(on_v0, p0 + shift)).is_false()
	# and barricade's own block hits on the variant-0 cell
	var q := _block_point(el, on_v0, el.barricade_card(on_v0), CARD_BLOCK["barricade"])
	assert_bool(el.barricade_hit(on_v0, q)).is_true()


func test_the_click_test_uses_the_damaged_cards_mask_below_half_hp() -> void:
	var el := _layer("three")
	var whole := _rec(Vector2i(0, 0), 10.0, 10.0)
	var hurt := _rec(Vector2i(0, 0), 2.0, 10.0)
	var body_pt := _block_point(el, whole, el.barricade_card(whole), CARD_BLOCK["barricade"])
	var dmg_pt := _block_point(el, hurt, el.barricade_card(hurt), CARD_BLOCK["barricade-damaged"])
	assert_bool(el.barricade_hit(whole, body_pt)).is_true()
	assert_bool(el.barricade_hit(whole, dmg_pt)).is_false()
	assert_bool(el.barricade_hit(hurt, dmg_pt)).is_true()
	assert_bool(el.barricade_hit(hurt, body_pt)).is_false()  # the old base-card mask no longer applies


func test_hp_bar_width_still_follows_hp_over_max_hp() -> void:
	var el := _layer("three")
	assert_float(el._barricade_frac(_rec(Vector2i(0, 0), 3.0, 12.0))).is_equal_approx(0.25, 0.0001)
	assert_float(el._barricade_frac(_rec(Vector2i(0, 0), 15.0, 12.0))).is_equal(1.0)
	assert_float(el._barricade_frac(_rec(Vector2i(0, 0), 3.0, 0.0))).is_equal(0.0)


# --- 4. shipped placeholders --------------------------------------------------------------------------------

func test_the_shipped_catalogue_has_six_variants_each_with_its_damaged_card() -> void:
	var a := BuildingArt.shared()
	assert_array(a.barricade_keys()).is_equal(
		["barricade", "barricade-2", "barricade-3", "barricade-4", "barricade-5", "barricade-6"])
	for key in a.barricade_keys():
		var body := a.card(key)
		var dmg := a.card(key + BuildingArt.BARRICADE_DAMAGED_SUFFIX)
		assert_object(body).is_not_null()
		assert_object(dmg).is_not_null()
		assert_vector(dmg.size).is_equal(body.size)
		assert_vector(dmg.foot).is_equal(body.foot)
