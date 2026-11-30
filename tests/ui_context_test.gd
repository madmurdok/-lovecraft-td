class_name UiContextTest
extends GdUnitTestSuite
## LT-136 §9: the UiContext handle (live snapshot and config, speed signal, NO_CELL, the
## board-null guard), the SimReader (read-only, complete, a one-line forward each), the
## shared ScreenFrame, TowerText.fmt equal to the parser's, and the ui/ boundary text guards
## (no `var game`, no `game.` and no `._sim` in ui/ code lines).

const RIFLE := "rifleman"
## §9 #6: the 37 ui queries, in file order. A new member is a new forward, never a writer.
const READER_QUERIES: Array[String] = [
	"exit_target", "recover_applies", "recover_rule", "buyout_applies", "can_buy_sanity",
	"can_call_wave", "early_night_luck", "relics_value", "relic_price", "can_sell_relics",
	"beam_count", "lighthouse_upgrade_cost", "can_upgrade_lighthouse", "oil_cap",
	"flare_cost_oil", "oil_for_flare", "flare_seconds", "can_buy_oil", "can_fire_flare",
	"crew_reserve", "crew_need", "frame_price", "can_hire", "can_deploy", "post_def",
	"can_build", "build_price", "would_drive_mad_build", "upgrade_branches_of",
	"upgrade_target_of", "can_upgrade", "would_drive_mad_upgrade", "can_sell_tower",
	"sell_refund_of", "tower_mults", "has_targeting_of", "can_set_target_priority",
]
## LT-138: the forwards scenes/ (beams, flare, fake ring) and SimDriver (rule queries) added.
const READER_QUERIES_LT138: Array[String] = [
	"beam_directions", "flare_burn", "debug_is_fake_id", "planned_route_cells", "light_at",
	"light_covers", "reserve_delta",
]

var _vp: SubViewport
var _game: Game
var _config: GameConfig


func before_test() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	_vp = GameFixture.make_viewport(self)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _start_game() -> void:
	_game = GameFixture.make_game(_vp, _config, 7)
	await get_tree().process_frame


# --- §9 #1: the context follows the live snapshot ---------------------------------------

func test_context_snapshot_is_the_object_the_game_holds_after_every_refresh() -> void:
	await _start_game()
	var ctx := _game.ui_context
	assert_object(ctx.snapshot).is_same(_game.snapshot)
	var before := _game.snapshot
	_game.sim.state.gold += 7
	GameFixture.sync(_game)
	assert_object(_game.snapshot).is_not_same(before)
	assert_object(ctx.snapshot).is_same(_game.snapshot)
	assert_int(ctx.snapshot.gold).is_equal(_game.sim.state.gold)
	_game.advance(0.5)
	assert_object(ctx.snapshot).is_same(_game.snapshot)


func test_context_config_is_the_sims_live_config() -> void:
	await _start_game()
	assert_object(_game.ui_context.config).is_same(_game.sim.config)
	assert_object(_game.ui_context.config).is_same(_game.ui_context.reader.config)


# --- §9 #5: the speed signal is re-emitted ----------------------------------------------

func test_toggle_speed_reaches_the_hud_button_and_the_context_signal() -> void:
	await _start_game()
	var seen := [0]
	_game.ui_context.speed_changed.connect(func() -> void: seen[0] += 1)
	var was := _game.hud.speed_button.text
	_game.toggle_speed()
	assert_int(seen[0]).is_equal(1)
	assert_str(_game.hud.speed_button.text).is_not_equal(was)
	assert_str(_game.hud.speed_button.text).is_equal("x%d" % _game.chosen_speed)
	_game.toggle_speed()
	assert_str(_game.hud.speed_button.text).is_equal(was)


# --- small pins --------------------------------------------------------------------------

func test_no_cell_equals_the_selection_models_none() -> void:
	assert_that(UiContext.NO_CELL).is_equal(SelectionModel.NONE)


func test_set_board_visible_rect_is_a_noop_without_a_board() -> void:
	await _start_game()
	_game.ui_context.set_board_visible_rect(Rect2(0, 0, 100, 100))  # with the board: no error
	var bare := GameFixture.make_game(null, _config, 7)  # not in the tree: no board yet
	assert_object(bare.board).is_null()
	bare.ui_context.set_board_visible_rect(Rect2(0, 0, 100, 100))  # the null check holds
	bare.free()


