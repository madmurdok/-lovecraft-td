class_name Lighting
extends Node2D
## LT-8 baseline lighting, drawn in board space (LT-128: child of the Board's GroundRoot, in
## the board SubViewport, so its fog lies under the upright figures): a CanvasModulate
## darkens the world canvas (the UI CanvasLayer is not affected), a rotating lighthouse
## beam and glow, a sea fog shader over water cells, and (LT-159) one additive glow sprite per
## tower in a single TowerGlowLayer (the towers are not lights: no cap, one draw item).
## Visual only: reads `game.snapshot` (LT-85), never changes the sim. Nothing here depends on the
## enemy kind, so fake enemies (LT-12) render exactly like real ones.
## LT-27 §4 day/night: a render-only `night` factor (0 = day, 1 = night) eases toward 1 in
## a wave and 0 by day (BUILD, DONE); it blends the ambient from AMBIENT_DAY to
## AMBIENT_NIGHT, scales the beam, the lighthouse glow and the tower glows (the lamp is
## dark by day) and thins the fog by day. It reads `snapshot.phase` only and keeps easing
## while paused.

const FOG_SHADER := preload("res://shaders/sea_fog.gdshader")

## Ambient level outside lights at night. Not total darkness: enemies stay readable.
const AMBIENT_NIGHT := Color(0.30, 0.32, 0.42)
const AMBIENT_DAY := Color(0.80, 0.80, 0.76)  ## LT-27 §4: grey daylight
const NIGHT_EASE_SECONDS := 0.6  ## time constant of the day <-> night fade
const FOG_DAY_ALPHA := 0.45  ## fog opacity by day, relative to the night fog
## LT-151: the lights' colours, sizes and texture maths shared with FigureLight are LightLook's.
const BEAM_ENERGY := 2.6  ## LT-58: was 1.6 ("readable but weak", LT-54 playtest)
const LIGHTHOUSE_GLOW_CELLS := 3.0
## LT-69: the flare light, a disc around the lighthouse whose bright core covers the board.
const FLARE_ENERGY := 1.3
const FLARE_EASE_IN := 0.15  ## seconds from the shot to full energy
const FLARE_EASE_OUT := 0.5  ## the last seconds of the flare fade to 0
## LT-92 / LT-123: a tiny light over FxLayer.WARMUP_RECT (boot: Main shows its Loading frame
## in iteration 1 and adds the Game in iteration 2). It is created hidden: the first
## UNLIT_FRAMES game frames (iteration 2) draw every item unlit, so the unlit variants
## compile there. The next WARM_FRAMES frames (iterations 3-5) show it: every canvas item
## whose rect meets it, FxLayer with its warm-up among them, draws lit and compiles the lit
## variants that the first night otherwise compiled on the wave-call frame (frame B) and
## when the beam's rect first reached the warm-up corner (frame C). It is then freed with
## both sets compiled, and warm_up_done fires (Main keeps "Loading..." up until then).
## A light lit from the first frame left the unlit variants of every item it lit (terrain,
## FxLayer, SeaFog, whose shader no other item uses) to the frame after the free: an
## iteration-5 stall of 125-162 ms (LT-123). It must stay small: a board-covering one would
## make most of the board draw lit in its frames.
## LT-159 (S9): TowerGlowLayer (ADD, UNSHADED) is hidden by day and draws nothing with no
## towers, so its pipeline would compile on the first night frame with a tower. While the
## WarmLight exists (all warm-up frames, from the first) the layer is shown and draws one
## black rect over WARMUP_RECT: black adds nothing under ADD, and Godot culls only on alpha.
const UNLIT_FRAMES := 1
const WARM_FRAMES := 3
const WARM_ENERGY := 0.0  ## invisible; a light at 0 still selects the lit variants (LT-92 S6, 2/2 runs)
const WARM_COVER := 2.5  ## the light's texture spans this many times the rect's longer side

## LT-123: the WarmLight was freed (both shader variant sets compiled); fires once.
signal warm_up_done

