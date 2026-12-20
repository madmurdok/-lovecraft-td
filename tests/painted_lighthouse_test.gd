class_name PaintedLighthouseTest
extends GdUnitTestSuite
## LT-243 (docs/design/LT-242-lighthouse-look.md §2, §4.2, §5, §6): the painted lighthouse
## (LighthouseLook.PAINTED). The card stands on the taller plinth with its foot pixel (sprite.json
## `anchor`) at the centre, the additive night layer shows only at night, the look has no 3D
## shaft, the shipped beam apex (economy beam.apex_north_cells) is the value the art asks for, and
## in a running game the drawn beam's apex lands on the painted lamp pixel on screen at zoom 1
## and the maximum zoom. Expected values come from sprite.json and the camera, not from
## Lighthouse3D's own formulas.

const ART_META := "res://assets/lighthouse/sprite.json"
const EPS := 1e-4
const LAMP_PX := 2.0  ## base px: the apex may miss the lamp pixel by this much on screen

var _grid := HexGrid.new(6, 6)
var _vp: SubViewport
var _game: Game


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


## sprite.json (brushwork schema 2), read directly: the shipped PNG's png[0] entry gives canvas,
## anchor and lantern (px, y down); px_per_cell is the painting contract's (LT-242 §6).
func _art() -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART_META))
	var png: Dictionary = d.png[0]
	return {"canvas": Vector2(png.px[0], png.px[1]),
		"anchor": Vector2(png.anchor_px[0], png.anchor_px[1]),
		"lantern": Vector2(png.points_px.lantern[0], png.points_px.lantern[1]),
		"ppc": float(BuildingArt.PX_PER_CELL)}


## §4.2: the apex (cells north of the centre) under the painted lamp at `tilt_deg`: the lamp is
## (anchor.y - lantern.y) / px_per_cell up the card, a vertical point plinth + that / sin(tilt)
## above the centre (§2), seen down the camera's tilt from vertical.
func _apex_from_art(tilt_deg: float) -> float:
	var a := _art()
	var t := deg_to_rad(tilt_deg)
	var lamp_h: float = (a.anchor.y - a.lantern.y) / a.ppc
	return (LighthouseBuilder.PLINTH_H * 2.0 + lamp_h / sin(t)) * tan(t)


func _painted() -> Lighthouse3D:
	var cells: Array[Vector2i] = [Vector2i(2, 2), Vector2i(3, 2), Vector2i(3, 1), Vector2i(2, 3)]
	var centre := Vector2.ZERO
	for c in cells:
		centre += _grid.centre(c)
	centre /= cells.size()
	var lh := Lighthouse3D.new()
	lh.look = LighthouseLook.PAINTED
	add_child(lh)
	auto_free(lh)
	lh.build(_grid, cells, centre)
	return lh


## The card's local point (its node's frame, billboard axes) of image pixel `px`.
func _card_local(card: MeshInstance3D, px: Vector2) -> Vector2:
	var q := card.mesh as QuadMesh
	return Vector2(-q.size.x * 0.5 + px.x / _art().ppc + q.center_offset.x,
		q.size.y * 0.5 - px.y / _art().ppc + q.center_offset.y)


# --- the shipped apex is the art's -----------------------------------------------------------

## LT-248: the shipped value is the shipped map's: the apex lands on the terrace under it, so
## s = (lamp height - h) x tan(tilt), h the surface height (TerraceBuilder.height_at) of the cell
## at centre - (0, s), refitted until h stops changing.
func test_the_shipped_apex_north_cells_is_the_value_the_art_asks_for() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var tilt := BoardProjection.DEFAULT_TILT
	var t := deg_to_rad(tilt)
	var flat := _apex_from_art(tilt)
	var m: MapDef = r.config.map
	var centre := m.lighthouse_centre()
	var ground := func(p: Vector2) -> float: return TerraceBuilder.height_at(m, m.grid.cell_at(p))
	var want := flat
	var h := 0.0
	for i in 4:
		h = ground.call(centre + Vector2(0.0, -want))
		want = (flat / tan(t) - h) * tan(t)  # flat / tan(t): the lamp's height
	assert_float(h).is_greater(0.1)  # the apex stands on a terrace, else this pins nothing new
	assert_float(want).is_greater(0.5)
	assert_float(r.config.economy.beam.apex_north_cells).override_failure_message(
		"economy beam.apex_north_cells %s, sprite.json on the shipped map asks for %s: re-set it" % [
			r.config.economy.beam.apex_north_cells, want]).is_equal_approx(want, 0.01)
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED, tilt, ground, centre)) \
		.is_equal_approx(want, EPS)
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED)).is_equal_approx(flat, EPS)
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PROCEDURAL)).is_equal(0.0)


