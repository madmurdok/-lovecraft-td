class_name WavesConfig
extends RefCounted
## waves.json (GDD §8): build phase timer and the ordered wave list.

const FIELDS := ["build_phase_seconds", "waves"]

var build_phase_seconds: float  ## > 0
var waves: Array[Wave] = []


## `enemy_ids` is the set of ids in enemies.json for the cross-reference check,
## or null when enemies.json could not be read (the check is then skipped).
static func parse(r: ConfigReader, root: Dictionary, enemy_ids: Variant) -> WavesConfig:
	r.check_keys(root, FIELDS, "")
	var c := WavesConfig.new()
	c.build_phase_seconds = r.req_number(root, "build_phase_seconds", "", 0.0, INF, true)
	var waves: Variant = r.req_array(root, "waves", "")
	if waves != null:
		if waves.is_empty():
			r.error("waves", "must not be empty")
		for i in waves.size():
			var wp := ConfigReader.index("waves", i)
			var wo: Variant = r.as_object(waves[i], wp)
			if wo != null:
				c.waves.append(Wave.parse(r, wo, wp, enemy_ids))
	return c


class Wave:
	extends RefCounted

	const WAVE_FIELDS := ["groups", "hp_mult", "speed_mult", "flood", "side"]

	var groups: Array[SpawnGroup] = []
	## LT-111: optional per-wave multipliers on every enemy's spawn HP and base speed
	## (absent = 1.0, range (0, 10]). Not SimEnemy.speed_mult (the runtime slow factor).
	var hp_mult := 1.0
	var speed_mult := 1.0
	## LT-179: the wave's flood; null = no flood.
	var flood: Flood = null
	## LT-190 (LT-168 §2.2): the front this wave comes from, one of MapDef.FRONTS; "" = absent
	## (a one-front map; routeless groups take the map's default route). Required on a
	## two-front map (GameConfig._check_sides).
	var side := ""
	## True when the wave names a `side`, valid or not: a rejected value (W1) is not also
	## reported as missing (X2).
	var side_given := false

	static func parse(r: ConfigReader, obj: Dictionary, path: String, enemy_ids: Variant) -> Wave:
		r.check_keys(obj, WAVE_FIELDS, path)
		var w := Wave.new()
		w.hp_mult = r.opt_number(obj, "hp_mult", path, 1.0, 0.0, 10.0, true)
		w.speed_mult = r.opt_number(obj, "speed_mult", path, 1.0, 0.0, 10.0, true)
		var groups: Variant = r.req_array(obj, "groups", path)
		if groups != null:
			var gp := ConfigReader.join(path, "groups")
			if groups.is_empty():
				r.error(gp, "must not be empty")
			for i in groups.size():
				var ip := ConfigReader.index(gp, i)
				var go: Variant = r.as_object(groups[i], ip)
				if go != null:
					w.groups.append(SpawnGroup.parse(r, go, ip, enemy_ids))
		if obj.has("flood"):
			var fp := ConfigReader.join(path, "flood")
			var fo: Variant = r.as_object(obj["flood"], fp)
			if fo != null:
				w.flood = Flood.parse(r, fo, fp, enemy_ids)
		if obj.has("side"):
			w.side_given = true
			w.side = r.as_string(obj["side"], ConfigReader.join(path, "side"), MapDef.FRONTS)
		return w


## LT-179 (LT-18 §6): a wave's flood. `volume` cells of capacity flood from the sea along the
## channels (FloodRules); at the peak `deep_ones` single Deep Ones (no pack roll) enter on the
## flooded cells. Rise starts `at_s` s after wave tick 0, lasts `rise_s`; the water falls for
## `fall_s`. `falloff` spreads the Deep Ones over the water bands (FloodRules.split).
## FALLOFFS / ENEMY live here, not in FloodRules: defs may not name sim/rules (G17).
class Flood:
	extends RefCounted

	const FLOOD_FIELDS := ["volume", "deep_ones", "at_s", "rise_s", "fall_s", "falloff"]
	const FALLOFFS: PackedStringArray = ["linear", "front"]
	const ENEMY := "deep_one"  ## the enemy id every flood spawns

	var volume: int  ## >= 1, cells of capacity
	var deep_ones: int  ## >= 0, single Deep Ones at the peak
	var at_s := 0.0  ## >= 0, rise start after wave tick 0
	var rise_s := 3.0  ## >= 0
	var fall_s := 3.0  ## >= 0
	var falloff := "linear"  ## one of FALLOFFS

	static func parse(r: ConfigReader, obj: Dictionary, path: String,
			enemy_ids: Variant) -> Flood:
		r.check_keys(obj, FLOOD_FIELDS, path)
		var f := Flood.new()
		if enemy_ids != null and not enemy_ids.has(ENEMY):
			r.error(path, "needs enemy \"%s\"" % ENEMY)
		f.volume = r.req_int(obj, "volume", path, 1)
		f.deep_ones = r.req_int(obj, "deep_ones", path, 0)
		f.at_s = r.opt_number(obj, "at_s", path, 0.0, 0.0)
		f.rise_s = r.opt_number(obj, "rise_s", path, 3.0, 0.0)
		f.fall_s = r.opt_number(obj, "fall_s", path, 3.0, 0.0)
		if obj.has("falloff"):
			f.falloff = r.as_string(obj["falloff"], ConfigReader.join(path, "falloff"), FALLOFFS)
		return f


## `count` spawn events of `enemy_id`, `interval` s apart, starting `delay` s
## after the wave starts. An enemy with a "pack" trait spawns a pack per event
## (members one by one, pack.spacing_s apart; LT-63). LT-109: optional "route", a route id of
## the map (= an entry name with Map v2, LT-18); absent = "" = the map's default route.
## GameConfig._check_routes checks it against map.route_ids.
class SpawnGroup:
	extends RefCounted

	const GROUP_FIELDS := ["type", "count", "interval", "delay", "route"]

	var enemy_id: String
	var count: int  ## >= 1
	var interval: float  ## >= 0
	var delay: float  ## >= 0
	var route := ""  ## LT-109: route id; "" = the map's default route

	static func parse(r: ConfigReader, obj: Dictionary, path: String,
			enemy_ids: Variant) -> SpawnGroup:
		r.check_keys(obj, GROUP_FIELDS, path)
		var g := SpawnGroup.new()
		g.enemy_id = r.req_string(obj, "type", path)
		if enemy_ids != null and not g.enemy_id.is_empty() and not enemy_ids.has(g.enemy_id):
			r.error(ConfigReader.join(path, "type"), "unknown enemy \"%s\"" % g.enemy_id)
		g.count = r.req_int(obj, "count", path, 1)
		g.interval = r.req_number(obj, "interval", path, 0.0)
		g.delay = r.opt_number(obj, "delay", path, 0.0, 0.0)
		g.route = r.opt_string(obj, "route", path)
		return g
