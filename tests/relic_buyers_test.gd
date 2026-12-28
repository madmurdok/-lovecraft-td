class_name RelicBuyersTest
extends GdUnitTestSuite
## LT-292 Part B (docs/design/LT-292-relic-buyers.md §2, §4.4-§4.11, §8.2): the three relic
## buyers of the base screen, the HUD cues (footer, counter tooltip) and the one-time line, in a
## running Game of res://data (rooms on). Expected texts, ids, order and pictures come from the
## spec: ids smugglers, yith, nodens in that order; one press sells the whole stash at today's
## prices with the logged `sell_relics("")`; one buyer a day; buyers leave on close and at dusk;
## the Yith's rift replaces the crack; a broken art still sells. `arrive_seconds` is 0 except in
## the tests whose subject is the motion. Hud.sell_hint_seen is reset in before_test.
## One test waits on a timer (the arrival over arrive_seconds): run twice.

const R := SimCommand.CommandResult
const SEED := 7
const DT := 0.05
const MAX_STEPS := 400
const IDS: Array[String] = ["smugglers", "yith", "nodens"]  ## §4.2: row order
const NAMES := {"smugglers": "Smugglers", "yith": "The Yith", "nodens": "Nodens' messenger"}
## §4.5, §6: what each buyer brings onto the painting; the crack is there while the Yith is not.
const PICTURES := {"smugglers": ["smugglers"], "yith": ["rift", "rift_ledge", "yith"],
	"nodens": ["nodens_envoy"]}
const CRACK := "rift_crack"
const STASH := {"bone": 2, "amber": 1, "star_stone": 1}
const SOLD_LINE := "Sold to buyers at the lighthouse (B)"
const BASE_TIP := "Buyers for your relics come to the lighthouse (B)"

var _vp: SubViewport
var _game: Game
var _screen: BaseScreen
var _config: GameConfig


func before_test() -> void:
	Hud.sell_hint_seen = false  # §4.7: once per process; each test starts unseen
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	await _start(_config)


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null
	_screen = null
	Hud.sell_hint_seen = false


func _start(cfg: GameConfig) -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, cfg, SEED, PackedStringArray())
	await get_tree().process_frame
	_screen = _game.base_screen
	if _screen != null:
		_screen.arrive_seconds = 0.0
	_game.sim.state.gold = 1000
	GameFixture.sync(_game)


## Adds STASH to the stash through the sim's writer (RELICS_CHANGED) and drains the events.
func _stash() -> void:
	for k: String in STASH:
		_game.sim._add_relics(k, STASH[k], "test", 0)
	GameFixture.sync(_game)
	_game.advance(0.0)


## STASH at the configured prices (economy.json relics), the same sum the sale must pay.
func _value() -> int:
	var v := 0
	for k: String in STASH:
		v += _config.economy.relic(k).price * int(STASH[k])
	return v


func _count() -> int:
	var n := 0
	for k: String in STASH:
		n += int(STASH[k])
	return n


func _stash_total() -> int:
	var n := 0
	for k: String in _game.sim.state.relics:
		n += int(_game.sim.state.relics[k])
	return n


func _log() -> Array:
	return _game.sim.state.command_log


func _press(id: String) -> void:
	_screen.buyer_buttons[id].pressed.emit()
	_game.advance(0.0)


## The buyer pictures (and the crack) among view.scenery_shown(), sorted.
func _buyer_pics() -> Array:
	var all := [CRACK]
	for id: String in PICTURES:
		all.append_array(PICTURES[id])
	var out := []
	for n: String in _screen.view.scenery_shown():
		if n in all:
			out.append(n)
	out.sort()
	return out


func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(R.OK)
	_game.sim.step()
	_game.advance(0.0)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.WAVE)


## Ends the night (debug) and steps to the next dawn.
func _to_dawn() -> void:
	assert_int(_game.sim.debug_end_night()).is_equal(R.OK)
	for i in MAX_STEPS:
		_game.advance(DT)
		if _game.snapshot.phase != SimEnums.Phase.WAVE:
			break
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.BUILD)


func _outcome() -> void:
	_game.sim.state.outcome = SimEnums.Outcome.LOST
	_game.sim.get("_ctx").emit(SimEvent.Type.OUTCOME, 0, {"result": "lost"})
	GameFixture.sync(_game)
	_game.advance(0.0)


