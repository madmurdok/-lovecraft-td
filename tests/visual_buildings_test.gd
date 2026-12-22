class_name VisualBuildingsTest
extends GdUnitTestSuite
## LT-213 §6 items 1-6 and 8 through a running v2-board Game and fixture art
## (tests/fixtures/buildings: a 320x224 rifleman card whose opaque body is the 60 px column
## x 130..189 of its canvas, a barricade, post men; harpooner has no art): the card foot on the
## plinth top, the camera-facing plinth faces, picking by opaque pixels, the marker fallback,
## no plinth for posts and barricades, the muzzle anchor and the figure order. Geometry, and a
## frame-driven spy layer that logs what a real draw pass asks for (frame-driven: run 5x).

const ART_DIR := "res://tests/fixtures/buildings"
const RIFLE := "rifleman"
const HARP := "harpooner"
const POST_CELL_OFFSET := 2  ## the n-th buildable cell used for the post


## Logs the plinths, cards, marker letters and ground plates a real draw pass asks for.
class SpyLayer:
	extends EntityLayer
	var plinths: Array[Vector2i] = []
	var plinth_counts: Array[int] = []
	var cards: Array[Rect2] = []
	var glows: Array[Color] = []
	var feet: Array[Vector2] = []
	var letters: Array[String] = []
	var plates: Array[int] = []
	var halo_at: Array[Vector2] = []  ## LT-251: the halos asked for (centre, radius, colour)
	var halo_radius: Array[float] = []
	var halo_col: Array[Color] = []
	var events: Array[String] = []  ## LT-260: "plinths" / "card" / "solid" in call order
	var plinth_calls := 0  ## LT-260: _draw_plinths calls of the last pass
	var solid_cards: Array[BuildingArt.Card] = []  ## LT-260: the card of each notch rect drawn
	var solid_rects: Array[Rect2] = []

	func _draw_solid(c: BuildingArt.Card, r: Rect2, col: Color) -> void:
		events.append("solid")
		solid_cards.append(c)
		solid_rects.append(r)
		super(c, r, col)

	func _draw_halo(at: Vector2, radius: float, col: Color) -> void:
		halo_at.append(at)
		halo_radius.append(radius)
		halo_col.append(col)

	## LT-260: the plinths are one batch drawn before the figures; log what it holds.
	func _draw_plinths(s: SimSnapshot) -> void:
		events.append("plinths")
		plinth_calls += 1
		super(s)
		plinths.assign(plinth_batch_cells)
		plinth_counts.assign(plinth_batch_counts)

	func _draw_card(c: BuildingArt.Card, foot: Vector2, k: float, glow: Color) -> Rect2:
		var r := super(c, foot, k, glow)
		events.append("card")
		cards.append(r)
		glows.append(glow)
		feet.append(foot)
		return r

	func _figure_text(pos: Vector2, text: String, size: int, color: Color) -> void:
		letters.append(text)
		super(pos, text, size, color)

	func _draw_tower_ground(ci: CanvasItem, t: TowerRecord) -> void:
		plates.append(t.id)
		super(ci, t)

	## One pass per log: the logs are cleared when a pass starts (the ground half in
	## draw_ground, the upright half in _draw), so they hold the last frame's calls.
	func _draw() -> void:
		plinths.clear()
		plinth_counts.clear()
		cards.clear()
		glows.clear()
		feet.clear()
		letters.clear()
		halo_at.clear()
		halo_radius.clear()
		halo_col.clear()
		events.clear()
		plinth_calls = 0
		solid_cards.clear()
		solid_rects.clear()
		super()

	func draw_ground(ci: CanvasItem) -> void:
		plates.clear()
		super(ci)

	func clear() -> void:
		plinths.clear()
		plinth_counts.clear()
		cards.clear()
		glows.clear()
		feet.clear()
		letters.clear()
		plates.clear()
		halo_at.clear()
		halo_radius.clear()
		halo_col.clear()
		events.clear()
		plinth_calls = 0
		solid_cards.clear()
		solid_rects.clear()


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
var _art: BuildingArt


