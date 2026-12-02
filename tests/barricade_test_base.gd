class_name BarricadeTestBase
extends SimTestBase
## LT-178: shared fixtures for the barricade suites (docs/design/LT-176-barricades.md, LT-18 §5,
## LT-168 §6.1 I7-I9). A config is a copy of res://data with a barricades.json written from
## FIX (the spec's §1 defaults, spelled out here so the suites do not read the shipped file)
## merged with a test's overrides, on one of two maps:
##
## LINE (v1, TowerTestBase's 15x3 board): S (0,0) ... L (14,0), islands row 1, sea row 2. The
## base route cost of path cell x is (14 - x) cells, so with floor_cells 6 the cells x >= 9 are
## in the floor and x = 8 is the nearest buildable one.
##
## FORK (v2, 16x6): one entry S (0,3), a trunk (6,3)..L (15,3) and two branches between (1,3)
## and (6,3): the short one down through row 4 (7 steps), the long one up through row 1 (9
## steps), so the detour is 2 cells. SquareGrid lists RIGHT, DOWN, LEFT, UP, so on equal totals
## the tie rule takes the short (DOWN) branch. (9,4) is rock, (10,5) a channel cell no walk
## reaches.
##
##   ~~~~~~~~~~~~~~~~    row 0  sea
##   .######.........    row 1  long branch x = 1..6
##   .#....#.........    row 2
##   S#....#########L    row 3  trunk; base cost of (x,3) for x >= 6 is (15 - x) cells
##   .######..^......    row 4  short branch x = 1..6, rock (9,4)
##   ..........#.....    row 5  (10,5) unreached channel

const R := SimCommand.CommandResult
const T := SimEvent.Type
const U := SimTime.UNITS_PER_CELL
const SEED := 11
const BARRICADES := "barricades.json"
const LINE := ["S#############L", "...............", "~~~~~~~~~~~~~~~"]
const FORK := [
	"~~~~~~~~~~~~~~~~",
	".######.........",
	".#....#.........",
	"S#....#########L",
	".######..^......",
	"..........#.....",
]
## The spec's §1 defaults.
const FIX := {
	"enabled": true, "cost": 40, "hp": 100, "weight_cells": 8, "water_weight_cells": 4,
	"max_count": 3, "per_lighthouse_level": 1, "floor_cells": 6,
	"breach": {"default": 1.0, "hybrid": 2.0, "shoggoth": 4.0},
}
const ENTRY := "entry_1"
const SHORT_MID := Vector2i(3, 4)  ## a cell of FORK's short branch
const LONG_MID := Vector2i(3, 1)  ## a cell of FORK's long branch
const TRUNK_EDGE := Vector2i(9, 3)  ## FORK: base cost 6 cells, the nearest cell outside the floor
const FLOOR_EDGE := Vector2i(10, 3)  ## FORK: base cost 5 cells, the farthest floor cell


## FIX with `over` merged on top (a key with value null is left out of the file).
func fix(over := {}) -> Dictionary:
	var d := FIX.duplicate(true)
	for k: String in over:
		if over[k] == null:
			d.erase(k)
		else:
			d[k] = over[k]
	return d


## Config on `rows` (FORK is written as a v2 map) with barricades.json = `barricades` (null:
## no file). Dark beam; lighthouse HP raised so walkers never end a run.
func bconfig(rows: Array, barricades: Variant = FIX, v2 := false, waves: Variant = null) \
		-> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void:
			root["width"] = String(rows[0]).length()
			root["height"] = rows.size()
			root["rows"] = rows
			if v2:
				root["version"] = 2)
		edit(dir, ECON, func(root: Dictionary) -> void: root["lighthouse"]["hp"] = 100000)
		dark_beam(dir)
		if waves != null:
			write_file(dir, "waves.json", JSON.stringify(waves))
		if barricades != null:
			write_file(dir, BARRICADES, JSON.stringify(barricades)))
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


func line_sim(barricades: Variant = FIX) -> Simulation:
	var sim := Simulation.new(bconfig(LINE, barricades), SEED)
	sim.state.gold = 100000
	return sim


func fork_sim(barricades: Variant = FIX) -> Simulation:
	var sim := Simulation.new(bconfig(FORK, barricades, true), SEED)
	sim.state.gold = 100000
	return sim


## `sim` with a WaveDirector, stepped once into its first build phase; events drained.
func directed(sim: Simulation) -> Simulation:
	sim.set_spawner(WaveDirector.new(sim.config.waves))
	run(sim, 1)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	return sim


## Builds on `c` (must be OK) and returns the new barricade.
func put_barricade(sim: Simulation, c: Vector2i) -> SimBarricade:
	assert_int(sim.build_barricade(c)).override_failure_message("build at %s" % c) \
		.is_equal(R.OK)
	return barricade_on(sim, c)


func barricade_on(sim: Simulation, c: Vector2i) -> SimBarricade:
	if not sim.state.barricade_at.has(c):
		return null
	var id: int = sim.state.barricade_at[c]
	for b in sim.state.barricades:
		if b.id == id:
			return b
	return null


## A real enemy of `def_id` on the default route at `distance` units, walking `units` per tick
## (huge HP, so nothing kills it).
func walker(sim: Simulation, def_id: String, distance: int, units := 1000,
		fake := false) -> SimEnemy:
	var e := sim.enemy_by_id(sim.spawn_enemy(def_id, fake))
	e.distance = distance
	e.prev_distance = distance
	e.base_units_per_tick = units
	e.hp = 1.0e9
	e.max_hp = 1.0e9
	e.base_max_hp = 1.0e9
	return e


## §3: the stop distance before the barricade on `c` along `route`.
@warning_ignore("integer_division")
func stop_of(route: SimRoute, c: Vector2i) -> int:
	return route.distance_of(c) - U / 2


## FORK's two walks of entry_1 (the field's tie rule takes SHORT on equal totals).
func short_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = [Vector2i(0, 3), Vector2i(1, 3)]
	for x in range(1, 7):
		out.append(Vector2i(x, 4))
	_trunk(out)
	return out


func long_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = [Vector2i(0, 3), Vector2i(1, 3), Vector2i(1, 2)]
	for x in range(1, 7):
		out.append(Vector2i(x, 1))
	out.append(Vector2i(6, 2))
	_trunk(out)
	return out


func _trunk(out: Array[Vector2i]) -> void:
	for x in range(6, 16):
		out.append(Vector2i(x, 3))


func next_cells(sim: Simulation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(sim.state.route_next.cells[ENTRY])
	return out


func now_cells(sim: Simulation) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	out.assign(sim.state.route_now.cells[ENTRY])
	return out