func test_side_panel_wires_its_scroll_into_the_tower_panel() -> void:
	await _start_game()
	assert_object(_game.tower_panel.scroll).is_not_null()
	assert_object(_game.tower_panel.scroll).is_same(_game.side_panel.scroll)


func test_close_views_closes_the_open_side_panel_views() -> void:
	await _start_game()
	_game.sim.state.gold = 100000
	var cell := Vector2i(-1, -1)
	var m := _game.sim.state.map
	for y in m.height:
		for x in m.width:
			if cell.x < 0 and m.is_buildable(Vector2i(x, y)):
				cell = Vector2i(x, y)
	assert_int(_game.commands.build(RIFLE, cell)).is_equal(SimCommand.CommandResult.OK)
	_game.tower_panel.open_for(_game.sim.state.tower_at[cell])
	assert_bool(_game.tower_panel.visible).is_true()
	_game.ui_context.close_views()
	assert_bool(_game.tower_panel.visible).is_false()


# --- §9 #4: TowerText.fmt equals the parser's formatter ----------------------------------

func test_tower_text_fmt_equals_config_reader_fmt() -> void:
	for v: float in [3.0, 2.5, 0.125, -0.0, 1e20, INF, -INF, NAN, 0.1, 1e15]:
		assert_str(TowerText.fmt(v)).override_failure_message(str(v)) \
			.is_equal(ConfigReader.fmt(v))
	assert_str(TowerText.fmt(0.125)).is_equal("0.125")  # not num's rounded "0.13"


# --- §9 #6: SimReader is read-only and complete ------------------------------------------

func test_sim_reader_method_list_is_the_pinned_queries() -> void:
	var names: Array[String] = []
	for m: Dictionary in SimReader.new(null).get_script().get_script_method_list():
		names.append(m["name"])
	var want: Array[String] = READER_QUERIES.duplicate()
	want.append_array(READER_QUERIES_LT138)
	want.append("_init")
	want.append("@config_getter")  # the `config` property getter
	names.sort()
	want.sort()
	var extra: Array[String] = names.filter(func(n: String) -> bool: return not want.has(n))
	var missing: Array[String] = want.filter(func(n: String) -> bool: return not names.has(n))
	assert_array(extra).override_failure_message("unpinned SimReader members: " + ", ".join(extra)).is_empty()
	assert_array(missing).override_failure_message("missing SimReader members: " + ", ".join(missing)).is_empty()
	assert_int(READER_QUERIES.size()).is_equal(37)
	assert_int(READER_QUERIES_LT138.size()).is_equal(7)


## Each body is the one-line forward `return _ask.call(&"<same name>", [<its own parameters>])`
## (LT-138: the sim is held by the `_ask` closure, not a member).
func test_sim_reader_bodies_are_one_line_forwards() -> void:
	var lines := FileAccess.get_file_as_string("res://sim/view/sim_reader.gd").split("\n")
	var re := RegEx.create_from_string("^func (\\w+)\\(([^)]*)\\)")
	var checked := 0
	for i in lines.size():
		var m := re.search(lines[i])
		if m == null or m.get_string(1) == "_init":
			continue
		var args: Array[String] = []
		for p in m.get_string(2).split(",", false):
			args.append(p.strip_edges().get_slice(":", 0).get_slice(" ", 0))
		var want := "\treturn _ask.call(&\"%s\", [%s])" % [m.get_string(1), ", ".join(args)]
		assert_str(lines[i + 1]).override_failure_message(m.get_string(1)).is_equal(want)
		var next := lines[i + 2] if i + 2 < lines.size() else ""
		assert_str(next.strip_edges()).override_failure_message(m.get_string(1) + " body").is_empty()
		checked += 1
	assert_int(checked).is_equal(44)