func before_test() -> void:
	var r := GameFixture.v2_board_config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7, PackedStringArray())
	await get_tree().process_frame
	_game.sim.state.gold = 100000
	_art = BuildingArt.new(ART_DIR)
	_game.board.entity_layer.art = _art


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


## The n-th buildable (raised) cell of the running map.
func _land(n := 0) -> Vector2i:
	var m := _game.sim.state.map
	var seen := 0
	for y in m.height:
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				if seen == n:
					return Vector2i(x, y)
				seen += 1
	return Vector2i(-1, -1)


## Builds `id` on `cell` and returns its snapshot record.
func _build(id: String, cell: Vector2i) -> TowerRecord:
	assert_int(_game.commands.build(id, cell) as int).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	return _record(cell)


func _record(cell: Vector2i) -> TowerRecord:
	for t in _game.snapshot.towers:
		if t.cell == cell:
			return t
	return null


func _zoom(z: float) -> void:
	var view := _game.board.view
	view.set_target(view.proj.target, view.proj.distance / z)


## Board point of art pixel `q` of the tower on `cell`'s card (the card's own scaling).
func _art_point(t: TowerRecord, q: Vector2) -> Vector2:
	var el := _game.board.entity_layer
	var c := el.art.tower_card(t)
	var r := el.card_rect(c, el.building_top(t.cell), _game.board.view.figure_scale(t.centre))
	return r.position + q * r.size / c.size


## A Board with the spy layer over this game, drawn for one frame.
func _spy_board() -> SpyBoard:
	var b := SpyBoard.new(_game.board.view)
	b.game = _game
	_vp.add_child(b)
	b.spy.art = _art
	await get_tree().process_frame
	b.spy.clear()
	b.spy.queue_redraw()
	b.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	return b


## LT-251: a reserve post of `crew` men on a fresh cell, one frame drawn at `night`.
func _post_frame(crew: int, night: float) -> Array:
	var post := _build(RIFLE, _land(0))
	post.post = true
	post.crew = crew
	_game.lighting.night = night
	var b := await _spy_board()
	_game.lighting.night = night
	b.spy.queue_redraw()
	b.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	return [b, post]


func test_a_post_draws_exactly_crew_men_and_no_lantern_card() -> void:
	var r := await _post_frame(3, 0.0)
	var b: SpyBoard = r[0]
	assert_int(b.spy.cards.size()).is_equal(3)
	var man := _art.card(BuildingArt.KEY_POST_MAN)
	var k := _game.board.view.figure_scale((r[1] as TowerRecord).centre)
	for rc in b.spy.cards:
		assert_vector(rc.size).is_equal(man.size * b.spy.card_scale(man, k))


func _assert_post_glows(night: float, alpha: float) -> void:
	var r := await _post_frame(2, night)
	var b: SpyBoard = r[0]
	var col := EntityLayer.attack_color(Board.shot_kind(r[1]))
	assert_int(b.spy.glows.size()).is_equal(2)
	for g in b.spy.glows:
		assert_float(g.r).is_equal_approx(minf(col.r, 1.0), 0.001)
		assert_float(g.g).is_equal_approx(minf(col.g, 1.0), 0.001)
		assert_float(g.b).is_equal_approx(minf(col.b, 1.0), 0.001)
		assert_float(g.a).is_equal_approx(alpha, 0.001)


func test_the_posts_men_glow_in_the_attack_colour_dim_by_day() -> void:
	await _assert_post_glows(0.0, EntityLayer.CARD_GLOW_DAY)


func test_the_posts_men_glow_in_the_attack_colour_at_full_alpha_at_night() -> void:
	await _assert_post_glows(1.0, 1.0)


