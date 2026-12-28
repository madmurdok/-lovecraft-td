class_name Hud
extends Control
## Top HUD bar (LT-7, GDD §8-§9): money, the relic stash and its value (LT-27), lighthouse
## HP, the day/night phase with its number (+ day timer; it replaced the wave counter), "Light the lamp" with the luck it would
## set, "Sell relics" (by day; rooms off only: with rooms on relics go to the buyers on the base
## screen, LT-292 §4.7-§4.8, cued by the footer's "Base: sell relics" and a one-time line), the
## night's luck, x1/x2 speed, pause, the sanity bar (LT-14) and, with madness exit_rule
## "buyout", the buyout button while in madness.
## LT-23 Q10: in madness a line under the sanity bar names the enemy buff (from config).
## LT-78: texts are rebuilt per field group from the rule queries, only when a sim event
## marks the group (REFRESH_ON, flush), a timer shown in it ticks (on_stepped) or the speed
## changes; refresh() syncs every group. Buttons call Game commands.

var ctx: UiContext  ## LT-136: set by the Game before the HUD enters the tree

var gold_label: Label  ## "Money: $240" (LT-27 §2: money is "gold" internally)
var relics_label: Label  ## LT-27 §4: "Relics: 12 (≈ $96)", per-kind tooltip; tokens land here
var hp_label: Label
var phase_label: Label
## LT-194 §3: "Land" / "Sea", the active front of a two-front map; a press eases the board
## back to it (tooltip "Show the land side"). Hidden on a one-front map. LT-198 P1: one word,
## no arrow, so the widest bar (buyout + night luck) still fits the 1200 px base width.
var front_button: Button
var call_wave_button: Button  ## "Light the lamp (luck ×1.62)": ends the day early
## LT-27 §1.4: sells the whole stash, by day only; LT-292 §4.8: built only with rooms off (null
## with rooms on: the buyers on the base screen sell).
var sell_relics_button: Button
## LT-292 §4.7: the one-time line under the purse, "Buyers come to the lighthouse: press B";
## rooms on only (null with rooms off).
var sell_hint: Label
## LT-292 §4.7: the one-time line was shown in this game process (no settings or save file).
static var sell_hint_seen := false
var crew_button: Button  ## LT-32 §4: "Crew: 6" (reserve total) in the footer, opens the crew view; crew on only
## LT-223 §1: "Base" in the footer right of the crew button, opens the base screen; rooms on
## only, disabled by night.
var base_button: Button
var luck_label: Label  ## LT-27 §1.2: "Luck ×1.62" at night while the night's luck > 1
## LT-237 (LT-210 §4.3): "Flood: the sea rises 2 steps" while the flood shown (the next wave's
## by day, the wave's by night) is a sea level; top-left of the board, off the full bar.
var sea_label: Label
var speed_button: Button
var pause_button: Button
var sanity_bar: SanityBar  ## LT-14: sanity with threshold marks
var buyout_button: Button  ## LT-13/14: madness buyout, only with exit_rule "buyout", in madness
var hostile_label: Label  ## LT-23 Q10: the madness enemy buff, only in madness
var flare_button: Button  ## LT-30: the night flare, in the footer strip at the board's right end
var oil_label: Label  ## LT-30: "Oil 4 / 6", beside the flare button
var frame_label: Label  ## LT-38 P1: only with `--frame-stats` (debug builds)
var sandbox_label: Label  ## LT-67: "SANDBOX", only in a `--sandbox` run, top-right of the board
var fps_label: Label  ## LT-44: always-visible FPS readout, bottom-left in the footer strip
## LT-119: "Buy oil for a flare (12 gold)" in the footer by day, where the flare sits at night;
## the same command as the lighthouse panel's button. Built with the flare and lamp oil.
var buy_oil_button: Button
var _fps_shown := -1
var readout_timer: Timer  ## LT-78 Q3: refreshes the FPS and frame-stats labels
var footer: ColorRect  ## LT-28: covers the strip below the board (range rings end there)
## LT-78 §8 B1: field groups rebuilt so far (flush, on_stepped, refresh, speed_changed).
var refresh_count := 0
var _dirty := 0  ## groups marked by on_event since the last flush
var _day_active := false  ## the day timer runs (BUILD, no outcome): on_stepped watches it
var _day_secs := -1  ## whole seconds of the day timer the phase group last showed
var _flare_active := false  ## a flare burns or cools down: on_stepped watches it
var _flare_shown: Array = []  ## _flare_key() the flare group last showed

