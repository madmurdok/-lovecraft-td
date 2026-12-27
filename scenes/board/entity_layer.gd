class_name EntityLayer
extends BoardLayer
## LT-84 (LT-65 §3.4): the board's entities, drawn each board redraw above the phantom path
## and below the effects: aura discs (Elder Sign ward, Searchlight sweep), towers (plate
## tinted by lit / shadow state and the BUILD preview, OverlayLayer.preview_cast), enemies
## (interpolated by the clock alpha, flicker, markers, HP bars) and summoned allies. LT-32:
## a reserve post (TowerRecord.post) is not a tower: its men are drawn as small rifleman
## figures (_draw_post), with no plate, letter, border or level pips. Reads
## the snapshot only (LT-85). Writes `board.last_pos` (enemy id -> drawn position), which the ward
## pulse, FxLayer's hit positions and astray spots read.
## LT-128 §1 (LT-126 L1): the ground parts (aura discs, tower plates and borders, slow-mark
## rings, summon leash rings, ally claw lines) draw in draw_ground on the GroundEntityLayer,
## under every figure; _draw keeps the upright figures. LT-128 I2: body_anchor and
## tower_anchor are the one place a body or a tower glyph is anchored, for draw and pick.
## LT-177: barricades (snapshot.barricades): a plank bed on the ground, stakes and an HP bar
## as a figure in the depth-sorted pass, anchored like a tower.
## LT-213: a tower, barricade or post with a painted card (BuildingArt) draws the card instead
## (towers on a hex plinth, _draw_plinths; no ground plate); a key without art keeps the marker.
## LT-249: a card with an aim layer (BuildingArt `aim`) turns it towards its target (`aims`,
## TowerAim; aim_transform projects heading and elevation into the board view).

const LIT_MARK_COLOR := Color(1.0, 0.95, 0.6)  ## LT-30: tower inside a beam
## LT-70 §5: the plate fill of a lit (amber) and a shadowed (violet) tower, and the weight
## the BUILD preview mixes them into COLOR_TOWER with (fainter than the night state, still
## clearly tinted). The night CanvasModulate (Lighting.AMBIENT_NIGHT ~0.3) greys a pale
## tint out, so the fills are saturated and each state also gets a border (STATE_BORDER px)
## over 1 that stays bright under the darkness, as COLOR_ASTRAY does.
const LIT_TINT := Color(1.0, 0.6, 0.15)
const SHADOW_TINT := Color(0.5, 0.28, 0.95)
const LIT_BORDER := Color(2.8, 1.7, 0.35)
const SHADOW_BORDER := Color(1.5, 0.7, 3.2)
const PREVIEW_TINT_WEIGHT := 0.55
## LT-117: a disabled tower's plate (t.disabled, e.g. a night-gaunt lift) is darkened by this.
const DISABLED_DIM := 0.6
const STATE_BORDER := 3.0
const PREVIEW_BORDER := 2.0
const SHADOW_MARK_COLOR := Color(0.22, 0.12, 0.4)  ## LT-70 §5: the shadowed corner dot
const SHADOW_MARK_RIM := Color(0.85, 0.8, 1.0)  ## its pale rim (reads on a dark plate)
const WARD_SHADOW_FILL := Color(0.05, 0.02, 0.1, 0.22)  ## LT-70 §5: a sign's shadow area
const COLOR_TOWER := Color(0.75, 0.75, 0.80)
const COLOR_ENEMY := Color(0.55, 0.85, 0.55)
const COLOR_ENEMY_MAD := Color(1.0, 0.25, 0.15)  ## LT-23 Q10: hostile tint in madness
const COLOR_ENEMY_OUTLINE := Color(0.03, 0.0, 0.02)  ## LT-23 Q10: dark outline in madness
const COLOR_HP_BACK := Color(0.2, 0, 0)
const COLOR_HP := Color(0.9, 0.2, 0.2)
const COLOR_DEBUG_FAKE := Color(1, 0, 1)  ## debug outline (--reveal-fakes), LT-12 §1
const COLOR_LETTER_PLATE := Color(0.06, 0.05, 0.08)  ## LT-28: contrast plate under the letter
## LT-108 F3: tower marks are offsets from the cell centre (square: today's positions in the
## 28 px plate, the tile inset by PLATE_INSET). Whether they suit a hex plate is LT-64's.
const PLATE_INSET := 6.0  ## the tower plate inside its tile, px
const LETTER_PLATE := Rect2(-10, -10, 15, 19)  ## from the centre, under the 16 px letter
const GLYPH_OFFSET := Vector2(-6, 6)  ## the tower letter's baseline (and the ghost's)
const STATE_MARK_OFFSET := Vector2(8, -8)  ## the lit / shadowed corner dot
const PIP_OFFSET := Vector2(-11, 8)  ## the first 4x4 level pip; each next one PIP_STEP right
const PIP_STEP := 6.0
const BRANCH_OFFSET := Vector2(5, -3)  ## the L3 branch letter
const WARD_COLOR := Color(0.9, 2.0, 1.6)
const WARD_IDLE_ALPHA := 0.25
const WARD_PULSE_LOW := 0.75  ## active ring pulses between this and WARD_ACTIVE_ALPHA
const WARD_ACTIVE_ALPHA := 1.0
const WARD_PULSE_HZ := 1.5
const WARD_TURN_SECONDS := 12.0
const MARK_SLOW_CELLS := 0.34
const MARK_VULN := Color(1.6, 0.7, 2.2)
const MARK_BLEED := Color(1.7, 0.2, 0.15)  ## LT-29: bleed drops below the body
const BLEED_DROP_SECONDS := 0.5  ## one drip loop (decoration, real time)
## LT-49 Searchlight: a faint lit disc at the aura radius with a beam wedge sweeping round
## once per SEARCH_SWEEP_SECONDS; brighter while a drawn enemy is inside (ward_alpha).
const SEARCHLIGHT_COLOR := Color(2.4, 2.2, 1.5)
const SEARCH_SWEEP_SECONDS := 5.0
const SEARCH_CONE := 0.45  ## half angle of the sweeping wedge, radians
const SEARCH_DISC_ALPHA := 0.07
const REVEALED_ALPHA := 0.45  ## body alpha of a revealed fake
## A revealed fake: a ghost-grey body, a bold amber ring outside the dashed slow mark and
## an amber slash across the body ("exposed, ignore"), unlike any other enemy marker.
const REVEALED_BODY := Color(0.62, 0.62, 0.72)
const REVEALED_MARK := Color(2.6, 1.3, 0.3)
const REVEALED_RING_CELLS := 0.44
const REVEALED_SLASH_CELLS := 0.3  ## half length of the slash
## LT-52 Summoning Circle: the tower's rim and letter, a faint leash ring (summon_leash) and
## its units: a bone body with a violet rim (a Byakhee also gets two wing strokes), a teal
## HP bar under the body (enemy bars are red, above), a claw line to the enemy it holds.
## LT-32 §4: a reserve post's figures. The night CanvasModulate (~0.3) would sink the
## attack colour, so the figures are drawn brighter than 1 (as the state borders are),
## over a dark rim that keeps them apart from the tile.
const POST_GLOW := 2.6  ## multiplier on the attack colour of a post's figures
const POST_RIM := Color(0.02, 0.02, 0.03)
const POST_SPREAD_CELLS := 0.3  ## between two figures' centres
const POST_HEAD_CELLS := 0.07  ## head radius
const POST_BODY_CELLS := 0.2  ## body length, neck to feet
const SUMMON_COLOR := Color(2.2, 0.8, 1.7)
const ALLY_BODY := Color(0.86, 0.8, 0.68)
const ALLY_HP := Color(0.35, 1.6, 1.25)
const ALLY_RADIUS_CELLS := 0.2
const SUMMON_RING_ALPHA := 0.18
const BANISH_LID_CELLS := 0.33
## LT-177: a barricade: a dark plank bed on its channel tile (ground), a row of upright stakes
## with a cross rail (figure) and an HP bar above them. The bar is amber, not the enemies' red.
const BARRICADE_BED := Color(0.2, 0.13, 0.07, 0.85)
const BARRICADE_RIM := Color(0.55, 0.38, 0.2)
const BARRICADE_WOOD := Color(0.62, 0.43, 0.24)
const BARRICADE_DARK := Color(0.16, 0.1, 0.05)  ## stake outlines and the rail's shade
const BARRICADE_HP := Color(0.95, 0.7, 0.25)
const BARRICADE_INSET := 5.0  ## the bed inside its tile, px
const BARRICADE_STAKES := 4
const BARRICADE_W_CELLS := 0.62  ## the stake row's width
const BARRICADE_H_CELLS := 0.42  ## a stake's height above the anchor
const BARRICADE_BAR_CELLS := 0.62  ## HP bar width; it sits above the stakes


## LT-213 §4: a tower with a painted card (BuildingArt) stands on a hex plinth drawn here.
const PLINTH_H := 0.14  ## cells above the cell surface
const PLINTH_INSET := 0.88  ## the plinth hex vs the cell hex
const PLINTH_TOP := Color("#2b4549")
const PLINTH_SIDE := Color("#14262a")  ## faces turned left (towards the light)
const PLINTH_SIDE_DARK := Color("#0b1618")  ## faces turned right
const PLINTH_RIM_W := 1.5
const PLINTH_STATE_WEIGHT := 0.3  ## plate_color's weight in a lit / shadowed / preview top
const PLINTH_FACE_MIN := 0.5  ## px²: a face with a smaller screen area is not drawn (edge-on)
const NOTCH_COLOR := Color(1.0, 0.85, 0.45)  ## level notches and the branch letter
const NOTCH_FRONT_CELLS := 0.4  ## the notch row: this far in front of the centre
const NOTCH_SIZE := 3.0  ## px at figure scale 1
const NOTCH_STEP := 5.0
const CARD_GLOW_DAY := 0.35  ## a card's glow layer alpha by day; 1.0 at full night
const ENEMY_CARD_MAD_WEIGHT := 0.5  ## LT-155 Q3: card colours' share moved to the red at full madness
const ENEMY_CARD_RING_MAX := 0.5  ## LT-155 §5: cap of a card's overlay ring radius, cells
const ENEMY_CARD_BAR_GAP := 2.0  ## px between a card's top edge and its HP bar
const ENEMY_BAR_H := 4.0  ## the enemy HP bar's height, px
const FLYER_SHADOW_CELLS := Vector2(0.6, 0.2)  ## LT-155 §3 (Q2): a card flyer's ground ellipse
const FLYER_SHADOW_ALPHA := 0.35  ## its alpha, times the body alpha
const CARD_MARK_INSET := Vector2(-2, 6)  ## the lit / shadow dot from the card's top right
const BARRICADE_FOOT_CELLS := 0.12  ## a barricade card's foot, south of the cell centre
const BARRICADE_DAMAGED_AT := 0.5  ## hp fraction below which a variant's "<key>-damaged" shows
const POST_MAN_STEP := 11.0  ## px between two post men at figure scale 1
const POST_MAN_SHIFT := 0.0  ## px: the men's offset from the post's centre (LT-251: centred)
const POST_MARK_RISE := 24.0  ## px: the post's dot above its foot
## LT-251 (owner: "Ореол игрой, в этом релизе"): a soft round halo of light round each post
## man's hand lantern (Card.glow_point), additive, in the post's attack colour.
const POST_HALO_CELLS := 0.3  ## halo radius in cells at figure scale 1
const POST_HALO_DAY := 0.0  ## halo alpha by day; rises to 1.0 at full night
const POST_HALO_GAIN := 0.6  ## the attack colour's share added at the halo's centre (picked by eye)
const HALO_TEX_SIZE := 64  ## px across the halo's radial texture (drawn at 10-25 px radius)
const POST_CHEST := 0.5  ## a post's shot origin: this share of the man's height
## LT-249 §1.3: the turned aim layer. AIM_U: cells of the probe vector the heading and elevation
## are projected with; AIM_SHORTEST: the shortest drawn barrel (pointing at the viewer), of its
## length at rest; AIM_BEHIND_Y: a flat heading further away than this (sin, ~20 deg past level)
## draws the aim layer behind the body; AIM_RECOIL: the barrel share the muzzle moves back.
const AIM_U := 0.5
const AIM_SHORTEST := 0.45
const AIM_BEHIND_Y := 0.35
const AIM_RECOIL := 0.1