func test_the_men_stand_symmetric_about_the_post_foot_and_the_muzzle_is_on_it() -> void:
	for crew in [1, 2, 3]:
		var r := await _post_frame(crew, 0.0)
		var b: SpyBoard = r[0]
		var t: TowerRecord = r[1]
		var foot := _game.board.view.project(t.centre, _game.board.view.cell_h(t.cell))
		assert_int(b.spy.feet.size()).is_equal(crew)
		var sum := 0.0
		for f in b.spy.feet:
			sum += f.x - foot.x
		assert_float(sum).is_equal_approx(0.0, 0.01)
		assert_float(b.spy.muzzle_anchor(t).x).is_equal_approx(foot.x, 0.01)
		b.queue_free()
		await after_test()
		await before_test()


# --- 1. the card's foot -----------------------------------------------------------------------------------

func test_the_card_foot_stands_on_the_plinth_top_of_a_raised_and_of_a_flat_cell() -> void:
	var el := _game.board.entity_layer
	var view := _game.board.view
	var raised := _land(0)
	var m := _game.sim.state.map
	var flat := Vector2i(-1, -1)
	for y in m.height:
		for x in m.width:
			if flat.x < 0 and m.kind_at(Vector2i(x, y)) == MapDef.Kind.WATER:
				flat = Vector2i(x, y)
	assert_float(view.cell_h(raised)).is_greater(view.cell_h(flat) + 0.01)
	for cell in [raised, flat]:
		var want := view.project(view.grid.centre(cell), view.cell_h(cell) + EntityLayer.PLINTH_H)
		assert_vector(el.building_top(cell)).is_equal_approx(want, Vector2(1, 1))
		assert_float(want.y).is_less(view.project(view.grid.centre(cell), view.cell_h(cell)).y)


func test_the_drawn_card_has_its_foot_on_the_plinth_top() -> void:
	var cell := _land(0)
	var t := _build(RIFLE, cell)
	var b := await _spy_board()
	assert_int(b.spy.cards.size()).is_greater(0)
	var view := _game.board.view
	var c := _art.tower_card(t)
	var k := view.figure_scale(t.centre)
	var foot := view.project(view.grid.centre(cell), view.cell_h(cell) + EntityLayer.PLINTH_H)
	var s := view.cells_to_px(k) / 160.0
	var want := Rect2(foot - c.foot * s, c.size * s)
	assert_vector(b.spy.cards[0].position).is_equal_approx(want.position, Vector2(1, 1))
	assert_vector(b.spy.cards[0].size).is_equal_approx(want.size, Vector2(1, 1))


# --- 2. the plinth faces ------------------------------------------------------------------------------------

func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5


## The faces of `cell`'s plinth that wind clockwise on screen, from the rings alone.
func _facing_count(cell: Vector2i) -> int:
	var el := _game.board.entity_layer
	var view := _game.board.view
	var lo := el.plinth_ring(cell, view.cell_h(cell))
	var hi := el.plinth_ring(cell, view.cell_h(cell) + EntityLayer.PLINTH_H)
	var n := 0
	for i in lo.size():
		var j := (i + 1) % lo.size()
		if _area(PackedVector2Array([lo[i], lo[j], hi[j], hi[i]])) > EntityLayer.PLINTH_FACE_MIN:
			n += 1
	return n


func test_only_camera_facing_faces_exist_two_below_the_camera_three_off_axis() -> void:
	var el := _game.board.entity_layer
	var view := _game.board.view
	var cell := _land(0)
	var c := view.grid.centre(cell)
	# the camera looks straight down the cell's column: the two slanted near faces
	view.set_target(c, view.proj.distance)
	assert_int(el.plinth_faces(cell).size()).is_equal(2)
	# the same cell far to the side of the camera axis: a third, side face turns towards it
	view.set_target(c + Vector2(6, 0), view.proj.distance)
	assert_int(el.plinth_faces(cell).size()).is_equal(3)
	view.set_target(c - Vector2(6, 0), view.proj.distance)
	assert_int(el.plinth_faces(cell).size()).is_equal(3)
	# a plinth is a hex: never more than 3 of its 6 faces face the camera
	for n in 6:
		var other := _land(n * 7)
		assert_int(el.plinth_faces(other).size()).is_between(2, 3)
		assert_int(el.plinth_faces(other).size()).is_equal(_facing_count(other))


