class_name Board
extends Node2D
## Grey-box renderer of the sim (LT-7): grid, path, start, lighthouse, towers, enemies
## (interpolated by the clock alpha), shots and hit flashes. Reads sim state only; a left
## click on the grid emits `cell_clicked` and the Game decides what it means.
## LT-14 sanity feedback drawn here: flicker on every enemy while Fraying / in Madness
## (the same for real and fake ones), a flickering phantom path, and astray shots with no
## hits drawn off-target into an empty spot. Its randomness is presentation-only.
## LT-25: each attack kind has its own look, chosen from the tower's current stats
## (shot_kind): rifle tracer, piercing harpoon, Elder Sign ward aura, Necronomicon dark
## wave; slow, damage-taken and (LT-29) bleed markers on enemies (EnemyRecord.markers), a longer
## hit spark on a crit and a dashed chain for a pull. LT-47: the Dynamite crew's lobbed
## charge (an arc, then a sputtering fuse on the ground until the BLAST event, sim time) and
## its blast ring. Nothing here tells a fake from a real enemy: every look depends only on
## SHOT / BLAST fields and aura state. LT-104: the looks themselves (colour, effect, area,
## cap; enemy body) are rows of LookCatalog, derived from the attack mode or overridden per
## tower / enemy def id by data/looks.json. LT-49: the Searchlight's aura is a lit disc with a
## sweeping beam; a fake its aura revealed (`EnemyRecord.revealed`, a game rule)
## is drawn as a ghost-grey body with an amber ring and slash.
## LT-70 §5: a lit tower's plate is tinted warm, a shadowed one cold violet (plate_color),
## each with its corner dot; by day (BUILD) the selected caster previews its radius with a
## faint tint on the towers it would light or shadow (preview_cast).
## LT-41 (LT-38 P2): the static map (cells, grid, start, lighthouse) lives in a child
## MapLayer drawn behind the board's own draw and redrawn only when the map changes, not
## every frame. Same parent, so the same CanvasModulate and light mask apply to it.
## LT-35: every pixel comes from `view` (BoardView): picking, positions, lengths and tiles.
## LT-84 (LT-65 §3.4): the drawing is split into child layers, each a BoardLayer with its
## own _draw, in draw order above the MapLayer: PhantomLayer (phantom path), EntityLayer
## (auras, towers, enemies, allies), FxLayer (effects, and the LT-62/LT-90 warm-up on the
## same canvas item), OverlayLayer (selection, range and dead-zone rings). The Board keeps
## input, the signals, event forwarding, the shared render state (alpha, time, last_pos,
## flicker) and the palette both entities and effects use; a board redraw queues every
## layer. The selection the overlay draws is a SelectionModel owned by the Game.
## LT-128 §1 (b2 split, flat view): what lies on the ground draws in GroundRoot, the Board's
## first child (behind it): MapLayer, PhantomLayer, then one GroundLayer per upright layer
## (GroundEntityLayer: auras, tower plates, slow marks, leash rings, claw lines;
## GroundFxLayer: ground effects; GroundOverlay: selection outline and rings), and the
## Game's Lighting (lights and sea fog). The upright layers (EntityLayer, FxLayer,
## OverlayLayer: figures, shot lines, the ghost glyph and the lighthouse "L") draw after it,
## so ground marks, ground fx and fog lie under the figures (§11 Q4, accepted).

signal cell_clicked(cell: Vector2i)
signal outside_clicked  ## LT-28: a left click no control took that misses the grid
signal enemy_clicked(id: int)  ## LT-66 §4: a left click within PICK_RADIUS of a drawn enemy

