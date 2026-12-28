class_name GameConfig
extends RefCounted
## All balance data (GDD §10), built from parsed JSON roots (one per config file;
## ConfigLoader reads them from a directory).
## Pure data: no scene or Node dependencies, so the sim and tests can use it headless.
##
## Sections (LT-100): every config file is one row of `_sections()`; checks that span
## files are in `_cross_checks()` and run after all sections.
## Rule: a new mechanic's config is an OPTIONAL block (an optional key inside an existing
## file, as economy.json lighthouse.oil / lighthouse.flare; or a new file in a
## `required = false` row), and an absent block means the mechanic is OFF. Existing
## configs and fixtures then load unchanged, so suites that do not use the mechanic stay
## green. Adding a new optional file takes exactly one registry row (plus its field and
## parser).

const TOWERS_FILE := "towers.json"
const ENEMIES_FILE := "enemies.json"
const WAVES_FILE := "waves.json"
const ECONOMY_FILE := "economy.json"
const SANITY_FILE := "sanity.json"
const MAP_FILE := "map.json"
const CREW_FILE := "crew.json"  ## LT-32: optional; absent = crew off
const BARRICADES_FILE := "barricades.json"  ## LT-176: optional; absent = barricades off
const ROOMS_FILE := "rooms.json"  ## LT-220: optional; absent = rooms off. Shipped from LT-256

var towers: Dictionary[String, TowerDef] = {}
var enemies: Dictionary[String, EnemyDef] = {}
var waves: WavesConfig
var economy: EconomyConfig
var sanity: SanityConfig
var map: MapDef
## LT-32 §2.1: crew.json, or null when the file is absent. Parsed (and validated) also with
## `enabled: false`; read crew_on() for whether crew is in play.
var crew: CrewConfig
## LT-176: barricades.json, or null when the file is absent. Parsed (and validated) also with
## `enabled: false`; read barricades_on() for whether barricades are in play.
var barricades: BarricadeConfig
## LT-220 (LT-211): rooms.json, or null when the file is absent. Parsed (and validated) also
## with `enabled: false`; read rooms_on() for whether rooms are in play.
var rooms: RoomsConfig


## Builds and validates a config from already-parsed file roots (LT-102: the file IO is
## ConfigLoader's, outside sim/). Never returns a partial config: on any error `result.ok`
## is false, `result.config` is null and `result.errors` lists every problem found across
## all files. `roots`: file name ("towers.json") -> parsed root, any Variant (a Dictionary
## to be valid); a file absent from `roots` was not read. `read_errors`: file name -> Array
## of [path, message] recorded while reading that file (not found, unreadable, bad JSON,
## duplicate keys); they lead that file's errors, so the per-file error order is the one a
## read-then-parse load produces. A required section with no root and no read error gets
## "<file>: missing"; an optional one is off, no error. A key of `roots` or `read_errors`
## that names no registry file is an error ("<key>: not a config file (no registry row)"),
## reported after the sections' errors. The config may keep references to
## sub-dictionaries of `roots` (e.g. pack traits): the caller hands them over. `sections`
## replaces the registry (tests only: they inject an optional row no shipped file uses);
## empty means `_sections()`.
static func from_dicts(roots: Dictionary, read_errors: Dictionary = {},
		sections: Array[Array] = []) -> ConfigLoadResult:
	var result := ConfigLoadResult.new()
	var c := GameConfig.new()
	var ctx := {}  # values a later section's parser reads from an earlier one (enemy_ids)
	var known := {}
	for row: Array in (sections if not sections.is_empty() else _sections()):
		var file: String = row[0]
		known[file] = true
		var parse: Callable = row[1]
		var required: bool = row[2]
		var r := ConfigReader.new(file)
		var read: Array = read_errors.get(file, [])
		for e: Array in read:
			r.error(e[0], e[1])
		if roots.has(file):
			var root: Variant = roots[file]
			if typeof(root) != TYPE_DICTIONARY:
				r.error("", "root must be an object, got %s" % ConfigReader.type_name(root))
			else:
				# Parse step: pure, from the parsed root only.
				parse.call(r, root, c, ctx)
		elif required and read.is_empty():
			r.error("", "missing")
		result.errors.append_array(r.errors)
	# A caller mistake (a misspelt or stray file name) is an error too, after every section's
	# own errors, so valid input keeps its per-file order.
	var stray := {}
	for k: Variant in roots.keys() + read_errors.keys():
		if not (k is String and known.has(k)) and not stray.has(k):
			stray[k] = true
			result.errors.append("%s: not a config file (no registry row)" % str(k))
	for check: Callable in _cross_checks():
		result.errors.append_array(check.call(c))
	if result.ok:
		result.config = c
	return result


