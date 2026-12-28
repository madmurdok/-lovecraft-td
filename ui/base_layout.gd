class_name BaseLayout
extends RefCounted
## LT-226 (docs/design/LT-226-cutaway-art.md §4, §4.1): today's room rules as slot states of the
## painted base screen. plan() is pure (no nodes, no sim): it turns the room table, the built
## rooms and the open floor count into one state per kit slot id. CutawayView draws any plan by
## slot id and BaseScreen places its buttons from it, so LT-290 (free building, sim-held slots)
## replaces only this file.

## Slot states (§4.1).
const ROOM := "room"  ## a built room: furniture, caption, selects
const PLUS := "plus"  ## the next free slot of its kind: the "+" mark, filters the build list
const FREE := "free"  ## free, not next: an empty room, no button
const LOCKED := "locked"  ## tower only: closed wall, padlock, "locked: beam L<n>"
const CLOSED := "closed"  ## houses: boards without a padlock; tower: closed wall (Q5 a)
const HIDDEN := "hidden"  ## not drawn (cellars; the cliff spot when unused)

## Kit slot ids in fill order (assets/base/screen.json; BaseArt.slot_ids gives the same order).
const TOWER: PackedStringArray = ["tower_1", "tower_2", "tower_3", "tower_4", "tower_5",
	"tower_6"]
const HOUSES: PackedStringArray = ["big_1", "big_2", "lean_1", "big_3", "big_4", "lean_2",
	"lean_attic"]
## The water hut, then (owner Q4 a) the cliff spot for a second sea room.
const SEA: PackedStringArray = ["hut", "yard"]
const UNDER: PackedStringArray = ["under_1", "under_2", "under_3"]
const FILTER_FLOOR := RoomsConfig.SLOT_FLOOR


## Slot id -> state {show, room, rooms, filter, row, opens_at}:
## - `room`: the room id on a ROOM slot ("" otherwise); `rooms` (tower_1 only): every built-in id;
## - `filter`: on a PLUS slot, what its "+" lists (FILTER_FLOOR, side land or sea);
## - `row`: tower slots only, the floor row (0 = ground, k = floor row k);
## - `opens_at`: on a LOCKED slot, the beam level that opens it (0 = none).
## `built` is the snapshot's rooms (build order, floor index values); `floor_slots` the open
## floor rows now; `can_take(side)` whether an unbuilt annex for that slot list has a free cell
## ("land": land or any rooms, "sea": sea rooms).
static func plan(config: GameConfig, built: Dictionary, floor_slots: int, can_take: Callable
		) -> Dictionary:
	var out := {}
	_plan_tower(out, config, built, floor_slots)
	var land: PackedStringArray = []
	var sea: PackedStringArray = []
	for id: String in built:  # build order: RoomSystem appends to and erases from this
		var room: RoomsConfig.Room = config.rooms.rooms.get(id)
		if room == null or room.slot != RoomsConfig.SLOT_ANNEX:
			continue
		if room.side == RoomsConfig.SIDE_SEA:
			sea.append(id)
		else:  # land and "any" go to the houses, even on a sea cell (§4)
			land.append(id)
	var land_total := _annex_count(config, false)
	var sea_total := _annex_count(config, true)
	_plan_annexes(out, HOUSES, land, land_total, RoomsConfig.SIDE_LAND,
		can_take.call(RoomsConfig.SIDE_LAND), CLOSED)
	_plan_annexes(out, SEA, sea, sea_total, RoomsConfig.SIDE_SEA,
		can_take.call(RoomsConfig.SIDE_SEA), HIDDEN)
	if out[SEA[0]]["show"] == HIDDEN:
		out[SEA[0]]["show"] = FREE  # the hut is painted: an empty hut, never hidden
	if out[SEA[1]]["show"] == FREE:
		out[SEA[1]]["show"] = HIDDEN  # the cliff spot has no empty picture
	for id in UNDER:
		out[id] = _state(HIDDEN)
	return out