# --- the card on its plinth ------------------------------------------------------------------

func test_the_card_foot_stands_on_the_doubled_plinth_at_the_centre() -> void:
	var lh := _painted()
	var top := LighthouseBuilder.PLINTH_H * 2.0
	var hi := -INF
	for v in (lh.get_node("Plinth") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		hi = maxf(hi, v.y)
	assert_float(hi).is_equal_approx(top, EPS)
	assert_float(lh.plinth_top()).is_equal_approx(top, EPS)
	var visual := lh.get_node("Visual") as Node3D
	assert_bool(visual.position.is_equal_approx(Vector3(0.0, top, 0.0))).override_failure_message(
		"Visual at %s" % visual.position).is_true()
	var card := lh.get_node("Visual/Card") as MeshInstance3D
	var a := _art()
	assert_bool((card.mesh as QuadMesh).size.is_equal_approx(a.canvas / a.ppc)).is_true()
	var foot := _card_local(card, a.anchor)
	assert_bool(foot.is_equal_approx(Vector2.ZERO)).override_failure_message(
		"anchor pixel at card-local %s" % foot).is_true()
	assert_bool(card.position.is_equal_approx(Vector3.ZERO)).is_true()
	var m := card.material_override as StandardMaterial3D
	assert_int(m.billboard_mode).is_equal(BaseMaterial3D.BILLBOARD_ENABLED)


func test_the_painted_look_has_no_shaft_lens_bars_or_3d_beams() -> void:
	var lh := _painted()
	assert_bool(lh.is_built()).is_true()
	assert_bool(lh.has_shaft()).is_false()
	assert_bool(lh.has_node("Beams")).is_false()
	lh.set_beam_angles(PackedFloat32Array([0.3, 1.2]))  # no-ops, nothing to turn
	lh.set_beam_size(0.3, 10.0)
	assert_bool(lh.has_node("Beams")).is_false()


# --- the night layer -------------------------------------------------------------------------

func test_the_night_glow_layer_is_additive_and_shows_with_the_night() -> void:
	var lh := _painted()
	var glow := lh.get_node("Visual/Glow") as MeshInstance3D
	var gm := glow.material_override as StandardMaterial3D
	assert_int(gm.blend_mode).is_equal(BaseMaterial3D.BLEND_MODE_ADD)
	var cq := (lh.get_node("Visual/Card") as MeshInstance3D).mesh as QuadMesh
	var gq := glow.mesh as QuadMesh  # the night layer covers the card exactly
	assert_bool(gq.size.is_equal_approx(cq.size)).is_true()
	assert_bool(gq.center_offset.is_equal_approx(cq.center_offset)).is_true()
	assert_bool(glow.position.is_equal_approx(Vector3.ZERO)).is_true()
	assert_int(gm.billboard_mode).is_equal(BaseMaterial3D.BILLBOARD_ENABLED)
	var amb := Color(0.5, 0.45, 0.4)
	lh.apply_light(0.0, amb)
	assert_bool(glow.visible).is_false()
	lh.apply_light(0.6, amb)
	assert_bool(glow.visible).is_true()
	assert_float(gm.albedo_color.a).is_equal_approx(0.6, EPS)
	var card := (lh.get_node("Visual/Card") as MeshInstance3D).material_override as StandardMaterial3D
	var want := amb + LightLook.BEAM_COLOR * (Lighthouse3D.GLOW_K * 0.6)
	assert_float(card.albedo_color.r).is_equal_approx(want.r, EPS)
	assert_float(card.albedo_color.g).is_equal_approx(want.g, EPS)
	assert_float(card.albedo_color.b).is_equal_approx(want.b, EPS)
	lh.apply_light(0.0, amb)  # dawn
	assert_bool(glow.visible).is_false()


## LT-259: the glow is depth-tested, so an annex in front of the tower hides it; additive with
## render_priority 1 it still draws over its own coplanar card, and with nothing in front it shows.
func test_the_night_glow_is_depth_tested_and_still_draws_over_its_own_card() -> void:
	var lh := _painted()
	var glow := lh.get_node("Visual/Glow") as MeshInstance3D
	var gm := glow.material_override as StandardMaterial3D
	assert_bool(gm.no_depth_test).is_false()
	assert_int(gm.blend_mode).is_equal(BaseMaterial3D.BLEND_MODE_ADD)
	assert_int(gm.render_priority).is_equal(1)
	lh.apply_light(0.6, Color(0.5, 0.45, 0.4))  # night, nothing in front: the glow still shows
	assert_bool(glow.visible).is_true()
	assert_float(gm.albedo_color.a).is_equal_approx(0.6, EPS)


# --- the drawn apex on the painted lamp (in a game) ------------------------------------------

## The screen points (base px) of the drawn beam's apex (the light's origin on the ground) and of
## the lamp pixel on the billboard card (its node's origin + the camera's right/up axes).
func _apex_and_lamp() -> Array[Vector2]:
	_game.lighting._sync_beams()
	var proj := _game.board.view.proj
	var beam: PointLight2D = _game.lighting.beams[0]
	var apex := beam.position * _game.board.view.px_to_cells(1.0)
	var card := _game.board_3d.lighthouse.get_node("Visual/Card") as MeshInstance3D
	var b := proj.camera_transform().basis
	var l := _card_local(card, _art().lantern)
	var lamp := card.global_position + b.x * l.x + b.y * l.y
	# LT-248: the flat beam lies on the terrain, so its apex is drawn at the surface height there
	var h := _game.board.view.surface_h(apex)
	return [proj.to_screen(Vector3(apex.x, h, apex.y)), proj.to_screen(lamp)]


func _start_game() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7)
	await get_tree().process_frame
	var lh := _game.board_3d.lighthouse
	assert_int(lh.look).is_equal(LighthouseLook.PAINTED)
	assert_bool(lh.is_built()).is_true()
	assert_float(_game.board.view.proj.tilt_deg).is_equal(BoardProjection.DEFAULT_TILT)