## LT-126 (LT-64 §1.3): the kinds of the one depth-sorted figure pass, in their tie order:
## at equal depth towers are drawn first, then enemies, then allies (the top-down order, so
## equal depths keep the old draw order). LT-128: the summon leash ring left this
## pass for the ground (draw_ground). LT-177: barricades last (appended, so the older tie
## order is unchanged). LT-244: town walkers (SimSnapshot.town_walkers) after them, likewise.
enum Fig { TOWER, ENEMY, ALLY, BARRICADE, WALKER }

var _flicker := 0.0  ## board.flicker_strength() for this draw's enemies (_draw_figures)
var _madness := 0.0  ## the sanity madness grade for this draw's enemies (_draw_figures)
## LT-128 §3.2 (b2): the CPU light gain of the figure being drawn (_lit); day (and a board
## without a Game Lighting) leaves _tint false, so every colour is drawn as given.
var figure_light := FigureLight.new()
var _tint := false
var _gain := Color.WHITE
## LT-128 §3.1: the figure being drawn: its scale k (view.figure_scale) and anchor, which its
## text (_figure_text) and 3D-placed parts read; set per figure in _draw_figures.
var _fig_k := 1.0
var _fig_a := Vector2.ZERO
## LT-261: the enemy figure being drawn walks right, so its card (painted facing left) is
## mirrored about its foot; set per figure in _draw_figures from the records' facing().
var _fig_flip := false
var _faces: Dictionary[int, int] = {}  ## enemy id -> its side at the last draw (-1 / 1)
## LT-213: the building cards; a key without art draws today's marker (tests may swap it).
var art := BuildingArt.shared()
## LT-154: the enemy cards, keyed by enemy def id; a kind without art draws today's circle.
var enemy_art := BuildingArt.enemies()
## LT-249 §1.2: where each aim card's turning part points (presentation only).
var aims := TowerAim.new()
## LT-213/S10: per cell [side faces, closed top ring] of the plinth in board px (plinth_faces,
## plinth_top), valid for the camera and map in the _plinth_* fields; _plinth_entry clears it
## when any of them changed, so a still camera builds no arrays per frame.
var _plinth_cache: Dictionary[Vector2i, Array] = {}
var _plinth_target := Vector2(INF, INF)
var _plinth_distance := INF
var _plinth_tilt := INF
var _plinth_fov := INF
var _plinth_viewport := Vector2.ZERO
var _plinth_grid: GridTopology
var _plinth_map: MapDef
var _plinth_epoch := 0  ## LT-260: bumped each time _plinth_sync drops the cache (camera/map change)
## LT-260 (option A): every tower plinth of a frame as ONE vertex-coloured triangle array
## (_draw_plinths), drawn before the depth-sorted figures. The geometry and the ungained colours
## are rebuilt (_build_plinth_batch) only when the camera (_plinth_epoch) or a plinth's cell or
## colours (_plinth_sig: [cell, top colour, rim colour] per plinth, depth order) change; at night
## only the colours are re-gained per frame (_gained_plinth_colors).
var _pb_sig: Array = []
var _pb_epoch := -1
var _pb_points := PackedVector2Array()
var _pb_indices := PackedInt32Array()
var _pb_base := PackedColorArray()  ## per vertex, before the figure light gain
var _pb_owner := PackedInt32Array()  ## per vertex: its plinth (_pb_centres index); -1 = rim
var _pb_centres := PackedVector2Array()  ## per plinth: the tower centre the gain is read at
var _pb_colors := PackedColorArray()  ## the gained colours, refilled per frame at night
var plinth_batch_cells: Array[Vector2i] = []  ## the batch's plinths, in draw (depth) order
var plinth_batch_counts: Array[int] = []  ## per plinth: faces + top, as draw_plinth returns
var plinth_batch_rebuilds := 0  ## how many times the batch geometry was rebuilt (tests)
## LT-251: the post halos' canvas item, a child of this layer's (drawn after every figure) with
## an ADD + UNSHADED material like Lighting's TowerGlowLayer, so a halo adds light instead of
## covering what is under it. Cleared and refilled by each _draw (_draw_halo).
var _halo_ci := RID()
static var _halo_tex: GradientTexture2D
var _halo_mat: CanvasItemMaterial


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _halo_ci.is_valid():
		RenderingServer.free_rid(_halo_ci)


func _draw() -> void:
	_begin_halos()
	if not has_sim():
		return
	_draw_figures(game.snapshot)


## LT-249 §1.2: a sim event (Board.on_event): a SHOT snaps its tower's aim (heading, elevation,
## tracked target, recoil).
func on_event(ev: SimEvent) -> void:
	if ev.type != SimEvent.Type.SHOT or not has_sim():
		return
	aims.art = art
	aims.on_shot(game.snapshot.tower(ev.id), ev.data, board.time)


## LT-251: creates the halo canvas item on first use, then clears last frame's halos.
func _begin_halos() -> void:
	if not _halo_ci.is_valid():
		_halo_ci = RenderingServer.canvas_item_create()
		RenderingServer.canvas_item_set_parent(_halo_ci, get_canvas_item())
		_halo_mat = CanvasItemMaterial.new()
		_halo_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_halo_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		RenderingServer.canvas_item_set_material(_halo_ci, _halo_mat.get_rid())
	RenderingServer.canvas_item_clear(_halo_ci)


## LT-128 §1 (LT-126 L1): the ground half, on `ci` (the GroundEntityLayer), under every
## figure: the auras, then tower plates, slow marks, leash rings and claw lines in the
## figure tie order (towers, enemies, leashes, allies; the ground needs no depth sort). It
## runs before _draw in a frame (Board._draw), so the ward pulse reads last frame's
## `board.last_pos` as before; the claw line reads this frame's positions from `pos`.
func draw_ground(ci: CanvasItem) -> void:
	if not has_sim():
		return
	var s := game.snapshot
	_draw_auras(s, ci)
	_begin_figures()
	for t in s.towers:
		if not t.post and art.tower_card(t) == null:  # LT-213: a card's plinth replaces the plate
			_draw_tower_ground(ci, t)
	for b in s.barricades:
		_draw_barricade_ground(ci, b)
	var pos: Dictionary[int, Vector2] = {}
	for e in s.enemies:
		var p := e.position(alpha)
		pos[e.id] = p
		_draw_enemy_ground(ci, e, p)
	for t in s.towers:
		if LookCatalog.row(Board.shot_kind(t))["area"] == "summon_ring":
			_draw_leash(ci, t)
	for a in s.allies:
		_draw_ally_ground(ci, a, a.position(alpha), pos)


## LT-128 I2: where an upright body standing at ground point `p` (cells) is drawn, in board
## px (project's frame). Board.enemy_at_screen picks round the same point (+ origin()).
## LT-163 (LT-149 §4.4): on the surface under p (view.on_surface).
func body_anchor(p: Vector2) -> Vector2:
	return view.on_surface(p)


## LT-163 (LT-149 §4.4): the anchor of a body that may fly: body_anchor, and for a flyer
## (`flying`) moved up to the absolute view.flight_h(), so it does not hop at coasts. Through
## body_anchor either way, so draw, pick and fx endpoints still share it (LT-128 I2).
func figure_anchor(p: Vector2, flying: bool) -> Vector2:
	if not flying:
		return body_anchor(p)
	return body_anchor(p) + view.project(p, view.flight_h()) - view.on_surface(p)


## LT-154: the card enemy kind `def` is drawn with (key = def id), or null: a circle.
func enemy_card(def: EnemyDef) -> BuildingArt.Card:
	return enemy_art.card(def.id) if def != null else null


## LT-154 (LT-155 §4, LT-128 I2): the body centre of an enemy of kind `def` at ground point
## `p` (cells), in board px as drawn (figure scale included): figure_anchor plus the card's
## `center` - `anchor`, or figure_anchor for a kind without a card. Draw (overlay rings),
## pick (Board.enemy_at_screen) share it.
func enemy_centre(def: EnemyDef, p: Vector2) -> Vector2:
	var a := figure_anchor(p, def != null and def.flying)
	var c := enemy_card(def)
	if c == null:
		return a
	return a + (c.center - c.foot) * card_scale(c, view.figure_scale(p))


## LT-128 I2: where the glyph and marks of the tower on `cell` are drawn, in board px (the
## cell centre on its surface). LT-213: also a card building's plinth base and the shot origin
## of a tower without art (muzzle_anchor).
func tower_anchor(cell: Vector2i) -> Vector2:
	return view.cell_centre(cell)


## LT-213 §6: the plinth top centre of `cell` in board px, where a tower card's foot stands:
## the cell centre projected at its surface height plus PLINTH_H.
func building_top(cell: Vector2i) -> Vector2:
	return view.project(view.grid.centre(cell), view.cell_h(cell) + PLINTH_H)


## LT-213 §4: where a shot of tower `t` leaves, in board px: the art's muzzle point (scaled
## from the card's foot on building_top), else building_top; a post's men's chest; a building
## without art keeps tower_anchor (today's glyph).
func muzzle_anchor(t: TowerRecord) -> Vector2:
	var k := view.figure_scale(t.centre)
	if t.post:
		var man := art.card(BuildingArt.KEY_POST_MAN)
		if man == null:
			return tower_anchor(t.cell)
		var foot := view.project(t.centre, view.cell_h(t.cell))
		return foot + Vector2(POST_MAN_SHIFT * k, -man.foot.y * POST_CHEST * card_scale(man, k))
	var c := art.tower_card(t)
	if c == null:
		return tower_anchor(t.cell)
	if c.has_aim():  # LT-249 §1.3: the turned barrel's tip, recoil included
		return aim_transform(t, c, k) * c.muzzle
	var top := building_top(t.cell)
	if not c.has_muzzle():
		return top
	return top + (c.muzzle - c.foot) * card_scale(c, k)


