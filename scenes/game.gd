class_name Game
extends Node2D
## One run (LT-7): owns the Simulation, its WaveDirector and the SimClock, steps the sim
## from _process and hands the frame's events to the board and the HUD.
## Scenes only read `snapshot` (LT-85) and call sim commands; no game rules live here.

signal restart_requested
signal speed_changed  ## LT-78: chosen_speed or paused changed (the HUD's speed group)

const SKIP_KEY := KEY_N
const BASE_KEY := KEY_B  ## LT-223 §1: toggles the base screen by day (rooms on)
const UI_LAYER := 2  ## above SanityFx.SCREEN_LAYER, so the HUD is never distorted

var sim: Simulation
## LT-85 §4: the one shared read-only copy of the sim that presentation reads, rebuilt on
## frames where the sim changed (a step or a command). Tests that poke the sim's state directly
## call refresh_snapshot() (GameFixture.sync) before reading presentation.
var snapshot: SimSnapshot
var clock := SimClock.new()
var chosen_speed := 1  ## x1 / x2; the clock runs at 0 while paused
var paused := false
var run_seed := 0
var frame_stats: FrameStats  ## LT-38 P1: null unless `--frame-stats` in a debug build
var _last_frame_usec := 0
## LT-62 P2: SimEvent type name -> count of the events consumed in the latest advance (only
## with frame_stats); a spike line reports the frame before it, whose draw took the time.
var _frame_events := {}
var debug := DebugArgs.new()  ## LT-78: the parsed launch args
var commands: GameCommands  ## LT-78: player commands (build, sell, ...), built in setup
var reader: SimReader  ## LT-136: read-only sim queries for presentation, built in setup
var ui_context: UiContext  ## LT-136: the handle ui/ widgets hold, built at the end of setup
## LT-67: `--sandbox` in a debug build (lives in `debug`; tests may set it after setup)
var sandbox: bool:
	get:
		return debug.sandbox
	set(v):
		debug.sandbox = v

var board: Board
var board_3d: Board3D  ## LT-128: the ground in 3D (b2, the only view since LT-203)
## LT-238 (LT-210 §2.2, §9.2): the played map's map_art folder (painted island tops); Main sets
## it from the config dir before adding the game.
var art_dir := ConfigLoader.DEFAULT_DIR.path_join("map_art")
## LT-84: the board overlay's selection; the panels write it, the board redraws on change.
var selection := SelectionModel.new()
var lighting: Lighting  ## LT-8: darkness, beam, tower lights, sea fog (visual only)
var sanity_fx: SanityFx  ## LT-14: screen distortion, UI jitter, whispers (visual only)
var hud: Hud
var relic_tokens: RelicTokens  ## LT-27 §4: tokens flying from kills to the HUD counter
## LT-27 §4: rare relics (economy.json `rare`, LT-140) credited this run (end screen).
var star_stones_found := 0
var side_panel: SidePanel  ## LT-24: fixed right panel holding the two views below
var picker: TowerPicker  ## LT-61: the build list at the top of side_panel, its card below
var tower_panel: TowerPanel  ## tower view of side_panel
var lighthouse_panel: LighthousePanel  ## LT-30: lighthouse view of side_panel
var crew_panel: CrewPanel  ## LT-32 §4: crew view of side_panel (opened from the HUD)
var monster_card: MonsterCard  ## LT-66 §5: monster view of side_panel (a night enemy click)
var barricade_panel: BarricadePanel  ## LT-177: barricade view of side_panel (a channel click)
## LT-223: the full-width base screen over the board; null with rooms off.
var base_screen: BaseScreen
var _warm_frames := 0  ## LT-226 §3.5: process frames seen before the base art warm-up
var end_screen: EndScreen
## LT-135: what Game drives each view for. A view registers with the roles it serves, and
## Game calls every view of a role in registration order (see _register_views):
## EVENTS `on_event(ev)` per drained event, FLUSH `flush()` once per drain, CLOSE `close()`
## (close_panels), STEPPED `on_stepped()` on a frame that stepped the sim, TICK `tick(delta)`
## every frame.
enum ViewRole { EVENTS = 1, FLUSH = 2, CLOSE = 4, STEPPED = 8, TICK = 16 }
var _views := {}  ## ViewRole -> Array of views, in registration order


