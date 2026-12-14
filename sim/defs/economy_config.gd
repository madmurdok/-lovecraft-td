class_name EconomyConfig
extends RefCounted
## economy.json (GDD §5.1, §5.2): money ("gold" internally) rules, relics (LT-27 §1.1),
## lighthouse HP, its beam (LT-26 §1.3), lamp oil and the flare (LT-30 §1.3), and the
## Elder Sign shadow (LT-70 §3).

const FIELDS := ["starting_gold", "wave_bonus", "sell_refund_ratio", "same_day_refund_ratio",
	"relics",
	"token_fly_seconds", "ghost_vanish_seconds", "early_night_luck_per_second", "lighthouse", "shadow"]
const RELIC_FIELDS := ["name", "price", "color", "rare"]
const LIGHTHOUSE_FIELDS := ["hp", "beam", "oil", "flare"]
const BEAM_FIELDS := ["pattern", "turn_t", "reach_cells", "half_width_ratio", "sweep_edges",
	"levels", "mundane", "occult", "enemy", "apex_north_cells"]
const BEAM_PATTERNS: PackedStringArray = ["rotate", "sweep"]
## Beam counts the trig-free direction set supports (LT-26 §1.1).
const BEAM_COUNTS: Array[int] = [1, 2, 4, 8]
const OIL_FIELDS := ["price", "start", "cap"]
const FLARE_FIELDS := ["cost_oil", "cooldown_seconds", "seconds", "enemy_speed_mult"]
const SHADOW_FIELDS := ["mundane", "occult"]

var starting_gold: int  ## money at the start, >= 0
var wave_bonus_base: int  ## dawn wage = base + per_wave * wave number
var wave_bonus_per_wave: int
var sell_refund_ratio: float  ## share of total spent refunded on sell, 0..1
## LT-169: share of total spent refunded on selling a tower built this day (it has not
## survived a night yet), 0..1; sell_refund_ratio applies once a night has passed.
var same_day_refund_ratio: float
## LT-27 §1.1: relic kinds in config order (the order of sale events and HUD rows).
var relics: Array[RelicKind] = []
var token_fly_seconds: float  ## kill -> stash credit of a real token, > 0
var ghost_vanish_seconds: float  ## kill -> a ghost token dissolves; 0 < it < token_fly_seconds
var early_night_luck_per_second: float  ## night luck per whole second left on the day timer
var lighthouse_hp: int  ## >= 1
var beam: BeamConfig  ## lighthouse.beam (LT-26 §1.3), required
var oil: OilConfig  ## lighthouse.oil (LT-30 §1.2), null when absent
var flare: FlareConfig  ## lighthouse.flare (LT-30 §1.1), null when absent (needs `oil`)
## LT-70 §3: the shadow cast by `casts_shadow` towers; null when absent (shadowed towers then
## get x1.0 / +0, the flag is still computed).
var shadow: ShadowConfig


## One relic kind (LT-27 §1.1): sold by day for a fixed `price` in money.
class RelicKind:
	extends RefCounted

	var id: String
	var name: String  ## non-empty
	var price: int  ## money per relic, >= 0
	## LT-140: the token's colour, `color` [r, g, b(, a)] in 0..1; this grey when absent.
	## Presentation only, the sim never reads it. LT-199: always 4 channels [r, g, b, a] as
	## plain floats, since sim/ names no Color (sim_boundary_test); scenes/ builds the Color.
	var color: Array[float] = [0.9, 0.9, 0.9, 1.0]
	## LT-140: a rare kind (`rare`, default false) gets the larger glint and the chime on its
	## drop, and counts on the end screen. Presentation only, the sim never reads it.
	var rare := false


