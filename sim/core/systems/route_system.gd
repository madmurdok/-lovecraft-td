class_name RouteSystem
extends RefCounted
## LT-109 §2.5-2.6: the one writer of state.route_now / state.route_next. Plans the next
## wave's routes at the build start (Simulation.on_build_start) and freezes that plan when the
## wave starts (Simulation.on_wave_start); SpawnSystem reads route_now. Cells come from the
## map's RouteProvider (LT-172: a FieldRouteProvider on a v2 map, one field per plan). No
## path draws: an "any" route (LT-18) will be one draw per group on the ROUTE stream through
## _ctx.randi_range, in group order. LT-172: plan_next emits ROUTE_PLANNED on a v2 map only
## (a v1 run emits nothing new, so golden digests stay put). LT-176: a plan adds the standing
## barricades' breach weight (BarricadeSystem.route_extra_cost; empty with none, so the
## pre-LT-176 call); a v1 map's FixedRouteProvider ignores it.
## LT-190 (LT-168 §2.2): a routeless group of a wave with a `side` takes that side's routes
## round-robin by group index (no draw); a wave without `side` keeps route_ids[0].

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
var _provider: RouteProvider
var _announce := false  ## LT-172: emit ROUTE_PLANNED (map version >= 2); set once in _init
var _barricades: BarricadeSystem  ## LT-176: the breach weight source; null = none


## Both plans start as the default plan (wave 0). Draws nothing, emits nothing (LT-80 §3).
## `barricades` null (a bare-system test) plans with no breach weight.
func _init(ctx: SimContext, barricades: BarricadeSystem = null) -> void:
	_ctx = ctx
	_barricades = barricades
	_state = ctx.state
	_config = ctx.config
	_provider = _config.map.route_provider()
	_announce = _config.map.version >= 2
	var plan := _plan(0, PackedStringArray())
	_state.route_now = plan
	_state.route_next = plan


## Builds route_next for wave `wave` (1-based): its group routes (group_routes) and the cells
## of every route. LT-172: on a v2 map then emits ROUTE_PLANNED (id 0, {wave, routes:
## used_ids of the new plan}).
func plan_next(wave: int) -> void:
	var ids := _provider.ids()
	_state.route_next = _plan(wave, group_routes(_config, wave))
	if _announce:
		_ctx.emit(SimEvent.Type.ROUTE_PLANNED, 0,
			{"wave": wave, "routes": Array(used_ids(_state.route_next, ids))})


## The wave starts: its plan made by day becomes the one spawns read.
func freeze() -> void:
	_state.route_now = _state.route_next


## LT-204 (extracted from plan_next): the route id per spawn group of wave `wave` (1-based):
## its "route", or the default route id when absent. A wave outside waves.json gets no group
## routes. LT-190: when the wave has a `side`, routeless group gi takes side_ids[gi % size]
## (map.side_route_ids; gi counts groups with an explicit route too). Pure: no draw, no event.
static func group_routes(config: GameConfig, wave: int) -> PackedStringArray:
	var ids := config.map.route_ids
	var groups := PackedStringArray()
	var waves := config.waves
	if waves != null and wave >= 1 and wave <= waves.waves.size():
		var w := waves.waves[wave - 1]
		var side_ids := PackedStringArray()
		if not w.side.is_empty():
			side_ids = config.map.side_route_ids(w.side)
		for gi in w.groups.size():
			var g := w.groups[gi]
			if not g.route.is_empty():
				groups.append(g.route)
			elif not side_ids.is_empty():
				groups.append(side_ids[gi % side_ids.size()])
			else:
				groups.append(ids[0])
	return groups


func _plan(wave: int, routes: PackedStringArray) -> RoutePlan:
	var plan := RoutePlan.new()
	plan.wave = wave
	plan.group_routes = routes
	var extra := PackedInt64Array() if _barricades == null else _barricades.route_extra_cost()
	plan.cells = _provider.all_cells(extra)
	return plan


## LT-109 §2.8 / LT-172: the route ids `plan`'s groups use (the default route_ids[0] when it
## names none), in `route_ids` order, each once. Simulation.planned_routes and
## planned_route_cells read the same rule.
static func used_ids(plan: RoutePlan, route_ids: PackedStringArray) -> PackedStringArray:
	var used := {}
	for id in plan.group_routes:
		used[id] = true
	if used.is_empty() and not route_ids.is_empty():
		used[route_ids[0]] = true
	var out := PackedStringArray()
	for id in route_ids:
		if used.has(id):
			out.append(id)
	return out
