class_name RisingSeaTest
extends FloodTestBase
## LT-237 (docs/design/LT-210-spit-map.md §4.3-§4.4): the rising-sea look. Written from the
## spec and the LT-237 behaviour list on v3_flood (27 x 9 hex; the level-2 flood is the lane
## grid (18..24, 4): the shoal (22..24, 4) at ground level 0, the lane (18..21, 4) at level 1,
## ground = level x STEP, strict "below" the water height; hand-derived in flood_level_test).
## Level 2 water height at progress p is p x 2 x STEP = p x 0.16: below 0.08 (p < 0.5) only the
## shoal is wet, above it the whole lane.
##
## Behaviours -> tests:
##   1  test_wet_cells_keeps_cells_strictly_below_the_height
##   2  test_sheet_covers_wet_cells_plus_sea_and_sits_at_the_height
##   3  test_sheet_rebuilds_only_on_crossing_a_level
##   4  test_sheet_tint_is_ambient_times_tint
##   5  test_water_height_is_progress_times_level_times_step
##   6  test_day_tide_line_is_the_forecast_at_full_height, test_no_flood_hides_the_sheet,
##      test_rising_water_covers_only_the_cells_below_the_height,
##      test_peak_water_is_exactly_the_forecast, test_peak_pulse_tints_the_sheet,
##      test_cut_recede_holds_the_height_and_fades_the_sheet, test_volume_flood_hides_the_sheet
##   7  test_level_flood_draws_no_2d_fill_with_a_sheet, test_volume_flood_keeps_the_2d_fill
##   8  test_game_wires_the_flood_layer_to_the_board_sheet
##   9  test_sea_text, test_hud_sea_label_follows_the_flood

const V3_FLOOD := "res://tests/fixtures/maps/v3_flood"
const FLOOD_L2: Array[Vector2i] = [Vector2i(18, 4), Vector2i(19, 4),
	Vector2i(20, 4), Vector2i(21, 4), Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const SHOAL: Array[Vector2i] = [Vector2i(22, 4), Vector2i(23, 4), Vector2i(24, 4)]
const STEP := TerraceBuilder.STEP
const EPS := 1e-5

var _game: Game
var _board: Board
var _layer: FloodLayer
var _water: WaterSurface
var _spy: FloodLayerTest.SpyView
var _vp: SubViewport
var _map_cache: MapDef


func after_test() -> void:
	for n: Node in [_layer, _water, _board]:
		if is_instance_valid(n):
			n.free()
	if is_instance_valid(_vp):
		_vp.queue_free()
	elif is_instance_valid(_game):
		_game.free()
	_layer = null
	_board = null
	_water = null
	_game = null
	_vp = null
	_map_cache = null


func _map() -> MapDef:
	if _map_cache == null:
		var errors: Array[String] = []
		var root: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string(V3_FLOOD.path_join(MAP)))
		_map_cache = MapDef.parse_root(root, errors)
		assert_array(errors).override_failure_message("fixture rejected: %s" % str(errors)) \
			.is_empty()
	return _map_cache


func _assert_set(got: Array[Vector2i], want: Array[Vector2i], what: String) -> void:
	assert_array(got).override_failure_message("%s: got %s" % [what, str(got)]) \
		.contains_exactly_in_any_order(want)


## The config of flood_level_test: v3_flood, wave 1 a level `level` flood (rise 1 s, fall 1 s).
func _level_cfg(level: int) -> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		write_file(dir, MAP, FileAccess.get_file_as_string(V3_FLOOD.path_join(MAP)))
		edit(dir, ECON, func(root: Dictionary) -> void: root["lighthouse"]["hp"] = 100000)
		dark_beam(dir)
		write_file(dir, "barricades.json", JSON.stringify({"enabled": true, "floor_cells": 6}))
		var block := {"level": level, "deep_ones": 0, "at_s": 0.0, "rise_s": 1.0, "fall_s": 1.0}
		var w1 := {"groups": one_hybrid(), "side": "sea", "flood": block}
		write_file(dir, "waves.json", JSON.stringify({"build_phase_seconds": 1.0,
			"waves": [w1, {"groups": one_hybrid(), "side": "sea"}]}, "  ")))
	assert_bool(r.ok).override_failure_message("config rejected:\n%s" % "\n".join(r.errors)) \
		.is_true()
	return r.config


