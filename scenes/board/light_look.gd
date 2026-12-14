class_name LightLook
extends RefCounted
## LT-151: the light look shared by Lighting (block scenes) and FigureLight (block
## scenes/board): the lights' colours, energies and sizes and the light textures' value
## maths. One source of truth under scenes/board, the block both may name (G17).
## Visual only; static, never instanced.

const BEAM_COLOR := Color(1.0, 0.94, 0.72)
## LT-58 cone texture shape (fractions of the half angle / of the reach):
const BEAM_FILL_EDGE_START := 0.8  ## the fill stays solid up to here, then drops to 0 at 1.0 (was 0.55)
## The rim term lifts the 0.8..1.0 falloff back towards full (the fill is already 1 below 0.8,
## so the clamp hides it there): a wider solid cone with a sharper edge, not a brighter band.
const BEAM_RIM_START := 0.62
const BEAM_RIM_PEAK := 0.9
const BEAM_RIM_GAIN := 0.35  ## how far the falloff zone is lifted (0 = plain smoothstep edge)
const BEAM_FALLOFF_POWER := 0.5  ## brightness ~ (1 - d)^power along the length (was 0.8)
## LT-217 S26: one light effect. The 3D beam (Lighthouse3D) leaves the lantern and slopes
## down to meet the ground at BEAM_LAND of the reach; the ground cone is lit only from there:
## it fades in from BEAM_LAND x BEAM_LAND_FADE to BEAM_LAND (was a 0.04 fade at the base).
## Visual only: the sim's lit cells (the whole cone) do not change.
const BEAM_LAND := 0.4
const BEAM_LAND_FADE := 0.7
## LT-243: the flat beam from the painted lamp (no 3D beam) is lit from its apex, with the
## short fade at the base the cone had before S26. LT-248: 0.01 of the reach (was 0.04, which
## left the first ~0.45 cell dark and the beam visibly started off the painted lamp).
const BEAM_APEX_FADE := 0.01
const TOWER_LIGHT_COLOR := Color(1.0, 0.78, 0.48)
const TOWER_LIGHT_ENERGY := 0.9
const TOWER_LIGHT_CELLS := 2.2  ## radius
## LT-159: the additive tower glow cannot multiply the surface colour as a light does, so the
## sprite's colour is scaled by this stand-in for a typical tile albedo (LT-144 §1, picked by eye).
const TOWER_GLOW_GAIN := 0.4
const BEAM_TEX_SIZE := 256
const FLARE_TEX_SIZE := 256
## The flare texture's near-flat bright core ends at this fraction of its radius
## (Lighting._flare_texture); Lighting.flare_cover_cells() puts every board corner inside it.
const FLARE_CORE := 0.7
## LT-128 §3.2: the radial gradients of the glow and flare textures as [offset, value] stops
## (rgb = alpha = value); glow_value / flare_value read the same stops, so FigureLight and
## the textures share one formula.
const GLOW_STOPS := [[0.0, 1.0], [0.5, 0.45], [1.0, 0.0]]
const FLARE_STOPS := [[0.0, 1.0], [FLARE_CORE, 0.8], [0.94, 0.55], [1.0, 0.0]]


## LT-128 §3.2: the value (rgb = alpha) of the glow texture at `t` = distance / radius.
static func glow_value(t: float) -> float:
	return _stops_value(GLOW_STOPS, t)


## LT-128 §3.2: the value (rgb = alpha) of the flare texture at `t` = distance / radius.
static func flare_value(t: float) -> float:
	return _stops_value(FLARE_STOPS, t)


## Linear interpolation over [offset, value] stops (Gradient's default), clamped at the ends.
static func _stops_value(stops: Array, t: float) -> float:
	if t <= stops[0][0]:
		return stops[0][1]
	for i in range(1, stops.size()):
		if t < stops[i][0]:
			var a: Array = stops[i - 1]
			var b: Array = stops[i]
			return lerpf(a[1], b[1], (t - a[0]) / (b[0] - a[0]))
	return stops[-1][1]


## LT-128 §3.2: the beam texture's value (rgb = alpha) at (u, v), the offset from the
## lighthouse in units of the reach, +u along the beam's axis: soft edges across the cone of
## half angle `half_angle` (radians), a falloff along its length, 0 outside or behind it
## and, with `shaft` (a 3D beam drawn from the lamp), dark short of where it lands
## (BEAM_LAND); without it (LT-243, the flat beam) lit from BEAM_APEX_FADE of the reach.
## The texture (Lighting._beam_texture) and FigureLight both read it.
static func beam_value(u: float, v: float, half_angle: float, shaft := true) -> float:
	var q := Vector2(u, v)
	var d := q.length()
	var a := 0.0
	if d < 1.0 and q.x > 0.0:
		var t := absf(q.angle()) / half_angle  # 0 on the axis, 1 at the edge
		var edge := 1.0 - smoothstep(BEAM_FILL_EDGE_START, 1.0, t)
		var rim := smoothstep(BEAM_RIM_START, BEAM_RIM_PEAK, t) * edge * BEAM_RIM_GAIN
		var base := smoothstep(BEAM_LAND * BEAM_LAND_FADE, BEAM_LAND, d) if shaft \
			else smoothstep(0.0, BEAM_APEX_FADE, d)
		a = minf(edge + rim, 1.0) * pow(1.0 - d, BEAM_FALLOFF_POWER) * base
	return maxf(a, 0.0)