## The files a loader reads, as [file, required] pairs in registry order: from `sections`
## (the same test seam as from_dicts) or, when empty, `_sections()`. One table: a loader
## never keeps its own file list.
static func section_files(sections: Array[Array] = []) -> Array[Array]:
	var files: Array[Array] = []
	for row: Array in (sections if not sections.is_empty() else _sections()):
		files.append([row[0], row[2]])
	return files


## The section registry: one [file, parser, required] row per config file, loaded in this
## order (which is also the order of their errors). A parser is
## `func(r: ConfigReader, root: Dictionary, c: GameConfig, ctx: Dictionary) -> void`: it
## reports into `r` and fills its part of `c`; it may read what an earlier row put in `ctx`.
## A required row whose file is missing is an error ("file not found"); an optional row
## (required = false) whose file is missing leaves its part of `c` at the default (off).
static func _sections() -> Array[Array]:
	return [
		[ENEMIES_FILE, _parse_enemies, true],
		[TOWERS_FILE, _parse_towers, true],
		[WAVES_FILE, _parse_waves, true],
		[ECONOMY_FILE, _parse_economy, true],
		[SANITY_FILE, _parse_sanity, true],
		[MAP_FILE, _parse_map, true],
		[CREW_FILE, _parse_crew, false],  # LT-32: last, so the older files keep their error order
		[BARRICADES_FILE, _parse_barricades, false],  # LT-176: last, same reason
		[ROOMS_FILE, _parse_rooms, false],  # LT-220: last, same reason
	]


## Checks that span sections, run after every section is loaded, in this order. Each is
## `func(c: GameConfig) -> Array[String]` (formatted errors) and must cope with a section
## that is null (missing or broken).
static func _cross_checks() -> Array[Callable]:
	# LT-179, LT-190, LT-192: appended last, so older errors keep their order
	# LT-233: _check_flood_levels last for the same reason
	return [_check_drops, _check_routes, _check_flood, _check_sides, _check_rifts,
		_check_flood_levels]


static func _parse_enemies(r: ConfigReader, root: Dictionary, c: GameConfig,
		ctx: Dictionary) -> void:
	var map: Variant = _read_id_map(r, root, "enemies")
	if map == null:
		return
	# Waves resolve enemy references against every listed id, valid or not; absent
	# (enemies.json unreadable) means waves skip the cross-references.
	ctx["enemy_ids"] = map.keys()
	for id: String in map:
		var eo: Variant = r.as_object(map[id], ConfigReader.join("enemies", id))
		if eo != null:
			c.enemies[id] = EnemyDef.parse(r, id, eo, ConfigReader.join("enemies", id))


static func _parse_towers(r: ConfigReader, root: Dictionary, c: GameConfig,
		ctx: Dictionary) -> void:
	var map: Variant = _read_id_map(r, root, "towers")
	if map == null:
		return
	ctx["towers_reader"] = r  # LT-32: crew.json checks its kinds only on a clean towers.json
	for id: String in map:
		var to: Variant = r.as_object(map[id], ConfigReader.join("towers", id))
		if to != null:
			c.towers[id] = TowerDef.parse(r, id, to, ConfigReader.join("towers", id))
	# LT-47 (P11): the board tells towers apart by their glyph.
	var glyph_of: Dictionary[String, String] = {}
	for id: String in c.towers:
		var g: String = c.towers[id].glyph
		if glyph_of.has(g):
			r.error(ConfigReader.join("towers", id),
				"glyph \"%s\" is already used by tower \"%s\"" % [g, glyph_of[g]])
		else:
			glyph_of[g] = id