func test_draw_plinth_fills_the_facing_faces_and_the_top_only() -> void:
	var cell := _land(0)
	_build(RIFLE, cell)
	var b := await _spy_board()
	assert_array(b.spy.plinths).is_equal([cell])
	var want := b.spy.plinth_faces(cell).size() + 1
	assert_int(b.spy.plinth_counts[0]).is_equal(want)
	assert_int(b.spy.plinth_counts[0]).is_equal(_facing_count(cell) + 1)
	assert_int(b.spy.plinth_counts[0]).is_less(6 + 1)  # the hex's back faces are not filled
	for face in b.spy.plinth_faces(cell):
		assert_float(_area(face)).is_greater(EntityLayer.PLINTH_FACE_MIN)


# --- 3. picking by opaque pixels ------------------------------------------------------------------------

func test_building_hit_is_true_on_an_opaque_pixel_and_the_plinth_not_on_transparent_corners() -> void:
	var el := _game.board.entity_layer
	var t := _build(RIFLE, _land(0))
	assert_bool(el.building_hit(t, _art_point(t, Vector2(160, 120)))).is_true()  # the body
	assert_bool(el.building_hit(t, el.building_top(t.cell))).is_true()  # the plinth top
	for corner: Vector2 in [Vector2(2, 2), Vector2(317, 2), Vector2(2, 150), Vector2(80, 100)]:
		var p := _art_point(t, corner)
		assert_bool(Geometry2D.is_point_in_polygon(p, el.plinth_top(t.cell))).is_false()
		assert_bool(el.building_hit(t, p)).override_failure_message("art %s" % corner).is_false()


func test_a_click_on_an_opaque_pixel_above_the_cell_picks_the_tower() -> void:
	var cell := _land(0)
	var t := _build(RIFLE, cell)
	var board := _game.board
	var o := board.view.origin()
	assert_vector(Vector2(board.tower_at_screen(o + _art_point(t, Vector2(160, 100))))) \
		.is_equal(Vector2(cell))
	assert_vector(Vector2(board.tower_at_screen(o + board.entity_layer.building_top(cell)))) \
		.is_equal(Vector2(cell))


func test_a_transparent_corner_of_the_card_does_not_take_the_click() -> void:
	var board := _game.board
	var t := _build(RIFLE, _land(0))
	var o := board.view.origin()
	for corner: Vector2 in [Vector2(2, 2), Vector2(317, 2), Vector2(2, 150)]:
		assert_vector(Vector2(board.tower_at_screen(o + _art_point(t, corner)))) \
			.is_equal(Vector2(BoardView.OFF_BOARD))


## The (front, back) cells of the first buildable pair whose back cell is one row up.
func _pair() -> Array[Vector2i]:
	var m := _game.sim.state.map
	var g := _game.board.view.grid
	for y in range(1, m.height):
		for x in m.width:
			var front := Vector2i(x, y)
			if not m.is_buildable(front) or front.x < 3:
				continue
			for back in g.neighbours(front):
				if back.y == y - 1 and m.is_buildable(back) and back.x > 2:
					return [front, back]
	return []


func test_a_rear_tower_is_picked_on_its_own_plinth_and_card_and_the_nearer_wins_on_an_overlap() -> void:
	var p := _pair()
	assert_int(p.size()).is_equal(2)
	var back := _build(RIFLE, p[1])
	var front := _build(RIFLE, p[0])
	var board := _game.board
	var el := board.entity_layer
	var o := board.view.origin()
	assert_float(board.view.depth(front.centre)).is_greater(board.view.depth(back.centre))
	# the rear plinth's centre is not covered by the front card's opaque column here: rear wins
	var rear_only: Array[Vector2] = []
	var both: Array[Vector2] = []
	for y in range(0, 224, 4):
		for x in range(0, 320, 4):
			var pt := _art_point(back, Vector2(x, y))
			var b_hit := el.building_hit(back, pt)
			var f_hit := el.building_hit(front, pt)
			if b_hit and not f_hit:
				rear_only.append(pt)
			elif b_hit and f_hit:
				both.append(pt)
	assert_int(rear_only.size()).is_greater(0)
	assert_int(both.size()).override_failure_message("the two towers must overlap here") \
		.is_greater(0)
	for pt in rear_only:
		assert_vector(Vector2(board.tower_at_screen(o + pt))).is_equal(Vector2(back.cell))
	for pt in both:
		assert_vector(Vector2(board.tower_at_screen(o + pt))).is_equal(Vector2(front.cell))


