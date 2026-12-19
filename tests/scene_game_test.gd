class_name SceneGameTest
extends GdUnitTestSuite
## LT-7 scene tests: real mouse events pushed into a 1200x675 SubViewport (the headless
## root is 64x64 and drops GUI clicks) drive the Game scene; assertions read sim state.

const RIFLE := "rifleman"

var _vp: SubViewport
var _game: Game
var _main: Node
var _config: GameConfig


func before_test() -> void:
	var r := OpenData.config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	_vp = GameFixture.make_viewport(self)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	_main = null


## A Game that only advances through advance(): its own _process is switched off.
func _start_game() -> void:
	_game = GameFixture.make_game(_vp, _config, 7)
	await get_tree().process_frame


func _click(pos: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		_vp.push_input(ev)
	await get_tree().process_frame


func _click_control(c: Control) -> void:
	await _click(c.get_global_rect().get_center())


func _click_cell(cell: Vector2i) -> void:
	await _click(_game.board.view.cell_to_screen(_game.sim.state.map.grid.centre(cell)))


func _buildable_cell() -> Vector2i:
	var m := _game.sim.state.map
	for c in m.grid.cells():
		if m.is_buildable(c):
			return c
	return Vector2i(-1, -1)


## LT-184: a water cell of the map (the shipped hex map has its water on the right edge)
## whose centre is on screen, left of the overlay, and picks back to that cell.
func _water_cell() -> Vector2i:
	var m := _game.sim.state.map
	var v := _game.board.view
	var area := BoardView.play_rect()
	area.end.x = SidePanel.panel_rect().position.x
	for c in m.grid.cells():
		var p := v.cell_to_screen(m.grid.centre(c))
		if m.kind_at(c) == MapDef.Kind.WATER and area.grow(-8.0).has_point(p) \
				and v.cell_at_screen(p) == c:
			return c
	return BoardView.OFF_BOARD


func _cost(def_id: String) -> int:
	return _config.towers[def_id].cost


func _build_via_ui(cell: Vector2i) -> void:
	await _click_cell(cell)
	await _click_control(_game.picker.buttons[RIFLE])


func test_clicking_buildable_cell_opens_picker_and_choosing_tower_builds_it() -> void:
	await _start_game()
	var cell := _buildable_cell()
	var gold := _game.sim.state.gold
	await _click_cell(cell)
	assert_bool(_game.picker.visible).is_true()
	assert_vector(_game.picker.cell).is_equal(cell)
	assert_bool(_game.tower_panel.visible).is_false()
	await _click_control(_game.picker.buttons[RIFLE])
	assert_bool(_game.sim.state.tower_at.has(cell)).is_true()
	assert_int(_game.sim.state.gold).is_equal(gold - _cost(RIFLE))
	assert_bool(_game.picker.visible).is_false()
	assert_array(_game.sim.drain_events()).is_empty()  # drained right after the command


func test_picker_has_one_button_per_config_tower_with_name_and_cost() -> void:
	await _start_game()
	await _click_cell(_buildable_cell())
	assert_int(_game.picker.buttons.size()).is_equal(_config.towers.size())
	for def_id: String in _config.towers:
		var def: TowerDef = _config.towers[def_id]
		# LT-61 §4: a row shows the short name and the cost in its own cells.
		assert_str(_game.picker.names[def_id].text).is_equal(def.short_name)
		assert_str(_game.picker.costs[def_id].text).is_equal("$%d" % def.cost)
		assert_str(_game.picker.buttons[def_id].tooltip_text).contains(
			"%s — $%d" % [def.name, def.cost])


func test_picker_enables_every_buildable_tower_and_disables_unaffordable_ones() -> void:
	await _start_game()
	var cell := _buildable_cell()
	await _click_cell(cell)
	# Occult towers are buildable since LT-11: every tower the sim accepts is enabled.
	for def_id: String in _config.towers:
		var ok := _game.sim.can_build(def_id, cell) == SimCommand.CommandResult.OK
		assert_bool(_game.picker.buttons[def_id].disabled).is_equal(not ok)
	# Money drops below the cost while the panel is open: re-evaluated on the next frame
	# (LT-78: through GOLD_CHANGED, so the drop goes through the sim's gold writer).
	_game.sim._add_gold(_cost(RIFLE) - 1 - _game.sim.state.gold, "test", 0)
	_game.advance(0.0)
	assert_bool(_game.picker.buttons[RIFLE].disabled).is_true()
	assert_str(_game.picker.buttons[RIFLE].text).not_contains("not enough money")
	# LT-43 §3: unaffordable reddens the cost cell; the reason is in the tooltip.
	assert_that(_game.picker.costs[RIFLE].get_theme_color("font_color")) \
		.is_equal(TowerPicker.STATUS_COLOR)
	assert_str(_game.picker.buttons[RIFLE].tooltip_text).contains("(not enough money)")
	# A disabled button builds nothing.
	await _click_control(_game.picker.buttons[RIFLE])
	assert_int(_game.sim.state.towers.size()).is_equal(0)
	assert_int(_game.sim.state.gold).is_equal(_cost(RIFLE) - 1)


func test_clicking_a_tower_opens_tower_view_and_selling_refunds() -> void:
	await _start_game()
	var cell := _buildable_cell()
	await _build_via_ui(cell)
	var tower := _game.sim.tower_by_id(_game.sim.state.tower_at[cell])
	var refund := _game.sim.sell_refund(tower)
	assert_int(refund).is_greater(0)
	await _click_cell(cell)
	assert_bool(_game.tower_panel.visible).is_true()
	assert_bool(_game.picker.visible).is_false()
	assert_str(_game.tower_panel.sell_button.text).contains("+$%d" % refund)
	var gold := _game.sim.state.gold
	await _click_control(_game.tower_panel.sell_button)
	assert_bool(_game.sim.state.tower_at.has(cell)).is_false()
	assert_int(_game.sim.state.gold).is_equal(gold + refund)
	assert_bool(_game.tower_panel.visible).is_false()


func test_clicking_water_closes_open_panels_and_opens_nothing() -> void:
	await _start_game()
	await _click_cell(_buildable_cell())
	assert_bool(_game.picker.visible).is_true()
	var water := _water_cell()
	assert_vector(Vector2(water)).is_not_equal(Vector2(BoardView.OFF_BOARD))
	assert_bool(_game.sim.state.map.is_buildable(water)).is_false()
	await _click_cell(water)
	assert_bool(_game.picker.visible).is_false()
	assert_bool(_game.tower_panel.visible).is_false()



## LT-28: a left click off the grid (the strip below the board) closes the build view and
## the tower view, and clears the board selection.
func test_a_click_below_the_board_closes_both_panels() -> void:
	await _start_game()
	var m := _game.sim.state.map
	var board := _game.board.view.world_rect()
	var below := Vector2(board.position.x + _game.board.view.cells_to_px(0.5), board.end.y + 10.0)
	assert_bool(m.grid.contains(_game.board.view.cell_at_screen(below))).is_false()
	assert_float(below.y).is_less(675.0)
	var cell := _buildable_cell()
	await _click_cell(cell)
	assert_bool(_game.picker.visible).is_true()
	assert_that(_game.selection.cell).is_equal(cell)
	await _click(below)
	assert_bool(_game.picker.visible).is_false()
	assert_that(_game.selection.cell).is_equal(Vector2i(-1, -1))
	await _build_via_ui(cell)
	await _click_cell(cell)
	assert_bool(_game.tower_panel.visible).is_true()
	await _click(below)
	assert_bool(_game.tower_panel.visible).is_false()
	assert_bool(_game.picker.visible).is_false()
	assert_that(_game.selection.cell).is_equal(Vector2i(-1, -1))
	assert_float(_game.selection.range_cells).is_equal(0.0)

func test_building_while_paused_works_and_tick_does_not_advance() -> void:
	await _start_game()
	await _click_control(_game.hud.pause_button)
	assert_int(_game.clock.speed).is_equal(0)
	_game.advance(0.0)  # Game._process is off in tests: refresh the HUD as a frame would
	assert_str(_game.hud.pause_button.text).is_equal("Resume")
	var tick := _game.sim.state.tick
	for i in 30:
		_game.advance(0.25)
	assert_int(_game.sim.state.tick).is_equal(tick)
	var gold := _game.sim.state.gold
	var cell := _buildable_cell()
	await _build_via_ui(cell)
	assert_bool(_game.sim.state.tower_at.has(cell)).is_true()
	assert_int(_game.sim.state.gold).is_equal(gold - _cost(RIFLE))
	for i in 30:
		_game.advance(0.25)
	assert_int(_game.sim.state.tick).is_equal(tick)
	# Resume: time flows again.
	await _click_control(_game.hud.pause_button)
	_game.advance(0.0)
	assert_str(_game.hud.pause_button.text).is_equal("Pause")
	_game.advance(0.25)
	assert_int(_game.sim.state.tick).is_greater(tick)


func test_speed_button_toggles_clock_speed_and_survives_pause() -> void:
	await _start_game()
	assert_int(_game.clock.speed).is_equal(1)
	await _click_control(_game.hud.speed_button)
	assert_int(_game.clock.speed).is_equal(2)
	_game.advance(0.0)
	assert_str(_game.hud.speed_button.text).is_equal("x2")
	await _click_control(_game.hud.pause_button)
	assert_int(_game.clock.speed).is_equal(0)
	await _click_control(_game.hud.pause_button)
	assert_int(_game.clock.speed).is_equal(2)
	# x2 really runs twice the ticks for the same real time.
	var t0 := _game.sim.state.tick
	_game.advance(2.0 / SimTime.TICK_RATE)
	assert_int(_game.sim.state.tick - t0).is_equal(4)
	await _click_control(_game.hud.speed_button)
	assert_int(_game.clock.speed).is_equal(1)
	_game.advance(0.0)
	assert_str(_game.hud.speed_button.text).is_equal("x1")
	t0 = _game.sim.state.tick
	_game.advance(2.0 / SimTime.TICK_RATE)
	assert_int(_game.sim.state.tick - t0).is_equal(2)


## LT-27 §1.2: "Light the lamp" ends the day, sets the night luck shown on it, pays nothing.
func test_light_the_lamp_button_starts_night_and_sets_the_luck_shown_on_it() -> void:
	await _start_game()
	_game.advance(1.0)  # let some day time pass
	var s := _game.sim.state
	var luck := _game.sim.early_night_luck()
	assert_float(luck).is_greater(1.0)
	assert_str(_game.hud.call_wave_button.text).is_equal(
		"Light the lamp (luck %s)" % Hud.luck_text(luck))
	assert_bool(_game.hud.call_wave_button.disabled).is_false()
	var gold := s.gold
	await _click_control(_game.hud.call_wave_button)
	assert_int(s.phase).is_equal(SimEnums.Phase.WAVE)
	assert_int(s.wave_index).is_equal(1)
	assert_int(s.gold).is_equal(gold)
	assert_float(s.night_luck).is_equal(luck)
	assert_bool(_game.hud.call_wave_button.disabled).is_true()
	assert_float(_game.sim.early_night_luck()).is_equal(1.0)


func test_hud_labels_track_sim_state() -> void:
	await _start_game()
	var s := _game.sim.state
	var hud := _game.hud
	assert_str(hud.gold_label.text).is_equal("Money: $%d" % s.gold)
	assert_str(hud.hp_label.text).is_equal("Lighthouse %d/%d" % [s.lighthouse_hp, _config.economy.lighthouse_hp])
	assert_str(hud.phase_label.text).starts_with("Day 1 — night falls in ")
	assert_int(s.waves_total).is_equal(_config.waves.waves.size())
	await _build_via_ui(_buildable_cell())
	s.lighthouse_hp -= 3
	_game.sim.call_wave()
	GameFixture.sync(_game)  # LT-85: poked on the sim directly
	_game.advance(0.0)
	assert_str(hud.gold_label.text).is_equal("Money: $%d" % s.gold)
	# LT-78 (review F1): the phase follows WAVE_STARTED through advance alone, no refresh().
	assert_str(hud.phase_label.text).is_equal("Night 1 of %d" % s.waves_total)
	# HP follows LEAKED; a direct state write emits none, so sync as on open.
	hud.refresh()
	assert_str(hud.hp_label.text).is_equal("Lighthouse %d/%d" % [s.lighthouse_hp, _config.economy.lighthouse_hp])


func test_day_timer_shows_floored_seconds_matching_the_luck() -> void:
	await _start_game()
	var s := _game.sim.state
	var rate := _config.economy.early_night_luck_per_second
	# One tick short of 25 whole seconds must read 24, never 25.
	s.build_ticks_left = SimTime.ticks(25.0) - 1
	GameFixture.sync(_game)  # LT-85: poked on the sim directly
	_game.hud.on_stepped()  # LT-78 §1.1: a stepped frame re-reads the day timer
	assert_str(_game.hud.phase_label.text).is_equal("Day 1 — night falls in 24 s")
	assert_float(_game.sim.early_night_luck()).is_equal_approx(1.0 + rate * 24, 1e-9)
	assert_str(_game.hud.call_wave_button.text).contains(Hud.luck_text(1.0 + rate * 24))
	s.build_ticks_left = SimTime.ticks(25.0)
	GameFixture.sync(_game)
	_game.hud.on_stepped()
	assert_str(_game.hud.phase_label.text).contains("in 25 s")
	assert_float(_game.sim.early_night_luck()).is_equal_approx(1.0 + rate * 25, 1e-9)


## LT-78 (review F2): Game.advance calls hud.on_stepped() on frames that ran sim steps, and
## only on those: the day label follows build_ticks_left without a refresh() or an event.
func test_advance_calls_on_stepped_on_stepped_frames_only() -> void:
	await _start_game()
	var s := _game.sim.state
	var hud := _game.hud
	s.build_ticks_left = SimTime.ticks(25.0)  # a direct write: no event announces it
	_game.advance(0.0)  # no sim step: the label is not read
	assert_str(hud.phase_label.text).starts_with("Day 1 — night falls in 4")
	_game.advance(0.1)  # steps: on_stepped re-reads the timer
	assert_int(s.build_ticks_left).is_less(SimTime.ticks(25.0))
	assert_str(hud.phase_label.text).is_equal(
		"Day 1 — night falls in %d s" % SimTime.whole_seconds(s.build_ticks_left))


func test_end_screen_appears_on_outcome_and_closes_panels() -> void:
	await _start_game()
	await _click_cell(_buildable_cell())
	assert_bool(_game.picker.visible).is_true()
	assert_bool(_game.end_screen.visible).is_false()
	_game.sim.state.lighthouse_hp = 0
	_game.sim.step()
	GameFixture.sync(_game)
	_game.advance(0.0)
	assert_bool(_game.end_screen.visible).is_true()
	assert_str(_game.end_screen.result_label.text).contains("fallen")
	assert_bool(_game.picker.visible).is_false()
	assert_bool(_game.hud.call_wave_button.disabled).is_true()
	# Board clicks after the outcome open nothing.
	await _click_cell(_buildable_cell())
	assert_bool(_game.picker.visible).is_false()


func test_restart_button_creates_a_fresh_game() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	_vp.add_child(_main)
	# LT-92: the first run starts after the "Loading..." frame, two frames after _ready.
	for i in 3:
		await get_tree().process_frame
	var old: Game = _main.game
	assert_object(old).is_not_null()
	old.set_process(false)
	await _click_cell_of(old, Vector2i(2, 3))
	old.sim.state.gold = 1
	old.sim.state.lighthouse_hp = 0
	old.sim.step()
	old.advance(0.0)
	assert_bool(old.end_screen.visible).is_true()
	await _click_control(old.end_screen.restart_button)
	await get_tree().process_frame
	await get_tree().process_frame
	var fresh: Game = _main.game
	assert_bool(fresh != old).is_true()
	assert_bool(is_instance_valid(old)).is_false()
	assert_int(fresh.sim.state.outcome).is_equal(SimEnums.Outcome.NONE)
	# main.tscn always plays the shipped res://data (rooms on since LT-256), not this suite's
	# open profile: compare with the fresh game's own config.
	var shipped := fresh.sim.config
	assert_int(fresh.sim.state.lighthouse_hp).is_equal(shipped.economy.lighthouse_hp)
	assert_int(fresh.sim.state.towers.size()).is_equal(0)
	assert_bool(fresh.end_screen.visible).is_false()
	assert_int(fresh.sim.state.gold).is_greater_equal(shipped.economy.starting_gold)


func _click_cell_of(g: Game, cell: Vector2i) -> void:
	await _click(g.board.view.cell_to_screen(g.sim.state.map.grid.centre(cell)))
