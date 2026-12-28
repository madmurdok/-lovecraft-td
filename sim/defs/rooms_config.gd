class_name RoomsConfig
extends RefCounted
## LT-220 (LT-211 §1-§4, §10): data/rooms.json, the optional rooms block. A room is a one-off
## day purchase that stands in one place (LT-290: a slot of the `slots` block), or is built in
## (there from the start, in its own slot). A room may open towers / L3 branches, bring people
## of one crew kind (dawn arrivals up to its beds; that kind is hireable only while the room
## stands), reserve sanity cap and set the night luck (read by task 2). Absent file ->
## GameConfig.rooms is null (rooms off: every tower open, hiring as before); `enabled: false`
## -> parsed and validated, but GameConfig.rooms_on() is false.
##
## Lock model with rooms on: a tower is open only while some built room opens it (so every
## tower must be opened by some room, GameConfig._check_rooms); a branch is locked only when
## some room names it and no built room opens it (unnamed branches come with the tower).
##
## LT-290 (docs/design/LT-290-free-building.md §2.1): the places are data. `slots` lists them
## in file order (the auto-pick order); each opens at a beam level (1-based, default 1) and is
## either a sea slot (takes only `sea` rooms) or a regular one (takes every other room). The
## sim never names a slot id in code; the base screen draws each id from its own art.

const FIELDS := ["enabled", "slots", "rooms"]
const ROOM_FIELDS := ["name", "sea", "built_in", "cost", "sanity_reserve", "night_luck",
	"needs", "opens", "people", "story"]
const SLOT_FIELDS := ["name", "group", "beam", "sea"]
const PEOPLE_FIELDS := ["kind", "arrive", "beds"]
## LT-290 §8: keys of the old room table, refused with a readable message (no silent conversion:
## a default slot list would put slot ids into the sim).
const OLD_FIELDS := {
	"floors_base": "`floors_base` was replaced by the `slots` block (LT-290)",
	"floors_per_beam_level": "`floors_per_beam_level` was replaced by the `slots` block (LT-290)",
}
const OLD_ROOM_FIELDS := {
	"slot": "`slot` was replaced by the `slots` block (LT-290): use `sea` or `built_in`",
	"side": "`side` was replaced by the `slots` block (LT-290): use `sea` for a water room",
	"pin": "`pin` was dropped (LT-290): every room may stand in any place that takes it",
}
## `opens` target prefixes: "tower:<tower id>", "branch:<tower id>.<a|b>".
const TOWER_PREFIX := "tower:"
const BRANCH_PREFIX := "branch:"

var enabled := true
## Slot id -> its row, in file order (the auto-pick order, LT-290 §2.1).
var slots: Dictionary[String, Slot] = {}
## Room id -> its row, in file order (the order dawn arrivals run in).
var rooms: Dictionary[String, Room] = {}


## One place a room can stand in (`slots.<id>`, LT-290 §2.1).
class Slot:
	extends RefCounted

	var id: String
	var name: String  ## display name ("Big house, upper left")
	var group: String  ## the building it belongs to (display and data only)
	var beam := 1  ## the beam level (1-based, L1 = lighthouse level 0) that opens it
	var sea := false  ## true: takes only sea rooms; false: takes only regular rooms


## People a room brings (`rooms.<id>.people`).
class People:
	extends RefCounted

	var kind: String  ## a crew kind (= crewed tower id)
	var arrive: int  ## men joining the reserve each dawn, >= 1
	var beds: int  ## arrivals stop once the kind's men (reserve + on towers) reach this, >= 1


## One room (`rooms.<id>`).
class Room:
	extends RefCounted

	var id: String
	var name: String
	var sea := false  ## LT-290: goes only in a sea slot (true) or only in a regular one
	var built_in := ""  ## LT-290: the slot a built-in room stands in from the start; "" = bought
	var cost := 0  ## gold, >= 0
	var sanity_reserve := 0.0  ## sanity cap held while the room stands, >= 0
	var night_luck := 0.0  ## >= 1.0 when set; 0 = the room sets no luck (task 2 reads it)
	var needs: PackedStringArray = []  ## room ids that must be built first
	var opens: PackedStringArray = []  ## "tower:<id>" / "branch:<tower>.<a|b>" targets
	var people: People  ## null = brings none
	var story := false  ## marker only in v1

	func is_built_in() -> bool:
		return built_in != ""


