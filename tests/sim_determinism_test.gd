class_name SimDeterminismTest
extends SimTestBase
## LT-4 §4: same config + seed -> same events and state; RNG streams; pack sizes
## (behaviours 9, 16).

const TICKS := 1300
const PACKS := 6
const SCRIPT := [
	[1, "cultist"], [5, "deep_one"], [20, "night_gaunt"], [40, "deep_one"], [60, "hybrid"],
	[90, "deep_one"], [120, "cultist"], [150, "deep_one"], [200, "shoggoth"], [240, "deep_one"],
	[300, "deep_one"],
]

## LT-184: the buildable cell with the most cells of the default route (route_ids[0], the one
## ScriptedSpawner enemies walk) within the circle's branch-"a" range; first in grid order on
## a tie. Read from the loaded map, so a new shipped map moves it.
func _circle_cell() -> Vector2i:
	var cfg := real_config()
	var m := cfg.map
	var reach: float = cfg.towers["summoning_circle"].branches["a"].range_cells
	var route := m.route_provider().cells(m.route_ids[0], PackedInt64Array())
	var best := Vector2i(-1, -1)
	var best_n := 0
	for c in m.grid.cells():
		if not m.is_buildable(c):
			continue
		var n := 0
		for r in route:
			if m.grid.within(m.grid.centre(c), reach, m.grid.centre(r)):
				n += 1
		if n > best_n:
			best_n = n
			best = c
	assert_int(best_n).is_greater(0)
	return best


## Runs the scripted mixed wave with periodic damage to the lowest-id live enemy and
## returns every event plus a snapshot of the final state, as strings. With `circle` a Pure
## Summoning Circle (LT-52) stands where it covers most of the route (_circle_cell), so
## allies are summoned, hold, trade damage and expire during the run.
func _scenario(run_seed: int, circle := false) -> Array[String]:
	var sim := Simulation.new(real_config(), run_seed)
	sim.set_spawner(ScriptedSpawner.new(SCRIPT))
	if circle:
		sim.state.gold = 100000
		var ok := SimCommand.CommandResult.OK
		var cell := _circle_cell()
		assert_int(sim.build_tower("summoning_circle", cell)).is_equal(ok)
		var id: int = sim.state.tower_at[cell]
		assert_int(sim.upgrade_tower(id)).is_equal(ok)
		assert_int(sim.upgrade_tower(id, "a")).is_equal(ok)
	var out: Array[String] = []
	for t in TICKS:
		sim.step()
		if t % 29 == 0 and not sim.state.enemies.is_empty():
			sim.apply_damage(sim.state.enemies[0].id, 25.0, "test")
		out.append_array(strings_of(sim.drain_events()))
	var s := sim.state
	out.append("tick=%d hp=%d outcome=%d next_id=%d" % [s.tick, s.lighthouse_hp, s.outcome,
		s.next_id])
	for e in s.enemies:
		out.append("enemy %d %s hp=%s d=%d pd=%d" % [e.id, e.def.id, e.hp, e.distance,
			e.prev_distance])
	for a in s.allies:
		out.append("ally %d tower=%d hp=%s pos=%s pp=%s held=%d target=%d exp=%d" % [a.id,
			a.tower, a.hp, a.pos, a.prev_pos, a.held_id, a.target_id, a.expires_tick])
	return out


## Sizes of PACKS deep_one packs spawned back to back on a fresh sim.
func _pack_sizes(run_seed: int) -> Array[int]:
	var sim := Simulation.new(real_config(), run_seed)
	var sizes: Array[int] = []
	for i in PACKS:
		sizes.append(_spawn_pack(sim))
	return sizes


## Spawns one deep_one pack and steps until all its members entered (LT-63); its size.
func _spawn_pack(sim: Simulation) -> int:
	var before := sim.state.next_id
	sim.spawn_enemy("deep_one")
	for t in pack_span_ticks(sim.config, "deep_one"):
		sim.step()
	return sim.state.next_id - before


func test_same_seed_gives_identical_events_and_state() -> void:
	for run_seed: int in [1, 42, 7777]:
		var a := _scenario(run_seed)
		var b := _scenario(run_seed)
		assert_int(a.size()).is_greater(20)
		assert_bool(a == b).override_failure_message(
			"seed %d diverged:\n%s\n---\n%s" % [run_seed, "\n".join(a), "\n".join(b)]).is_true()