## A FloodLayer of its own on an unparented Game over `cfg`, driving `_water` when `with_sheet`.
func _setup(cfg: GameConfig, with_sheet := true) -> void:
	_game = GameFixture.make_game(null, cfg, SEED, PackedStringArray())
	_board = Board.new()
	_board.game = _game
	_layer = FloodLayer.new()
	_layer.board = _board
	_spy = FloodLayerTest.SpyView.new()
	_layer.view = _spy
	_water = WaterSurface.new()
	if with_sheet:
		_layer.water = _water
	_game.refresh_snapshot()
	_layer.tick(0.0)


func _sim() -> Simulation:
	return _game.sim


func _feed_step() -> Array[SimEvent]:
	_sim().step()
	_game.refresh_snapshot()
	var ev := _sim().drain_events()
	for e in ev:
		_layer.on_event(e)
	_layer.tick(0.0)
	return ev


## Steps (and feeds the layer) until `pred` holds; fails after 400 steps.
func _step_until(pred: Callable) -> void:
	for _i in 400:
		if pred.call():
			return
		_feed_step()
	assert_bool(pred.call()).override_failure_message("never reached the state").is_true()


func _snap() -> SimSnapshot:
	return _game.snapshot


## The sheet's cells that are not open sea.
func _land_cells() -> Array[Vector2i]:
	var sea := WaterSurface.sea_cells(_map())
	var out: Array[Vector2i] = []
	for c in _water.cells_shown:
		if not sea.has(c):
			out.append(c)
	return out


func _start_night() -> void:
	assert_int(_sim().call_wave()).is_equal(SimCommand.CommandResult.OK)


# --- 1-5: WaterSurface and the height --------------------------------------------------------

func test_wet_cells_keeps_cells_strictly_below_the_height() -> void:
	var m := _map()
	# order kept: lane cell (level 1, 0.08) before the shoal (level 0, 0)
	var cells: Array[Vector2i] = [Vector2i(20, 4), Vector2i(22, 4), Vector2i(19, 4)]
	assert_array(WaterSurface.wet_cells(m, cells, 0.0)).is_empty()
	assert_array(WaterSurface.wet_cells(m, cells, 0.5 * STEP)).is_equal([Vector2i(22, 4)] as Array)
	# a level-1 passage is out at exactly 1 x STEP, in just above it
	assert_array(WaterSurface.wet_cells(m, cells, STEP)).is_equal([Vector2i(22, 4)] as Array)
	assert_array(WaterSurface.wet_cells(m, cells, STEP + 0.001)).is_equal(cells as Array)


func test_sheet_covers_wet_cells_plus_sea_and_sits_at_the_height() -> void:
	var m := _map()
	_water = WaterSurface.new()
	var sea := WaterSurface.sea_cells(m)
	assert_bool(sea.is_empty()).is_false()
	var cols := PackedColorArray([Color.RED])
	_water.show_sheet(m, FLOOD_L2, cols, 0.5 * STEP, true)
	assert_bool(_water.visible).is_true()
	_assert_set(_water.cells_shown, SHOAL + sea, "half a step: shoal + sea")
	assert_float(_water.position.y).is_equal_approx(0.5 * STEP + WaterSurface.LIFT, EPS)
	_water.show_sheet(m, FLOOD_L2, cols, 2.0 * STEP, true)
	_assert_set(_water.cells_shown, FLOOD_L2 + sea, "two steps: the lane + sea")
	_water.show_sheet(m, FLOOD_L2, cols, 2.0 * STEP, false)  # no sea: the tide line
	_assert_set(_water.cells_shown, FLOOD_L2, "no sea")
	assert_float(_water.position.y).is_equal_approx(2.0 * STEP + WaterSurface.LIFT, EPS)
	# nothing under the water: hidden
	_water.show_sheet(m, FLOOD_L2, cols, 0.0, false)
	assert_array(_water.cells_shown).is_empty()
	assert_bool(_water.visible).is_false()
	_water.show_sheet(m, FLOOD_L2, cols, 2.0 * STEP, false)
	assert_bool(_water.visible).is_true()
	_water.hide_sheet()
	assert_bool(_water.visible).is_false()


