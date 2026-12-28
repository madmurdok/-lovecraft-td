class_name SimSnapshot
extends RefCounted
## LT-85 §3.4: everything presentation reads from the simulation, as one fresh copy built
## by Simulation.snapshot(): the live entities as records and the scalars of SimState.
## Holds no live sim object (only shared immutable config: defs, MapDef). Read-only by
## contract; a new reader adds a field here and in Simulation.snapshot().

# Entities, live only, id order.
var enemies: Array[EnemyRecord] = []
var towers: Array[TowerRecord] = []
var allies: Array[AllyRecord] = []
var barricades: Array[BarricadeRecord] = []  ## LT-176: standing barricades, id order
## LT-244: enemies walking an Innsmouth street, not on the board yet, queue (spawn) order.
var town_walkers: Array[TownWalkerRecord] = []

# Scalars, copied from SimState.
var tick := 0
var outcome := SimEnums.Outcome.NONE
var phase := SimEnums.Phase.NONE
var wave_index := 0
var waves_total := 0
var build_ticks_left := 0
var gold := 0
var relics: Dictionary[String, int] = {}  ## a copy: writing it changes nothing in the sim
var sanity := 0.0
var sanity_cap := 0.0
var sanity_state := SimEnums.SanityState.LUCID
var lighthouse_hp := 0
var lighthouse_level := 0
var night_luck := 1.0
var oil := 0
var flare_ticks_left := 0
var flare_cooldown_ticks := 0
var barricade_cap := 0  ## LT-176: live barricades allowed now (0 when barricades are off)
## LT-220: the built rooms, room id -> slot id (LT-290: a rooms.json `slots` id), build order;
## a copy. Empty when rooms are off.
var rooms: Dictionary = {}
## LT-290: the slot ids open now (the beam reaches them), rooms.json order. Empty when rooms
## are off.
var slots_open: PackedStringArray = []
## LT-179: the flood. flood_forecast: BUILD only, the next wave's flood set (the faint
## outline), else empty. flood_cells / flood_bands: the current wave's frozen set in take order
## and its band per cell (shared with SimState, never mutated). flood_progress 0..1: how much of
## the set is under water (rising up, falling down); the view shows the first
## ceil(progress x size) cells in take order.
var flood_forecast: Array[Vector2i] = []
var flood_cells: Array[Vector2i] = []
var flood_bands := PackedInt64Array()
var flood_phase := SimEnums.FloodPhase.NONE
var flood_progress := 0.0
## LT-233: the sea level of the flood shown (BUILD: the next wave's forecast, WAVE: the current
## wave's); 0 with none, a volume flood, or in NONE / DONE.
var flood_level := 0
## LT-192: the rifts. rifts = Simulation.rift_preview() (BUILD: the next wave's sites with live
## lit / counts; WAVE: the frozen ones; one {cell, counts, lit} per site). rift_progress 0..1:
## how far the open rifts are through their window (0 unless OPEN).
var rifts: Array[Dictionary] = []
var rift_phase := SimEnums.RiftPhase.NONE
var rift_progress := 0.0
var map: MapDef  ## shared immutable config

# Lookups, built once by index(). _enemy_by_id stays empty while `enemies` is in id order
# (always, from Simulation.snapshot()): enemy() then bisects the array instead (LT-85/S15).
var _enemy_by_id: Dictionary[int, EnemyRecord] = {}
var _tower_by_id: Dictionary[int, TowerRecord] = {}
var _tower_at: Dictionary[Vector2i, TowerRecord] = {}


## Builds the id lookups from the entity arrays and `tower_cells` (occupied cell -> tower
## id, SimState.tower_at). Called once by Simulation.snapshot(); `enemies_in_id_order`
## true (ids strictly increasing) skips the enemy Dictionary.
func index(tower_cells: Dictionary[Vector2i, int], enemies_in_id_order := false) -> void:
	if not enemies_in_id_order:
		for e in enemies:
			_enemy_by_id[e.id] = e
	for t in towers:
		_tower_by_id[t.id] = t
	for cell: Vector2i in tower_cells:
		var t: TowerRecord = _tower_by_id.get(tower_cells[cell])
		if t != null:
			_tower_at[cell] = t


## LT-176: appends a record of barricade `b` (centre: its cell centre in cell units). Called by
## Simulation.snapshot in id order; the record type stays in sim/view (G17).
func add_barricade(b: SimBarricade, centre: Vector2) -> void:
	barricades.append(BarricadeRecord.from_barricade(b, centre))


## The live enemy `id`, or null.
func enemy(id: int) -> EnemyRecord:
	if not _enemy_by_id.is_empty():
		return _enemy_by_id.get(id)
	var lo := 0
	var hi := enemies.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		var e := enemies[mid]
		if e.id < id:
			lo = mid + 1
		elif e.id > id:
			hi = mid
		else:
			return e
	return null


## The tower `id`, or null.
func tower(id: int) -> TowerRecord:
	return _tower_by_id.get(id)


## The tower standing on `cell` (built or building), or null: replaces state.tower_at.
func tower_at(cell: Vector2i) -> TowerRecord:
	return _tower_at.get(cell)


## LT-244: appends a record of one queued town walker (TownWalkerRecord.make). Called by
## Simulation.snapshot in queue order; the record type stays in sim/view (G17).
func add_town_walker(def: EnemyDef, route_id: String, start_tick: int, due_tick: int,
		points: PackedVector2Array) -> void:
	town_walkers.append(TownWalkerRecord.make(def, route_id, start_tick, due_tick, points))