const COLOR_LUCK := Color(0.75, 0.9, 1.0)
const COLOR_SEA := Color(0.55, 0.80, 1.0)  ## LT-237: the sea-level line (FloodLayer.TIDE_COLOR, opaque)
const FONT_SIZE := 14  ## LT-27: the bar fits the 1200 px base width, buyout included
const SEPARATION := 10
const MARGIN := 8  ## bar inset from the right edge
const FPS_INTERVAL_MSEC := 250  ## LT-44: the readout Timer's period (FPS, frame stats)
const CREW_X := 90.0  ## LT-32: the crew button's left edge in the footer strip, past the FPS
const BASE_X := 200.0  ## LT-223: the base button's left edge, right of the crew button
const RELIC_SLOT := 22.0  ## LT-28: left inset; relic tokens land in it, beside the counter
## LT-78 §1: field groups (bits of _dirty).
const G_PURSE := 1  ## gold
const G_RELICS := 2  ## relic count, value and tooltip; "Sell relics" (rooms off), the base cues
const SELL_HINT_TEXT := "Buyers come to the lighthouse: press B"
const G_HP := 4  ## lighthouse HP
const G_PHASE := 8  ## phase line, "Light the lamp", night luck (+ the day timer)
const G_SPEED := 16  ## x1/x2 and pause (Game.speed_changed, not a sim event)
const G_SANITY := 32  ## sanity bar redraw and distortion, the madness line
const G_BUYOUT := 64  ## madness buyout button
const G_FLARE := 128  ## flare button and oil stock (+ the flare burn and cooldown timers)
const G_CREW := 256  ## LT-32: the crew button (reserve total, per-kind tooltip)
const G_ALL := 511
const _PH := G_PHASE | G_RELICS | G_FLARE  ## phase events: day-only / night-only fields
## LT-78 §3 (rows 1-24): sim event -> the groups it may change. A group's values come from
## the rule queries at flush, never from the payload.
const REFRESH_ON: Dictionary[SimEvent.Type, int] = {
	SimEvent.Type.GOLD_CHANGED: G_PURSE | G_BUYOUT | G_FLARE,  # LT-119: "Buy oil" money
	SimEvent.Type.RELICS_CHANGED: G_RELICS,
	SimEvent.Type.LEAKED: G_HP,
	SimEvent.Type.BUILD_STARTED: _PH,
	SimEvent.Type.WAVE_STARTED: _PH,
	SimEvent.Type.WAVE_CLEARED: _PH,
	SimEvent.Type.OUTCOME: _PH | G_BUYOUT,
	SimEvent.Type.SANITY_CHANGED: G_SANITY,
	SimEvent.Type.SANITY_CAP_CHANGED: G_SANITY | G_BUYOUT,
	SimEvent.Type.SANITY_STATE_CHANGED: G_SANITY | G_BUYOUT,
	SimEvent.Type.OIL_CHANGED: G_FLARE,
	SimEvent.Type.FLARE_FIRED: G_FLARE,
	SimEvent.Type.LIGHTHOUSE_UPGRADED: G_FLARE,
	SimEvent.Type.CREW_CHANGED: G_CREW,
	SimEvent.Type.POST_DEPLOYED: G_CREW,  # the tooltip's "on duty"
	SimEvent.Type.POST_REMOVED: G_CREW,
	SimEvent.Type.TOWER_BUILT: G_CREW,
	SimEvent.Type.TOWER_SOLD: G_CREW,
	SimEvent.Type.ROOM_BUILT: G_PHASE,  # LT-224: the Shrine's night luck on "Light the lamp"
	SimEvent.Type.ROOM_SOLD: G_PHASE,
}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	theme = UiStyle.theme(FONT_SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base_w := float(ProjectSettings.get_setting("display/window/size/viewport_width"))
	var bar_h := board_rect().position.y  # the HUD bar is the strip above the board
	var bg := ColorRect.new()
	bg.name = "Background"
	bg.color = UiStyle.COLOR_BG
	bg.custom_minimum_size = Vector2(0, bar_h)
	bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	footer = ColorRect.new()
	footer.name = "Footer"
	footer.color = UiStyle.COLOR_BG
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE  # a click there reaches the board
	footer.position = Vector2(0, board_rect().end.y)
	footer.size = Vector2(base_w,
		float(ProjectSettings.get_setting("display/window/size/viewport_height")) - footer.position.y)
	add_child(footer)
	# LT-44: bottom-left of the footer strip (LT-30 oil + flare sit at its right end); not in the jitter list below.
	fps_label = Label.new()
	fps_label.name = "FpsLabel"
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.add_theme_font_size_override("font_size", 13)
	fps_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	fps_label.position = Vector2(6, footer.position.y + 4)
	add_child(fps_label)
	# LT-32 §4: the crew button in the footer strip right of the FPS readout (the bar has no
	# room left with buyout and luck shown); never built when crew is off.
	if ctx.config.crew_on():
		crew_button = _button(footer, "CrewButton", ctx.open_crew_view)
		crew_button.position = Vector2(CREW_X, 2)
	if ctx.reader.rooms_on():  # LT-223 §1
		base_button = _button(footer, "BaseButton", ctx.open_base)
		base_button.text = "Base"
		base_button.position = Vector2(BASE_X, 2)
	# LT-119: by day, "Buy oil" takes the flare's place at the footer's right end (placed by
	# _refresh_flare), so the purchase is found without opening the lighthouse.
	var eco := ctx.config.economy
	if eco.flare != null and eco.oil != null:
		buy_oil_button = _button(footer, "BuyOilButton", ctx.buy_flare_oil)
	var bar := HBoxContainer.new()
	bar.name = "Bar"
	# LT-27: two-line columns (money over relics, phase over lighthouse HP) keep the bar
	# inside the 1200 px base width with every button shown; children centre vertically.
	# LT-28: the bar spans the width in three groups (purse | day and night | speed, pause
	# and sanity) split by expanding gaps, so spare width goes between groups.
	bar.position = Vector2(RELIC_SLOT, 2)
	bar.custom_minimum_size = Vector2(base_w - RELIC_SLOT - MARGIN, bar_h - 4)
	bar.add_theme_constant_override("separation", SEPARATION)
	add_child(bar)
	var purse := _column(bar, "Purse")
	gold_label = _label(purse, "GoldLabel")
	relics_label = _label(purse, "RelicsLabel")
	relics_label.mouse_filter = Control.MOUSE_FILTER_PASS  # for the per-kind tooltip
	if base_button == null:  # LT-292 §4.8: with rooms on the base screen's buyers sell
		sell_relics_button = _button(bar, "SellRelicsButton", ctx.sell_relics)
	_gap(bar, "GapLeft")
	var status := _column(bar, "Status")
	phase_label = _label(status, "PhaseLabel")
	phase_label.custom_minimum_size = Vector2(176, 0)  # day text; no jump at dusk
	hp_label = _label(status, "HpLabel")
	front_button = _button(bar, "FrontButton", ctx.show_front)
	front_button.visible = false
	luck_label = _label(bar, "LuckLabel")
	luck_label.add_theme_color_override("font_color", COLOR_LUCK)
	luck_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	luck_label.visible = false
	call_wave_button = _button(bar, "CallWaveButton", ctx.call_wave)
	_gap(bar, "GapRight")
	speed_button = _button(bar, "SpeedButton", ctx.toggle_speed)
	pause_button = _button(bar, "PauseButton", ctx.toggle_pause)
	sanity_bar = SanityBar.new()
	sanity_bar.name = "SanityBar"
	sanity_bar.ctx = ctx
	sanity_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_child(sanity_bar)
	sanity_bar.item_rect_changed.connect(_place_hostile)
	# LT-13 exit rule "buyout": shown by refresh() only in madness.
	buyout_button = _button(bar, "BuyoutButton", ctx.buy_sanity)
	buyout_button.visible = false
	# LT-30: the flare and the oil stock in the footer strip, right-aligned to the board's
	# edge; the FPS readout owns the left end of that strip.
	if ctx.config.economy.flare != null:
		flare_button = _button(footer, "FlareButton", ctx.fire_flare)
		oil_label = _label(footer, "OilLabel")
		oil_label.add_theme_color_override("font_color", COLOR_LUCK)
	# LT-23 Q10: just below the HUD strip, under the sanity bar (placed by refresh()).
	hostile_label = Label.new()
	hostile_label.name = "HostileLabel"
	hostile_label.visible = false
	hostile_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hostile_label.add_theme_font_size_override("font_size", 13)
	hostile_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.5))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.0, 0.02, 0.85)
	box.content_margin_left = 6
	box.content_margin_right = 6
	box.content_margin_top = 1
	box.content_margin_bottom = 2
	hostile_label.add_theme_stylebox_override("normal", box)
	add_child(hostile_label)
	if ctx.has_frame_stats():
		frame_label = Label.new()
		frame_label.name = "FrameLabel"
		frame_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame_label.add_theme_font_size_override("font_size", 13)
		frame_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
		frame_label.position = Vector2(RELIC_SLOT, board_rect().position.y + 2)
		add_child(frame_label)
	if ctx.is_sandbox():
		sandbox_label = Label.new()
		sandbox_label.name = "SandboxLabel"
		sandbox_label.text = "SANDBOX"
		sandbox_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sandbox_label.add_theme_font_size_override("font_size", 16)
		sandbox_label.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
		add_child(sandbox_label)  # first, so the minimum size sees the HUD theme
		sandbox_label.size = sandbox_label.get_minimum_size()
		sandbox_label.position = Vector2(overlay_left() - sandbox_label.size.x - 6,
			board_rect().position.y + 2)
	sea_label = Label.new()
	sea_label.name = "SeaLabel"
	sea_label.visible = false
	sea_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sea_label.add_theme_color_override("font_color", COLOR_SEA)
	sea_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	sea_label.add_theme_constant_override("outline_size", 4)
	sea_label.position = Vector2(RELIC_SLOT,
		board_rect().position.y + (22.0 if frame_label != null else 2.0))  # under the frame stats
	add_child(sea_label)
	if base_button != null:  # LT-292 §4.7: the one-time line, on a plate under the purse
		sell_hint = Label.new()
		sell_hint.name = "SellHint"
		sell_hint.text = SELL_HINT_TEXT
		sell_hint.visible = false
		sell_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sell_hint.add_theme_color_override("font_color", COLOR_LUCK)
		var plate := StyleBoxFlat.new()
		plate.bg_color = Color(0.06, 0.06, 0.08, 0.88)
		plate.border_color = COLOR_LUCK
		plate.set_border_width_all(1)
		plate.content_margin_left = 8
		plate.content_margin_right = 8
		plate.content_margin_top = 2
		plate.content_margin_bottom = 3
		sell_hint.add_theme_stylebox_override("normal", plate)
		add_child(sell_hint)
		sell_hint.size = sell_hint.get_minimum_size()
		_place_sell_hint()
	# LT-78 Q3: the wall-clock readouts on a Timer instead of every frame.
	readout_timer = Timer.new()
	readout_timer.name = "ReadoutTimer"
	readout_timer.wait_time = FPS_INTERVAL_MSEC / 1000.0
	readout_timer.autostart = true
	readout_timer.timeout.connect(refresh_readouts)
	add_child(readout_timer)
	ctx.speed_changed.connect(_on_speed_changed)
	# LT-14 Whispers jitter: the shader moves only the drawing, so click areas stay put.
	var jitter := ctx.ui_jitter_material()
	if jitter != null:
		for c: CanvasItem in [gold_label, relics_label, hp_label, phase_label,
				luck_label, call_wave_button, sell_relics_button, speed_button, pause_button,
				sanity_bar, buyout_button, front_button]:
			if c != null:  # sell_relics_button: rooms off only
				c.material = jitter