func test_an_empty_cell_under_a_neighbours_transparent_canvas_is_not_taken() -> void:
	var board := _game.board
	var el := board.entity_layer
	var view := board.view
	var o := view.origin()
	var m := _game.sim.state.map
	var c := _art.card(RIFLE)
	var cell := Vector2i(-1, -1)
	for n in 60:  # a cell with a buildable neighbour whose centre is under its card's canvas
		var cand := _land(n)
		var rect := el.card_rect(c, el.building_top(cand), view.figure_scale(view.grid.centre(cand)))
		for nb in view.grid.neighbours(cand):
			if m.is_buildable(nb) and rect.has_point(view.project(view.grid.centre(nb), view.cell_h(nb))):
				cell = cand
		if cell.x >= 0:
			break
	assert_bool(cell.x >= 0).override_failure_message("no such cell on the map").is_true()
	var t := _build(RIFLE, cell)
	var r := el.card_rect(c, el.building_top(cell), view.figure_scale(t.centre))
	var checked := 0
	for n in view.grid.neighbours(cell):
		if not m.is_buildable(n):
			continue
		var at := view.project(view.grid.centre(n), view.cell_h(n))
		if not r.has_point(at):
			continue  # outside the canvas: trivially free
		assert_bool(el.building_hit(t, at)).is_false()
		assert_vector(Vector2(board.tower_at_screen(o + at))) \
			.is_equal(Vector2(BoardView.OFF_BOARD))
		checked += 1
	assert_int(checked).override_failure_message("no empty neighbour centre under the canvas") \
		.is_greater(0)


# --- 4. a key without art draws today's marker ----------------------------------------------------------

func test_a_tower_without_art_keeps_the_marker_and_the_letter_plate_pick() -> void:
	var cell := _land(0)
	var t := _build(HARP, cell)
	var el := _game.board.entity_layer
	assert_object(el.figure_card(t)).is_null()
	var view := _game.board.view
	var k := view.figure_scale(t.centre)
	var a := el.tower_anchor(cell)
	var plate := EntityLayer.LETTER_PLATE
	assert_bool(el.building_hit(t, a + plate.position * k + plate.size * k * 0.5)).is_true()
	assert_bool(el.building_hit(t, a + plate.position * k - Vector2(3, 3))).is_false()
	assert_vector(Vector2(_game.board.tower_at_screen(view.origin() + a))).is_equal(Vector2(cell))
	assert_vector(el.muzzle_anchor(t)).is_equal(a)


func test_a_tower_without_art_draws_the_plate_and_the_letter_not_a_plinth() -> void:
	var cell := _land(0)
	var t := _build(HARP, cell)
	var b := await _spy_board()
	assert_array(b.spy.plates).is_equal([t.id])
	assert_array(b.spy.letters).contains([t.def.glyph])
	assert_array(b.spy.plinths).is_empty()
	assert_array(b.spy.cards).is_empty()


# --- 5. posts and barricades have no plinth ---------------------------------------------------------------

