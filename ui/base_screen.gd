class_name BaseScreen
extends Control
## LT-223 (LT-211 §7), LT-226 (docs/design/LT-226-cutaway-art.md §4-§6): the base screen, a
## full-width view over the board below the HUD bar, built only with rooms on. Left (x 0-872
## base), the painted cut-away (CutawayView, the BaseArt kit) of a BaseLayout plan: Keeper's
## quarters on the tower's ground floor, floor rooms in tower floors 2-6 (a `pin: top` room on
## the highest open floor, LT-256), "+" per free floor, padlock and "locked: beam L<n>" above
## floor_slots(); land and "any" annexes in the two houses in build order, the first sea annex
## in the water hut and a second one on the cliff spot (owner Q4 a); one "+" per annex kind;
## unused house rooms boarded (Q5 a). Flat buttons on the slots keep today's node names and
## texts; captions are labels on dark bands; a floor's effect is its tooltip and the info strip
## (Q6 a). On plates over the painting: the header (Back, BASE, floors), the lighthouse strip
## (beam level + upgrade, lamp oil + buy: the lighthouse panel's copy, owner Q1); at the bottom
## the info strip of the selected room with Sell. Right, the build list (one row per room not
## built, rooms.json order, refused rows greyed with the reason; "+" filters it, "Show all"
## clears it) over People (the crew panel's copy with the beds lines). Every action goes
## through the UiContext commands; opening and closing are view actions (Game.open_base /
## close_base). LT-78: one field group, rebuilt on flush when an event marked it; a hidden
## screen drops the marks (open syncs it). The art loads once per process (BaseArt.shared(),
## §3.5); a broken art file leaves plain buttons in a fallback grid, so the screen still works.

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
const HEADER_PLATE_W := 319.0  ## §5: the header plate, x 0-340 screen px
const FLOORS_X := 192.0  ## §5: FloorsLabel at x 205 screen px
const INFO_H := 60.0  ## the selected room's strip at the bottom of the cut-away
const BUILD_H := 360.0  ## the build list's height (People below it)
const STRIP_W := 300.0  ## the lighthouse strip, top left of the cut-away
const PLATE_PAD := 4.0  ## the lighthouse plate's margin round the strip
const CAPTION_FONT := 12  ## §5: captions, 12 base px
const COLOR_CAPTION_BG := Color8(12, 20, 22)  ## §5: the kit's caption band colour
const COLOR_CAPTION := Color(0.92, 0.93, 0.9)
const COLOR_PLATE := Color(0.08, 0.08, 0.1, 0.94)
const COLOR_SELECTED := Color(1.0, 0.78, 0.3)  ## §5: the amber outline round the selected slot
const COLOR_HOVER := Color(1.0, 0.9, 0.7, 0.45)
const SELECT_W := 2  ## the outline's width
## A broken art file (no slot geometry): plain buttons on this grid instead (BaseArt §7).
const FALLBACK_TOWER := Rect2(330, 470, 200, 48)  ## the ground row; floors stack upwards
const FALLBACK_ANNEX := Vector2(96, 44)
## §3.4: rooms beyond the painted slots (a modded rooms.json) get plain buttons in a column on
## the sky right of the tower (free with or without the art): the first here, the rest below.
const OVERFLOW := Rect2(652, 56, 200, 26)
const COLOR_LOCKED := Color(0.55, 0.55, 0.6)
const COLOR_TITLE := Color(0.85, 0.8, 0.6)
const HINT_TEXT := "Click a room to see it, a \"+\" to list what can go there."
const FILTER_FLOOR := RoomsConfig.SLOT_FLOOR

