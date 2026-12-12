class_name SpawnSystem
extends RefCounted
## LT-83 (B8 of LT-65 §3.1 Spawn): where enemies enter, march, leak and leave. Owns
## state.enemies (append in _enter, compaction), state.lighthouse_hp (leaks), e.distance /
## e.prev_distance (move, push_back), the LT-63 pack queue and the fakes' dissolve. Built once
## by the sim facade, which orders the step slots and forwards the public names. Combat holds
## this system (push_back). Spawn needs no system of its own except the allied units' slot-8
## compaction, which the facade wires through a method Callable (set_ally_compact; it keeps
## the object id, not a reference, so there is no RefCounted cycle). LT-176: ground walkers
## stop before a standing barricade on their route and breach it (BarricadeSystem, set by the
## facade; none in a bare-system test).

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
## LT-109 §2.3: route id -> the SimRoute its walkers / flyers get, and the cells each was built
## from. A cached route is reused while the plan's cells of its id are equal (on a fixed map
## one ground route serves the whole run); new cells build a new SimRoute and enemies already
## on their way keep the old one (SimRoute is immutable; the view relies on it).
var _ground_cache: Dictionary[String, SimRoute] = {}
var _ground_cells: Dictionary[String, Array] = {}
var _air_cache: Dictionary[String, SimRoute] = {}
var _air_cells: Dictionary[String, Array] = {}
## LT-172: the map's route source for the no-RouteSystem fallback (_route_cells), built on its
## first use and kept (a v2 map has no `routes`; its cells come from the field provider).
var _fallback: RouteProvider
## AllySystem.compact, set by the facade after both systems exist.
var _compact_allies: Callable
## LT-63: pack members not entered yet, queue order: [due_tick, EnemyDef, is_fake, pack_of,
## route_id] (LT-109: the leader's route id).
## Sim only (fakes are queued too, LT-12 §1); real members enter in slot 7, fake ones in
## slot 8 after the dawn check (release_pack_members).
var _pack_queue: Array = []
## LT-244 (§4.1): town walkers not entered yet, queue order: [due_tick, EnemyDef, is_fake,
## pack_of, route_id, start_tick]. A ground enemy spawned on a town route (TownRules) walks the
## street first: it is in no state list (untouchable, not a target) and enters at the entry on
## due_tick, real ones in slot 7, fakes in slot 8b (release_town_walkers).
var _town_queue: Array = []
## LT-106: the trait API, set by the facade once (set_trait_host).
var _host: TraitHost
## LT-176: stop_for / hit / breach_dps; null = no barricades (set_barricades).
var _barricades: BarricadeSystem


func _init(ctx: SimContext) -> void:
	_ctx = ctx
	_state = ctx.state
	_config = ctx.config


## The facade wires the allied units' compaction once (AllySystem.compact).
func set_ally_compact(compact_allies: Callable) -> void:
	_compact_allies = compact_allies


## The facade wires the trait API once (LT-106), before the first spawn.
func set_trait_host(host: TraitHost) -> void:
	_host = host


## The facade wires the barricades once (LT-176); null leaves move() barricade-free.
func set_barricades(b: BarricadeSystem) -> void:
	_barricades = b


## Spawns `def_id` at the start of route `route_id` ("" = the plan's default route; LT-109)
## (one spawn event). LT-106: a `pack` enemy's
## PackTrait.on_spawn then rolls min..max members (on SPAWN, or SANITY for a fake, LT-12 §2)
## and queues members 1..count-1 (queue_pack_member; LT-63: a real one enters in slot 7
## before the spawner's spawns, a fake one in slot 8 after the dawn check). Returns the
## first new id, or 0 if `def_id` is unknown or the outcome is set (then nothing changes and
## no event is emitted). LT-244: with `walk` (the spawn-event callers: WaveDirector,
## ScriptedSpawner, HallucinationSystem) a ground enemy on a town route while
## TownRules.walk_cells > 0 is queued as a town walker instead (_queue_town_walker; returns 0,
## no event): it enters later, the pack roll and its on_spawn hooks then. Without `walk` (a
## direct call) it enters at once and its id is returned, as before LT-244.
func spawn_enemy(def_id: String, is_fake := false, route_id := "", walk := false) -> int:
	if _state.outcome != SimEnums.Outcome.NONE:
		return 0
	if not _config.enemies.has(def_id):
		push_error("Simulation.spawn_enemy: unknown enemy \"%s\"" % def_id)
		return 0
	var def: EnemyDef = _config.enemies[def_id]
	if walk and _queue_town_walker(def, is_fake, route_id):
		return 0
	return _enter(def, is_fake, 0, true, route_id)


