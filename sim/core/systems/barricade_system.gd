class_name BarricadeSystem
extends RefCounted
## LT-176 (LT-18 §3, §6.1-6.2, §13 Q1/Q4/Q8; LT-80 system pattern): barricades on channel
## cells. The one writer of state.barricades / state.barricade_at. Built once by the sim facade
## after Economy and before RouteSystem (which reads route_extra_cost); the facade forwards the
## public names and re-plans the next wave's routes after every OK build / repair / remove.
## Every command answers NO_BARRICADES when barricades are off (GameConfig.barricades_on()),
## and with no barricade standing the route and move code take their pre-LT-176 paths, so a
## config without barricades.json behaves byte-identically. Draws no RNG.

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
var _economy: EconomySystem
## §6: the route field toward L over the walkable cells with no barricade weight, built once
## (pure arithmetic, emits and draws nothing). The floor ban and NOT_A_CHANNEL read it.
var _base: WalkField


func _init(ctx: SimContext, economy: EconomySystem) -> void:
	_ctx = ctx
	_state = ctx.state
	_config = ctx.config
	_economy = economy
	var map := _config.map
	_base = WalkField.over_cells(map.grid, map.lighthouse_cells(), map.walk_mask(),
		SimTime.UNITS_PER_CELL)


func barricades_on() -> bool:
	return _config.barricades_on()


## Build price (0 when barricades are off).
func cost() -> int:
	return _config.barricades.cost if barricades_on() else 0


## §6: live barricades allowed now: max_count + per_lighthouse_level x lighthouse level
## (L1 = level 0). 0 when barricades are off.
func cap() -> int:
	if not barricades_on():
		return 0
	var c := _config.barricades
	return c.max_count + c.per_lighthouse_level * _state.lighthouse_level


## §6: `cell` is in the floor: reached by the base field at a cost below floor_cells cells
## (L has cost 0). Unreached cells are not in the floor. False when barricades are off.
func in_floor(cell: Vector2i) -> bool:
	if not barricades_on():
		return false
	var c := _base.cost_at(cell)
	return c != WalkField.UNREACHED \
		and c < _config.barricades.floor_cells * SimTime.UNITS_PER_CELL


## LT-179: the base field (no barricade weight) the floor is read from; FloodSystem shares it
## so flood and barricades have one floor. Read-only by contract.
func base_field() -> WalkField:
	return _base


func barricade_by_id(id: int) -> SimBarricade:
	for b in _state.barricades:
		if b.id == id:
			return b
	return null


## Whether build_barricade(cell) would be applied now; OK or the first failing reason in this
## order: OUTCOME_REACHED, NO_BARRICADES, NOT_A_CHANNEL (not a walkable cell, an entry / the
## spawn, L, or not reached by the base field), IN_FLOOR, RIFT_SITE (LT-192: a site drawn for
## the next or current wave's rift), OCCUPIED (a barricade there, or a
## live ground enemy on the cell), BARRICADE_CAP, NOT_ENOUGH_GOLD, NOT_BUILD_PHASE (at night,
## SimContext.day_only, last). Changes nothing.
func can_build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	if _state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if not barricades_on():
		return SimCommand.CommandResult.NO_BARRICADES
	if not _is_channel(cell):
		return SimCommand.CommandResult.NOT_A_CHANNEL
	if in_floor(cell):
		return SimCommand.CommandResult.IN_FLOOR
	if _state.rift_sites.has(cell):
		return SimCommand.CommandResult.RIFT_SITE
	if _state.barricade_at.has(cell) or _ground_enemy_on(cell):
		return SimCommand.CommandResult.OCCUPIED
	if _state.barricades.size() >= cap():
		return SimCommand.CommandResult.BARRICADE_CAP
	if _state.gold < cost():
		return SimCommand.CommandResult.NOT_ENOUGH_GOLD
	return _ctx.day_only()


