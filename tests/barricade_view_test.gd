class_name BarricadeViewTest
extends BarricadeTestBase
## LT-178: the barricade view of the side panel through a running Game (LT-177; LT-168 §6.1 I8;
## docs/design/LT-176-barricades.md §2, §7; behaviours LT-177/S1 1-13 and the review fix
## ec50728). FORK map, barricades.json = FIX (cost 40, cap 3, floor 6 cells), no crew.json.
## Texts are the spec's: "Build ($cost)", "Repair ($price)", "Remove (+$refund)", a refused
## button disabled with its reason on a second line, "HP x / max" (rounded up),
## "Barricades: n / cap". Frame-driven: run 5x.
##
## Behaviour -> tests:
##   1  SimReader forwards           test_the_reader_forwards_equal_the_sim
##   2  day click on a channel       test_a_day_click_on_an_empty_channel_opens_build_mode
##   3  other cells / off            test_clicks_off_a_channel_open_no_barricade_view,
##                                   test_with_barricades_off_a_channel_click_opens_nothing
##   4  night clicks                 test_a_night_click_*
##   5  build gating                 test_the_build_button_names_the_refusal
##   6  build                        test_build_builds_and_closes
##   7  barricade head               test_a_click_on_a_barricade_shows_hp_and_the_count
##   8  repair                       test_repair_*
##   9  remove                       test_remove_removes_and_closes
##   10 GOLD / UPGRADED / BUILD_STARTED  test_gold_changed_regates_build,
##                                   test_a_lighthouse_upgrade_updates_the_cap_line,
##                                   test_the_refund_drops_at_dawn
##   11 REMOVED / BROKEN close       test_a_removed_barricade_closes_*, test_a_broken_barricade_closes_*
##   12 + fix a: night HP            test_at_night_*
##   13 any_view_open                test_any_view_open_counts_the_barricade_view
##   14, 16: tests/view_registry_test.gd and architecture_guard G6b (not repeated here)

const RIFLE := "rifleman"

var _vp: SubViewport
var _game: Game


func before_test() -> void:
	_vp = GameFixture.make_viewport(self)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start(cfg: GameConfig = null) -> void:
	if cfg == null:
		cfg = bconfig(FORK, FIX, true)
	_game = GameFixture.make_game(_vp, cfg, 7, PackedStringArray())
	await get_tree().process_frame
	_game.advance(0.0)
	_game.sim.state.gold = 100000
	GameFixture.sync(_game)


func _panel() -> BarricadePanel:
	return _game.barricade_panel


func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(R.OK)
	_game.advance(0.0)
	assert_int(_game.sim.state.phase).is_equal(SimEnums.Phase.WAVE)


func _built(c: Vector2i) -> SimBarricade:
	assert_int(_game.commands.build_barricade(c)).is_equal(R.OK)
	return barricade_on(_game.sim, c)


func _money(n: int) -> String:
	return TowerText.money(n)


# --- 1 ---------------------------------------------------------------------------------------------

func test_the_reader_forwards_equal_the_sim() -> void:
	await _start()
	var sim := _game.sim
	var reader := _game.ui_context.reader
	var b := _built(SHORT_MID)
	b.hp = 37.0
	GameFixture.sync(_game)
	assert_bool(reader.barricades_on()).is_equal(sim.barricades_on())
	assert_int(reader.barricade_cost()).is_equal(sim.barricade_cost())
	assert_int(reader.barricade_cap()).is_equal(sim.barricade_cap())
	for id: int in [b.id, 999999]:
		assert_int(reader.repair_cost_of(id)).is_equal(sim.repair_cost_of(id))
		assert_int(reader.remove_refund_of(id)).is_equal(sim.remove_refund_of(id))
		assert_int(reader.can_repair_barricade(id)).is_equal(sim.can_repair_barricade(id))
		assert_int(reader.can_remove_barricade(id)).is_equal(sim.can_remove_barricade(id))
	for c: Vector2i in [SHORT_MID, LONG_MID, FLOOR_EDGE, Vector2i(2, 2)]:
		assert_int(reader.can_build_barricade(c)).is_equal(sim.can_build_barricade(c))
	assert_int(reader.repair_cost_of(b.id)).is_equal(26)  # not a trivially equal 0


# --- 2-4: which click opens the view -------------------------------------------------------------------

func test_a_day_click_on_an_empty_channel_opens_build_mode() -> void:
	await _start()
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_bool(p.visible).is_true()
	assert_that(p.cell).is_equal(TRUNK_EDGE)
	assert_int(p.barricade_id).is_equal(0)
	assert_bool(p.build_button.visible).is_true()
	assert_bool(p.build_button.disabled).is_false()
	assert_str(p.build_button.text).is_equal("Build (%s)" % _money(40))
	assert_bool(p.repair_button.visible).is_false()
	assert_bool(p.remove_button.visible).is_false()
	assert_str(p.stats_label.text).ends_with("Barricades: 0 / 3")