var ctx: UiContext  ## set by the Game before the screen enters the tree
var floors_label: Label
var lighthouse: LighthousePanel  ## owner Q1: beam upgrade and lamp oil live here
var art: BaseArt  ## BaseArt.shared() on the first open (tests may set another before it)
var view: CutawayView
var plan: Dictionary = {}  ## BaseLayout.plan() of the last rebuild: slot id -> state
var tower_rect: Rect2  ## the tower picture's rect (base px, this control's frame)
var captions: Dictionary[String, Label] = {}  ## slot id -> its caption
var floor_buttons: Array[Button] = []  ## index k-1 -> floor row k (bottom-up)
var floor_notes: Array[Label] = []
var floor_ids: PackedStringArray = []  ## index k-1 -> the room on row k, "" for "+" / locked
var ground_button: Button
var ground_note: Label
var annexes: Control  ## rebuilt on each refresh: one button per built annex, "+" per kind
var info_label: Label
var sell_button: Button
var build_title: Label
var show_all_button: Button
var build_rows: Dictionary[String, Button] = {}  ## room id -> its build-list row
var people: CrewPanel  ## LT-223 §2: the crew panel's copy, with beds lines
var filter := ""  ## "" all, FILTER_FLOOR, or an annex side (land / sea)
var selected := ""  ## the room whose info strip shows, "" none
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
	_make_header()
	_make_tower()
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


func _label(node_name: String, pos: Vector2, w: float, color := Color.WHITE) -> Label:
	var l := SidePanel.make_label(node_name, color)
	l.position = pos
	l.size = Vector2(w, 0)
	l.custom_minimum_size = Vector2(w, 0)
	add_child(l)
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


## The tower's flat buttons and notes, the annex container and one caption per slot; placed on
## the art's slots on the first open (_apply_art), when the art is loaded.
func _make_tower() -> void:
	var n := RoomText.max_floors(ctx.config)
	for line in BaseLayout.overflow(ctx.config):
		var key := "%d|%s" % [ctx.config.get_instance_id(), line]
		if not _reported.has(key):
			_reported[key] = true
			push_error("BaseScreen: rooms.json has %s; the extra rooms get plain buttons" % line)
	ground_button = _button("GroundRow", Rect2(), _on_ground_pressed)
	ground_note = _label("GroundNote", Vector2.ZERO, 0, SidePanel.COLOR_INFO)
	ground_note.visible = false  # never locked: the effect is the tooltip and the info strip
	for k in range(1, n + 1):
		var b := _button("Floor%d" % k, Rect2(), _on_floor_pressed.bind(k))
		floor_buttons.append(b)
		floor_notes.append(_label("FloorNote%d" % k, Vector2.ZERO, 0, SidePanel.COLOR_INFO))
		floor_ids.append("")
	for b: Button in [ground_button] + floor_buttons:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	annexes = Control.new()
	annexes.name = "Annexes"
	annexes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(annexes)
	var holder := Control.new()
	holder.name = "Captions"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	for sid: String in BaseLayout.TOWER + BaseLayout.HOUSES + BaseLayout.SEA:
		var l := Label.new()
		l.name = "Caption_" + sid
		_caption_style(l)
		l.visible = false
		holder.add_child(l)
		captions[sid] = l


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


## The art on the first open (§3.5): BaseArt.shared() unless a test set one; the tower
## buttons and notes go on their slots.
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
	var tower_buttons: Array[Button] = [ground_button]
	tower_buttons.append_array(floor_buttons)
	for i in tower_buttons.size():
		var b := tower_buttons[i]
		if i >= BaseLayout.TOWER.size():
			continue  # a modded config's extra floor: a plain overflow button (_refresh_annexes)
		var sid := BaseLayout.TOWER[i]
		_place(b, _slot_rect(sid))
		_flatten(b)
		if i > 0:
			var note := floor_notes[i - 1]
			_caption_style(note)
			note.add_theme_color_override("font_color", COLOR_LOCKED)
	for i in floor_notes.size():
		if i + 1 >= BaseLayout.TOWER.size():
			floor_notes[i].visible = false