## LT-213: muzzle_anchor of the tower (or post) on `cell`; tower_anchor when none stands there
## (a shot line drawn after its tower was sold).
func muzzle_at(cell: Vector2i) -> Vector2:
	if has_sim():
		for t in game.snapshot.towers:
			if t.cell == cell:
				return muzzle_anchor(t)
	return tower_anchor(cell)


## LT-213: the card a cell figure (tower, post or barricade record) is drawn with, or null:
## the figure draws today's marker. A post needs the man's art, a barricade its variant's
## (LT-250: barricade_card).
func figure_card(rec: Object) -> BuildingArt.Card:
	if rec is BarricadeRecord:
		return barricade_card(rec as BarricadeRecord)
	var t := rec as TowerRecord
	if t == null:
		return null
	return art.card(BuildingArt.KEY_POST_MAN) if t.post else art.tower_card(t)


## LT-250 D6: the card barricade `b` is drawn and clicked with: its cell's variant, that
## variant's own damaged card below BARRICADE_DAMAGED_AT of its HP when painted; null without
## barricade art (today's stakes). The one selection for drawing, figure sort and click test.
func barricade_card(b: BarricadeRecord) -> BuildingArt.Card:
	return art.barricade_card(b.cell, _barricade_frac(b) < BARRICADE_DAMAGED_AT)


## LT-250: barricade `b`'s HP fraction in [0, 1] (0 for a record without max HP).
func _barricade_frac(b: BarricadeRecord) -> float:
	return clampf(b.hp / b.max_hp, 0.0, 1.0) if b.max_hp > 0.0 else 0.0


## LT-213: board px per art px of card `c` drawn at figure scale `k` (160 art px = one cell).
func card_scale(c: BuildingArt.Card, k: float) -> float:
	return view.cells_to_px(k) / c.px_per_cell


## LT-213: the board-px rect of card `c` with its foot at `foot`, at figure scale `k`.
func card_rect(c: BuildingArt.Card, foot: Vector2, k: float) -> Rect2:
	var s := card_scale(c, k)
	return Rect2(foot - c.foot * s, c.size * s)


## LT-213 §2: the plinth hex of `cell` (GridTopology.polygon shrunk to PLINTH_INSET round the
## centre) projected at height `h` (cells), in board px, in the polygon's corner order.
func plinth_ring(cell: Vector2i, h: float) -> PackedVector2Array:
	var c := view.grid.centre(cell)
	var out := PackedVector2Array()
	for p in view.grid.polygon(cell):
		out.append(view.project(c + (p - c) * PLINTH_INSET, h))
	return out


## LT-213 §2: the plinth side faces of `cell` that face the camera, each [base a, base b,
## top b, top a] in board px: a face whose projected quad winds clockwise on screen (positive
## signed area, y down) is turned towards the viewer; an edge-on face (< PLINTH_FACE_MIN) is
## skipped. Their order follows the polygon's corners. Cached per camera (_plinth_entry): the
## caller must not modify the returned array.
func plinth_faces(cell: Vector2i) -> Array[PackedVector2Array]:
	return _plinth_entry(cell)[0]


## LT-213 §2: the plinth top ring of `cell` (plinth_ring at cell_h + PLINTH_H) closed by its
## first corner repeated at the end (draw_polyline's outline). Cached as plinth_faces.
func plinth_top(cell: Vector2i) -> PackedVector2Array:
	return _plinth_entry(cell)[1]


## Drops the plinth cache (and bumps _plinth_epoch) when the camera, grid or map changed since
## it was filled.
func _plinth_sync() -> void:
	var p := view.proj
	if p.target != _plinth_target or p.distance != _plinth_distance \
			or p.tilt_deg != _plinth_tilt or p.fov_deg != _plinth_fov \
			or p.viewport_size != _plinth_viewport or view.grid != _plinth_grid \
			or view.map != _plinth_map:
		_plinth_cache.clear()
		_plinth_epoch += 1
		_plinth_target = p.target
		_plinth_distance = p.distance
		_plinth_tilt = p.tilt_deg
		_plinth_fov = p.fov_deg
		_plinth_viewport = p.viewport_size
		_plinth_grid = view.grid
		_plinth_map = view.map


func _plinth_entry(cell: Vector2i) -> Array:
	_plinth_sync()
	if _plinth_cache.has(cell):
		return _plinth_cache[cell]
	var base := view.cell_h(cell)
	var lo := plinth_ring(cell, base)
	var hi := plinth_ring(cell, base + PLINTH_H)
	var faces: Array[PackedVector2Array] = []
	var n := lo.size()
	for i in n:
		var j := (i + 1) % n
		var face := PackedVector2Array([lo[i], lo[j], hi[j], hi[i]])
		if _signed_area(face) > PLINTH_FACE_MIN:
			faces.append(face)
	var top := hi.duplicate()
	top.append(hi[0])
	var entry := [faces, top]
	_plinth_cache[cell] = entry
	return entry


static func _signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return a * 0.5


## LT-213 §2: the plinth of `cell` on `ci`: the camera-facing side faces (left-turned ones
## lighter), then the top in `top_col` and its rim (`rim`, PLINTH_RIM_W). Colours of the
## faces and the top are multiplied by `gain` (rgb; its alpha is the plinth's alpha).
## Returns the number of filled polygons (faces + top).
func draw_plinth(ci: CanvasItem, cell: Vector2i, top_col: Color, rim: Color,
		gain := Color.WHITE) -> int:
	var faces := plinth_faces(cell)
	for face in faces:
		var mid := (face[0] + face[1]) * 0.5 - tower_anchor(cell)
		ci.draw_colored_polygon(face, _shaded(PLINTH_SIDE if mid.x < 0.0 else PLINTH_SIDE_DARK,
			gain))
	var top := plinth_top(cell)  # closed ring: the fill ignores the repeated corner
	ci.draw_colored_polygon(top, _shaded(top_col, gain))
	ci.draw_polyline(top, Color(rim, rim.a * gain.a), PLINTH_RIM_W)
	return faces.size() + 1


static func _shaded(c: Color, gain: Color) -> Color:
	return Color(c.r * gain.r, c.g * gain.g, c.b * gain.b, c.a * gain.a)


## LT-260: whether tower `t` stands on a plinth: a card building that is not a post.
func has_plinth(t: TowerRecord) -> bool:
	return not t.post and figure_card(t) != null


## LT-213 §2: [top colour, rim colour] of tower `t`'s plinth: PLINTH_TOP, mixed towards the
## lit / shadow / BUILD preview tint and darkened when disabled; the rim is the state border,
## else the attack colour.
func plinth_colors(t: TowerRecord) -> Array[Color]:
	var preview := board.overlay_layer.preview_cast(t)
	var state := state_border(t, preview)
	var tint := _plate_tint(t, preview)
	var top_col := PLINTH_TOP if tint == COLOR_TOWER \
		else PLINTH_TOP.lerp(tint, PLINTH_STATE_WEIGHT)
	if t.disabled:
		top_col = top_col.darkened(DISABLED_DIM)
	return [top_col, state if state.a > 0.0 else attack_color(Board.shot_kind(t))]


## LT-260 (option A): every plinth of snapshot `s` in one triangle array on this canvas item,
## farther plinths first; called before the sorted figures, so every figure covers every
## plinth. Each plinth draws as draw_plinth would (faces, top, rim), its faces and top
## multiplied by the figure light gain at its tower centre (_tint), its rim not.
func _draw_plinths(s: SimSnapshot) -> void:
	var order: Array[Array] = []
	for i in s.towers.size():
		var t := s.towers[i]
		if has_plinth(t):
			order.append([view.depth(t.centre), Fig.TOWER, i, t])
	order.sort_custom(figure_before)
	var sig: Array = []
	for f in order:
		var t: TowerRecord = f[3]
		var cols := plinth_colors(t)
		sig.append_array([t.cell, cols[0], cols[1], t.centre])
	_plinth_sync()
	if _pb_epoch != _plinth_epoch or sig != _pb_sig:
		_build_plinth_batch(sig)
	if _pb_points.is_empty():
		return
	var colors := _gained_plinth_colors() if _tint else _pb_base
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _pb_indices, _pb_points,
		colors)


## LT-260: refills the batch arrays from `sig` (_draw_plinths: 4 entries per plinth).
func _build_plinth_batch(sig: Array) -> void:
	_pb_sig = sig
	_pb_epoch = _plinth_epoch
	plinth_batch_rebuilds += 1
	_pb_points.clear()
	_pb_indices.clear()
	_pb_base.clear()
	_pb_owner.clear()
	_pb_centres.clear()
	plinth_batch_cells.clear()
	plinth_batch_counts.clear()
	var n := 0
	while n * 4 < sig.size():
		var cell: Vector2i = sig[n * 4]
		var faces := plinth_faces(cell)
		var anchor := tower_anchor(cell)
		for face in faces:
			var mid := (face[0] + face[1]) * 0.5 - anchor
			_batch_fan(face, 4, PLINTH_SIDE if mid.x < 0.0 else PLINTH_SIDE_DARK, n)
		var top := plinth_top(cell)  # closed ring: the repeated corner is left out
		_batch_fan(top, top.size() - 1, sig[n * 4 + 1], n)
		_batch_ring(top, sig[n * 4 + 2], PLINTH_RIM_W)
		_pb_centres.append(sig[n * 4 + 3])
		plinth_batch_cells.append(cell)
		plinth_batch_counts.append(faces.size() + 1)
		n += 1
	_pb_colors.resize(_pb_base.size())


## LT-260: the convex polygon of the first `count` points of `poly` as a triangle fan in colour
## `col`, gained by the light of plinth number `plinth`.
func _batch_fan(poly: PackedVector2Array, count: int, col: Color, plinth: int) -> void:
	var first := _pb_points.size()
	for i in count:
		_pb_points.append(poly[i])
		_pb_base.append(col)
		_pb_owner.append(plinth)
	for i in range(1, count - 1):
		_pb_indices.append_array([first, first + i, first + i + 1])


## LT-260: the closed ring `ring` (first corner repeated at the end) as a `width` px band in
## colour `col`, never gained (draw_plinth's rim): at each corner the band's two vertices sit
## half the width out and in along the bisector of the two edge normals, as draw_polyline's.
func _batch_ring(ring: PackedVector2Array, col: Color, width: float) -> void:
	var n := ring.size() - 1
	var first := _pb_points.size()
	for i in n:
		var prev := ring[(i + n - 1) % n]
		var next := ring[(i + 1) % n]
		var t_in := (ring[i] - prev).normalized().orthogonal()
		var t_out := (next - ring[i]).normalized().orthogonal()
		var tangent := (t_in + t_out).normalized() * width * 0.5
		_pb_points.append_array([ring[i] + tangent, ring[i] - tangent])
		_pb_base.append_array([col, col])
		_pb_owner.append_array([-1, -1])
	for i in n:
		var a := first + i * 2
		var b := first + ((i + 1) % n) * 2
		_pb_indices.append_array([a, a + 1, b, a + 1, b + 1, b])