## The drawn floor rows, bottom-up, length `slots` ("" = a free row) (LT-256 §4). Built rooms
## pinned "top" take the highest rows from the top down in rooms.json order; every other built
## floor room fills rows from the bottom up in floor-index order. The pin is where a room is
## drawn, not its sim floor index. `floors_used() <= floor_slots()` keeps the two apart; should
## that ever break, the extra rooms go above `slots` rather than vanish.
static func floor_rows(config: GameConfig, built: Dictionary, slots: int) -> PackedStringArray:
	var rows: PackedStringArray = []
	rows.resize(maxi(slots, 0))
	var top := slots - 1
	var others: Array[String] = []
	for id: String in config.rooms.rooms:
		var room: RoomsConfig.Room = config.rooms.rooms[id]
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


## Every built built-in room id, in build order (the ground row shows them all).
static func built_ins(config: GameConfig, built: Dictionary) -> PackedStringArray:
	var ids: PackedStringArray = []
	for id: String in built:
		var room: RoomsConfig.Room = config.rooms.rooms.get(id)
		if room != null and room.slot == RoomsConfig.SLOT_BUILT_IN:
			ids.append(id)
	return ids


## §3.4: what a room table holds beyond the painted slots (only a modded rooms.json can), one
## line per case: more floor rows than tower slots - 1, more land/any annexes than houses, more
## sea annexes than sea slots. plan() gives those rooms no slot; BaseScreen shows them as plain
## buttons so they stay selectable and sellable. Empty for the shipped table.
static func overflow(config: GameConfig) -> PackedStringArray:
	var out: PackedStringArray = []
	var cases := [["floor rows", RoomText.max_floors(config), TOWER.size() - 1],
		["land/any annexes", _annex_count(config, false), HOUSES.size()],
		["sea annexes", _annex_count(config, true), SEA.size()]]
	for c: Array in cases:
		if int(c[1]) > int(c[2]):
			out.append("%d %s, the painting has %d" % [c[1], c[0], c[2]])
	return out


## The slot id of room `id` in `p`, "" when it has none (not built, or no slot left for it).
static func slot_of(p: Dictionary, id: String) -> String:
	for sid: String in p:
		if p[sid]["room"] == id or (p[sid]["rooms"] as PackedStringArray).has(id):
			return sid
	return ""


static func _state(show: String, room := "") -> Dictionary:
	return {"show": show, "room": room, "rooms": PackedStringArray(), "filter": "", "row": -1,
		"opens_at": 0}


static func _plan_tower(out: Dictionary, config: GameConfig, built: Dictionary,
		floor_slots: int) -> void:
	var ground := built_ins(config, built)
	var s := _state(ROOM if not ground.is_empty() else FREE, ground[0] if not ground.is_empty()
		else "")
	s["rooms"] = ground
	s["row"] = 0
	out[TOWER[0]] = s
	var n := RoomText.max_floors(config)
	var rows := floor_rows(config, built, floor_slots)
	for k in range(1, TOWER.size()):
		var t: Dictionary
		if k > n:
			t = _state(CLOSED)
		elif k - 1 < rows.size() and rows[k - 1] != "":
			t = _state(ROOM, rows[k - 1])
		elif k <= floor_slots:
			t = _state(PLUS)
			t["filter"] = FILTER_FLOOR
		else:
			t = _state(LOCKED)
			t["opens_at"] = RoomText.floor_opens_at(config, k)
		t["row"] = k
		out[TOWER[k]] = t


## Fills `slots` with `ids` in order; the next slot is "+" when `plus`; the rest are FREE while
## the table still has a room for them (`total` rooms of this list), else `rest`.
static func _plan_annexes(out: Dictionary, slots: PackedStringArray, ids: PackedStringArray,
		total: int, side: String, plus: bool, rest: String) -> void:
	for i in slots.size():
		var s: Dictionary
		if i < ids.size():
			s = _state(ROOM, ids[i])
		elif i == ids.size() and plus:
			s = _state(PLUS)
			s["filter"] = side
		elif i < total:
			s = _state(FREE)
		else:
			s = _state(rest)
		out[slots[i]] = s


## Annex rooms of the table for the sea slots (`sea`) or for the houses (land and "any").
static func _annex_count(config: GameConfig, sea: bool) -> int:
	var n := 0
	for id: String in config.rooms.rooms:
		var room: RoomsConfig.Room = config.rooms.rooms[id]
		if room.slot == RoomsConfig.SLOT_ANNEX and (room.side == RoomsConfig.SIDE_SEA) == sea:
			n += 1
	return n