## Slot `sid`'s rect in base px (this control's frame); the fallback grid without the art.
func _slot_rect(sid: String) -> Rect2:
	if art.ok() and not art.slot(sid).is_empty():
		return art.slot_rect_base(sid, _base_w, _top)
	var i := BaseLayout.TOWER.find(sid)
	if i >= 0:
		return Rect2(FALLBACK_TOWER.position - Vector2(0, i * FALLBACK_TOWER.size.y),
			FALLBACK_TOWER.size - Vector2(0, 4))
	var bottom := size.y - INFO_H - FALLBACK_ANNEX.y - 8
	i = BaseLayout.HOUSES.find(sid)
	if i >= 0:
		return Rect2(Vector2(8 + (i % 3) * (FALLBACK_ANNEX.x + 6),
			bottom - (i / 3) * (FALLBACK_ANNEX.y + 6)), FALLBACK_ANNEX)
	i = BaseLayout.SEA.find(sid)
	return Rect2(Vector2(560 + maxi(i, 0) * (FALLBACK_ANNEX.x + 6), bottom), FALLBACK_ANNEX)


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


func _make_info() -> void:
	var y := size.y - INFO_H
	_rect("InfoStrip", Rect2(0, y, LEFT_W, INFO_H), UiStyle.COLOR_BUTTON_PRESSED)
	info_label = _label("InfoLabel", Vector2(12, y + 6), LEFT_W - 320)
	sell_button = _button("SellButton", Rect2(LEFT_W - 300, y + 10, 288, INFO_H - 20),
		_on_sell_pressed)


func _make_build_list() -> void:
	_rect("Divider", Rect2(LEFT_W, 0, 2, size.y), UiStyle.COLOR_BORDER)
	build_title = _label("BuildTitle", Vector2(LEFT_W + 12, 6), 200, COLOR_TITLE)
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
		if ctx.config.rooms.rooms[id].slot == RoomsConfig.SLOT_BUILT_IN:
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

## §1: shows the screen (the Game checks day, rooms on and no outcome), filter and
## selection cleared, every field synced.
func open(p_at_people := false) -> void:
	at_people = p_at_people
	filter = ""
	selected = ""
	visible = true
	refresh()


func close() -> void:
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


## §1: Esc closes the screen (before the side panel's Esc, which has no view open then).
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func _rebuild(mask: int) -> void:
	if not visible or not (mask & G_ALL):
		return
	refresh_count += 1
	_apply_art()
	var built := ctx.snapshot.rooms
	if selected != "" and not built.has(selected):
		selected = ""
	floors_label.text = "Floors %d of %d used" % [ctx.reader.floors_used(),
		ctx.reader.floor_slots()]
	plan = BaseLayout.plan(ctx.config, built, ctx.reader.floor_slots(), _side_has_room)
	view.set_plan(plan, _people_on(built))
	_refresh_floors(built)
	_refresh_annexes()
	_refresh_captions()
	_refresh_build_list(built)
	_refresh_info(built)
	lighthouse.refresh()
	people.refresh()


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

func _refresh_floors(built: Dictionary) -> void:
	var rooms := ctx.config.rooms.rooms
	var slots := ctx.reader.floor_slots()
	var rows := BaseLayout.floor_rows(ctx.config, built, slots)
	var ground_ids := BaseLayout.built_ins(ctx.config, built)
	var ground := "" if ground_ids.is_empty() else ground_ids[0]
	ground_button.text = _names(ground_ids)
	ground_button.set_meta("room", ground)
	ground_note.text = "" if ground == "" else RoomText.effect(ctx.config, rooms[ground])
	ground_button.tooltip_text = ground_note.text
	_mark(ground_button, ground != "" and ground == selected)
	for i in floor_buttons.size():
		var k := i + 1
		var b := floor_buttons[i]
		var note := floor_notes[i]
		floor_ids[i] = ""
		b.disabled = false
		if i < rows.size() and rows[i] != "":
			var id := rows[i]
			floor_ids[i] = id
			b.text = rooms[id].name
			note.text = RoomText.effect(ctx.config, rooms[id])
		elif k <= slots:
			b.text = "+"
			note.text = "empty floor"
		else:
			b.text = "[%d]" % k
			b.disabled = true
			var at := RoomText.floor_opens_at(ctx.config, k)
			note.text = "locked: beam L%d" % at if at > 0 else "locked"
		note.add_theme_color_override("font_color",
			COLOR_LOCKED if b.disabled else SidePanel.COLOR_INFO)
		b.tooltip_text = note.text if floor_ids[i] != "" or b.disabled else ""
		# Q6 a: the locked level stays as the caption under the padlock; effects are tooltips
		note.visible = b.disabled and k < BaseLayout.TOWER.size() and art.ok()
		if note.visible:
			_place_caption(note, BaseLayout.TOWER[k])
		_mark(b, floor_ids[i] != "" and floor_ids[i] == selected)
		if k >= BaseLayout.TOWER.size():
			b.visible = floor_ids[i] != ""  # no painted slot: shown only to select its room


