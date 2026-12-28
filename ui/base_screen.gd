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
## room and dims the rest, one valid place builds at once. On the painting only the Back plate
## (x 0-134); everything else lives in the right column (LT-292 §3 L2, x 872-1200), top to
## bottom: the pinned lighthouse strip (LighthousePanel embedded: beam level + upgrade, lamp oil
## + buy, owner Q1), the fixed-height info card (place mode's prompt with Cancel, the selected
## room with Sell, the filtered place, or the hint), the SELL RELICS row (LT-292 §4.4: three
## buyers of RelicBuyers.ROSTER; one press sells the whole stash and that buyer comes in on the
## painting for ARRIVE_S, nothing waiting for it; grey with no relics, so one buyer a day; the
## buyer leaves when the screen closes), then the BUILD / PEOPLE tabs with "Rooms N of M
## places" over one list rect: the build list (one row per room not built, rooms.json
## order, refused rows greyed with the reason; with a filter a "BUILD in <place>" row with "Show
## all" on top) or People (the crew panel's copy with the beds lines). No block changes height
## with the state or the mouse.
## Esc leaves place mode (or Cancel), then clears the filter, then closes. Every action goes through the UiContext commands; opening and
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
	SimEvent.Type.RELICS_CHANGED: G_ALL,  # LT-292: the buyers row
}
const FONT_SIZE := 14
const SMALL_FONT := 12
const LEFT_W := 872.0  ## the cut-away's width (930 screen px, §5); build list and People right
const HEADER_H := 32.0
## LT-292 §4.3: the Back button's plate, x 0-134 base (143 screen px; the messenger's wing tip
## starts at 167), the only thing over the painting.
const BACK_PLATE_W := 134.0
## LT-292 §3 L2: the right column's fixed blocks (base px from the screen's top), 2 px dividers
## between them: the lighthouse strip, the info card, the buyers row, the tab row, then the list
## to the bottom.
const STRIP_H := 112.0
const CARD_H := 108.0
const BUYERS_H := 62.0  ## LT-292 §3 L2: "SELL RELICS" + note, then the three buyer buttons
const TABS_H := 32.0
const CARD_Y := STRIP_H + 2.0
const BUYERS_Y := CARD_Y + CARD_H + 2.0
const TABS_Y := BUYERS_Y + BUYERS_H + 2.0
const LIST_Y := TABS_Y + TABS_H + 2.0
const TAB_W := 72.0
const FILTER_H := 32.0  ## the "BUILD in <place>" + Show all row at the list top (filter only)
const INFO_PAD := 8.0
const COL_PAD := 8.0  ## the right column's inner margin
const BUTTON_H := 28.0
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
const ARRIVE_S := 0.7  ## LT-292 §4.5: a buyer's arrival, ease-out; nothing waits for it
const NO_RELICS_TEXT := "no relics to sell"
const NO_BUYERS_TEXT := "No buyers come yet."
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
var info_plate: ColorRect  ## LT-292 §4.3: the info card's background (fixed rect)
var info_title: Label
var info_label: Label
var sell_button: Button
var cancel_button: Button  ## LT-292 §4.3: place mode only, Esc's first step
var tab := "build"  ## LT-292 §4.3: the list shown, "build" or "people"
var tab_buttons: Dictionary[String, Button] = {}  ## "build" / "people" -> its tab
var build_scroll: ScrollContainer
var people_scroll: ScrollContainer
var _tab_box: StyleBoxFlat  ## the active tab's box: the button box with an amber border
var build_title: Label
var show_all_button: Button
var build_rows: Dictionary[String, Button] = {}  ## room id -> its build-list row
var people: CrewPanel  ## LT-223 §2: the crew panel's copy, with beds lines
var buyers_note: Label  ## LT-292 §4.4: "7 relics for $96" / "<name> paid $96" / none to sell
var buyer_buttons: Dictionary[String, Button] = {}  ## buyer id -> its button (roster order)
var came := ""  ## LT-292 §4.4: the buyer who bought on this visit, "" none
var paid := 0  ## what `came` paid
var arrive_seconds := ARRIVE_S  ## LT-292 §4.5: the arrival's length; 0 puts the buyer at once
## LT-292 §4.10 (LT-277 hook): buyer id -> whether that buyer comes now; false hides its button.
var buyer_arrived: Callable = func(_id: String) -> bool: return true
var _tween: Tween  ## the running arrival, null when none
var _came_box: StyleBoxFlat  ## the buyer who came: the disabled box with an amber border
var filter := ""  ## "" all, else a slot id: the list shows the rooms that fit it (LT-290)
var selected := ""  ## the room the info card shows, "" none
var placing := ""  ## LT-290 §6 place mode: the room waiting for a place, "" none
var places: PackedStringArray = []  ## place mode: the slots that take `placing` now
var at_people := false  ## opened by the crew button (the People tab is the entry)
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
	_make_buyers()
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