## §4.2 with the lamp on the camera's axis (screen centre), where the projection's orthographic
## approximation is exact: the apex lands on the lamp pixel at zoom 1 and 2.5. Pins the shipped s,
## the card's placement and the drawn apex together.
func test_the_drawn_beam_apex_lands_on_the_lamp_seen_on_the_camera_axis() -> void:
	await _start_game()
	var view := _game.board.view
	var d1 := view.proj.distance
	var t := deg_to_rad(view.proj.tilt_deg)
	var m := _game.snapshot.map
	var centre := view.proj.to_screen(Vector3(m.lighthouse_centre().x, 0.0,
		m.lighthouse_centre().y))
	for dist: float in [d1, d1 / BoardCamera.ZOOM_MAX]:
		# the lamp's world point does not depend on the camera's target (only on its axes)
		var card := _game.board_3d.lighthouse.get_node("Visual/Card") as MeshInstance3D
		var b := view.proj.camera_transform().basis
		var l := _card_local(card, _art().lantern)
		var lamp := card.global_position + b.x * l.x + b.y * l.y
		view.set_target(Vector2(lamp.x, lamp.z - lamp.y * tan(t)), dist)
		var got := _apex_and_lamp()
		assert_float(got[1].distance_to(view.proj.viewport_size * 0.5)).is_less(0.5)
		assert_float(got[0].distance_to(got[1])).override_failure_message(
			"distance %s: apex %s, lamp %s" % [dist, got[0], got[1]]).is_less_equal(1.0)
	# the apex is not the centre's screen point, else this pins nothing
	centre = view.proj.to_screen(Vector3(m.lighthouse_centre().x, 0.0, m.lighthouse_centre().y))
	assert_float(_apex_and_lamp()[0].distance_to(centre)).is_greater(10.0)


