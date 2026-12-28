class_name SimReader
extends RefCounted
## LT-136 (§2.2): the read-only query object on a running Simulation (owner: "a read object in
## sim/view"). ui/ holds it as ctx.reader, scenes/ as game.reader, tools/ behind SimDriver
## (LT-138). Each member forwards to the same-named Simulation query with the same signature
## and defaults; nothing here writes the sim: no issue, no step, no drain_events, no snapshot
## (the Game keeps its own cadence), no accessor that hands out the Simulation, its state or a
## Sim* entity. Answers are values, copies or the shared immutable config defs. The method
## list is pinned by a test: a new member is a new forward of an existing query, never a writer.
##
## LT-138: the Simulation is no member. It lives only as a local captured by the `_ask`
## closure built in _init, and GDScript exposes no captured local (Callable has no accessor
## for it; get_object() is the script, not the sim), so `get("_sim")`, `["_sim"]` and
## get_property_list() cannot reach it. A real member could not be hidden: Object.get reads
## script members before it consults `_get`. `_ask` itself answers only this script's own
## public method names and `config`, so it hands out nothing the members do not.

## The shared immutable config the sim was built with (read-only).
var config: GameConfig:
	get:
		return _ask.call(&"config", [])

var _ask: Callable  ## (query: String, args: Array) -> Variant; see the header


func _init(sim: Simulation) -> void:
	var allowed := {"config": true}
	for m: Dictionary in get_script().get_script_method_list():
		var n := String(m["name"])
		if not n.begins_with("_") and not n.begins_with("@"):
			allowed[n] = true
	# No member is named here: the closure must not hold `self` (no cycle, nothing to reach).
	_ask = func(q: String, args: Array) -> Variant:
		if not allowed.has(q):
			# Inside the branch: the message is formatted only on a refusal, not per call.
			assert(false, "SimReader: not a query: %s" % q)
			return null
		if q == "config":
			return sim.config
		return sim.callv(q, args)


# Sanity (LT-13/14, LT-121)
func exit_target() -> float:
	return _ask.call(&"exit_target", [])


func recover_applies() -> bool:
	return _ask.call(&"recover_applies", [])


func recover_rule() -> bool:
	return _ask.call(&"recover_rule", [])


func buyout_applies() -> bool:
	return _ask.call(&"buyout_applies", [])


func can_buy_sanity() -> SimCommand.CommandResult:
	return _ask.call(&"can_buy_sanity", [])


# Day
func can_call_wave() -> SimCommand.CommandResult:
	return _ask.call(&"can_call_wave", [])


func early_night_luck() -> float:
	return _ask.call(&"early_night_luck", [])


# Relics (LT-27)
func relics_value() -> int:
	return _ask.call(&"relics_value", [])


func relic_price(kind: String) -> int:
	return _ask.call(&"relic_price", [kind])


func can_sell_relics(kind := "") -> SimCommand.CommandResult:
	return _ask.call(&"can_sell_relics", [kind])


# Lighthouse, oil and flare (LT-30)
func beam_count() -> int:
	return _ask.call(&"beam_count", [])


func lighthouse_upgrade_cost() -> int:
	return _ask.call(&"lighthouse_upgrade_cost", [])


func can_upgrade_lighthouse() -> SimCommand.CommandResult:
	return _ask.call(&"can_upgrade_lighthouse", [])


func oil_cap() -> int:
	return _ask.call(&"oil_cap", [])


func flare_cost_oil() -> int:
	return _ask.call(&"flare_cost_oil", [])


func oil_for_flare() -> int:
	return _ask.call(&"oil_for_flare", [])


func flare_seconds() -> float:
	return _ask.call(&"flare_seconds", [])


func can_buy_oil() -> SimCommand.CommandResult:
	return _ask.call(&"can_buy_oil", [])


func can_fire_flare() -> SimCommand.CommandResult:
	return _ask.call(&"can_fire_flare", [])


# Crew (LT-32)
func crew_reserve() -> Dictionary:
	return _ask.call(&"crew_reserve", [])


func crew_need(def_id: String) -> int:
	return _ask.call(&"crew_need", [def_id])


func frame_price(def_id: String) -> int:
	return _ask.call(&"frame_price", [def_id])


func can_hire(kind: String) -> SimCommand.CommandResult:
	return _ask.call(&"can_hire", [kind])


func can_deploy(kind: String, cell: Vector2i) -> SimCommand.CommandResult:
	return _ask.call(&"can_deploy", [kind, cell])


func post_def(kind: String) -> TowerDef:
	return _ask.call(&"post_def", [kind])


# Rooms (LT-220)
func rooms_on() -> bool:
	return _ask.call(&"rooms_on", [])


func room_locked(target: String) -> bool:
	return _ask.call(&"room_locked", [target])


func can_build_room(id: String, slot := "") -> SimCommand.CommandResult:
	return _ask.call(&"can_build_room", [id, slot])


func room_slot(id: String) -> String:
	return _ask.call(&"room_slot", [id])