## LT-292 §4.3: the Back plate on the painting; the lighthouse strip pinned at the top of the
## right column (embedded: its compact one-line layout, no Cancel).
func _make_header() -> void:
	_rect("HeaderPlate", Rect2(0, 0, BACK_PLATE_W, HEADER_H), COLOR_PLATE)
	_button("BackButton", Rect2(8, 2, BACK_PLATE_W - 14, BUTTON_H), close, "< Back to map")
	_rect("Divider", Rect2(LEFT_W, 0, 2, size.y), UiStyle.COLOR_BORDER)
	lighthouse = LighthousePanel.new()
	lighthouse.name = "Lighthouse"
	lighthouse.ctx = ctx
	lighthouse.embedded = true
	lighthouse.position = Vector2(LEFT_W + COL_PAD, 4)
	lighthouse.custom_minimum_size = Vector2(_col_w(), 0)
	lighthouse.size = Vector2(_col_w(), 0)
	add_child(lighthouse)
	lighthouse.visible = true
	_rect("StripDivider", Rect2(LEFT_W, STRIP_H, size.x - LEFT_W, 2), UiStyle.COLOR_BORDER)


## The inner width of the right column (312 base px).
func _col_w() -> float:
	return size.x - LEFT_W - 2 * COL_PAD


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


## LT-292 §4.3: the info card under the strip: a title, a wrapping text and Sell or Cancel
## anchored to its bottom, laid out by _layout_info (its rect never changes).
func _make_info() -> void:
	info_plate = _rect("InfoPlate", Rect2(LEFT_W + 2, CARD_Y, size.x - LEFT_W - 2, CARD_H),
		UiStyle.COLOR_BG)
	var w := info_plate.size.x - 2 * INFO_PAD
	info_title = _label("InfoTitle", Vector2(INFO_PAD, 4), w, COLOR_TITLE, info_plate)
	info_title.add_theme_font_size_override("font_size", SMALL_FONT + 1)
	info_title.max_lines_visible = 2
	info_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_label = _label("InfoLabel", Vector2(INFO_PAD, 0), w, Color.WHITE, info_plate)
	info_label.add_theme_font_size_override("font_size", SMALL_FONT)
	info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sell_button = _card_button("SellButton", _on_sell_pressed)
	cancel_button = _card_button("CancelButton", _on_cancel_pressed, "Cancel")
	_rect("CardDivider", Rect2(LEFT_W, BUYERS_Y - 2, size.x - LEFT_W, 2), UiStyle.COLOR_BORDER)


