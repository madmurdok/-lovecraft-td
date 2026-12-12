class_name FigureLight
extends RefCounted
## LT-128 §3.2 (b2, owner LT-142: "подкраска на CPU"): the upright figures draw on the root
## canvas over the 3D board, where no 2D light reaches them. Each figure gets one CPU light
## gain from the same lights the ground uses (Lighting's nodes), so it darkens like the
## ground under its foot and brightens in the beam, the lamps and the flare.
## Godot's 2D additive light (measured, Compatibility): out = albedo * (ambient + Σ L) with
## L = color * energy * value², value being the light texture's rgb (= its alpha). FigureDarkness
## gives albedo * ambient, so the gain per channel is g = (ambient + Σ L) / ambient (alpha kept).
## Values come from LightLook.beam_value / glow_value / flare_value, the textures' own maths.
## Visual only; by day (night 0, every light dark) prepare() returns false and the gain is 1.

const GRID_STEP := 0.5  ## cells between the static grid's samples
const GRID_MARGIN := 1.0  ## cells of grid round the map bounds

var _ambient := Color.WHITE
var _night := 0.0
var _lh := Vector2.ZERO  ## lighthouse centre, cells
## The static lights (lighthouse glow and tower lamps) at unit night, summed on a grid.
var _grid := PackedColorArray()
var _grid_origin := Vector2.ZERO
var _grid_w := 0
var _grid_h := 0
var _grid_key: Array = []
## Per frame: the visible beams (axis angle, colour x energy), their reach and half angle.
var _beam_angles := PackedFloat32Array()
var _beam_colors := PackedColorArray()
var _beam_reach := 1.0
var _beam_half := 1.0
## LT-243: the beams' apex offset north (cells, Lighting.apex_north_cells) and whether they
## have the 3D shaft (dark base) or are the flat beam from the lamp (lit from the apex).
var _beam_apex_north := 0.0
var _beam_shaft := true
## Per visible beam: the inverse of its cone frame in cells (offset from the centre -> (u, v)
## in units of the reach), the same shear Lighting.beam_transform draws.
var _beam_inv: Array[Transform2D] = []
var _flare_color := Color.BLACK
var _flare_r := 1.0


## Reads this frame's lights from `l`, the game's Lighting node (untyped, LT-151: scenes/board
## names no scenes class, G17). Returns false when no light shines (by day), so the caller
## skips the gain (= 1).
func prepare(l) -> bool:
	_night = l.night
	if _night <= 0.0:
		return false
	var view: BoardView = l.game.board.view
	_ambient = l.modulate_node.color
	var m: MapDef = l.game.snapshot.map
	_lh = m.lighthouse_centre()  # LT-234 / LT-217 §6: the beam origin of the sim
	_sync_grid(l, m)
	_beam_angles.clear()
	_beam_colors.clear()
	for i in l.beams.size():
		var b: PointLight2D = l.beams[i]
		if b.visible and b.energy > 0.0:
			_beam_angles.append(l.beam_angles[i])  # LT-243: not b.rotation (sheared)
			_beam_colors.append(b.color * b.energy)
			_beam_reach = view.px_to_cells(b.texture_scale * LightLook.BEAM_TEX_SIZE * 0.5)
	_beam_half = atan(l.game.reader.config.economy.beam.half_width_ratio)
	_beam_apex_north = l.apex_north_cells()
	_beam_shaft = l.game.board_3d.lighthouse.has_shaft()
	_beam_inv.clear()
	for a in _beam_angles:
		_beam_inv.append(beam_frame(a, _beam_apex_north, _beam_reach).affine_inverse())
	var f: PointLight2D = l.flare_light
	_flare_color = f.color * f.energy if f.visible else Color.BLACK
	_flare_r = view.px_to_cells(f.texture_scale * LightLook.FLARE_TEX_SIZE * 0.5)
	return true


