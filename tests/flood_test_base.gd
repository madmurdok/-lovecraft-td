class_name FloodTestBase
extends SimTestBase
## LT-181: shared fixtures of the flood suites (docs/design/LT-179-flood.md, LT-18 §6-7).
## Maps are parsed straight from rows (pure FloodRules suites) or loaded as a whole config
## from a copy of res://data with map.json, waves.json and (optionally) barricades.json
## replaced (sim and view suites). Expected values in the suites are hand-computed from the
## note on these small maps, never read back from the code.
##
## STRAIGHT (10 x 3, v2): one source (0, 1), a channel S (1, 1) .. (8, 1), L (9, 1).
##   ..........     base cost of (x, 1) = (9 - x) cells; with floor 2 the passable cells
##   ~S#######L     are x = 1 .. 7, water cost (x) cells, bands 0,0,1,1,2,2,3.
##   ..........
## FORK (9 x 3, v2): one source (0, 1); S (1, 1) forks into two equal branches that rejoin
##   .#######.      at (7, 1) next to L (8, 1). Water cost: S 1, (k, 0) and (k, 2) k + 1
##   ~S.....#L      cells. Base cost: (7, 1) 1, (7, y) 2, (k, y) 9 - k, S 9 cells; floor 2
##   .#######.      leaves only (7, 1) out.

const T := SimEvent.Type
const U := SimTime.UNITS_PER_CELL
const SEED := 11
const FLOOD_SEED_STREAM := 9  ## SimRng.Stream.FLOOD (LT-179 §3), seed run_seed * 16 + 9

const STRAIGHT := [
	"..........",
	"~S#######L",
	"..........",
]
const FORK := [
	".#######.",
	"~S.....#L",
	".#######.",
]
## STRAIGHT, floor 2 (barricades.json enabled: false): cells x 1..6 of row 1 for volume 6,
## bands 0,0,1,1,2,2.
const SIX: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
	Vector2i(5, 1), Vector2i(6, 1)]
const SIX_BANDS := [[Vector2i(1, 1), Vector2i(2, 1)], [Vector2i(3, 1), Vector2i(4, 1)],
	[Vector2i(5, 1), Vector2i(6, 1)]]
## FORK volume 8: no barricade; a full barricade on (2,0) (water weight 4); the same at half
## HP (weight 2). Hand-computed in flood_rules_test's terms (water cost S 1, (k, y) k + 1).
const FORK_8_FREE: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2),
	Vector2i(2, 0), Vector2i(2, 2), Vector2i(3, 0), Vector2i(3, 2), Vector2i(4, 0)]
const FORK_8_FULL: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2),
	Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2)]
const FORK_8_HALF: Array[Vector2i] = [Vector2i(1, 1), Vector2i(1, 0), Vector2i(1, 2),
	Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(3, 0), Vector2i(5, 2)]
## barricades.json bodies.
const BARR_OFF_FLOOR_2 := {"enabled": false, "floor_cells": 2}
const BARR_ON_FLOOR_2 := {"enabled": true, "floor_cells": 2}


## The MapDef of `rows` (v2 unless `version` 1), parsed alone; fails the test on an error.
func map_of(rows: Array, version := 2) -> MapDef:
	var r := ConfigReader.new("map.json")
	var root := {"width": String(rows[0]).length(), "height": rows.size(), "rows": rows}
	if version != 1:
		root["version"] = version
	var m := MapDef.parse(r, root)
	assert_array(r.errors).override_failure_message("map rejected: %s" % str(r.errors)) \
		.is_empty()
	return m


## The barricade base field of `map` (no weight), the one FloodRules.passable reads.
func base_of(map: MapDef) -> WalkField:
	return WalkField.over(map.grid, map.lighthouse, map.walk_mask(), U)


func mask_of(map: MapDef, floor_cells: int) -> PackedByteArray:
	return FloodRules.passable(map, base_of(map), floor_cells)


## FloodRules.compute over the terrain of `map` with floor `floor_cells`.
func flood_of(map: MapDef, floor_cells: int, volume: int, water_extra := PackedInt64Array(),
		barricade_at := {}) -> FloodRules.Result:
	var mask := mask_of(map, floor_cells)
	return FloodRules.compute(map, mask, FloodRules.capacities(map, mask),
		FloodRules.sources(map, mask), water_extra, volume, barricade_at)


## Cells (x, y) for the given xs on row y.
func row_cells(xs: Array, y: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x: int in xs:
		out.append(Vector2i(x, y))
	return out


func cells_of(list: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(list)
	return out


## A flood block for waves.json.
func flood(volume: int, deep_ones: int, at_s := 0.0, rise_s := 1.0, fall_s := 1.0,
		falloff := "linear") -> Dictionary:
	return {"volume": volume, "deep_ones": deep_ones, "at_s": at_s, "rise_s": rise_s,
		"fall_s": fall_s, "falloff": falloff}


## One "hybrid" (no traits, no draws of its own) at wave tick 0.
func one_hybrid() -> Array:
	return [{"type": "hybrid", "count": 1, "interval": 0.0, "delay": 0.0}]


## A wave of waves.json: `groups` plus an optional flood block (empty = none).
func wave(groups: Array, flood_block := {}, extra := {}) -> Dictionary:
	var w := {"groups": groups}
	if not flood_block.is_empty():
		w["flood"] = flood_block
	w.merge(extra, true)
	return w


## Loads res://data with the map replaced by `rows` (v2), waves.json by `waves`, the
## lighthouse at 100000 HP, the beam dark; barricades.json written from `barricades` when
## non-empty (else absent, as ConfigTestBase copies none); `fn(dir)` may edit more.
func fload(rows: Array, waves: Array, barricades := {}, fn := Callable(),
		build_s := 1.0) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void:
			root.merge({"version": 2, "width": String(rows[0]).length(),
				"height": rows.size(), "rows": rows}, true))
		edit(dir, ECON, func(root: Dictionary) -> void: root["lighthouse"]["hp"] = 100000)
		dark_beam(dir)
		write_file(dir, "waves.json", JSON.stringify(
			{"build_phase_seconds": build_s, "waves": waves}, "  "))
		if not barricades.is_empty():
			write_file(dir, "barricades.json", JSON.stringify(barricades, "  "))
		if fn.is_valid():
			fn.call(dir))