## `args` are the launch user args (after a bare `--`); tests pass their own.
func setup(
	config: GameConfig, p_seed: int, args: PackedStringArray = OS.get_cmdline_user_args()
) -> void:
	run_seed = p_seed
	debug = DebugArgs.parse(args)
	if debug.sandbox:
		config = config.sandboxed(DebugArgs.SANDBOX_GOLD)
	sim = Simulation.new(config, p_seed)
	sim.set_spawner(WaveDirector.new(config.waves))
	reader = SimReader.new(sim)
	# LT-12 §1: debug builds only; the board then marks fakes via sim.debug_is_fake_id.
	sim.debug_reveal_fakes = OS.is_debug_build() and debug.reveal_fakes
	DebugArgs.apply_mute(args)
	if debug.sanity >= 0.0:
		sim.debug_set_sanity(debug.sanity)
	if debug.frame_stats:
		frame_stats = FrameStats.new()
	commands = GameCommands.new(sim, debug, _after_command)
	refresh_snapshot()  # LT-85 §4: built before any child's _ready reads it
	ui_context = GameUiContext.new(self)


## LT-85 §4: rebuilds `snapshot` from the sim. Game calls it after steps and commands;
## tests call it (GameFixture.sync) after poking sim state directly.
func refresh_snapshot() -> void:
	snapshot = sim.snapshot(snapshot)


func _ready() -> void:
	board = Board.new()
	board.name = "Board"
	board.game = self
	board.selection = selection
	board.art_dir = art_dir
	add_child(board)
	board.cell_clicked.connect(_on_cell_clicked)
	board.outside_clicked.connect(close_panels)
	board.enemy_clicked.connect(_on_enemy_clicked)
	_add_board_3d()
	lighting = Lighting.new()
	lighting.name = "Lighting"
	# LT-128 §1, §3.2: the darkness is the board SubViewport's; Lighting adds FigureDarkness
	# on this canvas for the upright figures
	lighting.setup(self, board_3d.viewport)
	board.ground_root.add_child(lighting)  # LT-128 §1: lights and fog lie on the ground
	sanity_fx = SanityFx.new()
	sanity_fx.name = "SanityFx"
	sanity_fx.game = self
	add_child(sanity_fx)

	var ui := CanvasLayer.new()
	ui.name = "UI"
	ui.layer = UI_LAYER
	add_child(ui)
	hud = Hud.new()
	hud.name = "Hud"
	hud.ctx = ui_context
	ui.add_child(hud)
	relic_tokens = RelicTokens.new()
	relic_tokens.name = "RelicTokens"
	relic_tokens.game = self
	ui.add_child(relic_tokens)
	side_panel = SidePanel.new()
	side_panel.name = "SidePanel"
	side_panel.ctx = ui_context
	ui.add_child(side_panel)
	picker = side_panel.picker  # LT-61 §1: the build list is in the side panel
	tower_panel = side_panel.tower_panel
	lighthouse_panel = side_panel.lighthouse_panel
	crew_panel = side_panel.crew_panel
	monster_card = side_panel.monster_card
	barricade_panel = side_panel.barricade_panel
	if reader.rooms_on():  # LT-223 §1: under the end screen, over the side panel and HUD footer
		base_screen = BaseScreen.new()
		base_screen.name = "BaseScreen"
		base_screen.ctx = ui_context
		ui.add_child(base_screen)
		base_screen.visibility_changed.connect(_on_base_visibility_changed)
	end_screen = EndScreen.new()
	end_screen.name = "EndScreen"
	ui.add_child(end_screen)
	end_screen.restart_pressed.connect(func() -> void: restart_requested.emit())
	_register_views()
	_apply_speed()
	_consume_events()  # BUILD_STARTED from set_spawner
	hud.refresh()
	if base_screen != null:  # LT-226 §3.5: the base art loads after the first drawn frame
		get_tree().process_frame.connect(_warm_base_art, CONNECT_ONE_SHOT)