## LT-78 §1: full sync of every group from the sim (the HUD's initial sync in Game._ready;
## tests may call it). Between syncs a group changes only through flush() (its REFRESH_ON
## events), on_stepped() (the day and flare timers) or speed_changed.
func refresh() -> void:
	_dirty = 0
	_rebuild(G_ALL)


## LT-78 §1: marks the groups `ev` may change; flush() rebuilds them once per drain.
func on_event(ev: SimEvent) -> void:
	_dirty |= REFRESH_ON.get(ev.type, 0)


## LT-78 §1: rebuilds the groups marked since the last flush, from the rule queries.
func flush() -> void:
	if _dirty == 0:
		return
	var mask := _dirty
	_dirty = 0
	if not visible:
		return
	_rebuild(mask)


## LT-78 §1.1 (owner Q1, option C): called on frames that ran sim steps. While the day timer
## or a flare burn/cooldown runs, re-reads it and rewrites its group only when the shown
## whole seconds (or the flare's burning/cooldown/ready state) changed.
func on_stepped() -> void:
	if _day_active and SimTime.whole_seconds(ctx.snapshot.build_ticks_left) != _day_secs:
		_rebuild(G_PHASE)
	if _flare_active and _flare_key() != _flare_shown:
		_rebuild(G_FLARE)


