class_name BaseScreen
extends Control
## LT-223 (LT-211 §7): the base screen, a full-width grey-box view over the board below the
## HUD bar, built only with rooms on. Left, the cut-away: the lighthouse strip (beam level +
## upgrade, lamp oil + buy: the lighthouse panel's copy, owner Q1), the tower's floor rows
## bottom-up (built-in rooms on the ground row; built floor rooms, a room with `pin: top` on the
## highest unlocked row (LT-256), the rest from row 1 up; "+" per free floor; rows
## above floor_slots() locked "locked: beam L<n>"), the annexes on the rock strip (land left,
## sea right, "+" while a cell is free) and the info strip of the selected room with Sell.
## Right, the build list (one row per room not built, rooms.json order, refused rows greyed
## with the reason; "+" filters it, "Show all" clears it) over People (the crew panel's copy
## with the beds lines). Every action goes through the UiContext commands; opening and
## closing are view actions (Game.open_base / close_base). LT-78: one field group, rebuilt
## on flush when an event marked it; a hidden screen drops the marks (open syncs it).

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
const LEFT_W := 860.0  ## the cut-away's width; the build list and People sit right of it
const HEADER_H := 32.0
const INFO_H := 60.0  ## the selected room's strip at the bottom of the cut-away
const BUILD_H := 360.0  ## the build list's height (People below it)
const TOWER_X := 330.0
const TOWER_W := 200.0
const ROW_H := 56.0  ## a floor row, at most (shrinks when the config has many floors)
const LAMP_H := 36.0
const ANNEX_SIZE := Vector2(64, 44)
const GAP := 6.0
const STRIP_W := 300.0  ## the lighthouse strip, top left of the cut-away
const COLOR_WALL := Color(0.22, 0.21, 0.2)
const COLOR_ROCK := Color(0.3, 0.27, 0.23)
const COLOR_SEA := Color(0.12, 0.2, 0.3)
const COLOR_LAMP := Color(0.85, 0.75, 0.35)
const COLOR_SELECTED := Color(1.0, 0.9, 0.55)
const COLOR_LOCKED := Color(0.55, 0.55, 0.6)
const COLOR_TITLE := Color(0.85, 0.8, 0.6)
const HINT_TEXT := "Click a room to see it, a \"+\" to list what can go there."
const FILTER_FLOOR := RoomsConfig.SLOT_FLOOR

var ctx: UiContext  ## set by the Game before the screen enters the tree
var floors_label: Label
var lighthouse: LighthousePanel  ## owner Q1: beam upgrade and lamp oil live here
var floor_buttons: Array[Button] = []  ## index k-1 -> floor row k (bottom-up)
var floor_notes: Array[Label] = []
var floor_ids: PackedStringArray = []  ## index k-1 -> the room on row k, "" for "+" / locked
var ground_button: Button
var ground_note: Label
var annexes: Control  ## rebuilt on each refresh: one box per built annex, "+" per free side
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
var _row_h := ROW_H
var _ground_y := 0.0  ## the ground row's top


func _ready() -> void:
	visible = false
	var top := ScreenFrame.HUD_H
	var base := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	position = Vector2(0, top)
	size = Vector2(base.x, base.y - top)
	mouse_filter = Control.MOUSE_FILTER_STOP  # §1: clicks never reach the board
	theme = UiStyle.theme(FONT_SIZE)
	_rect("Background", Rect2(Vector2.ZERO, size), UiStyle.COLOR_BG)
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
	_button("BackButton", Rect2(8, 2, 120, 28), close, "< Back to map")
	var title := _label("Title", Vector2(144, 6), 80, COLOR_TITLE)
	title.text = "BASE"
	floors_label = _label("FloorsLabel", Vector2(224, 6), 300, SidePanel.COLOR_INFO)
	lighthouse = LighthousePanel.new()
	lighthouse.name = "Lighthouse"
	lighthouse.ctx = ctx
	lighthouse.embedded = true
	lighthouse.position = Vector2(12, HEADER_H + 8)
	lighthouse.custom_minimum_size = Vector2(STRIP_W, 0)
	lighthouse.size = Vector2(STRIP_W, 0)
	add_child(lighthouse)
	lighthouse.visible = true


