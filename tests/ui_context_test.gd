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
## LT-174: the forward the board's route highlight (RouteLayer) added.
const READER_QUERIES_LT174: Array[String] = ["planned_routes"]
## LT-177: the forwards the barricade view (BarricadePanel, Game's channel click) added.
const READER_QUERIES_LT177: Array[String] = [
	"barricades_on", "barricade_cost", "barricade_cap", "repair_cost_of", "remove_refund_of",
	"can_build_barricade", "can_repair_barricade", "can_remove_barricade",
]
## LT-204: the forward the bot's two-front look-ahead (SimDriver) added.
const READER_QUERIES_LT204: Array[String] = ["upcoming_routes"]
## LT-247: the forward the bot's flood-aware dam choice (SimDriver) added.
const READER_QUERIES_LT247: Array[String] = ["flood_preview_if_barricade"]
## LT-220: the rooms queries.
const READER_QUERIES_LT220: Array[String] = ["rooms_on", "room_locked", "can_build_room",
	"room_slot", "rooms_built", "can_hire_kind", "would_drive_mad_room"]
## LT-223: the base screen's room queries.
const READER_QUERIES_LT223: Array[String] = ["can_sell_room", "room_users", "rooms_today"]
## LT-290: the slot queries (floor_slots / floors_used went with the floor rule).
const READER_QUERIES_LT290: Array[String] = ["auto_slot", "slots_open"]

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
	want.append_array(READER_QUERIES_LT174)
	want.append_array(READER_QUERIES_LT177)
	want.append_array(READER_QUERIES_LT204)
	want.append_array(READER_QUERIES_LT247)
	want.append_array(READER_QUERIES_LT220)
	want.append_array(READER_QUERIES_LT223)
	want.append_array(READER_QUERIES_LT290)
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
	assert_int(READER_QUERIES_LT174.size()).is_equal(1)
	assert_int(READER_QUERIES_LT177.size()).is_equal(8)
	assert_int(READER_QUERIES_LT204.size()).is_equal(1)
	assert_int(READER_QUERIES_LT247.size()).is_equal(1)
	assert_int(READER_QUERIES_LT220.size()).is_equal(7)
	assert_int(READER_QUERIES_LT223.size()).is_equal(3)
	assert_int(READER_QUERIES_LT290.size()).is_equal(2)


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
	assert_int(checked).is_equal(67)  # LT-220: + 7 rooms queries; LT-223: + 5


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


# --- LT-138: the reader hides the sim ----------------------------------------------------

func test_sim_reader_exposes_no_simulation() -> void:
	await _start_game()
	var reader := _game.reader
	assert_that(reader.get("_sim")).is_null()
	# reader["_sim"] is a script error in the engine (no such key), not a null: not pinned here.
	assert_bool(reader._ask is Callable).is_true()
	assert_bool(reader._ask.get_object() is Simulation).is_false()
	for p: Dictionary in reader.get_property_list():
		var v: Variant = reader.get(p["name"])
		assert_bool(v is Simulation).override_failure_message(str(p["name"])).is_false()
		if v is Callable:
			assert_bool(v.get_object() is Simulation).override_failure_message(str(p["name"])).is_false()


## The refusal is an assert: a debug run logs a SCRIPT ERROR, which scripts/test.sh turns into
## exit 3 even when assert_error catches it, so the refusal is not called here. Pinned instead:
## the guard is in the closure (source), the sim is not a member, and `config` still answers.
func test_sim_reader_ask_guards_on_the_public_method_names() -> void:
	await _start_game()
	var src := FileAccess.get_file_as_string("res://sim/view/sim_reader.gd")
	assert_bool(src.contains("if not allowed.has(q):")).is_true()
	assert_bool(src.contains("return null")).is_true()
	assert_bool(src.contains("if not n.begins_with(\"_\") and not n.begins_with(\"@\"):")).is_true()
	var reader := _game.reader
	assert_object(reader._ask.call(&"config", [])).is_same(_game.sim.config)
	assert_object(reader.config).is_same(_game.sim.config)


func test_sim_reader_new_forwards_equal_the_simulations_on_a_running_game() -> void:
	await _start_game()
	var sim := _game.sim
	var reader := _game.reader
	# Night, a burning flare and a debug-revealed fake, so no answer is the empty default.
	assert_int(sim.call_wave()).is_equal(SimCommand.CommandResult.OK)
	sim.state.oil = 2 * sim.config.economy.flare.cost_oil
	assert_int(sim.fire_flare()).is_equal(SimCommand.CommandResult.OK)
	sim.debug_reveal_fakes = true
	var fake_id := sim.spawn_enemy("cultist", true)
	var real_id := sim.spawn_enemy("cultist")
	var dirs := reader.beam_directions(0.5)
	assert_array(dirs).is_not_empty()
	assert_array(dirs).is_equal(sim.beam_directions(0.5))
	var burn := reader.flare_burn()
	assert_int(burn["left_ticks"]).is_greater(0)
	assert_dict(burn).is_equal(sim.flare_burn())
	assert_bool(reader.debug_is_fake_id(fake_id)).is_true()
	assert_bool(reader.debug_is_fake_id(real_id)).is_false()
	assert_bool(reader.debug_is_fake_id(-5)).is_false()
	var cells := reader.planned_route_cells()
	assert_array(cells).is_not_empty()
	assert_array(cells).is_equal(sim.planned_route_cells())
	var m := sim.state.map
	var pts: Array[Vector2] = [
		Vector2(m.width * 0.5, m.height * 0.5), Vector2(0.5, 0.5), Vector2(3.5, 2.5),
	]
	var any_lit := false
	for p in pts:
		var got := reader.light_at(p)
		assert_dict(got).is_equal(sim.light_at(p))
		assert_dict(reader.light_at(p, 3)).is_equal(sim.light_at(p, 3))
		any_lit = any_lit or got["beam"] or got["lit"]
	assert_bool(any_lit).override_failure_message("no point lit at night").is_true()
	var c := cells[0]
	var centre := Vector2(c.x + 0.5, c.y + 0.5)
	assert_bool(reader.light_covers(c, 5.0, centre)).is_true()
	assert_bool(reader.light_covers(c, 5.0, centre)).is_equal(sim.light_covers(c, 5.0, centre))
	var far := centre + Vector2(50, 50)
	assert_bool(reader.light_covers(c, 1.0, far)).is_false()
	assert_bool(reader.light_covers(c, 1.0, far)).is_equal(sim.light_covers(c, 1.0, far))
	var lo := TowerDef.Level.new()
	var hi := TowerDef.Level.new()
	lo.sanity_reserve = 1.0
	hi.sanity_reserve = 3.5
	assert_float(reader.reserve_delta(RIFLE, lo, hi)).is_equal(2.5)
	assert_float(reader.reserve_delta(RIFLE, hi, lo)).is_equal(sim.reserve_delta(RIFLE, hi, lo))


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