static var _beam_texs: Dictionary[int, ImageTexture] = {}  ## half angle (milli-rad) x 2 + shaft -> cone
static var _glow_tex: GradientTexture2D
static var _flare_tex: GradientTexture2D
static var _glow_atlas: AtlasTexture  ## LT-159: the tower glow's one region of the glow texture

var game: Game
var modulate_node: CanvasModulate
## LT-128 §3.2 (b2 only, else null): the ambient on the root canvas, where the upright
## figures draw over the 3D board (Darkness lives in BoardViewport there); same colour.
var figure_darkness: CanvasModulate
var beam: PointLight2D  ## the first beam (always present)
var beams: Array[PointLight2D] = []  ## LT-30: one per sim.beam_count(), beam is beams[0]
## LT-243: each beam's axis angle (board px, y down). A sheared beam's `rotation` is not its
## axis (the transform's x column leans towards the apex), so readers take these.
var beam_angles := PackedFloat32Array()
var glow: PointLight2D
var flare_light: PointLight2D  ## LT-69: the whole-board flare, visible only while one burns
var fog: Node2D
var tower_glow: TowerGlowLayer  ## LT-159: one additive sprite per tower, after SeaFog
var night := 0.0  ## LT-27 §4: 0 = day, 1 = night; eases toward night_target()
var warm_light: PointLight2D  ## LT-92: null once WARM_FRAMES frames have drawn it lit
var _unlit_left := UNLIT_FRAMES
var _warm_left := WARM_FRAMES


## `world` is the node whose canvas gets darkened (the BoardViewport); the lights live here.
## FigureDarkness darkens the Game's canvas (the upright figures) by the same ambient.
func setup(p_game: Game, world: Node) -> void:
	game = p_game
	modulate_node = CanvasModulate.new()
	modulate_node.name = "Darkness"
	night = night_target(game.snapshot.phase)
	modulate_node.color = ambient(night)
	world.add_child(modulate_node)
	figure_darkness = CanvasModulate.new()
	figure_darkness.name = "FigureDarkness"
	figure_darkness.color = modulate_node.color
	p_game.add_child(figure_darkness)


## LT-27 §4: 1 during a wave (night), 0 otherwise (day: BUILD, DONE, NONE).
static func night_target(phase: SimEnums.Phase) -> float:
	return 1.0 if phase == SimEnums.Phase.WAVE else 0.0


## The world ambient for a `night` factor: AMBIENT_DAY at 0, AMBIENT_NIGHT at 1.
static func ambient(p_night: float) -> Color:
	return AMBIENT_DAY.lerp(AMBIENT_NIGHT, clampf(p_night, 0.0, 1.0))


## `ambient` at the current `night`, for board code, which may not name this class (G17).
func world_ambient() -> Color:
	return ambient(night)


func _ready() -> void:
	var m := game.snapshot.map
	var view := game.board.view
	var lh_center := view.ground(m.lighthouse_centre())  # LT-234 / LT-217 §6: one origin

	fog = SeaFog.new()
	fog.name = "SeaFog"
	fog.map = m
	fog.view = view
	var mat := ShaderMaterial.new()
	mat.shader = FOG_SHADER
	fog.material = mat
	add_child(fog)

	tower_glow = TowerGlowLayer.new()
	tower_glow.name = "TowerGlowLayer"
	tower_glow.view = view
	tower_glow.texture = tower_glow_texture()
	var gmat := CanvasItemMaterial.new()
	gmat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	gmat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	tower_glow.material = gmat
	add_child(tower_glow)

	glow = _light("LighthouseGlow", _glow_texture(), LightLook.BEAM_COLOR, 1.0,
		view.cells_to_px(LIGHTHOUSE_GLOW_CELLS * 2.0) / 256.0)
	glow.position = lh_center
	flare_light = _light("FlareLight", _flare_texture(), LightLook.BEAM_COLOR, 0.0, 1.0)
	flare_light.position = lh_center
	_sync_beams()
	beam = beams[0]
	_apply_night()
	_add_warm_light()


func _process(delta: float) -> void:
	_tick_warm_light()
	_sync_beams()
	_sync_tower_lights()
	ease_night(delta)
	_sync_flare()


