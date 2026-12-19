class_name ShippedRoomsTest
extends GdUnitTestSuite
## LT-256 (docs/design/LT-256-ship-rooms.md §1, §5, §7 behaviours 1-3, 5): res://data ships rooms.
## Expected numbers come from the design's price table, not from the code. The Game part is
## frame-driven (one await per start): run 5x.

const R := SimCommand.CommandResult
const SEED := 7
## §1: bought rooms and their prices (keepers_quarters is built in, cost 0).
const PRICES := {
	"boathouse": 20, "shooting_range": 30, "lamp_shed": 20, "sigil_room": 30, "shrine": 40,
	"powder_store": 40, "watch_gallery": 40, "library": 40, "ritual_chamber": 50,
	"gun_yard": 50, "tillinghast_lab": 50, "observatory": 60,
}

var _vp: SubViewport
var _game: Game


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _real() -> GameConfig:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _start() -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, _real(), SEED, PackedStringArray())
	await get_tree().process_frame
	GameFixture.sync(_game)


func _build(id: String) -> void:
	assert_int(_game.commands.build_room(id)).is_equal(R.OK)
	_game.advance(0.0)


func _tick(n: int) -> void:
	for i in n:
		_game.sim.step()
	_game.advance(0.0)


func _tower_cell() -> Vector2i:
	var m := _game.sim.state.map
	var band := m.band_cells()
	for c in m.grid.cells():
		if m.is_buildable(c) and not band.has(c):
			return c
	return Vector2i(-1, -1)


# --- 1. shipped config -----------------------------------------------------------------------

func test_shipped_config_has_rooms_300_gold_and_no_day_timer() -> void:
	var c := _real()
	assert_bool(c.rooms_on()).is_true()
	assert_int(c.economy.starting_gold).is_equal(300)
	assert_float(c.waves.build_phase_seconds).is_equal(0.0)


func test_shipped_room_prices_match_the_table_and_sum_to_470() -> void:
	var rooms := _real().rooms.rooms
	assert_int(rooms.size()).is_equal(PRICES.size() + 1)
	var sum := 0
	for id: String in PRICES:
		assert_bool(rooms.has(id)).override_failure_message("missing room " + id).is_true()
		assert_int((rooms[id] as RoomsConfig.Room).cost).override_failure_message(id).is_equal(
			PRICES[id])
		sum += (rooms[id] as RoomsConfig.Room).cost
	assert_int(sum).is_equal(470)


func test_shipped_keepers_quarters_is_built_in_and_free() -> void:
	var room: RoomsConfig.Room = _real().rooms.rooms["keepers_quarters"]
	assert_str(room.slot).is_equal(RoomsConfig.SLOT_BUILT_IN)
	assert_int(room.cost).is_equal(0)


func test_shipped_crew_has_the_initiates_row_without_a_post() -> void:
	var k: CrewConfig.CrewKind = _real().crew.crews["summoning_circle"]
	assert_bool(k.posts).is_false()
	assert_int(k.per_tower).is_equal(2)
	assert_int(k.hire).is_equal(30)


# --- 3. the pin in the shipped data ------------------------------------------------------------

func test_shipped_watch_gallery_is_pinned_top_and_nothing_else_is() -> void:
	var rooms := _real().rooms.rooms
	for id: String in rooms:
		var want := RoomsConfig.PIN_TOP if id == "watch_gallery" else ""
		assert_str((rooms[id] as RoomsConfig.Room).pin).override_failure_message(id).is_equal(want)


# --- 2. a Game on the shipped data -------------------------------------------------------------

func test_game_has_the_base_screen_and_a_day_without_countdown() -> void:
	await _start()
	assert_object(_game.base_screen).is_not_null()
	assert_int(_game.snapshot.gold).is_equal(300)
	assert_str(Hud.phase_text(_game.snapshot)).is_equal("Day 1")
	assert_str(_game.hud.phase_label.text).is_equal("Day 1")


func test_only_the_rifleman_is_buildable_on_day_one_and_the_boathouse_opens_the_harpooner() -> void:
	await _start()
	var cell := _tower_cell()
	assert_int(_game.sim.can_build("rifleman", cell)).is_equal(R.OK)
	assert_int(_game.sim.can_build("harpooner", cell)).is_equal(R.LOCKED)
	_build("boathouse")
	assert_int(_game.sim.state.gold).is_equal(280)
	assert_int(_game.sim.can_build("harpooner", cell)).is_equal(R.OK)


func test_light_the_lamp_has_no_luck_suffix_before_the_shrine_and_1_8_after() -> void:
	await _start()
	var button := _game.hud.call_wave_button
	assert_float(_game.sim.early_night_luck()).is_equal(1.0)
	assert_str(button.text).is_equal("Light the lamp")
	_build("sigil_room")
	_build("shrine")
	_tick(100)
	assert_float(_game.sim.early_night_luck()).is_equal(1.8)
	assert_str(button.text).is_equal("Light the lamp (luck %s)" % Hud.luck_text(1.8))
	assert_int(_game.commands.call_wave()).is_equal(R.OK)
	_game.sim.step()
	assert_float(_game.sim.state.night_luck).is_equal(1.8)


func test_light_the_lamp_with_no_shrine_starts_a_night_at_luck_1() -> void:
	await _start()
	assert_int(_game.commands.call_wave()).is_equal(R.OK)
	_game.sim.step()
	_game.advance(0.0)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.WAVE)
	assert_float(_game.sim.state.night_luck).is_equal(1.0)


func test_each_annex_side_of_the_shipped_map_has_a_free_cell_at_the_start() -> void:
	await _start()
	# the sea annex (Boathouse), the land annex (Shooting range) and the "any" annex (Lamp shed)
	for id in ["boathouse", "shooting_range", "lamp_shed"]:
		var cell: Variant = _game.sim.room_slot(id)
		assert_bool(cell is Vector2i and cell != Vector2i(-1, -1)).override_failure_message(
			id + " has no free band cell").is_true()