func test_sheet_rebuilds_only_on_crossing_a_level() -> void:
	var m := _map()
	_water = WaterSurface.new()
	var cols := PackedColorArray([Color.RED])
	# one rise of level 2 over 100 frames: grounds under the water go 0 -> {0} -> {0, 1 step}
	for i in 100:
		var h := (i + 1) / 100.0 * 2.0 * STEP
		_water.show_sheet(m, FLOOD_L2, cols, h, true)
	assert_int(_water.rebuilds).is_less_equal(3)  # level + 1
	assert_int(_water.rebuilds).is_greater_equal(2)
	assert_int(_water.mesh.get_surface_count()).is_equal(1)  # one draw call
	# the same height again rebuilds nothing
	var n := _water.rebuilds
	_water.show_sheet(m, FLOOD_L2, cols, 2.0 * STEP, true)
	assert_int(_water.rebuilds).is_equal(n)


func test_sheet_tint_is_ambient_times_tint() -> void:
	var m := _map()
	_water = WaterSurface.new()
	_water.show_sheet(m, FLOOD_L2, PackedColorArray([Color.WHITE]), 2.0 * STEP, false,
		Color(1.2, 1.0, 0.8, 0.5))
	var c := _water.material.albedo_color
	assert_float(c.r).is_equal_approx(1.2, EPS)
	assert_float(c.a).is_equal_approx(0.5, EPS)
	_water.ambient = Color(0.5, 0.25, 1.0)  # setting it re-applies the tint
	c = _water.material.albedo_color
	assert_float(c.r).is_equal_approx(0.6, EPS)
	assert_float(c.g).is_equal_approx(0.25, EPS)
	assert_float(c.b).is_equal_approx(0.8, EPS)
	assert_float(c.a).is_equal_approx(0.5, EPS)  # alpha is not darkened


func test_water_height_is_progress_times_level_times_step() -> void:
	assert_float(FloodLayer.water_height(2, 0.5)).is_equal_approx(STEP, EPS)
	assert_float(FloodLayer.water_height(3, 1.0)).is_equal_approx(3.0 * STEP, EPS)
	assert_float(FloodLayer.water_height(2, 0.0)).is_equal(0.0)
	assert_float(FloodLayer.water_height(2, 1.7)).is_equal_approx(2.0 * STEP, EPS)  # clamped
	assert_float(FloodLayer.water_height(2, -1.0)).is_equal(0.0)


# --- 6: FloodLayer drives the sheet --------------------------------------------------------------

func test_day_tide_line_is_the_forecast_at_full_height() -> void:
	_setup(_level_cfg(2))
	assert_int(_snap().flood_level).is_equal(2)
	assert_bool(_water.visible).is_true()
	_assert_set(_snap().flood_forecast.duplicate(), FLOOD_L2, "sim forecast")
	# the sheet covers exactly the forecast, no sea cells (the tide line)
	_assert_set(_water.cells_shown, FLOOD_L2, "tide line")
	assert_float(_water.position.y).is_equal_approx(2.0 * STEP + WaterSurface.LIFT, EPS)
	# TIDE_COLOR is the vertex colour of every vertex of the one surface
	var cols: PackedColorArray = _water.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	assert_bool(cols.is_empty()).is_false()
	var want := FloodLayer.TIDE_COLOR
	var bad := 0
	for col in cols:  # vertex colours are stored as 8-bit channels
		for k in 4:
			if absf(col[k] - want[k]) > 0.01:
				bad += 1
	assert_int(bad).is_equal(0)
	# a barricade on a lane cell changes the forecast; the line follows it
	assert_int(_sim().build_barricade(Vector2i(21, 4))).is_equal(SimCommand.CommandResult.OK)
	_game.refresh_snapshot()
	_layer.tick(0.0)
	_assert_set(_water.cells_shown, SHOAL, "tide line behind a dam")