## The lighthouse beam (LT-26 §1.1, §1.3; LT-30 §2: occult has power_mult only).
class BeamConfig:
	extends RefCounted

	var pattern: String  ## "rotate" | "sweep"
	## Tangent of half the per-tick turn: rotation (c, s) = ((1 - t²), 2t) / (1 + t²).
	var turn_t: float
	var reach_cells: float  ## > 0
	var half_width_ratio: float  ## tan of the cone's half angle, > 0
	## LT-243 (LT-242 §4.2, §8): the cone's apex offset north of the lighthouse centre, in
	## cells, >= 0 and < reach_cells (optional, default 0 = the unsheared cone). The cone is
	## sheared along its axis: apex s cells north, far end where the unsheared one's is. The
	## sim's lit test (LightSystem._lit_by) and the drawn beam (Lighting.beam_transform) both
	## follow it. LT-248: the shipped value is the shipped map's (spit_01): the painted lamp's
	## apex refitted to the terrace under it (Lighthouse3D.look_apex_north with the view's
	## surface heights); the sim has no art or terrain heights, so it is set from the view and
	## PaintedLighthouseTest pins the two equal.
	var apex_north_cells := 0.0
	## "sweep" only: the land arc, from sweep_edges[0] counter-clockwise (positive turn)
	## to sweep_edges[1]; each [x, y], 64-bit. Empty for "rotate".
	var sweep_edges: Array = []
	var levels: Array[BeamLevel] = []  ## L1 first; beams non-decreasing
	var mundane_fire_interval_mult: float  ## > 0, lit mundane cooldown multiplier
	var mundane_ignore_miss: bool  ## lit mundane shots never miss
	var occult_power_mult: float  ## > 0, lit occult damage / aura strength multiplier
	var cancel_madness_buff: bool  ## lit enemies skip the madness buff (LT-26 D4)


class BeamLevel:
	extends RefCounted

	var beams: int  ## 1, 2, 4 or 8
	var upgrade_cost: int  ## money to reach this level; 0 for L1, >= 1 from L2


## Lamp oil (LT-30 §1.2): a stock bought by day, used only by the flare.
class OilConfig:
	extends RefCounted

	var price: int  ## money per unit, >= 1
	var start: int  ## stock at the start of the run, 0..cap
	var cap: int  ## >= flare.cost_oil (>= 1)


## Shadow (LT-70 §2.3, §3), the mirror of the beam's light: what a shadowed tower suffers
## (mundane) or gains (occult).
class ShadowConfig:
	extends RefCounted

	var mundane_fire_interval_mult: float  ## > 0, shadowed mundane cooldown multiplier
	var mundane_miss_chance_add: float  ## 0..1, added to a shadowed mundane shot's miss chance
	var occult_power_mult: float  ## > 0, shadowed occult damage / aura strength multiplier


## The flare (LT-30 §1.1, LT-69): a night-only command paid with oil; while it burns,
## every tower and enemy on the map is lit.
class FlareConfig:
	extends RefCounted

	var cost_oil: int  ## >= 1
	var cooldown_seconds: float  ## > every seconds entry, from the activation
	## LT-69: how long the flare burns by lighthouse level (L1 first), one entry per
	## beam.levels, each > 0.
	var seconds: Array[float] = []
	var enemy_speed_mult: float  ## (0, 1], lit enemies while the flare burns