## LT-92: the WarmLight over FxLayer.WARMUP_RECT (board-local; this node sits in the Board's
## GroundRoot at the board origin). Created hidden (LT-123: the first game frame draws unlit); only
## _tick_warm_light shows it, and it is independent of `night`: _apply_night never touches
## it, so every day/night rule stays as it is.
func _add_warm_light() -> void:
	var r := FxLayer.WARMUP_RECT
	warm_light = _light("WarmLight", _glow_texture(), LightLook.BEAM_COLOR, WARM_ENERGY,
		maxf(r.size.x, r.size.y) * WARM_COVER / _glow_texture().get_width())
	warm_light.position = r.get_center()
	warm_light.visible = false
	tower_glow.set_warm_up(true)
	tower_glow.visible = true
	_unlit_left = UNLIT_FRAMES
	_warm_left = WARM_FRAMES


## True once the WarmLight is gone (warm_up_done has fired).
func is_warmed_up() -> bool:
	return warm_light == null


## One processed frame of the warm-up: the first UNLIT_FRAMES leave the light hidden, the
## next WARM_FRAMES show it, and the _process after them frees it, before that frame draws,
## and emits warm_up_done. Boot: iteration 2 is unlit, 3-5 lit, freed in iteration 6.
func _tick_warm_light() -> void:
	if warm_light == null:
		return
	if _unlit_left > 0:
		_unlit_left -= 1
		return
	if _warm_left > 0:
		warm_light.visible = true
		_warm_left -= 1
		return
	remove_child(warm_light)
	warm_light.queue_free()
	warm_light = null
	tower_glow.set_warm_up(false)
	tower_glow.visible = night > 0.0
	warm_up_done.emit()


## Moves `night` toward the phase's target by 1 - exp(-delta / NIGHT_EASE_SECONDS) of the
## gap (real seconds, so it also runs while paused) and applies it.
func ease_night(delta: float) -> void:
	var target := night_target(game.snapshot.phase)
	night += (target - night) * (1.0 - exp(-maxf(delta, 0.0) / NIGHT_EASE_SECONDS))
	if absf(target - night) < 0.001:
		night = target
	_apply_night()


func _apply_night() -> void:
	var amb := ambient(night)
	modulate_node.color = amb
	figure_darkness.color = amb  # LT-128 §3.2: the upright figures' ambient
	# LT-128 §1: the sea past the board, as the darkened water
	game.board_3d.sea_material.albedo_color = BoardPalette.COLOR_WATER * amb
	game.board_3d.water.ambient = amb  # LT-237: the level flood's sheet, darkened alike
	game.board_3d.town_houses.set_light(amb, night)  # LT-244: Innsmouth's houses, lit windows
	game.board_3d.annexes.set_light(amb, night)  # LT-257: the built annexes on the band
	for b: PointLight2D in beams:
		b.energy = BEAM_ENERGY * night
		b.visible = night > 0.0
	glow.energy = night
	glow.visible = night > 0.0
	tower_glow.modulate = tower_glow_color(night)
	tower_glow.visible = night > 0.0 or tower_glow.warm_up
	fog.modulate.a = lerpf(FOG_DAY_ALPHA, 1.0, night)
	_apply_building(amb)


## LT-217 §6: the lighthouse building follows the lights: ambient, night, and the flare's light
## at the centre (the disc's bright core is 1 there). No flare burning is black.
func _apply_building(amb: Color) -> void:
	var lh := game.board_3d.lighthouse
	if not lh.is_built():
		return
	var flare := Color.BLACK
	if flare_light != null and flare_light.visible:
		flare = flare_light.color * flare_light.energy
	lh.apply_light(night, amb, flare)