## LT-242 §5 acceptance "the 2D beam apex projects to the lamp pixel", at the game's own framing.
## A fixed apex_north_cells is exact only on the camera axis (orthographic approximation, §2);
## off the screen centre the fov-20 perspective puts the apex ~10 base px from the lamp at zoom 1
## and ~24 px at zoom 2.5 (default map, seed 7; about a third of a cell at either zoom). Owner,
## LT-243 2026-12-12: "Принять смещение (Recommended)". The bounds keep headroom over those
## numbers and still fail at s=0 (apex at the plinth centre, over two cells below the lamp).
const APEX_FRAMED_PX_ZOOM_1 := 12.0
const APEX_FRAMED_PX_ZOOM_MAX := 28.0


func test_the_drawn_beam_apex_lands_near_the_painted_lamp_at_zoom_1_and_the_maximum() -> void:
	await _start_game()
	var cam := _game.board.camera
	var got := _apex_and_lamp()
	assert_float(got[0].distance_to(got[1])).override_failure_message(
		"zoom %s: apex %s, lamp %s" % [cam.zoom, got[0], got[1]]).is_less_equal(APEX_FRAMED_PX_ZOOM_1)
	cam.zoom_by(BoardCamera.ZOOM_MAX, got[1], false)  # zoom in at the lamp, no ease
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_MAX, EPS)
	got = _apex_and_lamp()
	assert_float(got[0].distance_to(got[1])).override_failure_message(
		"zoom %s: apex %s, lamp %s" % [cam.zoom, got[0], got[1]]).is_less_equal(APEX_FRAMED_PX_ZOOM_MAX)


## The same bound at night, the framing where the beam shows: the side panel closes (V is the
## whole play area) and the camera fits the map's centre, so the lighthouse (far east on the default
## map) sits further off the screen centre than by day and the perspective offset grows. Measured
## in this fixture (default map, seed 7): 24.2 px at zoom 1, 60.7 px at zoom 2.5 (about 0.7 cell);
## in a real window, where the camera may stand panned toward the lighthouse, 16.4 and 44.7 px.
## Owner, LT-243 2026-12-13: "Принять и ночное смещение (Recommended)" (shown 16.4 / 44.7 px in a
## real window) and "Принять, посмотрим на настоящем маяке (Recommended)" (for the 24 / 61 px
## fixture measurement; re-check with the real BRU-125 art). The bounds keep headroom
## over the fixture's numbers and still fail at s=0 (apex at the plinth centre, over two cells,
## ~100 px, below the lamp). Night framing as the game produces it: call the wave, let the night
## fall, V without the panel (GameUiContext.set_board_visible_rect), ease to the fit.
const APEX_NIGHT_PX_ZOOM_1 := 28.0
const APEX_NIGHT_PX_ZOOM_MAX := 68.0


func test_the_drawn_beam_apex_lands_near_the_painted_lamp_in_the_night_framing() -> void:
	await _start_game()
	_game.commands.call_wave()
	for i in 30:
		await get_tree().process_frame
	assert_float(_game.lighting.night).is_greater(0.0)
	var cam := _game.board.camera
	var day_v := BoardView.play_rect()
	day_v.end.x = SidePanel.panel_rect().position.x
	cam.set_visible_rect(day_v)
	cam.set_visible_rect(BoardView.play_rect())
	for i in 20:  # the ease to the new V's fit
		cam.tick(0.1, Vector2.ZERO, false)
	assert_float(cam.zoom).is_equal_approx(1.0, EPS)
	var got := _apex_and_lamp()
	assert_float(got[0].distance_to(got[1])).override_failure_message(
		"night zoom %s: apex %s, lamp %s" % [cam.zoom, got[0], got[1]]).is_less_equal(APEX_NIGHT_PX_ZOOM_1)
	cam.zoom_by(BoardCamera.ZOOM_MAX, got[1], false)
	assert_float(cam.zoom).is_equal_approx(BoardCamera.ZOOM_MAX, EPS)
	got = _apex_and_lamp()
	assert_float(got[0].distance_to(got[1])).override_failure_message(
		"night zoom %s: apex %s, lamp %s" % [cam.zoom, got[0], got[1]]).is_less_equal(APEX_NIGHT_PX_ZOOM_MAX)


