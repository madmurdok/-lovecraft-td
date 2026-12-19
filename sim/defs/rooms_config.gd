class_name RoomsConfig
extends RefCounted
## LT-220 (LT-211 §1-§4, §10): data/rooms.json, the optional rooms block. A room is a one-off
## day purchase: a floor inside the lighthouse, an annex on a rock-band cell, or built in
## (there from the start). A room may open towers / L3 branches, bring people of one crew
## kind (dawn arrivals up to its beds; that kind is hireable only while the room stands),
## reserve sanity cap and set the night luck (read by task 2). Absent file ->
## GameConfig.rooms is null (rooms off: every tower open, hiring as before); `enabled: false`
## -> parsed and validated, but GameConfig.rooms_on() is false.
##
## Lock model with rooms on: a tower is open only while some built room opens it (so every
## tower must be opened by some room, GameConfig._check_rooms); a branch is locked only when
## some room names it and no built room opens it (unnamed branches come with the tower).

const FIELDS := ["enabled", "floors_base", "floors_per_beam_level", "rooms"]
const ROOM_FIELDS := ["name", "slot", "side", "cost", "sanity_reserve", "night_luck", "needs",
	"opens", "people", "story", "pin"]
const PEOPLE_FIELDS := ["kind", "arrive", "beds"]
const SLOT_FLOOR := "floor"
const SLOT_ANNEX := "annex"
const SLOT_BUILT_IN := "built_in"
const SLOTS: PackedStringArray = [SLOT_FLOOR, SLOT_ANNEX, SLOT_BUILT_IN]
const SIDE_LAND := "land"
const SIDE_SEA := "sea"
const SIDE_ANY := "any"
const SIDES: PackedStringArray = [SIDE_LAND, SIDE_SEA, SIDE_ANY]
## LT-256 §4: `pin` places a floor room's drawn row on the base screen; "top" = the highest
## unlocked floor row. Presentation only: the sim's floor index ignores it.
const PIN_TOP := "top"
const PINS: PackedStringArray = [PIN_TOP]
## `opens` target prefixes: "tower:<tower id>", "branch:<tower id>.<a|b>".
const TOWER_PREFIX := "tower:"
const BRANCH_PREFIX := "branch:"

var enabled := true
var floors_base := 3  ## floor slots at lighthouse level L1 (state.lighthouse_level 0), >= 0
var floors_per_beam_level := 1  ## floor slots added per lighthouse level above L1, >= 0
## Room id -> its row, in file order (the order dawn arrivals run in).
var rooms: Dictionary[String, Room] = {}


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
	var slot: String  ## SLOT_FLOOR / SLOT_ANNEX / SLOT_BUILT_IN
	var side := ""  ## annex only: SIDE_LAND / SIDE_SEA / SIDE_ANY; "" otherwise
	var cost := 0  ## gold, >= 0
	var sanity_reserve := 0.0  ## sanity cap held while the room stands, >= 0
	var night_luck := 0.0  ## >= 1.0 when set; 0 = the room sets no luck (task 2 reads it)
	var needs: PackedStringArray = []  ## room ids that must be built first
	var opens: PackedStringArray = []  ## "tower:<id>" / "branch:<tower>.<a|b>" targets
	var people: People  ## null = brings none
	var story := false  ## marker only in v1
	var pin := ""  ## floor only: PIN_TOP or "" (none); where the base screen draws it, not a sim rule


static func parse(r: ConfigReader, root: Dictionary) -> RoomsConfig:
	r.check_keys(root, FIELDS, "")
	var c := RoomsConfig.new()
	c.enabled = r.opt_bool(root, "enabled", "", c.enabled)
	c.floors_base = _opt_int(r, root, "floors_base", "", c.floors_base)
	c.floors_per_beam_level = _opt_int(r, root, "floors_per_beam_level", "",
		c.floors_per_beam_level)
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
	return c


static func _parse_room(r: ConfigReader, id: String, o: Dictionary, path: String) -> Room:
	r.check_keys(o, ROOM_FIELDS, path)
	var m := Room.new()
	m.id = id
	m.name = r.req_string(o, "name", path)
	m.slot = r.req_string(o, "slot", path, SLOTS)
	if m.slot == SLOT_ANNEX:
		m.side = r.req_string(o, "side", path, SIDES)
	elif o.has("side"):
		r.error(ConfigReader.join(path, "side"), "only an annex has a side")
	m.cost = r.req_int(o, "cost", path, 0)
	m.sanity_reserve = r.opt_number(o, "sanity_reserve", path, 0.0, 0.0)
	# LT-223 §3.4: a built-in room is placed at construction, which emits nothing, so a cost or
	# a reserve would never be charged: refuse it here instead of silently dropping it.
	if m.slot == SLOT_BUILT_IN and m.cost > 0:
		r.error(ConfigReader.join(path, "cost"), "a built-in room has no cost")
	if m.slot == SLOT_BUILT_IN and m.sanity_reserve > 0.0:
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
	if o.has("pin"):
		var kp := ConfigReader.join(path, "pin")
		if m.slot != SLOT_FLOOR:
			r.error(kp, "only a floor room can be pinned")
		else:
			m.pin = r.as_string(o["pin"], kp, PINS)
	return m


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


## LT-223 §4: floor slots at lighthouse level `level` (state.lighthouse_level; 0 = L1):
## floors_base + floors_per_beam_level x level. The one formula; RoomSystem.floor_slots and the
## UI's locked-floor labels use it.
func floor_slots_at(level: int) -> int:
	return floors_base + floors_per_beam_level * level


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


## An optional whole number >= 0; `default` when absent.
static func _opt_int(r: ConfigReader, o: Dictionary, key: String, path: String,
		default: int) -> int:
	if not o.has(key):
		return default
	return r.as_int(o[key], ConfigReader.join(path, key), 0, INF, default)
