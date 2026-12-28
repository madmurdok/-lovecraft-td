class_name BaseLayout
extends RefCounted
## LT-226 (docs/design/LT-226-cutaway-art.md §4, §4.1), LT-290 (docs/design/LT-290-free-building.md
## §2, §6): the sim's slots as slot states of the painted base screen. plan() is pure (no nodes,
## no sim): it turns the room table, the built rooms (room id -> slot id, where the sim put
## them) and the open slots into one state per painted slot id. CutawayView draws any plan by
## slot id and BaseScreen places its buttons from it.

## Slot states (LT-226 §4.1, LT-290 §6).
const ROOM := "room"  ## a built room: furniture, caption, selects
const PLUS := "plus"  ## open, empty, and some unbuilt room may go there: "+", filters the list
const FREE := "free"  ## open, empty, nothing left that fits: an empty room, no button
const LOCKED := "locked"  ## a closed tower floor: closed wall, padlock, "locked: beam L<n>"
const CLOSED := "closed"  ## a closed house or cellar place (boards), or a painted place
                          ## rooms.json does not list (then opens_at is 0)
## LT-290: plan() no longer returns it (every painted place is drawn); CutawayView's check goes
## with the screen slice (LT-290 §9 slice 2a).
const HIDDEN := "hidden"

## The painted tower's slot ids, bottom-up: the tower is one composite picture whose open
## floors the plan decides (assets/base/screen.json orders 1-6). Not a fill order: the sim
## decides where rooms stand.
const TOWER: PackedStringArray = ["tower_1", "tower_2", "tower_3", "tower_4", "tower_5",
	"tower_6"]
## Every slot id the painting has a place for (docs/art/lighthouse-screen/kit-spec.md, 17):
## the slots plan() returns; BaseArt.layout_error requires each in screen.json.
const PAINTED: PackedStringArray = ["tower_1", "tower_2", "tower_3", "tower_4", "tower_5",
	"tower_6", "big_1", "big_2", "big_3", "big_4", "lean_1", "lean_2", "lean_attic", "under_1",
	"under_2", "under_3", "hut"]


## Painted slot id -> state {show, room, opens_at}:
## - `room`: the room id on a ROOM slot ("" otherwise);
## - `opens_at`: on a LOCKED / CLOSED slot, the beam level (1-based) that opens it; 0 when
##   rooms.json has no such slot.
## `built` is the snapshot's rooms (room id -> slot id); `slots_open` the open slot ids now.
## PLUS needs only the sea flag to fit some unbuilt, bought room (needs and gold show in the
## list, not on the slot, §6).
static func plan(config: GameConfig, built: Dictionary, slots_open: PackedStringArray
		) -> Dictionary:
	var at := {}  ## slot id -> the room standing there
	for id: String in built:
		at[built[id]] = id
	var out := {}
	for sid in PAINTED:
		var sl: RoomsConfig.Slot = config.rooms.slots.get(sid)
		var s: Dictionary
		if sl == null:
			s = _state(CLOSED)
		elif at.has(sid):
			s = _state(ROOM, at[sid])
		elif not slots_open.has(sid):
			s = _state(LOCKED if TOWER.has(sid) else CLOSED)
			s["opens_at"] = sl.beam
		elif _fits_any(config, built, sid):
			s = _state(PLUS)
		else:
			s = _state(FREE)
		out[sid] = s
	return out


## LT-290 §3.4: the rooms.json slots the painting has no place for (only a modded rooms.json
## can have them), one line each. plan() gives them no state; BaseScreen shows a room standing
## there as a plain button so it stays selectable and sellable. Empty for the shipped table.
static func overflow(config: GameConfig) -> PackedStringArray:
	var out: PackedStringArray = []
	for sid: String in config.rooms.slots:
		if not PAINTED.has(sid):
			out.append("slot %s, which the painting has no place for" % sid)
	return out


## The slot id of room `id` in `p`, "" when it has none (not built, or not painted).
static func slot_of(p: Dictionary, id: String) -> String:
	for sid: String in p:
		if p[sid]["room"] == id:
			return sid
	return ""


## Whether some unbuilt, bought room may stand in slot `sid` by the sea flag.
static func _fits_any(config: GameConfig, built: Dictionary, sid: String) -> bool:
	for id: String in config.rooms.rooms:
		var room: RoomsConfig.Room = config.rooms.rooms[id]
		if not built.has(id) and not room.is_built_in() and config.rooms.allows(room, sid):
			return true
	return false


static func _state(show: String, room := "") -> Dictionary:
	return {"show": show, "room": room, "opens_at": 0}
