class_name RiftSpawnTest
extends FloodTestBase
## LT-193 (docs/design/LT-192-rifts.md §3-§8 incl. the §7 LT-192/S4 addition; LT-168 §3,
## §4.6; owner Q1-Q5): rifts inside a run. Written from the note: expected cells, ticks and
## counts are hand-computed on the map below, never read back from the code.
##
## LONG (RiftRulesTest.LONG, 31 x 3, v2, two_front, spine x = 15): land S (0, 1), west
## channel (1..14, 1), L (15, 1). barricades.json floor 2. With near 0 and spread 8 the band
## is west x 5 .. 13 (cost [2, 10] cells) and its spaced set (gap 2) POOL = x 5, 7, 9, 11, 13
## of row 1. A searchlight (range 3, casts_light) on (13, 0) covers the centres of (11, 1) and
## (13, 1) (dx 1.5 and 0.5 cells) and not (9, 1) (dx 3.5); hex centre (x + y/2 + 0.5, ..).
## Build phase 1 s: wave 1 starts on tick 30 (wave tick 0), so at_s 1 opens on tick 60.
##
## Behaviour (§11, S2 / S4 list) -> tests:
##   6  test_fewer_spaced_cells_than_count_gives_that_many_sites
##   7  test_plan_draws_the_sites_on_rift_from_the_spaced_band
##   8  test_the_draw_is_the_same_with_and_without_a_lit_site
##   9  test_barricade_by_day_does_not_move_the_sites
##   10 test_barricade_on_a_site_is_refused
##   12 test_halving_at_the_freeze_per_site_and_type
##   13 test_a_night_tower_does_not_change_the_frozen_counts
##   14 test_preview_at_the_last_build_tick_equals_what_spawns
##   15 test_day_preview_follows_build_and_sell_of_a_light_tower
##   16 test_timeline_open_spawns_and_close, test_zero_open_window_runs_on_one_tick
##   17 test_timeline_open_spawns_and_close (route id, route start, no pack roll, SPAWN, mults)
##   18 test_wave_waits_for_the_last_rift_spawn, test_debug_end_night_before_the_open_cuts
##   19 test_dawn_with_the_rift_open_cuts_it
##   20 test_wave_without_a_rift_draws_and_emits_nothing
##   Q3 / S4 test_zero_site_wave_enters_on_the_default_route
##   22 (S2) test_snapshot_rift_fields_through_each_phase
## Controls: LT-193-controls.md (scratchpad of the LT-192 run; verify slice builds them).

const OK := SimCommand.CommandResult.OK
const RIFT_SEED_STREAM := 10  ## SimRng.Stream.RIFT (§3), seed run_seed * 16 + 10
const POOL: Array[Vector2i] = [Vector2i(5, 1), Vector2i(7, 1), Vector2i(9, 1), Vector2i(11, 1),
	Vector2i(13, 1)]
const LAMP := Vector2i(13, 0)  ## searchlight cell lighting (11, 1) and (13, 1)
const LIT_BY_LAMP: Array[Vector2i] = [Vector2i(11, 1), Vector2i(13, 1)]
const LAND := Vector2i(0, 1)
const RIFT_TYPES := [T.RIFT_PLANNED, T.RIFT_OPENED, T.RIFT_CLOSED]


# --- fixtures ---------------------------------------------------------------------------------

func _rift(count: int, spawns: Array, at_s := 1.0, open_s := 1.0, near := 0,
		spread := 8) -> Dictionary:
	var sp := []
	for i in range(0, spawns.size(), 2):
		sp.append({"type": spawns[i], "count": spawns[i + 1]})
	return {"count": count, "near": near, "spread": spread, "at_s": at_s, "open_s": open_s,
		"spawns": sp}


func _land(rift_block := {}, extra := {}) -> Dictionary:
	var x := {"side": "land"}
	if not rift_block.is_empty():
		x["rift"] = rift_block
	x.merge(extra, true)
	return wave(one_hybrid(), {}, x)