# --- the row (§4.4, behaviour 19) ------------------------------------------------------------

func test_by_day_with_a_stash_three_buyers_stand_lit_in_roster_order_with_the_stash_worth() -> void:
	_stash()
	_game.open_base()
	assert_array(_screen.buyer_buttons.keys()).is_equal(IDS)
	var x := -1.0
	for id: String in IDS:
		var b: Button = _screen.buyer_buttons[id]
		assert_str(String(b.name)).is_equal("Buyer_" + id)
		assert_bool(b.is_visible_in_tree()).override_failure_message(id).is_true()
		assert_bool(b.disabled).override_failure_message(id).is_false()
		assert_str(b.tooltip_text).starts_with(NAMES[id])
		assert_float(b.position.x).override_failure_message(id).is_greater(x)
		x = b.position.x
	assert_str(_screen.buyers_note.text).is_equal("%d relics for $%d" % [_count(), _value()])
	assert_int(_game.sim.relics_value()).is_equal(_value())


# --- one press (§4.4, behaviours 20-22) --------------------------------------------------------

func test_one_press_sells_the_whole_stash_at_todays_prices_through_the_command_log() -> void:
	_stash()
	_game.open_base()
	var gold := _game.sim.state.gold
	var n := _log().size()
	_press("yith")
	assert_int(_game.sim.state.gold).is_equal(gold + _value())
	assert_int(_stash_total()).is_equal(0)
	assert_int(_log().size()).is_equal(n + 1)
	var last: Array = _log().back()
	assert_str(last[1]).is_equal("sell_relics")
	assert_str(last[2]).is_equal("")
	assert_str(_screen.came).is_equal("yith")
	assert_int(_screen.paid).is_equal(_value())
	for id: String in IDS:  # §2: one buyer a day; the others grey until new relics
		assert_bool(_screen.buyer_buttons[id].disabled).override_failure_message(id).is_true()
	assert_str(_screen.buyers_note.text).is_equal("The Yith paid $%d" % _value())
	assert_that(_screen.buyers_note.get_theme_color("font_color")) \
		.is_equal(BaseScreen.COLOR_SELECTED)
	var came_box := _screen.buyer_buttons["yith"].get_theme_stylebox("disabled") as StyleBoxFlat
	assert_object(came_box).is_not_null()
	assert_that(came_box.border_color).is_equal(BaseScreen.COLOR_SELECTED)
	for id: String in ["smugglers", "nodens"]:
		assert_bool(_screen.buyer_buttons[id].has_theme_stylebox_override("disabled")) \
			.override_failure_message(id).is_false()
	assert_str(_screen.view.buyer).is_equal("yith")
	assert_float(_screen.view.buyer_p).is_equal(1.0)  # arrive_seconds 0: in at once


## §4.5: two presses that land before a refresh (two buyers, one frame): one sale, one log entry,
## the first buyer shown.
func test_two_presses_in_one_frame_make_one_sale_and_show_the_first_buyer() -> void:
	_stash()
	_game.open_base()
	var gold := _game.sim.state.gold
	var n := _log().size()
	_screen.buyer_buttons["smugglers"].pressed.emit()
	_screen.buyer_buttons["nodens"].pressed.emit()
	_game.advance(0.0)
	assert_int(_log().size()).is_equal(n + 1)
	assert_int(_game.sim.state.gold).is_equal(gold + _value())
	assert_str(_screen.came).is_equal("smugglers")
	assert_str(_screen.view.buyer).is_equal("smugglers")


func test_with_an_empty_stash_every_buyer_is_grey_and_a_press_changes_nothing() -> void:
	_game.open_base()
	assert_int(_stash_total()).is_equal(0)
	assert_str(_screen.buyers_note.text).is_equal(BaseScreen.NO_RELICS_TEXT)
	var gold := _game.sim.state.gold
	var n := _log().size()
	for id: String in IDS:
		assert_bool(_screen.buyer_buttons[id].disabled).override_failure_message(id).is_true()
		_press(id)
	assert_int(_log().size()).is_equal(n)
	assert_int(_game.sim.state.gold).is_equal(gold)
	assert_str(_screen.came).is_equal("")
	assert_int(_screen.paid).is_equal(0)
	assert_str(_screen.view.buyer).is_equal("")
	assert_array(_buyer_pics()).is_equal([CRACK])
	assert_str(_screen.buyers_note.text).is_equal(BaseScreen.NO_RELICS_TEXT)