## Player command (day only): a fresh barricade (hp = max_hp = config hp, built_today) on
## `cell` with the next entity id. Logs [tick, "build_barricade", cell]; emits BARRICADE_BUILT
## {cell, cost, hp} then GOLD_CHANGED "barricade". The facade re-plans after an OK.
func build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	var result := can_build_barricade(cell)
	if result != SimCommand.CommandResult.OK:
		return result
	var price := cost()
	var b := SimBarricade.new()
	b.id = _ctx.next_id()
	b.cell = cell
	b.hp = _config.barricades.hp
	b.max_hp = b.hp
	b.build_tick = _state.tick
	b.built_today = true
	_state.barricades.append(b)
	_state.barricade_at[cell] = b.id
	_ctx.log_command([_state.tick, "build_barricade", cell])
	_ctx.emit(SimEvent.Type.BARRICADE_BUILT, b.id, {"cell": cell, "cost": price, "hp": b.hp})
	_economy.add_gold(-price, "barricade", b.id)
	return SimCommand.CommandResult.OK


## Pro rata repair price (LT-18 Q4): ceil(cost x missing HP / max HP); 0 at full HP.
func repair_cost(b: SimBarricade) -> int:
	return ceili(cost() * (b.max_hp - b.hp) / b.max_hp)


## Remove refund (Q2, like towers): cost x ratio x HP fraction, rounded once; ratio is
## economy.same_day_refund_ratio while built_today, else economy.sell_refund_ratio.
func remove_refund(b: SimBarricade) -> int:
	var e := _config.economy
	var ratio := e.same_day_refund_ratio if b.built_today else e.sell_refund_ratio
	return roundi(cost() * ratio * b.hp / b.max_hp)


## Whether repair_barricade(id) would be applied now; OK or the first failing reason in this
## order: OUTCOME_REACHED, NO_BARRICADES, NO_SUCH_BARRICADE, FULL_HP, NOT_ENOUGH_GOLD,
## NOT_BUILD_PHASE (last). Changes nothing.
func can_repair_barricade(id: int) -> SimCommand.CommandResult:
	if _state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if not barricades_on():
		return SimCommand.CommandResult.NO_BARRICADES
	var b := barricade_by_id(id)
	if b == null:
		return SimCommand.CommandResult.NO_SUCH_BARRICADE
	if b.hp >= b.max_hp:
		return SimCommand.CommandResult.FULL_HP
	if _state.gold < repair_cost(b):
		return SimCommand.CommandResult.NOT_ENOUGH_GOLD
	return _ctx.day_only()


## Player command (day only): HP back to max for repair_cost. Logs
## [tick, "repair_barricade", id]; emits BARRICADE_REPAIRED {cell, cost, hp} then
## GOLD_CHANGED "barricade_repair". The facade re-plans after an OK.
func repair_barricade(id: int) -> SimCommand.CommandResult:
	var result := can_repair_barricade(id)
	if result != SimCommand.CommandResult.OK:
		return result
	var b := barricade_by_id(id)
	var price := repair_cost(b)
	b.hp = b.max_hp
	_ctx.log_command([_state.tick, "repair_barricade", id])
	_ctx.emit(SimEvent.Type.BARRICADE_REPAIRED, b.id, {"cell": b.cell, "cost": price, "hp": b.hp})
	_economy.add_gold(-price, "barricade_repair", b.id)
	return SimCommand.CommandResult.OK


## Whether remove_barricade(id) would be applied now; OK or the first failing reason in this
## order: OUTCOME_REACHED, NO_BARRICADES, NO_SUCH_BARRICADE, NOT_BUILD_PHASE (last).
func can_remove_barricade(id: int) -> SimCommand.CommandResult:
	if _state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if not barricades_on():
		return SimCommand.CommandResult.NO_BARRICADES
	if barricade_by_id(id) == null:
		return SimCommand.CommandResult.NO_SUCH_BARRICADE
	return _ctx.day_only()


## Player command (day only): takes the barricade off the board for remove_refund. Logs
## [tick, "remove_barricade", id]; emits BARRICADE_REMOVED {cell, refund} then GOLD_CHANGED
## "barricade_remove" (none for a 0 refund). The facade re-plans after an OK.
func remove_barricade(id: int) -> SimCommand.CommandResult:
	var result := can_remove_barricade(id)
	if result != SimCommand.CommandResult.OK:
		return result
	var b := barricade_by_id(id)
	var refund := remove_refund(b)
	_erase(b)
	_ctx.log_command([_state.tick, "remove_barricade", id])
	_ctx.emit(SimEvent.Type.BARRICADE_REMOVED, b.id, {"cell": b.cell, "refund": refund})
	_economy.add_gold(refund, "barricade_remove", b.id)
	return SimCommand.CommandResult.OK