## LT-84: the palette shared by several layers: the map colours (MapLayer), the leak red
## (FxLayer's flash, OverlayLayer's dead zone) and each attack look's colour (EntityLayer's
## tower letter, FxLayer's effect). Constants used by one layer live in that layer.
const COLOR_BUILDABLE := Color(0.30, 0.36, 0.28)
const COLOR_PATH := Color(0.55, 0.48, 0.36)
const COLOR_GRID := Color(0, 0, 0, 0.25)
const COLOR_START := Color(0.45, 0.20, 0.20)
const COLOR_LIGHTHOUSE := Color(0.95, 0.90, 0.55)
const COLOR_LEAK := Color(1, 0.1, 0.1)
const TRACER_COLOR := Color(2.2, 2.0, 1.2)
const HARPOON_COLOR := Color(0.4, 1.3, 2.6)
const WAVE_RIM := Color(1.8, 0.6, 2.4)
## LT-47 Dynamite crew: the charge flies DYN_FLIGHT_TICKS (or the whole fuse if shorter) on
## an arc DYN_ARC_BASE + DYN_ARC_PER_CELL x distance cells high, then lies with a burning
## fuse until its detonate_tick; a dud fizzles out in grey smoke for DYN_DUD_TICKS more.
const DYNAMITE_COLOR := Color(2.6, 1.4, 0.45)
## LT-48 Coast battery: a muzzle flash and smoke puff at the gun, a heavy shell racing to
## `to` in SHELL_TRAVEL with a smoke trail, then an impact: a dust burst (AP) or a ring out
## to aoe_radius (HE). A miss lands off target and only throws up dust.
const SHELL_COLOR := Color(2.5, 0.8, 0.55)
## LT-50 Tillinghast Resonator (LT-46 P14): one held beam per tower, a violet glow with a
## bright quivering core from the tower to its (moving) target, a pulsing node at the tower
## and a crackling ring on the target. SHOT every 6 ticks refreshes it instead of adding a
## new effect; it fades BEAM_FADE seconds after the last SHOT's interval ran out. Thicker and
## brighter as sanity falls (the SHOT's sanity_factor).
const BEAM_COLOR := Color(1.5, 0.55, 2.7)
## LT-51 Silver Key Gate: per banished enemy, a silver thread from the gate to the enemy's
## old spot, a keyhole there while the enemy "folds" (arcs collapsing on a fading ghost),
## a dotted trail back to where it reappears and a ring opening around it there. Banish
## immunity shows as a silver lid arc over the body.
const BANISH_COLOR := Color(2.0, 2.1, 2.6)

## LT-14 visual tunables.
@export var flicker_rate := 13.0  ## flicker steps per second

## LT-66 §4: a click this close (cells) to a drawn enemy's centre picks it: max(look
## radius, 0.5), and LookCatalog.RADIUS_MAX is 0.5, so 0.5 covers every body.
const PICK_RADIUS := maxf(LookCatalog.RADIUS_MAX, 0.5)
const PICK_FLOOR_PX := 14.0  ## LT-128 §5: b2 floor of the enemy pick reach (base px)

var game: Game
var alpha := 0.0  ## render interpolation between the last two ticks
var time := 0.0  ## seconds of effects time, drives the flicker, pulses and sweeps
var last_pos: Dictionary[int, Vector2] = {}  ## enemy id -> last drawn position (cells)
var last_air: Dictionary[int, bool] = {}  ## LT-163: ids in last_pos drawn as flyers (at altitude)
## LT-84: what the overlay outlines; the Game hands its own model in before adding the board.
var selection := SelectionModel.new()
var map_layer: MapLayer  ## LT-41: the cached static map, drawn below everything else here
## LT-128 §1: the ground half of the board (board-plane px), the Board's first child, drawn
## behind it: MapLayer, PhantomLayer, the three GroundLayers and (the Game adds it) Lighting.
var ground_root: Node2D
## LT-84: the drawing layers, in draw order. One set before _ready is kept (a test seam).
var phantom_layer: PhantomLayer
var ground_entity_layer: GroundLayer  ## LT-128: entity_layer.draw_ground
var ground_fx_layer: GroundLayer  ## LT-128: fx_layer.draw_ground
var ground_overlay: GroundLayer  ## LT-128: overlay_layer.draw_ground
var entity_layer: EntityLayer
var fx_layer: FxLayer
var overlay_layer: OverlayLayer
var view := BoardView.new()  ## LT-35: cells <-> pixels; the only holder of the pixel scale
var camera := BoardCamera.new(view)  ## LT-66 §6.2: input -> view.pan (keys, drag, wheel, edge)
var _mouse_in_window := true  ## LT-66 §6.2: no edge pan while the cursor is outside the window


func _ready() -> void:
	position = view.origin()
	view.panned.connect(_on_panned)
	ground_root = Node2D.new()
	ground_root.name = "GroundRoot"
	ground_root.show_behind_parent = true  # below every upright layer
	add_child(ground_root)
	move_child(ground_root, 0)
	map_layer = MapLayer.new()
	map_layer.view = view
	map_layer.name = "MapLayer"
	map_layer.show_behind_parent = true  # below the phantom and every ground layer
	ground_root.add_child(map_layer)
	sync_map()
	phantom_layer = _add_layer(phantom_layer if phantom_layer != null else PhantomLayer.new(),
		"PhantomLayer", ground_root)
	entity_layer = entity_layer if entity_layer != null else EntityLayer.new()
	fx_layer = fx_layer if fx_layer != null else FxLayer.new()
	overlay_layer = overlay_layer if overlay_layer != null else OverlayLayer.new()
	ground_entity_layer = _add_ground(entity_layer, "GroundEntityLayer")
	ground_fx_layer = _add_ground(fx_layer, "GroundFxLayer")
	ground_overlay = _add_ground(overlay_layer, "GroundOverlay")
	_add_layer(entity_layer, "EntityLayer")
	_add_layer(fx_layer, "FxLayer")
	_add_layer(overlay_layer, "OverlayLayer")
	selection.changed.connect(queue_redraw)