func _cfg(waves: Array, barricades := BARR_OFF_FLOOR_2) -> GameConfig:
	return fcfg(RiftRulesTest.LONG, waves, barricades, func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void: root["two_front"] = true)
		# A rift on a land wave may spawn a deep_one here (a pack type for the tests); the
		# shipped deep_one is sea-only, and the fronts rule is two_front_waves' subject.
		edit(dir, ENEMIES, func(root: Dictionary) -> void:
			root["enemies"]["deep_one"].erase("fronts")))


## Wave 1: a rift of all five POOL sites with types hitting 6, 5 and 1 per site.
func _five_cfg(at_s := 1.0) -> GameConfig:
	return _cfg([_land(_rift(5, ["hybrid", 30, "cultist", 25, "shoggoth", 5], at_s))])


## LT-192 §3 replayed on a fresh RIFT generator: k picks of pool[randi_range(0, size - 1)]
## removed; a pool of one draws nothing. Returns [sites in draw order, the generator].
func _replay(run_seed: int, pool: Array[Vector2i], k: int) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = run_seed * 16 + RIFT_SEED_STREAM
	var left := pool.duplicate()
	var picks: Array[Vector2i] = []
	for _n in k:
		var at := 0
		if left.size() > 1:
			at = g.randi_range(0, left.size() - 1)
		picks.append(left[at])
		left.remove_at(at)
	return [picks, g]


## A light tower put straight into the state (towers are built by day only; LT-192 §5).
func _append_tower(sim: Simulation, def_id: String, cell: Vector2i) -> void:
	var t := SimTower.new()
	t.id = sim.state.next_id
	sim.state.next_id += 1
	t.def = sim.config.towers[def_id]
	t.cell = cell
	t.pos = sim.config.map.grid.centre(cell)
	sim.state.towers.append(t)
	sim.state.tower_at[cell] = t.id


func _rift_events(events: Array[SimEvent]) -> Array[SimEvent]:
	var out: Array[SimEvent] = []
	for e in events:
		if e.type in RIFT_TYPES:
			out.append(e)
	return out


func _rift_enemies(sim: Simulation) -> Array[SimEnemy]:
	var out: Array[SimEnemy] = []
	for e in sim.state.enemies:
		if e.route_id == "rift":
			out.append(e)
	out.sort_custom(func(a: SimEnemy, b: SimEnemy) -> bool: return a.id < b.id)
	return out


## Live rift creatures counted per start cell and type: {cell: {type: n}}.
func _spawned_by_site(sim: Simulation) -> Dictionary:
	var out := {}
	for e in _rift_enemies(sim):
		var c := start_cell(sim, e)
		if not out.has(c):
			out[c] = {}
		out[c][e.def.id] = int(out[c].get(e.def.id, 0)) + 1
	return out


## {cell: counts without zero entries} of preview rows (or of sites + counts arrays).
func _by_cell(rows: Array[Dictionary]) -> Dictionary:
	var out := {}
	for r in rows:
		var nz := {}
		for t in r["counts"]:
			if int(r["counts"][t]) > 0:
				nz[t] = int(r["counts"][t])
		out[r["cell"]] = nz
	return out


func _want_counts(lit: bool) -> Dictionary:
	return {"hybrid": 3, "cultist": 3, "shoggoth": 1} if lit \
		else {"hybrid": 6, "cultist": 5, "shoggoth": 1}


func _lits_of(sites: Array) -> Array[bool]:
	var out: Array[bool] = []
	for s: Vector2i in sites:
		out.append(LIT_BY_LAMP.has(s))
	return out


# --- 6, 7: the dawn draw --------------------------------------------------------------------------

