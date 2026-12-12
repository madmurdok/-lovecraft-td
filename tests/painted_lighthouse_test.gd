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


## sprite.json, read directly: canvas, anchor and lantern (px, y down), px_per_cell.
func _art() -> Dictionary:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ART_META))
	return {"canvas": Vector2(d.canvas[0], d.canvas[1]), "anchor": Vector2(d.anchor[0], d.anchor[1]),
		"lantern": Vector2(d.lantern[0], d.lantern[1]), "ppc": float(d.px_per_cell)}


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

func test_the_shipped_apex_north_cells_is_the_value_the_art_asks_for() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var want := _apex_from_art(BoardProjection.DEFAULT_TILT)
	assert_float(want).is_greater(0.5)
	assert_float(r.config.economy.beam.apex_north_cells).override_failure_message(
		"economy beam.apex_north_cells %s, sprite.json asks for %s: re-set it from the art" % [
			r.config.economy.beam.apex_north_cells, want]).is_equal_approx(want, 0.01)
	assert_float(Lighthouse3D.look_apex_north(LighthouseLook.PAINTED)).is_equal_approx(want, EPS)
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
	return [proj.to_screen(Vector3(apex.x, 0.0, apex.y)), proj.to_screen(lamp)]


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
