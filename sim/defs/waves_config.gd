class_name WavesConfig
extends RefCounted
## waves.json (GDD §8): the optional build phase timer and the ordered wave list.

const FIELDS := ["build_phase_seconds", "waves", "town_walk_cells"]
## LT-244: the longest town walk, the town ground's width in text columns (TownRules.DEPTH +
## TownRules.HEATH; defs may not name sim/rules, so the value is repeated here and pinned by a
## test). A longer walk would start the walker on the sea west of the town.
const TOWN_WALK_MAX := 4

## LT-221 (LT-211 §6): optional, >= 0. Absent or 0 = no day timer: the day lasts until
## call_wave and its luck comes from the rooms (RoomSystem.night_luck). A positive value keeps
## the LT-27 timer and the early-call luck (test fixtures, old lab variants).
var build_phase_seconds := 0.0
## LT-244 (§4.1): optional, >= 0: the street cells a land enemy walks through Innsmouth before it
## enters a town route (TownRules.walk_cells); -1 = absent (TownRules.DEPTH on a town map). 0
## turns the walk off (the lab's control arm); at most TOWN_WALK_MAX (a config error above).
## Ignored on maps without a town.
var town_walk_cells := -1
var waves: Array[Wave] = []


## `enemy_ids` is the set of ids in enemies.json for the cross-reference check,
## or null when enemies.json could not be read (the check is then skipped).
static func parse(r: ConfigReader, root: Dictionary, enemy_ids: Variant) -> WavesConfig:
	r.check_keys(root, FIELDS, "")
	var c := WavesConfig.new()
	c.build_phase_seconds = r.opt_number(root, "build_phase_seconds", "", 0.0, 0.0)
	if root.has("town_walk_cells"):
		c.town_walk_cells = r.as_int(root["town_walk_cells"], "town_walk_cells", 0, TOWN_WALK_MAX)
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

	const WAVE_FIELDS := ["groups", "hp_mult", "speed_mult", "flood", "side", "rift"]

	var groups: Array[SpawnGroup] = []
	## LT-111: optional per-wave multipliers on every enemy's spawn HP and base speed
	## (absent = 1.0, range (0, 10]). Not SimEnemy.speed_mult (the runtime slow factor).
	var hp_mult := 1.0
	var speed_mult := 1.0
	## LT-179: the wave's flood; null = no flood.
	var flood: Flood = null
	## LT-192: the wave's rifts; null = no rift.
	var rift: Rift = null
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
		if obj.has("rift"):
			var rp := ConfigReader.join(path, "rift")
			var ro: Variant = r.as_object(obj["rift"], rp)
			if ro != null:
				w.rift = Rift.parse(r, ro, rp, enemy_ids)
		if obj.has("side"):
			w.side_given = true
			w.side = r.as_string(obj["side"], ConfigReader.join(path, "side"), MapDef.FRONTS)
		return w


## LT-179 (LT-18 §6): a wave's flood. `volume` cells of capacity flood from the sea along the
## channels (FloodRules); LT-233 (LT-210 §4.1): or a sea `level` instead, every passage below
## it that the sea reaches floods (exactly one of the two; `level` needs a v3 map with heights,
## range-checked against the map in GameConfig._check_flood_levels). At the peak `deep_ones`
## single Deep Ones (no pack roll) enter on the flooded cells. Rise starts `at_s` s after wave tick 0, lasts `rise_s`; the water falls for
## `fall_s`. `falloff` spreads the Deep Ones over the water bands (FloodRules.split).
## FALLOFFS / ENEMY live here, not in FloodRules: defs may not name sim/rules (G17).
class Flood:
	extends RefCounted

	const FLOOD_FIELDS := ["volume", "level", "deep_ones", "at_s", "rise_s", "fall_s", "falloff"]
	const FALLOFFS: PackedStringArray = ["linear", "front"]
	const ENEMY := "deep_one"  ## the enemy id every flood spawns

	var volume: int  ## >= 1, cells of capacity; 0 on a level flood
	var level := 0  ## LT-233: >= 1, the sea level; 0 on a volume flood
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
		if obj.has("level") and obj.has("volume"):
			r.error(path, "give \"volume\" or \"level\", not both")
		elif obj.has("level"):
			f.level = r.as_int(obj["level"], ConfigReader.join(path, "level"), 1)
		else:
			f.volume = r.req_int(obj, "volume", path, 1)
		f.deep_ones = r.req_int(obj, "deep_ones", path, 0)
		f.at_s = r.opt_number(obj, "at_s", path, 0.0, 0.0)
		f.rise_s = r.opt_number(obj, "rise_s", path, 3.0, 0.0)
		f.fall_s = r.opt_number(obj, "fall_s", path, 3.0, 0.0)
		if obj.has("falloff"):
			f.falloff = r.as_string(obj["falloff"], ConfigReader.join(path, "falloff"), FALLOFFS)
		return f


