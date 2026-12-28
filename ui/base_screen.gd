class_name BaseScreen
extends Control
## LT-223 (LT-211 §7), LT-226 (docs/design/LT-226-cutaway-art.md §4-§6), LT-290
## (docs/design/LT-290-free-building.md §6): the base screen, a full-width view over the board
## below the HUD bar, built only with rooms on. Left (x 0-872 base), the painted cut-away
## (CutawayView, the BaseArt kit) of a BaseLayout plan: every room in the slot the sim put it in
## (rooms.json `slots`, snapshot.rooms room id -> slot id). One flat button per painted slot
## (`Slot_<slot id>`): a room selects it, a "+" (open, empty, some unbuilt room fits) sets the
## slot filter; free and closed places have none. Closed tower floors keep "locked: beam L<n>";
## each closed group of places (lean-to, cellars) shows boards, one padlock and one caption
## ("Lean-to: beam L2"). Two ways to build: "+" then a row of the filtered list ("BUILD in
## <place>"), or a row of the full list then a place: place mode lights the places that take the
## room and dims the rest, one valid place builds at once. On plates over the painting: the
## header (Back, BASE, "Rooms N of M places"), the lighthouse strip (beam level + upgrade, lamp
## oil + buy, owner Q1) and the info plate in the sky right of the tower (the selected room with
## Sell, the filtered place, or place mode's prompt). Right, the build list (one row per room
## not built, rooms.json order, refused rows greyed with the reason; "Show all" clears the
## filter) over People (the crew panel's copy with the beds lines). Esc leaves place mode, then
## clears the filter, then closes. Every action goes through the UiContext commands; opening and
## closing are view actions (Game.open_base / close_base). LT-78: one field group, rebuilt on
## flush when an event marked it; a hidden screen drops the marks (open syncs it). The art loads
## once per process (BaseArt.shared(), §3.5); a broken art file leaves plain buttons in a
## fallback grid, so the screen still works.

const G_ALL := 1  ## the one field group
## Sim event -> the groups it may change (rooms, gold, crew, cap, phase, towers, beam, oil).
const REFRESH_ON: Dictionary[SimEvent.Type, int] = {
	SimEvent.Type.ROOM_BUILT: G_ALL,
	SimEvent.Type.ROOM_SOLD: G_ALL,
	SimEvent.Type.GOLD_CHANGED: G_ALL,
	SimEvent.Type.CREW_CHANGED: G_ALL,
	SimEvent.Type.SANITY_CAP_CHANGED: G_ALL,
	SimEvent.Type.BUILD_STARTED: G_ALL,
	SimEvent.Type.WAVE_STARTED: G_ALL,
	SimEvent.Type.TOWER_BUILT: G_ALL,
	SimEvent.Type.TOWER_SOLD: G_ALL,
	SimEvent.Type.TOWER_UPGRADED: G_ALL,
	SimEvent.Type.LIGHTHOUSE_UPGRADED: G_ALL,
	SimEvent.Type.OIL_CHANGED: G_ALL,
	SimEvent.Type.OUTCOME: G_ALL,
}
const FONT_SIZE := 14
const SMALL_FONT := 12
const LEFT_W := 872.0  ## the cut-away's width (930 screen px, §5); build list and People right
const HEADER_H := 32.0
const HEADER_PLATE_W := 319.0  ## §5: the header plate, x 0-340 screen px (wider for long text)
const FLOORS_X := 192.0  ## §5: FloorsLabel at x 205 screen px
const BUILD_H := 360.0  ## the build list's height (People below it)
const STRIP_W := 300.0  ## the lighthouse strip, top left of the cut-away
const PLATE_PAD := 4.0  ## the lighthouse plate's margin round the strip
## LT-290 §6: the info plate in kit screen px: the sky right of the tower, below the rift, above
## the hut roof. A taller text grows it upwards (only sky there).
const INFO_KIT := Rect2(690, 336, 235, 110)
const INFO_PAD := 8.0
const CAPTION_FONT := 12  ## §5: captions, 12 base px
const COLOR_CAPTION_BG := Color8(12, 20, 22)  ## §5: the kit's caption band colour
const COLOR_CAPTION := Color(0.92, 0.93, 0.9)
const COLOR_PLATE := Color(0.08, 0.08, 0.1, 0.94)
const COLOR_SELECTED := Color(1.0, 0.78, 0.3)  ## §5: the amber outline round the selected slot
const COLOR_HOVER := Color(1.0, 0.9, 0.7, 0.45)
const COLOR_DIM := Color(0.02, 0.03, 0.05, 0.55)  ## place mode: over the places that cannot take it
const SELECT_W := 2  ## the outline's width
## A broken art file (no slot geometry): plain buttons on this grid instead (BaseArt §7).
const FALLBACK_TOWER := Rect2(330, 470, 200, 48)  ## the ground row; floors stack upwards
const FALLBACK_ANNEX := Vector2(96, 44)
## §3.4: rooms in slots the painting has no place for (a modded rooms.json) get plain buttons in
## a column on the sky right of the tower (free with or without the art): the first here, the
## rest below; in place mode such a slot that takes the room gets a "Build in <name>" button.
const OVERFLOW := Rect2(652, 56, 200, 26)
const COLOR_LOCKED := Color(0.62, 0.62, 0.66)
const COLOR_TITLE := Color(0.85, 0.8, 0.6)
const HINT_TEXT := "Click a room to see it, a \"+\" to list what can go there."
## LT-290 §6: the caption name of a closed group of places (rooms.json slot `group`); another
## group shows its id with spaces.
const GROUP_NAMES := {"big_house": "Big house", "lean_to": "Lean-to", "cellars": "Cellars",
	"water_hut": "Water hut", "tower": "Tower"}