## LT-30 §3.2: the beams follow the sim. Count from beam_count() (a lighthouse upgrade adds
## beams), rotation from beam_directions(alpha) (tick + alpha, no timer of its own; empty by
## day, then the last rotation stays), cone width from the config (a flare no longer
## widens it: LT-69 lights the whole board instead, _sync_flare).
## LT-243 (LT-242 §4.2): each beam is sheared so its apex sits apex_north_cells() north of
## the centre (under the painted lamp on screen) and its far end where the unsheared cone's
## is: transform = Transform2D(d - off / R, perp(d), centre + off), off = (0, -s) px, R the
## reach in px. s = 0 is the plain rotation of before. The flat beam (no 3D shaft) is lit
## from its apex (LightLook.beam_value, shaft false).
func _sync_beams() -> void:
	var reader := game.reader
	var view := game.board.view
	var lh_center := view.ground(game.snapshot.map.lighthouse_centre())  # LT-234
	var cfg := reader.config.economy
	var lh := game.board_3d.lighthouse
	var tex := _beam_texture(atan(cfg.beam.half_width_ratio), lh.has_shaft())
	var tex_scale := view.cells_to_px(cfg.beam.reach_cells * 2.0) / LightLook.BEAM_TEX_SIZE
	var reach_px := tex_scale * LightLook.BEAM_TEX_SIZE * 0.5
	var off := Vector2(0.0, -view.cells_to_px(apex_north_cells()))
	var want := reader.beam_count()
	while beams.size() < want:
		var b := _light("Beam%d" % beams.size(), tex, LightLook.BEAM_COLOR, BEAM_ENERGY * night,
			tex_scale)
		b.visible = night > 0.0
		beams.append(b)
		beam_angles.append(PI)  # starts pointing left (the sim's first direction)
	while beams.size() > want:
		beams.pop_back().queue_free()
	beam_angles.resize(beams.size())
	var dirs := reader.beam_directions(game.clock.alpha())
	for i in beams.size():
		beams[i].texture = tex
		beams[i].texture_scale = tex_scale
		if i < dirs.size():
			beam_angles[i] = dirs[i].angle()
		beams[i].transform = beam_transform(beam_angles[i], lh_center, off, reach_px)
	if lh.is_built():  # LT-217 §6: a lens bar and a light beam (S26) per beam, turned with it
		lh.set_beam_size(cfg.beam.half_width_ratio, cfg.beam.reach_cells)
		lh.set_beam_angles(beam_angles)


## LT-243: the beam light's transform for axis angle `angle`: the texture's +x axis runs from
## `centre + off` (the apex) to centre + reach_px along the axis (the far end), its y axis is
## the axis turned +90° (unit, so the width at the far end is the unsheared cone's).
## off = 0 is Transform2D(angle, centre).
static func beam_transform(angle: float, centre: Vector2, off: Vector2,
		reach_px: float) -> Transform2D:
	var d := Vector2.from_angle(angle)
	return Transform2D(d - off / reach_px, Vector2(-d.y, d.x), centre + off)


## LT-243: the beam apex's offset north of the lighthouse centre, in cells: economy
## lighthouse.beam.apex_north_cells (default 0, today's cone), the value the sim's lit test
## reads too (LightSystem._lit_sheared), so the drawn cone and the lit cells agree. LT-248: not
## Lighthouse3D.apex_north_cells(view.surface_h) at runtime, which the sim cannot follow; the
## shipped value is that one on the shipped map (PaintedLighthouseTest).
func apex_north_cells() -> float:
	return game.reader.config.economy.beam.apex_north_cells


## LT-69: the flare light's disc has a radius of flare_cover_cells() (the whole board inside
## its bright core) and burns while snapshot.flare_ticks_left > 0 (a read): energy eases in
## over FLARE_EASE_IN after the shot and out over the last FLARE_EASE_OUT seconds, x night.
func _sync_flare() -> void:
	var reader := game.reader
	flare_light.texture_scale = game.board.view.cells_to_px(
		flare_cover_cells(game.snapshot.map) * 2.0) / LightLook.FLARE_TEX_SIZE
	flare_light.energy = FLARE_ENERGY * night * flare_strength(reader)
	flare_light.visible = flare_light.energy > 0.0