# --- the lighthouse pick (commit 6b93900) -----------------------------------------------------

const PICK_ALPHA := 0.25  ## the shipped threshold (Lighthouse3D.PICK_ALPHA); pixels near it are skipped
const PICK_SKIP := 0.1
const NEIGHBOURS: Array[Vector2i] = [Vector2i(25, 6), Vector2i(25, 5), Vector2i(24, 7)]
## Cells in front of the lighthouse (default map) whose ground the plinth's image would cover.
const FRONT_NEIGHBOURS: Array[Vector2i] = [Vector2i(23, 9), Vector2i(24, 10)]


## The card's art as an image, loaded as the game loads it (the PNG is an imported resource).
func _card_image() -> Image:
	return (load(Lighthouse3D.ART_BODY) as Texture2D).get_image()


## The screen point (base px) where art pixel `px` is drawn: its node's origin + the camera's axes.
func _card_screen(px: Vector2) -> Vector2:
	var card := _game.board_3d.lighthouse.get_node("Visual/Card") as MeshInstance3D
	var b := _game.board.view.proj.camera_transform().basis
	var l := _card_local(card, px)
	return _game.board.view.proj.to_screen(card.global_position + b.x * l.x + b.y * l.y)


## The 4 px buckets that hold a screen point of any opaque art pixel (stride 4): the card's cover.
func _card_cover(img: Image) -> Dictionary:
	var cover := {}
	var size: Vector2 = _art().canvas
	for y in range(0, int(size.y), 4):
		for x in range(0, int(size.x), 4):
			if img.get_pixel(x, y).a >= PICK_ALPHA - PICK_SKIP:
				cover[Vector2i((_card_screen(Vector2(x + 0.5, y + 0.5)) / 4.0).floor())] = true
	return cover


func _near_card(cover: Dictionary, p: Vector2) -> bool:
	var k := Vector2i((p / 4.0).floor())
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if cover.has(k + Vector2i(dx, dy)):
				return true
	return false


func _no_misses(bad: Array[String], tag: String) -> void:
	assert_array(bad).override_failure_message("%s: %d wrong picks, first: %s" % [
		tag, bad.size(), bad.slice(0, 3)]).is_empty()


## Opaque card pixels pick the lighthouse; transparent ones, above the foot, do not.
func _check_card_pixels(img: Image, tag: String) -> void:
	var lh: Vector2i = _game.snapshot.map.lighthouse
	var anchor: Vector2 = _art().anchor
	var ppc: float = _art().ppc
	var opaque := 0
	var clear := 0
	var bad: Array[String] = []
	for y in range(3, int(_art().canvas.y), 8):
		for x in range(3, int(_art().canvas.x), 8):
			var a := img.get_pixel(x, y).a
			if absf(a - PICK_ALPHA) <= PICK_SKIP:
				continue
			var p := _card_screen(Vector2(x + 0.5, y + 0.5))
			var got := _game.board.tower_at_screen(p)
			if a > PICK_ALPHA:
				opaque += 1
				if got != lh:
					bad.append("opaque (%d,%d) at %s picks %s" % [x, y, p, got])
			elif y < anchor.y - 2.0 * ppc:
				clear += 1
				if got == lh:
					bad.append("transparent (%d,%d) at %s picks the lighthouse" % [x, y, p])
	_no_misses(bad, tag)
	assert_int(opaque).is_greater(300)
	assert_int(clear).is_greater(100)


