class_name SimDriver
extends RefCounted
## LT-147: the one handle a tool holds on a running Simulation (owner, LT-132: tools reach the
## sim only through sim/view and sim/api). Reads go through snapshot() (a SimSnapshot, rebuilt
## after step() or an OK command) and the id/value queries below; writes only through issue()
## (the names and arg types of CommandTable.COMMANDS). Its API names no sim entity.
## LT-138: its rule queries read through a SimReader (the one read surface of ui, scenes and
## tools); stepping, commands, the drain and the two state walks below stay on the Simulation.

## The shared immutable config the sim was built with (read-only).
var config: GameConfig:
	get:
		return _reader.config

var _sim: Simulation
var _reader: SimReader  ## read-only queries on _sim (LT-138)
var _snap: SimSnapshot = null  ## null: stale
var _snap_full := false  ## _snap has enemies and allies (snapshot(), not board_snapshot())
var _prev: SimSnapshot = null  ## the last one built, passed as `prev` (TowerRecord reuse)


## A fresh run: Simulation.new(cfg, run_seed) with a WaveDirector on cfg.waves and
## debug_reveal_fakes = reveal_fakes, in that order (tools/bot_runs.gd before LT-147).
static func start(cfg: GameConfig, run_seed: int, reveal_fakes := false) -> SimDriver:
	var sim := Simulation.new(cfg, run_seed)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.debug_reveal_fakes = reveal_fakes
	return for_sim(sim)


## Tests: a driver on a sim the test built. A test that writes the sim directly wraps a fresh
## driver per bot call, so no driver holds a snapshot older than the sim.
static func for_sim(sim: Simulation) -> SimDriver:
	return SimDriver.new(sim)


func _init(sim: Simulation) -> void:
	_sim = sim
	_reader = SimReader.new(sim)


## Tests only (denied in tools/ by G16): the live sim, e.g. for a golden sink. The caller may
## write it, so the cached snapshot is dropped.
func simulation_for_tests() -> Simulation:
	_snap = null
	return _sim


func step() -> void:
	_sim.step()
	_snap = null


func drain_events() -> Array[SimEvent]:
	return _sim.drain_events()


## Simulation.issue (a CommandTable.COMMANDS name and its args); an OK command makes the
## snapshot stale. A refused one changes nothing, so the snapshot stays.
func issue(name: String, args: Array) -> SimCommand.CommandResult:
	var r := _sim.issue(name, args)
	if r == SimCommand.CommandResult.OK:
		_snap = null
	return r


## The sim now, as records; the same object until step(), an OK issue() or
## simulation_for_tests(). Read-only by contract.
func snapshot() -> SimSnapshot:
	if _snap == null or not _snap_full:
		_build(true)
	return _snap


## Towers and scalars only: `enemies` and `allies` may be empty (they are filled when a full
## snapshot() is cached). Cheap per-tick reads; cached like snapshot().
func board_snapshot() -> SimSnapshot:
	if _snap == null:
		_build(false)
	return _snap


func _build(movers: bool) -> void:
	_snap = _sim.snapshot(_prev, movers)
	_snap_full = movers
	_prev = _snap


# --- rule queries: ids and values in, defs and values out ---------------------------------

## LT-236: the sea-level floods of a map with no barricade (Simulation.sea_level_floods): the
## cells of level i + 1 at index i. Static: the map viewer asks it with no running sim.
static func default_floor_cells() -> int:
	return Simulation.default_floor_cells()


static func sea_level_floods(map: MapDef, floor_cells: int) -> Array[Array]:
	return Simulation.sea_level_floods(map, floor_cells)


func planned_route_cells() -> Array[Vector2i]:
	return _reader.planned_route_cells()


## LT-182: the next wave's routes ({"id", "cells"} each, route_ids order; exposure scoring).
func planned_routes() -> Array[Dictionary]:
	return _reader.planned_routes()


## LT-204: the routes wave route_next.wave + `ahead` would use ({"id", "cells"} each, route_ids
## order; empty past the wave table). The bot's look-ahead on two-front maps.
func upcoming_routes(ahead: int) -> Array[Dictionary]:
	return _reader.upcoming_routes(ahead)


## LT-182: the barricade policy's checks (the policy is a no-op when barricades are off).
func barricades_on() -> bool:
	return _reader.barricades_on()


func can_build_barricade(cell: Vector2i) -> SimCommand.CommandResult:
	return _reader.can_build_barricade(cell)


## LT-247 §2.1: the next wave's flood cells if one more barricade stood on `cell` (BUILD only,
## else empty; pure). The bot's dam score is flood_forecast.size() minus this size.
func flood_preview_if_barricade(cell: Vector2i) -> Array[Vector2i]:
	return _reader.flood_preview_if_barricade(cell)


func light_at(p: Vector2, skip_id := -1) -> Dictionary:
	return _reader.light_at(p, skip_id)


## Whether a caster of `range_cells` on `cell` covers point `p` (Simulation.light_covers).
func light_covers(cell: Vector2i, range_cells: float, p: Vector2) -> bool:
	return _reader.light_covers(cell, range_cells, p)


func upgrade_branches_of(tower_id: int) -> PackedStringArray:
	return _reader.upgrade_branches_of(tower_id)


func upgrade_target_of(tower_id: int, branch := "") -> TowerDef.Level:
	return _reader.upgrade_target_of(tower_id, branch)


## The sanity cap all towers reserve: Simulation.reserve_of summed over the towers in state
## order (posts included), from 0.0.
func reserve_total() -> float:
	var total := 0.0
	for t in _sim.state.towers:
		total += _sim.reserve_of(t)
	return total


func reserve_delta(def_id: String, from: TowerDef.Level, to: TowerDef.Level) -> float:
	return _reader.reserve_delta(def_id, from, to)


func lighthouse_upgrade_cost() -> int:
	return _reader.lighthouse_upgrade_cost()


func flare_cost_oil() -> int:
	return _reader.flare_cost_oil()


func crew_reserve() -> Dictionary:
	return _reader.crew_reserve()


# Rooms (LT-216: the bot's room strategy reads these)
func rooms_on() -> bool:
	return _reader.rooms_on()


func room_locked(target: String) -> bool:
	return _reader.room_locked(target)


func can_build_room(id: String, slot := "") -> SimCommand.CommandResult:
	return _reader.can_build_room(id, slot)


func rooms_built() -> Dictionary:
	return _reader.rooms_built()


func can_hire_kind(kind: String) -> bool:
	return _reader.can_hire_kind(kind)


func reveals_fakes() -> bool:
	return _sim.debug_reveal_fakes


## Ids of the fakes in the sim's enemy list, in its order: dead ones of this tick too (the
## list is compacted later), unlike snapshot().enemies. Empty unless reveals_fakes().
func debug_fake_ids() -> PackedInt64Array:
	var ids := PackedInt64Array()
	if not _sim.debug_reveal_fakes:
		return ids
	for e in _sim.state.enemies:
		if _sim.debug_is_fake(e):
			ids.append(e.id)
	return ids