static func parse(r: ConfigReader, root: Dictionary) -> RoomsConfig:
	_check_keys(r, root, FIELDS, OLD_FIELDS, "")
	var c := RoomsConfig.new()
	c.enabled = r.opt_bool(root, "enabled", "", c.enabled)
	c._parse_slots(r, root)
	var ro: Variant = r.req_object(root, "rooms", "")
	if ro == null:
		return c
	for key: Variant in ro:
		var id := str(key)
		var path := ConfigReader.join("rooms", id)
		if not r.check_id(id, path):
			continue
		var o: Variant = r.as_object(ro[key], path)
		if o != null:
			c.rooms[id] = _parse_room(r, id, o, path)
	c._check_needs(r)
	c._check_places(r)
	return c


## LT-290 §2.1: `slots`, required, not empty; file order kept.
func _parse_slots(r: ConfigReader, root: Dictionary) -> void:
	if not root.has("slots"):
		r.error("slots", "missing: rooms need a slots block, the places they stand in (LT-290)")
		return
	var so: Variant = r.as_object(root["slots"], "slots")
	if so == null:
		return
	if so.is_empty():
		r.error("slots", "must not be empty")
	for key: Variant in so:
		var id := str(key)
		var path := ConfigReader.join("slots", id)
		if not r.check_id(id, path):
			continue
		var o: Variant = r.as_object(so[key], path)
		if o == null:
			continue
		r.check_keys(o, SLOT_FIELDS, path)
		var s := Slot.new()
		s.id = id
		s.name = r.req_string(o, "name", path)
		s.group = r.req_string(o, "group", path)
		# the upper bound (the number of beam levels) is GameConfig._check_rooms' cross-check
		s.beam = r.as_int(o["beam"], ConfigReader.join(path, "beam"), 1, INF, 1) \
			if o.has("beam") else 1
		s.sea = r.opt_bool(o, "sea", path, false)
		slots[id] = s


## LT-290 §2.1: a built-in room names an existing regular slot open at beam L1, one room per
## slot; a sea room needs some sea slot, a regular room some regular slot.
func _check_places(r: ConfigReader) -> void:
	if slots.is_empty():
		return  # _parse_slots already said so; one error per room would bury it
	var built_in_slots := {}
	for id: String in rooms:
		if rooms[id].is_built_in():
			built_in_slots[rooms[id].built_in] = true
	var held := {}  ## slot id -> the built-in room id standing there
	var has_sea := false
	var has_regular := false  ## a regular slot no built-in room holds for good
	for sid: String in slots:
		if slots[sid].sea:
			has_sea = true
		elif not built_in_slots.has(sid):
			has_regular = true
	for id: String in rooms:
		var room: Room = rooms[id]
		var path := ConfigReader.join("rooms", id)
		if room.is_built_in():
			var bp := ConfigReader.join(path, "built_in")
			var sl: Slot = slots.get(room.built_in)
			if sl == null:
				r.error(bp, "unknown slot \"%s\"" % room.built_in)
			elif sl.sea:
				r.error(bp, "a built-in room cannot stand in the sea slot \"%s\"" % sl.id)
			elif sl.beam > 1:
				r.error(bp, "slot \"%s\" opens at beam L%d; a built-in room needs one open at L1"
					% [sl.id, sl.beam])
			elif held.has(sl.id):
				r.error(bp, "slot \"%s\" already holds the built-in room \"%s\""
					% [sl.id, held[sl.id]])
			else:
				held[sl.id] = id
			if room.sea:
				r.error(ConfigReader.join(path, "sea"), "a built-in room cannot be a sea room")
		elif room.sea and not has_sea:
			r.error(ConfigReader.join(path, "sea"), "no slot takes sea rooms")
		elif not room.sea and not has_regular:
			r.error(path, "no free slot takes regular rooms")