static func _parse_waves(r: ConfigReader, root: Dictionary, c: GameConfig,
		ctx: Dictionary) -> void:
	c.waves = WavesConfig.parse(r, root, ctx.get("enemy_ids"))


static func _parse_economy(r: ConfigReader, root: Dictionary, c: GameConfig,
		_ctx: Dictionary) -> void:
	c.economy = EconomyConfig.parse(r, root)


static func _parse_sanity(r: ConfigReader, root: Dictionary, c: GameConfig,
		_ctx: Dictionary) -> void:
	c.sanity = SanityConfig.parse(r, root)


static func _parse_map(r: ConfigReader, root: Dictionary, c: GameConfig,
		_ctx: Dictionary) -> void:
	c.map = MapDef.parse(r, root)


static func _parse_crew(r: ConfigReader, root: Dictionary, c: GameConfig,
		ctx: Dictionary) -> void:
	c.crew = CrewConfig.parse(r, root)
	var tr: ConfigReader = ctx.get("towers_reader")
	if tr != null and tr.errors.is_empty():
		_check_crew(r, c)


static func _parse_barricades(r: ConfigReader, root: Dictionary, c: GameConfig,
		ctx: Dictionary) -> void:
	c.barricades = BarricadeConfig.parse(r, root, ctx.get("enemy_ids", []))


static func _parse_rooms(r: ConfigReader, root: Dictionary, c: GameConfig,
		ctx: Dictionary) -> void:
	c.rooms = RoomsConfig.parse(r, root)
	var tr: ConfigReader = ctx.get("towers_reader")
	if tr != null and tr.errors.is_empty():
		_check_rooms(r, c)


## LT-176: true when barricades.json is present and `enabled`; false when the file is absent
## or `enabled: false`.
func barricades_on() -> bool:
	return barricades != null and barricades.enabled


## LT-32: true when crew.json is present and `enabled` (crew in play: hire, crewed builds,
## posts); false when the file is absent or `enabled: false`.
func crew_on() -> bool:
	return crew != null and crew.enabled


## LT-220: true when rooms.json is present and `enabled` (towers locked behind rooms,
## hiring only with the room, dawn arrivals); false when the file is absent or
## `enabled: false`.
func rooms_on() -> bool:
	return rooms != null and rooms.enabled


## LT-67 (debug `--sandbox`, set by scenes/game.gd): a copy of this config whose
## economy.starting_gold is `gold` and, with an oil block, oil.start = oil.cap (the cap
## stays). Everything else is shared with this config, which is left unchanged.
func sandboxed(gold: int) -> GameConfig:
	var c: GameConfig = _shallow_copy(self, GameConfig.new())
	c.economy = _shallow_copy(economy, EconomyConfig.new())
	c.economy.starting_gold = gold
	if economy.oil != null:
		c.economy.oil = _shallow_copy(economy.oil, EconomyConfig.OilConfig.new())
		c.economy.oil.start = c.economy.oil.cap
	return c


## Copies every script variable of `from` into `to` (by reference) and returns `to`.
static func _shallow_copy(from: RefCounted, to: RefCounted) -> RefCounted:
	for p in from.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			to.set(p["name"], from.get(p["name"]))
	return to