## LT-192 (LT-168 §3): a wave's rifts. Up to `count` sites are drawn at the build start in the
## land channels `near` .. `near + spread` cells from L (RiftRules.band, floored at the
## barricade floor); they open `at_s` s after wave tick 0 and spawn `spawns` (split over the
## sites, halved on a lit site at the wave start) over `open_s` s.
class Rift:
	extends RefCounted

	const RIFT_FIELDS := ["count", "near", "spread", "at_s", "open_s", "spawns"]

	var count: int  ## >= 1, sites wanted
	var near: int  ## >= 0, band start in cells from L
	var spread: int  ## >= 0, band width in cells
	var at_s := 0.0  ## >= 0, opening after wave tick 0
	var open_s := 8.0  ## >= 0, spawn window
	var spawns: Array[Spawn] = []  ## non-empty, one per type, data order

	static func parse(r: ConfigReader, obj: Dictionary, path: String,
			enemy_ids: Variant) -> Rift:
		r.check_keys(obj, RIFT_FIELDS, path)
		var f := Rift.new()
		f.count = r.req_int(obj, "count", path, 1)
		f.near = r.req_int(obj, "near", path, 0)
		f.spread = r.req_int(obj, "spread", path, 0)
		f.at_s = r.opt_number(obj, "at_s", path, 0.0, 0.0)
		f.open_s = r.opt_number(obj, "open_s", path, 8.0, 0.0)
		var spawns: Variant = r.req_array(obj, "spawns", path)
		if spawns != null:
			var sp := ConfigReader.join(path, "spawns")
			if spawns.is_empty():
				r.error(sp, "must not be empty")
			var seen := {}
			for i in spawns.size():
				var ip := ConfigReader.index(sp, i)
				var so: Variant = r.as_object(spawns[i], ip)
				if so == null:
					continue
				var s := Spawn.parse(r, so, ip, enemy_ids)
				if not s.enemy_id.is_empty() and seen.has(s.enemy_id):
					# kept, so spawns[k] stays data index k for the cross-checks' paths
					r.error(ConfigReader.join(ip, "type"), "duplicate type \"%s\"" % s.enemy_id)
				seen[s.enemy_id] = true
				f.spawns.append(s)
		return f


	## One `spawns` entry of a rift: `count` creatures of `enemy_id` in all, before the split.
	class Spawn:
		extends RefCounted

		const SPAWN_FIELDS := ["type", "count"]

		var enemy_id: String
		var count: int  ## >= 1

		static func parse(r: ConfigReader, obj: Dictionary, path: String,
				enemy_ids: Variant) -> Spawn:
			r.check_keys(obj, SPAWN_FIELDS, path)
			var s := Spawn.new()
			s.enemy_id = r.req_string(obj, "type", path)
			if enemy_ids != null and not s.enemy_id.is_empty() \
					and not enemy_ids.has(s.enemy_id):
				r.error(ConfigReader.join(path, "type"), "unknown enemy \"%s\"" % s.enemy_id)
			s.count = r.req_int(obj, "count", path, 1)
			return s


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