func _make_tower() -> void:
	var n := RoomText.max_floors(ctx.config)
	var bottom := size.y - INFO_H - ANNEX_SIZE.y - 3 * GAP - 12
	_row_h = minf(ROW_H, (bottom - HEADER_H - LAMP_H - 8) / float(n + 1))
	_ground_y = bottom - _row_h
	var top := _ground_y - n * _row_h
	_rect("Sea", Rect2(TOWER_X + TOWER_W, bottom, LEFT_W - TOWER_X - TOWER_W, 12 + 2 * GAP
		+ ANNEX_SIZE.y), COLOR_SEA)
	_rect("Lamp", Rect2(TOWER_X + 50, top - LAMP_H, TOWER_W - 100, LAMP_H), COLOR_LAMP)
	_rect("Wall", Rect2(TOWER_X - 4, top - 4, TOWER_W + 8, bottom - top + 4), COLOR_WALL)
	_rect("RockBand", Rect2(0, bottom + ANNEX_SIZE.y + 2 * GAP, LEFT_W, 12), COLOR_ROCK)
	ground_button = _button("GroundRow", Rect2(TOWER_X, _ground_y + 2, TOWER_W, _row_h - 4),
		_on_ground_pressed)
	ground_note = _label("GroundNote", Vector2(TOWER_X + TOWER_W + 12, _ground_y + 8),
		LEFT_W - TOWER_X - TOWER_W - 20, SidePanel.COLOR_INFO)
	for k in range(1, n + 1):
		var y := _ground_y - k * _row_h
		var b := _button("Floor%d" % k, Rect2(TOWER_X, y + 2, TOWER_W, _row_h - 4),
			_on_floor_pressed.bind(k))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		floor_buttons.append(b)
		var note := _label("FloorNote%d" % k, Vector2(TOWER_X + TOWER_W + 12, y + 8),
			LEFT_W - TOWER_X - TOWER_W - 20, SidePanel.COLOR_INFO)
		floor_notes.append(note)
		floor_ids.append("")
	ground_button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	annexes = Control.new()
	annexes.name = "Annexes"
	annexes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	annexes.position = Vector2(0, bottom + GAP)
	add_child(annexes)
	var land := _label("LandTag", Vector2(12, bottom + GAP + 12), 60, COLOR_TITLE)
	land.text = "LAND"
	var sea := _label("SeaTag", Vector2(LEFT_W - 50, bottom + GAP + 12), 44, COLOR_TITLE)
	sea.text = "SEA"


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
	var built := ctx.snapshot.rooms
	if selected != "" and not built.has(selected):
		selected = ""
	floors_label.text = "Floors %d of %d used" % [ctx.reader.floors_used(),
		ctx.reader.floor_slots()]
	_refresh_floors(built)
	_refresh_annexes(built)
	_refresh_build_list(built)
	_refresh_info(built)
	lighthouse.refresh()
	people.refresh()


# --- fields ------------------------------------------------------------------------------

## The drawn floor rows, bottom-up, length `slots` ("" = a free row) (LT-256 §4). Built rooms
## pinned "top" take the highest rows from the top down in rooms.json order; every other built
## floor room fills rows from the bottom up in floor-index order. The pin is where a room is
## drawn, not its sim floor index. `floors_used() <= floor_slots()` keeps the two apart; should
## that ever break, the extra rooms go above `slots` rather than vanish.
func _floor_rows(built: Dictionary, slots: int) -> PackedStringArray:
	var rows: PackedStringArray = []
	rows.resize(maxi(slots, 0))
	var top := slots - 1
	var others: Array[String] = []
	for id: String in ctx.config.rooms.rooms:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms[id]
		if not built.has(id) or room.slot != RoomsConfig.SLOT_FLOOR:
			continue
		if room.pin == RoomsConfig.PIN_TOP and top >= 0:
			rows[top] = id
			top -= 1
		else:
			others.append(id)
	others.sort_custom(func(a: String, b: String) -> bool: return built[a] < built[b])
	var row := 0
	for id in others:
		while row < rows.size() and rows[row] != "":
			row += 1
		if row < rows.size():
			rows[row] = id
		else:
			rows.append(id)
		row += 1
	return rows