func _add_layer(layer: BoardLayer, layer_name: String, parent: Node = self) -> BoardLayer:
	layer.board = self
	layer.view = view
	layer.name = layer_name
	parent.add_child(layer)
	return layer


## LT-128 §1: a GroundLayer in GroundRoot that draws `upright`'s ground half.
func _add_ground(upright: BoardLayer, layer_name: String) -> GroundLayer:
	var g := GroundLayer.new()
	g.src = upright
	return _add_layer(g, layer_name, ground_root) as GroundLayer


## Hands the sim's current map to the map layer; it redraws only if the map changed.
func sync_map() -> void:
	if game != null and game.snapshot != null and map_layer != null:
		var changed := view.grid != game.snapshot.map.grid
		view.grid = game.snapshot.map.grid
		view.map = game.snapshot.map  # LT-163: cell heights under b2
		map_layer.set_map(game.snapshot.map)
		if changed and view.proj != null:  # LT-128 §4: a new map is fitted at zoom 1
			camera.fit()


## LT-66 §6.1: the board node follows the pan, so every layer, Lighting and the sea move.
func _on_panned() -> void:
	position = view.origin()


func _unhandled_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		# LT-66 §6.2: right/middle drag, wheel and pan gestures pan; a left click never does.
		# Plain motions and keys return before make_input_local (no event copy per move).
		var mm := event as InputEventMouseMotion
		if mm != null \
				and not (mm.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE)):
			return
		if mb == null and mm == null and not (event is InputEventPanGesture) \
				and not (event is InputEventMagnifyGesture):  # LT-128 Q1: b2 pinch zoom
			return
		if game != null and camera.input(game.make_input_local(event)):
			get_viewport().set_input_as_handled()
		return
	if not mb.pressed:
		return
	sync_map()
	var p := (game.make_input_local(mb) as InputEventMouseButton).position
	# LT-128 §5: upright first (enemy body, then tower glyph), then the ground cell.
	var enemy := enemy_at_screen(p)  # LT-66 §4: a monster wins inside its pick radius
	if enemy != 0:
		get_viewport().set_input_as_handled()
		enemy_clicked.emit(enemy)
		return
	var cell := tower_at_screen(p)
	if cell == BoardView.OFF_BOARD:
		cell = view.cell_at_screen(p)
	if cell != BoardView.OFF_BOARD:
		get_viewport().set_input_as_handled()
		cell_clicked.emit(cell)
	else:
		outside_clicked.emit()


## LT-66 §4: the id of the enemy drawn this frame (`last_pos`, still in the snapshot) whose
## centre is nearest to screen point `p` within PICK_RADIUS cells; ties go to the lower id.
## 0 when none. Uses only drawn positions, never the sim.
## LT-126 (LT-64 §1.3): an upright hit, tried before the ground cell (cell_at_screen, via
## unproject): the screen distance in px from `p` to the drawn body, within PICK_RADIUS
## cells as px. LT-128 I2: the body is where EntityLayer draws it, entity_layer.body_anchor
## (board px) plus origin(), so draw and pick cannot drift apart. At the identity view it
## equals the old ground-point distance in cells times the cell size.
func enemy_at_screen(p: Vector2) -> int:
	if game == null or game.snapshot == null:
		return 0
	var base_reach := view.cells_to_px(PICK_RADIUS)
	var best := 0
	var best_d := INF
	var o := view.origin()
	for id: int in last_pos:
		var e := game.snapshot.enemy(id)
		if e == null:  # drawn last frame, gone since
			continue
		# LT-163: a flyer is drawn (and picked) at its altitude, a walker on its surface
		var d := p.distance_squared_to(o + entity_layer.figure_anchor(last_pos[id], e.def.flying))
		var reach := base_reach
		if view.proj != null:  # LT-128 §5: the drawn body's size, floored for far rows
			reach = maxf(base_reach * view.figure_scale(last_pos[id]), PICK_FLOOR_PX)
		if d > reach * reach or d > best_d or (d == best_d and best != 0 and id > best):
			continue
		best = id
		best_d = d
	return best


