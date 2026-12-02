class_name FloodLayerTest
extends FloodTestBase
## LT-181 (LT-180 view; LT-179 §6; LT-18 §6.4): the board's FloodLayer. A layer of its own
## over an unparented Game (GameFixture, no window, no frames) draws through a SpyView that
## records fill_cell / outline_cell; the test drives the sim, the events (Board.on_event's
## role) and tick (Board.tick_effects' role) by hand, in the Game's frame order: steps,
## snapshot, events, tick. One suite case runs a real Board in a SubViewport.
## Fixture: FloodTestBase.straight_cfg: rise 60, peak 90, recede 120; 6 cells, bands 0,0,1,1,2,2.
##
## Behaviour (LT-180/S1 list) -> tests:
##   1  test_board_feeds_events_and_ticks_to_its_flood_layer (order: board_layers_test)
##   2  test_forecast_outline_by_day_only, test_no_forecast_for_a_day_before_a_dry_wave
##   3  test_forecast_follows_barricade_changes_live
##   4  test_water_amount_follows_phase_and_progress
##   5  test_water_reveals_cells_in_take_order_with_a_fractional_leading_edge
##   6  test_band_gradient_runs_deep_to_shallow, test_band_color_static
##   7  test_peak_pulse_lightens_and_decays_to_nothing
##   8  test_rising_resets_the_pulse, test_rising_resets_the_fade
##   9  test_cut_recede_fades_the_held_water, test_cut_after_debug_end_night_without_peak_fades
##   10 test_natural_recede_drops_the_water_without_a_fade,
##      test_cut_recede_with_nothing_held_draws_nothing
##   11 test_rising_without_peak_leaves_no_pulse, test_no_flood_draws_nothing
##   12 architecture_guard_test (G6b, run, not edited)


## Records the tiles the layer asks for instead of drawing them.
class SpyView:
	extends BoardView
	var fills: Array = []  ## [cell, color]
	var outlines: Array = []  ## [cell, color]

	func fill_cell(_ci: CanvasItem, cell: Vector2i, color: Color, _inset_px := 0.0) -> void:
		fills.append([cell, color])

	func outline_cell(_ci: CanvasItem, cell: Vector2i, color: Color, _width_px: float,
			_inset_px := 0.0) -> void:
		outlines.append([cell, color])

	func clear() -> void:
		fills.clear()
		outlines.clear()

	func fill_cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for f: Array in fills:
			out.append(f[0])
		return out

	func outline_cells() -> Array[Vector2i]:
		var out: Array[Vector2i] = []
		for f: Array in outlines:
			out.append(f[0])
		return out


const EPS := 1e-5

var _game: Game
var _board: Board
var _layer: FloodLayer
var _spy: SpyView
var _vp: SubViewport


func after_test() -> void:
	if is_instance_valid(_layer):
		_layer.free()
	if is_instance_valid(_board) and not _board.is_inside_tree():
		_board.free()
	if is_instance_valid(_vp):
		_vp.queue_free()
	elif is_instance_valid(_game):
		_game.free()
	_layer = null
	_board = null
	_game = null
	_vp = null


## A FloodLayer of its own on an unparented Game over `cfg`.
func _setup(cfg: GameConfig) -> void:
	_game = GameFixture.make_game(null, cfg, SEED, PackedStringArray())
	_board = Board.new()
	_board.game = _game
	_layer = FloodLayer.new()
	_layer.board = _board
	_spy = SpyView.new()
	_layer.view = _spy


func _sim() -> Simulation:
	return _game.sim


## Steps the Game's sim to `tick`, rebuilds the snapshot, returns the drained events.
func _step_to(tick: int) -> Array[SimEvent]:
	while _sim().state.tick < tick:
		_sim().step()
	_game.refresh_snapshot()
	return _sim().drain_events()


## Steps once, rebuilds the snapshot and hands every event to the layer (Board.on_event).
func _step_and_feed() -> Array[SimEvent]:
	_sim().step()
	_game.refresh_snapshot()
	var ev := _sim().drain_events()
	for e in ev:
		_layer.on_event(e)
	return ev


func _drawn() -> SpyView:
	_spy.clear()
	_layer._draw()
	return _spy