func auto_slot(id: String) -> String:
	return _ask.call(&"auto_slot", [id])


func slots_open() -> PackedStringArray:
	return _ask.call(&"slots_open", [])


func rooms_built() -> Dictionary:
	return _ask.call(&"rooms_built", [])


func can_hire_kind(kind: String) -> bool:
	return _ask.call(&"can_hire_kind", [kind])


func would_drive_mad_room(id: String) -> bool:
	return _ask.call(&"would_drive_mad_room", [id])


# Rooms (LT-223)
func can_sell_room(id: String) -> SimCommand.CommandResult:
	return _ask.call(&"can_sell_room", [id])


func room_users(id: String) -> PackedStringArray:
	return _ask.call(&"room_users", [id])


func rooms_today() -> PackedStringArray:
	return _ask.call(&"rooms_today", [])


# Build
func can_build(def_id: String, cell: Vector2i) -> SimCommand.CommandResult:
	return _ask.call(&"can_build", [def_id, cell])


func build_price(def_id: String) -> int:
	return _ask.call(&"build_price", [def_id])


func would_drive_mad_build(def_id: String) -> bool:
	return _ask.call(&"would_drive_mad_build", [def_id])


# Barricades (LT-177): the barricade view's prices, cap and command checks
func barricades_on() -> bool:
	return _ask.call(&"barricades_on", [])


func barricade_cost() -> int:
	return _ask.call(&"barricade_cost", [])


func barricade_cap() -> int:
	return _ask.call(&"barricade_cap", [])


func repair_cost_of(id: int) -> int:
	return _ask.call(&"repair_cost_of", [id])


func remove_refund_of(id: int) -> int:
	return _ask.call(&"remove_refund_of", [id])


func can_build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	return _ask.call(&"can_build_barricade", [cell])


func can_repair_barricade(id: int) -> SimCommand.CommandResult:
	return _ask.call(&"can_repair_barricade", [id])


func can_remove_barricade(id: int) -> SimCommand.CommandResult:
	return _ask.call(&"can_remove_barricade", [id])


# Flood (LT-247): the bot's dam what-if
func flood_preview_if_barricade(cell: Vector2i) -> Array[Vector2i]:
	return _ask.call(&"flood_preview_if_barricade", [cell])


# Tower: upgrade, sell, targeting
func upgrade_branches_of(tower_id: int) -> PackedStringArray:
	return _ask.call(&"upgrade_branches_of", [tower_id])


func upgrade_target_of(tower_id: int, branch := "") -> TowerDef.Level:
	return _ask.call(&"upgrade_target_of", [tower_id, branch])


func can_upgrade(tower_id: int, branch := "") -> SimCommand.CommandResult:
	return _ask.call(&"can_upgrade", [tower_id, branch])


func would_drive_mad_upgrade(tower_id: int, branch := "") -> bool:
	return _ask.call(&"would_drive_mad_upgrade", [tower_id, branch])


func can_sell_tower(tower_id: int) -> SimCommand.CommandResult:
	return _ask.call(&"can_sell_tower", [tower_id])


func sell_refund_of(tower_id: int) -> int:
	return _ask.call(&"sell_refund_of", [tower_id])


func tower_mults(tower_id: int) -> Dictionary:
	return _ask.call(&"tower_mults", [tower_id])


func has_targeting_of(tower_id: int) -> bool:
	return _ask.call(&"has_targeting_of", [tower_id])


func can_set_target_priority(tower_id: int, mode: String) -> SimCommand.CommandResult:
	return _ask.call(&"can_set_target_priority", [tower_id, mode])


# Scenes (LT-138): the beams, the flare, the debug fake ring
func beam_directions(alpha: float) -> Array[Vector2]:
	return _ask.call(&"beam_directions", [alpha])


func flare_burn() -> Dictionary:
	return _ask.call(&"flare_burn", [])


func debug_is_fake_id(id: int) -> bool:
	return _ask.call(&"debug_is_fake_id", [id])


# Tools (LT-138): SimDriver's rule queries
func planned_route_cells() -> Array[Vector2i]:
	return _ask.call(&"planned_route_cells", [])


# Board (LT-174): the route highlight re-queries this on ROUTE_PLANNED
func planned_routes() -> Array[Dictionary]:
	return _ask.call(&"planned_routes", [])


# Tools (LT-204): the bot's look-ahead over the wave table (SimDriver)
func upcoming_routes(ahead: int) -> Array[Dictionary]:
	return _ask.call(&"upcoming_routes", [ahead])


func light_at(p: Vector2, skip_id := -1) -> Dictionary:
	return _ask.call(&"light_at", [p, skip_id])


func light_covers(cell: Vector2i, range_cells: float, p: Vector2) -> bool:
	return _ask.call(&"light_covers", [cell, range_cells, p])


func reserve_delta(def_id: String, from: TowerDef.Level, to: TowerDef.Level) -> float:
	return _ask.call(&"reserve_delta", [def_id, from, to])