## LT-128 §5 step 2: the cell of the (non-post) tower whose upright letter plate
## (EntityLayer.LETTER_PLATE scaled by figure_scale round tower_anchor, as drawn) contains
## screen point `p`; the nearest (largest depth, drawn last) wins. OFF_BOARD when none. On a
## far row the plate is taller than the cell, so without it a click on the glyph would pick
## the cell behind. At the identity view the plate lies inside its own cell.
func tower_at_screen(p: Vector2) -> Vector2i:
	if game == null or game.snapshot == null or view.grid == null:
		return BoardView.OFF_BOARD
	var best := BoardView.OFF_BOARD
	var best_depth := -INF
	var local := p - view.origin()
	for t in game.snapshot.towers:
		if t.post:
			continue
		var k := view.figure_scale(t.centre)
		var a := entity_layer.tower_anchor(t.cell)
		var plate := Rect2(a + EntityLayer.LETTER_PLATE.position * k,
			EntityLayer.LETTER_PLATE.size * k)
		if not plate.has_point(local):
			continue
		var dep := view.depth(t.centre)
		if dep > best_depth:
			best = t.cell
			best_depth = dep
	return best


## LT-66 §6.2: arrows and WASD (press and release) pan while held.
func _unhandled_key_input(event: InputEvent) -> void:
	if camera.key_input(event):
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_MOUSE_EXIT:
			_mouse_in_window = false
		NOTIFICATION_WM_MOUSE_ENTER:
			_mouse_in_window = true
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			camera.release_all()  # a key released while unfocused never arrives


## LT-66 §6.2: edge pan only with the cursor in the focused window, over no Control and with
## no mouse button held.
func edge_pan_allowed() -> bool:
	return _mouse_in_window and get_window().has_focus() \
		and get_viewport().gui_get_hovered_control() == null \
		and Input.get_mouse_button_mask() == 0


## Sim events for the effects (SHOT, BLAST, DIED, FAKE_DISSOLVED, LEAKED): FxLayer.
func on_event(ev: SimEvent) -> void:
	fx_layer.on_event(ev)


## LT-25 §1: the attack look from the tower's current stats (so upgrades and branches
## change it). LT-104: LookCatalog.tower_look (a data/looks.json override, else the mode
## ladder, LookCatalog.derived_tower_look).
static func shot_kind(t: TowerRecord) -> String:
	return LookCatalog.tower_look(t)


## LT-70 §5: what a level casts at night: "light", "shadow" or "" (SelectionModel.cast).
static func cast_of(s: TowerDef.Level) -> String:
	if s == null:
		return ""
	if s.casts_light():
		return "light"
	if s.casts_shadow():
		return "shadow"
	return ""


## Advances effects time by `delta` seconds: the effects' ttl (FxLayer) and the phantom
## path (PhantomLayer); LT-66: the camera's key/edge pan and ease. The Game calls it once per
## frame.
func tick_effects(delta: float) -> void:
	time += delta
	if game != null and is_inside_tree():  # LT-66 §6.2-§6.3: key and edge pan, the ease
		camera.tick(delta, game.get_local_mouse_position(), edge_pan_allowed())
	fx_layer.tick(delta)
	phantom_layer.tick(delta)


func flicker_strength() -> float:
	return game.sanity_fx.flicker if game != null and game.sanity_fx != null else 0.0


## 0..1 flicker dip; seeded by step and `key`, so each enemy twitches on its own beat.
## LT-40 F1: eases from one step's dip to the next (smoothstep), so there are no one-frame
## jumps; at a step boundary it equals that step's dip. Uses only the id and time: real
## and fake enemies flicker alike.
func flicker_dip(key: int) -> float:
	var t := time * flicker_rate
	var step := floori(t)
	return lerpf(_flicker_step_dip(step, key), _flicker_step_dip(step + 1, key),
		smoothstep(0.0, 1.0, t - float(step)))


## 0..1 dip of one flicker step: 28 % of steps dip fully, the rest dip up to 0.35.
func _flicker_step_dip(step: int, key: int) -> float:
	var h := absf(sin(float(step) * 12.9898 + float(key) * 78.233) * 43758.5453)
	h -= floorf(h)
	return 1.0 if h > 0.72 else h * 0.35


## Syncs the map, then redraws every layer (a board redraw is a whole-board redraw).
## LT-128: the queue order is the order the _draw callbacks run, which keeps each read of
## `last_pos` where it was: the ground entity half (ward pulse) reads last frame's, before
## EntityLayer refreshes it; the fx and overlay halves, ground and upright, read this
## frame's (F5). The drawn order is the tree's (GroundRoot first), not this one.
func _draw() -> void:
	if game == null or game.sim == null:
		return
	sync_map()  # O(1) unless the map changed; the map itself is drawn by map_layer
	phantom_layer.queue_redraw()
	ground_entity_layer.queue_redraw()
	entity_layer.queue_redraw()
	ground_fx_layer.queue_redraw()
	fx_layer.queue_redraw()
	ground_overlay.queue_redraw()
	overlay_layer.queue_redraw()