static func parse(r: ConfigReader, root: Dictionary) -> EconomyConfig:
	r.check_keys(root, FIELDS, "")
	var c := EconomyConfig.new()
	c.starting_gold = r.req_int(root, "starting_gold", "", 0)
	var bonus: Variant = r.req_object(root, "wave_bonus", "")
	if bonus != null:
		r.check_keys(bonus, ["base", "per_wave"], "wave_bonus")
		c.wave_bonus_base = r.req_int(bonus, "base", "wave_bonus", 0)
		c.wave_bonus_per_wave = r.req_int(bonus, "per_wave", "wave_bonus", 0)
	c.sell_refund_ratio = r.req_number(root, "sell_refund_ratio", "", 0.0, 1.0)
	c.same_day_refund_ratio = r.req_number(root, "same_day_refund_ratio", "", 0.0, 1.0)
	var relics: Variant = r.req_object(root, "relics", "")
	if relics != null:
		if relics.is_empty():
			r.error("relics", "must not be empty")
		for id: Variant in relics:
			var rp := ConfigReader.join("relics", str(id))
			if not r.check_id(str(id), rp):
				continue
			var ro: Variant = r.as_object(relics[id], rp)
			if ro == null:
				continue
			r.check_keys(ro, RELIC_FIELDS, rp)
			var k := RelicKind.new()
			k.id = str(id)
			k.name = r.req_string(ro, "name", rp)
			k.price = r.req_int(ro, "price", rp, 0)
			if ro.has("color"):
				k.color = _color(r, ro["color"], ConfigReader.join(rp, "color"), k.color)
			k.rare = r.opt_bool(ro, "rare", rp, false)
			c.relics.append(k)
	c.token_fly_seconds = r.req_number(root, "token_fly_seconds", "", 0.0, INF, true)
	var n := r.errors.size()
	c.ghost_vanish_seconds = r.req_number(root, "ghost_vanish_seconds", "", 0.0, INF, true)
	if r.errors.size() == n and c.ghost_vanish_seconds >= c.token_fly_seconds:
		r.error("ghost_vanish_seconds", "must be < token_fly_seconds (%s), got %s"
			% [ConfigReader.fmt(c.token_fly_seconds), ConfigReader.fmt(c.ghost_vanish_seconds)])
	c.early_night_luck_per_second = r.req_number(root, "early_night_luck_per_second", "", 0.0)
	var lighthouse: Variant = r.req_object(root, "lighthouse", "")
	if lighthouse != null:
		r.check_keys(lighthouse, LIGHTHOUSE_FIELDS, "lighthouse")
		c.lighthouse_hp = r.req_int(lighthouse, "hp", "lighthouse", 1)
		var bo: Variant = r.req_object(lighthouse, "beam", "lighthouse")
		if bo != null:
			c.beam = _parse_beam(r, bo, "lighthouse.beam")
		if lighthouse.has("flare"):
			var fo: Variant = r.as_object(lighthouse["flare"], "lighthouse.flare")
			if fo != null:
				c.flare = _parse_flare(r, fo, "lighthouse.flare", c.beam)
		if lighthouse.has("oil"):
			var oo: Variant = r.as_object(lighthouse["oil"], "lighthouse.oil")
			if oo != null:
				c.oil = _parse_oil(r, oo, "lighthouse.oil", c.flare)
		elif lighthouse.has("flare"):
			r.error("lighthouse.flare", "requires lighthouse.oil")
	if root.has("shadow"):
		var so: Variant = r.as_object(root["shadow"], "shadow")
		if so != null:
			c.shadow = _parse_shadow(r, so, "shadow")
	return c


## LT-70 §3: shadow.mundane {fire_interval_mult > 0, miss_chance_add 0..1} and
## shadow.occult {power_mult > 0}, both required inside the optional block.
static func _parse_shadow(r: ConfigReader, o: Dictionary, path: String) -> ShadowConfig:
	r.check_keys(o, SHADOW_FIELDS, path)
	var s := ShadowConfig.new()
	var mp := ConfigReader.join(path, "mundane")
	var mo: Variant = r.req_object(o, "mundane", path)
	if mo != null:
		r.check_keys(mo, ["fire_interval_mult", "miss_chance_add"], mp)
		s.mundane_fire_interval_mult = r.req_number(mo, "fire_interval_mult", mp, 0.0, INF, true)
		s.mundane_miss_chance_add = r.req_number(mo, "miss_chance_add", mp, 0.0, 1.0)
	var op := ConfigReader.join(path, "occult")
	var oo: Variant = r.req_object(o, "occult", path)
	if oo != null:
		r.check_keys(oo, ["power_mult"], op)
		s.occult_power_mult = r.req_number(oo, "power_mult", op, 0.0, INF, true)
	return s