## LT-52: allies are part of the state; a run with a Summoning Circle replays identically.
func test_same_seed_with_a_summoning_circle_gives_identical_events_and_allies() -> void:
	for run_seed: int in [1, 42]:
		var a := _scenario(run_seed, true)
		var b := _scenario(run_seed, true)
		var summoned := a.filter(func(s: String) -> bool: return s.begins_with("ALLY_SUMMONED"))
		assert_int(summoned.size()).is_greater_equal(3)
		assert_bool(a.any(func(s: String) -> bool: return s.begins_with("ALLY_GONE"))).is_true()
		assert_bool(a.any(func(s: String) -> bool:
			return s.contains("\"source\": \"summoning_circle\"") and s.begins_with("DIED"))) \
			.override_failure_message("no ally kill:\n%s" % "\n".join(a)).is_true()
		assert_bool(a == b).override_failure_message(
			"seed %d diverged:\n%s\n---\n%s" % [run_seed, "\n".join(a), "\n".join(b)]).is_true()


func test_scenario_rolls_packs_and_leaks() -> void:
	# Sanity check that the scenario exercises the RNG (packs) and leaks.
	var a := _scenario(42)
	var spawned := a.filter(func(s: String) -> bool: return s.begins_with("SPAWNED"))
	assert_int(spawned.size()).is_greater(SCRIPT.size())
	assert_bool(a.any(func(s: String) -> bool: return s.begins_with("LEAKED"))).is_true()


func test_pack_size_always_within_min_max() -> void:
	var pack: Dictionary = real_config().enemies["deep_one"].traits["pack"]
	var lo := int(pack["min"])
	var hi := int(pack["max"])
	for run_seed in 40:
		for size in _pack_sizes(run_seed):
			assert_int(size).is_between(lo, hi)


func test_different_seeds_give_different_pack_sizes() -> void:
	var distinct := {}
	var values := {}
	for run_seed in 20:
		var sizes := _pack_sizes(run_seed)
		distinct[str(sizes)] = true
		for v in sizes:
			values[v] = true
	assert_int(distinct.size()).override_failure_message(
		"20 seeds gave only %d distinct pack sequences" % distinct.size()).is_greater(1)
	assert_int(values.size()).is_greater(1)


func test_same_seed_gives_same_pack_sizes() -> void:
	for run_seed in 10:
		assert_bool(_pack_sizes(run_seed) == _pack_sizes(run_seed)).is_true()


## §4: streams are independent, so rolls on COMBAT do not reshuffle SPAWN.
func test_rolls_on_another_stream_do_not_change_pack_sizes() -> void:
	for run_seed: int in [0, 5, 42]:
		var plain := _pack_sizes(run_seed)
		var sim := Simulation.new(real_config(), run_seed)
		for i in 50:
			sim.rng(SimRng.Stream.COMBAT).randi()
			sim.rng(SimRng.Stream.MADNESS).randf()
		var sizes: Array[int] = []
		for i in PACKS:
			sizes.append(_spawn_pack(sim))
		assert_bool(sizes == plain).override_failure_message(
			"seed %d: %s vs %s" % [run_seed, sizes, plain]).is_true()


# --- purity (behaviour 16) --------------------------------------------------

## LT-102: `(?<!func )` lets SimRng / SimContext declare their randf / randi_range draws.
var FORBIDDEN := RegEx.create_from_string(
	"(^|[^.\\w])(?<!func )(Time\\.|OS\\.|randomize\\(|randi\\(|randf\\()")


func test_no_sim_script_extends_node_or_uses_scene_tree() -> void:
	var files := _scripts("res://sim")
	assert_int(files.size()).is_greater(10)
	for f in files:
		var text := FileAccess.get_file_as_string(f)
		assert_bool(text.contains("extends Node")).override_failure_message(
			"%s extends Node" % f).is_false()
		assert_bool(text.contains("SceneTree") or text.contains("get_tree(")) \
			.override_failure_message("%s references the scene tree" % f).is_false()
		# Global clocks, OS and unseeded RNG break determinism; seeded rng.randi() is fine
		# (the dot before it), as is SimTime. (a word character before it).
		var m := FORBIDDEN.search(text)
		assert_object(m).override_failure_message(
			"%s uses %s" % [f, m.get_string(2) if m else ""]).is_null()


func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for sub in d.get_directories():
		out.append_array(_scripts(dir.path_join(sub)))
	for f in d.get_files():
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	return out