## LT-292 §3 L2, §4.4: the SELL RELICS row under the card: the title, the note right, then one
## button per buyer side by side (the short name; the full name and its line as the tooltip).
func _make_buyers() -> void:
	var x := LEFT_W + COL_PAD
	var title := _label("BuyersTitle", Vector2(x, BUYERS_Y + 6), 110, COLOR_TITLE)
	title.text = "SELL RELICS"
	title.add_theme_font_size_override("font_size", SMALL_FONT + 1)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	buyers_note = _label("BuyersNote", Vector2(x + 110, BUYERS_Y + 6), _col_w() - 110,
		SidePanel.COLOR_INFO)
	buyers_note.add_theme_font_size_override("font_size", SMALL_FONT + 1)
	buyers_note.autowrap_mode = TextServer.AUTOWRAP_OFF
	buyers_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	buyers_note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	buyers_note.clip_text = true
	_came_box = (theme.get_stylebox("disabled", "Button") as StyleBoxFlat).duplicate()
	_came_box.border_color = COLOR_SELECTED
	_came_box.set_border_width_all(2)
	var gap := 6.0
	var n := RelicBuyers.ROSTER.size()
	var bw := floorf((_col_w() - gap * (n - 1)) / n)
	var bx := x
	for b: Dictionary in RelicBuyers.ROSTER:
		var id: String = b["id"]
		var btn := _button("Buyer_" + id, Rect2(bx, BUYERS_Y + 28, bw, BUTTON_H),
			_on_buyer_pressed.bind(id), b["short"])
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.autowrap_mode = TextServer.AUTOWRAP_OFF
		btn.clip_text = true
		btn.add_theme_font_size_override("font_size", SMALL_FONT + 1)
		btn.tooltip_text = "%s. %s" % [b["name"], b["line"]]
		buyer_buttons[id] = btn
		bx += bw + gap
	_rect("BuyersDivider", Rect2(LEFT_W, TABS_Y - 2, size.x - LEFT_W, 2), UiStyle.COLOR_BORDER)


## A card button: one line per text line, never wrapped (a long reason ends in "...", the
## full text is the tooltip).
func _card_button(node_name: String, on_pressed: Callable, text := "") -> Button:
	var b := SidePanel.make_button(node_name, on_pressed, text)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.clip_text = true
	b.add_theme_font_size_override("font_size", SMALL_FONT)
	b.visible = false
	info_plate.add_child(b)
	return b


## LT-292 §4.3: the tab row (BUILD, PEOPLE, "Rooms N of M places" right), then the build list on
## the list rect, a filter row on its top shown only with a filter.
func _make_build_list() -> void:
	_tab_box = (theme.get_stylebox("normal", "Button") as StyleBoxFlat).duplicate()
	_tab_box.border_color = COLOR_SELECTED
	var x := LEFT_W + COL_PAD
	var tx := x
	for t: String in ["build", "people"]:
		var b := _button("Tab_" + t, Rect2(tx, TABS_Y + 2, TAB_W, BUTTON_H),
			_on_tab_pressed.bind(t), t.to_upper())
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		tab_buttons[t] = b
		tx += TAB_W + 6
	floors_label = _label("FloorsLabel", Vector2(tx, TABS_Y + 7), size.x - COL_PAD - tx,
		SidePanel.COLOR_INFO)
	floors_label.add_theme_font_size_override("font_size", SMALL_FONT + 1)
	floors_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	floors_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	floors_label.clip_text = true
	build_title = _label("BuildTitle", Vector2(x + 4, LIST_Y + 6), _col_w() - 104, COLOR_TITLE)
	build_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	build_title.clip_text = true
	show_all_button = _button("ShowAllButton", Rect2(size.x - COL_PAD - 92, LIST_Y + 2, 92,
		BUTTON_H), show_all, "Show all")
	build_scroll = _scroll("BuildScroll")
	var list := VBoxContainer.new()
	list.name = "BuildList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_scroll.add_child(list)
	for id: String in ctx.config.rooms.rooms:
		if ctx.config.rooms.rooms[id].is_built_in():
			continue
		var b := SidePanel.make_button("Build_" + id, _on_build_pressed.bind(id))
		b.add_theme_font_size_override("font_size", SMALL_FONT + 1)
		list.add_child(b)
		build_rows[id] = b


## A list scroll on the list rect (the active tab's; _refresh_tabs shows one).
func _scroll(node_name: String) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = node_name
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.position = Vector2(LEFT_W + COL_PAD, LIST_Y)
	scroll.size = Vector2(_col_w(), size.y - LIST_Y - 4)
	add_child(scroll)
	return scroll