static func _parse_beam(r: ConfigReader, o: Dictionary, path: String) -> BeamConfig:
	r.check_keys(o, BEAM_FIELDS, path)
	var b := BeamConfig.new()
	b.pattern = r.req_string(o, "pattern", path, BEAM_PATTERNS)
	b.turn_t = r.req_number(o, "turn_t", path, -1.0, 1.0)
	b.reach_cells = r.req_number(o, "reach_cells", path, 0.0, INF, true)
	b.half_width_ratio = r.req_number(o, "half_width_ratio", path, 0.0, INF, true)
	b.apex_north_cells = r.opt_number(o, "apex_north_cells", path, 0.0, 0.0)
	if b.reach_cells > 0.0 and b.apex_north_cells >= b.reach_cells:
		r.error(ConfigReader.join(path, "apex_north_cells"), "must be < reach_cells (%s), got %s"
			% [b.reach_cells, b.apex_north_cells])
	if b.pattern == "sweep" or o.has("sweep_edges"):
		b.sweep_edges = _parse_edges(r, o, path)
	var levels: Variant = r.req_array(o, "levels", path)
	if levels != null:
		if levels.is_empty():
			r.error(ConfigReader.join(path, "levels"), "must not be empty")
		var prev := 0
		for i in levels.size():
			var lp := ConfigReader.index(ConfigReader.join(path, "levels"), i)
			var lo: Variant = r.as_object(levels[i], lp)
			if lo == null:
				continue
			r.check_keys(lo, ["beams"] if i == 0 else ["beams", "upgrade_cost"], lp)
			var lv := BeamLevel.new()
			lv.beams = r.req_int(lo, "beams", lp, 1, 8)
			if lv.beams not in BEAM_COUNTS:
				r.error(ConfigReader.join(lp, "beams"), "must be one of [1, 2, 4, 8], got %d"
					% lv.beams)
			elif lv.beams < prev:
				r.error(ConfigReader.join(lp, "beams"), "must not decrease (previous level %d)"
					% prev)
			prev = maxi(prev, lv.beams)
			if i > 0:
				lv.upgrade_cost = r.req_int(lo, "upgrade_cost", lp, 1)
			b.levels.append(lv)
	var mp := ConfigReader.join(path, "mundane")
	var mo: Variant = r.req_object(o, "mundane", path)
	if mo != null:
		r.check_keys(mo, ["fire_interval_mult", "ignore_miss"], mp)
		b.mundane_fire_interval_mult = r.req_number(mo, "fire_interval_mult", mp, 0.0, INF, true)
		b.mundane_ignore_miss = r.req_bool(mo, "ignore_miss", mp)
	var op := ConfigReader.join(path, "occult")
	var oo: Variant = r.req_object(o, "occult", path)
	if oo != null:
		r.check_keys(oo, ["power_mult"], op)
		b.occult_power_mult = r.req_number(oo, "power_mult", op, 0.0, INF, true)
	var ep := ConfigReader.join(path, "enemy")
	var eo: Variant = r.req_object(o, "enemy", path)
	if eo != null:
		r.check_keys(eo, ["cancel_madness_buff"], ep)
		b.cancel_madness_buff = r.req_bool(eo, "cancel_madness_buff", ep)
	return b


## sweep_edges: two non-zero [x, y] vectors with edges[0] x edges[1] > 0 (an arc under 180°
## from edges[0] counter-clockwise to edges[1]).
static func _parse_edges(r: ConfigReader, o: Dictionary, path: String) -> Array:
	var sp := ConfigReader.join(path, "sweep_edges")
	var arr: Variant = r.req_array(o, "sweep_edges", path)
	if arr == null:
		return []
	if arr.size() != 2:
		r.error(sp, "expected 2 edge vectors, got %d" % arr.size())
		return []
	var out := []
	for i in 2:
		var ip := ConfigReader.index(sp, i)
		var v: Variant = r.as_array(arr[i], ip)
		if v == null:
			return []
		if v.size() != 2:
			r.error(ip, "expected [x, y], got %d values" % v.size())
			return []
		var n := r.errors.size()
		var x := r.as_number(v[0], ConfigReader.index(ip, 0))
		var y := r.as_number(v[1], ConfigReader.index(ip, 1))
		if r.errors.size() > n:
			return []
		if x == 0.0 and y == 0.0:
			r.error(ip, "must not be the zero vector")
			return []
		out.append([x, y])
	if out[0][0] * out[1][1] - out[0][1] * out[1][0] <= 0.0:
		r.error(sp, "edges[1] must lie counter-clockwise of edges[0], under 180°")
		return []
	return out