func test_a_post_has_no_plinth_and_a_tower_beside_it_has() -> void:
	var post_cell := _land(0)
	var tower_cell := _land(POST_CELL_OFFSET)
	_build(RIFLE, tower_cell)
	var post := _build(RIFLE, post_cell)
	post.post = true  # the snapshot record poked into a reserve post of two men
	post.crew = 2
	var b := await _spy_board()
	assert_array(b.spy.plinths).is_equal([tower_cell])
	# the tower's card and the two men (LT-251: no pole lantern): 1 + 2 cards
	assert_int(b.spy.cards.size()).is_equal(3)
	var board := _game.board
	assert_vector(Vector2(board.tower_at_screen(board.view.origin() + b.spy.building_top(post_cell)))) \
		.is_equal(Vector2(BoardView.OFF_BOARD))  # posts are not picked as buildings


func _barricade_cell() -> Vector2i:
	var m := _game.sim.state.map
	for y in m.height:
		for x in m.width:
			if _game.sim.can_build_barricade(Vector2i(x, y)) == SimCommand.CommandResult.OK:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_a_barricade_has_no_plinth_and_its_hp_bar_is_above_its_card() -> void:
	var cell := _barricade_cell()
	assert_bool(cell.x >= 0).override_failure_message("no cell takes a barricade").is_true()
	assert_int(_game.commands.build_barricade(cell)).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	var board_rec: BarricadeRecord = _game.snapshot.barricades[0]
	var b := await _spy_board()
	assert_array(b.spy.plinths).is_empty()
	assert_int(b.spy.cards.size()).is_equal(1)
	var card: Rect2 = b.spy.cards[0]
	var el := _game.board.entity_layer
	var view := _game.board.view
	var k := view.figure_scale(board_rec.centre)
	# a point just above the card's top edge: only the HP bar covers it
	var above := Vector2(card.position.x + card.size.x * 0.5, card.position.y - 5.0 * k)
	assert_bool(el.barricade_hit(board_rec, above)).is_true()
	assert_bool(el.barricade_hit(board_rec, above + Vector2(0, -20.0 * k))).is_false()
	# a transparent corner of the card misses, an opaque pixel hits
	assert_bool(el.barricade_hit(board_rec, card.position + Vector2(2, 2))).is_false()
	assert_bool(el.barricade_hit(board_rec, card.get_center())).is_true()


# --- 6. the muzzle ------------------------------------------------------------------------------------------

func test_the_muzzle_anchor_is_the_arts_muzzle_pixel_at_both_zooms() -> void:
	var cell := _land(0)
	var t := _build(RIFLE, cell)
	var el := _game.board.entity_layer
	var view := _game.board.view
	for zoom: float in [1.0, 2.5]:
		if zoom > 1.0:
			_zoom(zoom)
		var foot := view.project(view.grid.centre(cell), view.cell_h(cell) + EntityLayer.PLINTH_H)
		var s := view.cells_to_px(view.figure_scale(t.centre)) / 160.0
		var want := foot + (Vector2(190, 80) - Vector2(160, 216)) * s
		assert_vector(el.muzzle_anchor(t)).override_failure_message("zoom %s" % zoom) \
			.is_equal_approx(want, Vector2(2, 2))
		assert_vector(el.muzzle_at(cell)).is_equal_approx(want, Vector2(2, 2))
		assert_float(el.muzzle_anchor(t).y).is_less(foot.y - 50.0 * s)


func test_a_branch_tower_shoots_from_its_own_l3_muzzle() -> void:
	var cell := _land(0)
	var t := _build(RIFLE, cell)
	t.level = 2
	t.branch = "a"  # snapshot record poked: the rifleman-l3a fixture has another muzzle
	var el := _game.board.entity_layer
	var s := _game.board.view.cells_to_px(_game.board.view.figure_scale(t.centre)) / 160.0
	var want := el.building_top(cell) + (Vector2(200, 50) - Vector2(160, 216)) * s
	assert_vector(el.muzzle_anchor(t)).is_equal_approx(want, Vector2(2, 2))


# --- 8. the figure order -----------------------------------------------------------------------------------

func test_a_tower_draws_before_an_enemy_at_equal_depth() -> void:
	var tower := [1.0, EntityLayer.Fig.TOWER, 5]
	var enemy := [1.0, EntityLayer.Fig.ENEMY, 0]
	assert_bool(EntityLayer.figure_before(tower, enemy)).is_true()
	assert_bool(EntityLayer.figure_before(enemy, tower)).is_false()
	assert_bool(EntityLayer.figure_before([0.5, EntityLayer.Fig.ENEMY, 0], tower)).is_true()


