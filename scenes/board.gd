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
## LT-128 §1 (b2 split): what lies on the ground draws in GroundRoot, the Board's
## first child (behind it): MapLayer, PhantomLayer, then one GroundLayer per upright layer
## (GroundEntityLayer: auras, tower plates, slow marks, leash rings, claw lines;
## GroundFxLayer: ground effects; GroundOverlay: selection outline and rings), and the
## Game's Lighting (lights and sea fog). The upright layers (EntityLayer, FxLayer,
## OverlayLayer: figures, shot lines, the ghost glyph and the lighthouse "L") draw after it,
## so ground marks, ground fx and fog lie under the figures (§11 Q4, accepted).
## LT-174: RouteLayer, right above MapLayer in GroundRoot, highlights the next wave's planned
## routes by day (map v2: refreshed on ROUTE_PLANNED, which a v1 map never emits).
## LT-180: FloodLayer, between MapLayer and RouteLayer in GroundRoot: the day's flood forecast
## outline and the wave's rising / falling water (snapshot flood_*; FLOOD_* events: pulse, fade).
## LT-194: RiftLayer, the rifts (snapshot rifts / rift_*; RIFT_* events: pulse, fade): its
## ground crack in GroundRiftLayer right after RouteLayer, its upright count badge drawn
## before EntityLayer (creatures stand in front of badges). On a two-front map the camera
## fits the active side (FrontView): fit_front on a new map, follow_front at each dawn
## (Game) and from the HUD's front button (forced).

signal cell_clicked(cell: Vector2i)
signal outside_clicked  ## LT-28: a left click no control took that misses the grid
signal enemy_clicked(id: int)  ## LT-66 §4: a left click within PICK_RADIUS of a drawn enemy

## LT-84: the map colours (MapLayer). The leak red lives in BoardPalette and each attack
## look's colour in its LookCatalog row (LT-137). Constants used by one layer live in that layer.
const COLOR_BUILDABLE := Color(0.30, 0.36, 0.28)
const COLOR_PATH := Color(0.55, 0.48, 0.36)
const COLOR_GRID := Color(0, 0, 0, 0.25)
const COLOR_START := Color(0.45, 0.20, 0.20)
const COLOR_LIGHTHOUSE := Color(0.95, 0.90, 0.55)
## LT-244 (§2.1): the town ground. Streets are the land road (BoardPalette.COLOR_CHANNEL_LAND),
## yards COLOR_BUILDABLE, lots (and the church lot) one shade darker, the heath a dull grey-green.
const COLOR_TOWN_LOT := Color(0.26, 0.31, 0.24)
const COLOR_TOWN_HEATH := Color(0.33, 0.35, 0.30)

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
## LT-238 (LT-210 §9.2): the map_art folder painted island tops are read from ("" = none); the
## Game sets it before adding the board.
var art_dir := ""
## LT-128 §1: the ground half of the board (board-plane px), the Board's first child, drawn
## behind it: MapLayer, PhantomLayer, the three GroundLayers and (the Game adds it) Lighting.
var ground_root: Node2D
## LT-84: the drawing layers, in draw order. One set before _ready is kept (a test seam).
var flood_layer: FloodLayer  ## LT-180: the flood forecast and water, on the ground
var route_layer: RouteLayer  ## LT-174: the next wave's planned routes, on the ground
var rift_layer: RiftLayer  ## LT-194: the rifts' upright count badges (its crack: below)
var ground_rift_layer: GroundLayer  ## LT-194: rift_layer.draw_ground (the cracks)
var phantom_layer: PhantomLayer
var ground_entity_layer: GroundLayer  ## LT-128: entity_layer.draw_ground
var ground_fx_layer: GroundLayer  ## LT-128: fx_layer.draw_ground
var ground_overlay: GroundLayer  ## LT-128: overlay_layer.draw_ground
var entity_layer: EntityLayer
var fx_layer: FxLayer
var overlay_layer: OverlayLayer
var view := BoardView.new()  ## LT-35: cells <-> pixels; the only holder of the pixel scale
var camera := BoardCamera.new(view)  ## LT-66 §6.2: input -> the camera (keys, drag, wheel, edge)
var _mouse_in_window := true  ## LT-66 §6.2: no edge pan while the cursor is outside the window