## LT-226 §3.5: loads the base screen's art once per process on the second process_frame (the
## first fires before frame 1 draws, the second after it; not frame_post_draw, which a headless
## run never emits), so the first BaseScreen.open() does not pay for it. One-shot connections,
## renewed once; a Game that left the tree (or was freed) stops, and open() loads the art then.
func _warm_base_art() -> void:
	if not is_inside_tree():
		return
	_warm_frames += 1
	if _warm_frames < 2:
		get_tree().process_frame.connect(_warm_base_art, CONNECT_ONE_SHOT)
		return
	BaseArt.shared()


## LT-135: the one place that lists the views, in the order Game calls them (events, flush,
## close, stepped and tick all follow this order). A new view adds one line here.
func _register_views() -> void:
	register_view(board, ViewRole.EVENTS)
	register_view(sanity_fx, ViewRole.EVENTS)
	register_view(relic_tokens, ViewRole.EVENTS | ViewRole.TICK)
	register_view(hud, ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.STEPPED)
	register_view(picker, ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.CLOSE)
	register_view(tower_panel, ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.CLOSE)
	register_view(lighthouse_panel, ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.CLOSE)
	register_view(crew_panel, ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.CLOSE)
	register_view(monster_card, ViewRole.EVENTS | ViewRole.CLOSE | ViewRole.STEPPED)
	register_view(barricade_panel,
		ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.CLOSE | ViewRole.STEPPED)
	if base_screen != null:  # LT-223: CLOSE, so dusk and the outcome close it too
		register_view(base_screen, ViewRole.EVENTS | ViewRole.FLUSH | ViewRole.CLOSE)


## LT-135: appends `view` to every role in `roles` (a ViewRole bit mask), after the views
## already registered for it. A view registered twice for a role is called twice.
func register_view(view: Object, roles: int) -> void:
	for role: int in ViewRole.values():
		if roles & role:
			if not _views.has(role):
				_views[role] = []
			_views[role].append(view)


## LT-135: the views registered for `role`, in call order (a copy).
func views(role: ViewRole) -> Array:
	return _views.get(role, []).duplicate()


## LT-128 §2 (b2): the view's projection set to the debug tilt/fov, the camera's §4 fit
## (zoom 1) for V as the day starts (the play rect left of the side panel, so
## SidePanel.sync_visible needs no ease), then Board3D, which takes over board.ground_root.
func _add_board_3d() -> void:
	var proj := board.view.proj
	proj.viewport_size = BoardProjection.base_size()
	if debug.tilt >= 0.0:
		proj.tilt_deg = debug.tilt
	if debug.fov > 0.0:
		proj.fov_deg = debug.fov
	var v := BoardView.play_rect()
	v.end.x = minf(v.end.x, SidePanel.panel_rect().position.x)
	board.camera.visible_rect = v
	board.fit_front()  # LT-194: the first day opens on wave 1's side, no ease
	board_3d = Board3D.new(board.view, board.ground_root)
	board_3d.scale_override = debug.board_scale
	board_3d.map_source = func() -> MapDef: return snapshot.map if snapshot != null else null
	board_3d.rooms_source = func() -> Dictionary: return snapshot.rooms if snapshot != null else {}
	add_child(board_3d)
	move_child(board_3d, board.get_index())
	board.flood_layer.water = board_3d.water  # LT-237: level floods draw on the 3D sheet


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if sandbox and k.keycode == SKIP_KEY:
		commands.skip_ahead()
		get_viewport().set_input_as_handled()
	elif base_screen != null and k.keycode == BASE_KEY:  # LT-223 §1: B toggles the base
		if base_open():
			close_base()
		else:
			open_base()
		get_viewport().set_input_as_handled()