var ctx: UiContext  ## set by the Game before the screen enters the tree
var floors_label: Label
var lighthouse: LighthousePanel  ## owner Q1: beam upgrade and lamp oil live here
var art: BaseArt  ## BaseArt.shared() on the first open (tests may set another before it)
var view: CutawayView
var plan: Dictionary = {}  ## BaseLayout.plan() of the last rebuild: slot id -> state
var tower_rect: Rect2  ## the tower picture's rect (base px, this control's frame)
var captions: Dictionary[String, Label] = {}  ## slot id -> its caption
var slot_buttons: Dictionary[String, Button] = {}  ## painted slot id -> its flat button
var dims: Control  ## place mode: a dark rect over each painted place that cannot take the room
var overflow_box: Control  ## rebuilt on each refresh: plain buttons of unpainted slots (§3.4)
var info_plate: ColorRect
var info_title: Label
var info_label: Label
var sell_button: Button
var build_title: Label
var show_all_button: Button
var build_rows: Dictionary[String, Button] = {}  ## room id -> its build-list row
var people: CrewPanel  ## LT-223 §2: the crew panel's copy, with beds lines
var filter := ""  ## "" all, else a slot id: the list shows the rooms that fit it (LT-290)
var selected := ""  ## the room whose info plate shows, "" none
var placing := ""  ## LT-290 §6 place mode: the room waiting for a place, "" none
var places: PackedStringArray = []  ## place mode: the slots that take `placing` now
var at_people := false  ## opened by the crew button (the People section is the entry)
var refresh_count := 0  ## LT-78 §8 B1: rebuilds so far (refresh and flush)
var _dirty := 0
var _art_applied := false
var _top := 0.0  ## the base y of this control (the HUD height)
var _base_w := 0.0  ## the base viewport width
## §3.4: what was already reported, so each is logged once: "<config instance id>|<case>"
## (push_error, rooms beyond the painted slots) and "<art instance id>|<room id>"
## (push_warning, a config room with no art: caption only).
static var _reported := {}


func _ready() -> void:
	visible = false
	var top := ScreenFrame.HUD_H
	var base := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	position = Vector2(0, top)
	size = Vector2(base.x, base.y - top)
	_top = top
	_base_w = base.x
	mouse_filter = Control.MOUSE_FILTER_STOP  # §1: clicks never reach the board
	theme = UiStyle.theme(FONT_SIZE)
	_rect("Background", Rect2(Vector2.ZERO, size), UiStyle.COLOR_BG)
	view = CutawayView.new()  # under every button and plate
	view.name = "CutawayView"
	view.base_width = _base_w
	view.top = _top
	view.position = Vector2.ZERO
	view.size = Vector2(LEFT_W, size.y)
	add_child(view)
	_make_slots()
	_make_header()
	_make_info()
	_make_build_list()
	_make_people()


# --- construction ------------------------------------------------------------------------

func _rect(node_name: String, r: Rect2, color: Color, parent: Node = self) -> ColorRect:
	var c := ColorRect.new()
	c.name = node_name
	c.color = color
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _label(node_name: String, pos: Vector2, w: float, color := Color.WHITE,
		parent: Node = self) -> Label:
	var l := SidePanel.make_label(node_name, color)
	l.position = pos
	l.size = Vector2(w, 0)
	l.custom_minimum_size = Vector2(w, 0)
	parent.add_child(l)
	return l