func _ready() -> void:
	position = view.origin()  # LT-128 §2: fixed; the camera holds the pan
	ground_root = Node2D.new()
	ground_root.name = "GroundRoot"
	ground_root.show_behind_parent = true  # below every upright layer
	add_child(ground_root)
	move_child(ground_root, 0)
	map_layer = MapLayer.new()
	map_layer.view = view
	map_layer.art_dir = art_dir
	map_layer.name = "MapLayer"
	map_layer.show_behind_parent = true  # below the phantom and every ground layer
	ground_root.add_child(map_layer)
	sync_map()
	flood_layer = _add_layer(flood_layer if flood_layer != null else FloodLayer.new(),
		"FloodLayer", ground_root)
	route_layer = _add_layer(route_layer if route_layer != null else RouteLayer.new(),
		"RouteLayer", ground_root)
	rift_layer = rift_layer if rift_layer != null else RiftLayer.new()
	ground_rift_layer = _add_ground(rift_layer, "GroundRiftLayer")
	phantom_layer = _add_layer(phantom_layer if phantom_layer != null else PhantomLayer.new(),
		"PhantomLayer", ground_root)
	entity_layer = entity_layer if entity_layer != null else EntityLayer.new()
	fx_layer = fx_layer if fx_layer != null else FxLayer.new()
	overlay_layer = overlay_layer if overlay_layer != null else OverlayLayer.new()
	ground_entity_layer = _add_ground(entity_layer, "GroundEntityLayer")
	ground_fx_layer = _add_ground(fx_layer, "GroundFxLayer")
	ground_overlay = _add_ground(overlay_layer, "GroundOverlay")
	_add_layer(rift_layer, "RiftLayer")
	_add_layer(entity_layer, "EntityLayer")
	# LT-213 §5: building cards are drawn at 31-78 px per cell from 160 px art
	entity_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	overlay_layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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
		if changed:  # LT-128 §4: a new map is fitted at zoom 1
			fit_front()


## LT-194 §1: the active front (-1 land, 1 sea, 0 one-front or no sim), FrontView.active_side.
func active_side() -> int:
	if game == null or game.snapshot == null or game.reader == null:
		return 0
	return FrontView.active_side(game.snapshot, game.reader.config.waves)


## LT-194 §2.2 (b2): zoom 1 at once on the active side's fit (the whole map on a one-front
## map). sync_map calls it on a new map, Game._add_board_3d at boot.
func fit_front() -> void:
	camera.fit_rect = FrontView.fit_rect(view.map, active_side())
	camera.fit()


## LT-194 §2.2 (b2): eases to the active side's fit when the side changed (Game, at
## BUILD_STARTED), or always when `force` (the HUD's front button).
func follow_front(force := false) -> void:
	camera.follow(FrontView.fit_rect(view.map, active_side()), true, force)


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
## (board px) plus origin(), so draw and pick cannot drift apart.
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
		# LT-163: a flyer is drawn (and picked) at its altitude, a walker on its surface;
		# LT-154: a card enemy round its body centre (EntityLayer.enemy_centre)
		var d := p.distance_squared_to(o + entity_layer.enemy_centre(e.def, last_pos[id]))
		# LT-128 §5: the drawn body's size, floored for far rows
		# LT-154: a card bigger than the pick circle reaches its farthest edge
		var r := maxf(base_reach, view.cells_to_px(entity_layer.enemy_reach(e.def)))
		var reach := maxf(r * view.figure_scale(last_pos[id]), PICK_FLOOR_PX)
		if d > reach * reach or d > best_d or (d == best_d and best != 0 and id > best):
			continue
		best = id
		best_d = d
	return best