# --- LT-260: the draw-command budget per tower ------------------------------------------------

## What the figure layer issues for N towers: ONE plinth batch (one triangle array, 0 commands
## per tower) before every card, and per tower only texture draws of its card's one atlas
## (notches, body, glow), so a tower is one batch of draws. Not countable as engine commands
## headless, so the structural guarantees are pinned: one _draw_plinths call, the batch holds
## every plinth, it comes before the first card, and every texture a tower draws is a region
## of c.atlas.
func test_n_towers_issue_one_plinth_batch_before_the_cards_and_one_atlas_each() -> void:
	var cells: Array[Vector2i] = [_land(0), _land(3), _land(6), _land(9)]
	for c in cells:
		_build(RIFLE, c)
	var b := await _spy_board()
	assert_int(b.spy.plinth_calls).is_equal(1)
	assert_int(b.spy.plinths.size()).is_equal(cells.size())
	assert_int(b.spy.cards.size()).is_equal(cells.size())
	assert_str(b.spy.events[0]).is_equal("plinths")
	assert_int(b.spy.events.count("plinths")).is_equal(1)
	assert_int(b.spy.events.find("plinths")).is_less(b.spy.events.find("card"))
	var c := _art.card(RIFLE)
	assert_int(b.spy.solid_cards.size()).is_equal(cells.size())  # one notch each at level 0
	for sc in b.spy.solid_cards:
		assert_object(sc).is_same(c)
	assert_object(c.atlas).is_not_null()
	for tex: Texture2D in [c.texture, c.glow, c.white, c.dot]:
		assert_object((tex as AtlasTexture).atlas).is_same(c.atlas)


func test_an_unpacked_card_notch_falls_back_to_a_plain_rect() -> void:
	_art = BuildingArt.new(ART_DIR, false)
	_game.board.entity_layer.art = _art
	_build(RIFLE, _land(0))
	var b := await _spy_board()
	var c := _art.card(RIFLE)
	assert_object(c.white).is_null()
	assert_int(b.spy.solid_cards.size()).is_equal(1)
	assert_object(b.spy.solid_cards[0]).is_same(c)


# --- the plinth cache (S10) -----------------------------------------------------------------------------------

func test_plinth_faces_are_cached_while_the_camera_is_still_and_rebuilt_after_a_pan() -> void:
	var el := _game.board.entity_layer
	var view := _game.board.view
	var cell := _land(0)
	var other := _land(3)
	var f1 := el.plinth_faces(cell)
	var g1 := el.plinth_faces(other)
	assert_bool(is_same(f1, el.plinth_faces(cell))).is_true()
	assert_bool(is_same(el.plinth_top(cell), el.plinth_top(cell))).is_true()
	var corner := f1[0][0]
	var other_corner := g1[0][0]
	view.set_target(view.proj.target + Vector2(0.5, 0), view.proj.distance)
	# the first read after the pan sees the new camera; `other` was cached for the old one and
	# must not be served stale
	assert_vector(el.plinth_faces(cell)[0][0]).is_not_equal(corner)
	assert_vector(el.plinth_faces(other)[0][0]).is_not_equal(other_corner)


# --- LT-251: the post men's night halo ---------------------------------------------------------------

const LANTERN_PX := Vector2i(10, 20)  ## the lit pixel of the test glow layer (canvas 40x80)


## The fixture post man has no glow layer: give him one lit pixel, so his lantern is LANTERN_PX.
func _give_lantern() -> BuildingArt.Card:
	var img := Image.create(40, 80, false, Image.FORMAT_RGBA8)
	img.set_pixelv(LANTERN_PX, Color(1, 1, 1, 1))
	var man := _art.card(BuildingArt.KEY_POST_MAN)
	man.glow = ImageTexture.create_from_image(img)
	man._glow_point = Vector2(INF, INF)
	return man