func _rebuild(mask: int) -> void:
	if mask & G_PURSE:
		_refresh_purse()
	if mask & G_RELICS:
		_refresh_relics()
	if mask & G_HP:
		_refresh_hp()
	if mask & G_PHASE:
		_refresh_phase()
	if mask & G_SPEED:
		_refresh_speed()
	if mask & G_SANITY:
		_refresh_sanity()
	if mask & G_BUYOUT:
		_refresh_buyout()
	if mask & G_FLARE and flare_button != null:
		_refresh_flare()
	if mask & G_CREW and crew_button != null:
		_refresh_crew()
	if mask & G_PHASE and base_button != null:
		_refresh_base()


func _refresh_purse() -> void:
	refresh_count += 1
	gold_label.text = "Money: " + TowerText.money(ctx.snapshot.gold)


func _refresh_relics() -> void:
	refresh_count += 1
	relics_label.text = relics_text(ctx.reader, ctx.snapshot)
	relics_label.tooltip_text = relics_tooltip(ctx.reader, ctx.snapshot)
	if sell_relics_button != null:
		sell_relics_button.text = "Sell relics (+%s)" % TowerText.money(
			ctx.reader.relics_value())
		sell_relics_button.disabled = ctx.reader.can_sell_relics() \
			!= SimCommand.CommandResult.OK
	if base_button != null:  # LT-292 §4.7: the cues follow the stash and the phase
		relics_label.tooltip_text += "\nSold to buyers at the lighthouse (B)"
		_refresh_base()
		_refresh_sell_hint()