## The visible ground of a neighbouring cell, away from the card's pixels, picks no lighthouse.
func _check_neighbours(cover: Dictionary, tag: String) -> void:
	var view := _game.board.view
	var lh: Vector2i = _game.snapshot.map.lighthouse
	var box: Rect2 = _game.board_3d.lighthouse.screen_box(view.proj)
	var bad: Array[String] = []
	var in_box := 0
	for cell in NEIGHBOURS:
		var c := view.grid.centre(cell)
		var n := 0
		for i in range(-3, 4):
			for j in range(-3, 4):
				var g := c + Vector2(i, j) * 0.1
				var p := view.proj.to_screen(Vector3(g.x, view.cell_h(cell), g.y))
				if view.cell_at_screen(p) != cell or _near_card(cover, p):
					continue
				n += 1
				if box.has_point(p):
					in_box += 1
				if _game.board.tower_at_screen(p) == lh:
					bad.append("ground of %s at %s picks the lighthouse" % [cell, p])
		# the cell shows ground beside the card
		assert_int(n).override_failure_message("%s: samples of %s" % [tag, cell]).is_greater(8)
	# LT-248: the old rectangle covered ground of at least one neighbour (the trimmed c-1 card's
	# box no longer reaches every one of them, the 448 px placeholder's did)
	assert_int(in_box).override_failure_message("%s: neighbour samples inside the box" % tag).is_greater(0)
	_no_misses(bad, tag)


## LT-243/S14 gate: ground of a cell IN FRONT of the lighthouse that the plinth's image would
## cover (plinth_at) picks the cell, not the lighthouse.
func _check_front_ground(cover: Dictionary, tag: String) -> void:
	var view := _game.board.view
	var lh: Vector2i = _game.snapshot.map.lighthouse
	var node = _game.board_3d.lighthouse
	var bad: Array[String] = []
	for cell in FRONT_NEIGHBOURS:
		var c := view.grid.centre(cell)
		var n := 0
		for i in range(-3, 4):
			for j in range(-3, 4):
				var g := c + Vector2(i, j) * 0.1
				var p := view.proj.to_screen(Vector3(g.x, view.cell_h(cell), g.y))
				if view.cell_at_screen(p) != cell or _near_card(cover, p) or not node.plinth_at(view.proj, p):
					continue
				n += 1
				if _game.board.tower_at_screen(p) == lh:
					bad.append("front ground of %s at %s picks the lighthouse" % [cell, p])
		assert_int(n).override_failure_message("%s: plinth-covered samples of %s" % [tag, cell]).is_greater(0)
	_no_misses(bad, tag)


## The plinth's top face, where the card does not cover it, picks the lighthouse.
func _check_plinth(cover: Dictionary, tag: String) -> void:
	var view := _game.board.view
	var lh: Vector2i = _game.snapshot.map.lighthouse
	var top := LighthouseBuilder.PLINTH_H * 2.0
	var n := 0
	var bad: Array[String] = []
	for cell in _game.snapshot.map.lighthouse_cells():
		for off: Vector2 in [Vector2(0.15, 0.0), Vector2(-0.15, 0.0), Vector2(0.0, 0.2), Vector2(0.0, -0.2)]:
			var g := view.grid.centre(cell) + off
			var p := view.proj.to_screen(Vector3(g.x, top, g.y))
			if _near_card(cover, p):
				continue
			n += 1
			if _game.board.tower_at_screen(p) != lh:
				bad.append("plinth top of %s at %s does not pick the lighthouse" % [cell, p])
	_no_misses(bad, tag)
	assert_int(n).is_greater(0)


func test_the_painted_lighthouse_is_picked_on_its_opaque_pixels_and_plinth_not_on_the_ground_beside_it() -> void:
	await _start_game()
	var img := _card_image()
	var cam := _game.board.camera
	for zoom_in in [false, true]:
		if zoom_in:
			cam.zoom_by(BoardCamera.ZOOM_MAX, _card_screen(_art().lantern), false)
		var tag := "zoom %s" % cam.zoom
		var cover := _card_cover(img)
		_check_card_pixels(img, tag)
		_check_neighbours(cover, tag)
		_check_front_ground(cover, tag)
		_check_plinth(cover, tag)