func test_plan_draws_the_sites_on_rift_from_the_spaced_band() -> void:
	for run_seed in [1, 2, 3, 11, 29, 40]:
		var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 4]))]), run_seed)
		var ev := run(sim, 1)
		var want: Array = _replay(run_seed, POOL, 2)
		var planned := of_type(ev, T.RIFT_PLANNED)
		assert_int(planned.size()).is_equal(1)
		assert_int(planned[0].id).is_equal(0)
		assert_dict(planned[0].data).is_equal({"wave": 1, "cells": want[0], "wanted": 2})
		assert_array(sim.state.rift_sites).override_failure_message("seed %d" % run_seed) \
			.is_equal(want[0])
		assert_int(sim.rng(SimRng.Stream.RIFT).state) \
			.is_equal((want[1] as RandomNumberGenerator).state)
		assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.PLANNED)
		# planned before the build phase starts, like ROUTE_PLANNED
		var built := index_of_type(ev, T.BUILD_STARTED)
		if built >= 0:
			assert_int(ev.find(planned[0])).is_less(built)


func test_fewer_spaced_cells_than_count_gives_that_many_sites() -> void:
	var sim := fsim(_cfg([_land(_rift(9, ["hybrid", 4]))]))
	var ev := run(sim, 1)
	var want: Array = _replay(SEED, POOL, 5)
	var planned := of_type(ev, T.RIFT_PLANNED)
	assert_int(planned.size()).is_equal(1)
	assert_int(planned[0].data["wanted"]).is_equal(9)
	assert_array(planned[0].data["cells"]).is_equal(want[0])
	assert_array(sim.state.rift_sites).is_equal(want[0])
	assert_array(sim.state.rift_sites).contains_exactly_in_any_order(POOL)


# --- 8: light does not touch the draw -------------------------------------------------------------

## Wave 1 plain, wave 2 a rift of all five POOL sites; a searchlight on LAMP by day 1 when
## `lamp`. Returns the sim at the build phase of wave 2.
func _to_wave_two_day(run_seed: int, lamp: bool) -> Simulation:
	var sim := fsim(_cfg([_land(), _land(_rift(5, ["hybrid", 10]))]), run_seed)
	run(sim, 1)
	if lamp:
		assert_int(sim.build_tower("searchlight", LAMP)).is_equal(OK)
	assert_int(sim.call_wave()).is_equal(OK)
	run(sim, 2)
	assert_int(sim.debug_end_night()).is_equal(OK)
	var ev := run(sim, 3)
	assert_int(of_type(ev, T.RIFT_PLANNED).size()).is_equal(1)
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.PLANNED)
	return sim


func test_the_draw_is_the_same_with_and_without_a_lit_site() -> void:
	for run_seed in [1, 2, 3, 11, 29, 40]:
		var dark := _to_wave_two_day(run_seed, false)
		var lamp := _to_wave_two_day(run_seed, true)
		# the lamp lights two drawn sites by day (else the comparison says nothing)
		var lit := 0
		for row in lamp.rift_preview():
			lit += 1 if row["lit"] else 0
		assert_int(lit).is_equal(2)
		assert_array(lamp.state.rift_sites).override_failure_message("seed %d" % run_seed) \
			.is_equal(dark.state.rift_sites)
		assert_int(lamp.rng(SimRng.Stream.RIFT).state) \
			.is_equal(dark.rng(SimRng.Stream.RIFT).state)
		var want: Array = _replay(run_seed, POOL, 5)
		assert_array(lamp.state.rift_sites).is_equal(want[0])


# --- 9, 10: barricades ----------------------------------------------------------------------------

func test_barricade_on_a_site_is_refused() -> void:
	var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 4]))], BARR_ON_FLOOR_2))
	run(sim, 1)
	for s in sim.state.rift_sites:
		assert_int(sim.build_barricade(s)).is_equal(SimCommand.CommandResult.RIFT_SITE)
	# a band cell that is not in the spaced set is no site
	assert_int(sim.build_barricade(Vector2i(6, 1))).is_equal(OK)


