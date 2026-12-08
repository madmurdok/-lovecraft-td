class_name RiftSystem
extends RefCounted
## LT-192 (LT-168 §3, §6.2 T8; LT-80 system pattern, FloodSystem's shape): a wave's rifts. The
## one writer of the state.rift_* fields. At the build start it draws the next wave's sites on
## the RIFT stream from the spaced band (RiftRules); nothing it reads there is a tower, the
## light, gold or a barricade, so the draw depends on (seed, wave order, map, rift blocks) only.
## The wave start freezes which sites are lit and their counts (each spawns entry split over the
## sites, halved on a lit site); only on_wave_start calls _lit by night, so no night change of
## the light (a lift, a test's tower) moves a count. The rifts open ticks(at_s) after wave tick 0
## and spawn their creatures over ticks(open_s) on field routes from the sites (no pack roll, no
## SPAWN draw). A wave with no `rift` block runs no rift code beyond a null check (no field
## read, no draw, no event). Built once by the sim facade after FloodSystem; emits, draws and
## ids nothing when built.

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
var _light: LightSystem
var _barricades: BarricadeSystem
var _spawn: SpawnSystem
## The planned rift (wave `_planned_wave`'s block; null = that wave has none).
var _planned: WavesConfig.Rift
var _planned_wave := -1
## The current wave's rift block (null = none), its creatures' route field and the spawn
## slots frozen at the wave start: one per site, or one virtual unlit slot at the wave's
## default route when no site was drawn (Q3). Per slot: its cells (empty = default route),
## its counts (type -> int, spawns order), its creature total and how many have spawned.
var _rift: WavesConfig.Rift
var _spawn_field: WalkField
var _slot_sites: Array[Vector2i] = []
var _slot_virtual := false
var _slot_counts: Array[Dictionary] = []
var _slot_total := PackedInt64Array()
var _slot_next := PackedInt64Array()
var _left := 0


func _init(ctx: SimContext, light: LightSystem, barricades: BarricadeSystem,
		spawn: SpawnSystem) -> void:
	_ctx = ctx
	_state = ctx.state
	_config = ctx.config
	_light = light
	_barricades = barricades
	_spawn = spawn


## The build start of wave `wave`: with a rift block, draws its sites on RIFT (RiftRules.band
## on the base field, RiftRules.spaced, then up to `count` picks without replacement; site 0 =
## first drawn), writes state.rift_sites (PLANNED) and emits RIFT_PLANNED. Without one, clears
## the rift state (writing nothing when clear): no field read, no draw, no event.
func plan(wave: int) -> void:
	_planned_wave = wave
	_planned = _rift_of(wave)
	if _planned == null:
		_reset()
		return
	var map := _config.map
	var band := RiftRules.band(map, _barricades.base_field(), _floor_cells(), _planned.near,
		_planned.spread)
	var pool := RiftRules.spaced(map.grid, band, RiftRules.GAP)
	var k := mini(_planned.count, pool.size())
	var sites: Array[Vector2i] = []
	for _n in k:
		var i := _ctx.randi_range(SimRng.Stream.RIFT, 0, pool.size() - 1)
		sites.append(pool[i])
		pool.remove_at(i)
	_state.rift_sites = sites
	var none_lit: Array[bool] = []
	var none_counts: Array[Dictionary] = []
	_state.rift_lit = none_lit
	_state.rift_counts = none_counts
	_set_phase(SimEnums.RiftPhase.PLANNED, 0)
	var cells: Array[Vector2i] = []
	cells.assign(sites)
	_ctx.emit(SimEvent.Type.RIFT_PLANNED, 0,
		{"wave": wave, "cells": cells, "wanted": _planned.count})