## LT-27 §1.1 cross-file check: every enemy's `drops` key is a relic kind of economy.json
## (reported in enemies.json). Also reorders each enemy's drops into economy.relics order
## (the roll walks that order). Skipped when economy.json failed or lists no relics.
## Returns the errors.
static func _check_drops(c: GameConfig) -> Array[String]:
	var r := ConfigReader.new(ENEMIES_FILE)
	if c.economy == null or c.economy.relics.is_empty():
		return r.errors
	var kinds := c.economy.relic_ids()
	for id: String in c.enemies:
		var def := c.enemies[id]
		var ordered: Dictionary[String, int] = {}
		for kind in kinds:
			if def.drops.has(kind):
				ordered[kind] = def.drops[kind]
		for kind: String in def.drops:
			if not kinds.has(kind):
				r.error(ConfigReader.join(ConfigReader.join(ConfigReader.join("enemies", id),
					"drops"), kind), "unknown relic kind \"%s\"" % kind)
		def.drops = ordered
	return r.errors


## LT-109 cross-file check: every non-empty group "route" of waves.json is a route id of the
## map (reported in waves.json, path waves[i].groups[j].route). "any" is rejected until Map v2
## (LT-18) enables its draw. LT-190: on a two-front map a wave with a side names only routes
## of that side. Skipped when waves.json or map.json failed (no route ids). Returns the errors.
static func _check_routes(c: GameConfig) -> Array[String]:
	var r := ConfigReader.new(WAVES_FILE)
	if c.waves == null or c.map == null or c.map.route_ids.is_empty():
		return r.errors
	for i in c.waves.waves.size():
		var groups := c.waves.waves[i].groups
		var side := c.waves.waves[i].side
		for j in groups.size():
			var route := groups[j].route
			if route.is_empty():
				continue
			var path := ConfigReader.join(ConfigReader.index(ConfigReader.join(
				ConfigReader.index("waves", i), "groups"), j), "route")
			if route == "any":
				r.error(path, "route \"any\" is not supported before Map v2 (LT-18)")
			elif not c.map.route_ids.has(route):
				r.error(path, "unknown route \"%s\" (map routes: %s)"
					% [route, ", ".join(c.map.route_ids)])
			elif c.map.two_front and not side.is_empty() and c.map.route_side(route) != side:
				r.error(path, "route \"%s\" is on side \"%s\", not the wave's side \"%s\""
					% [route, c.map.route_side(route), side])
	return r.errors


## LT-179 cross-file check: a wave with a `flood` block needs a walking "deep_one" (its Deep
## Ones walk a field route; a missing one is reported by WavesConfig.Flood.parse). Reported in
## waves.json at waves[i].flood. Skipped when waves.json failed. Returns the errors.
static func _check_flood(c: GameConfig) -> Array[String]:
	var r := ConfigReader.new(WAVES_FILE)
	if c.waves == null:
		return r.errors
	var def: EnemyDef = c.enemies.get(WavesConfig.Flood.ENEMY)
	if def == null or not def.flying:
		return r.errors
	for i in c.waves.waves.size():
		if c.waves.waves[i].flood != null:
			r.error(ConfigReader.join(ConfigReader.index("waves", i), "flood"),
				"enemy \"%s\" must not be flying (it walks a field route)"
				% WavesConfig.Flood.ENEMY)
	return r.errors


## LT-233 (LT-210 §4.1) cross-file check of sea-level floods, reported in waves.json at
## waves[i].flood.level: a `level` flood needs a v3 map with heights and 1 <= level <=
## max_height() - 1. Skipped when waves.json or map.json failed. Returns the errors.
static func _check_flood_levels(c: GameConfig) -> Array[String]:
	var r := ConfigReader.new(WAVES_FILE)
	if c.waves == null or c.map == null:
		return r.errors
	for i in c.waves.waves.size():
		var f := c.waves.waves[i].flood
		if f == null or f.level == 0:
			continue
		var path := ConfigReader.join(ConfigReader.join(ConfigReader.index("waves", i), "flood"),
			"level")
		if c.map.version < 3:
			r.error(path, "a sea-level flood needs a v3 map with heights (map version %d)"
				% c.map.version)
		elif f.level > c.map.max_height() - 1:
			r.error(path, "level %d out of range 1..%d (the map's max height %d minus 1)"
				% [f.level, c.map.max_height() - 1, c.map.max_height()])
	return r.errors