func _ev(type: SimEvent.Type, data: Dictionary) -> SimEvent:
	return SimEvent.new(type, _sim().state.tick, 0, data)


func _assert_color(got: Color, want: Color, what := "") -> void:
	for k in 4:
		assert_float(got[k]).override_failure_message("%s: %s != %s" % [what, got, want]) \
			.is_equal_approx(want[k], EPS)


func _band_colors() -> Array[Color]:
	var mid := FloodLayer.WATER_DEEP.lerp(FloodLayer.WATER_SHALLOW, 0.5)
	return [FloodLayer.WATER_DEEP, FloodLayer.WATER_DEEP, mid, mid, FloodLayer.WATER_SHALLOW, FloodLayer.WATER_SHALLOW]


# --- 2, 3: the forecast ------------------------------------------------------------------------

func test_forecast_outline_by_day_only() -> void:
	_setup(straight_cfg())
	_game.refresh_snapshot()
	assert_bool(_layer.forecast_shows()).is_true()
	var d := _drawn()
	assert_array(d.outline_cells()).is_equal(SIX)
	for o: Array in d.outlines:
		_assert_color(o[1], FloodLayer.FORECAST_COLOR, "outline")
	assert_array(d.fills).is_empty()
	_step_to(30)  # wave 1 started: PENDING, no outline, no water
	assert_bool(_layer.forecast_shows()).is_false()
	d = _drawn()
	assert_array(d.outlines).is_empty()
	assert_array(d.fills).is_empty()


func test_no_forecast_for_a_day_before_a_dry_wave() -> void:
	_setup(straight_cfg())
	_step_to(31)
	assert_int(_sim().debug_end_night()).is_equal(SimCommand.CommandResult.OK)
	_step_to(34)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.BUILD)
	assert_int(_game.snapshot.wave_index).is_equal(1)  # next: wave 2, no flood
	assert_bool(_layer.forecast_shows()).is_false()
	assert_array(_drawn().outlines).is_empty()


func test_forecast_follows_barricade_changes_live() -> void:
	_setup(fcfg(FORK, [wave(one_hybrid(), flood(8, 0))], BARR_ON_FLOOR_2))
	_game.refresh_snapshot()
	assert_array(_drawn().outline_cells()).is_equal(FORK_8_FREE)
	assert_int(_sim().build_barricade(Vector2i(2, 0))).is_equal(SimCommand.CommandResult.OK)
	_game.refresh_snapshot()
	assert_array(_drawn().outline_cells()).is_equal(FORK_8_FULL)
	assert_array(_drawn().outline_cells()).is_equal(_sim().flood_preview())
	var id := _sim().state.barricades[0].id
	assert_int(_sim().remove_barricade(id)).is_equal(SimCommand.CommandResult.OK)
	_game.refresh_snapshot()
	assert_array(_drawn().outline_cells()).is_equal(FORK_8_FREE)


# --- 4, 5, 6: the water --------------------------------------------------------------------------

func test_water_amount_follows_phase_and_progress() -> void:
	_setup(straight_cfg())
	var want := {30: 0.0, 60: 0.0, 75: 3.0, 90: 6.0, 105: 3.0, 120: 0.0}
	for tick: int in want:
		_step_to(tick)
		assert_float(_layer.water_shown()).override_failure_message("shown at %d" % tick) \
			.is_equal_approx(want[tick], EPS)
	assert_array(_drawn().fills).is_empty()  # NONE after the fall


func test_water_reveals_cells_in_take_order_with_a_fractional_leading_edge() -> void:
	_setup(straight_cfg())
	_step_to(67)  # rising 7 of 30 ticks: 1.4 cells
	assert_float(_layer.water_shown()).is_equal_approx(1.4, EPS)
	var d := _drawn()
	assert_array(d.fill_cells()).is_equal(cells_of([SIX[0], SIX[1]]))
	assert_float((d.fills[0][1] as Color).a).is_equal_approx(FloodLayer.WATER_DEEP.a, EPS)
	assert_float((d.fills[1][1] as Color).a).is_equal_approx(FloodLayer.WATER_DEEP.a * 0.4, EPS)
	_step_to(75)  # 3.0: a whole number, all opaque
	d = _drawn()
	assert_array(d.fill_cells()).is_equal(cells_of(SIX.slice(0, 3)))
	var colors := _band_colors()
	for i in 3:
		assert_float((d.fills[i][1] as Color).a).is_equal_approx(colors[i].a, EPS)