## LT-260: _pb_base multiplied per vertex by its plinth's figure light gain (rim untouched).
func _gained_plinth_colors() -> PackedColorArray:
	var gains: Array[Color] = []
	for c in _pb_centres:
		gains.append(figure_light.gain(c))
	for i in _pb_base.size():
		var o := _pb_owner[i]
		var c := _pb_base[i]
		if o >= 0:
			var g := gains[o]
			c = Color(c.r * g.r, c.g * g.g, c.b * g.b, c.a)
		_pb_colors[i] = c
	return _pb_colors


## LT-213 §6 (S10: opaque area): whether board point `p` (px) hits the (non-post) tower `t`
## as drawn at its own figure scale: with a card, an opaque pixel of the card on building_top
## (BuildingArt.Card.mask) or the plinth's top or a drawn side face; the card's transparent
## canvas does not take the click, so the hex, tower or enemy behind it stays clickable.
## Without a card, today's LETTER_PLATE scaled by figure_scale round tower_anchor.
func building_hit(t: TowerRecord, p: Vector2) -> bool:
	var k := view.figure_scale(t.centre)
	var c := art.tower_card(t)
	if c == null:
		var a := tower_anchor(t.cell)
		return Rect2(a + LETTER_PLATE.position * k, LETTER_PLATE.size * k).has_point(p)
	if card_hit(c, card_rect(c, building_top(t.cell), k), p):
		return true
	if Geometry2D.is_point_in_polygon(p, plinth_top(t.cell)):
		return true
	for face in plinth_faces(t.cell):
		if Geometry2D.is_point_in_polygon(p, face):
			return true
	return false


## LT-213/S10: whether board point `p` lies on an opaque pixel of card `c` drawn in `r`
## (card_rect).
static func card_hit(c: BuildingArt.Card, r: Rect2, p: Vector2) -> bool:
	if not r.has_point(p) or r.size.x <= 0.0 or r.size.y <= 0.0:
		return false
	return c.opaque_at((p - r.position) * c.size / r.size)


## LT-213 §4 (S10: opaque area): whether board point `p` (px) hits barricade `b` at its own
## figure scale: with a card, an opaque card pixel or the HP bar above it; without,
## barricade_box scaled round tower_anchor.
func barricade_hit(b: BarricadeRecord, p: Vector2) -> bool:
	var k := view.figure_scale(b.centre)
	var c := barricade_card(b)  # LT-250: the drawn variant's mask
	if c == null:
		var a := tower_anchor(b.cell)
		var box := barricade_box(b.cell)
		return Rect2(a + (box.position - a) * k, box.size * k).has_point(p)
	var foot := _barricade_foot(b)
	var r := card_rect(c, foot, k)
	return card_hit(c, r, p) or _barricade_bar(foot, r, k).has_point(p)


## LT-213 §4: the hovered build-list tower `key` as a ghost on `cell` (OverlayLayer): its card
## at alpha `a` on a plinth of the same alpha. False (nothing drawn) when `key` has no art.
func draw_ghost_building(ci: CanvasItem, cell: Vector2i, key: String, a: float) -> bool:
	var c := art.card(key) if not key.is_empty() else null
	if c == null:
		return false
	var fade := Color(1, 1, 1, a)
	draw_plinth(ci, cell, PLINTH_TOP, Color.WHITE, fade)
	var k := view.figure_scale(view.grid.centre(cell))
	var r := card_rect(c, building_top(cell), k)
	ci.draw_texture_rect(c.texture, r, false, fade)
	if c.has_aim():  # LT-249: the aim layer in its painted rest pose (same canvas)
		ci.draw_texture_rect(c.aim, r, false, fade)
	return true


## The per-draw enemy state both halves read: flicker strength and madness grade.
func _begin_figures() -> void:
	_flicker = board.flicker_strength()
	# LT-23 Q10: the smoothed madness grade tints and outlines every enemy alike.
	_madness = game.sanity_fx.madness if game.sanity_fx != null else 0.0


## LT-126 (LT-64 §1.3): towers (and posts), enemies and allies in ONE list sorted by
## figure_before (BoardView.depth, then Fig, then snapshot index), so under an angled view
## a figure in front covers one behind. Refreshes `board.last_pos` for every enemy before
## any figure is drawn. Visual only. LT-128: upright parts only (draw_ground has the rest).
func _draw_figures(s: SimSnapshot) -> void:
	board.last_pos.clear()
	board.last_air.clear()
	_begin_figures()
	var faces: Dictionary[int, int] = {}  # rebuilt, so a gone enemy's side is dropped
	var figs: Array[Array] = []
	for i in s.towers.size():
		var t := s.towers[i]
		figs.append([view.depth(t.centre), Fig.TOWER, i, t])
	for i in s.enemies.size():
		var e := s.enemies[i]
		var p := e.position(alpha)
		board.last_pos[e.id] = p
		faces[e.id] = e.facing(_faces.get(e.id, 0))
		if e.def.flying:
			board.last_air[e.id] = true
		figs.append([view.depth(p), Fig.ENEMY, i, e, p])
	for i in s.allies.size():
		var a := s.allies[i]
		var p := a.position(alpha)
		figs.append([view.depth(p), Fig.ALLY, i, a, p])
	for i in s.barricades.size():
		var b := s.barricades[i]
		figs.append([view.depth(b.centre), Fig.BARRICADE, i, b])
	for i in s.town_walkers.size():  # LT-244: enemies on their way out of a town street
		var w := s.town_walkers[i]
		var p := w.position(s.tick, alpha)
		figs.append([view.depth(p), Fig.WALKER, i, w, p])
	_faces = faces
	figs.sort_custom(figure_before)
	aims.art = art  # LT-249: turn the aim layers towards this frame's drawn enemies
	aims.update(s, board.last_pos, board.time)
	# LT-128 §3.2: under b2 the 2D lights do not reach this canvas; tint on the CPU instead.
	_tint = game.lighting != null and figure_light.prepare(game.lighting)
	_draw_plinths(s)  # LT-260: one batch under every figure
	for f in figs:
		# LT-128 §3.1: a figure scaled by view.figure_scale round its anchor (no transform
		# is set at scale 1). Text is not scaled (_figure_text).
		var cell_fig: bool = f[1] == Fig.TOWER or f[1] == Fig.BARRICADE
		var p: Vector2 = f[3].centre if cell_fig else f[4]
		if _tint:
			_gain = figure_light.gain(p)
		var k := view.figure_scale(p)
		# LT-213 §6: a building with a card projects its own points at scale k (no transform;
		# _draw_tower / _draw_barricade dispatch to the card)
		var own := cell_fig and figure_card(f[3]) != null
		_fig_k = k
		if k != 1.0 and not own:
			var a := tower_anchor(f[3].cell) if cell_fig else figure_anchor(p, _flies(f))
			_fig_a = a
			draw_set_transform(a * (1.0 - k), 0.0, Vector2(k, k))
		match f[1]:
			Fig.TOWER:
				_draw_tower(f[3])
			Fig.ENEMY:
				_fig_flip = faces[f[3].id] > 0
				_draw_enemy(f[3], f[4])
			Fig.ALLY:
				_draw_ally(f[3], f[4])
			Fig.BARRICADE:
				_draw_barricade(f[3])
			Fig.WALKER:
				_fig_flip = f[3].facing() > 0
				_draw_walker(f[3], f[4])
		if k != 1.0 and not own:
			draw_set_transform(Vector2.ZERO)
	_tint = false
	_fig_k = 1.0
	_fig_flip = false


## LT-163: whether figure entry `f` (_draw_figures) is a flyer: a flying enemy or ally.
static func _flies(f: Array) -> bool:
	match f[1]:
		Fig.ENEMY:
			return (f[3] as EnemyRecord).def.flying
		Fig.ALLY:
			return (f[3] as AllyRecord).flying
	return false


## LT-128 §3.1: the font size of `size` px text on a figure drawn at scale `k`: `size` at
## scale 1, else maxi(9, roundi(size * k)), so the glyph is rasterised at its drawn size.
static func figure_font_size(size: int, k: float) -> int:
	return size if k == 1.0 else maxi(9, roundi(size * k))


## LT-128 §3.1: `text` at local point `pos` of the figure being drawn, without the figure's
## scale transform: at _fig_a + k * (pos - _fig_a), font size figure_font_size, so glyphs stay
## raster-sharp. At k 1 a plain draw_string.
func _figure_text(pos: Vector2, text: String, size: int, color: Color) -> void:
	if _fig_k == 1.0:
		draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
		return
	draw_set_transform(Vector2.ZERO)
	draw_string(ThemeDB.fallback_font, _fig_a + (pos - _fig_a) * _fig_k, text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, figure_font_size(size, _fig_k), color)
	draw_set_transform(_fig_a * (1.0 - _fig_k), 0.0, Vector2(_fig_k, _fig_k))


## LT-128 §3.2: colour `c` lit by this figure's CPU gain (rgb only); `c` itself when not tinting.
func _lit(c: Color) -> Color:
	if not _tint:
		return c
	return Color(c.r * _gain.r, c.g * _gain.g, c.b * _gain.b, c.a)


## LT-126: the figure order, a strict total order on [depth, Fig, snapshot index, ...]:
## smaller depth first (farther from the viewer), then the Fig tie order, then the order in
## the snapshot array. sort_custom is not stable, so the index makes every key distinct.
static func figure_before(a: Array, b: Array) -> bool:
	if a[0] != b[0]:
		return a[0] < b[0]
	if a[1] != b[1]:
		return a[1] < b[1]
	return a[2] < b[2]


## LT-25 §1.3: the ward ring's alpha: idle while no drawn enemy (`board.last_pos`, real or fake
## alike) is inside its radius, pulsing between WARD_PULSE_LOW and WARD_ACTIVE_ALPHA while
## one is.
func ward_alpha(t: TowerRecord) -> float:
	var c := t.centre
	var r := t.stats.range_cells
	for p: Vector2 in board.last_pos.values():
		if p.distance_to(c) <= r:
			var k := 0.5 + 0.5 * sin(board.time * TAU * WARD_PULSE_HZ)
			return lerpf(WARD_PULSE_LOW, WARD_ACTIVE_ALPHA, k)
	return WARD_IDLE_ALPHA


## The colour that links a tower to its attack look (LT-25 §1): LookCatalog.color
## (Color.BLACK for an unknown id).
static func attack_color(kind: String) -> Color:
	return LookCatalog.color(kind)