func test_barricade_by_day_does_not_move_the_sites() -> void:
	var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 4]))], BARR_ON_FLOOR_2))
	run(sim, 1)
	var sites := sim.state.rift_sites.duplicate()
	var rift_state := sim.rng(SimRng.Stream.RIFT).state
	assert_int(sim.build_barricade(Vector2i(8, 1))).is_equal(OK)
	var ev := run(sim, 1)
	assert_array(_rift_events(ev)).is_empty()
	assert_array(sim.state.rift_sites).is_equal(sites)
	assert_int(sim.rng(SimRng.Stream.RIFT).state).is_equal(rift_state)


# --- 12, 13, 14, 15: light, halving, preview ------------------------------------------------------

func test_halving_at_the_freeze_per_site_and_type() -> void:
	var sim := fsim(_five_cfg())
	run(sim, 1)
	assert_int(sim.build_tower("searchlight", LAMP)).is_equal(OK)
	run_to(sim, 31)  # wave 1 started on tick 30: frozen
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.FROZEN)
	var sites := sim.state.rift_sites
	assert_array(sites).contains_exactly_in_any_order(POOL)
	var lits := _lits_of(sites)
	assert_array(sim.state.rift_lit).is_equal(lits)
	for i in sites.size():
		# 30 / 5 = 6 -> 3 lit; 25 / 5 = 5 -> 3 lit; 5 / 5 = 1 -> 1 lit
		assert_dict(sim.state.rift_counts[i]).override_failure_message("site %s" % sites[i]) \
			.is_equal(_want_counts(lits[i]))
	run_to(sim, 91)  # closed on tick 90
	var got := _spawned_by_site(sim)
	for i in sites.size():
		assert_dict(got.get(sites[i], {})).override_failure_message("site %s" % sites[i]) \
			.is_equal(_want_counts(lits[i]))
	assert_int(_rift_enemies(sim).size()).is_equal(2 * 7 + 3 * 12)


func test_a_night_tower_does_not_change_the_frozen_counts() -> void:
	var sim := fsim(_five_cfg())
	run_to(sim, 31)  # frozen, no tower: every site unlit
	var sites := sim.state.rift_sites.duplicate()
	var frozen_lit := sim.state.rift_lit.duplicate()
	var frozen_counts := sim.state.rift_counts.duplicate(true)
	assert_array(frozen_lit).is_equal([false, false, false, false, false])
	_append_tower(sim, "searchlight", LAMP)  # at night, before the open on tick 60
	_append_tower(sim, "searchlight", Vector2i(7, 0))
	var ev := run_to(sim, 61)
	assert_array(sim.state.rift_lit).is_equal(frozen_lit)
	assert_array(sim.state.rift_counts).is_equal(frozen_counts)
	var opened := of_type(ev, T.RIFT_OPENED)
	assert_int(opened.size()).is_equal(1)
	assert_array(opened[0].data["lit"]).is_equal(frozen_lit)
	assert_array(opened[0].data["counts"]).is_equal(frozen_counts)
	for row in sim.rift_preview():
		assert_bool(row["lit"]).is_false()
		assert_dict(row["counts"]).is_equal(_want_counts(false))
	run_to(sim, 91)
	var got := _spawned_by_site(sim)
	for s in sites:
		assert_dict(got.get(s, {})).override_failure_message("site %s" % s) \
			.is_equal(_want_counts(false))


func test_preview_at_the_last_build_tick_equals_what_spawns() -> void:
	var sim := fsim(_five_cfg())
	run(sim, 1)
	assert_int(sim.build_tower("searchlight", LAMP)).is_equal(OK)
	run_to(sim, 29)  # the last BUILD tick (wave 1 starts on tick 30)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	var preview := sim.rift_preview()
	assert_int(preview.size()).is_equal(5)
	var n_lit := 0
	for row in preview:
		n_lit += 1 if row["lit"] else 0
	assert_int(n_lit).is_equal(2)
	run_to(sim, 91)
	assert_dict(_spawned_by_site(sim)).is_equal(_by_cell(preview))