func test_band_gradient_runs_deep_to_shallow() -> void:
	_setup(straight_cfg())
	_step_to(90)  # peak: falling from 1.0, every cell whole
	var d := _drawn()
	assert_array(d.fill_cells()).is_equal(SIX)
	var colors := _band_colors()
	for i in 6:
		_assert_color(d.fills[i][1], colors[i], "cell %d" % i)


func test_band_color_static() -> void:
	_assert_color(FloodLayer.band_color(0, 3), FloodLayer.WATER_DEEP)
	_assert_color(FloodLayer.band_color(2, 3), FloodLayer.WATER_SHALLOW)
	_assert_color(FloodLayer.band_color(1, 3), FloodLayer.WATER_DEEP.lerp(FloodLayer.WATER_SHALLOW, 0.5))
	_assert_color(FloodLayer.band_color(1, 5), FloodLayer.WATER_DEEP.lerp(FloodLayer.WATER_SHALLOW, 0.25))
	_assert_color(FloodLayer.band_color(0, 1), FloodLayer.WATER_DEEP)
	_assert_color(FloodLayer.band_color(0, 0), FloodLayer.WATER_DEEP)


# --- 7, 8, 11: the pulse -------------------------------------------------------------------------

func test_peak_pulse_lightens_and_decays_to_nothing() -> void:
	_setup(straight_cfg())
	_step_to(90)
	_layer.on_event(_ev(T.FLOOD_PEAK, {"wave": 1, "deep_ones": 5}))
	_assert_color(_drawn().fills[0][1], FloodLayer.WATER_DEEP.lightened(FloodLayer.PEAK_LIGHTEN), "start")
	_layer.tick(FloodLayer.PEAK_PULSE_S / 2.0)
	_assert_color(_drawn().fills[0][1], FloodLayer.WATER_DEEP.lightened(FloodLayer.PEAK_LIGHTEN / 2.0), "half")
	_layer.tick(FloodLayer.PEAK_PULSE_S)
	_assert_color(_drawn().fills[0][1], FloodLayer.WATER_DEEP, "end")


func test_rising_resets_the_pulse() -> void:
	_setup(straight_cfg())
	_step_to(90)
	_layer.on_event(_ev(T.FLOOD_PEAK, {"wave": 1, "deep_ones": 5}))
	_layer.on_event(_ev(T.FLOOD_RISING, {"wave": 1, "cells": SIX, "rise_ticks": 30}))
	_assert_color(_drawn().fills[0][1], FloodLayer.WATER_DEEP)


func test_rising_without_peak_leaves_no_pulse() -> void:
	_setup(straight_cfg())
	_step_to(75)  # rising, 3.0 cells; no PEAK yet
	_layer.on_event(_ev(T.FLOOD_RISING, {"wave": 1, "cells": SIX, "rise_ticks": 30}))
	_layer.tick(0.016)
	var d := _drawn()
	assert_int(d.fills.size()).is_equal(3)
	_assert_color(d.fills[0][1], FloodLayer.WATER_DEEP)


# --- 9, 10: the recede -----------------------------------------------------------------------------

## Holds the water of tick 105 (falling, 3.0 cells), then kills every real enemy and steps
## once: the wave clears, the dawn cuts the flood. Returns that step's events.
func _cut_at_105() -> Array[SimEvent]:
	_step_to(105)
	assert_float(_layer.water_shown()).is_equal_approx(3.0, EPS)
	_layer.tick(0.0)
	kill_real(_sim())
	var ev := _step_and_feed()
	var rec := of_type(ev, T.FLOOD_RECEDED)
	assert_int(rec.size()).is_equal(1)
	assert_bool(rec[0].data["cut"]).is_true()
	assert_float(_layer.water_shown()).is_equal(0.0)  # the snapshot's flood is gone
	return ev