## LT-32 §4: "Crew: 6" and one tooltip line per crew kind.
func _refresh_crew() -> void:
	refresh_count += 1
	crew_button.text = crew_text(ctx.reader)
	crew_button.tooltip_text = crew_tooltip(ctx.reader, ctx.snapshot)


## LT-223 §1: the base screen opens by day only (and not after the outcome). LT-292 §4.7: "Base:
## sell relics" while the stash can be sold there.
func _refresh_base() -> void:
	var s := ctx.snapshot
	base_button.disabled = s.phase == SimEnums.Phase.WAVE or s.outcome != SimEnums.Outcome.NONE
	var sell := ctx.reader.can_sell_relics() == SimCommand.CommandResult.OK
	base_button.text = "Base: sell relics" if sell else "Base"
	base_button.tooltip_text = "By day only" if base_button.disabled \
		else "Buyers for your relics come to the lighthouse (B)" if sell \
		else "Rooms, people and the lighthouse (B)"


## LT-292 §4.7: the one-time line shows the first time, in this game process, that the stash
## can be sold by day (rooms on, no outcome); showing it marks it seen. It hides at dusk, at the
## outcome, when the stash empties and when the base screen opens; it never comes back.
func _refresh_sell_hint() -> void:
	if sell_hint == null:
		return
	if ctx.reader.can_sell_relics() != SimCommand.CommandResult.OK:
		if sell_hint.visible:
			dismiss_sell_hint()
		return
	if sell_hint.visible or sell_hint_seen:
		return
	sell_hint_seen = true
	sell_hint.visible = true
	_place_sell_hint()


## LT-292 §4.7: hides the one-time line (Game.open_base; a no-op with rooms off). Only showing it
## marks it seen, so opening the base before the first relics does not use it up.
func dismiss_sell_hint() -> void:
	if sell_hint == null:
		return
	sell_hint.visible = false
	_place_sell_hint()