## §4.6: night cannot reach the buttons (the screen opens by day only) and the sim refuses a
## press that still arrives.
func test_nothing_sells_at_night() -> void:
	_stash()
	await _night()
	_game.open_base()
	assert_bool(_game.base_open()).is_false()
	var n := _log().size()
	var gold := _game.sim.state.gold
	_screen.open()  # forced: the Game would not open it at night
	for id: String in IDS:
		assert_bool(_screen.buyer_buttons[id].disabled).override_failure_message(id).is_true()
		_press(id)
	assert_int(_log().size()).is_equal(n)
	assert_int(_game.sim.state.gold).is_equal(gold)
	assert_int(_stash_total()).is_equal(_count())
	assert_str(_screen.came).is_equal("")
	assert_str(_screen.view.buyer).is_equal("")


# --- the pictures (§4.5, §6, behaviour 24) -----------------------------------------------------

## Each buyer brings exactly its own pictures; the crack and the rift never stand together at
## rest (nobody, or a buyer fully in).
func test_each_buyer_shows_exactly_its_own_pictures_and_never_the_crack_with_the_rift() -> void:
	_game.open_base()
	assert_array(_buyer_pics()).is_equal([CRACK])  # nobody: the crack, no buyer picture
	for id: String in IDS:
		_stash()
		_game.close_base()
		_game.open_base()
		_press(id)
		assert_str(_screen.came).is_equal(id)
		var want: Array = (PICTURES[id] as Array).duplicate()
		if id != "yith":
			want.append(CRACK)
		want.sort()
		assert_array(_buyer_pics()).override_failure_message("%s: %s" % [id, _buyer_pics()]) \
			.is_equal(want)
		var shown := _screen.view.scenery_shown()
		assert_bool(shown.has(CRACK) and shown.has("rift")).override_failure_message(id) \
			.is_false()


## §4.5 motion shapes, on a CutawayView alone: the boat slides in from 150 kit px right, the
## messenger from 150 px left along a lifted arc, the Yith's pictures grow from GROW_FROM about
## the given centre; alpha is the progress, "no buyer" fades out against it.
func test_each_buyer_enters_with_its_own_motion_and_alpha() -> void:
	var v := CutawayView.new()
	var r := Rect2(100, 200, 80, 40)
	v.set_buyer("smugglers", 0.0)
	assert_that(v._buyer_rect(r, Vector2.ZERO)).is_equal(Rect2(250, 200, 80, 40))
	v.set_buyer("smugglers", 1.0)
	assert_that(v._buyer_rect(r, Vector2.ZERO)).is_equal(r)
	v.set_buyer("nodens", 0.0)
	assert_that(v._buyer_rect(r, Vector2.ZERO)).is_equal(Rect2(-50, 200, 80, 40))
	v.set_buyer("nodens", 0.5)
	var mid := v._buyer_rect(r, Vector2.ZERO)
	assert_float(mid.position.x).is_equal_approx(25.0, 0.001)
	assert_float(mid.position.y).is_less(200.0)  # the arc lifts it mid-way
	v.set_buyer("nodens", 1.0)
	assert_that(v._buyer_rect(r, Vector2.ZERO)).is_equal(r)
	v.set_buyer("yith", 0.0)
	var c := r.get_center()
	var small := v._buyer_rect(r, c)
	assert_float(small.size.x).is_equal_approx(r.size.x * RelicBuyers.GROW_FROM, 0.001)
	assert_float(small.get_center().x).is_equal_approx(c.x, 0.001)
	assert_float(small.get_center().y).is_equal_approx(c.y, 0.001)
	v.set_buyer("yith", 0.3)
	assert_float(v._buyer_alpha("buyer yith")).is_equal_approx(0.3, 0.001)
	assert_float(v._buyer_alpha("no buyer yith")).is_equal_approx(0.7, 0.001)
	assert_float(v._buyer_alpha("buyer smugglers")).is_equal(0.0)
	assert_float(v._buyer_alpha("no buyer smugglers")).is_equal(1.0)
	assert_float(v._buyer_alpha("always")).is_equal(1.0)
	v.free()