## LT-292 §4.3: People on the list rect (the tab names it).
func _make_people() -> void:
	people_scroll = _scroll("PeopleScroll")
	people = CrewPanel.new()
	people.name = "People"
	people.ctx = ctx
	people.in_base = true
	people.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	people_scroll.add_child(people)
	people.visible = true
	people.title_label.visible = false  # the tab names the list


# --- open, close, events -----------------------------------------------------------------

## §1: shows the screen (the Game checks day, rooms on and no outcome), filter, selection and
## place mode cleared, every field synced; the Build tab, or People when the crew button opened
## it (LT-292 §4.3).
func open(p_at_people := false) -> void:
	at_people = p_at_people
	tab = "people" if at_people else "build"
	filter = ""
	selected = ""
	placing = ""
	_dismiss_buyer()
	visible = true
	refresh()


## Back, B, dusk and the outcome: place mode ends with the screen and the buyer leaves
## (LT-292 §4.6; the sale already happened).
func close() -> void:
	placing = ""
	_dismiss_buyer()
	visible = false


func _exit_tree() -> void:
	_dismiss_buyer()


## LT-292 §4.6: the arrival stops and no buyer shows (no departure motion).
func _dismiss_buyer() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	came = ""
	paid = 0
	if view != null:
		view.clear_buyers()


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
	plan = BaseLayout.plan(ctx.config, built, ctx.snapshot.slots_open)
	_settle(built)
	var groups := _closed_groups()
	view.set_plan(_shown_plan(), _people_on(built), groups)
	_refresh_slots()
	_refresh_overflow()
	_refresh_captions(groups)
	_refresh_build_list(built)
	_refresh_info(built)
	_refresh_buyers()
	_refresh_tabs()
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
	# LT-292 §4.3: the filter row only with a filter; the rows start below it then
	var top := LIST_Y + (FILTER_H if filter != "" else 0.0)
	build_scroll.position.y = top
	build_scroll.size.y = size.y - top - 4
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


## LT-290 §6, LT-292 §4.3: the info card shows place mode's prompt (with Cancel), else the
## selected room (effect, Built in / Built today / Permanent, Sell), else the filtered place,
## else the hint and the open places.
func _refresh_info(built: Dictionary) -> void:
	sell_button.visible = false
	cancel_button.visible = placing != ""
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
		info_label.text = "Empty place. Pick a room below, or Esc to cancel.\n%s" \
			% _places_text()
	else:
		info_title.text = ""
		info_label.text = HINT_TEXT + "\n" + _places_text()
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
	sell_button.tooltip_text = ""
	if sell_button.disabled:
		# LT-292 §4.3: the reason on one line (cut with "..."), the whole of it as the tooltip
		var reason := RoomText.sell_refusal(r, ctx.reader.room_users(selected))
		sell_button.text += "\n" + reason
		sell_button.tooltip_text = reason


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


## LT-292 §4.3: the card keeps its rect; the title (two lines at most) and the text go from the
## top, Sell or Cancel sits on the card's bottom, and the text shows only the lines that fit
## above it (the last one cut with "...").
func _layout_info() -> void:
	var w := info_plate.size.x - 2 * INFO_PAD
	var bottom := CARD_H - 4.0
	for b: Button in [sell_button, cancel_button]:
		if not b.visible:
			continue
		b.custom_minimum_size = Vector2(w, 0)
		b.size = Vector2(w, 0)
		var h := maxf(BUTTON_H, b.get_minimum_size().y)
		b.size = Vector2(w, h)
		b.position = Vector2(INFO_PAD, CARD_H - 4.0 - h)
		bottom = b.position.y - 2.0
	var y := 4.0
	info_title.visible = info_title.text != ""
	info_label.max_lines_visible = -1
	for l: Label in [info_title, info_label]:
		if not l.visible:
			continue
		l.size = Vector2(w, 0)
		if l == info_label:
			var step := l.get_line_height() + l.get_theme_constant("line_spacing")
			l.max_lines_visible = maxi(1, floori((bottom - y + l.get_theme_constant(
				"line_spacing")) / step))
		l.size = Vector2(w, l.get_minimum_size().y)
		l.position = Vector2(INFO_PAD, y)
		y += l.size.y + 2.0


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


