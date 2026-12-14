class_name FloodSystem
extends RefCounted
## LT-179 (LT-18 §6.1-6.5; LT-80 system pattern): a wave's flood. The one writer of the
## state.flood_* fields. By day it keeps the preview of the next wave's flood (FloodRules over
## the standing barricades), rebuilt at the build start and after every OK barricade command;
## the wave start freezes that preview with the routes (Q4), so the preview is the flood.
## The water changes no rule: its only effect is where the wave's Deep Ones enter, at the
## peak, one per count (no pack roll, Q1), on cells of their band drawn on the FLOOD stream.
## A wave with no `flood` block runs no flood code beyond a null check (no Dijkstra, no draw,
## no event). Built once by the sim facade after SpawnSystem; emits, draws and ids nothing
## when built.

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
var _barricades: BarricadeSystem
var _spawn: SpawnSystem
## The terrain masks (FloodRules.passable / capacities / sources), built on the first flood
## plan (a run with no flood never builds them).
var _mask := PackedByteArray()
var _cap := PackedByteArray()
var _sources: Array[Vector2i] = []
var _terrain_built := false
## The preview of wave `_preview_wave`'s flood (null = that wave has none).
var _preview: FloodRules.Result
var _preview_wave := -1
## The current wave's flood block (null = none), its Deep Ones' route field and whether its
## peak has spawned (or was skipped by debug_end_night).
var _flood: WavesConfig.Flood
var _spawn_field: WalkField
var _spawned := false


func _init(ctx: SimContext, barricades: BarricadeSystem, spawn: SpawnSystem) -> void:
	_ctx = ctx
	_state = ctx.state
	_config = ctx.config
	_barricades = barricades
	_spawn = spawn


## Caches the preview of wave `wave`'s flood with the standing barricades; null when that
## wave has no flood block (then no Dijkstra runs).
func plan_preview(wave: int) -> void:
	_preview_wave = wave
	_preview = null
	var f := _flood_of(wave)
	if f == null:
		return
	_build_terrain()
	if f.level > 0:
		_preview = _level_plan(f.level, _state.barricade_at)
		return
	_preview = FloodRules.compute(_config.map, _mask, _cap, _sources,
		_barricades.water_extra_cost(), f.volume, _state.barricade_at)


## LT-233 (LT-210 §4.1): a sea-level flood's plan. The passable cells below `level` (a standing
## barricade counts dam_levels higher: barricades.json, else FloodRules.DAM_LEVELS), filled from the sea sources beside them with no volume
## limit; no water weight (water_extra is a volume idea), no pocket capacity. LT-247: over the
## barricade dict `barricades` (cell -> id): the standing ones, or a copy with one more.
func _level_plan(level: int, barricades: Dictionary) -> FloodRules.Result:
	var map := _config.map
	var dam := FloodRules.DAM_LEVELS
	if _config.barricades != null:
		dam = _config.barricades.dam_levels
	var low := FloodRules.level_mask(map, _mask, level, barricades, dam)
	return FloodRules.compute(map, low, _cap, FloodRules.sources(map, low),
		PackedInt64Array(), FloodRules.UNBOUNDED_VOLUME, barricades)


## LT-233: the sea level of the flood shown now: by day (`by_day`) the previewed wave's, by night
## the current wave's; 0 with no flood or a volume flood.
func shown_level(by_day: bool) -> int:
	var f := _flood_of(_preview_wave) if by_day else _flood
	return f.level if f != null else 0


## A copy of the cached preview's cells, take order; empty with none.
func preview_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if _preview != null:
		out.assign(_preview.cells)
	return out


## LT-247 §2.1: the preview's cells (take order) if one more barricade stood on `cell`: for a
## sea-level flood of the previewed wave, the level plan over a copy of the standing
## barricades plus `cell` (the config's dam_levels); otherwise a copy of the preview (a volume
## flood or none). Pure: the live barricade dict and the cached preview are not touched.
func preview_if_barricade(cell: Vector2i) -> Array[Vector2i]:
	var f := _flood_of(_preview_wave)
	if f == null or f.level <= 0:
		return preview_cells()
	var with_cell := _state.barricade_at.duplicate()
	with_cell[cell] = -1
	var out: Array[Vector2i] = []
	out.assign(_level_plan(f.level, with_cell).cells)
	return out


## The wave state.wave_index starts: with a flood, its preview becomes the frozen set
## (PENDING) and the Deep Ones' field is built with the frozen routes' weights; else NONE.
func on_wave_start() -> void:
	var wave := _state.wave_index
	_flood = _flood_of(wave)
	_spawned = false
	_spawn_field = null
	if _flood == null:
		_reset()
		return
	if _preview_wave != wave:
		plan_preview(wave)
	var cells: Array[Vector2i] = []
	cells.assign(_preview.cells)
	_state.flood_cells = cells
	_state.flood_bands = _preview.bands.duplicate()
	_set_phase(SimEnums.FloodPhase.PENDING, 0)
	var map := _config.map
	_spawn_field = WalkField.over_cells(map.grid, map.lighthouse_cells(), map.walk_mask(),
		SimTime.UNITS_PER_CELL, _barricades.route_extra_cost())