## LT-70 §5: the tower plate colour from the net sim flags: amber when lit, violet when
## shadowed (never both: cancelled is neither), else COLOR_TOWER; with neither flag, a
## `preview` "light" / "shadow" (preview_cast) mixes the same tint in at PREVIEW_TINT_WEIGHT.
## LT-117: a disabled tower (the channel's last-tick value) gets that colour DISABLED_DIM darker.
static func plate_color(t: TowerRecord, preview := "") -> Color:
	var c := _plate_tint(t, preview)
	return c.darkened(DISABLED_DIM) if t.disabled else c


static func _plate_tint(t: TowerRecord, preview: String) -> Color:
	if t.lit:
		return LIT_TINT
	if t.shadowed:
		return SHADOW_TINT
	match preview:
		"light":
			return COLOR_TOWER.lerp(LIT_TINT, PREVIEW_TINT_WEIGHT)
		"shadow":
			return COLOR_TOWER.lerp(SHADOW_TINT, PREVIEW_TINT_WEIGHT)
	return COLOR_TOWER


## LT-70 §5: the state border around the tile: LIT_BORDER / SHADOW_BORDER (over 1) for the
## net flags, the plain tint for a preview, transparent for none.
static func state_border(t: TowerRecord, preview := "") -> Color:
	if t.lit:
		return LIT_BORDER
	if t.shadowed:
		return SHADOW_BORDER
	match preview:
		"light":
			return LIT_TINT
		"shadow":
			return SHADOW_TINT
	return Color.TRANSPARENT


## LT-108 F3: where a tower's text and marks sit, from its cell centre in world pixels:
## "plate" (the letter plate rect), "glyph", "mark" (lit / shadow dot), "pip" (the first
## level pip's top-left; pip i is PIP_STEP * i to the right) and "branch".
static func tower_anchors(centre: Vector2) -> Dictionary:
	return {"plate": Rect2(centre + LETTER_PLATE.position, LETTER_PLATE.size),
		"glyph": centre + GLYPH_OFFSET, "mark": centre + STATE_MARK_OFFSET,
		"pip": centre + PIP_OFFSET, "branch": centre + BRANCH_OFFSET}


## LT-128 (LT-126 L1): the ground part of a tower: its plate (tinted by lit / shadow state
## and the BUILD preview) and borders on the tile, on `ci`. A post has none.
func _draw_tower_ground(ci: CanvasItem, t: TowerRecord) -> void:
	var c := attack_color(Board.shot_kind(t))
	var preview := board.overlay_layer.preview_cast(t)
	view.fill_cell(ci, t.cell, plate_color(t, preview), PLATE_INSET)
	var border := state_border(t, preview)
	if border.a > 0.0:  # LT-70 §5: outside the attack-colour frame, inside the cell
		var w := STATE_BORDER if preview.is_empty() else PREVIEW_BORDER
		view.outline_cell(ci, t.cell, border, w, PLATE_INSET - (w * 0.5 + 1.0))
	view.outline_cell(ci, t.cell, c, 2.0, PLATE_INSET)


## The upright part of a tower (its plate and borders are ground, _draw_tower_ground): the
## letter plate, letter, corner mark, level pips and branch letter round tower_anchor.
func _draw_tower(t: TowerRecord) -> void:
	var card := figure_card(t)  # LT-213: a card building, drawn at its own scale (no transform)
	if card != null:
		if t.post:
			_draw_post_card(t, card, view.figure_scale(t.centre))
		else:
			_draw_building(t, card, view.figure_scale(t.centre))
		return
	if t.post:
		_draw_post(t)
		return
	var at := tower_anchors(tower_anchor(t.cell))
	var c := attack_color(Board.shot_kind(t))
	# LT-28: a dark plate under the letter keeps it readable where the beam washes the
	# light tile out (the plate stays dark under the light; the letter's colour is over 1).
	draw_rect(at["plate"], _lit(COLOR_LETTER_PLATE))
	_figure_text(at["glyph"], t.def.glyph, 16, _lit(c))
	# LT-30: a lit tower (a beam sweeps its centre) gets a small bright corner mark.
	if t.lit:
		draw_circle(at["mark"], 3.5, _lit(LIT_MARK_COLOR))
	elif t.shadowed:  # LT-70 §5: the same corner, a dark violet dot with a pale rim
		draw_circle(at["mark"], 3.5, _lit(SHADOW_MARK_COLOR))
		draw_arc(at["mark"], 3.5, 0, TAU, 12, _lit(SHADOW_MARK_RIM), 1.0)
	# LT-24 level mark: one pip per level along the bottom, the branch letter at L3 (black:
	# no gain changes it).
	for i in t.level + 1:
		draw_rect(Rect2(at["pip"] + Vector2(PIP_STEP * i, 0), Vector2(4, 4)), Color.BLACK)
	if not t.branch.is_empty():
		_figure_text(at["branch"], t.branch, 11, Color.BLACK)


## LT-177: the ground part of barricade `b`: a dark plank bed with a wooden rim on its tile.
func _draw_barricade_ground(ci: CanvasItem, b: BarricadeRecord) -> void:
	view.fill_cell(ci, b.cell, BARRICADE_BED, BARRICADE_INSET)
	view.outline_cell(ci, b.cell, BARRICADE_RIM, 2.0, BARRICADE_INSET)


## LT-177: the board-px box of the upright part of the barricade on `cell` (stakes, rail and
## HP bar, as _draw_barricade draws them round tower_anchor at figure scale 1). Board.
## tower_at_screen picks it scaled by figure_scale round the anchor, as a tower's plate.
func barricade_box(cell: Vector2i) -> Rect2:
	var at := tower_anchor(cell)
	var w := view.cells_to_px(BARRICADE_W_CELLS)
	var h := view.cells_to_px(BARRICADE_H_CELLS)
	var bottom := at.y + h * 0.35
	var top := bottom - h - 7.0
	return Rect2(at.x - w * 0.5 - 2.0, top, w + 4.0, bottom - top)


## LT-177: the upright part of barricade `b` round tower_anchor (its cell centre, the same
## anchor as a tower's glyph): BARRICADE_STAKES pointed stakes with a cross rail, and an HP
## bar above them (hp / max_hp; amber on the enemies' dark back).
func _draw_barricade(b: BarricadeRecord) -> void:
	var card := figure_card(b)  # LT-213: the card, drawn at its own scale (no transform)
	if card != null:
		_draw_barricade_card(b, card, view.figure_scale(b.centre))
		return
	var at := tower_anchor(b.cell)
	var w := view.cells_to_px(BARRICADE_W_CELLS)
	var h := view.cells_to_px(BARRICADE_H_CELLS)
	var step := w / BARRICADE_STAKES
	var base := at + Vector2(-w * 0.5, h * 0.35)  # the stakes stand a little below the centre
	for i in BARRICADE_STAKES:
		var x := base.x + step * i
		var top := base.y - h * (0.9 if i % 2 == 0 else 1.0)
		var stake := PackedVector2Array([Vector2(x + 1, base.y), Vector2(x + step - 1, base.y),
			Vector2(x + step - 1, top + 3), Vector2(x + step * 0.5, top), Vector2(x + 1, top + 3)])
		draw_colored_polygon(stake, _lit(BARRICADE_WOOD))
		stake.append(stake[0])
		draw_polyline(stake, _lit(BARRICADE_DARK), 1.0)
	var rail := Rect2(base + Vector2(-2, -h * 0.55), Vector2(w + 4, 4))
	draw_rect(rail, _lit(BARRICADE_WOOD))
	draw_rect(rail, _lit(BARRICADE_DARK), false, 1.0)
	var bw := view.cells_to_px(BARRICADE_BAR_CELLS)
	var bar := Rect2(Vector2(at.x - bw * 0.5, base.y - h - 7), Vector2(bw, 4))
	draw_rect(bar, _lit(COLOR_HP_BACK))
	bar.size.x = bw * clampf(b.hp / b.max_hp, 0.0, 1.0) if b.max_hp > 0.0 else 0.0
	draw_rect(bar, _lit(BARRICADE_HP))


## LT-32 §4: a reserve post: `t.crew` small figures side by side (head, body, legs and a
## musket held up at a slant) in its attack colour, no plate, letter, border or pips; the
## lit / shadowed corner dot as on a tower, so the beam's effect still reads.
func _draw_post(t: TowerRecord) -> void:
	var centre := tower_anchor(t.cell)
	var c := attack_color(Board.shot_kind(t))
	var glow := _lit(Color(c.r * POST_GLOW, c.g * POST_GLOW, c.b * POST_GLOW, 1.0))
	var rim := _lit(POST_RIM)
	var n := maxi(1, t.crew)
	var step := view.cells_to_px(POST_SPREAD_CELLS)
	var head := view.cells_to_px(POST_HEAD_CELLS)
	var body := view.cells_to_px(POST_BODY_CELLS)
	for i in n:
		var x := (i - (n - 1) * 0.5) * step
		var neck := centre + Vector2(x, -body * 0.35)
		var hip := neck + Vector2(0, body * 0.55)
		var lines: Array[PackedVector2Array] = [
			PackedVector2Array([neck, hip]),  # body
			PackedVector2Array([hip, hip + Vector2(-head, body * 0.45)]),  # legs
			PackedVector2Array([hip, hip + Vector2(head, body * 0.45)]),
			PackedVector2Array([neck + Vector2(-head * 0.8, body * 0.3),  # musket
				neck + Vector2(head * 1.6, -body * 0.55)]),
		]
		for l in lines:
			draw_line(l[0], l[1], rim, 4.0)
		for l in lines:
			draw_line(l[0], l[1], glow, 2.0)
		var h := neck + Vector2(0, -head)
		draw_circle(h, head + 1.0, rim)
		draw_circle(h, head, glow)
	var mark: Vector2 = tower_anchors(centre)["mark"]
	if t.lit:
		draw_circle(mark, 3.5, _lit(LIT_MARK_COLOR))
	elif t.shadowed:
		draw_circle(mark, 3.5, _lit(SHADOW_MARK_COLOR))
		draw_arc(mark, 3.5, 0, TAU, 12, _lit(SHADOW_MARK_RIM), 1.0)


## LT-213 §4: this figure's gain as a modulate colour (rgb gain, alpha 1); white by day.
func _card_gain() -> Color:
	return Color(_gain.r, _gain.g, _gain.b, 1.0) if _tint else Color.WHITE


## LT-213 §4: the glow layer's modulate for attack colour `c`: the colour clamped to 1,
## alpha CARD_GLOW_DAY by day rising to 1 at full night; untinted by the figure gain.
func _glow_color(c: Color) -> Color:
	var night := game.lighting.night if game != null and game.lighting != null else 0.0
	return Color(minf(c.r, 1.0), minf(c.g, 1.0), minf(c.b, 1.0),
		lerpf(CARD_GLOW_DAY, 1.0, clampf(night, 0.0, 1.0)))