func test_sim_reader_answers_equal_the_simulations_on_a_running_game() -> void:
	await _start_game()
	var sim := _game.sim
	sim.state.gold = 100000
	var cell := Vector2i(-1, -1)
	var m := sim.state.map
	for y in m.height:
		for x in m.width:
			if cell.x < 0 and m.is_buildable(Vector2i(x, y)):
				cell = Vector2i(x, y)
	assert_int(_game.commands.build(RIFLE, cell)).is_equal(SimCommand.CommandResult.OK)
	var tid: int = sim.state.tower_at[cell]
	var kind := RIFLE
	var args := {
		"relic_price": ["amber"], "can_sell_relics": [""], "crew_need": [RIFLE],
		"frame_price": [RIFLE], "can_hire": [kind], "can_deploy": [kind, cell],
		"post_def": [kind], "can_build": [RIFLE, Vector2i(0, 0)], "build_price": [RIFLE],
		"would_drive_mad_build": [RIFLE], "upgrade_branches_of": [tid],
		"upgrade_target_of": [tid, ""], "can_upgrade": [tid, ""],
		"would_drive_mad_upgrade": [tid, ""], "can_sell_tower": [tid],
		"sell_refund_of": [tid], "tower_mults": [tid], "has_targeting_of": [tid],
		"can_set_target_priority": [tid, "first"],
	}
	var reader := _game.reader
	for q in READER_QUERIES:
		var a: Array = args.get(q, [])
		var got: Variant = reader.callv(q, a)
		var want: Variant = sim.callv(q, a)
		if got is Object:
			assert_object(got).override_failure_message(q).is_same(want)
		else:
			assert_that(got).override_failure_message(q).is_equal(want)


# --- §9 #7: one screen frame -------------------------------------------------------------

func test_board_view_and_the_ui_follow_the_screen_frame() -> void:
	await _start_game()
	assert_that(BoardView.HUD_H).is_equal(ScreenFrame.HUD_H)
	assert_that(BoardView.FOOTER_H).is_equal(ScreenFrame.FOOTER_H)
	assert_that(BoardView.play_rect()).is_equal(ScreenFrame.play_rect())
	assert_that(_game.hud.board_rect()).is_equal(ScreenFrame.play_rect())
	assert_float(SidePanel.panel_rect().position.y).is_equal(ScreenFrame.HUD_H)
	assert_float(ScreenFrame.play_rect().position.y).is_equal(ScreenFrame.HUD_H)


# --- §9 #2: no ui/ handle on Game; ui/ never reaches the sim through the reader ----------

const UI_DENY_GAME := "\\bvar\\s+game\\b|\\bgame\\."
const UI_DENY_SIM := "\\._sim\\b"


func _ui_hits(pattern: String, files: Array[String]) -> Array[String]:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	for f in files:
		hits.append_array(scan._find(f, scan._code_lines(FileAccess.get_file_as_string(f)), pattern))
	scan.free()
	return hits


func _probe_hits(pattern: String, text: String) -> int:
	var scan := SimBoundaryTest.new()
	var n := scan._find("probe.gd", scan._code_lines(text), pattern).size()
	scan.free()
	return n


func _ui_files() -> Array[String]:
	var scan := SimBoundaryTest.new()
	var files := scan._gd_files("res://ui")
	scan.free()
	return files


func test_ui_has_no_game_handle() -> void:
	var files := _ui_files()
	assert_int(files.size()).is_greater(8)
	var hits := _ui_hits(UI_DENY_GAME, files)
	assert_array(hits).override_failure_message(
		"ui/ names the Game (use ctx): " + ", ".join(hits)).is_empty()


func test_ui_game_guard_fires_on_planted_forms_and_passes_comments() -> void:
	assert_int(_probe_hits(UI_DENY_GAME, "var game: Game")).is_equal(1)
	assert_int(_probe_hits(UI_DENY_GAME, "var game := null")).is_equal(1)
	assert_int(_probe_hits(UI_DENY_GAME, "game.close_panels()")).is_equal(1)
	assert_int(_probe_hits(UI_DENY_GAME, "# the game. var game")).is_equal(0)
	assert_int(_probe_hits(UI_DENY_GAME, "var gamepad := 1")).is_equal(0)
	assert_int(_probe_hits(UI_DENY_GAME, "x = \"game.over\"")).is_equal(0)


func test_ui_never_reaches_the_simulation_through_the_reader() -> void:
	var hits := _ui_hits(UI_DENY_SIM, _ui_files())
	assert_array(hits).override_failure_message(
		"ui/ reaches the sim through ._sim: " + ", ".join(hits)).is_empty()


func test_ui_sim_guard_fires_on_planted_forms_and_passes_comments() -> void:
	assert_int(_probe_hits(UI_DENY_SIM, "ctx.reader._sim.state")).is_equal(1)
	assert_int(_probe_hits(UI_DENY_SIM, "var s = reader._sim")).is_equal(1)
	assert_int(_probe_hits(UI_DENY_SIM, "# reader._sim is private")).is_equal(0)
	assert_int(_probe_hits(UI_DENY_SIM, "x = reader._simple")).is_equal(0)
