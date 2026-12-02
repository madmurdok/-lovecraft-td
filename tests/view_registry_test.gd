class_name ViewRegistryTest
extends GdUnitTestSuite
## LT-135: Game's view registry. The registered order of the real views is the order Game
## drives them in; the delivery tests register recording spies and read the order they were
## called in, so they pin the loops (Game._consume_events, _flush_ui, close_panels, advance)
## and the list tests pin _register_views.

var _vp: SubViewport
var _game: Game
var _log: Array[String] = []


## Records every hook a view can serve into the suite's log as "<name>:<hook>".
class Spy:
	extends RefCounted
	var label: String
	var log: Array[String]
	var last_delta := -1.0

	func _init(p_label: String, p_log: Array[String]) -> void:
		label = p_label
		log = p_log

	func on_event(_ev: SimEvent) -> void:
		log.append(label + ":event")

	func flush() -> void:
		log.append(label + ":flush")

	func close() -> void:
		log.append(label + ":close")

	func on_stepped() -> void:
		log.append(label + ":stepped")

	func tick(delta: float) -> void:
		last_delta = delta
		log.append(label + ":tick")


func before_test() -> void:
	_vp = GameFixture.make_viewport(self)
	_log = []


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start() -> void:
	_game = GameFixture.make_game(_vp, GoldenRuns.golden_config(), 7, PackedStringArray())
	await get_tree().process_frame
	_game.advance(0.0)


## Registers spies "A" then "B" for `roles` (after the real views) and empties the log.
func _spies(roles: int) -> Array:
	var a := Spy.new("A", _log)
	var b := Spy.new("B", _log)
	_game.register_view(a, roles)
	_game.register_view(b, roles)
	_log.clear()
	return [a, b]


func _tick_of(game: Game) -> int:
	return game.sim.state.tick


# ---- 1-3, 5-6: the registered lists --------------------------------------------------

## _register_views: event delivery order is the registration order.
func test_events_registered_in_the_documented_order() -> void:
	await _start()
	assert_array(_game.views(Game.ViewRole.EVENTS)).is_equal([_game.board, _game.sanity_fx,
		_game.relic_tokens, _game.hud, _game.picker, _game.tower_panel,
		_game.lighthouse_panel, _game.crew_panel, _game.monster_card, _game.barricade_panel])


## _register_views: the flush order.
func test_flush_registered_in_the_documented_order() -> void:
	await _start()
	assert_array(_game.views(Game.ViewRole.FLUSH)).is_equal([_game.hud, _game.picker,
		_game.tower_panel, _game.lighthouse_panel, _game.crew_panel, _game.barricade_panel])


## _register_views: the close order.
func test_close_registered_in_the_documented_order() -> void:
	await _start()
	assert_array(_game.views(Game.ViewRole.CLOSE)).is_equal([_game.picker, _game.tower_panel,
		_game.lighthouse_panel, _game.crew_panel, _game.monster_card, _game.barricade_panel])


## _register_views: stepped hook is hud, monster_card, barricade_panel; the tick hook is relic_tokens only.
func test_stepped_and_tick_registered_in_the_documented_order() -> void:
	await _start()
	assert_array(_game.views(Game.ViewRole.STEPPED)).is_equal([_game.hud, _game.monster_card,
		_game.barricade_panel])
	assert_array(_game.views(Game.ViewRole.TICK)).is_equal([_game.relic_tokens])


# ---- delivery follows the registered order -------------------------------------------

## _consume_events: every drained event reaches the views in registration order.
func test_events_are_delivered_in_registration_order() -> void:
	await _start()
	_spies(Game.ViewRole.EVENTS)
	_game.sim.emit_event(SimEvent.Type.GOLD_CHANGED, 0, {})
	_game.sim.emit_event(SimEvent.Type.GOLD_CHANGED, 0, {})
	_game.advance(0.0)
	assert_array(_log).is_equal(["A:event", "B:event", "A:event", "B:event"])


## _flush_ui: once per drain, in registration order.
func test_flush_runs_once_per_drain_in_registration_order() -> void:
	await _start()
	_spies(Game.ViewRole.FLUSH)
	_game.sim.emit_event(SimEvent.Type.GOLD_CHANGED, 0, {})
	_game.sim.emit_event(SimEvent.Type.GOLD_CHANGED, 0, {})
	_game.advance(0.0)
	assert_array(_log).is_equal(["A:flush", "B:flush"])


## close_panels: closes in registration order.
func test_close_panels_closes_in_registration_order() -> void:
	await _start()
	_spies(Game.ViewRole.CLOSE)
	_game.close_panels()
	assert_array(_log).is_equal(["A:close", "B:close"])


## _consume_events: an OUTCOME event closes the panels through close_panels.
func test_outcome_event_closes_the_panels() -> void:
	await _start()
	_spies(Game.ViewRole.CLOSE)
	_game.sim.emit_event(SimEvent.Type.OUTCOME, 0, {"result": "won"})
	_game.advance(0.0)
	assert_array(_log).is_equal(["A:close", "B:close"])


## advance: the stepped hook runs once, in registration order, on frames that stepped the
## sim and never on a frame that did not.
func test_stepped_hook_runs_only_on_stepped_frames() -> void:
	await _start()
	_spies(Game.ViewRole.STEPPED)
	_game.advance(0.0)  # a zero delta steps nothing
	assert_array(_log).is_empty()
	var stepped_frames := 0
	for i in 20:
		var before := _tick_of(_game)
		_log.clear()
		_game.advance(1.0 / 60.0)
		if _tick_of(_game) > before:
			stepped_frames += 1
			assert_array(_log).is_equal(["A:stepped", "B:stepped"])
		else:
			assert_array(_log).is_empty()
	assert_int(stepped_frames).is_greater(0)


## advance: the tick hook runs once per frame, stepped or not, with the frame's delta.
func test_tick_hook_runs_once_per_frame() -> void:
	await _start()
	var spies := _spies(Game.ViewRole.TICK)
	_game.advance(0.0)
	assert_array(_log).is_equal(["A:tick", "B:tick"])
	_log.clear()
	_game.advance(1.0 / 60.0)
	assert_array(_log).is_equal(["A:tick", "B:tick"])
	assert_float(spies[0].last_delta).is_equal(1.0 / 60.0)


# ---- 7-8: edges ----------------------------------------------------------------------

## close_panels before _ready: the panels are null and nothing is registered, so it is a no-op.
func test_close_panels_before_ready_is_a_no_op() -> void:
	var game := GameFixture.make_game(null, GoldenRuns.golden_config(), 7, PackedStringArray())
	assert_array(game.views(Game.ViewRole.CLOSE)).is_empty()
	game.close_panels()
	game.free()


## views(): a copy, so changing it leaves the registry as it was.
func test_views_returns_a_copy() -> void:
	await _start()
	var first := _game.views(Game.ViewRole.EVENTS)
	var size := first.size()
	assert_int(size).is_greater(0)
	first.clear()
	first.append(self)
	assert_int(_game.views(Game.ViewRole.EVENTS).size()).is_equal(size)
	assert_bool(_game.views(Game.ViewRole.EVENTS).has(self)).is_false()