## §4.5: a buyer picture comes and goes, so it never hosts a slot drawn after it.
func test_a_buyer_picture_never_hosts_a_slot() -> void:
	var art := BaseArt.shared()
	assert_bool(art.ok()).is_true()
	var scenery := art.scenery()
	var seen := 0
	for q: Dictionary in scenery:
		if not "buyer " in str(q["when"]):
			continue
		seen += 1
		var a: Array = q["rect"]
		var host := _screen.view._host(scenery, Rect2(a[0], a[1], a[2], a[3]).get_center())
		if host >= 0:
			assert_str(str(scenery[host]["when"])).override_failure_message(q["name"]) \
				.not_contains("buyer ")
	assert_int(seen).is_greater_equal(5)


# --- leaving (§4.5, §4.6, behaviours 22-23) ----------------------------------------------------

## arrive_seconds 10: the sale is done before the motion; Back mid-motion kills it and the buyer
## leaves; reopening the same day shows nobody, every button grey, nothing to sell.
func test_a_close_mid_motion_ends_it_and_the_same_day_shows_nobody() -> void:
	_screen.arrive_seconds = 10.0
	_stash()
	_game.open_base()
	var gold := _game.sim.state.gold
	_press("nodens")
	assert_int(_game.sim.state.gold).is_equal(gold + _value())
	assert_object(_screen._tween).is_not_null()
	assert_bool(_screen._tween.is_running()).is_true()
	assert_float(_screen.view.buyer_p).is_less(1.0)
	var tween := _screen._tween
	(_screen.get_node("BackButton") as Button).pressed.emit()
	assert_bool(_game.base_open()).is_false()
	assert_bool(tween.is_valid()).is_false()
	assert_str(_screen.came).is_equal("")
	assert_int(_screen.paid).is_equal(0)
	assert_str(_screen.view.buyer).is_equal("")
	_game.open_base()
	assert_str(_screen.came).is_equal("")
	assert_array(_buyer_pics()).is_equal([CRACK])
	for id: String in IDS:
		var b: Button = _screen.buyer_buttons[id]
		assert_bool(b.disabled).override_failure_message(id).is_true()
		assert_bool(b.has_theme_stylebox_override("disabled")).override_failure_message(id) \
			.is_false()
	assert_str(_screen.buyers_note.text).is_equal(BaseScreen.NO_RELICS_TEXT)


func test_dusk_mid_motion_closes_the_screen_and_the_buyer_leaves() -> void:
	_screen.arrive_seconds = 10.0
	_stash()
	_game.open_base()
	_press("smugglers")
	var tween := _screen._tween
	assert_bool(tween.is_running()).is_true()
	await _night()
	assert_bool(_game.base_open()).is_false()
	assert_bool(tween.is_valid()).is_false()
	assert_str(_screen.came).is_equal("")
	assert_str(_screen.view.buyer).is_equal("")


## §4.5 (motion is the subject): the buyer starts out at progress 0 and is fully in after
## arrive_seconds; nothing waits for it. Waits on a timer: run twice.
func test_the_arrival_runs_over_arrive_seconds_and_ends_in_place() -> void:
	_screen.arrive_seconds = 0.2
	_stash()
	_game.open_base()
	_press("yith")
	assert_float(_screen.view.buyer_p).is_less(1.0)
	assert_bool(_screen.view.scenery_shown().has(CRACK)).is_true()  # still fading out
	assert_int(_stash_total()).is_equal(0)  # the sale did not wait
	await get_tree().create_timer(0.6).timeout
	assert_float(_screen.view.buyer_p).is_equal(1.0)
	assert_object(_screen._tween).is_null()
	assert_array(_buyer_pics()).is_equal(["rift", "rift_ledge", "yith"])


## §4.9: buyers add no Esc step; the third Esc closes the screen and the buyer leaves with it.
func test_esc_with_a_buyer_shown_ends_place_mode_then_the_filter_then_closes() -> void:
	_stash()
	_game.open_base()
	_press("nodens")
	var plus := ""
	for sid: String in _screen.plan:
		if _screen.plan[sid].get("show", "") == BaseLayout.PLUS:
			plus = sid
			break
	var room := ""
	for id: String in _screen.build_rows:
		if _screen._places_for(id).size() > 1:
			room = id
			break
	assert_str(plus).is_not_empty()
	assert_str(room).is_not_empty()
	_screen.filter = plus
	_screen.placing = room
	_screen.refresh()
	assert_str(_screen.placing).is_equal(room)
	await _esc()
	assert_str(_screen.placing).is_equal("")
	assert_str(_screen.filter).is_equal(plus)
	assert_str(_screen.came).is_equal("nodens")
	await _esc()
	assert_str(_screen.filter).is_equal("")
	assert_bool(_game.base_open()).is_true()
	assert_str(_screen.view.buyer).is_equal("nodens")
	await _esc()
	assert_bool(_game.base_open()).is_false()
	assert_str(_screen.came).is_equal("")
	assert_str(_screen.view.buyer).is_equal("")


