class_name LightingTest
extends GdUnitTestSuite
## LT-8: the lighting layer follows sim state (one light per tower, darkness in the board
## SubViewport plus the figure darkness on the Game, HUD outside it) and never changes the sim.

var _vp: SubViewport
var _game: Game
var _extra_vps: Array[SubViewport] = []  ## LT-92: viewports of games built inside a test


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7)
	await get_tree().process_frame


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	for v in _extra_vps:
		if is_instance_valid(v):
			v.queue_free()
	_extra_vps.clear()


func _buildable_cells(n: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var m := _game.sim.state.map
	for c in m.grid.cells():
		if out.size() < n and m.is_buildable(c):
			out.append(c)
	return out


func test_darkness_dims_world_canvas_but_not_the_ui_layer() -> void:
	var dark := _game.lighting.modulate_node
	# LT-128 §1 / LT-203: the darkness is the board SubViewport's; FigureDarkness darkens the
	# Game's canvas (the upright figures) by the same ambient
	assert_object(dark.get_parent()).is_same(_game.board_3d.viewport)
	var figs := _game.lighting.figure_darkness
	assert_object(figs).is_not_null()
	assert_object(figs.get_parent()).is_same(_game)
	assert_that(figs.color).is_equal(dark.color)
	assert_float(dark.color.v).is_less(1.0)
	assert_float(dark.color.v).is_greater(0.0)  # never total darkness
	assert_bool(_game.hud.get_parent() is CanvasLayer).is_true()


func test_every_night_step_darkens_both_canvases_and_the_sea_past_the_board() -> void:
	# LT-128 §1, §3.2 / LT-203: the figure darkness and Board3D's sea follow the ambient
	var l := _game.lighting
	for n: float in [1.0, 0.5, 0.0]:
		l.night = n
		l._apply_night()
		var amb := Lighting.ambient(n)
		assert_that(l.modulate_node.color).is_equal(amb)
		assert_that(l.figure_darkness.color).is_equal(amb)
		assert_that(_game.board_3d.sea_material.albedo_color) \
			.override_failure_message("night %s" % n).is_equal(BoardPalette.COLOR_WATER * amb)


func test_one_glow_point_per_tower_added_and_removed_with_it() -> void:
	_game.sim.state.gold = 100000
	var cells := _buildable_cells(2)
	for c in cells:
		assert_int(_game.commands.build("rifleman", c)).is_equal(SimCommand.CommandResult.OK)
	await get_tree().process_frame
	var pts := _game.lighting.tower_glow.points
	assert_int(pts.size()).is_equal(2)
	var t := _game.sim.tower_by_id(_game.sim.state.tower_at[cells[0]])
	var want := _game.board.view.ground(_game.board.view.grid.centre(cells[0]))
	assert_bool(pts.has(want)).is_true()
	_game.commands.sell(t.id)
	await get_tree().process_frame
	pts = _game.lighting.tower_glow.points
	assert_int(pts.size()).is_equal(1)
	assert_bool(pts.has(want)).is_false()


func test_every_tower_glows() -> void:
	_game.sim.state.gold = 1000000
	var n := 15  # LT-159: more than the old 12-light cap
	for c in _buildable_cells(n):
		_game.commands.build("rifleman", c)
	await get_tree().process_frame
	assert_int(_game.sim.state.towers.size()).is_equal(n)
	assert_int(_game.lighting.tower_glow.points.size()).is_equal(n)


## LT-159: the glow colour scales with night: black by day, linear in night, alpha 1, the
## warm lamp colour x energy x gain at full night; the layer wears it after every night step.
func test_tower_glow_colour_scales_with_night() -> void:
	var c0 := Lighting.tower_glow_color(0.0)
	assert_float(c0.r).is_equal(0.0)
	assert_float(c0.g).is_equal(0.0)
	assert_float(c0.b).is_equal(0.0)
	assert_float(c0.a).is_equal(1.0)
	var c1 := Lighting.tower_glow_color(1.0)
	var ch := Lighting.tower_glow_color(0.5)
	assert_float(c1.r).is_greater(0.0)
	assert_float(ch.r).is_equal_approx(c1.r * 0.5, 1e-5)
	assert_float(ch.g).is_equal_approx(c1.g * 0.5, 1e-5)
	assert_float(ch.b).is_equal_approx(c1.b * 0.5, 1e-5)
	assert_float(c1.r).is_equal_approx(
		LightLook.TOWER_LIGHT_COLOR.r * LightLook.TOWER_LIGHT_ENERGY * LightLook.TOWER_GLOW_GAIN, 1e-5)
	for n in [0.0, 0.3, 1.0]:
		_game.lighting.night = n
		_game.lighting._apply_night()
		assert_that(_game.lighting.tower_glow.modulate) \
			.override_failure_message("night %s" % n).is_equal(Lighting.tower_glow_color(n))
		if n > 0.0:  # by day it is also shown while the boot warm-up runs
			assert_bool(_game.lighting.tower_glow.visible).is_true()


## LT-159: the layer is the Lighting child right after SeaFog, with an ADD, UNSHADED material.
func test_tower_glow_layer_follows_sea_fog_and_is_additive_and_unshaded() -> void:
	var l := _game.lighting
	assert_int(l.tower_glow.get_index()).is_equal(l.fog.get_index() + 1)
	var m := l.tower_glow.material as CanvasItemMaterial
	assert_object(m).is_not_null()
	assert_int(m.blend_mode).is_equal(CanvasItemMaterial.BLEND_MODE_ADD)
	assert_int(m.light_mode).is_equal(CanvasItemMaterial.LIGHT_MODE_UNSHADED)


## LT-159: no cap, no per-tower light node: more towers than the old 12-light cap all glow,
## and the night lights are the beams, the lighthouse glow and the flare only.
func test_towers_add_no_point_lights_and_no_cap() -> void:
	_game.sim.state.gold = 1000000
	var n := 15
	for c in _buildable_cells(n):
		_game.commands.build("rifleman", c)
	await get_tree().process_frame
	assert_int(_game.lighting.tower_glow.points.size()).is_equal(n)
	assert_int(_game.lighting.tower_light_cells().size()).is_equal(n)
	var lights := 0
	for node in _game.lighting.find_children("*", "PointLight2D", true, false):
		lights += 1
	# beams + lighthouse glow + flare light (+ the warm light while it lives): none per tower
	assert_int(lights).is_equal(_game.lighting.beams.size() + 2 + (1 if _game.lighting.warm_light != null else 0))


## LT-30 §3.2 (LT-33 boundary rule): the beam turns with the sim's ticks at night, its
## rotation is the sim's direction at tick + alpha; frames without a tick do not turn it.
## LT-243: the axis angle is beam_angles (a sheared beam's rotation is not its axis).
func test_beam_rotates_over_time() -> void:
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	await get_tree().process_frame
	var before := _game.lighting.beam_angles[0]
	for i in 3:
		await get_tree().process_frame
	assert_float(_game.lighting.beam_angles[0]).is_equal(before)  # no sim tick: no turn
	for i in 10:
		_game.sim.step()
	await get_tree().process_frame
	var want := _game.sim.beam_directions(_game.clock.alpha())[0].angle()
	assert_float(_game.lighting.beam_angles[0]).is_equal_approx(want, 1e-5)
	assert_float(_game.lighting.beam_angles[0]).is_not_equal(before)


## LT-27 §4 (behaviour 15): day colour in BUILD, the night colour once the fade has run in a
## wave, and back to day at dawn; the lamp is dark by day.
func test_ambient_is_day_by_day_and_night_after_the_fade_at_night() -> void:
	var l := _game.lighting
	assert_int(_game.sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_float(l.night).is_equal(0.0)
	assert_that(l.modulate_node.color).is_equal(Lighting.AMBIENT_DAY)
	assert_bool(l.beam.visible).is_false()
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	l.ease_night(0.1)
	assert_float(l.night).is_between(0.01, 0.99)  # fading, not a jump
	l.ease_night(10.0)
	assert_float(l.night).is_equal(1.0)
	assert_that(l.modulate_node.color).is_equal(Lighting.AMBIENT_NIGHT)
	assert_bool(l.beam.visible).is_true()
	_game.sim.state.phase = SimEnums.Phase.BUILD
	GameFixture.sync(_game)
	l.ease_night(10.0)
	assert_that(l.modulate_node.color).is_equal(Lighting.AMBIENT_DAY)


## LT-58: one beam-texture pixel at radius frac d (0..1) and angle t * half_angle off the
## axis; returns the alpha with the pixel's own d and t (the shape is evaluated at pixel centres).
func _beam_px(tex: ImageTexture, half_angle: float, d_want: float, t_want: float) -> Dictionary:
	var img := tex.get_image()
	var half := LightLook.BEAM_TEX_SIZE * 0.5
	var ang := t_want * half_angle
	var px := Vector2i(int(half + cos(ang) * d_want * half), int(half + sin(ang) * d_want * half))
	var v := Vector2(px.x + 0.5 - half, px.y + 0.5 - half)
	return {"a": img.get_pixelv(px).a, "d": v.length() / half, "t": absf(v.angle()) / half_angle}


## LT-58 (behaviour 1): on the axis near the source the beam is at full brightness for its
## falloff, and nothing is lit outside the half-angle or behind the lighthouse.
func test_beam_texture_axis_is_bright_and_outside_the_cone_is_dark() -> void:
	var ha := 0.5
	var tex := Lighting._beam_texture(ha)
	var near := _beam_px(tex, ha, LightLook.BEAM_LAND + 0.1, 0.0)  # S26: lit from the landing on
	assert_float(near["a"]).is_equal_approx(pow(1.0 - near["d"], LightLook.BEAM_FALLOFF_POWER), 0.01)
	var out := _beam_px(tex, ha, 0.5, 1.3)
	assert_float(out["t"]).is_greater(1.0)
	assert_float(out["a"]).is_equal(0.0)
	var img := tex.get_image()
	assert_float(img.get_pixel(20, 128).a).is_equal(0.0)  # behind the source (x < centre)


## LT-248: the flat beam (no 3D shaft) is bright almost at its apex (fade over 0.01 of the reach),
## the shaft beam stays dark short of the landing point.
func test_flat_beam_is_bright_right_at_the_apex_and_the_shaft_beam_is_not() -> void:
	var ha := 0.5
	assert_float(LightLook.beam_value(0.01, 0.0, ha, false)).is_greater(0.5)
	assert_float(LightLook.beam_value(0.0, 0.0, ha, false)).is_equal_approx(0.0, 1e-6)
	assert_float(LightLook.beam_value(0.01, 0.0, ha, true)).is_equal_approx(0.0, 1e-6)


## LT-217 S26: the ground cone is dark at the base and full from the landing point (pure shape).
func test_beam_value_is_dark_at_the_base_and_full_from_the_landing_point() -> void:
	var ha := 0.5
	var dark_to := LightLook.BEAM_LAND * LightLook.BEAM_LAND_FADE
	for d: float in [0.02, 0.1, dark_to]:
		assert_float(LightLook.beam_value(d, 0.0, ha)).is_equal_approx(0.0, 1e-6)
	for d: float in [LightLook.BEAM_LAND, 0.5, 0.7]:
		assert_float(LightLook.beam_value(d, 0.0, ha)).is_equal_approx(
			pow(1.0 - d, LightLook.BEAM_FALLOFF_POWER), 1e-5)
	# Between the two it fades in: strictly between dark and the plain shape.
	var mid := (dark_to + LightLook.BEAM_LAND) * 0.5
	var v := LightLook.beam_value(mid, 0.0, ha)
	assert_float(v).is_greater(0.0)
	assert_float(v).is_less(pow(1.0 - mid, LightLook.BEAM_FALLOFF_POWER))


## LT-217 S26: the texture the 2D light uses has the same dark base and full landing.
func test_beam_texture_is_dark_at_the_base_and_full_from_the_landing_point() -> void:
	var ha := 0.5
	var tex := Lighting._beam_texture(ha)
	var base := _beam_px(tex, ha, 0.1, 0.0)
	assert_float(base["a"]).is_equal(0.0)
	var land := _beam_px(tex, ha, LightLook.BEAM_LAND + 0.05, 0.0)
	assert_float(land["a"]).is_equal_approx(pow(1.0 - land["d"], LightLook.BEAM_FALLOFF_POWER), 0.01)
	assert_float(land["a"]).is_greater(0.3)


## LT-58 (behaviour 2): the edge band is solid up to BEAM_FILL_EDGE_START plus the rim, so
## at t in 0.6..0.9 it is at least the fill ramp from the constant (and clearly above the
## pre-change soft ramp that started at 0.55 with no rim).
func test_beam_texture_edge_band_is_brighter_than_the_old_soft_ramp() -> void:
	var ha := 0.5
	var tex := Lighting._beam_texture(ha)
	var old_ramp_start := 0.55  # pre-LT-58 value of BEAM_FILL_EDGE_START, no rim
	for t_want in [0.65, 0.75, 0.85]:
		var p := _beam_px(tex, ha, 0.5, t_want)
		var radial := pow(1.0 - p["d"], LightLook.BEAM_FALLOFF_POWER)
		var profile: float = p["a"] / radial
		var fill := 1.0 - smoothstep(LightLook.BEAM_FILL_EDGE_START, 1.0, p["t"])
		var old := 1.0 - smoothstep(old_ramp_start, 1.0, p["t"])
		assert_float(profile).is_greater_equal(fill - 0.02)
		assert_float(profile).is_greater(old + 0.1)


## LT-58 (behaviour 2b): the rim lifts the falloff zone (t 0.8..1.0), so near the edge the
## texture is brighter than the plain smoothstep edge times the length falloff.
func test_beam_texture_rim_widens_the_solid_cone_near_the_edge() -> void:
	var ha := 0.5
	var tex := Lighting._beam_texture(ha)
	var p := _beam_px(tex, ha, 0.5, 0.9)
	var plain := (1.0 - smoothstep(LightLook.BEAM_FILL_EDGE_START, 1.0, p["t"])) \
		* pow(1.0 - p["d"], LightLook.BEAM_FALLOFF_POWER)
	assert_float(p["a"]).is_greater(plain + 0.02)


## LT-58 (behaviour 3): the far end (d = 0.8, on the axis) is brighter than the pre-LT-58
## length falloff gave.
func test_beam_texture_far_end_is_brighter_than_the_old_falloff() -> void:
	var ha := 0.5
	var tex := Lighting._beam_texture(ha)
	var old_falloff_power := 0.8  # pre-LT-58 shape: pow(1 - d, 0.8)
	var far := _beam_px(tex, ha, 0.8, 0.0)
	assert_float(far["a"]).is_greater(pow(1.0 - far["d"], old_falloff_power) + 0.02)


## LT-58 (behaviour 4): beam energy is BEAM_ENERGY * night (2.6 at full night).
func test_beam_energy_is_beam_energy_times_night() -> void:
	assert_float(Lighting.BEAM_ENERGY).is_equal(2.6)
	var l := _game.lighting
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	l.ease_night(10.0)
	assert_float(l.night).is_equal(1.0)
	for b: PointLight2D in l.beams:
		assert_float(b.energy).is_equal_approx(Lighting.BEAM_ENERGY, 1e-5)
	l.night = 0.5
	l._apply_night()
	for b: PointLight2D in l.beams:
		assert_float(b.energy).is_equal_approx(Lighting.BEAM_ENERGY * 0.5, 1e-5)


## LT-152: the glow falloff as shipped (LightLook.GLOW_STOPS [0,1], [0.5,0.45], [1,0],
## linear between), read through glow_value, which FigureLight and the glow texture share.
func test_glow_value_follows_the_shipped_falloff() -> void:
	var want := {0.0: 1.0, 0.25: 0.725, 0.5: 0.45, 0.75: 0.225, 1.0: 0.0, 1.5: 0.0}
	for t: float in want:
		assert_float(LightLook.glow_value(t)).override_failure_message("t %s" % t) \
			.is_equal_approx(want[t], 1e-5)


## LT-152: the drawn glow texture (the tower lights' and lighthouse glow's picture) is a radial
## gradient whose offset is t = distance / radius (fill from the centre to the top edge): the
## gradient has the falloff, 0.45 at half the radius. (A texture image is unavailable headless.)
func test_glow_texture_gradient_follows_the_glow_stops() -> void:
	var tex := Lighting._glow_texture()
	assert_int(tex.fill).is_equal(GradientTexture2D.FILL_RADIAL)
	assert_vector(tex.fill_from).is_equal(Vector2(0.5, 0.5))
	assert_vector(tex.fill_to).is_equal(Vector2(0.5, 0.0))
	var g := tex.gradient
	for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var px := g.sample(t)
		assert_float(px.a).override_failure_message("t %s" % t) \
			.is_equal_approx(LightLook.glow_value(t), 1e-4)
		assert_float(px.r).is_equal_approx(px.a, 1e-4)
	assert_float(g.sample(0.5).a).is_equal_approx(0.45, 1e-4)


## LT-152: the tower lamp's tint: the light node carries the shipped warm colour, and the
## figure lamp (FigureLight) adds that colour x energy: the channels of its extra gain at a
## lamp are in the ratio of the colour (g/r = 0.78, b/r = 0.48), whatever the glow under it.
func test_tower_lamp_colour_is_the_shipped_warm_tint_in_the_light_and_in_figure_light() -> void:
	_game.sim.state.gold = 100000
	var c := _buildable_cells(1)[0]
	assert_int(_game.commands.build("rifleman", c)).is_equal(SimCommand.CommandResult.OK)
	await get_tree().process_frame
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.lighting.ease_night(10.0)
	var layer := _game.lighting.tower_glow
	assert_int(layer.points.size()).is_equal(1)
	# LT-159: the glow sprite's colour carries the warm tint (x energy x night x gain)
	assert_float(layer.modulate.g / layer.modulate.r).is_equal_approx(0.78, 0.001)
	assert_float(layer.modulate.b / layer.modulate.r).is_equal_approx(0.48, 0.001)
	var p := _game.board.view.grid.centre(c)
	var fl := FigureLight.new()
	assert_bool(fl.prepare(_game.lighting)).is_true()
	var with := fl.gain(p)
	var saved := layer.points.duplicate()
	layer.points = PackedVector2Array()  # the same scene with the lamp taken away; no frame runs in between
	var base := FigureLight.new()
	assert_bool(base.prepare(_game.lighting)).is_true()
	var without := base.gain(p)
	layer.points = saved
	var amb := _game.lighting.modulate_node.color  # the gain is (ambient + sum L) / ambient
	var dr := (with.r - without.r) * amb.r
	assert_float(dr).is_greater(0.1)  # else the ratios below read noise
	assert_float((with.g - without.g) * amb.g / dr).is_equal_approx(0.78, 0.01)
	assert_float((with.b - without.b) * amb.b / dr).is_equal_approx(0.48, 0.01)


# ---- LT-92: the WarmLight (docs/design/LT-92-startup-frames.md, edit map 2 and 4) --------


## A game whose Lighting has not processed a frame yet (no await after it is added), so the
## warm-up frame count starts at zero. Driven by hand: Lighting._process(0.0) is one frame.
func _fresh_game() -> Game:
	var r := ConfigLoader.load_dir("res://data")
	var vp := GameFixture.make_viewport(self)
	_extra_vps.append(vp)
	return GameFixture.make_game(vp, r.config, 7)


## The light's rect in the Lighting's (board-local) space: texture size x scale, centred.
func _rect_of(l: PointLight2D) -> Rect2:
	var side := l.texture.get_width() * l.texture_scale
	return Rect2(l.position - Vector2(side, side) / 2.0, Vector2(side, side))


func test_warm_light_exists_on_the_first_frame_and_gives_no_light() -> void:
	var g := _fresh_game()
	var wl := g.lighting.warm_light
	assert_object(wl).is_not_null()
	assert_str(wl.name).is_equal("WarmLight")
	assert_object(wl.get_parent()).is_same(g.lighting)
	assert_bool(wl.visible).is_false()  # LT-123: hidden for the first UNLIT_FRAMES frames
	assert_float(wl.energy).is_equal(Lighting.WARM_ENERGY)
	assert_float(wl.energy).is_less_equal(0.01)  # never a visible light
	assert_float(g.lighting.night).is_equal(0.0)
	assert_bool(g.lighting.beam.visible).is_false()
	assert_bool(g.lighting.glow.visible).is_false()


func test_warm_light_rect_contains_the_warmup_rect() -> void:
	var g := _fresh_game()
	var rect := _rect_of(g.lighting.warm_light)
	assert_bool(rect.encloses(FxLayer.WARMUP_RECT)) \
		.override_failure_message("warm rect %s does not enclose %s" % [rect, FxLayer.WARMUP_RECT]) \
		.is_true()


func test_warm_light_rect_is_far_smaller_than_the_board() -> void:
	var g := _fresh_game()
	var rect := _rect_of(g.lighting.warm_light)
	var board := g.board.view.world_rect()
	assert_float(rect.get_area() * 16.0).is_less(board.get_area())


func test_warm_light_is_hidden_then_visible_then_freed_counting_both_legs() -> void:
	var g := _fresh_game()
	var l := g.lighting
	var wl := l.warm_light
	assert_bool(l.is_warmed_up()).is_false()
	var hidden_ticks := 0
	var visible_ticks := 0
	# Count what each tick leaves behind, until the light is gone (cap guards a never-freed bug).
	for i in 3 * (Lighting.UNLIT_FRAMES + Lighting.WARM_FRAMES) + 3:
		l._process(0.0)
		if l.warm_light == null:
			break
		assert_object(l.warm_light).is_same(wl)
		assert_bool(wl.is_inside_tree()).is_true()
		if wl.visible:
			visible_ticks += 1
		else:
			assert_int(visible_ticks).is_equal(0)  # never hidden again after it showed
			hidden_ticks += 1
	assert_int(hidden_ticks).is_equal(Lighting.UNLIT_FRAMES)
	assert_int(visible_ticks).is_equal(Lighting.WARM_FRAMES)
	assert_object(l.warm_light).is_null()
	assert_bool(l.is_warmed_up()).is_true()
	assert_bool(is_instance_valid(wl) and wl.is_inside_tree()).is_false()
	assert_object(l.get_node_or_null("WarmLight")).is_null()
	assert_array(g.find_children("WarmLight", "", true, false)).is_empty()
	for i in 3:  # later frames leave nothing behind and do not fail
		l._process(0.0)
	assert_array(g.find_children("WarmLight", "", true, false)).is_empty()


func test_warm_light_is_visible_in_each_warm_frame() -> void:
	var g := _fresh_game()
	var l := g.lighting
	for i in Lighting.UNLIT_FRAMES:
		l._process(0.0)
		assert_bool(l.warm_light.visible).is_false()
	for i in Lighting.WARM_FRAMES:
		l._process(0.0)
		assert_object(l.warm_light).is_not_null()
		assert_bool(l.warm_light.visible).override_failure_message("warm frame %d not lit" % i).is_true()
	l._process(0.0)
	assert_object(l.warm_light).is_null()


func test_warm_up_done_is_emitted_once_when_the_light_is_freed() -> void:
	var g := _fresh_game()
	var l := g.lighting
	var fired := [0]
	l.warm_up_done.connect(func() -> void: fired[0] += 1)
	for i in Lighting.UNLIT_FRAMES + Lighting.WARM_FRAMES:
		l._process(0.0)
		assert_int(fired[0]).is_equal(0)
		assert_bool(l.is_warmed_up()).is_false()
	l._process(0.0)
	assert_int(fired[0]).is_equal(1)
	assert_bool(l.is_warmed_up()).is_true()
	for i in 4:
		l._process(0.0)
	assert_int(fired[0]).is_equal(1)


func test_warm_light_is_freed_by_real_frames() -> void:
	var g := _fresh_game()
	var l := g.lighting
	assert_object(l.warm_light).is_not_null()
	for i in Lighting.UNLIT_FRAMES + Lighting.WARM_FRAMES + 2:
		await get_tree().process_frame
	assert_object(l.warm_light).is_null()
	assert_bool(l.is_warmed_up()).is_true()
	assert_array(g.find_children("WarmLight", "", true, false)).is_empty()


func test_warm_frames_leave_day_and_night_lighting_unchanged() -> void:
	var g := _fresh_game()
	var l := g.lighting
	for i in Lighting.WARM_FRAMES:
		assert_float(l.night).is_equal(0.0)
		assert_bool(l.beam.visible).is_false()
		assert_bool(l.glow.visible).is_false()
		# LT-159 (S9): the glow layer is shown only for its black warm-up rect, no glows
		assert_bool(l.tower_glow.visible).is_equal(l.tower_glow.warm_up)
		assert_array(l.tower_glow.points).is_empty()
		assert_object(l.modulate_node.color).is_equal(Lighting.ambient(0.0))
		l._process(0.0)
	assert_float(l.night).is_equal(0.0)
	assert_object(l.modulate_node.color).is_equal(Lighting.ambient(0.0))


func test_night_does_not_touch_the_warm_light() -> void:
	var g := _fresh_game()
	var l := g.lighting
	var wl := l.warm_light
	assert_int(g.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	for i in 5:
		l.ease_night(10.0)
	assert_float(l.night).is_greater(0.9)
	assert_bool(l.beam.visible).is_true()
	assert_bool(wl.visible).is_false()  # a hidden warm light stays hidden at night
	assert_float(wl.energy).is_equal(Lighting.WARM_ENERGY)  # _apply_night leaves it alone
	for i in Lighting.UNLIT_FRAMES + 1:
		l._process(0.0)
	assert_bool(wl.visible).is_true()
	for i in 3:
		l.ease_night(10.0)
	assert_bool(wl.visible).is_true()  # and a visible one stays visible


func test_a_wave_called_in_the_first_frames_still_frees_the_warm_light() -> void:
	var g := _fresh_game()
	var l := g.lighting
	var wl := l.warm_light
	l._process(0.0)
	assert_int(g.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	for i in Lighting.UNLIT_FRAMES + Lighting.WARM_FRAMES - 1:
		l._process(0.0)
		assert_object(l.warm_light).is_same(wl)
	l._process(0.0)
	assert_object(l.warm_light).is_null()
	assert_bool(is_instance_valid(wl) and wl.is_inside_tree()).is_false()
	assert_array(g.find_children("WarmLight", "", true, false)).is_empty()


func test_the_game_freed_in_the_first_frames_takes_the_warm_light_with_it() -> void:
	var g := _fresh_game()
	var vp: SubViewport = g.get_parent()
	var wl := g.lighting.warm_light
	g.lighting._process(0.0)
	g.free()
	assert_bool(is_instance_valid(wl)).is_false()
	for i in Lighting.WARM_FRAMES + 2:
		await get_tree().process_frame
	assert_array(vp.find_children("WarmLight", "", true, false)).is_empty()
	assert_int(vp.get_child_count()).is_equal(0)


## LT-159 (S9): from the first warm frame to the WarmLight's free, the glow layer is shown and
## warm, by day and with no towers; its material is the real ADD/UNSHADED one and its colour
## is black (alpha 1) so the warm rect draws nothing; the rect is never a glow point.
func test_warm_up_shows_the_glow_layer_black_and_never_as_a_tower() -> void:
	var g := _fresh_game()
	var l := g.lighting
	for i in Lighting.UNLIT_FRAMES + Lighting.WARM_FRAMES:
		assert_bool(l.tower_glow.warm_up).override_failure_message("frame %d" % i).is_true()
		assert_bool(l.tower_glow.visible).is_true()
		assert_float(l.night).is_equal(0.0)
		assert_that(l.tower_glow.modulate).is_equal(Color(0, 0, 0, 1))
		var m := l.tower_glow.material as CanvasItemMaterial
		assert_int(m.blend_mode).is_equal(CanvasItemMaterial.BLEND_MODE_ADD)
		assert_int(m.light_mode).is_equal(CanvasItemMaterial.LIGHT_MODE_UNSHADED)
		assert_array(l.tower_glow.points).is_empty()
		assert_array(l.tower_light_cells()).is_empty()
		l._process(0.0)


func test_warm_up_with_a_tower_built_counts_only_that_tower() -> void:
	var g := _fresh_game()
	var l := g.lighting
	g.sim.state.gold = 100000
	var m := g.sim.state.map
	var cell := Vector2i.ZERO
	for c in m.grid.cells():
		if m.is_buildable(c):
			cell = c
			break
	assert_int(g.commands.build("rifleman", cell)).is_equal(SimCommand.CommandResult.OK)
	l._process(0.0)
	assert_bool(l.tower_glow.warm_up).is_true()
	assert_int(l.tower_glow.points.size()).is_equal(1)
	assert_int(l.tower_light_cells().size()).is_equal(1)


## Checked inside the signal handler: the same tick that frees the WarmLight ends the warm-up.
func test_warm_up_done_finds_the_glow_layer_cold_and_hidden_by_day() -> void:
	var g := _fresh_game()
	var l := g.lighting
	var seen := []
	l.warm_up_done.connect(func() -> void:
		seen.append([l.tower_glow.warm_up, l.tower_glow.visible]))
	for i in Lighting.UNLIT_FRAMES + Lighting.WARM_FRAMES + 1:
		l._process(0.0)
	assert_int(seen.size()).is_equal(1)
	assert_bool(seen[0][0]).is_false()
	assert_bool(seen[0][1]).is_false()