## LT-244 (§4.1): queues `def` as a town walker when it is a ground enemy, the walk is on
## (TownRules.walk_cells > 0) and its resolved route is a town route; returns whether it did.
## due_tick = tick + ceil(walk_cells x UNITS_PER_CELL / base units per tick), the base units
## exactly as _enter will set them (the wave's speed_mult, no slows). A speed of 0 never walks.
@warning_ignore("integer_division")
func _queue_town_walker(def: EnemyDef, is_fake: bool, route_id: String) -> bool:
	if def.flying:
		return false
	var cells := TownRules.walk_cells(_config)
	if cells <= 0:
		return false
	var id := _resolve_route_id(route_id)
	if not TownRules.is_town_route(_config.map, id):
		return false
	var units := _base_units(def, _wave_mults())
	if units <= 0:
		return false
	var walk := cells * SimTime.UNITS_PER_CELL
	var ticks := (walk + units - 1) / units
	_town_queue.append([_state.tick + ticks, def, is_fake, 0, id, _state.tick])
	return true


## LT-179: one flood Deep One (any `def_id`) enters at the first of `cells` and walks them to
## L (route id `route_id`: FloodRules.ROUTE_ID, LT-192 RiftRules.ROUTE_ID); empty `cells` = the start of the plan's default route
## (§5 Q5). `from_event` false: no pack roll, no SPAWN draw. Same guards and return as
## spawn_enemy.
func spawn_on_cells(def_id: String, cells: Array[Vector2i],
		route_id := FloodRules.ROUTE_ID) -> int:
	if _state.outcome != SimEnums.Outcome.NONE:
		return 0
	if not _config.enemies.has(def_id):
		push_error("Simulation.spawn_on_cells: unknown enemy \"%s\"" % def_id)
		return 0
	var def: EnemyDef = _config.enemies[def_id]
	if cells.is_empty():
		return _enter(def, false, 0, false, "")
	return _enter(def, false, 0, false, route_id,
		SimRoute.from_cells(_config.map.grid, cells))


## LT-63 / LT-106 (TraitHost.queue_pack_member): one pack member enters at `due_tick` with
## pack_of `pack_of` on route `route_id` (LT-109: the leader's), queue order
## (release_pack_members).
func queue_pack_member(due_tick: int, def: EnemyDef, is_fake: bool, pack_of: int,
		route_id := "") -> void:
	_pack_queue.append([due_tick, def, is_fake, pack_of, route_id])


## LT-63: true while a real pack member is queued and not entered yet (a wave is not
## cleared and the run is not won before it has entered).
## LT-244: real town walkers count too.
func has_queued_real_members() -> bool:
	for q: Array in _pack_queue:
		if not q[2]:
			return true
	for q: Array in _town_queue:
		if not q[2]:
			return true
	return false


## LT-63: every queued pack member with is_fake == `fakes` whose due tick has come enters,
## queue order (slot 7 for real members, slot 8 for fake ones). Draws no RNG itself (a
## member's on_spawn hooks run with from_event false; pack does not roll again). Anything a
## hook queues meanwhile goes after the members still waiting.
func release_pack_members(fakes: bool) -> void:
	if _pack_queue.is_empty():
		return
	var queued := _pack_queue
	_pack_queue = []
	var left: Array = []
	for q: Array in queued:
		if bool(q[2]) != fakes or int(q[0]) > _state.tick:
			left.append(q)
		else:
			_enter(q[1], q[2], q[3], false, q[4])
	left.append_array(_pack_queue)
	_pack_queue = left


## LT-244 (§4.1): every town walker with is_fake == `fakes` whose due tick has come enters at
## its route's entry, queue order (slot 7 for real walkers after the pack members, slot 8b for
## fakes), as the spawn event it came from: `from_event` true, so the pack roll and every other
## draw happen here, at entry. Anything queued meanwhile goes after the walkers still waiting.
func release_town_walkers(fakes: bool) -> void:
	if _town_queue.is_empty():
		return
	var queued := _town_queue
	_town_queue = []
	var left: Array = []
	for q: Array in queued:
		if bool(q[2]) != fakes or int(q[0]) > _state.tick:
			left.append(q)
		else:
			_enter(q[1], q[2], q[3], true, q[4])
	left.append_array(_town_queue)
	_town_queue = left


## LT-244: the queued town walkers, queue order, each [due_tick, EnemyDef, is_fake, pack_of,
## route_id, start_tick]. A copy of the queue; the entries are shared and read-only by contract
## (Simulation.snapshot builds SimSnapshot.town_walkers from them).
func town_walkers() -> Array:
	return _town_queue.duplicate()


## LT-67 (debug_end_night): the pack queue is emptied; LT-244: the town queue too.
func clear_pack_queue() -> void:
	_pack_queue.clear()
	_town_queue.clear()