## The names of `ids` joined as the ground row shows them.
func _names(ids: PackedStringArray) -> String:
	var names: PackedStringArray = []
	for id in ids:
		names.append(ctx.config.rooms.rooms[id].name)
	return " · ".join(names)


## §4.1: from the plan, a flat Annex_<id> button (full name) on each house / sea slot with a
## room and AnnexPlus_land / AnnexPlus_sea on the next slot of its kind; no button on free,
## closed or hidden slots. §3.4: a built annex the plan has no slot for (a modded config) and
## a built floor room above the painted floors get plain buttons in the OVERFLOW column.
func _refresh_annexes() -> void:
	for c in annexes.get_children():
		annexes.remove_child(c)
		c.queue_free()
	for sid: String in BaseLayout.HOUSES + BaseLayout.SEA:
		var st: Dictionary = plan[sid]
		if st["show"] == BaseLayout.ROOM:
			_room_annex_button(ctx.config.rooms.rooms[st["room"]], _slot_rect(sid), true)
		elif st["show"] == BaseLayout.PLUS:
			_annex_button("AnnexPlus_" + st["filter"], _slot_rect(sid), "+",
				_on_plus_pressed.bind(st["filter"]))
	var row := 0
	for i in range(BaseLayout.TOWER.size() - 1, floor_buttons.size()):
		if floor_buttons[i].visible:
			_place(floor_buttons[i], _overflow_rect(row))
			row += 1
	for id: String in ctx.snapshot.rooms:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms.get(id)
		if room != null and room.slot == RoomsConfig.SLOT_ANNEX \
				and BaseLayout.slot_of(plan, id) == "":
			_room_annex_button(room, _overflow_rect(row), false)
			row += 1


## Row `row` of the OVERFLOW column.
func _overflow_rect(row: int) -> Rect2:
	return Rect2(OVERFLOW.position + Vector2(0, row * (OVERFLOW.size.y + 4)), OVERFLOW.size)


## The Annex_<id> button of built annex `room` at `r` (flat on a painted slot when `flat`).
func _room_annex_button(room: RoomsConfig.Room, r: Rect2, flat: bool) -> void:
	var b := _annex_button("Annex_" + room.id, r, room.name, _on_annex_pressed.bind(room.id),
		flat)
	var effect := RoomText.effect(ctx.config, room)
	b.tooltip_text = room.name if effect == "" else "%s: %s" % [room.name, effect]
	_mark(b, room.id == selected)


func _annex_button(node_name: String, r: Rect2, text: String, on_pressed: Callable,
		flat := true) -> Button:
	var b := SidePanel.make_button(node_name, on_pressed, text)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.clip_text = true
	b.add_theme_font_size_override("font_size", SMALL_FONT)
	_place(b, r)
	annexes.add_child(b)
	if flat:
		_flatten(b)
	return b


## §5: a caption on each slot with a room (the ground floor: every built-in name).
func _refresh_captions() -> void:
	for sid: String in captions:
		var l := captions[sid]
		var st: Dictionary = plan.get(sid, {})
		l.visible = art.ok() and not st.is_empty() and st["show"] == BaseLayout.ROOM
		if not l.visible:
			continue
		l.text = _names(st["rooms"]) if sid == BaseLayout.TOWER[0] \
			else ctx.config.rooms.rooms[st["room"]].name
		_place_caption(l, sid)