func _button(node_name: String, r: Rect2, on_pressed: Callable, text := "") -> Button:
	var b := SidePanel.make_button(node_name, on_pressed, text)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.position = r.position
	b.size = r.size
	b.custom_minimum_size = r.size
	add_child(b)
	return b


func _make_header() -> void:
	_rect("HeaderPlate", Rect2(0, 0, HEADER_PLATE_W, HEADER_H), COLOR_PLATE)
	_button("BackButton", Rect2(8, 2, 120, 28), close, "< Back to map")
	var title := _label("Title", Vector2(144, 6), 44, COLOR_TITLE)
	title.text = "BASE"
	floors_label = _label("FloorsLabel", Vector2(FLOORS_X, 6), HEADER_PLATE_W - FLOORS_X,
		SidePanel.COLOR_INFO)
	floors_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_rect("LighthousePlate", Rect2(12 - PLATE_PAD, HEADER_H + 8 - PLATE_PAD,
		STRIP_W + 2 * PLATE_PAD, 0), COLOR_PLATE)
	lighthouse = LighthousePanel.new()
	lighthouse.name = "Lighthouse"
	lighthouse.ctx = ctx
	lighthouse.embedded = true
	lighthouse.position = Vector2(12, HEADER_H + 8)
	lighthouse.custom_minimum_size = Vector2(STRIP_W, 0)
	lighthouse.size = Vector2(STRIP_W, 0)
	add_child(lighthouse)
	lighthouse.visible = true
	lighthouse.resized.connect(_fit_lighthouse_plate)


## LT-290 §6: the place-mode dims, one flat button per painted slot, the overflow column and one
## caption per slot; the buttons go on the art's slots on the first open (_apply_art).
func _make_slots() -> void:
	for line in BaseLayout.overflow(ctx.config):
		var key := "%d|%s" % [ctx.config.get_instance_id(), line]
		if not _reported.has(key):
			_reported[key] = true
			push_error("BaseScreen: rooms.json has %s; a room there gets a plain button" % line)
	dims = _layer("Dims")
	var holder := _layer("Slots")
	for sid: String in BaseLayout.PAINTED:
		var b := SidePanel.make_button("Slot_" + sid, _on_slot_pressed.bind(sid))
		b.size_flags_horizontal = Control.SIZE_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.clip_text = true
		b.add_theme_font_size_override("font_size", SMALL_FONT)
		b.visible = false
		holder.add_child(b)
		slot_buttons[sid] = b
	overflow_box = _layer("Overflow")
	var caps := _layer("Captions")
	for sid: String in BaseLayout.PAINTED:
		var l := Label.new()
		l.name = "Caption_" + sid
		_caption_style(l)
		l.visible = false
		caps.add_child(l)
		captions[sid] = l


func _layer(node_name: String) -> Control:
	var c := Control.new()
	c.name = node_name
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	return c


## §5: 12 px text on the kit's dark band.
func _caption_style(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", CAPTION_FONT)
	l.add_theme_color_override("font_color", COLOR_CAPTION)
	var band := StyleBoxFlat.new()
	band.bg_color = COLOR_CAPTION_BG
	band.content_margin_left = 5
	band.content_margin_right = 5
	band.content_margin_top = 0
	band.content_margin_bottom = 1
	l.add_theme_stylebox_override("normal", band)


## Centres label `l` on slot `sid`'s label point (fallback: under the slot's rect).
func _place_caption(l: Label, sid: String) -> void:
	l.size = l.get_minimum_size()
	var at := _label_point(sid)
	l.position = (at - Vector2(l.size.x / 2.0, l.size.y / 2.0)).round()


func _label_point(sid: String) -> Vector2:
	var sl := art.slot(sid)
	if sl.is_empty():
		var r := _slot_rect(sid)
		return Vector2(r.get_center().x, r.end.y)
	return art.to_base(Vector2(float(sl["label"][0]), float(sl["label"][1])), _base_w, _top)


## The art on the first open (§3.5): BaseArt.shared() unless a test set one; the slot buttons
## go on their slots.
func _apply_art() -> void:
	if _art_applied:
		return
	_art_applied = true
	if art == null:
		art = BaseArt.shared()
	view.art = art
	if art.ok():
		for id: String in art.missing_rooms(ctx.config.rooms.rooms.keys()):
			var key := "%d|%s" % [art.get_instance_id(), id]
			if not _reported.has(key):
				_reported[key] = true
				push_warning("BaseScreen: room %s has no art in %s: caption only" % [id,
					BaseArt.LAYOUT])
		var t: Array = art.tower()["rect"]
		tower_rect = art.rect_to_base(Rect2(float(t[0]), float(t[1]), float(t[2]), float(t[3])),
			_base_w, _top)
	else:
		var n := BaseLayout.TOWER.size()
		tower_rect = Rect2(FALLBACK_TOWER.position.x, FALLBACK_TOWER.end.y
			- n * FALLBACK_TOWER.size.y, FALLBACK_TOWER.size.x, n * FALLBACK_TOWER.size.y)
	for sid: String in slot_buttons:
		_place(slot_buttons[sid], _slot_rect(sid))
		_flatten(slot_buttons[sid])


## Slot `sid`'s rect in base px (this control's frame); the fallback grid without the art.
func _slot_rect(sid: String) -> Rect2:
	if art.ok() and not art.slot(sid).is_empty():
		return art.slot_rect_base(sid, _base_w, _top)
	var i := BaseLayout.TOWER.find(sid)
	if i >= 0:
		return Rect2(FALLBACK_TOWER.position - Vector2(0, i * FALLBACK_TOWER.size.y),
			FALLBACK_TOWER.size - Vector2(0, 4))
	var bottom := size.y - FALLBACK_ANNEX.y - 8
	i = maxi(BaseLayout.PAINTED.find(sid) - BaseLayout.TOWER.size(), 0)  # the other places
	return Rect2(Vector2(8 + (i % 3) * (FALLBACK_ANNEX.x + 6),
		bottom - (i / 3) * (FALLBACK_ANNEX.y + 6)), FALLBACK_ANNEX)


func _place(b: Control, r: Rect2) -> void:
	b.position = r.position
	b.custom_minimum_size = r.size
	b.size = r.size


## A slot button over the painting: no box, its text kept (tests, screen readers) but not
## drawn (the caption shows the name); hover and selection draw an outline (_mark). Without
## the art the plain button stays.
func _flatten(b: Button) -> void:
	if not art.ok():
		return
	b.set_meta("flat", true)
	for c: String in ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, Color.TRANSPARENT)
	_mark(b, false)


