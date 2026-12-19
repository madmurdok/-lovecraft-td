class_name OpenDataTest
extends GdUnitTestSuite
## LT-256 (docs/design/LT-256-ship-rooms.md §3, §7 behaviour 6): the OpenData test profile is
## res://data without rooms, at the 0.32 start gold and day timer, and nothing else changed.

const OTHER_FILES := ["towers.json", "enemies.json", "sanity.json", "map.json"]


func _data(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file))


func test_open_profile_loads_with_rooms_off_1000_gold_and_a_40_second_day() -> void:
	var r := OpenData.config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_bool(r.config.rooms_on()).is_false()
	assert_object(r.config.rooms).is_null()
	assert_int(r.config.economy.starting_gold).is_equal(1000)
	assert_float(r.config.waves.build_phase_seconds).is_equal(40.0)


func test_open_profile_has_no_initiates_crew_row_but_the_other_crews() -> void:
	var c := OpenData.config().config
	assert_bool(c.crew.crews.has("summoning_circle")).is_false()
	for kind: String in (_data("crew.json")["crews"] as Dictionary):
		if kind != "summoning_circle":
			assert_bool(c.crew.crews.has(kind)).override_failure_message(kind).is_true()


func test_open_profile_keeps_every_other_shipped_file_equal_to_res_data() -> void:
	var roots := OpenData.roots()
	assert_bool(roots.has("rooms.json")).is_false()
	for f: String in OTHER_FILES:
		assert_bool(roots[f] == _data(f)).override_failure_message(f).is_true()


func test_open_profile_changes_only_the_patched_keys_of_economy_and_waves() -> void:
	var roots := OpenData.roots()
	var eco: Dictionary = roots["economy.json"].duplicate(true)
	var shipped_eco := _data("economy.json")
	eco["starting_gold"] = shipped_eco["starting_gold"]
	assert_bool(eco == shipped_eco).is_true()
	var waves: Dictionary = roots["waves.json"].duplicate(true)
	var shipped_waves := _data("waves.json")
	waves["build_phase_seconds"] = shipped_waves["build_phase_seconds"]
	assert_bool(waves == shipped_waves).is_true()
	# the shipped crew file minus the Initiates row
	var crew: Dictionary = roots["crew.json"].duplicate(true)
	(crew["crews"] as Dictionary)["summoning_circle"] = \
		(_data("crew.json")["crews"] as Dictionary)["summoning_circle"]
	assert_bool(crew == _data("crew.json")).is_true()


func test_open_profile_tower_costs_equal_the_shipped_ones() -> void:
	var open := OpenData.config().config
	var shipped := ConfigLoader.load_dir("res://data").config
	for id: String in shipped.towers:
		assert_int(open.towers[id].cost).override_failure_message(id).is_equal(
			shipped.towers[id].cost)