func test_day_preview_follows_build_and_sell_of_a_light_tower() -> void:
	var sim := fsim(_five_cfg())
	run(sim, 1)
	var cells: Array[Vector2i] = []
	for row in sim.rift_preview():
		cells.append(row["cell"])
		assert_bool(row["lit"]).is_false()
		assert_dict(row["counts"]).is_equal(_want_counts(false))
	assert_array(cells).is_equal(sim.state.rift_sites)
	assert_int(sim.build_tower("searchlight", LAMP)).is_equal(OK)
	var tower_id: int = sim.state.tower_at[LAMP]
	var rows := sim.rift_preview()
	for i in rows.size():
		var lit := LIT_BY_LAMP.has(rows[i]["cell"])
		assert_object(rows[i]["cell"]).is_equal(cells[i])
		assert_bool(rows[i]["lit"]).is_equal(lit)
		assert_dict(rows[i]["counts"]).is_equal(_want_counts(lit))
	assert_array(sim.state.rift_lit).is_empty()  # set at the wave start only
	assert_int(sim.sell_tower(tower_id)).is_equal(OK)
	for row in sim.rift_preview():
		assert_bool(row["lit"]).is_false()
		assert_dict(row["counts"]).is_equal(_want_counts(false))


# --- 16, 17: open / spawn / close -----------------------------------------------------------------

func test_timeline_open_spawns_and_close() -> void:
	var sim := fsim(_cfg([_land(_rift(1, ["hybrid", 3, "deep_one", 1]),
		{"hp_mult": 2.0, "speed_mult": 0.5})]))
	run(sim, 1)
	var site: Vector2i = sim.state.rift_sites[0]
	assert_bool(POOL.has(site)).is_true()
	run_to(sim, 59)
	var spawn_state := sim.rng(SimRng.Stream.SPAWN).state
	var ev := run_to(sim, 100)
	var rift := _rift_events(ev)
	assert_array(ticks_of(rift)).is_equal([60, 90])
	assert_int(rift[0].type).is_equal(T.RIFT_OPENED)
	assert_int(rift[0].id).is_equal(0)
	assert_dict(rift[0].data).is_equal({"wave": 1, "cells": [site], "lit": [false],
		"counts": [{"hybrid": 3, "deep_one": 1}]})
	assert_int(rift[1].type).is_equal(T.RIFT_CLOSED)
	assert_dict(rift[1].data).is_equal({"wave": 1, "cut": false})
	# m = 4 over O = 30 ticks: due at 60 + j * 30 / 4 = 60, 67, 75, 82; types in spawns order
	var spawned := of_type(ev, T.SPAWNED)
	assert_array(ticks_of(spawned)).is_equal([60, 67, 75, 82])
	assert_array(spawned.map(func(e: SimEvent) -> String: return e.data["def"])) \
		.is_equal(["hybrid", "hybrid", "hybrid", "deep_one"])
	assert_int(ev.find(spawned[0])).is_greater(ev.find(rift[0]))
	# no pack roll (deep_one is a pack type), no SPAWN draw, wave mults apply
	var rifts := _rift_enemies(sim)
	assert_int(rifts.size()).is_equal(4)
	assert_int(sim.rng(SimRng.Stream.SPAWN).state).is_equal(spawn_state)
	for e in rifts:
		assert_int(e.pack_of).is_equal(0)
		assert_object(route_cells(sim, e)[0]).is_equal(site)
		assert_object(route_cells(sim, e).back()).is_equal(sim.config.map.lighthouse)
	assert_float(rifts[0].max_hp).is_equal(480.0)  # hybrid 240 x hp_mult 2
	# closed: state cleared, no rows
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.NONE)
	assert_array(sim.state.rift_sites).is_empty()
	assert_array(sim.state.rift_lit).is_empty()
	assert_array(sim.state.rift_counts).is_empty()
	assert_array(sim.rift_preview()).is_empty()