func fcfg(rows: Array, waves: Array, barricades := {}, fn := Callable(),
		build_s := 1.0) -> GameConfig:
	var r := fload(rows, waves, barricades, fn, build_s)
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


## A Simulation over `cfg` with a WaveDirector attached (run starts in BUILD at tick 0).
func fsim(cfg: GameConfig, run_seed := SEED) -> Simulation:
	var sim := Simulation.new(cfg, run_seed)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	return sim


## Whether a stream is still at its seed state (never drawn).
func undrawn(sim: Simulation, s: SimRng.Stream) -> bool:
	var g := sim.rng(s)
	var fresh := RandomNumberGenerator.new()
	fresh.seed = g.seed
	return g.state == fresh.state


func flood_events(events: Array[SimEvent]) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for e in events:
		if e.type in [T.FLOOD_RISING, T.FLOOD_PEAK, T.FLOOD_RECEDED]:
			out.append(e)
	return out


## Live Deep Ones in id order.
func deep_ones_of(sim: Simulation) -> Array[SimEnemy]:
	var out: Array[SimEnemy] = []
	for e in sim.state.enemies:
		if e.def.id == "deep_one" and e.is_live():
			out.append(e)
	out.sort_custom(func(a: SimEnemy, b: SimEnemy) -> bool: return a.id < b.id)
	return out


## The cell a walker's route starts on.
func start_cell(sim: Simulation, e: SimEnemy) -> Vector2i:
	return sim.config.map.grid.cell_at(e.route.position_at(0))


## The cells of a walker's route, start ... end.
func route_cells(sim: Simulation, e: SimEnemy) -> Array[Vector2i]:
	var grid := sim.config.map.grid
	var out: Array[Vector2i] = []
	var d := 0
	while d <= e.route.length:
		out.append(grid.cell_at(e.route.position_at(d)))
		d += U
	return out


## LT-179 §3 replayed on a fresh FLOOD generator of `run_seed`: per band b (band 0 first)
## counts[b] picks from a pool of `members[b]` (take order); each pick is
## pool[randi_range(0, size - 1)] removed from the pool, an empty pool refilled; a pool of
## one draws nothing. Returns [cells in pick order, the generator after the picks].
func replay_draws(run_seed: int, counts: Array, members: Array) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = run_seed * 16 + FLOOD_SEED_STREAM
	var picks: Array[Vector2i] = []
	for b in counts.size():
		var band: Array = members[b]
		var pool: Array = band.duplicate()
		for _k in int(counts[b]):
			if pool.is_empty():
				pool = band.duplicate()
			var at := 0
			if pool.size() > 1:
				at = g.randi_range(0, pool.size() - 1)
			picks.append(pool[at])
			pool.remove_at(at)
	return [picks, g]


## Whether some error line starts with `prefix`.
func has_error_line(errors: Array[String], prefix: String) -> bool:
	for e in errors:
		if e.begins_with(prefix):
			return true
	return false


## Kills every live real enemy (between steps); the next step removes them.
func kill_real(sim: Simulation) -> void:
	for e in sim.state.enemies:
		if not e.is_fake and e.is_live():
			sim.apply_damage(e.id, 1.0e9, "test")


## The events of `type` in `events`, as their ticks.
func ticks_of_type(events: Array[SimEvent], type: SimEvent.Type) -> Array[int]:
	var out: Array[int] = []
	for e in of_type(events, type):
		out.append(e.tick)
	return out


## Index of the first event of `type` in `events`, -1 when none.
func index_of_type(events: Array[SimEvent], type: SimEvent.Type) -> int:
	for i in events.size():
		if events[i].type == type:
			return i
	return -1


## SPAWNED events of def `def_id`.
func spawned_of(events: Array[SimEvent], def_id: String) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for e in of_type(events, T.SPAWNED):
		if e.data.get("def", "") == def_id:
			out.append(e)
	return out


func ticks_of(events: Array[SimEvent]) -> Array[int]:
	var out: Array[int] = []
	for e in events:
		out.append(e.tick)
	return out


## STRAIGHT floor 2 (enabled: false); wave 1 floods (`volume`, `deep_ones`, at 1 s, rise 1 s,
## fall 1 s, hp x2, speed x0.5), wave 2 does not. Timer start: wave 1 on tick 30, rise 60,
## peak 90, recede 120.
func straight_cfg(deep_ones := 5, volume := 6) -> GameConfig:
	return fcfg(STRAIGHT, [
		wave(one_hybrid(), flood(volume, deep_ones, 1.0, 1.0, 1.0),
			{"hp_mult": 2.0, "speed_mult": 0.5}),
		wave(one_hybrid()),
	], BARR_OFF_FLOOR_2)