## BRU-159: an enemy card's glow modulate: _glow_color(white), and as night falls rgb rises to
## 1 / the night ambient, so FigureDarkness (~0.3) leaves the glow at its painted colour.
func _enemy_glow_color() -> Color:
	if game == null or game.lighting == null:
		return _glow_color(Color.WHITE)
	var night := game.lighting.night
	var amb := game.lighting.world_ambient()
	var w := clampf(night, 0.0, 1.0)
	return Color(lerpf(1.0, 1.0 / amb.r, w), lerpf(1.0, 1.0 / amb.g, w),
		lerpf(1.0, 1.0 / amb.b, w), _glow_color(Color.WHITE).a)


## LT-213: card `c` (body, then its glow layer in `glow` when it has one) with its foot at
## `foot`, at figure scale `k`; returns the drawn rect.
func _draw_card(c: BuildingArt.Card, foot: Vector2, k: float, glow: Color) -> Rect2:
	var r := card_rect(c, foot, k)
	draw_texture_rect(c.texture, r, false, _card_gain())
	if c.glow != null and glow.a > 0.0:
		draw_texture_rect(c.glow, r, false, glow)
	return r


## LT-249 §1.2: the ground heading (rad) tower `t`'s aim layer (card `c`) points along: the
## Searchlight's sweep angle, else its TowerAim heading (the card's rest before any aim).
func aim_heading(t: TowerRecord, c: BuildingArt.Card) -> float:
	if LookCatalog.row(Board.shot_kind(t))["area"] == "searchlight":
		return searchlight_heading()
	return aims.heading(t.id, TowerAim.rest_of(c))


## LT-249 §1.2: the elevation (rad) of tower `t`'s aim layer (card `c`): the Searchlight's
## fixed lowest one, else its TowerAim elevation (the lowest before any aim).
func aim_elevation(t: TowerRecord, c: BuildingArt.Card) -> float:
	if LookCatalog.row(Board.shot_kind(t))["area"] == "searchlight":
		return c.aim_elevation.x
	return aims.elevation(t.id, c.aim_elevation.x)


## LT-249 §1.3: whether tower `t`'s aim layer (card `c`) is drawn before its body: the flat
## heading points away from the viewer past AIM_BEHIND_Y and the card is not `over`.
func aim_behind(t: TowerRecord, c: BuildingArt.Card) -> bool:
	return not c.aim_over and sin(aim_heading(t, c)) < -AIM_BEHIND_Y


## LT-249 §1.3: art px of card `c`'s aim layer -> board px, for tower `t` at figure scale `k`:
## the layer turned round its pivot (on the card, standing on building_top) to the screen angle
## of the projected heading and elevation, its length scaled by the projection's shortening
## (at least AIM_SHORTEST), mirrored across its own axis when it points left (never upside
## down), and pushed back along itself by the recoil. At rest (heading 0, elevation 0, no
## recoil) it is the plain card placement.
func aim_transform(t: TowerRecord, c: BuildingArt.Card, k: float) -> Transform2D:
	var s := card_scale(c, k)
	var p := building_top(t.cell) + (c.pivot - c.foot) * s
	var h0 := view.cell_h(t.cell) + PLINTH_H + (c.foot.y - c.pivot.y) / c.px_per_cell
	var phi := aim_heading(t, c)
	var e := aim_elevation(t, c)
	var base := view.project(t.centre, h0)
	var v := view.project(t.centre + Vector2(cos(phi), sin(phi)) * AIM_U * cos(e),
		h0 + AIM_U * sin(e)) - base
	var ref := view.project(t.centre + Vector2(AIM_U, 0.0), h0) - base
	var theta := v.angle()
	var f := clampf(v.length() / ref.length(), AIM_SHORTEST, 1.0) if ref.length() > 0.0 \
		else 1.0
	var m := -1.0 if cos(theta) < 0.0 else 1.0
	var r := aims.recoil(t.id, board.time) if board != null else 0.0
	if r > 0.0:
		p -= Vector2.from_angle(theta) * r * AIM_RECOIL * c.barrel().length() * s
	return Transform2D(theta, p) * Transform2D(Vector2(f, 0.0), Vector2(0.0, m), Vector2.ZERO) \
		* Transform2D(-c.barrel().angle(), Vector2.ZERO) \
		* Transform2D(Vector2(s, 0.0), Vector2(0.0, s), -c.pivot * s)


## LT-249 §1.3: card `c`'s aim layer of tower `t` at figure scale `k` (aim_transform), with
## its lit layer in `glow`; the transform is reset after.
func _draw_aim(t: TowerRecord, c: BuildingArt.Card, k: float, glow: Color) -> void:
	draw_set_transform_matrix(aim_transform(t, c, k))
	draw_texture(c.aim, Vector2.ZERO, _card_gain())
	if c.aim_glow != null and glow.a > 0.0:
		draw_texture(c.aim_glow, Vector2.ZERO, glow)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## LT-249 §1.2: the Searchlight's sweep angle now (rad on the ground): its ground wedge
## (_draw_searchlight) and its lamp (aim_heading) both point along it.
func searchlight_heading() -> float:
	return (board.time if board != null else 0.0) * TAU / SEARCH_SWEEP_SECONDS


## LT-70 §5 / LT-30: the lit (bright) or shadowed (dark violet, pale rim) dot of `t` at `at`,
## radius 3.5 * k; nothing when neither. LT-260 §4 B: the fill is card `c`'s atlas disc when
## it has one (batched with the card), else a circle.
func _draw_state_dot(t: TowerRecord, at: Vector2, k: float, c: BuildingArt.Card = null) -> void:
	if not t.lit and not t.shadowed:
		return
	var col := _lit(LIT_MARK_COLOR if t.lit else SHADOW_MARK_COLOR)
	var rad := 3.5 * k
	if c != null and c.dot != null:
		draw_texture_rect(c.dot, Rect2(at - Vector2(rad, rad), Vector2(rad, rad) * 2.0), false, col)
	else:
		draw_circle(at, rad, col)
	if not t.lit:
		draw_arc(at, rad, 0, TAU, 12, _lit(SHADOW_MARK_RIM), 1.0)


## LT-260 §4 B: rect `r` filled with `col`: card `c`'s atlas white region when it has one (so
## it batches with the card's layers), else a plain rect.
func _draw_solid(c: BuildingArt.Card, r: Rect2, col: Color) -> void:
	if c != null and c.white != null:
		draw_texture_rect(c.white, r, false, col)
	else:
		draw_rect(r, col)


## LT-213 §4: tower `t` with card `c` at figure scale `k` (LT-260: its plinth, plinth_colors,
## is drawn by _draw_plinths before every figure): level + 1 notches on its plinth's front,
## the L3 branch letter after them when the card is not the branch's own art, the card and
## its glow on building_top, and the lit / shadow dot at the card's top right.
func _draw_building(t: TowerRecord, c: BuildingArt.Card, k: float) -> void:
	var atk := attack_color(Board.shot_kind(t))
	# LT-260: its plinth is in the batch drawn before every figure (_draw_plinths)
	var front := view.project(t.centre + Vector2(0, NOTCH_FRONT_CELLS),
		view.cell_h(t.cell) + PLINTH_H * 0.5)
	var size := NOTCH_SIZE * k
	for i in t.level + 1:
		var p := front + Vector2((i - t.level * 0.5) * NOTCH_STEP * k, 0)
		_draw_solid(c, Rect2(p - Vector2(size, size) * 0.5, Vector2(size, size)),
			_lit(NOTCH_COLOR))
	if not t.branch.is_empty() and c.key == t.def.id:
		draw_string(ThemeDB.fallback_font,
			front + Vector2((t.level * 0.5 + 1.0) * NOTCH_STEP * k, size), t.branch,
			HORIZONTAL_ALIGNMENT_LEFT, -1, figure_font_size(9, k), _lit(NOTCH_COLOR))
	var glow := _glow_color(atk)
	# LT-249 §1.3: the aim layer behind the body while it points away (unless `over`)
	var behind := c.has_aim() and aim_behind(t, c)
	if behind:
		_draw_aim(t, c, k, glow)
	var r := _draw_card(c, building_top(t.cell), k, glow)
	if c.has_aim() and not behind:
		_draw_aim(t, c, k, glow)
	_draw_state_dot(t, Vector2(r.end.x, r.position.y) + CARD_MARK_INSET * k, k, c)


## LT-213: the foot of a barricade card: BARRICADE_FOOT_CELLS south of the cell centre, on
## the surface.
func _barricade_foot(b: BarricadeRecord) -> Vector2:
	return view.project(b.centre + Vector2(0, BARRICADE_FOOT_CELLS), view.cell_h(b.cell))


## LT-177 / LT-213: the HP bar of a barricade card drawn in `card` (board px) with its foot at
## `foot`: BARRICADE_BAR_CELLS wide, 4 px tall, 3 px above the card, at figure scale `k`.
func _barricade_bar(foot: Vector2, card: Rect2, k: float) -> Rect2:
	var bw := view.cells_to_px(BARRICADE_BAR_CELLS) * k
	return Rect2(Vector2(foot.x - bw * 0.5, card.position.y - 7.0 * k), Vector2(bw, 4.0 * k))


## LT-213 §4: barricade `b` as card `c` (no plinth; c = barricade_card(b), LT-250: its
## variant, damaged below BARRICADE_DAMAGED_AT when painted) with its HP bar above the card.
func _draw_barricade_card(b: BarricadeRecord, c: BuildingArt.Card, k: float) -> void:
	var frac := _barricade_frac(b)
	var foot := _barricade_foot(b)
	var r := _draw_card(c, foot, k, Color.TRANSPARENT)
	var bar := _barricade_bar(foot, r, k)
	draw_rect(bar, _lit(COLOR_HP_BACK))
	bar.size.x *= frac
	draw_rect(bar, _lit(BARRICADE_HP))


## LT-213 §4 (owner: "Люди с фонарём"): post `t` as `t.crew` men (card `man`) side by side,
## POST_MAN_STEP apart, each with his hand lantern: the man's glow layer in the attack colour,
## faded in at night like a tower's (LT-251: no pole lantern, owner "Убрать, хватит фонаря в
## руках"), and a soft additive halo round it at night (_draw_halo); no plinth. The lit /
## shadow dot beside the men.
func _draw_post_card(t: TowerRecord, man: BuildingArt.Card, k: float) -> void:
	var foot := view.project(t.centre, view.cell_h(t.cell))
	var glow := _glow_color(attack_color(Board.shot_kind(t)))
	var halo := _halo_color(attack_color(Board.shot_kind(t)))
	var n := maxi(1, t.crew)
	for i in n:
		var x := (i - (n - 1) * 0.5) * POST_MAN_STEP + POST_MAN_SHIFT
		_draw_card(man, foot + Vector2(x, 0) * k, k, glow)
		if halo.a > 0.0 and man.glow_point() != BuildingArt.NO_GLOW:
			_draw_halo(lantern_anchor(man, foot + Vector2(x, 0) * k, k),
				view.cells_to_px(POST_HALO_CELLS * k), halo)
	var right := ((n - 1) * 0.5 + 1.0) * POST_MAN_STEP + POST_MAN_SHIFT
	_draw_state_dot(t, foot + Vector2(right, -POST_MARK_RISE) * k, k, man)