static func _parse_flare(r: ConfigReader, o: Dictionary, path: String,
		beam: BeamConfig) -> FlareConfig:
	r.check_keys(o, FLARE_FIELDS, path)
	var f := FlareConfig.new()
	f.cost_oil = r.req_int(o, "cost_oil", path, 1)
	var n := r.errors.size()
	f.seconds = _parse_flare_seconds(r, o, path, beam)
	var ok := r.errors.size() == n and not f.seconds.is_empty()
	n = r.errors.size()
	f.cooldown_seconds = r.req_number(o, "cooldown_seconds", path, 0.0, INF, true)
	if ok and r.errors.size() == n and f.cooldown_seconds <= f.seconds.max():
		r.error(ConfigReader.join(path, "cooldown_seconds"),
			"must be > every seconds entry (%s), got %s"
			% [ConfigReader.fmt(f.seconds.max()), ConfigReader.fmt(f.cooldown_seconds)])
	f.enemy_speed_mult = r.req_number(o, "enemy_speed_mult", path, 0.0, 1.0, true)
	return f


## LT-69: flare.seconds, one number > 0 per beam level (the burn time at that lighthouse
## level). Without a parsed beam only the range check runs (the beam's own errors are reported).
static func _parse_flare_seconds(r: ConfigReader, o: Dictionary, path: String,
		beam: BeamConfig) -> Array[float]:
	var out: Array[float] = []
	var sp := ConfigReader.join(path, "seconds")
	var arr: Variant = r.req_array(o, "seconds", path)
	if arr == null:
		return out
	if beam != null and beam.levels.size() > 0 and arr.size() != beam.levels.size():
		r.error(sp, "must have one entry per beam level (%d), got %d"
			% [beam.levels.size(), arr.size()])
		return out
	if arr.is_empty():
		r.error(sp, "must not be empty")
		return out
	for i in arr.size():
		out.append(r.as_number(arr[i], ConfigReader.index(sp, i), 0.0, INF, true))
	return out


static func _parse_oil(r: ConfigReader, o: Dictionary, path: String,
		flare: FlareConfig) -> OilConfig:
	r.check_keys(o, OIL_FIELDS, path)
	var c := OilConfig.new()
	c.price = r.req_int(o, "price", path, 1)
	var min_cap := flare.cost_oil if flare != null and flare.cost_oil >= 1 else 1
	c.cap = r.req_int(o, "cap", path, min_cap)
	c.start = r.req_int(o, "start", path, 0, maxi(c.cap, 0))
	return c


## LT-140: a colour [r, g, b] or [r, g, b, a], each in 0..1, as [r, g, b, a] (alpha 1 when
## absent); `fallback` on error. LT-199: plain floats, sim/ names no Color.
static func _color(r: ConfigReader, v: Variant, path: String,
		fallback: Array[float]) -> Array[float]:
	var arr: Variant = r.as_array(v, path)
	if arr == null:
		return fallback
	if arr.size() != 3 and arr.size() != 4:
		r.error(path, "expected 3 or 4 numbers, got %d" % arr.size())
		return fallback
	var n := r.errors.size()
	var ch: Array[float] = []
	for i in arr.size():
		ch.append(r.as_number(arr[i], ConfigReader.index(path, i), 0.0, 1.0))
	if r.errors.size() != n:
		return fallback
	if ch.size() == 3:
		ch.append(1.0)
	return ch


## The relic kind `id`, or null when unknown.
func relic(id: String) -> RelicKind:
	for k in relics:
		if k.id == id:
			return k
	return null


## Relic kind ids in config order.
func relic_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in relics:
		out.append(k.id)
	return out