## Selects room `id` (the info card shows it); the filter and place mode end.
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
			tab = "build"  # LT-292 §4.3: the filtered list is the Build tab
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


## LT-292 §4.4, §4.10: the note (the stash's worth, who paid, or nothing to sell), each button
## enabled iff the sim would sell now, hidden when the LT-277 hook says that buyer has not come,
## the buyer who came outlined in amber.
func _refresh_buyers() -> void:
	var can := ctx.reader.can_sell_relics() == SimCommand.CommandResult.OK
	var any := false
	for id: String in buyer_buttons:
		var b := buyer_buttons[id]
		b.visible = buyer_arrived.call(id)
		any = any or b.visible
		b.disabled = not can
		if id == came:
			b.add_theme_stylebox_override("disabled", _came_box)
			b.add_theme_color_override("font_disabled_color", Color.WHITE)
		else:
			b.remove_theme_stylebox_override("disabled")
			b.remove_theme_color_override("font_disabled_color")
	var amber := false
	if not any:
		buyers_note.text = NO_BUYERS_TEXT
	else:
		if came != "" and not can:
			buyers_note.text = "%s paid %s" % [RelicBuyers.of(came)["name"], TowerText.money(paid)]
			amber = true
		elif can:
			var n := 0
			for k: String in ctx.snapshot.relics:
				n += int(ctx.snapshot.relics[k])
			buyers_note.text = "%d relic%s for %s" % [n, "" if n == 1 else "s",
				TowerText.money(ctx.reader.relics_value())]
		else:
			buyers_note.text = NO_RELICS_TEXT
	buyers_note.add_theme_color_override("font_color",
		COLOR_SELECTED if amber else SidePanel.COLOR_INFO)


## LT-292 §4.4: one press sells the whole stash at today's prices; on a sale buyer `id` comes in
## (the sale is done first: gold and stash update at once, the motion only shows it). A refusal
## (night, nothing to sell, the outcome) only refreshes.
func _on_buyer_pressed(id: String) -> void:
	var value := ctx.reader.relics_value()
	if ctx.sell_relics() != SimCommand.CommandResult.OK:
		refresh()
		return
	came = id
	paid = value
	_arrive(id)
	refresh()


## LT-292 §4.5: buyer `id` comes in over arrive_seconds (ease-out; 0: at once). The tween runs
## while the game is paused, as the screen does; close() and _exit_tree() kill it.
func _arrive(id: String) -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	if arrive_seconds <= 0.0:
		view.set_buyer(id, 1.0)
		return
	view.set_buyer(id, 0.0)
	_tween = create_tween()
	_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_method(func(p: float) -> void: view.set_buyer(id, p), 0.0, 1.0,
		arrive_seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.finished.connect(func() -> void: _tween = null)


func _on_sell_pressed() -> void:
	if selected != "":
		ctx.sell_room(selected)


## LT-292 §4.3: Cancel in the card: Esc's first step (place mode ends; filter and screen stay).
func _on_cancel_pressed() -> void:
	placing = ""
	refresh()


## LT-292 §4.3: a tab shows its list; nothing else changes.
func _on_tab_pressed(t: String) -> void:
	tab = t
	_refresh_tabs()


## LT-292 §4.3: the active tab's list and filter row shown, the active tab marked.
func _refresh_tabs() -> void:
	var on_build := tab == "build"
	build_scroll.visible = on_build
	people_scroll.visible = not on_build
	build_title.visible = on_build and filter != ""
	show_all_button.visible = on_build and filter != ""
	for t: String in tab_buttons:
		var b := tab_buttons[t]
		var on := t == tab
		for st: String in ["normal", "hover", "pressed", "hover_pressed"]:
			if on:
				b.add_theme_stylebox_override(st, _tab_box)
			else:
				b.remove_theme_stylebox_override(st)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color",
				"font_hover_pressed_color"]:
			b.add_theme_color_override(c, COLOR_SELECTED if on else UiStyle.COLOR_TEXT_DISABLED)