## The one-time line just below the HUD bar (under the frame stats); the flood line moves under
## it while it shows, so the two never overlap.
func _place_sell_hint() -> void:
	var y := board_rect().position.y + (22.0 if frame_label != null else 2.0)
	sell_hint.position = Vector2(RELIC_SLOT, y)
	sea_label.position.y = y + (sell_hint.size.y + 4.0 if sell_hint.visible else 0.0)


func _refresh_hp() -> void:
	refresh_count += 1
	hp_label.text = "Lighthouse %d/%d" % [ctx.snapshot.lighthouse_hp,
		ctx.config.economy.lighthouse_hp]


## The phase line, "Light the lamp" (its luck comes from the same whole seconds as the day
## timer) and the night's luck. Arms the day timer for on_stepped while it is day.
func _refresh_phase() -> void:
	refresh_count += 1
	var s := ctx.snapshot
	phase_label.text = phase_text(s)
	var side := ctx.front_side()
	front_button.text = front_text(side)
	front_button.visible = front_button.text != ""
	front_button.tooltip_text = "Show the %s side" % ("land" if side < 0 else "sea")
	call_wave_button.disabled = ctx.reader.can_call_wave() != SimCommand.CommandResult.OK
	# LT-256 §5: the luck suffix only when lighting now would set some luck (as luck_label):
	# with no day timer and no Shrine it is 1.0, and "(luck ×1)" would promise nothing.
	var luck := ctx.reader.early_night_luck()
	call_wave_button.text = "Light the lamp" if call_wave_button.disabled or luck <= 1.0 \
		else "Light the lamp (luck %s)" % luck_text(luck)
	luck_label.visible = s.phase == SimEnums.Phase.WAVE and s.night_luck > 1.0
	luck_label.text = "Luck " + luck_text(s.night_luck)
	sea_label.text = sea_text(s.flood_level)
	sea_label.visible = sea_label.text != ""
	_day_secs = SimTime.whole_seconds(s.build_ticks_left)
	_day_active = s.phase == SimEnums.Phase.BUILD and s.outcome == SimEnums.Outcome.NONE \
		and s.build_ticks_left > 0


func _refresh_speed() -> void:
	refresh_count += 1
	speed_button.text = "x%d" % ctx.chosen_speed()
	pause_button.text = "Resume" if ctx.is_paused() else "Pause"


## The sanity bar (redraw; the torn animation runs only while Fraying or mad, owner Q3) and
## the madness line under it.
func _refresh_sanity() -> void:
	refresh_count += 1
	var s := ctx.snapshot
	sanity_bar.set_distorted(s.sanity_state >= SimEnums.SanityState.FRAYING)
	sanity_bar.redraw()
	sanity_bar.tooltip_text = SanityText.sanity_tooltip(ctx.config, s.sanity_cap,
		ctx.reader.recover_rule(), ctx.reader.exit_target())  # LT-120: what drains and restores it
	hostile_label.visible = s.sanity_state == SimEnums.SanityState.MADNESS
	if hostile_label.visible:
		var text := SanityText.hostile_text(ctx.config.sanity.madness)
		if ctx.reader.recover_applies():  # LT-121: the way out, as a second line
			text += "\n" + SanityText.recover_text(ctx.config.sanity, ctx.reader.exit_target())
		hostile_label.text = text
		hostile_label.size = Vector2.ZERO  # shrink back to one line after a recovery
		_place_hostile()


## Starts under the sanity bar, shifted left so it ends before the side panel. Also run
## when the sanity bar moves (the buyout button showing or hiding shifts the bar).
func _place_hostile() -> void:
	if hostile_label == null or not hostile_label.visible:
		return
	var board_right := overlay_left()
	var w := hostile_label.get_combined_minimum_size().x
	var x := minf(sanity_bar.get_global_rect().position.x - get_global_rect().position.x,
		board_right - w - 4.0)
	hostile_label.position = Vector2(x, board_rect().position.y + 2)


func _refresh_buyout() -> void:
	refresh_count += 1
	# Visible only while it could ever apply (sim query, LT-36): exit rule "buyout", in madness.
	buyout_button.visible = ctx.reader.buyout_applies()
	buyout_button.text = "Restore (%s)" % TowerText.money(ctx.config.sanity.madness.buyout_cost)
	buyout_button.disabled = ctx.reader.can_buy_sanity() != SimCommand.CommandResult.OK