## LT-62 P2: the context of a spike line at wall clock `now_usec`: run time, sim tick, sanity
## state, live enemies, towers, board effects, window focus and the events consumed in the
## previous frame (the one whose process + draw the spike interval covers). Read-only.
func spike_context(now_usec: int) -> Dictionary:
	var st := snapshot
	var win: Window = get_window() if is_inside_tree() else null
	return {
		"t": "%.2fs" % (now_usec / 1000000.0),
		"tick": st.tick,
		"sanity": SimEnums.SanityState.keys()[st.sanity_state],
		"enemies": st.enemies.size(),
		"towers": st.towers.size(),
		"effects": board.fx_layer.effects.size() if board != null else 0,
		"focus": win.has_focus() if win != null else false,
		"events": _frame_events.duplicate(),
	}


## One frame: runs the steps SimClock grants, consumes the events, redraws.
func advance(delta: float) -> void:
	if frame_stats != null:
		var now := Time.get_ticks_usec()
		if _last_frame_usec > 0:
			var ms := (now - _last_frame_usec) / 1000.0
			frame_stats.push(ms)
			if FrameStats.is_spike(ms):
				print(FrameStats.spike_line(ms, spike_context(now)))
		_last_frame_usec = now
		_frame_events.clear()
	var steps := clock.advance(delta)
	for i in steps:
		sim.step()
	if steps > 0:
		refresh_snapshot()  # LT-85 §4: before the events reach their consumers
	# LT-78 §1: panels change only when events (or a running timer, on stepped frames) say so.
	if _consume_events() > 0 or steps > 0:
		_flush_ui()
	if steps > 0:
		for view in _views.get(ViewRole.STEPPED, []):  # LT-66 §5: after the snapshot rebuild
			view.on_stepped()
	board.alpha = clock.alpha()
	board.tick_effects(delta)
	for view in _views.get(ViewRole.TICK, []):
		view.tick(delta)
	board.queue_redraw()


func toggle_speed() -> void:
	chosen_speed = 2 if chosen_speed == 1 else 1
	_apply_speed()
	speed_changed.emit()


func toggle_pause() -> void:
	paused = not paused
	_apply_speed()
	speed_changed.emit()


func _apply_speed() -> void:
	clock.speed = 0 if paused else chosen_speed


## Commands apply between ticks; show their effect without waiting for the next frame.
func _after_command() -> void:
	refresh_snapshot()  # LT-85 §4: before the events and the panel flush read it
	_consume_events()
	board.queue_redraw()
	_flush_ui()


## LT-140: whether relic kind `kind` is rare in the config (counted on the end screen).
func _is_rare_relic(kind: String) -> bool:
	var k := sim.config.economy.relic(kind)
	return k != null and k.rare


## Hands the drained events to their consumers (the panels only mark field groups; see
## _flush_ui). Returns how many events there were.
func _consume_events() -> int:
	var events := sim.drain_events()
	for ev in events:
		if frame_stats != null:
			var type_name: String = SimEvent.Type.keys()[ev.type]
			_frame_events[type_name] = _frame_events.get(type_name, 0) + 1
		for view in _views.get(ViewRole.EVENTS, []):
			view.on_event(ev)
		if ev.type == SimEvent.Type.WAVE_STARTED:  # LT-66 §2 (owner Q3): dusk closes every view
			close_panels()
		if ev.type == SimEvent.Type.BUILD_STARTED or ev.type == SimEvent.Type.WAVE_STARTED:
			side_panel.sync_visible()
		if ev.type == SimEvent.Type.BUILD_STARTED:  # LT-194 Q5: after V, ease to a new side
			board.follow_front()
		if ev.type == SimEvent.Type.RELICS_CHANGED and ev.data.get("reason", "") == "kill" \
				and _is_rare_relic(ev.data.get("kind", "")):
			star_stones_found += 1
		if ev.type == SimEvent.Type.OUTCOME:
			close_panels()
			side_panel.visible = false
			end_screen.show_result(ev.data.get("result", "") == "won", snapshot,
				star_stones_found)
	return events.size()


## LT-78 §1: once per drain (never per event), each panel rebuilds the field groups the
## drained events marked, so a command that emits several events is read in its final state.
func _flush_ui() -> void:
	for view in _views.get(ViewRole.FLUSH, []):
		view.flush()


## LT-28: closes every side panel view (a click on a cell, or one off the grid; Esc).
## LT-66 §2: by day the idle text shows, by night the overlay hides (SidePanel.sync_visible).
func close_panels() -> void:
	for view in _views.get(ViewRole.CLOSE, []):
		view.close()