func _outline(color: Color, width: int) -> StyleBox:
	if width == 0:
		return StyleBoxEmpty.new()
	var o := StyleBoxFlat.new()
	o.draw_center = false
	o.border_color = color
	o.set_border_width_all(width)
	return o


## LT-290 §6: the info plate in the sky right of the tower: a title, a wrapping text and Sell,
## laid out by _layout_info (its height follows the text).
func _make_info() -> void:
	info_plate = _rect("InfoPlate", Rect2(), COLOR_PLATE)
	var w := _info_rect().size.x - 2 * INFO_PAD
	info_title = _label("InfoTitle", Vector2(INFO_PAD, INFO_PAD), w, COLOR_TITLE, info_plate)
	info_title.add_theme_font_size_override("font_size", SMALL_FONT + 1)
	info_label = _label("InfoLabel", Vector2(INFO_PAD, 0), w, Color.WHITE, info_plate)
	info_label.add_theme_font_size_override("font_size", SMALL_FONT)
	sell_button = SidePanel.make_button("SellButton", _on_sell_pressed)
	sell_button.size_flags_horizontal = Control.SIZE_FILL
	sell_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	sell_button.add_theme_font_size_override("font_size", SMALL_FONT)
	info_plate.add_child(sell_button)


## INFO_KIT in base px (the kit frame applies without the art too: it is only a scale).
func _info_rect() -> Rect2:
	var s := _base_w / float(BaseArt.SCREEN.x)
	return Rect2((INFO_KIT.position + Vector2(0, BaseArt.FRAME_SHIFT_Y)) * s - Vector2(0, _top),
		INFO_KIT.size * s)


func _make_build_list() -> void:
	_rect("Divider", Rect2(LEFT_W, 0, 2, size.y), UiStyle.COLOR_BORDER)
	build_title = _label("BuildTitle", Vector2(LEFT_W + 12, 6), 240, COLOR_TITLE)
	build_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	build_title.clip_text = true
	show_all_button = _button("ShowAllButton", Rect2(size.x - 100, 2, 92, 28), show_all,
		"Show all")
	var scroll := ScrollContainer.new()
	scroll.name = "BuildScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(LEFT_W + 8, HEADER_H + 2)
	scroll.size = Vector2(size.x - LEFT_W - 16, BUILD_H - HEADER_H - 4)
	add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "BuildList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for id: String in ctx.config.rooms.rooms:
		if ctx.config.rooms.rooms[id].is_built_in():
			continue
		var b := SidePanel.make_button("Build_" + id, _on_build_pressed.bind(id))
		b.add_theme_font_size_override("font_size", SMALL_FONT + 1)
		list.add_child(b)
		build_rows[id] = b