func _on_speed_changed() -> void:
	_dirty |= G_SPEED
	flush()


## LT-30 §3.2: "Flare (2 oil)" while it can be fired, "Flare 12 s" during the cooldown,
## "Flare burning" while it burns; the oil stock beside it. The button shows at night only
## (a night command); the stock shows all the time. Arms the flare timer for on_stepped
## while a flare burns or cools down. LT-119: by day "Buy oil" stands where the flare does.
func _refresh_flare() -> void:
	refresh_count += 1
	var reader := ctx.reader
	var s := ctx.snapshot
	var night := s.phase == SimEnums.Phase.WAVE
	flare_button.visible = night
	oil_label.text = "Oil %d / %d" % [s.oil, reader.oil_cap()]
	var can := reader.can_fire_flare()
	flare_button.disabled = can != SimCommand.CommandResult.OK
	# LT-69: the flare lights the whole map, for the current level's seconds.
	flare_button.tooltip_text = "Lights the whole map for %s s" % TowerText.fmt(
		reader.flare_seconds())
	if s.flare_ticks_left > 0:
		flare_button.text = "Flare burning"
	elif s.flare_cooldown_ticks > 0:
		flare_button.text = "Flare %d s" % _cooldown_secs(s)
	else:
		flare_button.text = "Flare (%d oil)" % reader.flare_cost_oil()
	_flare_shown = _flare_key()
	_flare_active = s.flare_ticks_left > 0 or s.flare_cooldown_ticks > 0
	var right := overlay_left() - MARGIN
	var y := board_rect().end.y + 4.0
	var w := flare_button.get_combined_minimum_size().x
	var lw := oil_label.get_combined_minimum_size().x
	flare_button.position = Vector2(right - w, y - footer.position.y)
	var label_right := right - w - 8.0 if night else right
	if buy_oil_button != null:
		var buy_left := _refresh_buy_oil(night, right, y)
		if not night:
			label_right = buy_left
	oil_label.position = Vector2(label_right - lw, y - footer.position.y + 4.0)


## LT-119: the day "Buy oil" button (shown by day only, where the flare stands at night),
## disabled with the sim's refusal as its tooltip. Returns the x the oil stock ends at.
func _refresh_buy_oil(night: bool, right: float, y: float) -> float:
	var reader := ctx.reader
	buy_oil_button.visible = not night
	var buy := reader.can_buy_oil()
	buy_oil_button.text = LighthousePanel.buy_oil_text(reader)
	buy_oil_button.disabled = buy != SimCommand.CommandResult.OK
	if buy == SimCommand.CommandResult.OK:
		buy_oil_button.tooltip_text = "Oil for one flare; the flare is fired at night"
	else:
		var why := CommandText.reason(buy, "buy_oil")
		buy_oil_button.tooltip_text = why.left(1).to_upper() + why.substr(1)
	var w := buy_oil_button.get_combined_minimum_size().x
	buy_oil_button.position = Vector2(right - w, y - footer.position.y)
	return right - w - 8.0


static func _cooldown_secs(s: SimSnapshot) -> int:
	return ceili(float(s.flare_cooldown_ticks) / SimTime.TICK_RATE)


## What the flare button shows from its timers: burning, cooldown seconds, fireable.
func _flare_key() -> Array:
	var s := ctx.snapshot
	return [s.flare_ticks_left > 0, _cooldown_secs(s), ctx.reader.can_fire_flare()]


## LT-44 / LT-38 P1 (LT-78 owner Q3): the wall-clock readouts, on the 0.25 s readout Timer,
## not every frame. The FPS string is rebuilt only when the integer changed.
func refresh_readouts() -> void:
	var fps := int(Engine.get_frames_per_second())
	if fps != _fps_shown:
		_fps_shown = fps
		fps_label.text = "FPS %d" % fps
	if frame_label != null:
		frame_label.text = ctx.frame_stats_text()