## LT-69: the flare disc's radius in cells: the farthest board corner from the lighthouse
## centre (LT-234: MapDef.lighthouse_centre()), divided by LightLook.FLARE_CORE so the whole board lies in the bright core.
static func flare_cover_cells(m: MapDef) -> float:
	var c := m.lighthouse_centre()
	var far := 0.0
	var b := m.grid.bounds()
	for corner: Vector2 in [b.position, Vector2(b.end.x, b.position.y),
			Vector2(b.position.x, b.end.y), b.end]:
		far = maxf(far, c.distance_to(corner))
	return far / LightLook.FLARE_CORE


## 0..1 brightness of the flare now: 0 when none burns, ramps up over FLARE_EASE_IN seconds
## after the shot and down over the last FLARE_EASE_OUT seconds of flare_seconds() (the
## burn time at the current lighthouse level; an upgrade mid-burn can only happen by day,
## when no flare burns).
static func flare_strength(reader: SimReader) -> float:
	var burn := reader.flare_burn()  # LT-76: the sim's own burn length
	var left: int = burn["left_ticks"]
	if left <= 0:
		return 0.0
	var total: int = burn["total_ticks"]
	var since := float(total - left + 1) * SimTime.DT
	var until := float(left) * SimTime.DT
	return clampf(since / FLARE_EASE_IN, 0.0, 1.0) * clampf(until / FLARE_EASE_OUT, 0.0, 1.0)


## LT-159: the glow sprite's colour: the lamp colour x energy x night x LightLook.TOWER_GLOW_GAIN
## (alpha 1; the layer's ADD blend does the rest). Black by day.
static func tower_glow_color(p_night: float) -> Color:
	var c := LightLook.TOWER_LIGHT_COLOR * (LightLook.TOWER_LIGHT_ENERGY * p_night
		* LightLook.TOWER_GLOW_GAIN)
	c.a = 1.0
	return c


## LT-159: the glow atlas, one region (the whole glow texture) today; later art adds regions.
static func tower_glow_texture() -> AtlasTexture:
	if _glow_atlas == null:
		var t := _glow_texture()
		_glow_atlas = AtlasTexture.new()
		_glow_atlas.atlas = t
		_glow_atlas.region = Rect2(0, 0, t.width, t.height)
	return _glow_atlas


## Every tower's point on every sync (LT-117: a lifted tower's glow follows it); the layer
## redraws only when the points change.
func _sync_tower_lights() -> void:
	var pts := PackedVector2Array()
	var grid := game.snapshot.map.grid
	for t in game.snapshot.towers:
		pts.append(game.board.view.ground(grid.centre(t.cell)))
	tower_glow.set_points(pts)


## LT-128 §3.2: the ground points (cells) of the tower glows now (FigureLight's grid key).
func tower_light_cells() -> PackedVector2Array:
	var view := game.board.view
	var out := PackedVector2Array()
	for p in tower_glow.points:
		out.append(Vector2(view.px_to_cells(p.x), view.px_to_cells(p.y)))
	return out


func _light(node_name: String, tex: Texture2D, color: Color, energy: float,
		tex_scale: float) -> PointLight2D:
	var l := PointLight2D.new()
	l.name = node_name
	l.texture = tex
	l.color = color
	l.energy = energy
	l.texture_scale = tex_scale
	l.blend_mode = Light2D.BLEND_MODE_ADD
	add_child(l)
	return l


## A radial Gradient with rgb = alpha = value at each stop (the first and last replace the
## default ends, the middle ones are added in order).
static func _stops_gradient(stops: Array) -> Gradient:
	var g := Gradient.new()
	var first: float = stops[0][1]
	var last: float = stops[-1][1]
	g.set_color(0, Color(first, first, first, first))
	g.set_color(1, Color(last, last, last, last))
	for i in range(1, stops.size() - 1):
		var v: float = stops[i][1]
		g.add_point(stops[i][0], Color(v, v, v, v))
	return g


## Soft radial falloff, 256 px across (LightLook.GLOW_STOPS).
static func _glow_texture() -> GradientTexture2D:
	if _glow_tex == null:
		var g := _stops_gradient(LightLook.GLOW_STOPS)
		_glow_tex = GradientTexture2D.new()
		_glow_tex.gradient = g
		_glow_tex.fill = GradientTexture2D.FILL_RADIAL
		_glow_tex.fill_from = Vector2(0.5, 0.5)
		_glow_tex.fill_to = Vector2(0.5, 0.0)
		_glow_tex.width = 256
		_glow_tex.height = 256
	return _glow_tex