## LT-190 (LT-168 §2.2, §2.3) cross-file check of wave sides, reported in waves.json: on a
## two-front map every wave has a `side` (X2), a flood wave is a sea wave (X4) whose Deep Ones
## may come from the sea (X6), and every group's enemy has the wave's front (X5); a one-front
## map has no `side` at all (X3, the only error of such a wave). Types not in enemies.json are
## skipped (reported elsewhere). Skipped when waves.json or map.json failed. Returns the errors.
static func _check_sides(c: GameConfig) -> Array[String]:
	var r := ConfigReader.new(WAVES_FILE)
	if c.waves == null or c.map == null or c.map.route_ids.is_empty():
		return r.errors
	for i in c.waves.waves.size():
		var w := c.waves.waves[i]
		var wp := ConfigReader.index("waves", i)
		if not c.map.two_front:
			if not w.side.is_empty():
				r.error(ConfigReader.join(wp, "side"), "the map has one front; remove \"side\"")
			continue
		if w.side.is_empty():
			if not w.side_given:  # a rejected side was reported by waves.json (W1)
				r.error(wp, "missing \"side\" (the map is two-front: \"land\" or \"sea\")")
			continue
		if w.flood != null:
			var fp := ConfigReader.join(wp, "flood")
			if w.side != "sea":
				r.error(fp, "a flood needs side \"sea\", the wave's side is \"%s\"" % w.side)
			var deep: EnemyDef = c.enemies.get(WavesConfig.Flood.ENEMY)
			if deep != null and not deep.has_front("sea"):
				r.error(fp, "enemy \"%s\" has no front \"sea\" (fronts: %s)"
					% [WavesConfig.Flood.ENEMY, ", ".join(deep.fronts)])
		for j in w.groups.size():
			var def: EnemyDef = c.enemies.get(w.groups[j].enemy_id)
			if def != null and not def.has_front(w.side):
				r.error(ConfigReader.join(ConfigReader.index(ConfigReader.join(wp, "groups"), j),
					"type"), "enemy \"%s\" has no front \"%s\" (fronts: %s)"
					% [def.id, w.side, ", ".join(def.fronts)])
	return r.errors


## LT-192 (LT-168 §3) cross-file check of wave rifts, reported in waves.json at waves[i].rift:
## on a two-front map a rift wave is a land wave (R1) and every rift type has the land front
## (R2); on any map no rift type flies (R3, its creatures walk a field route, Q4). R1 / R2 need
## a valid side (a missing or rejected one is _check_sides' X2 / W1 only) and map.json; types
## not in enemies.json are skipped (reported by WavesConfig). Skipped when waves.json failed.
static func _check_rifts(c: GameConfig) -> Array[String]:
	var r := ConfigReader.new(WAVES_FILE)
	if c.waves == null:
		return r.errors
	var fronts := c.map != null and not c.map.route_ids.is_empty() and c.map.two_front
	for i in c.waves.waves.size():
		var w := c.waves.waves[i]
		if w.rift == null:
			continue
		var rp := ConfigReader.join(ConfigReader.index("waves", i), "rift")
		var sided := fronts and not w.side.is_empty()
		if sided and w.side != "land":
			r.error(rp, "a rift needs side \"land\", the wave's side is \"%s\"" % w.side)
		var sp := ConfigReader.join(rp, "spawns")
		for k in w.rift.spawns.size():
			var def: EnemyDef = c.enemies.get(w.rift.spawns[k].enemy_id)
			if def == null:
				continue
			var tp := ConfigReader.join(ConfigReader.index(sp, k), "type")
			if sided and not def.has_front("land"):
				r.error(tp, "enemy \"%s\" has no front \"land\" (fronts: %s)"
					% [def.id, ", ".join(def.fronts)])
			if def.flying:
				r.error(tp, "enemy \"%s\" must not be flying (it walks a field route)" % def.id)
	return r.errors