func test_no_flood_hides_the_sheet() -> void:
	_setup(real_config())
	_water.show_sheet(_map(), FLOOD_L2, PackedColorArray([Color.RED]), 2.0 * STEP, false)
	assert_bool(_water.visible).is_true()
	assert_int(_snap().flood_level).is_equal(0)
	_layer.tick(0.0)
	assert_bool(_water.visible).is_false()


func test_volume_flood_hides_the_sheet() -> void:
	_setup(straight_cfg())
	assert_int(_snap().flood_level).is_equal(0)
	assert_bool(_layer.forecast_shows()).is_true()  # a forecast, but a volume flood: no tide line
	assert_bool(_water.visible).is_false()
	_step_until(func() -> bool: return _layer.water_shown() > 0.0)
	assert_bool(_water.visible).is_false()


func test_rising_water_covers_only_the_cells_below_the_height() -> void:
	_setup(_level_cfg(2))
	_start_night()
	_step_until(func() -> bool:
		return _snap().flood_phase == SimEnums.FloodPhase.RISING and _snap().flood_progress > 0.0)
	var p := _snap().flood_progress
	assert_float(p).is_less(0.5)
	assert_bool(_water.visible).is_true()
	assert_float(_water.position.y).is_equal_approx(2.0 * STEP * p + WaterSurface.LIFT, EPS)
	# below the lane's first step (0.08): only the shoal is wet, plus the open sea
	_assert_set(_land_cells(), SHOAL, "early rise")
	assert_bool(_water.cells_shown.size() > SHOAL.size()).is_true()  # the sea is in it
	_step_until(func() -> bool: return _snap().flood_progress > 0.55)
	_assert_set(_land_cells(), FLOOD_L2, "past one step")


func test_peak_water_is_exactly_the_forecast() -> void:
	_setup(_level_cfg(2))
	var forecast: Array[Vector2i] = []
	forecast.assign(_snap().flood_forecast)
	_start_night()
	_step_until(func() -> bool: return _snap().flood_progress >= 1.0)
	_assert_set(_land_cells(), forecast, "peak vs forecast")
	_assert_set(_land_cells(), FLOOD_L2, "peak vs hand list")
	assert_float(_water.position.y).is_equal_approx(2.0 * STEP + WaterSurface.LIFT, EPS)
	var sea := WaterSurface.sea_cells(_map())
	assert_int(_water.cells_shown.size()).is_equal(FLOOD_L2.size() + sea.size())  # + the sea
	assert_float(_water.material.albedo_color.a).is_equal_approx(1.0, EPS)  # opaque tint: no cut fade


func test_peak_pulse_tints_the_sheet() -> void:
	_setup(_level_cfg(2))
	_start_night()
	_step_until(func() -> bool: return _snap().flood_progress >= 1.0)
	_layer.on_event(SimEvent.new(T.FLOOD_PEAK, _sim().state.tick, 0, {"wave": 1}))
	_layer.tick(0.0)
	assert_float(_water.material.albedo_color.r).is_equal_approx(1.0 + FloodLayer.PEAK_LIGHTEN, EPS)
	_layer.tick(FloodLayer.PEAK_PULSE_S / 2.0)
	assert_float(_water.material.albedo_color.r) \
		.is_equal_approx(1.0 + FloodLayer.PEAK_LIGHTEN / 2.0, EPS)
	_layer.tick(FloodLayer.PEAK_PULSE_S)
	assert_float(_water.material.albedo_color.r).is_equal_approx(1.0, EPS)