## The wave state.wave_index starts: with a rift, each site's light is read now (towers only)
## and its counts frozen (split, then halved when lit) in state.rift_lit / rift_counts (FROZEN),
## and the creatures' field is built with the frozen routes' weights; else the state is cleared.
func on_wave_start() -> void:
	var wave := _state.wave_index
	_rift = _rift_of(wave)
	_spawn_field = null
	_slot_sites = []
	_slot_virtual = false
	_slot_counts = []
	_slot_total = PackedInt64Array()
	_slot_next = PackedInt64Array()
	_left = 0
	if _rift == null:
		_reset()
		return
	if _planned_wave != wave:
		plan(wave)
	var sites: Array[Vector2i] = []
	sites.assign(_state.rift_sites)
	var lit: Array[bool] = []
	for s in sites:
		lit.append(_lit(s))
	var counts := _counts(_rift, sites.size(), lit)
	_state.rift_lit = lit
	_state.rift_counts = counts
	_set_phase(SimEnums.RiftPhase.FROZEN, 0)
	_slot_sites = sites
	_slot_counts = counts
	if sites.is_empty():  # Q3: one unlit virtual site at the wave's default route
		_slot_virtual = true
		var none: Array[bool] = [false]
		_slot_counts = _counts(_rift, 1, none)
	_slot_total.resize(_slot_counts.size())
	_slot_next.resize(_slot_counts.size())
	_slot_next.fill(0)
	for i in _slot_counts.size():
		var m := 0
		for t in _slot_counts[i]:
			m += int(_slot_counts[i][t])
		_slot_total[i] = m
		_left += m
	var map := _config.map
	_spawn_field = WalkField.over_cells(map.grid, map.lighthouse_cells(), map.walk_mask(),
		SimTime.UNITS_PER_CELL, _barricades.route_extra_cost())


## The spawner's pass on wave tick `wave_tick` of a rift wave: at a = ticks(at_s) the rifts
## open (RIFT_OPENED); slot i's creature j (types in spawns order, each type's block
## consecutive) is due at a + j * O / m_i, O = ticks(open_s), m_i its total; at a + O (after
## that tick's spawns) the rifts close (RIFT_CLOSED, cut false) and the state is cleared.
@warning_ignore("integer_division")
func step(wave_tick: int) -> void:
	if _rift == null:
		return
	var a := SimTime.ticks(_rift.at_s)
	var o := SimTime.ticks(_rift.open_s)
	if wave_tick == a:
		_set_phase(SimEnums.RiftPhase.OPEN, o)
		var cells: Array[Vector2i] = []
		cells.assign(_state.rift_sites)
		var payload := {"wave": _state.wave_index, "cells": cells,
			"lit": _state.rift_lit.duplicate(), "counts": _state.rift_counts.duplicate(true)}
		if _slot_virtual:  # LT-192/S4: 0 sites, the creatures' row on the wave's route
			payload["route_row"] = _route_row(_state.route_now, _slot_counts[0])
		_ctx.emit(SimEvent.Type.RIFT_OPENED, 0, payload)
	if wave_tick >= a:
		for i in _slot_counts.size():
			var m := int(_slot_total[i])
			while _slot_next[i] < m and a + (int(_slot_next[i]) * o) / m <= wave_tick:
				_spawn_one(i, int(_slot_next[i]))
				_slot_next[i] += 1
				_left -= 1
	if wave_tick == a + o and _state.rift_phase == SimEnums.RiftPhase.OPEN:
		_clear_state()
		_ctx.emit(SimEvent.Type.RIFT_CLOSED, 0, {"wave": _state.wave_index, "cut": false})


## A rift wave with a creature still to spawn (the wave cannot clear before it).
func pending() -> bool:
	return _rift != null and _left > 0


## debug_end_night: every creature counts as spawned, nothing enters.
func debug_skip() -> void:
	for i in _slot_next.size():
		_slot_next[i] = _slot_total[i]
	_left = 0


## The dawn: rifts not closed yet close now (cut); the rift state is cleared.
func on_dawn() -> void:
	if _state.rift_phase != SimEnums.RiftPhase.NONE:
		_ctx.emit(SimEvent.Type.RIFT_CLOSED, 0, {"wave": _state.wave_index, "cut": true})
	_rift = null
	_spawn_field = null
	_slot_sites = []
	_slot_counts = []
	_slot_total = PackedInt64Array()
	_slot_next = PackedInt64Array()
	_left = 0
	_reset()