## LT-27 §4: "Day 3 — night falls in 31 s" (day n comes before night n), "Night 3 of 5",
## "Dawn. All nights survived". The day timer shows whole seconds rounded down, the same
## seconds the early-night luck is set from (Simulation.early_night_luck); a day with no
## timer (build_ticks_left 0 by day, LT-221) is just "Day 3".
static func phase_text(s: SimSnapshot) -> String:
	match s.phase:
		SimEnums.Phase.BUILD:
			if s.build_ticks_left <= 0:
				return "Day %d" % (s.wave_index + 1)  # LT-221: no day timer, no countdown
			return "Day %d — night falls in %d s" % [s.wave_index + 1,
				SimTime.whole_seconds(s.build_ticks_left)]
		SimEnums.Phase.WAVE:
			return "Night %d of %d" % [s.wave_index, s.waves_total]
		SimEnums.Phase.DONE:
			return "Dawn. All nights survived"
	return ""


## LT-237 (LT-210 §4.3): the sea-level line for sea level `level`: "Flood: the sea rises 1
## step" / "... N steps"; "" for 0 (no flood, or a volume flood).
static func sea_text(level: int) -> String:
	if level <= 0:
		return ""
	return "Flood: the sea rises %d step%s" % [level, "" if level == 1 else "s"]


## LT-194 §3: the front button's text for the active side (UiContext.front_side): "Land" (-1,
## land, west = screen left), "Sea" (1, sea); "" otherwise (one-front map). LT-198 P1: was
## "◀ Land front" (110 px), which pushed the widest bar 49 px past the base width.
static func front_text(side: int) -> String:
	match side:
		-1:
			return "Land"
		1:
			return "Sea"
	return ""


## "×1.62": a luck multiplier, up to 2 decimals.
static func luck_text(luck: float) -> String:
	return "×" + TowerText.num(luck)


## LT-27 §4: "Relics: 12 (≈ $96)", the stash count and its value at today's prices.
static func relics_text(reader: SimReader, snap: SimSnapshot) -> String:
	var n := 0
	for kind: String in snap.relics:
		n += snap.relics[kind]
	return "Relics: %d (≈ %s)" % [n, TowerText.money(reader.relics_value())]


## LT-32 §4: "Crew: 6", the reserve total over every crew kind.
static func crew_text(reader: SimReader) -> String:
	var n := 0
	var reserve := reader.crew_reserve()
	for kind: String in reserve:
		n += reserve[kind]
	return "Crew: %d" % n


## LT-32 §4: one line per crew kind in crew.json order: "Harpooners 4 in reserve, 2 on duty".
static func crew_tooltip(reader: SimReader, snap: SimSnapshot) -> String:
	var lines := PackedStringArray()
	for kind: String in reader.config.crew.crews:
		lines.append(CrewPanel.count_text(reader, snap, kind))
	return "\n".join(lines)


## One line per relic kind in config order: "Amber: 3 × $15".
static func relics_tooltip(reader: SimReader, snap: SimSnapshot) -> String:
	var lines := PackedStringArray()
	for k in reader.config.economy.relics:
		lines.append("%s: %d × %s" % [k.name, snap.relics.get(k.id, 0),
			TowerText.money(reader.relic_price(k.id))])
	return "\n".join(lines)


## LT-66 §2: the side overlay's left edge; right-anchored HUD labels end left of it, so
## none of them ever sits under the overlay.
static func overlay_left() -> float:
	return SidePanel.panel_rect().position.x


## The play frame in this layer's base pixels (ScreenFrame.play_rect; LT-66: not the map).
func board_rect() -> Rect2:
	return ScreenFrame.play_rect()  # LT-66 §6.1: the screen frame, fixed under any pan


## LT-28: where relic tokens land, in the slot left of the relic counter, so a landing
## token never covers its digits.
func relic_landing() -> Vector2:
	var r := relics_label.get_global_rect()
	return Vector2(r.position.x - RELIC_SLOT * 0.5, r.get_center().y)


## An expanding empty gap between bar groups.
func _gap(parent: Node, node_name: String) -> void:
	var c := Control.new()
	c.name = node_name
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)


func _label(parent: Node, node_name: String) -> Label:
	var l := Label.new()
	l.name = node_name
	parent.add_child(l)
	return l


## A tight two-line column in the bar, centred vertically.
func _column(parent: Node, node_name: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = node_name
	v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v.add_theme_constant_override("separation", -3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(v)
	return v


func _button(parent: Node, node_name: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func() -> void: action.call())
	parent.add_child(b)
	return b