func _make_people() -> void:
	_rect("PeopleDivider", Rect2(LEFT_W, BUILD_H, size.x - LEFT_W, 2), UiStyle.COLOR_BORDER)
	var title := _label("PeopleTitle", Vector2(LEFT_W + 12, BUILD_H + 6), 200, COLOR_TITLE)
	title.text = "PEOPLE"
	var scroll := ScrollContainer.new()
	scroll.name = "PeopleScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(LEFT_W + 8, BUILD_H + 30)
	scroll.size = Vector2(size.x - LEFT_W - 16, size.y - BUILD_H - 34)
	add_child(scroll)
	people = CrewPanel.new()
	people.name = "People"
	people.ctx = ctx
	people.in_base = true
	people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(people)
	people.visible = true
	people.title_label.visible = false  # the section title is PeopleTitle


# --- open, close, events -----------------------------------------------------------------

## §1: shows the screen (the Game checks day, rooms on and no outcome), filter, selection and
## place mode cleared, every field synced.
func open(p_at_people := false) -> void:
	at_people = p_at_people
	filter = ""
	selected = ""
	placing = ""
	visible = true
	refresh()


## Back, B, dusk and the outcome: place mode ends with the screen.
func close() -> void:
	placing = ""
	visible = false


## LT-78 §1: full sync (open, tests).
func refresh() -> void:
	_dirty = 0
	_rebuild(G_ALL)


## LT-78 §1: marks the groups `ev` may change; flush() rebuilds them once per drain.
func on_event(ev: SimEvent) -> void:
	_dirty |= REFRESH_ON.get(ev.type, 0)


## LT-78 §1: rebuilds the marked groups; a hidden screen drops the marks (open syncs it).
func flush() -> void:
	if _dirty == 0:
		return
	var mask := _dirty
	_dirty = 0
	_rebuild(mask)


## LT-290 §6: Esc leaves place mode, then clears the slot filter, then closes the screen (before
## the side panel's Esc, which has no view open then).
func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if placing != "":
		placing = ""
		refresh()
	elif filter != "":
		filter = ""
		refresh()
	else:
		close()


func _rebuild(mask: int) -> void:
	if not visible or not (mask & G_ALL):
		return
	refresh_count += 1
	_apply_art()
	var built := ctx.snapshot.rooms
	# LT-290 §6: standing rooms (built-in and sea included) of the open places
	floors_label.text = "Rooms %d of %d places" % [built.size(), ctx.snapshot.slots_open.size()]
	_fit_header_plate()
	plan = BaseLayout.plan(ctx.config, built, ctx.snapshot.slots_open)
	_settle(built)
	var groups := _closed_groups()
	view.set_plan(_shown_plan(), _people_on(built), groups)
	_refresh_slots()
	_refresh_overflow()
	_refresh_captions(groups)
	_refresh_build_list(built)
	_refresh_info(built)
	lighthouse.refresh()
	people.refresh()


## LT-290 §6: what changed under the screen ends what no longer holds: a selection whose room
## went, a filter whose place is no longer a "+" (filled, or closed), place mode whose room can
## no longer go anywhere (built, gold spent, dusk, the outcome); a taken place drops out of
## `places`.
func _settle(built: Dictionary) -> void:
	if selected != "" and not built.has(selected):
		selected = ""
	if filter != "" and plan.get(filter, {}).get("show", "") != BaseLayout.PLUS:
		filter = ""
	places = _places_for(placing) if placing != "" else PackedStringArray()
	if places.is_empty():
		placing = ""