## LT-32 §2.1 cross-file check, run by _parse_crew (the crew row is after towers.json)
## only when towers.json parsed without errors (no follow-on errors from a broken tower),
## also with `enabled: false`: no tower is named CrewConfig.POST_ID, every crew kind is a
## tower id, and its frame price `cost - per_tower * hire` is >= 0. Reports into `r`.
static func _check_crew(r: ConfigReader, c: GameConfig) -> void:
	if c.towers.has(CrewConfig.POST_ID):
		r.error("post", "tower id \"%s\" is reserved for posts; rename it in towers.json"
			% CrewConfig.POST_ID)
	for id: String in c.crew.crews:
		var path := ConfigReader.join("crews", id)
		var def: TowerDef = c.towers.get(id)
		if def == null:
			r.error(path, "unknown tower \"%s\"" % id)
			continue
		var k: CrewConfig.CrewKind = c.crew.crews[id]
		var crew_price := k.per_tower * k.hire
		if def.cost - crew_price < 0:
			r.error(path, "per_tower x hire (%d) exceeds the tower's cost (%d)"
				% [crew_price, def.cost])


## LT-220 (LT-211 §10) cross-file check, run by _parse_rooms (the rooms row is after towers
## and crew) only when towers.json parsed without errors, also with `enabled: false`: every
## `opens` target names a tower / an existing L3 branch of it, every tower is opened by some
## room (a tower no room opens could never be built), and, only when crew is on (§4c of the
## LT-220 edit map), every `people.kind` is a crew kind. Reports into `r`.
static func _check_rooms(r: ConfigReader, c: GameConfig) -> void:
	# LT-290 §2.1: a slot opens at a beam level the lighthouse has (1..number of levels)
	if c.economy != null and c.economy.beam != null:
		var top := c.economy.beam.levels.size()
		for sid: String in c.rooms.slots:
			if c.rooms.slots[sid].beam > top:
				r.error(ConfigReader.join(ConfigReader.join("slots", sid), "beam"),
					"beam L%d does not exist (the lighthouse has %d beam levels)"
					% [c.rooms.slots[sid].beam, top])
	var opened := {}
	for id: String in c.rooms.rooms:
		var room: RoomsConfig.Room = c.rooms.rooms[id]
		var path := ConfigReader.join("rooms", id)
		for i in room.opens.size():
			var t := room.opens[i]
			var tp := ConfigReader.index(ConfigReader.join(path, "opens"), i)
			if t.begins_with(RoomsConfig.TOWER_PREFIX):
				var tid := t.trim_prefix(RoomsConfig.TOWER_PREFIX)
				if not c.towers.has(tid):
					r.error(tp, "unknown tower \"%s\"" % tid)
				else:
					opened[tid] = true
			elif t.begins_with(RoomsConfig.BRANCH_PREFIX):
				var parts := t.trim_prefix(RoomsConfig.BRANCH_PREFIX).split(".")
				var def: TowerDef = c.towers.get(parts[0]) if parts.size() == 2 else null
				if def == null or not def.branches.has(parts[1]):
					r.error(tp, "unknown branch \"%s\" (expected <tower>.<a|b>)"
						% t.trim_prefix(RoomsConfig.BRANCH_PREFIX))
		if room.people != null and c.crew_on() and not c.crew.crews.has(room.people.kind):
			r.error(ConfigReader.join(ConfigReader.join(path, "people"), "kind"),
				"unknown crew kind \"%s\"" % room.people.kind)
	for tid: String in c.towers:
		if not opened.has(tid):
			r.error("rooms", "no room opens tower \"%s\"" % tid)


## Root of towers/enemies.json: {"<key>": {"<id>": {...}, ...}}. Returns the id map
## with invalid ids already reported (and dropped), or null.
static func _read_id_map(r: ConfigReader, root: Dictionary, key: String) -> Variant:
	r.check_keys(root, [key], "")
	var map: Variant = r.req_object(root, key, "")
	if map == null:
		return null
	if map.is_empty():
		r.error(key, "must not be empty")
	var out := {}
	for id: Variant in map:
		if r.check_id(str(id), ConfigReader.join(key, str(id))):
			out[id] = map[id]
	return out