## One {cell, counts (type -> int, spawns order), lit} per site in site order. PLANNED (by
## day): lit read now and counts halved by it, the freeze's own rules, so the preview at the
## last BUILD tick is what spawns. FROZEN / OPEN: the frozen state. Otherwise empty. Pure.
## LT-192/S4: a rift wave with 0 sites gives one site-less row {route, counts, lit: false}
## (no "cell" key): the wave's default route (route_next by day, route_now by night) and the
## counts that enter there (Q3).
func preview() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sites := _state.rift_sites
	var lit: Array[bool] = []
	var counts: Array[Dictionary] = []
	match _state.rift_phase:
		SimEnums.RiftPhase.PLANNED:
			if _planned == null:
				return out
			if sites.is_empty():
				var none: Array[bool] = [false]
				out.append(_route_row(_state.route_next, _counts(_planned, 1, none)[0]))
				return out
			for s in sites:
				lit.append(_lit(s))
			counts = _counts(_planned, sites.size(), lit)
		SimEnums.RiftPhase.FROZEN, SimEnums.RiftPhase.OPEN:
			if _slot_virtual:
				out.append(_route_row(_state.route_now, _slot_counts[0]))
				return out
			lit = _state.rift_lit
			counts = _state.rift_counts
		_:
			return out
	for i in sites.size():
		out.append({"cell": sites[i], "counts": counts[i].duplicate(), "lit": lit[i]})
	return out


## LT-192/S4: the site-less row of a 0-site rift wave: its default route under `plan`
## (SpawnSystem.default_route_id, where spawn_on_cells(type, []) enters) and its counts.
func _route_row(plan: RoutePlan, counts: Dictionary) -> Dictionary:
	return {"route": _spawn.default_route_id(plan), "counts": counts.duplicate(), "lit": false}


## Slot i's creature j: its type is the spawns entry whose block (spawns order) holds j.
func _spawn_one(i: int, j: int) -> void:
	var counts: Dictionary = _slot_counts[i]
	var type := ""
	var at := j
	for s in _rift.spawns:
		var n := int(counts.get(s.enemy_id, 0))
		if at < n:
			type = s.enemy_id
			break
		at -= n
	var cells: Array[Vector2i] = []
	if not _slot_virtual:
		cells = _spawn_field.route(_slot_sites[i])
	_spawn.spawn_on_cells(type, cells, RiftRules.ROUTE_ID)


## Each spawns entry split over `k` sites (RiftRules.split), halved per site by `lit`
## (RiftRules.halve): one Dictionary (type -> int, spawns order) per site.
func _counts(rift: WavesConfig.Rift, k: int, lit: Array[bool]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in k:
		out.append({})
	for s in rift.spawns:
		var base := RiftRules.split(s.count, k)
		for i in k:
			out[i][s.enemy_id] = RiftRules.halve(int(base[i]), lit[i])
	return out


## LT-168 §3.1: a site is lit when some light tower covers its centre (towers only, Q5).
func _lit(site: Vector2i) -> bool:
	return _light.lit_by_towers(_config.map.grid.centre(site))


## Wave `wave`'s rift block (1-based), null outside waves.json or without one.
func _rift_of(wave: int) -> WavesConfig.Rift:
	var waves := _config.waves
	if waves == null or wave < 1 or wave > waves.waves.size():
		return null
	return waves.waves[wave - 1].rift


## The barricade floor (FloodSystem._build_terrain's expression): one number for flood,
## barricade floor and rift floor.
func _floor_cells() -> int:
	if _config.barricades != null:
		return _config.barricades.floor_cells
	return FloodRules.DEFAULT_FLOOR_CELLS


func _set_phase(phase: SimEnums.RiftPhase, ticks: int) -> void:
	_state.rift_phase = phase
	_state.rift_phase_tick = _state.tick
	_state.rift_phase_ticks = ticks


func _clear_state() -> void:
	var no_sites: Array[Vector2i] = []
	var no_lit: Array[bool] = []
	var no_counts: Array[Dictionary] = []
	_state.rift_sites = no_sites
	_state.rift_lit = no_lit
	_state.rift_counts = no_counts
	_set_phase(SimEnums.RiftPhase.NONE, 0)


## Clears the rift state; writes nothing when it is clear already (every wave of a run with
## no rift).
func _reset() -> void:
	if _state.rift_sites.is_empty() and _state.rift_lit.is_empty() \
			and _state.rift_counts.is_empty() and _state.rift_phase == SimEnums.RiftPhase.NONE:
		return
	_clear_state()