## The slots (rooms.json order, painted or not) where room `id` may be built now.
func _places_for(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for sid: String in ctx.config.rooms.slots:
		if ctx.reader.can_build_room(id, sid) == SimCommand.CommandResult.OK:
			out.append(sid)
	return out


## The plan CutawayView draws: in place mode a "+" only where the room may go.
func _shown_plan() -> Dictionary:
	if placing == "":
		return plan
	var out := {}
	for sid: String in plan:
		var st: Dictionary = plan[sid]
		if st["show"] == BaseLayout.PLUS and not places.has(sid):
			st = st.duplicate()
			st["show"] = BaseLayout.FREE
		out[sid] = st
	return out


## §5: the header plate covers the floors text however long it is.
func _fit_header_plate() -> void:
	floors_label.reset_size()
	var plate := get_node("HeaderPlate") as ColorRect
	plate.size.x = maxf(HEADER_PLATE_W, FLOORS_X + floors_label.size.x + 8.0)


## §5: the lighthouse plate follows the strip's laid-out height (its wrapping labels know their
## height only after a layout pass, so this runs on the strip's `resized`).
func _fit_lighthouse_plate() -> void:
	var plate := get_node("LighthousePlate") as ColorRect
	plate.size.y = lighthouse.size.y + 2 * PLATE_PAD


## §4.1: room id -> true when the room brings people and its kind has anyone (reserve + on
## duty), so its person is drawn.
func _people_on(built: Dictionary) -> Dictionary:
	var out := {}
	var reserve := ctx.reader.crew_reserve()
	for id: String in built:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms.get(id)
		if room == null or room.people == null:
			continue
		var kind := room.people.kind
		out[id] = int(reserve.get(kind, 0)) + CrewPanel.on_duty(ctx.snapshot, kind) > 0
	return out


# --- fields ------------------------------------------------------------------------------

## LT-290 §6: one flat button per painted slot: a room selects it, a "+" filters the list (its
## slot outlined while filtered); free and closed places have none. In place mode only the
## places that take the room show, outlined, and a dark rect dims every other place.
func _refresh_slots() -> void:
	var rooms := ctx.config.rooms.rooms
	for c in dims.get_children():
		dims.remove_child(c)
		c.queue_free()
	for sid: String in slot_buttons:
		var b := slot_buttons[sid]
		var st: Dictionary = plan[sid]
		b.disabled = false
		if placing != "":
			b.visible = places.has(sid)
			b.text = "+" if b.visible else ""
			b.tooltip_text = "Build %s here" % rooms[placing].name
			_mark(b, b.visible)
			if not b.visible:
				_rect("Dim_" + sid, _slot_rect(sid), COLOR_DIM, dims)
			continue
		b.visible = st["show"] == BaseLayout.ROOM or st["show"] == BaseLayout.PLUS
		if st["show"] == BaseLayout.ROOM:
			var room: RoomsConfig.Room = rooms[st["room"]]
			var effect := RoomText.effect(ctx.config, room)
			b.text = room.name
			b.tooltip_text = room.name if effect == "" else "%s: %s" % [room.name, effect]
			_mark(b, room.id == selected)
		else:
			b.text = "+" if b.visible else ""
			b.tooltip_text = ""
			_mark(b, b.visible and sid == filter)


## §3.4: a room standing in a slot the painting has no place for (a modded config) gets a plain
## Room_<id> button in the OVERFLOW column; in place mode such a slot that takes the room gets
## a Place_<slot id> button instead.
func _refresh_overflow() -> void:
	for c in overflow_box.get_children():
		overflow_box.remove_child(c)
		c.queue_free()
	var row := 0
	if placing != "":
		for sid in places:
			if not BaseLayout.PAINTED.has(sid):
				var b := _overflow_button("Place_" + sid, row, "Build in " + _slot_name(sid),
					_on_slot_pressed.bind(sid))
				_mark(b, true)
				row += 1
		return
	for id: String in ctx.snapshot.rooms:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms.get(id)
		if room == null or BaseLayout.slot_of(plan, id) != "":
			continue
		var b := _overflow_button("Room_" + id, row, room.name, select_room.bind(id))
		var effect := RoomText.effect(ctx.config, room)
		b.tooltip_text = room.name if effect == "" else "%s: %s" % [room.name, effect]
		_mark(b, id == selected)
		row += 1


func _overflow_button(node_name: String, row: int, text: String, on_pressed: Callable
		) -> Button:
	var b := SidePanel.make_button(node_name, on_pressed, text)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.clip_text = true
	b.add_theme_font_size_override("font_size", SMALL_FONT)
	_place(b, Rect2(OVERFLOW.position + Vector2(0, row * (OVERFLOW.size.y + 4)), OVERFLOW.size))
	overflow_box.add_child(b)
	return b


## The button of built room `id`: its slot's flat button, or its overflow button; null when it
## has none (not built).
func room_button(id: String) -> Button:
	var sid := BaseLayout.slot_of(plan, id)
	if sid != "":
		return slot_buttons[sid]
	return overflow_box.get_node_or_null("Room_" + id) as Button


## LT-290 §6: one caption per closed group of places outside the tower: closed slot id (the
## middle of the group's closed places, PAINTED order) -> "Lean-to: beam L2" (the lowest beam
## level that opens one of them). A place rooms.json does not list has no group and no caption.
## CutawayView draws the padlock on these slots.
func _closed_groups() -> Dictionary:
	var members := {}  ## group -> its closed slot ids
	var level := {}  ## group -> the lowest opens_at
	for sid: String in BaseLayout.PAINTED:
		var st: Dictionary = plan[sid]
		var sl: RoomsConfig.Slot = ctx.config.rooms.slots.get(sid)
		if st["show"] != BaseLayout.CLOSED or sl == null or int(st["opens_at"]) <= 0:
			continue
		if not members.has(sl.group):
			members[sl.group] = []
			level[sl.group] = int(st["opens_at"])
		members[sl.group].append(sid)
		level[sl.group] = mini(level[sl.group], int(st["opens_at"]))
	var out := {}
	for g: String in members:
		var ids: Array = members[g]
		out[ids[ids.size() / 2]] = "%s: beam L%d" % [_group_name(g), level[g]]
	return out


func _group_name(group: String) -> String:
	return GROUP_NAMES.get(group, group.replace("_", " ").capitalize())


## §5: a caption on each slot with a room (the ground floor: the built-in), "locked: beam L<n>"
## on each closed tower floor, and the closed groups' captions (`groups`, _closed_groups).
func _refresh_captions(groups: Dictionary) -> void:
	for sid: String in captions:
		var l := captions[sid]
		var st: Dictionary = plan.get(sid, {})
		var text := ""
		var locked := true
		if st.is_empty() or not art.ok():
			pass
		elif st["show"] == BaseLayout.ROOM:
			text = ctx.config.rooms.rooms[st["room"]].name
			locked = false
		elif st["show"] == BaseLayout.LOCKED:
			var at: int = st["opens_at"]
			text = "locked: beam L%d" % at if at > 0 else "locked"
		elif groups.has(sid):
			text = groups[sid]
		l.visible = text != ""
		if not l.visible:
			continue
		l.text = text
		l.add_theme_color_override("font_color", COLOR_LOCKED if locked else COLOR_CAPTION)
		_place_caption(l, sid)


## LT-290: the list shows every room, or with a slot filter the rooms that fit that slot by
## the sea flag.
func _matches_filter(room: RoomsConfig.Room) -> bool:
	return filter == "" or ctx.config.rooms.allows(room, filter)


func _refresh_build_list(built: Dictionary) -> void:
	var level := ctx.snapshot.lighthouse_level
	build_title.text = "BUILD" if filter == "" else "BUILD in " + _slot_name(filter)
	show_all_button.visible = filter != ""
	for id: String in build_rows:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms[id]
		var b := build_rows[id]
		b.visible = not built.has(id) and _matches_filter(room)
		if not b.visible:
			continue
		var r := ctx.reader.can_build_room(id, filter)
		b.disabled = r != SimCommand.CommandResult.OK
		var head := ("%s  %s  %s" % [room.name, TowerText.money(room.cost),
			RoomText.slot_tag(room)]).strip_edges()
		var line := RoomText.effect(ctx.config, room)
		if b.disabled:
			line = RoomText.build_refusal(ctx.config, room, r, built, level, filter)
		elif ctx.reader.would_drive_mad_room(id):
			line += TowerText.MADNESS_WARNING
		b.text = head + "\n   " + line
		_mark(b, id == placing)


## The display name of slot `sid` (rooms.json), the id when rooms.json has no such slot.
func _slot_name(sid: String) -> String:
	var sl: RoomsConfig.Slot = ctx.config.rooms.slots.get(sid)
	return sl.name if sl != null else sid


## LT-290 §6: the info plate shows place mode's prompt, else the selected room (effect, Built
## in / Built today / Permanent, Sell), else the filtered place, else the hint.
func _refresh_info(built: Dictionary) -> void:
	sell_button.visible = false
	if placing != "":
		var room: RoomsConfig.Room = ctx.config.rooms.rooms[placing]
		info_title.text = "Choose a place for %s (%s)" % [room.name, TowerText.money(room.cost)]
		info_label.text = "Click a lit place. Esc to cancel."
		if ctx.reader.would_drive_mad_room(placing):
			info_label.text += "\n" + TowerText.MADNESS_WARNING.strip_edges()
	elif selected != "":
		_refresh_room_info(built)
	elif filter != "":
		info_title.text = _slot_name(filter)
		info_label.text = "Empty place. Pick a room on the right, or Esc to cancel.\n%s" \
			% _places_text()
	else:
		info_title.text = ""
		info_label.text = HINT_TEXT
	_layout_info()


func _refresh_room_info(built: Dictionary) -> void:
	var room: RoomsConfig.Room = ctx.config.rooms.rooms[selected]
	var built_in := room.is_built_in()
	var today := ctx.reader.rooms_today().has(selected)
	var effect := RoomText.effect(ctx.config, room)
	info_title.text = room.name
	info_label.text = "%s\n%s · %s" % [effect + "." if effect != "" else "No effect.",
		"Built in" if built_in else ("Built today" if today else "Permanent"),
		_slot_name(built[selected])]
	sell_button.visible = not built_in
	if not sell_button.visible:
		return
	var r := ctx.reader.can_sell_room(selected)
	sell_button.disabled = r != SimCommand.CommandResult.OK
	# Same rule as RoomSystem.sell_room: roundi(cost x economy.same_day_refund_ratio).
	var refund := roundi(room.cost * ctx.config.economy.same_day_refund_ratio)
	sell_button.text = "Sell (+%s)" % TowerText.money(refund)
	if sell_button.disabled:
		sell_button.text += "\n" + RoomText.sell_refusal(r, ctx.reader.room_users(selected))


## "Places open now: 9 of 17", and what the next beam level opens.
func _places_text() -> String:
	var slots := ctx.config.rooms.slots
	var level := ctx.snapshot.lighthouse_level
	var text := "Places open now: %d of %d" % [ctx.snapshot.slots_open.size(), slots.size()]
	var more := 0
	for sid: String in slots:
		if not ctx.config.rooms.slot_open_at(sid, level) \
				and ctx.config.rooms.slot_open_at(sid, level + 1):
			more += 1
	if more > 0:
		text += "\nBeam L%d: +%d places" % [level + 2, more]
	return text


## The plate's height follows its text (title, wrapped text, Sell); it keeps INFO_KIT's bottom
## and grows upwards past INFO_KIT's height.
func _layout_info() -> void:
	var r := _info_rect()
	var w := r.size.x - 2 * INFO_PAD
	var y := INFO_PAD
	info_title.visible = info_title.text != ""
	for l: Label in [info_title, info_label]:
		if not l.visible:
			continue
		l.size = Vector2(w, 0)
		l.size = Vector2(w, l.get_minimum_size().y)
		l.position = Vector2(INFO_PAD, y)
		y += l.size.y + 2.0
	if sell_button.visible:
		sell_button.custom_minimum_size = Vector2(w, 0)
		sell_button.size = Vector2(w, 0)
		var h := maxf(28.0, sell_button.get_minimum_size().y)
		sell_button.size = Vector2(w, h)
		sell_button.position = Vector2(INFO_PAD, y + 4.0)
		y += h + 4.0
	var h := maxf(r.size.y, y + INFO_PAD)
	info_plate.position = Vector2(r.position.x, r.end.y - h)
	info_plate.size = Vector2(r.size.x, h)


## §5: a 2 px amber outline round a selected slot (a modulate would tint the painting); a
## plain button (no art) is tinted as before.
func _mark(b: Button, on: bool) -> void:
	if not b.has_meta("flat"):
		b.modulate = COLOR_SELECTED if on else Color.WHITE
		return
	var sel := _outline(COLOR_SELECTED, SELECT_W) if on else null
	for st: String in ["normal", "pressed", "disabled"]:
		b.add_theme_stylebox_override(st, sel if on else _outline(Color.TRANSPARENT, 0))
	for st: String in ["hover", "hover_pressed"]:
		b.add_theme_stylebox_override(st, sel if on else _outline(COLOR_HOVER, 1))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


# --- input -------------------------------------------------------------------------------

## "Show all": clears the build list's filter.
func show_all() -> void:
	filter = ""
	refresh()


## Selects room `id` (the plate shows it); the filter and place mode end.
func select_room(id: String) -> void:
	selected = id
	filter = ""
	placing = ""
	refresh()


## LT-290 §6: a slot button: in place mode a lit place builds the room there; else a room
## selects it and a "+" filters the list to what fits that place.
func _on_slot_pressed(sid: String) -> void:
	if placing != "":
		if places.has(sid):
			_build_in(placing, sid)
		return
	var st: Dictionary = plan.get(sid, {})
	match st.get("show", ""):
		BaseLayout.ROOM:
			select_room(st["room"])
		BaseLayout.PLUS:
			filter = sid
			selected = ""
			refresh()


## LT-290 §6: a row of the filtered list builds in the filtered place; a row of the full list
## builds at once when one place takes it (sea rooms: the hut), else enters place mode.
func _on_build_pressed(id: String) -> void:
	if filter != "":
		_build_in(id, filter)
		return
	var valid := _places_for(id)
	if valid.size() == 1:
		_build_in(id, valid[0])
	elif valid.size() > 1:
		placing = id
		selected = ""
		refresh()


## Builds room `id` in slot `sid`; on success the room is selected and the filter and place
## mode end; a refusal (the place taken meanwhile) only refreshes.
func _build_in(id: String, sid: String) -> void:
	if ctx.build_room(id, sid) == SimCommand.CommandResult.OK:
		selected = id
		filter = ""
		placing = ""
	refresh()


func _on_sell_pressed() -> void:
	if selected != "":
		ctx.sell_room(selected)