## LT-41: the static map layer (water, buildable and path cells, grid, start, lighthouse
## cell; LT-128: its "L" is upright and moved to OverlayLayer).
## Its draw commands are cached by the engine and re-issued only on set_map with a new map.
## Nothing here depends on towers, enemies, sanity or day/night (lighting is the canvas's).
## LT-143: tiles, grid lines and the two insets are one triangle array (BoardView.CellTris):
## 3 draw calls (sea, tiles, glyph), not ~1680.
class MapLayer extends Node2D:
	var map: MapDef
	var view := BoardView.new()  ## the board's view once added (tiles from GridTopology.polygon)
	var tris: BoardView.CellTris  ## LT-143: tiles, grid lines, start, lighthouse; set_map builds

	## Rebuilds the triangles and redraws only when `m` is a different map from the one drawn.
	func set_map(m: MapDef) -> void:
		if m == map:
			return
		map = m
		view.grid = m.grid
		view.look = CellLook.for_map(m)  # LT-160: null on square, so square tiles are unchanged
		tris = build_tris()
		queue_redraw()

	## Per cell its fill, then its 1 px grid line (LT-108 §3 site 1), then the start and
	## lighthouse insets: the order the per-polygon draw used, so blending is unchanged.
	## LT-160: on hex (view.look) each fill is tinted and the grid lines become seams.
	func build_tris() -> BoardView.CellTris:
		var m := map
		var out := BoardView.CellTris.new()
		for c in m.grid.cells():
			var color := BoardPalette.COLOR_WATER
			match m.kind_at(c):
				MapDef.Kind.BUILDABLE:
					color = Board.COLOR_BUILDABLE
				MapDef.Kind.PATH:
					color = Board.COLOR_PATH
			if view.look == null:
				view.mesh_fill_cell(out, c, color)
				view.mesh_outline_cell(out, c, Board.COLOR_GRID, 1.0)
			else:
				view.mesh_fill_cell(out, c, view.look.tint(c, color))
		if view.look != null:
			_add_seams(out)
		view.mesh_fill_cell(out, m.spawn, Board.COLOR_START, 4.0)
		view.mesh_fill_cell(out, m.lighthouse, Board.COLOR_LIGHTHOUSE, 4.0)
		return out

	## LT-160 (LT-149 D3): every shared hex edge once (and each map-edge one), over all fills:
	## faint between land cells, none inside water, a firm coast (CellLook.seam_of).
	func _add_seams(out: BoardView.CellTris) -> void:
		var m := map
		var look := view.look
		for c in m.grid.cells():
			var poly := look.polygon(c)
			for e in poly.size() >> 1:  # 12 points: corner, midpoint per hex edge
				var n := look.edge_neighbour(c, e)
				var on := m.grid.contains(n)
				if on and m.grid.index(n) < m.grid.index(c):
					continue
				var seam := CellLook.seam_of(m.kind_at(c), m.kind_at(n) if on else -1)
				if seam == CellLook.Seam.NONE:
					continue
				var faint := seam == CellLook.Seam.FAINT
				var col := CellLook.SEAM_FAINT if faint else CellLook.SEAM_COAST
				var w := CellLook.SEAM_FAINT_PX if faint else CellLook.SEAM_COAST_PX
				for k in 2:
					view.mesh_seam(out, poly[2 * e + k], poly[(2 * e + k + 1) % poly.size()], w,
						col)

	func _draw() -> void:
		if map == null:
			return
		var m := map
		# LT-66 §3: a sea backdrop below the tiles, so the strip right of the map (night, the
		# overlay hidden) and a pan past the map's edge show open sea, not the clear colour. It
		# spans the map grown by the play rect on every side: any clamped pan stays inside.
		var play := BoardView.play_rect()
		var bounds := m.grid.bounds()
		var sea := view.ground_rect(bounds).grow_individual(
			play.size.x, play.size.y, play.size.x, play.size.y)
		if view.proj != null:  # LT-128 §1: b2 draws only Board3D's margin; SeaPlane is past it
			sea = view.ground_rect(bounds).grow(view.cells_to_px(Board3D.SUB_MARGIN) + 1.0)
		draw_rect(sea, BoardPalette.COLOR_WATER)
		if tris != null:
			tris.draw(self)