## One enemy of `def` enters at the start of route `route_id` (_route_for) on this tick, with a new id and
## SPAWNED {def}, then its on_spawn trait hooks (LT-106; `from_event` false for a queued pack
## member); returns that id. LT-111: HP and base speed are scaled by the current
## wave's hp_mult / speed_mult (fakes and queued pack members alike); base_max_hp keeps
## def.hp for the HP caps. Unconditional multiply: x 1.0 is exact, so absent fields
## change nothing. LT-179: a given `route` (a flood Deep One's) is taken as is with
## `route_id`, no plan lookup and no cache.
func _enter(def: EnemyDef, is_fake: bool, pack_of: int, from_event: bool,
		route_id: String, route: SimRoute = null) -> int:
	var m := _wave_mults()
	var e := SimEnemy.new()
	e.id = _ctx.next_id()
	e.def = def
	e.hp = def.hp * m[0]
	e.max_hp = e.hp
	e.base_max_hp = def.hp
	e.is_fake = is_fake
	e.pack_of = pack_of
	e.spawn_tick = _state.tick
	e.base_units_per_tick = _base_units(def, m)
	# Flyers start at their route's start too (owner decision, §7 Q3) and fly straight to L.
	if route != null:
		e.route_id = route_id
		e.route = route
	else:
		e.route_id = _resolve_route_id(route_id)
		e.route = _route_for(e.route_id, def.flying)
	_state.enemies.append(e)
	_ctx.emit(SimEvent.Type.SPAWNED, e.id, {"def": def.id})
	if def.hooks & EnemyTrait.ON_SPAWN:
		for i in def.hook_traits.size():
			var tr := def.hook_traits[i]
			if tr.hooks() & EnemyTrait.ON_SPAWN:
				tr.on_spawn(_host, e, def.hook_params[i], from_event)
	return e.id


## Base units per tick of `def` under wave multipliers `m` (_wave_mults). One rounding:
## units_per_tick of the scaled speed (LT-111 §3). A tiny speed_mult must not round a moving
## enemy down to 0 (it would never arrive and the wave never clear): floor at 1 unit/tick when
## the unscaled speed moves. At x1.0 scaled == unscaled, so the floor changes nothing there.
func _base_units(def: EnemyDef, m: Array[float]) -> int:
	var units := SimTime.units_per_tick(def.speed * m[1])
	return maxi(units, mini(SimTime.units_per_tick(def.speed), 1))


## LT-192/S4: the default route ("" route id) under `plan`: on a two-front map its first group
## route, else (or with no plan / an empty one) the map's first route id. Pure; the rift
## preview reads it with route_next by day and route_now by night.
func default_route_id(plan: RoutePlan) -> String:
	if _config.map.two_front and plan != null and not plan.group_routes.is_empty():
		return plan.group_routes[0]
	return _config.map.route_ids[0]


## LT-109: `route_id`, or the default route ("" or unknown, the latter with an error) of the
## plan in force (state.route_now; the map's route ids when no RouteSystem set one: tests that
## build this system without the facade).
## LT-190: on a two-front map "" is the frozen wave's first group route (a route of the wave's
## side: hallucinated fakes and the flood's no-cell fallback enter on that side), ids[0] when
## no plan or an empty one is in force.
func _resolve_route_id(route_id: String) -> String:
	var ids := _config.map.route_ids
	if route_id.is_empty():
		return default_route_id(_state.route_now)
	if not _route_cells(route_id).is_empty():
		return route_id
	push_error("SpawnSystem: unknown route \"%s\", using \"%s\"" % [route_id, ids[0]])
	return ids[0]


## LT-109: the cells of route `id` in the plan in force: state.route_now, or the map's route
## provider when route_now is null (no RouteSystem; LT-172: the provider, so a v2 map gets its
## field cells too). Empty for an unknown id.
func _route_cells(id: String) -> Array:
	if _state.route_now != null:
		return _state.route_now.cells.get(id, [])
	if _fallback == null:
		_fallback = _config.map.route_provider()
	return _fallback.cells(id, PackedInt64Array())


## LT-109 §2.3: the SimRoute of route `id` (a known id): its cells for a walker, the straight
## line from its first to its last cell for a flyer. Cached per id while the cells are equal.
func _route_for(id: String, flying: bool) -> SimRoute:
	var cells := _route_cells(id)
	var cache := _air_cache if flying else _ground_cache
	var built := _air_cells if flying else _ground_cells
	if cache.has(id) and built[id] == cells:
		return cache[id]
	var grid := _config.map.grid
	var route: SimRoute
	if flying:
		route = SimRoute.straight(grid, cells[0], cells[-1])
	else:
		var typed: Array[Vector2i] = []
		typed.assign(cells)
		route = SimRoute.from_cells(grid, typed)
	cache[id] = route
	built[id] = cells
	return route