## LT-251: where the hand lantern of a man (card `man`) with his foot at `foot` is, at figure
## scale `k`, in board px: the glow layer's centroid (Card.glow_point) placed like a muzzle.
func lantern_anchor(man: BuildingArt.Card, foot: Vector2, k: float) -> Vector2:
	return foot + (man.glow_point() - man.foot) * card_scale(man, k)


## LT-251: the post halo's modulate for attack colour `c`: the colour clamped to 1 times
## POST_HALO_GAIN, alpha POST_HALO_DAY by day rising to 1 at full night (ADD: alpha scales it).
func _halo_color(c: Color) -> Color:
	var night := game.lighting.night if game != null and game.lighting != null else 0.0
	return Color(minf(c.r, 1.0) * POST_HALO_GAIN, minf(c.g, 1.0) * POST_HALO_GAIN,
		minf(c.b, 1.0) * POST_HALO_GAIN, lerpf(POST_HALO_DAY, 1.0, clampf(night, 0.0, 1.0)))


## LT-251: one halo of radius `radius` px centred on `at`, in colour `col`, on the additive
## halo canvas item (halo_texture).
func _draw_halo(at: Vector2, radius: float, col: Color) -> void:
	RenderingServer.canvas_item_add_texture_rect(_halo_ci,
		Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0),
		halo_texture().get_rid(), false, col)


## LT-251: the halo's soft radial falloff, the tower glows' LightLook.GLOW_STOPS (rgb = alpha
## = value), HALO_TEX_SIZE px across; built once.
static func halo_texture() -> GradientTexture2D:
	if _halo_tex == null:
		var g := Gradient.new()
		var stops := LightLook.GLOW_STOPS
		g.offsets = PackedFloat32Array(stops.map(func(st: Array) -> float: return st[0]))
		g.colors = PackedColorArray(stops.map(
			func(st: Array) -> Color: return Color(st[1], st[1], st[1], st[1])))
		_halo_tex = GradientTexture2D.new()
		_halo_tex.gradient = g
		_halo_tex.fill = GradientTexture2D.FILL_RADIAL
		_halo_tex.fill_from = Vector2(0.5, 0.5)
		_halo_tex.fill_to = Vector2(0.5, 0.0)
		_halo_tex.width = HALO_TEX_SIZE
		_halo_tex.height = HALO_TEX_SIZE
	return _halo_tex


## Elder Sign wards (LT-25 §1.3): a faint ring at the aura radius with 5 slowly turning
## dashes; brighter and pulsing while a drawn enemy is inside. LT-70 §5: a sign that casts
## shadow gets a faint dark fill, the opposite of the Searchlight's lit disc.
## LT-104: dispatched on the look row's `area`; the colour is the row's. LT-128: ground, on
## `ci` (draw_ground).
func _draw_auras(s: SimSnapshot, ci: CanvasItem) -> void:
	for t in s.towers:
		var look := LookCatalog.row(Board.shot_kind(t))
		var area: String = look["area"]
		if area == "searchlight":
			_draw_searchlight(ci, t, look["color"])
			continue
		if area != "ward":
			continue
		var wc: Color = look["color"]
		var rc := t.stats.range_cells
		var a := ward_alpha(t)
		var bright := a > WARD_IDLE_ALPHA
		if t.stats.casts_shadow():
			ci.draw_circle(view.ground(t.centre), view.cells_to_px(rc), WARD_SHADOW_FILL)
		view.ring(ci, t.centre, rc, Color(wc, a), 4.0 if bright else 2.0, 64)
		var rot := board.time * TAU / WARD_TURN_SECONDS
		for i in 5:
			var st := rot + i * TAU / 5.0
			view.ring(ci, t.centre, rc, Color(wc, minf(1.0, a + 0.15)), 4.0, 6, st, st + 0.22)


## LT-49: the Searchlight's aura: a faint disc and rim at the radius, and a beam wedge
## from the tower to the rim turning once per SEARCH_SWEEP_SECONDS (decoration: what is
## revealed is the whole disc, sim state). `sc`: the look's colour (LT-104). Ground, on `ci`.
func _draw_searchlight(ci: CanvasItem, t: TowerRecord, sc: Color) -> void:
	var c := view.ground(t.centre)
	var r := view.cells_to_px(t.stats.range_cells)
	var a := ward_alpha(t)
	ci.draw_circle(c, r, Color(sc, SEARCH_DISC_ALPHA * (1.0 + a)))
	view.ring(ci, t.centre, t.stats.range_cells, Color(sc, a * 0.8), 2.0, 64)
	var dir := searchlight_heading()
	var pts := PackedVector2Array([c])
	var cols := PackedColorArray([Color(sc, 0.35 + 0.25 * a)])
	var steps := 8
	for i in steps + 1:
		var ang := dir - SEARCH_CONE + 2.0 * SEARCH_CONE * i / steps
		pts.append(view.ground(t.centre + Vector2(cos(ang), sin(ang)) * t.stats.range_cells))
		cols.append(Color(sc, 0.04))
	ci.draw_polygon(pts, cols)


## LT-104: body colour, radius and rim from the enemy's look row (LookCatalog.enemy_look);
## every marker radius and the HP bar move out by the radius above the built-in 0.25 cell.
## LT-126 roles: the body and its markers are upright (U: drawn in screen px round the
## projected foot, body_anchor(p)), the slow mark is a ground ring (G, view.ring; LT-128: in
## _draw_enemy_ground) and the HP bar sits at a height (H, view.project(p, h)). `p`: the
## drawn position (cells).
func _draw_enemy(e: EnemyRecord, p: Vector2) -> void:
	var px := figure_anchor(p, e.def.flying)
	var look := LookCatalog.enemy_row(LookCatalog.enemy_look(e))
	var body: float = look["radius"]
	var color := _enemy_color(e, look)
	var dip := _enemy_dip(e)
	var c := enemy_card(e.def)
	if c != null:
		_draw_enemy_card(e, c, px, body, look["ring"], color, dip)
		return
	var dr := body - LookCatalog.ENEMY_RADIUS  # 0 for the built-in look
	if dip > 0.5:  # a torn frame: a faint double a few pixels off
		var ghost := color
		# LT-40: fade the double in over dip 0.5..0.7 instead of popping in at full alpha.
		ghost.a = _ghost_alpha(dip)
		draw_circle(px + Vector2(view.cells_to_px(0.15), 0), view.cells_to_px(body), _lit(ghost))
	draw_circle(px, view.cells_to_px(body), _lit(color))
	# LT-128 §3.1 (S11 F2): the bar is a local offset above the body, so the figure's scale
	# places it (a 3D lift, project(p, h), would be scaled by k a second time)
	var w := view.cells_to_px(0.6)
	var bar := Rect2(px + Vector2(-w * 0.5, -view.cells_to_px(0.4 + dr)), Vector2(w, ENEMY_BAR_H))
	_draw_enemy_marks(e, px, body, look["ring"], color, dip, px, 0.3 + dr, bar)


## LT-154 (LT-155 §5): enemy `e` drawn with its card `c`, foot at `px` (local, figure scale
## applied by the caller's transform, so k = 1): the torn-frame double and the body as the
## card (modulate _enemy_card_modulate), then the marks of _draw_enemy round the card's
## `center` with radius max(look radius `body`, half the card width) capped at
## ENEMY_CARD_RING_MAX, bleed drops from the foot, the HP bar ENEMY_CARD_BAR_GAP above the
## card's top edge.
func _draw_enemy_card(e: EnemyRecord, c: BuildingArt.Card, px: Vector2, body: float,
		look_ring: bool, color: Color, dip: float) -> void:
	var mod := _enemy_card_modulate(e.revealed, color.a)
	var mad := 0.0 if e.revealed else _card_madness()  # a revealed fake is grey, as the circle
	# a revealed fake gets no night gain: its eyes go out while a real enemy's burn
	var glow := _glow_color(Color.WHITE) if e.revealed else _enemy_glow_color()
	if dip > 0.5:  # the torn-frame double, as the circle's
		var ga := _ghost_alpha(dip)
		_draw_enemy_card_layers(c, px + Vector2(view.cells_to_px(0.15), 0),
			Color(mod, ga), Color(glow, glow.a * ga), mad * ga)
	var r := _draw_enemy_card_layers(c, px, mod, Color(glow, glow.a * color.a), mad * color.a)
	var centre := px + (c.center - c.foot) * card_scale(c, 1.0)
	var ring := minf(maxf(body, c.size.x * 0.5 / c.px_per_cell), ENEMY_CARD_RING_MAX)
	var w := view.cells_to_px(0.6)
	var bar := Rect2(centre.x - w * 0.5, r.position.y - ENEMY_CARD_BAR_GAP - ENEMY_BAR_H,
		w, ENEMY_BAR_H)
	_draw_enemy_marks(e, centre, ring, look_ring, color, dip, px, 0.05, bar)


## LT-154: card `c`'s body (modulate `body`), its white silhouette in the lit madness red at
## alpha `mad` (alpha-over blending: the art's colours move `mad` of the way to the red), and
## its glow layer (modulate `glow`, _enemy_glow_color: a glow is painted in its own colour),
## with its foot at `foot`, at k = 1 (inside the figure transform); returns the drawn rect.
## LT-261: with _fig_flip all three are mirrored about the foot (enemy_draw_rect).
func _draw_enemy_card_layers(c: BuildingArt.Card, foot: Vector2, body: Color,
		glow: Color, mad := 0.0) -> Rect2:
	var r := enemy_draw_rect(c, foot, _fig_flip)
	draw_texture_rect(c.texture, r, false, body)
	if mad > 0.0:
		draw_texture_rect(c.silhouette(), r, false, _lit(Color(COLOR_ENEMY_MAD, mad)))
	if c.glow != null and glow.a > 0.0:
		draw_texture_rect(c.glow, r, false, glow)
	return Rect2(r.position, r.size.abs())


## LT-261: where enemy card `c` is drawn with its foot at `foot`, at k = 1: card_rect, or with
## `flip` its mirror image about the foot. The mirror has a negative width, which makes
## draw_texture_rect flip the texture; its `position` is the left edge either way.
func enemy_draw_rect(c: BuildingArt.Card, foot: Vector2, flip: bool) -> Rect2:
	var r := card_rect(c, foot, 1.0)
	if not flip:
		return r
	return Rect2(2.0 * foot.x - r.end.x, r.position.y, -r.size.x, r.size.y)


## LT-40: the torn-frame double's alpha at flicker dip `dip` (> 0.5): faded in over 0.5..0.7.
static func _ghost_alpha(dip: float) -> float:
	return 0.35 * clampf((dip - 0.5) / 0.2, 0.0, 1.0)