## LT-128 §5 step 2: the cell of the (non-post) tower whose upright letter plate
## (EntityLayer.LETTER_PLATE scaled by figure_scale round tower_anchor, as drawn; LT-213: its
## card's opaque pixels and plinth, EntityLayer.building_hit, when it has art) contains
## screen point `p`; the nearest (largest depth, drawn last) wins. OFF_BOARD when none. On a
## far row the plate is taller than the cell, so without it a click on the glyph would pick
## the cell behind. LT-177: a
## barricade's upright box (EntityLayer.barricade_hit: barricade_box scaled the same way,
## or its card's opaque pixels and HP bar) picks its cell too.
func tower_at_screen(p: Vector2) -> Vector2i:
	if game == null or game.snapshot == null or view.grid == null:
		return BoardView.OFF_BOARD
	var best := BoardView.OFF_BOARD
	var best_depth := -INF
	var local := p - view.origin()
	for t in game.snapshot.towers:
		if t.post:
			continue
		if not entity_layer.building_hit(t, local):  # LT-213: opaque card/plinth, else the plate
			continue
		var dep := view.depth(t.centre)
		if dep > best_depth:
			best = t.cell
			best_depth = dep
	for b in game.snapshot.barricades:  # LT-177: stakes and HP bar (LT-213: or its card)
		if not entity_layer.barricade_hit(b, local):
			continue
		var dep := view.depth(b.centre)
		if dep > best_depth:
			best = b.cell
			best_depth = dep
	# LT-217 §5: the lighthouse's tower, at the depth of the building's centre; LT-243/S14: the
	# painted look only on its card's opaque pixels or its plinth (Lighthouse3D.picks)
	var lh := game.board_3d.lighthouse if game.board_3d != null else null
	if lh != null and lh.visible and lh.is_built() and lh.picks(view.proj, p, _behind_lighthouse(p)):
		var centre := game.snapshot.map.lighthouse_centre()
		if view.depth(centre) > best_depth:
			best = game.snapshot.map.lighthouse
	return best


## LT-243/S14: whether the ground the board sees at `p` (cell_at_screen, which ignores the
## plinth) is one of the lighthouse's cells or lies behind its centre, so the plinth covers it.
## A cell in front of (or level with) the lighthouse hides the plinth's foot: that cell wins.
func _behind_lighthouse(p: Vector2) -> bool:
	var m := game.snapshot.map
	var cell := view.cell_at_screen(p)
	if cell == BoardView.OFF_BOARD or m.lighthouse_cells().has(cell):
		return true
	return view.depth(m.grid.centre(cell)) < view.depth(m.lighthouse_centre())  # larger is nearer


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


## Sim events for the effects (SHOT, BLAST, DIED, FAKE_DISSOLVED, LEAKED): FxLayer;
## LT-174: ROUTE_PLANNED for the route highlight: RouteLayer.
## LT-180: FLOOD_RISING / FLOOD_PEAK / FLOOD_RECEDED for the water's pulse and fade: FloodLayer.
## LT-194: RIFT_PLANNED / RIFT_OPENED / RIFT_CLOSED for the rifts' pulse and fade: RiftLayer.
func on_event(ev: SimEvent) -> void:
	entity_layer.on_event(ev)  # LT-249: a SHOT snaps its tower's aim before its effect is built
	fx_layer.on_event(ev)
	route_layer.on_event(ev)
	flood_layer.on_event(ev)
	rift_layer.on_event(ev)


## LT-25 §1: the attack look from the tower's current stats (so upgrades and branches
## change it). LT-104: LookCatalog.tower_look (a data/looks.json override, else the mode
## ladder, LookCatalog.derived_tower_look).
static func shot_kind(t: TowerRecord) -> String:
	return LookCatalog.tower_look(t)