static func _parse_room(r: ConfigReader, id: String, o: Dictionary, path: String) -> Room:
	_check_keys(r, o, ROOM_FIELDS, OLD_ROOM_FIELDS, path)
	var m := Room.new()
	m.id = id
	m.name = r.req_string(o, "name", path)
	m.sea = r.opt_bool(o, "sea", path, false)
	m.built_in = r.opt_string(o, "built_in", path, "")
	if o.has("built_in") and m.built_in.is_empty():
		r.error(ConfigReader.join(path, "built_in"), "expected a slot id")
	m.cost = r.req_int(o, "cost", path, 0)
	m.sanity_reserve = r.opt_number(o, "sanity_reserve", path, 0.0, 0.0)
	# LT-223 §3.4: a built-in room is placed at construction, which emits nothing, so a cost or
	# a reserve would never be charged: refuse it here instead of silently dropping it.
	if m.is_built_in() and m.cost > 0:
		r.error(ConfigReader.join(path, "cost"), "a built-in room has no cost")
	if m.is_built_in() and m.sanity_reserve > 0.0:
		r.error(ConfigReader.join(path, "sanity_reserve"), "a built-in room has no reserve")
	if o.has("night_luck"):
		# >= 1.0: a luck room below the no-room 1.0 would make the Shrine a penalty (LT-221 review)
		m.night_luck = r.as_number(o["night_luck"], ConfigReader.join(path, "night_luck"),
			1.0, INF, false, 0.0)
	m.needs = _string_list(r, o, "needs", path)
	m.opens = _string_list(r, o, "opens", path)
	for i in m.opens.size():
		var t := m.opens[i]
		if not (t.begins_with(TOWER_PREFIX) or t.begins_with(BRANCH_PREFIX)):
			r.error(ConfigReader.index(ConfigReader.join(path, "opens"), i),
				"expected \"%s<tower>\" or \"%s<tower>.<a|b>\", got \"%s\""
				% [TOWER_PREFIX, BRANCH_PREFIX, t])
	if o.has("people"):
		var pp := ConfigReader.join(path, "people")
		var po: Variant = r.as_object(o["people"], pp)
		if po != null:
			r.check_keys(po, PEOPLE_FIELDS, pp)
			var p := People.new()
			p.kind = r.req_string(po, "kind", pp)
			p.arrive = r.req_int(po, "arrive", pp, 1)
			p.beds = r.req_int(po, "beds", pp, 1)
			m.people = p
	m.story = r.opt_bool(o, "story", path, false)
	return m


## check_keys, but an old key gets its readable LT-290 message instead of "unknown field".
static func _check_keys(r: ConfigReader, o: Dictionary, allowed: Array, old: Dictionary,
		path: String) -> void:
	for key: Variant in o:
		if old.has(key):
			r.error(ConfigReader.join(path, str(key)), old[key])
		elif not allowed.has(key):
			r.error(ConfigReader.join(path, str(key)), "unknown field")


## `needs` names existing rooms (not the room itself) and has no cycle.
func _check_needs(r: ConfigReader) -> void:
	for id: String in rooms:
		var room: Room = rooms[id]
		for i in room.needs.size():
			var n := room.needs[i]
			if not rooms.has(n):
				r.error(ConfigReader.index(ConfigReader.join(ConfigReader.join("rooms", id),
					"needs"), i), "unknown room \"%s\"" % n)
	# Depth-first search; 0 unseen, 1 on the stack, 2 done. One error per cycle entry room.
	var mark := {}
	for id: String in rooms:
		if _cycle_from(id, mark):
			r.error(ConfigReader.join(ConfigReader.join("rooms", id), "needs"),
				"needs form a cycle")


func _cycle_from(id: String, mark: Dictionary) -> bool:
	var m: int = mark.get(id, 0)
	if m == 1:
		return true
	if m == 2 or not rooms.has(id):
		return false
	mark[id] = 1
	for n: String in rooms[id].needs:
		if _cycle_from(n, mark):
			mark[id] = 2
			return true
	mark[id] = 2
	return false


## Rooms whose `opens` lists `target`, file order.
func openers_of(target: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for id: String in rooms:
		if rooms[id].opens.has(target):
			out.append(id)
	return out


## LT-290 §2.2: whether slot `sid` is open at lighthouse level `level` (state.lighthouse_level;
## 0 = L1): the level reaches the slot's beam. False for an unknown slot. The one formula;
## RoomSystem.slot_open and the UI's closed-slot captions use it.
func slot_open_at(sid: String, level: int) -> bool:
	var s: Slot = slots.get(sid)
	return s != null and level + 1 >= s.beam


## LT-290 §2.1: whether room `room` may stand in slot `sid` by the sea flag (open or not, free
## or not). False for an unknown slot.
func allows(room: Room, sid: String) -> bool:
	var s: Slot = slots.get(sid)
	return s != null and s.sea == room.sea


static func tower_target(tower_id: String) -> String:
	return TOWER_PREFIX + tower_id


static func branch_target(tower_id: String, branch: String) -> String:
	return "%s%s.%s" % [BRANCH_PREFIX, tower_id, branch]


## An optional array of strings; empty when absent.
static func _string_list(r: ConfigReader, o: Dictionary, key: String,
		path: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if not o.has(key):
		return out
	var kp := ConfigReader.join(path, key)
	var a: Variant = r.as_array(o[key], kp)
	if a == null:
		return out
	for i in (a as Array).size():
		var s := r.as_string(a[i], ConfigReader.index(kp, i))
		if not s.is_empty():
			out.append(s)
	return out

