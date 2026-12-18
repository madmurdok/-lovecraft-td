class_name NoDayTimerTest
extends ConfigTestBase
## LT-221 (docs/design/LT-211-base-building.md §6): the optional day timer and the night luck
## from the Shrine. Config = shipped data + crew.json + the full rooms fixture, with waves.json's
## build_phase_seconds edited per test. Expected values come from the spec and the fixture
## (shrine night_luck 1.8), not from the code.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
## LT-222: the shipped crew.json plus the Initiates row the fixture's Ritual chamber needs.
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"
const SEED := 7
const IDLE_TICKS := 10000

var director: WaveDirector


## `seconds` null = key absent; `with_rooms` false leaves rooms.json out; `rooms_fn` edits it.
func _load(seconds: Variant, with_rooms := true, rooms_fn := Callable()) -> ConfigLoadResult:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(
		CREW_FIXTURE if with_rooms else "res://data/crew.json"))
	if with_rooms:
		write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
		if rooms_fn.is_valid():
			edit(dir, "rooms.json", rooms_fn)
	edit(dir, "waves.json", func(d: Dictionary) -> void:
		if seconds == null:
			d.erase("build_phase_seconds")
		else:
			d["build_phase_seconds"] = seconds)
	return ConfigLoader.load_dir(dir)


func _sim(seconds: Variant, with_rooms := true, rooms_fn := Callable()) -> Simulation:
	var r := _load(seconds, with_rooms, rooms_fn)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var sim := Simulation.new(r.config, SEED)
	director = WaveDirector.new(r.config.waves)
	sim.set_spawner(director)
	sim.state.gold = 100000
	return sim


func _tick(sim: Simulation, n: int) -> void:
	for i in n:
		sim.step()


func _build_shrine(sim: Simulation) -> void:
	assert_int(sim.build_room("sigil_room")).is_equal(R.OK)
	assert_int(sim.build_room("shrine")).is_equal(R.OK)


# --- 1. config -------------------------------------------------------------------------------

func test_absent_build_phase_seconds_is_valid_and_zero() -> void:
	var r := _load(null)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_float(r.config.waves.build_phase_seconds).is_equal(0.0)


func test_zero_build_phase_seconds_is_valid() -> void:
	var r := _load(0)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_float(r.config.waves.build_phase_seconds).is_equal(0.0)


func test_negative_build_phase_seconds_is_rejected() -> void:
	assert_rejected(_load(-1), "waves.json", "build_phase_seconds")


# --- 2. no timer: the day lasts until call_wave ----------------------------------------------

func test_no_timer_stays_in_day_for_ten_thousand_ticks() -> void:
	var sim := _sim(null)
	_tick(sim, IDLE_TICKS)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.state.build_ticks_left).is_equal(0)
	assert_int(sim.state.wave_index).is_equal(0)
	assert_int(sim.can_call_wave()).is_equal(R.OK)


func test_zero_seconds_behaves_like_absent() -> void:
	var sim := _sim(0)
	_tick(sim, 500)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(sim.state.build_ticks_left).is_equal(0)


func test_no_timer_call_wave_after_a_long_day_starts_the_night() -> void:
	var sim := _sim(null)
	_tick(sim, 3000)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)
	assert_int(sim.state.wave_index).is_equal(1)


func test_timer_of_forty_seconds_still_ends_the_day() -> void:
	var sim := _sim(40)
	assert_int(sim.state.build_ticks_left).is_equal(SimTime.ticks(40.0))
	_tick(sim, SimTime.ticks(40.0) + 1)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)


# --- 3. a positive setting always keeps a timer ----------------------------------------------

func test_tiny_positive_setting_keeps_a_timer() -> void:
	assert_int(SimTime.ticks(0.01)).is_equal(0)  # premise: it rounds below one tick
	var sim := _sim(0.01)
	assert_bool(director.has_timer()).is_true()
	assert_int(sim.state.build_ticks_left).is_greater_equal(1)
	_tick(sim, 5)
	assert_int(sim.state.phase).is_equal(SimEnums.Phase.WAVE)


# --- 4. no timer: call_wave sets luck from the rooms -----------------------------------------

func test_no_timer_luck_is_one_without_a_luck_room() -> void:
	var sim := _sim(null)
	assert_float(sim.early_night_luck()).is_equal(1.0)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_float(sim.state.night_luck).is_equal(1.0)


func test_no_timer_luck_is_1_8_with_the_shrine() -> void:
	var sim := _sim(null)
	_build_shrine(sim)
	_tick(sim, 100)
	assert_float(sim.early_night_luck()).is_equal(1.8)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_float(sim.state.night_luck).is_equal(1.8)


func test_no_timer_luck_is_one_with_rooms_off() -> void:
	var sim := _sim(null, false)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_float(sim.state.night_luck).is_equal(1.0)


func test_no_timer_a_room_without_luck_does_not_lift_it() -> void:
	var sim := _sim(null)
	assert_int(sim.build_room("boathouse")).is_equal(R.OK)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_float(sim.state.night_luck).is_equal(1.0)


func test_no_timer_the_highest_luck_room_wins() -> void:
	# lamp_shed gets 2.5 (> shrine 1.8); then 1.3 (< shrine): the larger of the built ones counts.
	for pair: Array in [[2.5, 2.5], [1.3, 1.8]]:
		var luck: float = pair[0]
		var sim := _sim(null, true, func(d: Dictionary) -> void:
			d["rooms"]["lamp_shed"]["night_luck"] = luck)
		_build_shrine(sim)
		assert_int(sim.build_room("lamp_shed")).is_equal(R.OK)
		assert_int(sim.call_wave()).is_equal(R.OK)
		assert_float(sim.state.night_luck).is_equal_approx(pair[1], 1e-9)


# --- 5. a timer keeps the per-second formula --------------------------------------------------

func test_timer_luck_keeps_the_per_second_formula_even_with_the_shrine() -> void:
	var sim := _sim(40)
	_build_shrine(sim)
	_tick(sim, 60)  # 2 s gone of 40: 38 whole seconds left
	var left := SimTime.whole_seconds(sim.state.build_ticks_left)
	var expected := 1.0 + sim.config.economy.early_night_luck_per_second * left
	assert_float(sim.early_night_luck()).is_equal_approx(expected, 1e-9)
	assert_int(sim.call_wave()).is_equal(R.OK)
	assert_float(sim.state.night_luck).is_equal_approx(expected, 1e-9)
	assert_float(sim.state.night_luck).is_not_equal(1.8)


# --- 6. rooms.json night_luck below 1.0 --------------------------------------------------------

func test_room_night_luck_below_one_is_rejected() -> void:
	for bad: float in [0.9, 0.0, -1.0]:
		var r := _load(null, true, func(d: Dictionary) -> void:
			d["rooms"]["shrine"]["night_luck"] = bad)
		assert_rejected(r, "rooms.json", "rooms.shrine.night_luck")


func test_room_night_luck_of_exactly_one_is_accepted() -> void:
	var r := _load(null, true, func(d: Dictionary) -> void:
		d["rooms"]["shrine"]["night_luck"] = 1.0)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()


# --- 7. HUD -----------------------------------------------------------------------------------

func test_hud_day_text_has_no_countdown_without_a_timer() -> void:
	var sim := _sim(null)
	_tick(sim, 50)
	assert_str(Hud.phase_text(sim.snapshot())).is_equal("Day 1")


func test_hud_day_text_keeps_the_countdown_with_a_timer() -> void:
	var sim := _sim(40)
	_tick(sim, 60)
	assert_str(Hud.phase_text(sim.snapshot())).is_equal("Day 1 — night falls in 38 s")