func test_zero_open_window_runs_on_one_tick() -> void:
	var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 3], 0.0, 0.0))]))
	var ev := run_to(sim, 32)
	var opened := of_type(ev, T.RIFT_OPENED)
	var closed := of_type(ev, T.RIFT_CLOSED)
	assert_array(ticks_of(opened)).is_equal([30])
	assert_array(ticks_of(closed)).is_equal([30])
	assert_bool(closed[0].data["cut"]).is_false()
	assert_int(_rift_enemies(sim).size()).is_equal(3)
	for e in of_type(ev, T.SPAWNED):
		if e.tick == 30 and ev.find(e) > ev.find(opened[0]):
			assert_int(ev.find(e)).is_less(ev.find(closed[0]))
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.NONE)


# --- 18, 19: wave clear and dawn ------------------------------------------------------------------

func test_wave_waits_for_the_last_rift_spawn() -> void:
	# a = tick 30 + 60 = 90; m = 2 over 30 ticks: due 90 and 105
	var sim := fsim(_cfg([_land(_rift(1, ["hybrid", 2], 2.0, 1.0)), _land()]))
	run_to(sim, 31)
	kill_real(sim)  # the group's hybrid: every group fired and dead
	var ev := run_to(sim, 104)
	assert_array(of_type(ev, T.WAVE_CLEARED)).is_empty()
	assert_int(_rift_enemies(sim).size()).is_equal(1)
	ev = run_to(sim, 105)
	assert_int(_rift_enemies(sim).size()).is_equal(2)
	kill_real(sim)
	ev = run(sim, 2)
	assert_int(of_type(ev, T.WAVE_CLEARED).size()).is_equal(1)


func test_debug_end_night_before_the_open_cuts() -> void:
	var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 4], 2.0, 1.0)), _land()]))
	run_to(sim, 35)
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.FROZEN)
	assert_int(sim.debug_end_night()).is_equal(OK)
	var ev := run(sim, 3)
	assert_int(of_type(ev, T.WAVE_CLEARED).size()).is_equal(1)
	var rift := _rift_events(ev)
	assert_int(rift.size()).is_equal(1)
	assert_int(rift[0].type).is_equal(T.RIFT_CLOSED)
	assert_dict(rift[0].data).is_equal({"wave": 1, "cut": true})
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.NONE)
	assert_array(sim.state.rift_sites).is_empty()
	ev = run(sim, 200)  # through the rest of the run: nothing more
	assert_array(_rift_events(ev)).is_empty()
	assert_array(_rift_enemies(sim)).is_empty()


func test_dawn_with_the_rift_open_cuts_it() -> void:
	# open on tick 30 for 10 s; its single creature spawns at once
	var sim := fsim(_cfg([_land(_rift(1, ["hybrid", 1], 0.0, 10.0)), _land()]))
	run_to(sim, 31)
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.OPEN)
	kill_real(sim)
	var ev := run(sim, 3)
	assert_int(of_type(ev, T.WAVE_CLEARED).size()).is_equal(1)
	var closed := of_type(ev, T.RIFT_CLOSED)
	assert_int(closed.size()).is_equal(1)
	assert_dict(closed[0].data).is_equal({"wave": 1, "cut": true})
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.NONE)
	assert_array(sim.state.rift_sites).is_empty()
	assert_array(sim.state.rift_lit).is_empty()
	assert_array(sim.state.rift_counts).is_empty()


# --- 20: no rift ----------------------------------------------------------------------------------

func test_wave_without_a_rift_draws_and_emits_nothing() -> void:
	var sim := fsim(_cfg([_land(), _land()]))
	var ev: Array[SimEvent] = []
	for _w in 2:
		ev.append_array(run(sim, 1))
		assert_array(sim.rift_preview()).is_empty()
		assert_int(sim.call_wave()).is_equal(OK)
		ev.append_array(run(sim, 2))
		assert_int(sim.debug_end_night()).is_equal(OK)
		ev.append_array(run(sim, 3))
	assert_array(_rift_events(ev)).is_empty()
	assert_bool(undrawn(sim, SimRng.Stream.RIFT)).is_true()
	assert_array(sim.state.rift_sites).is_empty()
	assert_array(sim.state.rift_lit).is_empty()
	assert_array(sim.state.rift_counts).is_empty()
	assert_int(sim.state.rift_phase).is_equal(SimEnums.RiftPhase.NONE)
	assert_array(sim.snapshot().rifts).is_empty()