## LT-32 §4: the HUD's crew button: the crew view replaces whatever the side panel shows.
## LT-223 §1: with rooms on, by day it opens the base screen at People instead.
func open_crew_panel() -> void:
	if can_open_base():
		open_base(true)
		return
	close_panels()
	if snapshot.outcome == SimEnums.Outcome.NONE:
		crew_panel.open()


## LT-223 §1: the base screen opens by day only, with rooms on, before the outcome.
func can_open_base() -> bool:
	return base_screen != null and snapshot.outcome == SimEnums.Outcome.NONE \
		and snapshot.phase != SimEnums.Phase.WAVE


## LT-223 §1: closes the side panel views and shows the base screen over the board (a no-op
## when can_open_base() is false). The board hides with it (_on_base_visibility_changed).
## LT-292 §4.7: the HUD's one-time "press B" line goes for good.
func open_base(at_people := false) -> void:
	if not can_open_base():
		return
	close_panels()
	base_screen.open(at_people)
	hud.dismiss_sell_hint()


## LT-223 §1: hides the base screen; the board shows again.
func close_base() -> void:
	if base_screen != null:
		base_screen.close()


func base_open() -> bool:
	return base_screen != null and base_screen.visible


## LT-223 §1: while the base screen shows, the board is neither drawn nor takes input (WASD
## would pan a hidden camera) and the side panel hides; on close they come back. The board
## keeps receiving events, so it is current when shown.
func _on_base_visibility_changed() -> void:
	var shown := base_screen.visible
	board.visible = not shown
	board_3d.visible = not shown
	board.set_process_unhandled_input(not shown)
	board.set_process_unhandled_key_input(not shown)
	if shown:
		side_panel.visible = false
		board.camera.release_all()  # a WASD key released while the base shows never arrives
	else:
		side_panel.sync_visible()


func _on_cell_clicked(cell: Vector2i) -> void:
	close_panels()
	if snapshot.outcome != SimEnums.Outcome.NONE:
		return
	if snapshot.map.lighthouse_cells().has(cell):  # LT-234: any cell of the building
		if can_open_base():  # LT-223 owner Q1: with rooms on, by day, the base screen
			open_base()
			return
		lighthouse_panel.open()
	elif snapshot.tower_at(cell) != null:
		tower_panel.open_for(snapshot.tower_at(cell).id)
	elif BarricadePanel.barricade_on(snapshot, cell) != null:
		barricade_panel.open_for(cell)  # LT-177: by night too, to watch its HP
	elif snapshot.phase != SimEnums.Phase.WAVE and _barricade_channel(cell):
		barricade_panel.open_for(cell)  # LT-177: build on an empty channel cell, by day
	elif snapshot.map.is_buildable(cell) \
			and (snapshot.phase != SimEnums.Phase.WAVE or sim.config.crew_on()):
		picker.open_for(cell)  # LT-66 §2: by night only the reserve-post list (crew on)
	else:
		return
	board.camera.reveal(snapshot.map.grid.centre(cell))  # LT-66 §6.1 auto-reveal


## LT-177: whether `cell` is a channel cell the barricade view opens on: the sim's
## can_build_barricade refuses it neither as "barricades off" nor as "not a channel" (nor
## after the outcome). IN_FLOOR, the cap or gold still open it, to name the refusal.
func _barricade_channel(cell: Vector2i) -> bool:
	var r := reader.can_build_barricade(cell)
	return r != SimCommand.CommandResult.NO_BARRICADES \
		and r != SimCommand.CommandResult.NOT_A_CHANNEL \
		and r != SimCommand.CommandResult.OUTCOME_REACHED


## LT-66 §4: a night click on a drawn enemy opens its monster card.
func _on_enemy_clicked(id: int) -> void:
	close_panels()
	if snapshot.outcome == SimEnums.Outcome.NONE:
		monster_card.open_for(id)
		if board.last_pos.has(id):  # LT-66 §6.1 auto-reveal at the drawn position
			board.camera.reveal(board.last_pos[id])