func test_clicks_off_a_channel_open_no_barricade_view() -> void:
	await _start()
	for c: Vector2i in [Vector2i(2, 2), Vector2i(4, 0), Vector2i(9, 4), Vector2i(0, 3),
			Vector2i(15, 3), Vector2i(10, 5)]:
		_game._on_cell_clicked(c)
		assert_bool(_panel().visible).override_failure_message("cell %s" % c).is_false()
	_game._on_cell_clicked(Vector2i(2, 2))
	assert_bool(_game.picker.visible).is_true()  # an island opens the picker instead
	_game._on_cell_clicked(Vector2i(15, 3))
	assert_bool(_game.lighthouse_panel.visible).is_true()


func test_with_barricades_off_a_channel_click_opens_nothing() -> void:
	await _start(bconfig(FORK, null, true))
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(_panel().visible).is_false()


func test_a_day_click_in_the_floor_opens_the_view_to_name_the_refusal() -> void:
	await _start()
	_game._on_cell_clicked(FLOOR_EDGE)
	assert_bool(_panel().visible).is_true()
	assert_bool(_panel().build_button.disabled).is_true()


func test_a_night_click_on_an_empty_channel_opens_nothing() -> void:
	await _start()
	_night()
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(_panel().visible).is_false()


func test_a_night_click_on_a_barricade_opens_it_with_day_only_buttons() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_night()
	b.hp = 50.0
	GameFixture.sync(_game)
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_bool(p.visible).is_true()
	assert_int(p.barricade_id).is_equal(b.id)
	assert_bool(p.repair_button.disabled).is_true()
	assert_bool(p.remove_button.disabled).is_true()
	assert_str(p.repair_button.text).ends_with("\nOnly by day")
	assert_str(p.remove_button.text).ends_with("\nOnly by day")


# --- 5, 6: build mode ------------------------------------------------------------------------------------

func test_the_build_button_names_the_refusal() -> void:
	await _start()
	var p := _panel()
	_game._on_cell_clicked(FLOOR_EDGE)
	assert_bool(p.build_button.disabled).is_true()
	assert_str(p.build_button.text).is_equal(
		"Build (%s)\nToo close to the lighthouse" % _money(40))
	for c: Vector2i in [SHORT_MID, LONG_MID, Vector2i(1, 3)]:
		_built(c)
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(p.build_button.disabled).is_true()
	assert_str(p.build_button.text).ends_with("\nBarricade limit reached")
	assert_str(p.stats_label.text).ends_with("Barricades: 3 / 3")
	assert_int(_game.commands.remove_barricade(barricade_on(_game.sim, SHORT_MID).id)) \
		.is_equal(R.OK)
	_game.sim.state.gold = 39
	GameFixture.sync(_game)
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(p.build_button.disabled).is_true()
	assert_str(p.build_button.text).ends_with("\nNot enough money")


func test_build_builds_and_closes() -> void:
	await _start()
	_game.sim.state.gold = 100
	GameFixture.sync(_game)
	_game._on_cell_clicked(TRUNK_EDGE)
	_panel().build_button.pressed.emit()
	assert_bool(_panel().visible).is_false()
	assert_int(_game.sim.state.gold).is_equal(60)
	assert_object(BarricadePanel.barricade_on(_game.snapshot, TRUNK_EDGE)).is_not_null()


# --- 7-9: a standing barricade ---------------------------------------------------------------------------

func test_a_click_on_a_barricade_shows_hp_and_the_count() -> void:
	await _start()
	_built(LONG_MID)
	var b := _built(TRUNK_EDGE)
	b.hp = 62.3
	GameFixture.sync(_game)
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_int(p.barricade_id).is_equal(b.id)
	assert_str(p.stats_label.text).is_equal("HP 63 / 100\nBarricades: 2 / 3")
	assert_bool(p.build_button.visible).is_false()
	assert_bool(p.repair_button.visible).is_true()
	assert_bool(p.remove_button.visible).is_true()


func test_repair_is_disabled_at_full_hp_and_restores_max_hp() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_bool(p.repair_button.disabled).is_true()
	assert_str(p.repair_button.text).is_equal("Repair (%s)\nNot damaged" % _money(0))
	b.hp = 50.0
	GameFixture.sync(_game)
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(p.repair_button.disabled).is_false()
	assert_str(p.repair_button.text).is_equal("Repair (%s)" % _money(20))
	var gold := _game.sim.state.gold
	p.repair_button.pressed.emit()
	assert_float(b.hp).is_equal(100.0)
	assert_int(_game.sim.state.gold).is_equal(gold - 20)
	assert_bool(p.visible).is_true()  # stays open, refreshed by its events
	assert_str(p.stats_label.text).starts_with("HP 100 / 100")
	assert_bool(p.repair_button.disabled).is_true()