## The spawner's pass on wave tick `wave_tick` of a flood wave: the rise at ticks(at_s), the
## peak (FLOOD_PEAK, then the Deep Ones) ticks(rise_s) later, the recede ticks(fall_s) after
## that. Zero lengths run the steps in that order on one tick.
func step(wave_tick: int) -> void:
	if _flood == null:
		return
	var a := SimTime.ticks(_flood.at_s)
	var p := a + SimTime.ticks(_flood.rise_s)
	var f := p + SimTime.ticks(_flood.fall_s)
	if wave_tick == a:
		_set_phase(SimEnums.FloodPhase.RISING, p - a)
		var cells: Array[Vector2i] = []
		cells.assign(_state.flood_cells)
		_ctx.emit(SimEvent.Type.FLOOD_RISING, 0,
			{"wave": _state.wave_index, "cells": cells, "rise_ticks": p - a})
	if wave_tick == p and not _spawned:
		_ctx.emit(SimEvent.Type.FLOOD_PEAK, 0,
			{"wave": _state.wave_index, "deep_ones": _flood.deep_ones})
		_spawn_peak()
		_spawned = true
		_set_phase(SimEnums.FloodPhase.FALLING, f - p)
	if wave_tick == f and _state.flood_phase == SimEnums.FloodPhase.FALLING:
		_set_phase(SimEnums.FloodPhase.NONE, 0)
		_ctx.emit(SimEvent.Type.FLOOD_RECEDED, 0, {"wave": _state.wave_index, "cut": false})


## A flood wave whose peak has not spawned yet (the wave cannot clear before it).
func pending() -> bool:
	return _flood != null and not _spawned


## debug_end_night: the peak counts as spawned, nothing enters.
func debug_skip() -> void:
	_spawned = true


## The dawn: a flood still up recedes now (cut); the flood state is cleared.
func on_dawn() -> void:
	if _state.flood_phase != SimEnums.FloodPhase.NONE:
		_ctx.emit(SimEvent.Type.FLOOD_RECEDED, 0, {"wave": _state.wave_index, "cut": true})
	_flood = null
	_spawn_field = null
	_spawned = false
	_reset()


## The peak: `deep_ones` split over the bands (FloodRules.split), band 0 first; each takes a
## cell of its band drawn on FLOOD from a pool of the band's cells in take order (no two on
## one cell while the pool lasts; an empty pool is refilled) and walks the field route from
## there. No flooded cell: they enter at the start of the default route (Q5).
func _spawn_peak() -> void:
	var n := _flood.deep_ones
	var cells := _state.flood_cells
	var none: Array[Vector2i] = []
	if cells.is_empty():
		for _k in n:
			_spawn.spawn_on_cells(FloodRules.ENEMY, none)
		return
	var bands := _state.flood_bands
	var counts := FloodRules.split(n, bands, _flood.falloff)
	for b in counts.size():
		if counts[b] == 0:
			continue
		var members: Array[Vector2i] = []
		for i in cells.size():
			if bands[i] == b:
				members.append(cells[i])
		var pool: Array[Vector2i] = members.duplicate()
		for _k in counts[b]:
			if pool.is_empty():
				pool = members.duplicate()
			var at := _ctx.randi_range(SimRng.Stream.FLOOD, 0, pool.size() - 1)
			var cell := pool[at]
			pool.remove_at(at)
			_spawn.spawn_on_cells(FloodRules.ENEMY, _spawn_field.route(cell))


## LT-236: the floor (cells from L) a flood plan uses when the config sets none.
static func default_floor_cells() -> int:
	return FloodRules.DEFAULT_FLOOR_CELLS


## LT-236: the sea-level floods the game plays with no barricade, for tools (via SimDriver): the
## passable mask at `floor_cells`, then per level 1..TOP-1 the cells FloodRules fills from the
## sea with no volume limit. Index i holds level i + 1; empty with no heights (TOP 0).
static func sea_level_floods(map: MapDef, floor_cells: int) -> Array[Array]:
	var out: Array[Array] = []
	var top := map.max_height()
	if top == 0:
		return out
	var base := WalkField.over_cells(map.grid, map.lighthouse_cells(), map.walk_mask(),
		SimTime.UNITS_PER_CELL)
	var mask := FloodRules.passable(map, base, floor_cells)
	var cap := FloodRules.capacities(map, mask)
	for level in range(1, top):
		var low := FloodRules.level_mask(map, mask, level, {}, FloodRules.DAM_LEVELS)
		var res := FloodRules.compute(map, low, cap, FloodRules.sources(map, low),
			PackedInt64Array(), FloodRules.UNBOUNDED_VOLUME, {})
		out.append(res.cells)
	return out


func _build_terrain() -> void:
	if _terrain_built:
		return
	_terrain_built = true
	var map := _config.map
	var floor_cells := FloodRules.DEFAULT_FLOOR_CELLS
	if _config.barricades != null:
		floor_cells = _config.barricades.floor_cells
	_mask = FloodRules.passable(map, _barricades.base_field(), floor_cells)
	_cap = FloodRules.capacities(map, _mask)
	_sources = FloodRules.sources(map, _mask)


## Wave `wave`'s flood block (1-based), null outside waves.json or without one.
func _flood_of(wave: int) -> WavesConfig.Flood:
	var waves := _config.waves
	if waves == null or wave < 1 or wave > waves.waves.size():
		return null
	return waves.waves[wave - 1].flood


func _set_phase(phase: SimEnums.FloodPhase, ticks: int) -> void:
	_state.flood_phase = phase
	_state.flood_phase_tick = _state.tick
	_state.flood_phase_ticks = ticks


## Clears the flood state; writes nothing when it is clear already (every wave of a run with
## no flood).
func _reset() -> void:
	if _state.flood_cells.is_empty() and _state.flood_bands.is_empty() \
			and _state.flood_phase == SimEnums.FloodPhase.NONE:
		return
	var none: Array[Vector2i] = []
	_state.flood_cells = none
	_state.flood_bands = PackedInt64Array()
	_set_phase(SimEnums.FloodPhase.NONE, 0)