## §3: the route field's extra entry cost per grid.index: empty with no barricade standing
## (the plan is then the pre-LT-176 call); else full grid length, each barricade's cell
## ceil(weight_cells x UNITS_PER_CELL x hp / max_hp), 0 elsewhere.
func route_extra_cost() -> PackedInt64Array:
	if _state.barricades.is_empty():
		return PackedInt64Array()
	return _extra_cost(_config.barricades.weight_cells)


## §7 (LT-179 flood): the same shape and rule as route_extra_cost with water_weight_cells.
func water_extra_cost() -> PackedInt64Array:
	if _state.barricades.is_empty():
		return PackedInt64Array()
	return _extra_cost(_config.barricades.water_weight_cells)


## §3: the barricade that stops walker `e` this tick, as Vector2i(stop distance, id); id 0
## when none. The live barricade on e.route with the smallest stop = distance_of(cell) -
## UNITS_PER_CELL / 2 that is >= e.distance (pre-move); one behind the enemy is ignored.
@warning_ignore("integer_division")
func stop_for(e: SimEnemy) -> Vector2i:
	var best := Vector2i(0, 0)
	var half := SimTime.UNITS_PER_CELL / 2
	for b in _state.barricades:
		var d := e.route.distance_of(b.cell)
		if d < 0:
			continue
		var stop := d - half
		if stop >= e.distance and (best.y == 0 or stop < best.x):
			best = Vector2i(stop, b.id)
	return best


## §3: breach damage `amount` on barricade `id` by enemy `by`. At hp <= 0 the barricade is
## erased at once and BARRICADE_BROKEN {cell, by} is emitted. No re-plan (night, Q1).
func hit(id: int, amount: float, by: int) -> void:
	var b := barricade_by_id(id)
	if b == null:
		return
	b.hp -= amount
	if b.hp <= 0.0:
		b.hp = 0.0
		_erase(b)
		_ctx.emit(SimEvent.Type.BARRICADE_BROKEN, b.id, {"cell": b.cell, "by": by})


## Breach DPS of one enemy of `def` (BarricadeConfig.breach_dps); 0 when off.
func breach_dps(def: EnemyDef) -> float:
	return _config.barricades.breach_dps(def) if barricades_on() else 0.0


## Dawn action (LT-169 rule): every standing barricade has now survived a night. Emits nothing.
func on_dawn() -> void:
	for b in _state.barricades:
		b.built_today = false


func _erase(b: SimBarricade) -> void:
	_state.barricades.erase(b)
	_state.barricade_at.erase(b.cell)


func _extra_cost(weight_cells: int) -> PackedInt64Array:
	var grid := _config.map.grid
	var out := PackedInt64Array()
	out.resize(grid.cell_count())
	out.fill(0)
	for b in _state.barricades:
		out[grid.index(b.cell)] = ceili(weight_cells * SimTime.UNITS_PER_CELL * b.hp / b.max_hp)
	return out


## NOT_A_CHANNEL's complement: a walkable cell, not an entry / the spawn / L, reached by the
## base field.
func _is_channel(cell: Vector2i) -> bool:
	var map := _config.map
	if map.kind_at(cell) != MapDef.Kind.PATH:
		return false
	if map.lighthouse_cells().has(cell) or cell == map.spawn or map.entries.has(cell):
		return false
	return _base.reaches(cell)


## OCCUPIED: a live ground enemy stands on `cell` (by day there are none with a WaveDirector).
func _ground_enemy_on(cell: Vector2i) -> bool:
	var grid := _config.map.grid
	for e in _state.enemies:
		if e.is_live() and not e.def.flying \
				and grid.cell_at(e.route.position_at(e.distance)) == cell:
			return true
	return false