## The rgb gain (alpha 1) for a figure standing at ground point `p` (cells). Call after a
## prepare() that returned true.
func gain(p: Vector2) -> Color:
	var lsum := _grid_at(p) * _night
	var o := p - _lh
	for i in _beam_angles.size():
		var q := _beam_inv[i] * o
		var v := LightLook.beam_value(q.x, q.y, _beam_half, _beam_shaft)
		if v > 0.0:
			lsum += _beam_colors[i] * (v * v)
	if _flare_color.r > 0.0:
		var fv := LightLook.flare_value(o.length() / _flare_r)
		lsum += _flare_color * (fv * fv)
	return Color(1.0 + lsum.r / _ambient.r, 1.0 + lsum.g / _ambient.g,
		1.0 + lsum.b / _ambient.b, 1.0)


## LT-243: a beam's cone frame in cells, relative to the lighthouse centre: (u, v) in units
## of `reach` (+u along the axis at `angle`, y down) -> the ground offset. The apex (u = 0)
## is `apex_north` cells north, the far end (u = 1, v = 0) is `reach` along the axis: the shear
## of Lighting.beam_transform. apex_north 0 is the rotation by `angle` scaled by `reach`.
static func beam_frame(angle: float, apex_north: float, reach: float) -> Transform2D:
	var d := Vector2.from_angle(angle)
	var off := Vector2(0.0, -apex_north)
	return Transform2D(d * reach - off, Vector2(-d.y, d.x) * reach, off)


## The static grid (glow + lamps at night 1, rgb) at `p`, read bilinearly; clamped at the edge.
func _grid_at(p: Vector2) -> Color:
	var g := (p - _grid_origin) / GRID_STEP
	var x := clampf(g.x, 0.0, _grid_w - 1.001)
	var y := clampf(g.y, 0.0, _grid_h - 1.001)
	var x0 := int(x)
	var y0 := int(y)
	var fx := x - x0
	var fy := y - y0
	var i := y0 * _grid_w + x0
	var top := _grid[i].lerp(_grid[i + 1], fx)
	var bot := _grid[i + _grid_w].lerp(_grid[i + _grid_w + 1], fx)
	return top.lerp(bot, fy)


## Rebuilds the grid when the lamps, the glow or the map change (key: those positions and
## radii, the map bounds). Each light only touches the samples inside its radius.
func _sync_grid(l, m: MapDef) -> void:
	var lamps: PackedVector2Array = l.tower_light_cells()
	var glow_r: float = l.game.board.view.px_to_cells(l.glow.texture_scale * 128.0)  # gradient radius
	var b := m.grid.bounds().grow(GRID_MARGIN)
	var key: Array = [b, _lh, glow_r, lamps]
	if key == _grid_key:
		return
	_grid_key = key
	_grid_origin = b.position
	_grid_w = maxi(2, ceili(b.size.x / GRID_STEP) + 1)
	_grid_h = maxi(2, ceili(b.size.y / GRID_STEP) + 1)
	_grid = PackedColorArray()
	_grid.resize(_grid_w * _grid_h)
	_grid.fill(Color(0, 0, 0, 0))
	_add_radial(_lh, glow_r, LightLook.BEAM_COLOR)
	var lamp_r := LightLook.TOWER_LIGHT_CELLS
	var lamp_c := LightLook.TOWER_LIGHT_COLOR * LightLook.TOWER_LIGHT_ENERGY
	for c in lamps:
		_add_radial(c, lamp_r, lamp_c)


## Adds a glow-texture light of radius `r` (cells) and colour x energy `col` at `c`.
func _add_radial(c: Vector2, r: float, col: Color) -> void:
	var lo := ((c - Vector2(r, r) - _grid_origin) / GRID_STEP).floor()
	var hi := ((c + Vector2(r, r) - _grid_origin) / GRID_STEP).ceil()
	for y in range(maxi(0, int(lo.y)), mini(_grid_h, int(hi.y) + 1)):
		for x in range(maxi(0, int(lo.x)), mini(_grid_w, int(hi.x) + 1)):
			var pt := _grid_origin + Vector2(x, y) * GRID_STEP
			var v := LightLook.glow_value(pt.distance_to(c) / r)
			if v > 0.0:
				var i := y * _grid_w + x
				_grid[i] += col * (v * v)