func test_the_halo_colour_is_the_attack_colour_clamped_to_one_times_the_gain() -> void:
	_game.lighting.night = 1.0
	var h := _game.board.entity_layer._halo_color(Color(2.0, 0.5, 0.0))
	assert_float(h.r).is_equal_approx(1.0 * EntityLayer.POST_HALO_GAIN, 0.001)
	assert_float(h.g).is_equal_approx(0.5 * EntityLayer.POST_HALO_GAIN, 0.001)
	assert_float(h.b).is_equal_approx(0.0, 0.001)


func test_the_halo_alpha_is_the_day_value_by_day_and_one_at_full_night() -> void:
	var layer: EntityLayer = _game.board.entity_layer
	_game.lighting.night = 0.0
	assert_float(layer._halo_color(Color.WHITE).a).is_equal_approx(EntityLayer.POST_HALO_DAY, 0.001)
	_game.lighting.night = 1.0
	assert_float(layer._halo_color(Color.WHITE).a).is_equal_approx(1.0, 0.001)


func test_each_man_gets_one_halo_at_night() -> void:
	_give_lantern()
	var night: Array = await _post_frame(3, 1.0)
	assert_int((night[0] as SpyBoard).spy.halo_at.size()).is_equal(3)
	for c in (night[0] as SpyBoard).spy.halo_col:
		assert_float(c.a).is_equal_approx(1.0, 0.001)


func test_no_man_gets_a_halo_by_day() -> void:
	_give_lantern()
	var day: Array = await _post_frame(3, 0.0)
	assert_int((day[0] as SpyBoard).spy.cards.size()).is_equal(3)
	assert_int((day[0] as SpyBoard).spy.halo_at.size()).is_equal(0)


func test_the_halo_radius_is_the_cell_fraction_scaled_with_the_figure() -> void:
	_give_lantern()
	var r := await _post_frame(2, 1.0)
	var b: SpyBoard = r[0]
	var k := _game.board.view.figure_scale((r[1] as TowerRecord).centre)
	var want := _game.board.view.cells_to_px(EntityLayer.POST_HALO_CELLS * k)
	assert_int(b.spy.halo_radius.size()).is_equal(2)
	for rad in b.spy.halo_radius:
		assert_float(rad).is_equal_approx(want, 0.001)


func test_the_halo_is_centred_on_the_lantern_of_each_man() -> void:
	var man := _give_lantern()
	var r := await _post_frame(2, 1.0)
	var b: SpyBoard = r[0]
	var k := _game.board.view.figure_scale((r[1] as TowerRecord).centre)
	assert_int(b.spy.halo_at.size()).is_equal(2)
	for i in 2:
		var want: Vector2 = b.spy.feet[i] \
			+ (Vector2(LANTERN_PX) + Vector2(0.5, 0.5) - man.foot) * b.spy.card_scale(man, k)
		assert_vector(b.spy.halo_at[i]).is_equal_approx(want, Vector2(0.01, 0.01))


func test_lantern_anchor_is_the_foot_plus_the_glow_offset_at_card_scale() -> void:
	var man := _give_lantern()
	var layer: EntityLayer = _game.board.entity_layer
	var foot := Vector2(100, 200)
	var k := 1.5
	var want := foot + (man.glow_point() - man.foot) * layer.card_scale(man, k)
	assert_vector(layer.lantern_anchor(man, foot, k)).is_equal_approx(want, Vector2(0.001, 0.001))
	assert_vector(layer.lantern_anchor(man, foot, k)).is_not_equal(foot)


func test_a_post_man_without_a_glow_layer_gets_no_halo() -> void:
	assert_object(_art.card(BuildingArt.KEY_POST_MAN).glow).is_null()
	var r := await _post_frame(2, 1.0)
	assert_int((r[0] as SpyBoard).spy.cards.size()).is_equal(2)
	assert_int((r[0] as SpyBoard).spy.halo_at.size()).is_equal(0)