func test_remove_removes_and_closes() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_str(p.remove_button.text).is_equal("Remove (+%s)" % _money(40))  # same day: full
	var gold := _game.sim.state.gold
	p.remove_button.pressed.emit()
	assert_bool(p.visible).is_false()
	assert_bool(_game.sim.state.barricade_at.has(TRUNK_EDGE)).is_false()
	assert_int(_game.sim.state.gold).is_equal(gold + 40)
	assert_object(BarricadePanel.barricade_by_id(_game.snapshot, b.id)).is_null()


# --- 10: events re-gate the view ----------------------------------------------------------------------------

func test_gold_changed_regates_build() -> void:
	await _start()
	var price := _game.sim.build_price(RIFLE)
	_game.sim.state.gold = 40 + price - 1
	GameFixture.sync(_game)
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_bool(p.build_button.disabled).is_false()
	# a tower bought elsewhere: only GOLD_CHANGED tells the view
	assert_int(_game.commands.build(RIFLE, Vector2i(8, 2))).is_equal(R.OK)
	assert_bool(p.visible).is_true()
	assert_bool(p.build_button.disabled).is_true()
	assert_str(p.build_button.text).ends_with("\nNot enough money")


func test_a_lighthouse_upgrade_updates_the_cap_line() -> void:
	await _start()
	_built(TRUNK_EDGE)
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_str(p.stats_label.text).ends_with("Barricades: 1 / 3")
	assert_int(_game.commands.upgrade_lighthouse()).is_equal(R.OK)
	assert_bool(p.visible).is_true()
	assert_str(p.stats_label.text).ends_with("Barricades: 1 / 4")


func test_the_refund_drops_at_dawn() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_night()
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_str(p.remove_button.text).starts_with("Remove (+%s)" % _money(40))
	assert_int(_game.sim.debug_end_night()).is_equal(R.OK)
	for i in 3:
		_game.advance(1.0 / 30.0)
	assert_int(_game.sim.state.phase).is_equal(SimEnums.Phase.BUILD)
	assert_bool(b.built_today).is_false()
	assert_bool(p.visible).is_true()
	var sell := _game.sim.config.economy.sell_refund_ratio
	assert_str(p.remove_button.text).is_equal("Remove (+%s)" % _money(roundi(40 * sell)))
	assert_bool(p.remove_button.disabled).is_false()


# --- 11: the shown barricade goes ------------------------------------------------------------------------------

func test_a_removed_barricade_closes_the_view_at_the_next_flush() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(_panel().visible).is_true()
	assert_int(_game.commands.remove_barricade(b.id)).is_equal(R.OK)  # not through the view
	assert_bool(_panel().visible).is_false()


func test_a_broken_barricade_closes_the_view_at_night() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_night()
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(_panel().visible).is_true()
	var e := walker(_game.sim, "cultist", 0)
	e.distance = stop_of(e.route, TRUNK_EDGE)
	e.prev_distance = e.distance
	b.hp = 0.01
	_game.advance(1.0 / 30.0)
	assert_bool(_game.sim.state.barricade_at.has(TRUNK_EDGE)).is_false()
	assert_bool(_panel().visible).is_false()


# --- 12 + fix a: night HP -----------------------------------------------------------------------------------------

func test_at_night_the_view_rebuilds_only_when_the_hp_text_changes() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_night()
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	var n := p.refresh_count
	for i in 3:
		_game.advance(1.0 / 30.0)
	assert_int(_game.sim.state.tick).is_greater(1)
	assert_int(p.refresh_count).override_failure_message("rebuilt with an unchanged HP") \
		.is_equal(n)
	b.hp = 50.0
	_game.advance(1.0 / 30.0)
	assert_int(p.refresh_count).is_greater(n)
	assert_str(p.stats_label.text).starts_with("HP 50 / 100")
	n = p.refresh_count
	_game.advance(1.0 / 30.0)
	assert_int(p.refresh_count).is_equal(n)


func test_at_night_the_buttons_follow_the_hp() -> void:
	await _start()
	var b := _built(TRUNK_EDGE)
	_night()
	_game._on_cell_clicked(TRUNK_EDGE)
	var p := _panel()
	assert_str(p.repair_button.text).is_equal("Repair (%s)\nNot damaged" % _money(0))
	b.hp = 50.0
	_game.advance(1.0 / 30.0)
	# price, refund and reason follow the damage; still refused by night
	assert_str(p.repair_button.text).is_equal("Repair (%s)\nOnly by day" % _money(20))
	var same := _game.sim.config.economy.same_day_refund_ratio
	assert_str(p.remove_button.text).is_equal(
		"Remove (+%s)\nOnly by day" % _money(roundi(40 * same * 0.5)))
	assert_bool(p.repair_button.disabled).is_true()


# --- 13 --------------------------------------------------------------------------------------------------------------

func test_any_view_open_counts_the_barricade_view() -> void:
	await _start()
	assert_bool(_game.side_panel.any_view_open()).is_false()
	_game._on_cell_clicked(TRUNK_EDGE)
	assert_bool(_panel().visible).is_true()
	assert_bool(_game.side_panel.any_view_open()).is_true()
	_panel().close()
	assert_bool(_game.side_panel.any_view_open()).is_false()
