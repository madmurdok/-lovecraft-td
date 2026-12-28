class_name RoomTextTest
extends ConfigTestBase
## LT-223 S9 (docs/design/LT-223-base-screen.md §2, §3.2-3.3, §8): the player-facing room texts,
## static functions on the room table of tests/fixtures/rooms_full.json. No nodes, no frames.

const R := SimCommand.CommandResult
const FIXTURE := "res://tests/fixtures/rooms_full.json"
## LT-222: the shipped crew.json plus the Initiates row the fixture's Ritual chamber needs.
const CREW_FIXTURE := "res://tests/fixtures/crew_rooms.json"

var _config: GameConfig


func before_test() -> void:
	var dir := make_dir()
	write_file(dir, "crew.json", FileAccess.get_file_as_string(CREW_FIXTURE))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(FIXTURE))
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config


func _room(id: String) -> RoomsConfig.Room:
	return _config.rooms.rooms[id]


func test_needs_names_the_first_missing_room() -> void:
	assert_str(RoomText.build_refusal(_config, _room("shrine"), R.ROOM_NEEDS, {}, 0)) \
		.is_equal("Needs: Sigil room")
	assert_str(RoomText.build_refusal(_config, _room("watch_gallery"), R.ROOM_NEEDS, {}, 0)) \
		.is_equal("Needs: Shooting range")
	# two needs: the one still missing is named, in file order
	var built := {"library": 1}
	assert_str(RoomText.build_refusal(_config, _room("tillinghast_lab"), R.ROOM_NEEDS, built, 0)) \
		.is_equal("Needs: Lamp shed")
	assert_str(RoomText.build_refusal(_config, _room("tillinghast_lab"), R.ROOM_NEEDS, {}, 0)) \
		.is_equal("Needs: Library")


func test_no_free_place_says_to_upgrade_the_beam_only_while_a_place_is_still_to_come() -> void:
	var gallery := _room("watch_gallery")
	assert_str(RoomText.build_refusal(_config, gallery, R.NO_FREE_SLOT, {}, 0)) \
		.is_equal("No free place: upgrade the beam")
	assert_str(RoomText.build_refusal(_config, gallery, R.NO_FREE_SLOT, {}, 1)) \
		.is_equal("No free place: upgrade the beam")
	var top := _config.economy.beam.levels.size() - 1
	assert_str(RoomText.build_refusal(_config, gallery, R.NO_FREE_SLOT, {}, top)) \
		.is_equal("No free place")


func test_no_free_place_for_a_sea_room_names_the_room_in_the_hut() -> void:
	# LT-290 §2.3: the one sea slot opens at L1, so no beam upgrade helps
	assert_str(RoomText.build_refusal(_config, _room("gun_yard"), R.NO_FREE_SLOT,
		{"boathouse": "hut"}, 0)).is_equal("Water hut taken: Boathouse")
	assert_str(RoomText.build_refusal(_config, _room("gun_yard"), R.NO_FREE_SLOT, {}, 0)) \
		.is_equal("No free place")


func test_gold_and_day_refusals() -> void:
	assert_str(RoomText.build_refusal(_config, _room("boathouse"), R.NOT_ENOUGH_GOLD, {}, 0)) \
		.is_equal("Not enough gold")
	assert_str(RoomText.build_refusal(_config, _room("boathouse"), R.NOT_BUILD_PHASE, {}, 0)) \
		.is_equal("By day only")


func test_sell_refusal_lists_the_users() -> void:
	assert_str(RoomText.sell_refusal(R.ROOM_IN_USE, PackedStringArray(["Harpooner", "Library"]))) \
		.is_equal("In use: Harpooner, Library")
	assert_str(RoomText.sell_refusal(R.ROOM_PERMANENT, PackedStringArray())) \
		.is_equal("Permanent after dawn")


func test_locked_tower_and_branch_say_which_room_opens_them() -> void:
	assert_str(RoomText.needs_for_target(_config, "tower:harpooner")).is_equal("Needs: Boathouse")
	assert_str(RoomText.needs_for_target(_config, "branch:rifleman.a")) \
		.is_equal("Needs: Watch gallery")
	assert_str(RoomText.needs_for_target(_config, "branch:rifleman.b")) \
		.is_equal("Needs: Shooting range")
	assert_str(RoomText.needs_for_target(_config, "tower:rifleman")).is_equal(
		"Needs: Keeper's quarters")  # built in, but it is the room that opens it
	assert_str(RoomText.needs_for_target(_config, "tower:no_such")).is_equal("")


func test_closed_places_name_the_beam_level_that_opens_them() -> void:
	# LT-290 scheme B: tower floor 4 at L1, floor 5 and the lean-to with L2, the cellars with L3
	assert_int(RoomText.opens_at(_config, "tower_4")).is_equal(1)
	assert_int(RoomText.opens_at(_config, "tower_5")).is_equal(2)
	assert_int(RoomText.opens_at(_config, "lean_attic")).is_equal(2)
	assert_int(RoomText.opens_at(_config, "under_3")).is_equal(3)
	assert_int(RoomText.opens_at(_config, "no_such_slot")).is_equal(0)
	assert_str(RoomText.build_refusal(_config, _room("library"), R.SLOT_CLOSED, {}, 0,
		"tower_6")).is_equal("Opens at beam L3")


func test_people_line_sums_the_beds_of_the_built_rooms_of_a_kind() -> void:
	assert_str(RoomText.people_line(_config, {}, "harpooner")).is_equal("no room: cannot hire")
	assert_str(RoomText.people_line(_config, {"boathouse": Vector2i(1, 1)}, "harpooner")) \
		.is_equal("beds 4, +1 at dawn")