## LT-111: [hp_mult, speed_mult] of the current (or last started) wave; [1.0, 1.0] before
## wave 1, past the last wave, or with no waves config (ScriptedSpawner, test spawns).
func _wave_mults() -> Array[float]:
	var waves := _config.waves
	var i := _state.wave_index
	if waves == null or i < 1 or i > waves.waves.size():
		return [1.0, 1.0]
	var w: WavesConfig.Wave = waves.waves[i - 1]
	return [w.hp_mult, w.speed_mult]


## Slot 3: every live enemy walks one tick along its route. LT-176 §3: a ground walker stops
## at the nearest standing barricade ahead on its route (BarricadeSystem.stop_for); one that
## stands there with a step > 0 (not held or stunned) and is real breaches it for
## breach_dps x DT (fakes stop but deal nothing, LT-18 Q8). A barricade broken here is gone
## for the enemies after this one in the loop. With no barricade standing the check is
## skipped, so the arithmetic is the pre-LT-176 one.
func move() -> void:
	for e in _state.enemies:
		if not e.is_live():
			continue
		e.prev_distance = e.distance
		var step_units := roundi(e.base_units_per_tick * e.speed_mult)
		if _barricades == null or _state.barricades.is_empty() or e.def.flying:
			e.distance = clampi(e.distance + step_units, 0, e.route.length)
			continue
		var stop := _barricades.stop_for(e)
		e.distance = clampi(e.distance + step_units, 0, e.route.length)
		if stop.y == 0:
			continue
		e.distance = mini(e.distance, stop.x)
		if e.distance == stop.x and step_units > 0 and not e.is_fake:
			_barricades.hit(stop.y, _barricades.breach_dps(e.def) * SimTime.DT, e.id)


## LT-29 P5: moves `e` `cells` back along its own route (path walkers along the path,
## flyers along their straight line), never before its start. prev_distance follows, so the
## render does not slide it backwards through the tick. Distance only decreases, so leak
## and the outcome check are unaffected.
func push_back(e: SimEnemy, cells: float) -> void:
	e.distance = maxi(0, e.distance - roundi(cells * SimTime.UNITS_PER_CELL))
	e.prev_distance = e.distance


## Every enemy at the end of its route leaks; all leaks of the tick are processed (§5).
## A fake never leaks: it dissolves there (LT-12 §3), no HP change, no LEAKED and no
## on_leak trait hook (LT-106; a real leak runs them after LEAKED).
func leak() -> void:
	for e in _state.enemies:
		if not e.is_live() or e.distance != e.route.length:
			continue
		if e.is_fake:
			e.dissolved = true
			_ctx.emit(SimEvent.Type.FAKE_DISSOLVED, e.id, {"reason": "lighthouse"})
			continue
		e.leaked = true
		_state.lighthouse_hp = maxi(0, _state.lighthouse_hp - e.def.leak_damage)
		_ctx.emit(SimEvent.Type.LEAKED, e.id,
			{"damage": e.def.leak_damage, "hp_after": _state.lighthouse_hp})
		var d := e.def
		if d.hooks & EnemyTrait.ON_LEAK:
			for i in d.hook_traits.size():
				var tr := d.hook_traits[i]
				if tr.hooks() & EnemyTrait.ON_LEAK:
					tr.on_leak(_host, e, d.hook_params[i])


## LT-12 §5 (called by the wave director when a wave is cleared): every live fake, in id
## order, is marked dissolved with FAKE_DISSOLVED {reason}; then state.enemies is
## compacted again, so the build phase starts with no enemy in `state`. Fake pack members
## still queued (LT-63), due on this tick or later, are dropped without an event: they
## never entered. LT-244: so are fake town walkers.
func dissolve_fakes(reason: String) -> void:
	_pack_queue = _pack_queue.filter(func(q: Array) -> bool: return not q[2])
	_town_queue = _town_queue.filter(func(q: Array) -> bool: return not q[2])
	for e in _state.enemies:
		if e.is_live() and e.is_fake:
			e.dissolved = true
			_ctx.emit(SimEvent.Type.FAKE_DISSOLVED, e.id, {"reason": reason})
	compact()


## Slot 8: dead and leaked enemies leave state.enemies, then the gone allies leave
## state.allies (the same order as before LT-83).
func compact() -> void:
	var live: Array[SimEnemy] = []
	for e in _state.enemies:
		if e.is_live():
			live.append(e)
	_state.enemies = live
	_compact_allies.call()