func test_cut_recede_holds_the_height_and_fades_the_sheet() -> void:
	_setup(_level_cfg(2))
	_start_night()
	_step_until(func() -> bool:
		return _snap().flood_phase == SimEnums.FloodPhase.FALLING and _snap().flood_progress < 0.8)
	var held_y := _water.position.y
	var held := _land_cells()
	var cut := false
	for _i in 20:
		kill_real(_sim())
		var ev := _feed_step()
		var rec := of_type(ev, T.FLOOD_RECEDED)
		if not rec.is_empty():
			cut = rec[0].data["cut"]
			break
	assert_bool(cut).override_failure_message("the flood was not cut").is_true()
	assert_float(_layer.water_shown()).is_equal(0.0)  # the sim's water is gone
	# the sheet stays near the held height and cells, at a fading alpha, then hides
	assert_bool(_water.visible).is_true()
	assert_float(_water.position.y).is_less_equal(held_y + EPS)
	assert_float(_water.position.y).is_greater(WaterSurface.LIFT + EPS)
	assert_float(_water.material.albedo_color.a).is_equal_approx(1.0, 0.05)
	assert_bool(held.size() >= SHOAL.size()).is_true()
	_layer.tick(FloodLayer.CUT_FADE_S / 2.0)
	assert_bool(_water.visible).is_true()
	assert_float(_water.material.albedo_color.a).is_equal_approx(0.5, 0.05)
	_layer.tick(FloodLayer.CUT_FADE_S)
	assert_bool(_water.visible).is_false()


# --- 7: the 2D fill --------------------------------------------------------------------------------

func test_level_flood_draws_no_2d_fill_with_a_sheet() -> void:
	_setup(_level_cfg(2))
	_start_night()
	_step_until(func() -> bool: return _snap().flood_progress > 0.3)
	_spy.clear()
	_layer._draw()
	assert_array(_spy.fills).is_empty()
	assert_array(_spy.outlines).is_empty()  # no forecast outline at night either
	# the same flood with no sheet keeps the 2D fill
	_layer.water = null
	_spy.clear()
	_layer._draw()
	assert_bool(_spy.fills.is_empty()).is_false()


func test_volume_flood_keeps_the_2d_fill() -> void:
	_setup(straight_cfg())  # v2 map, volume flood; the sheet is set but must stay unused
	_spy.clear()
	_layer._draw()
	assert_array(_spy.outline_cells()).is_equal(FloodTestBase.SIX)  # day: forecast outline
	_step_until(func() -> bool: return _snap().flood_phase == SimEnums.FloodPhase.RISING)
	_step_until(func() -> bool: return _layer.water_shown() >= 1.0)
	_spy.clear()
	_layer._draw()
	assert_bool(_spy.fills.is_empty()).is_false()
	assert_bool(_water.visible).is_false()


# --- 8, 9: the wiring and the HUD ----------------------------------------------------------------

func test_game_wires_the_flood_layer_to_the_board_sheet() -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, real_config(), SEED, PackedStringArray())
	await get_tree().process_frame
	assert_object(_game.board_3d.water).is_not_null()
	assert_bool(_game.board_3d.water is WaterSurface).is_true()
	assert_object(_game.board.flood_layer.water).is_same(_game.board_3d.water)


func test_sea_text() -> void:
	assert_str(Hud.sea_text(0)).is_equal("")
	assert_str(Hud.sea_text(1)).is_equal("Flood: the sea rises 1 step")
	assert_str(Hud.sea_text(2)).is_equal("Flood: the sea rises 2 steps")
	assert_str(Hud.sea_text(3)).is_equal("Flood: the sea rises 3 steps")


func test_hud_sea_label_follows_the_flood() -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, _level_cfg(2), SEED, PackedStringArray())
	await get_tree().process_frame
	var hud := _game.hud
	hud.refresh()
	assert_bool(hud.sea_label.visible).is_true()  # day: the next wave's flood
	assert_str(hud.sea_label.text).is_equal("Flood: the sea rises 2 steps")
	assert_bool(hud.sea_label.get_parent() == hud).is_true()  # not in the bar
	# no flood: hidden
	_game.free()
	_game = GameFixture.make_game(_vp, _volume_cfg(), SEED, PackedStringArray())
	await get_tree().process_frame
	_game.hud.refresh()
	assert_bool(_game.hud.sea_label.visible).is_false()
	assert_str(_game.hud.sea_label.text).is_equal("")


func _volume_cfg() -> GameConfig:
	return straight_cfg()