## The flare disc, LightLook.FLARE_TEX_SIZE across: near-flat bright core out to
## LightLook.FLARE_CORE (LT-69: the whole board is lit in the sim, flare_cover_cells() keeps it
## inside) falling to 0 at the rim.
static func _flare_texture() -> GradientTexture2D:
	if _flare_tex == null:
		var g := _stops_gradient(LightLook.FLARE_STOPS)
		_flare_tex = GradientTexture2D.new()
		_flare_tex.gradient = g
		_flare_tex.fill = GradientTexture2D.FILL_RADIAL
		_flare_tex.fill_from = Vector2(0.5, 0.5)
		_flare_tex.fill_to = Vector2(0.5, 0.0)
		_flare_tex.width = LightLook.FLARE_TEX_SIZE
		_flare_tex.height = LightLook.FLARE_TEX_SIZE
	return _flare_tex


## A cone of half angle `half_angle` (radians) pointing along +x from the texture centre
## (the light's position), cached per angle and `shaft` (LightLook.beam_value), with soft
## edges and a falloff along its length. Built once on the CPU: no shader needed.
static func _beam_texture(half_angle: float, shaft := true) -> ImageTexture:
	var key := roundi(half_angle * 1000.0) * 2 + (1 if shaft else 0)
	if not _beam_texs.has(key):
		var n := LightLook.BEAM_TEX_SIZE
		var half := n * 0.5
		var img := Image.create(n, n, false, Image.FORMAT_LA8)
		for y in n:
			for x in n:
				var a := LightLook.beam_value((x + 0.5 - half) / half, (y + 0.5 - half) / half,
					half_angle, shaft)
				img.set_pixel(x, y, Color(a, a, a, a))
		_beam_texs[key] = ImageTexture.create_from_image(img)
	return _beam_texs[key]


## Fog quads over every water cell; the shader does the noise (it reads VERTEX: the same
## board-plane px as the per-cell polygons). LT-143: one triangle array, one draw call.
class SeaFog extends Node2D:
	var map: MapDef
	var view: BoardView  ## the board's view (tiles from GridTopology.polygon)
	var tris: BoardView.CellTris  ## LT-143: the water tiles; rebuilt only when `map` changes
	var _tris_map: MapDef  ## the map `tris` was built from

	func _draw() -> void:
		if map != _tris_map:
			tris = build_tris()
			_tris_map = map
		if tris != null:
			tris.draw(self)

	## The water tiles of `map`, white (the shader sets the colour), in grid.cells() order.
	func build_tris() -> BoardView.CellTris:
		var out := BoardView.CellTris.new()
		for c in map.grid.cells():
			if map.kind_at(c) == MapDef.Kind.WATER:
				view.mesh_fill_cell(out, c, Color.WHITE)
		return out


## LT-159: the tower glows, one texture rect per tower (board-plane px), drawn after SeaFog.
## Its material (ADD, UNSHADED) and its modulate (the colour x night) are set by Lighting.
class TowerGlowLayer extends Node2D:
	var view: BoardView
	var texture: Texture2D
	var points := PackedVector2Array()  ## tower glow centres, board-plane px
	## LT-159 (S9): during the boot warm-up, one black rect over FxLayer.WARMUP_RECT (not a
	## point, so never in tower_light_cells) compiles this material's pipeline at boot.
	var warm_up := false

	func set_warm_up(on: bool) -> void:
		if on == warm_up:
			return
		warm_up = on
		queue_redraw()

	## Redraws only when a point changed.
	func set_points(p: PackedVector2Array) -> void:
		if p == points:
			return
		points = p
		queue_redraw()

	func _draw() -> void:
		if warm_up:
			draw_texture_rect(texture, FxLayer.WARMUP_RECT, false, Color.BLACK)
		var half := view.cells_to_px(LightLook.TOWER_LIGHT_CELLS)
		for p in points:
			draw_texture_rect(texture, Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0),
				false)