func _refresh_floors(built: Dictionary) -> void:
	var rooms := ctx.config.rooms.rooms
	var slots := ctx.reader.floor_slots()
	var rows := _floor_rows(built, slots)
	var names: PackedStringArray = []
	var ground := ""
	for id: String in built:
		if rooms[id].slot == RoomsConfig.SLOT_BUILT_IN:
			names.append(rooms[id].name)
			if ground == "":
				ground = id
	ground_button.text = " · ".join(names)
	ground_button.set_meta("room", ground)
	ground_note.text = "" if ground == "" else RoomText.effect(ctx.config, rooms[ground])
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
		_mark(b, floor_ids[i] != "" and floor_ids[i] == selected)


## Built annexes as boxes on the rock strip, land left of the tower and sea right ("any"
## rooms on the side with fewer boxes), each side ending in "+" while a room of that side
## could still take a cell (room_slot gives a free cell).
func _refresh_annexes(built: Dictionary) -> void:
	for c in annexes.get_children():
		annexes.remove_child(c)
		c.queue_free()
	var rooms := ctx.config.rooms.rooms
	var land: PackedStringArray = []
	var sea: PackedStringArray = []
	var any: PackedStringArray = []
	for id: String in rooms:
		if not built.has(id) or rooms[id].slot != RoomsConfig.SLOT_ANNEX:
			continue
		match rooms[id].side:
			RoomsConfig.SIDE_LAND:
				land.append(id)
			RoomsConfig.SIDE_SEA:
				sea.append(id)
			_:
				any.append(id)
	for id in any:
		if land.size() <= sea.size():
			land.append(id)
		else:
			sea.append(id)
	_place_annexes(land, RoomsConfig.SIDE_LAND, -1)
	_place_annexes(sea, RoomsConfig.SIDE_SEA, 1)


func _place_annexes(ids: PackedStringArray, side: String, dir: int) -> void:
	var x := TOWER_X - GAP - ANNEX_SIZE.x if dir < 0 else TOWER_X + TOWER_W + GAP
	var step := (ANNEX_SIZE.x + GAP) * dir
	for id in ids:
		var room: RoomsConfig.Room = ctx.config.rooms.rooms[id]
		var b := _annex_box("Annex_" + id, x, room.name.get_slice(" ", 0),
			_on_annex_pressed.bind(id))
		b.tooltip_text = room.name
		_mark(b, id == selected)
		x += step
	if _side_has_room(side):
		_annex_box("AnnexPlus_" + side, x, "+", _on_plus_pressed.bind(side))


func _annex_box(node_name: String, x: float, text: String, on_pressed: Callable) -> Button:
	var b := SidePanel.make_button(node_name, on_pressed, text)
	b.size_flags_horizontal = Control.SIZE_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.clip_text = true
	b.add_theme_font_size_override("font_size", SMALL_FONT)
	b.position = Vector2(x, 0)
	b.size = ANNEX_SIZE
	b.custom_minimum_size = ANNEX_SIZE
	annexes.add_child(b)
	return b


## Whether an unbuilt annex room of `side` (or "any") has a free cell now.
func _side_has_room(side: String) -> bool:
	var rooms := ctx.config.rooms.rooms
	for id: String in rooms:
		var room: RoomsConfig.Room = rooms[id]
		if room.slot != RoomsConfig.SLOT_ANNEX or ctx.snapshot.rooms.has(id):
			continue
		if room.side != side and room.side != RoomsConfig.SIDE_ANY:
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
	return room.slot == RoomsConfig.SLOT_ANNEX \
		and (room.side == filter or room.side == RoomsConfig.SIDE_ANY)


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


## Highlights a selected row's button.
func _mark(b: Button, on: bool) -> void:
	b.modulate = COLOR_SELECTED if on else Color.WHITE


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