## Whether an unbuilt annex room for the `side` slots has a free cell now: "land" = land and
## "any" rooms (the houses), "sea" = sea rooms only (the hut, §4.1).
func _side_has_room(side: String) -> bool:
	var rooms := ctx.config.rooms.rooms
	for id: String in rooms:
		var room: RoomsConfig.Room = rooms[id]
		if room.slot != RoomsConfig.SLOT_ANNEX or ctx.snapshot.rooms.has(id):
			continue
		if not _for_side(room, side):
			continue
		var cell: Variant = ctx.reader.room_slot(id)
		if cell is Vector2i and cell != UiContext.NO_CELL:
			return true
	return false


func _matches_filter(room: RoomsConfig.Room) -> bool:
	if filter == "":
		return true
	if filter == FILTER_FLOOR:
		return room.slot == RoomsConfig.SLOT_FLOOR
	return room.slot == RoomsConfig.SLOT_ANNEX and _for_side(room, filter)


## §4.1: the houses take land and "any" rooms, the sea slots sea rooms only.
static func _for_side(room: RoomsConfig.Room, side: String) -> bool:
	if side == RoomsConfig.SIDE_SEA:
		return room.side == RoomsConfig.SIDE_SEA
	return room.side == side or room.side == RoomsConfig.SIDE_ANY


func _refresh_build_list(built: Dictionary) -> void:
	var level := ctx.snapshot.lighthouse_level
	build_title.text = "BUILD" if filter == "" else "BUILD: " + (
		"floor" if filter == FILTER_FLOOR else filter + " rock")
	show_all_button.visible = filter != ""
	for id: String in build_rows:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms[id]
		var b := build_rows[id]
		b.visible = not built.has(id) and _matches_filter(room)
		if not b.visible:
			continue
		var r := ctx.reader.can_build_room(id)
		b.disabled = r != SimCommand.CommandResult.OK
		var head := "%s  %s  %s" % [room.name, TowerText.money(room.cost),
			RoomText.slot_tag(room)]
		var line := RoomText.effect(ctx.config, room)
		if b.disabled:
			line = RoomText.build_refusal(ctx.config, room, r, built, level)
		elif ctx.reader.would_drive_mad_room(id):
			line += TowerText.MADNESS_WARNING
		b.text = head + "\n   " + line


func _refresh_info(built: Dictionary) -> void:
	if selected == "":
		info_label.text = HINT_TEXT
		sell_button.visible = false
		return
	var room: RoomsConfig.Room = ctx.config.rooms.rooms[selected]
	var built_in := room.slot == RoomsConfig.SLOT_BUILT_IN
	var today := ctx.reader.rooms_today().has(selected)
	var effect := RoomText.effect(ctx.config, room)
	info_label.text = "%s: %s. %s" % [room.name, effect if effect != "" else "no effect",
		"Built in" if built_in else ("Built today" if today else "Permanent")]
	sell_button.visible = not built_in and built.has(selected)
	if not sell_button.visible:
		return
	var r := ctx.reader.can_sell_room(selected)
	sell_button.disabled = r != SimCommand.CommandResult.OK
	# Same rule as RoomSystem.sell_room: roundi(cost x economy.same_day_refund_ratio).
	var refund := roundi(room.cost * ctx.config.economy.same_day_refund_ratio)
	sell_button.text = "Sell (+%s)" % TowerText.money(refund)
	if sell_button.disabled:
		sell_button.text += "\n" + RoomText.sell_refusal(r, ctx.reader.room_users(selected))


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


func select_room(id: String) -> void:
	selected = id
	refresh()


func _on_floor_pressed(k: int) -> void:
	var id := floor_ids[k - 1]
	if id != "":
		select_room(id)
	else:
		filter = FILTER_FLOOR
		selected = ""
		refresh()


func _on_ground_pressed() -> void:
	var id: String = ground_button.get_meta("room", "")
	if id != "":
		select_room(id)


func _on_annex_pressed(id: String) -> void:
	select_room(id)


func _on_plus_pressed(side: String) -> void:
	filter = side
	selected = ""
	refresh()


func _on_build_pressed(id: String) -> void:
	if ctx.build_room(id) == SimCommand.CommandResult.OK:
		selected = id
		filter = ""
		refresh()


func _on_sell_pressed() -> void:
	if selected != "":
		ctx.sell_room(selected)