# --- Q3 / S4: no site -----------------------------------------------------------------------------

func test_zero_site_wave_enters_on_the_default_route() -> void:
	# near 40: no west cell is that far, the band is empty
	var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 4], 1.0, 1.0, 40))]))
	var ev := run(sim, 1)
	var planned := of_type(ev, T.RIFT_PLANNED)
	assert_int(planned.size()).is_equal(1)
	assert_dict(planned[0].data).is_equal({"wave": 1, "cells": [], "wanted": 2})
	assert_bool(undrawn(sim, SimRng.Stream.RIFT)).is_true()
	var row := {"route": "land_1", "counts": {"hybrid": 4}, "lit": false}
	assert_array(sim.rift_preview()).is_equal([row])
	assert_bool(sim.rift_preview()[0].has("cell")).is_false()
	run_to(sim, 59)
	ev = run_to(sim, 95)
	var opened := of_type(ev, T.RIFT_OPENED)
	assert_int(opened.size()).is_equal(1)
	assert_int(opened[0].tick).is_equal(60)
	assert_dict(opened[0].data).is_equal({"wave": 1, "cells": [], "lit": [], "counts": [],
		"route_row": row})
	# the whole (unhalved) count enters at the land entry on the rift timeline: 60 + j * 30 / 4
	var rift_spawns: Array[SimEvent] = []
	for e in of_type(ev, T.SPAWNED):
		if e.tick >= 60:
			rift_spawns.append(e)
	assert_array(ticks_of(rift_spawns)).is_equal([60, 67, 75, 82])
	assert_array(ticks_of_type(ev, T.RIFT_CLOSED)).is_equal([90])
	var ids := ids_of(rift_spawns)
	for e in sim.state.enemies:
		if ids.has(e.id):
			assert_object(start_cell(sim, e)).is_equal(LAND)


# --- 22 (S2): snapshot ----------------------------------------------------------------------------

func test_snapshot_rift_fields_through_each_phase() -> void:
	# open on tick 60 for 30 ticks, closed on tick 90; wave 2 plain
	var sim := fsim(_cfg([_land(_rift(2, ["hybrid", 4])), _land()]))
	run(sim, 1)
	var s := sim.snapshot()
	assert_int(s.rift_phase).is_equal(SimEnums.RiftPhase.PLANNED)
	assert_float(s.rift_progress).is_equal(0.0)
	assert_array(s.rifts).is_equal(sim.rift_preview())
	assert_int(s.rifts.size()).is_equal(2)
	run_to(sim, 45)
	s = sim.snapshot()
	assert_int(s.rift_phase).is_equal(SimEnums.RiftPhase.FROZEN)
	assert_float(s.rift_progress).is_equal(0.0)
	assert_array(s.rifts).is_equal(sim.rift_preview())
	assert_int(s.rifts.size()).is_equal(2)
	run_to(sim, 60)
	s = sim.snapshot()
	assert_int(s.rift_phase).is_equal(SimEnums.RiftPhase.OPEN)
	assert_float(s.rift_progress).is_equal(0.0)
	run_to(sim, 75)  # 15 of 30 ticks
	s = sim.snapshot()
	assert_int(s.rift_phase).is_equal(SimEnums.RiftPhase.OPEN)
	assert_float(s.rift_progress).is_equal_approx(0.5, 1.0e-6)
	assert_array(s.rifts).is_equal(sim.rift_preview())
	run_to(sim, 91)
	s = sim.snapshot()
	assert_int(s.rift_phase).is_equal(SimEnums.RiftPhase.NONE)
	assert_float(s.rift_progress).is_equal(0.0)
	assert_array(s.rifts).is_empty()