## Advances effects time by `delta` seconds: the effects' ttl (FxLayer), the phantom
## path (PhantomLayer) and the flood's pulse and fade (FloodLayer, LT-180); LT-66: the
## camera's key/edge pan and ease. The Game calls it once per frame.
func tick_effects(delta: float) -> void:
	time += delta
	if game != null and is_inside_tree():  # LT-66 §6.2-§6.3: key and edge pan, the ease
		camera.tick(delta, game.get_local_mouse_position(), edge_pan_allowed())
	fx_layer.tick(delta)
	phantom_layer.tick(delta)
	flood_layer.tick(delta)
	rift_layer.tick(delta)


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
	if game == null or game.reader == null:
		return
	sync_map()  # O(1) unless the map changed; the map itself is drawn by map_layer
	flood_layer.queue_redraw()
	route_layer.queue_redraw()
	ground_rift_layer.queue_redraw()
	rift_layer.queue_redraw()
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
## LT-238 (LT-210 §9.2): a painted island (IslandArt.paintings, fitting) draws its png over its
## tiles, one more draw call each, so lights, fog, rings, plates, the flood and every other ground
## mark still draw over it and the 3D tops show it through the BoardViewport texture.
class MapLayer extends Node2D:
	var map: MapDef
	var view := BoardView.new()  ## the board's view once added (tiles from GridTopology.polygon)
	var tris: BoardView.CellTris  ## LT-143: tiles, grid lines, start, lighthouse; set_map builds
	var art_dir := ""  ## LT-238: the map_art folder ("" = no painted tops)
	## LT-238: [Texture2D, Rect2 board units] per fitting painting; set_map loads them
	var paintings: Array[Array] = []
	## LT-244: the town of `map` (TownPlan.of; empty without a town or a look), drawn with it
	var town: Dictionary[Vector2i, TownPlan.Role] = {}

	## Rebuilds the triangles and redraws only when `m` is a different map from the one drawn.
	func set_map(m: MapDef) -> void:
		if m == map:
			return
		map = m
		view.grid = m.grid
		view.look = CellLook.for_map(m)  # LT-160: null on square, so square tiles are unchanged
		town.clear()
		if view.look != null:
			town = TownPlan.of(m)  # LT-244: the town is drawn into the board texture
		tris = build_tris()
		paintings = load_paintings()
		queue_redraw()

	## LT-238: the fitting paintings of `map` in art_dir as [texture, bbox]; a png that does not
	## load is skipped (with an error), so that island keeps its procedural look.
	func load_paintings() -> Array[Array]:
		var out: Array[Array] = []
		for e in IslandArt.paintings(map, art_dir):
			if not e["ok"]:
				continue
			var tex := IslandArt.load_texture(e["png"])  # LT-246: through the import (exports)
			if tex == null:
				push_error("MapLayer: cannot load %s" % e["png"])
				continue
			out.append([tex, e["bbox"]])
		return out

	## Per cell its fill, then its 1 px grid line (LT-108 §3 site 1), then the start and
	## lighthouse insets: the order the per-polygon draw used, so blending is unchanged.
	## LT-160: on hex (view.look) each fill is tinted and the grid lines become seams.
	## LT-174: a v2 map draws ROCK grey, its channels as shoal (fill_color) and a start inset
	## on every entry; a v1 map has neither ROCK nor more than its one spawn, so it is unchanged.
	func build_tris() -> BoardView.CellTris:
		var m := map
		var out := BoardView.CellTris.new()
		for c in m.grid.cells():
			var color := fill_color(m, m.kind_at(c), m.side_of(c))
			if view.look == null:
				view.mesh_fill_cell(out, c, color)
				view.mesh_outline_cell(out, c, Board.COLOR_GRID, 1.0)
			else:
				view.mesh_fill_cell(out, c, view.look.tint(c, color))
		for c in town:  # LT-244 §6: the town cells, tinted like board cells
			view.mesh_fill_cell(out, c, view.look.tint(c, town_color(town[c])))
		if view.look != null:
			_add_seams(out)
		var starts: Array[Vector2i] = [m.spawn]
		if m.version >= 2:
			starts = m.entries
		for s in starts:
			view.mesh_fill_cell(out, s, Board.COLOR_START, 4.0)
		for l in m.lighthouse_cells():  # LT-234: every cell of the building
			view.mesh_fill_cell(out, l, Board.COLOR_LIGHTHOUSE, 4.0)
		return out

	## LT-244 (§2.1): the ground colour of a town cell of `role`.
	static func town_color(role: TownPlan.Role) -> Color:
		match role:
			TownPlan.Role.STREET:
				return BoardPalette.COLOR_CHANNEL_LAND
			TownPlan.Role.YARD:
				return Board.COLOR_BUILDABLE
			TownPlan.Role.HEATH:
				return Board.COLOR_TOWN_HEATH
		return Board.COLOR_TOWN_LOT

	## The tile colour of kind `k` on map `m`: water, land, path (v1) or channel (v2), rock.
	## LT-194 §4: `side` (MapDef.side_of) gives a v2 land channel COLOR_CHANNEL_LAND and a
	## sea island COLOR_ISLAND_SEA; side 0 (the spine, one-front maps) keeps today's colours.
	static func fill_color(m: MapDef, k: int, side := 0) -> Color:
		match k:
			MapDef.Kind.BUILDABLE:
				return BoardPalette.COLOR_ISLAND_SEA if side == 1 else Board.COLOR_BUILDABLE
			MapDef.Kind.PATH:
				if m.version < 2:
					return Board.COLOR_PATH
				return BoardPalette.COLOR_CHANNEL_LAND if side == -1 else BoardPalette.COLOR_CHANNEL
			MapDef.Kind.ROCK:
				return BoardPalette.COLOR_ROCK
		return BoardPalette.COLOR_WATER

	## LT-160 (LT-149 D3): every shared hex edge once (and each map-edge one), over all fills:
	## faint between land cells, none inside water, a firm coast (CellLook.seam_of).
	## LT-244 (§6): a town cell counts as its role's kind (TownPlan.kind_of), so column 0's west
	## edges get the seam against the town cell (a faint one between land and a lot), not the
	## map-edge coast; then the town's own edges once each (a town-town edge from its smaller
	## id; an edge to the map was drawn from the map side), the town's rim a coast.
	func _add_seams(out: BoardView.CellTris) -> void:
		var m := map
		var look := view.look
		for c in m.grid.cells():
			for e in look.polygon(c).size() >> 1:  # 12 points: corner, midpoint per hex edge
				var n := look.edge_neighbour(c, e)
				var on := m.grid.contains(n)
				if on and m.grid.index(n) < m.grid.index(c):
					continue
				_seam(out, c, e, m.kind_at(c), _kind(n))
		for c in town:
			for e in look.polygon(c).size() >> 1:
				var n := look.edge_neighbour(c, e)
				if m.grid.contains(n) or (town.has(n) and n < c):
					continue
				_seam(out, c, e, TownPlan.kind_of(town[c]), _kind(n))

	## The kind across an edge: the map cell's, a town cell's role kind, else -1 (off the map).
	func _kind(n: Vector2i) -> int:
		if map.grid.contains(n):
			return map.kind_at(n)
		if town.has(n):
			return TownPlan.kind_of(town[n])
		return -1

	## The seam (CellLook.seam_of `a` against `b`) along hex edge `e` of `c`, if any.
	func _seam(out: BoardView.CellTris, c: Vector2i, e: int, a: int, b: int) -> void:
		var seam := CellLook.seam_of(a, b)
		if seam == CellLook.Seam.NONE:
			return
		var poly := view.look.polygon(c)
		var faint := seam == CellLook.Seam.FAINT
		var col := CellLook.SEAM_FAINT if faint else CellLook.SEAM_COAST
		var w := CellLook.SEAM_FAINT_PX if faint else CellLook.SEAM_COAST_PX
		for k in 2:
			view.mesh_seam(out, poly[2 * e + k], poly[(2 * e + k + 1) % poly.size()], w, col)

	func _draw() -> void:
		if map == null:
			return
		var m := map
		# LT-66 §3: a sea backdrop below the tiles, so a pan past the map's edge shows open
		# sea, not the clear colour. LT-128 §1: only Board3D's margin; SeaPlane is past it.
		var bounds := TownPlan.ground_bounds(m)  # LT-244: the town's ground too
		var sea := view.ground_rect(bounds).grow(view.cells_to_px(Board3D.SUB_MARGIN) + 1.0)
		draw_rect(sea, BoardPalette.COLOR_WATER)
		if tris != null:
			tris.draw(self)
		for p: Array in paintings:
			draw_texture_rect(p[0], view.ground_rect(p[1]), false)