## The marks drawn over enemy `e`'s body (circle or card), centred on `centre` with radius
## `r` (cells; the built-in look's marks are laid out for LookCatalog.ENEMY_RADIUS and grow
## with r): the look `ring`, bleed drops below `bleed_at` (from `bleed_cells` down), the
## madness outline, sealed lid, vuln outline, revealed ring and slash, debug fake ring, and
## the HP bar (back `bar`, fill its hp share), all in body colour `color`'s alpha and
## faded by the flicker `dip` as before LT-154.
func _draw_enemy_marks(e: EnemyRecord, centre: Vector2, r: float, ring: bool, color: Color,
		dip: float, bleed_at: Vector2, bleed_cells: float, bar: Rect2) -> void:
	var mad := _madness
	var dr := r - LookCatalog.ENEMY_RADIUS
	var marks := e.markers
	if ring:  # LT-104: a dark rim (an enemy look's `ring`)
		draw_arc(centre, view.cells_to_px(r), 0, TAU, 24, _lit(Color(COLOR_ENEMY_OUTLINE, color.a)), 2.0)
	if marks.has("bleed"):  # two red drops dripping below the body
		for i in 2:
			var ph := fposmod(board.time / BLEED_DROP_SECONDS + i * 0.5, 1.0)
			var dc := Color(MARK_BLEED, color.a * (1.0 - ph * 0.7))
			draw_circle(bleed_at + Vector2(view.cells_to_px(i - 0.5) * 0.22,
				view.cells_to_px(bleed_cells + 0.2 * ph)), view.cells_to_px(0.09), _lit(dc))
	if mad > 0.0:
		draw_arc(centre, view.cells_to_px(r), 0, TAU, 24, _lit(Color(COLOR_ENEMY_OUTLINE, color.a * mad)), 3.0)
	if marks.has("sealed"):  # LT-51: a silver lid over the body while banish-immune
		draw_arc(centre, view.cells_to_px(BANISH_LID_CELLS + dr), PI * 1.15, PI * 1.85, 10,
			_lit(Color(LookCatalog.color("banish"), 0.85 * color.a)), 2.0)
	if marks.has("vuln"):  # body outline
		draw_arc(centre, view.cells_to_px(r), 0, TAU, 24, _lit(Color(MARK_VULN, color.a)), 2.0)
	if e.revealed:  # LT-49: amber ring outside the dashed slow mark, slash across the body
		var mc := _lit(Color(REVEALED_MARK, 1.0 - dip))
		draw_arc(centre, view.cells_to_px(REVEALED_RING_CELLS + dr), 0, TAU, 24, mc, 3.0)
		# U: the slash is a shape in screen px across the body
		var d := Vector2(1, -1).normalized() * view.cells_to_px(REVEALED_SLASH_CELLS)
		draw_line(centre - d, centre + d, mc, 3.0)
	if game.reader.debug_is_fake_id(e.id):
		draw_arc(centre, view.cells_to_px(0.3 + dr), 0, TAU, 24, _lit(COLOR_DEBUG_FAKE), 2.0)
	var w := bar.size.x
	draw_rect(bar, _lit(Color(COLOR_HP_BACK, 1.0 - dip)))
	bar.size.x = w * clampf(e.hp / e.max_hp, 0.0, 1.0)
	draw_rect(bar, _lit(Color(COLOR_HP, 1.0 - dip)))


## LT-244 (§4.1): a town walker `w` at street point `p` (cells), standing on the street's top
## (body_anchor; BoardView.surface_h reads the town height): its kind's body, ring and madness
## tint like an enemy, nothing else. It is on no board cell, so no tower reaches it: no HP bar,
## no marks, no flicker, never revealed, not clickable (not in board.last_pos).
func _draw_walker(w: TownWalkerRecord, p: Vector2) -> void:
	var px := body_anchor(p)
	var c := enemy_card(w.def)
	if c != null:  # LT-154: its kind's card, madness tint, no marks
		_draw_enemy_card_layers(c, px, _enemy_card_modulate(false, 1.0), _enemy_glow_color(),
			_card_madness())
		return
	var look := LookCatalog.enemy_row(LookCatalog.enemy_look_of(w.def))
	var r := view.cells_to_px(float(look["radius"]))
	var color := Color(look["color"]).lerp(COLOR_ENEMY_MAD, _madness)
	draw_circle(px, r, _lit(color))
	if look["ring"]:
		draw_arc(px, r, 0, TAU, 24, _lit(COLOR_ENEMY_OUTLINE), 2.0)
	if _madness > 0.0:
		draw_arc(px, r, 0, TAU, 24, _lit(Color(COLOR_ENEMY_OUTLINE, _madness)), 3.0)


## The flicker dip of enemy `e` this draw (0 while lucid): both halves of an enemy fade by it.
func _enemy_dip(e: EnemyRecord) -> float:
	return _flicker * board.flicker_dip(e.id) if _flicker > 0.0 else 0.0


## The body colour of enemy `e` with look row `look` this draw: the look's colour tinted by
## madness (LT-23 Q10), ghost grey for a revealed fake (LT-49), faded by the flicker dip.
## Both halves read it, so the slow ring keeps the body's alpha.
func _enemy_color(e: EnemyRecord, look: Dictionary) -> Color:
	var color := Color(look["color"]).lerp(COLOR_ENEMY_MAD, _madness)
	if e.revealed:
		color = Color(REVEALED_BODY, REVEALED_ALPHA)
	color.a *= 1.0 - _enemy_dip(e)
	return color


## LT-154 (LT-155 §5): a card's body modulate this draw: the figure's light gain (_card_gain),
## times the revealed-fake grey for a revealed fake, at alpha `alpha` (the body alpha of
## _enemy_color). The look colour does not tint a card; madness is a red overlay
## (_card_madness), not a multiply, so dark art really moves toward red.
func _enemy_card_modulate(revealed: bool, alpha: float) -> Color:
	var tint := REVEALED_BODY if revealed else Color.WHITE
	var g := _card_gain()
	return Color(tint.r * g.r, tint.g * g.g, tint.b * g.b, alpha)


## LT-154 (owner Q3 "Наполовину"): the share by which a card's colours move toward
## COLOR_ENEMY_MAD this draw: ENEMY_CARD_MAD_WEIGHT at full madness, 0 while lucid.
func _card_madness() -> float:
	return _madness * ENEMY_CARD_MAD_WEIGHT


## LT-154: how far a click may be from enemy kind `def`'s body centre (enemy_centre), in
## cells at figure scale 1: the farthest canvas edge of its card from the card's `center`, or
## 0 for a kind without a card (Board.enemy_at_screen floors it at PICK_RADIUS).
func enemy_reach(def: EnemyDef) -> float:
	var c := enemy_card(def)
	if c == null:
		return 0.0
	var far := maxf(maxf(c.center.x, c.size.x - c.center.x), maxf(c.center.y, c.size.y - c.center.y))
	return far / c.px_per_cell


## LT-128 (LT-126 L1): the ground part of enemy `e` at `p` (cells), on `ci`: the dashed slow
## ring under the body, in the body's alpha (_enemy_color). LT-154 (LT-155 §3, Q2): a flyer
## drawn with a card also casts a soft ground shadow under `p`.
func _draw_enemy_ground(ci: CanvasItem, e: EnemyRecord, p: Vector2) -> void:
	var look := LookCatalog.enemy_row(LookCatalog.enemy_look(e))
	if e.def.flying and enemy_card(e.def) != null:
		_draw_flyer_shadow(ci, p, FLYER_SHADOW_ALPHA * _enemy_color(e, look).a)
	if not e.markers.has("slow"):
		return
	var dr: float = float(look["radius"]) - LookCatalog.ENEMY_RADIUS
	var sc := Color(WARD_COLOR, _enemy_color(e, look).a)
	for i in 6:
		var st := i * TAU / 6.0
		view.ring(ci, p, MARK_SLOW_CELLS + dr, sc, 2.0, 4, st, st + TAU / 12.0)


## LT-154 (LT-155 §3): a soft dark ellipse FLYER_SHADOW_CELLS across on the ground at `p`
## (cells), on `ci`: three nested fills, so the peak alpha is `alpha` and the rim is soft.
func _draw_flyer_shadow(ci: CanvasItem, p: Vector2, alpha: float) -> void:
	var o := view.ground(p)
	for layer in 3:
		var f := 1.0 - layer * 0.3
		var half := Vector2(view.cells_to_px(FLYER_SHADOW_CELLS.x),
				view.cells_to_px(FLYER_SHADOW_CELLS.y)) * 0.5 * f
		var pts := PackedVector2Array()
		for i in 20:
			var a := i * TAU / 20.0
			pts.append(o + Vector2(cos(a) * half.x, sin(a) * half.y))
		ci.draw_colored_polygon(pts, Color(0, 0, 0, alpha / 3.0))


## LT-52 (P10): a Summoning Circle's leash ring (faint, ground: view.ring on `ci`; LT-128:
## under every figure). LT-104: for a tower whose look row has area "summon_ring", in that
## row's colour.
func _draw_leash(ci: CanvasItem, t: TowerRecord) -> void:
	var rc: Color = LookCatalog.row(Board.shot_kind(t))["color"]
	view.ring(ci, t.centre, t.stats.summon_leash(), Color(rc, SUMMON_RING_ALPHA), 1.0, 64)


## LT-128 (LT-126 L1): the ground part of ally `a` at `p`: the claw line along the ground to
## its held enemy at this frame's position (`pos`: enemy id -> cells), on `ci`.
func _draw_ally_ground(ci: CanvasItem, a: AllyRecord, p: Vector2,
		pos: Dictionary[int, Vector2]) -> void:
	if a.held_id >= 0 and pos.has(a.held_id):
		var ac := LookCatalog.ally_color(a.source)
		ci.draw_line(view.ground(p), view.ground(pos[a.held_id]), Color(ac, 0.9), 2.0)


## LT-52 (P10): a live ally at its interpolated position `p` (cells), upright (U) round the
## projected foot (body_anchor): the body (wing strokes when it flies) and its HP bar below
## the body; its claw line is ground (_draw_ally_ground). LT-104: its colour is its tower
## def's SUMMON look (LookCatalog.ally_color, survives a sale).
func _draw_ally(a: AllyRecord, p: Vector2) -> void:
	var px := figure_anchor(p, a.flying)
	var ac := _lit(LookCatalog.ally_color(a.source))
	var r := view.cells_to_px(ALLY_RADIUS_CELLS)
	if a.flying:
		for side: float in [-1.0, 1.0]:
			draw_line(px + Vector2(side * r * 0.6, 0), px + Vector2(side * r * 1.9, -r * 0.9),
				ac, 2.0)
	draw_circle(px, r, _lit(ALLY_BODY))
	draw_arc(px, r, 0, TAU, 20, ac, 2.0)
	var w := view.cells_to_px(0.5)
	var bar := Rect2(px + Vector2(-w * 0.5, r + 3.0), Vector2(w, 3))
	draw_rect(bar, _lit(COLOR_HP_BACK))
	bar.size.x = w * clampf(a.hp / a.max_hp, 0.0, 1.0) if a.max_hp > 0.0 else 0.0
	draw_rect(bar, _lit(ALLY_HP))