func _esc() -> void:
	for pressed: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		ev.physical_keycode = KEY_ESCAPE
		ev.pressed = pressed
		_vp.push_input(ev)
		await get_tree().process_frame


# --- LT-277 hook, events, broken art (§4.10, §4.11, behaviours 27-29) ------------------------

func test_the_lt277_hook_hides_a_buyer_that_has_not_come() -> void:
	_stash()
	_screen.buyer_arrived = func(id: String) -> bool: return id != "yith"
	_game.open_base()
	assert_bool(_screen.buyer_buttons["yith"].visible).is_false()
	assert_bool(_screen.buyer_buttons["smugglers"].visible).is_true()
	assert_bool(_screen.buyer_buttons["nodens"].visible).is_true()
	assert_str(_screen.buyers_note.text).is_equal("%d relics for $%d" % [_count(), _value()])
	_screen.buyer_arrived = func(_id: String) -> bool: return false
	_screen.refresh()
	for id: String in IDS:
		assert_bool(_screen.buyer_buttons[id].visible).override_failure_message(id).is_false()
	assert_str(_screen.buyers_note.text).is_equal(BaseScreen.NO_BUYERS_TEXT)


## RELICS_CHANGED marks the screen: a stash change by day relights the row with no reopen.
func test_a_stash_change_while_open_relights_the_row() -> void:
	_game.open_base()
	assert_bool(_screen.buyer_buttons["smugglers"].disabled).is_true()
	_stash()
	for id: String in IDS:
		assert_bool(_screen.buyer_buttons[id].disabled).override_failure_message(id).is_false()
	assert_str(_screen.buyers_note.text).is_equal("%d relics for $%d" % [_count(), _value()])


## LT-226 pattern: a missing layout leaves no pictures, and every buyer still sells.
func test_a_broken_art_still_sells_and_shows_no_picture() -> void:
	var path := "user://lt292_no_such_dir/screen.json"
	var r := {}
	await assert_error(func() -> void: r["art"] = BaseArt.load_from(path)) \
		.is_push_error("BaseArt: %s: no file" % path)
	_screen.art = r["art"]
	_stash()
	_game.open_base()
	var gold := _game.sim.state.gold
	_press("smugglers")
	assert_int(_game.sim.state.gold).is_equal(gold + _value())
	assert_str(_screen.came).is_equal("smugglers")
	assert_array(_screen.view.scenery_shown()).is_empty()
	assert_str(_screen.buyers_note.text).is_equal("Smugglers paid $%d" % _value())


## A layout without the messenger's picture (and a buyer picture whose texture is gone): the
## press still sells, nothing of the missing buyer is drawn, the rest of the painting stays.
func test_a_buyer_without_its_picture_still_sells_and_the_painting_stays() -> void:
	var art := BaseArt.load_from(BaseArt.LAYOUT)
	assert_bool(art.ok()).is_true()
	var kept := []
	for q: Dictionary in art._root["scenery"]:
		if q["when"] != "buyer nodens":
			kept.append(q)
	art._root["scenery"] = kept
	art._textures.erase("smugglers")
	_screen.art = art
	_stash()
	_game.open_base()
	_press("nodens")
	assert_str(_screen.came).is_equal("nodens")
	assert_int(_stash_total()).is_equal(0)
	var shown := _screen.view.scenery_shown()
	assert_bool(shown.has("nodens_envoy")).is_false()
	assert_bool(shown.has(CRACK)).is_true()
	assert_bool(shown.has("sky")).is_true()
	var draws := _screen.view.draws
	await get_tree().process_frame
	assert_int(_screen.view.draws).is_greater(draws)
	_stash()
	_game.close_base()
	_game.open_base()
	_press("smugglers")  # its texture is gone: drawn as nothing, sold all the same
	assert_str(_screen.came).is_equal("smugglers")
	await get_tree().process_frame
	assert_int(_stash_total()).is_equal(0)