func test_cut_recede_fades_the_held_water() -> void:
	_setup(straight_cfg())
	_cut_at_105()
	var colors := _band_colors()
	var d := _drawn()
	assert_array(d.fill_cells()).is_equal(cells_of(SIX.slice(0, 3)))
	for i in 3:
		assert_float((d.fills[i][1] as Color).a).is_equal_approx(colors[i].a, EPS)
	_layer.tick(FloodLayer.CUT_FADE_S / 2.0)
	d = _drawn()
	assert_int(d.fills.size()).is_equal(3)
	for i in 3:
		assert_float((d.fills[i][1] as Color).a).is_equal_approx(colors[i].a * 0.5, EPS)
	_layer.tick(FloodLayer.CUT_FADE_S)
	assert_array(_drawn().fills).is_empty()
	_layer.tick(0.016)
	assert_array(_drawn().fills).is_empty()  # the hold is dropped


func test_rising_resets_the_fade() -> void:
	_setup(straight_cfg())
	_cut_at_105()
	assert_int(_drawn().fills.size()).is_equal(3)
	_layer.on_event(_ev(T.FLOOD_RISING, {"wave": 2, "cells": SIX, "rise_ticks": 30}))
	assert_array(_drawn().fills).is_empty()


func test_cut_after_debug_end_night_without_peak_fades() -> void:
	_setup(straight_cfg())
	_step_to(75)  # rising, 3.0 cells
	_layer.tick(0.0)
	assert_int(_sim().debug_end_night()).is_equal(SimCommand.CommandResult.OK)
	var ev := _step_and_feed()
	assert_int(of_type(ev, T.FLOOD_PEAK).size()).is_equal(0)
	assert_int(of_type(ev, T.FLOOD_RECEDED).size()).is_equal(1)
	var d := _drawn()
	assert_array(d.fill_cells()).is_equal(cells_of(SIX.slice(0, 3)))
	assert_float((d.fills[0][1] as Color).a).is_equal_approx(FloodLayer.WATER_DEEP.a, EPS)


func test_natural_recede_drops_the_water_without_a_fade() -> void:
	_setup(straight_cfg())
	_step_to(119)  # falling, 1 tick left: 0.2 cells
	assert_float(_layer.water_shown()).is_equal_approx(0.2, EPS)
	_layer.tick(0.0)
	assert_int(_drawn().fills.size()).is_equal(1)
	var ev := _step_and_feed()
	var rec := of_type(ev, T.FLOOD_RECEDED)
	assert_int(rec.size()).is_equal(1)
	assert_bool(rec[0].data["cut"]).is_false()
	assert_array(_drawn().fills).is_empty()
	_layer.tick(0.016)
	assert_array(_drawn().fills).is_empty()


func test_cut_recede_with_nothing_held_draws_nothing() -> void:
	_setup(straight_cfg())
	_step_to(30)
	_layer.on_event(_ev(T.FLOOD_RECEDED, {"wave": 1, "cut": true}))
	assert_array(_drawn().fills).is_empty()
	_layer.tick(0.016)
	assert_array(_drawn().fills).is_empty()


func test_no_flood_draws_nothing() -> void:
	_setup(real_config())
	_game.refresh_snapshot()
	var d := _drawn()
	assert_array(d.fills).is_empty()
	assert_array(d.outlines).is_empty()
	assert_int(_sim().call_wave()).is_equal(SimCommand.CommandResult.OK)
	for i in 4:
		_step_to(_sim().state.tick + 30)
		_layer.tick(0.5)
		d = _drawn()
		assert_array(d.fills).is_empty()
		assert_array(d.outlines).is_empty()


# --- 1: the board -----------------------------------------------------------------------------------

func test_board_feeds_events_and_ticks_to_its_flood_layer() -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, straight_cfg(), SEED, PackedStringArray())
	for i in 3:
		await get_tree().process_frame
	var board := _game.board
	var layer := board.flood_layer
	_spy = SpyView.new()
	layer.view = _spy
	_step_to(90)  # falling from 1.0: all six cells
	board.on_event(_ev(T.FLOOD_PEAK, {"wave": 1, "deep_ones": 5}))
	_spy.clear()
	layer._draw()
	_assert_color(_spy.fills[0][1], FloodLayer.WATER_DEEP.lightened(FloodLayer.PEAK_LIGHTEN), "fed")
	board.tick_effects(FloodLayer.PEAK_PULSE_S)
	_spy.clear()
	layer._draw()
	_assert_color(_spy.fills[0][1], FloodLayer.WATER_DEEP, "ticked")