# --- the HUD cues (§4.7, behaviours 32-33) -----------------------------------------------------

func test_the_footer_says_base_sell_relics_by_day_while_the_stash_can_be_sold() -> void:
	var hud := _game.hud
	assert_str(hud.base_button.text).is_equal("Base")
	assert_str(hud.base_button.tooltip_text).is_not_equal(BASE_TIP)
	_stash()
	assert_str(hud.base_button.text).is_equal("Base: sell relics")
	assert_str(hud.base_button.tooltip_text).is_equal(BASE_TIP)
	assert_str(hud.relics_label.tooltip_text).ends_with("\n" + SOLD_LINE)
	await _night()
	assert_str(hud.base_button.text).is_equal("Base")
	assert_str(hud.base_button.tooltip_text).is_not_equal(BASE_TIP)


# --- the one-time line (§4.7, behaviours 34-36a) -----------------------------------------------

func test_the_one_time_line_shows_at_the_first_dawn_with_relics_and_moves_the_flood_line() -> void:
	var hud := _game.hud
	var line := hud.sell_hint
	assert_object(line).is_not_null()
	assert_bool(line.visible).is_false()
	var sea_y := hud.sea_label.position.y
	await _night()
	_stash()  # relics by night: nothing to sell yet
	assert_bool(line.visible).is_false()
	assert_bool(Hud.sell_hint_seen).is_false()
	_to_dawn()
	assert_bool(line.visible).is_true()
	assert_str(line.text).is_equal("Buyers come to the lighthouse: press B")
	assert_bool(Hud.sell_hint_seen).is_true()
	assert_float(hud.sea_label.position.y).is_greater_equal(sea_y + line.size.y)
	assert_bool(line.get_global_rect().intersects(hud.sea_label.get_global_rect())).is_false()
	_game.open_base()  # opening the base hides it
	assert_bool(line.visible).is_false()
	assert_float(hud.sea_label.position.y).is_equal(sea_y)
	_game.close_base()
	assert_bool(line.visible).is_false()


## 36a: opening the base before the stash can ever be sold does not use the line up.
func test_opening_the_base_before_any_relics_keeps_the_line_for_the_first_dawn() -> void:
	_game.open_base()
	_game.close_base()
	assert_bool(Hud.sell_hint_seen).is_false()
	await _night()
	_stash()
	_to_dawn()
	assert_bool(_game.hud.sell_hint.visible).is_true()


func test_dusk_hides_the_line_and_it_never_shows_twice() -> void:
	var line := _game.hud.sell_hint
	_stash()
	assert_bool(line.visible).is_true()
	await _night()
	assert_bool(line.visible).is_false()
	assert_bool(Hud.sell_hint_seen).is_true()
	_stash()
	_to_dawn()
	assert_int(_stash_total()).is_greater(0)
	assert_bool(line.visible).is_false()
	# once per game process: a new game does not show it either
	await _start(_config)
	_stash()
	assert_bool(_game.hud.sell_hint.visible).is_false()


func test_the_outcome_hides_the_line() -> void:
	var line := _game.hud.sell_hint
	_stash()
	assert_bool(line.visible).is_true()
	_outcome()
	assert_bool(line.visible).is_false()


func test_an_emptied_stash_hides_the_line() -> void:
	var line := _game.hud.sell_hint
	_stash()
	assert_bool(line.visible).is_true()
	assert_int(_game.commands.sell_relics()).is_equal(R.OK)
	_game.advance(0.0)
	assert_bool(line.visible).is_false()


func test_with_rooms_off_there_is_no_line_no_footer_cue_and_no_buyers() -> void:
	var r := OpenData.config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_config = r.config
	await _start(_config)
	var hud := _game.hud
	assert_object(_game.base_screen).is_null()
	assert_object(hud.base_button).is_null()
	assert_object(hud.sell_hint).is_null()
	_stash()
	assert_object(hud.find_child("SellHint", true, false)).is_null()
	assert_bool(Hud.sell_hint_seen).is_false()
	assert_str(hud.relics_label.tooltip_text).not_contains(SOLD_LINE)
