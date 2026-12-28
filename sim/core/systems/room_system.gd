class_name RoomSystem
extends RefCounted
## LT-220 (LT-211 §1-§4; LT-80 system pattern): rooms, the one-off day purchases. The one
## writer of state.rooms. Built once by the sim facade after Sanity; the facade forwards the
## public names, asks locked() in can_build / can_upgrade, and calls on_dawn() right after
## the crew's dawn (posts return first). Gold goes through EconomySystem, the reserve through
## CrewSystem (arrivals), the sanity cap through SanitySystem. With rooms off
## (GameConfig.rooms_on()) nothing is locked, every kind is hireable, build_room answers
## UNKNOWN_ROOM and on_dawn does nothing, so a config without rooms.json behaves
## byte-identically. Draws no RNG and takes no entity id. LT-290 (docs/design/LT-290-free-building.md
## §2.2): every room stands in a slot of rooms.json `slots`, chosen by the player or, for slot "",
## by auto_slot; it never moves. This file names no slot id: slots are data.

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
var _economy: EconomySystem
var _crew: CrewSystem
var _sanity: SanitySystem


## Construction writes the built-in rooms into state.rooms (each in its `built_in` slot) and
## emits nothing.
func _init(ctx: SimContext, economy: EconomySystem, crew: CrewSystem,
		sanity: SanitySystem) -> void:
	_ctx = ctx
	_state = ctx.state
	_config = ctx.config
	_economy = economy
	_crew = crew
	_sanity = sanity
	if not rooms_on():
		return
	for id: String in _config.rooms.rooms:
		var room: RoomsConfig.Room = _config.rooms.rooms[id]
		if room.is_built_in():
			_state.rooms[id] = room.built_in


func rooms_on() -> bool:
	return _config.rooms_on()


## Whether the `opens` target `target` ("tower:<id>" / "branch:<tower>.<a|b>") is locked
## now. Rooms off: never. A tower: locked unless some built room opens it. A branch: locked
## when some room opens it and none of those is built (an unnamed branch is open).
func locked(target: String) -> bool:
	if not rooms_on():
		return false
	var openers := _config.rooms.openers_of(target)
	if openers.is_empty():
		return target.begins_with(RoomsConfig.TOWER_PREFIX)
	for id in openers:
		if _state.rooms.has(id):
			return false
	return true


## LT-211 §4: whether crew kind `kind` can be hired for gold now. Rooms off: always. Rooms
## on: only while a built room brings people of that kind.
func can_hire_kind(kind: String) -> bool:
	if not rooms_on():
		return true
	for id: String in _state.rooms:
		var p: RoomsConfig.People = _config.rooms.rooms[id].people
		if p != null and p.kind == kind:
			return true
	return false


## The room row of `id`, or null when rooms are off or there is no such room.
func room_def(id: String) -> RoomsConfig.Room:
	if not rooms_on():
		return null
	return _config.rooms.rooms.get(id)


## LT-290 §2.2: whether slot `sid` is open now (the lighthouse level reaches its beam). False
## with rooms off or for an unknown slot.
func slot_open(sid: String) -> bool:
	return rooms_on() and _config.rooms.slot_open_at(sid, _state.lighthouse_level)


## The open slots now, rooms.json order (empty with rooms off).
func slots_open() -> PackedStringArray:
	var out: PackedStringArray = []
	if not rooms_on():
		return out
	for sid: String in _config.rooms.slots:
		if slot_open(sid):
			out.append(sid)
	return out


## The room standing in slot `sid`, "" when it is empty (or unknown, or rooms are off).
func slot_room(sid: String) -> String:
	for id: String in _state.rooms:
		if _state.rooms[id] == sid:
			return id
	return ""


## The slot built room `id` stands in; "" when it is not built (or unknown, or rooms are off).
func room_slot(id: String) -> String:
	return _state.rooms.get(id, "")


## The slot build_room(id, "") would take now: the first slot in rooms.json order that is open,
## empty and takes the room (sea flag); "" when none does, with rooms off or an unknown room.
func auto_slot(id: String) -> String:
	var room := room_def(id)
	if room == null:
		return ""
	for sid: String in _config.rooms.slots:
		if _config.rooms.allows(room, sid) and slot_open(sid) and slot_room(sid) == "":
			return sid
	return ""


## LT-221 (LT-211 §6): the night luck call_wave sets when the day has no timer: the highest
## night_luck among built rooms that set one (rooms.json; the Shrine's 1.8), 1.0 when none
## does or rooms are off. Changes nothing.
func night_luck() -> float:
	var luck := 0.0
	if rooms_on():
		for id: String in _state.rooms:
			var room := room_def(id)
			if room != null:
				luck = maxf(luck, room.night_luck)
	return luck if luck > 0.0 else 1.0


## The built rooms, id -> slot id (a copy; empty with rooms off).
func rooms_built() -> Dictionary:
	return _state.rooms.duplicate()


## Whether build_room(id, slot) would be applied now; OK or the first failing reason in this
## order (LT-290 §2.2): OUTCOME_REACHED, UNKNOWN_ROOM (rooms off or no such room),
## ALREADY_BUILT, ROOM_NEEDS, then the place: for slot "" NO_FREE_SLOT when auto_slot finds
## none; else NO_SUCH_SLOT, WRONG_SLOT (the sea flags differ), SLOT_CLOSED (beam too low),
## SLOT_TAKEN; then NOT_ENOUGH_GOLD, NOT_BUILD_PHASE (at night, day_only, last). The sanity cap
## is not checked (as for a tower). Changes nothing.
func can_build_room(id: String, slot := "") -> SimCommand.CommandResult:
	if _state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	var room := room_def(id)
	if room == null:
		return SimCommand.CommandResult.UNKNOWN_ROOM
	if _state.rooms.has(id):
		return SimCommand.CommandResult.ALREADY_BUILT
	for n in room.needs:
		if not _state.rooms.has(n):
			return SimCommand.CommandResult.ROOM_NEEDS
	var place := _place_result(room, slot)
	if place != SimCommand.CommandResult.OK:
		return place
	if _state.gold < room.cost:
		return SimCommand.CommandResult.NOT_ENOUGH_GOLD
	return _ctx.day_only()


## The place part of can_build_room's order for `room` in `slot` ("" = auto_slot).
func _place_result(room: RoomsConfig.Room, slot: String) -> SimCommand.CommandResult:
	if slot == "":
		if auto_slot(room.id) == "":
			return SimCommand.CommandResult.NO_FREE_SLOT
		return SimCommand.CommandResult.OK
	if not _config.rooms.slots.has(slot):
		return SimCommand.CommandResult.NO_SUCH_SLOT
	if not _config.rooms.allows(room, slot):
		return SimCommand.CommandResult.WRONG_SLOT
	if not slot_open(slot):
		return SimCommand.CommandResult.SLOT_CLOSED
	if slot_room(slot) != "":
		return SimCommand.CommandResult.SLOT_TAKEN
	return SimCommand.CommandResult.OK


## Player command (LT-211 §3.1, day only): builds room `id` for its cost in `slot` (LT-290: ""
## = auto_slot(id)). Logs [tick, "build_room", id, <the slot used>] (the resolved slot, so a
## replay never re-runs the auto-pick); emits ROOM_BUILT (id 0) {room, slot, cost}, then
## GOLD_CHANGED "room" (id 0); a sanity_reserve then lowers the cap (SANITY_CAP_CHANGED
## "room", a cap taken to 0 starts MADNESS). The room's opens and people apply at once.
func build_room(id: String, slot := "") -> SimCommand.CommandResult:
	var result := can_build_room(id, slot)
	if result != SimCommand.CommandResult.OK:
		return result
	var room := room_def(id)
	var at := slot if slot != "" else auto_slot(id)
	_state.rooms[id] = at
	_state.rooms_today[id] = true  # LT-223: sellable for a full refund until dawn
	_ctx.log_command([_state.tick, "build_room", id, at])
	_ctx.emit(SimEvent.Type.ROOM_BUILT, 0, {"room": id, "slot": at, "cost": room.cost})
	_economy.add_gold(-room.cost, "room", 0)
	_sanity.change_room_reserve(room.sanity_reserve, "room")
	return SimCommand.CommandResult.OK


## LT-36 preview: whether build_room(id) would start MADNESS (its sanity_reserve takes the
## cap to 0). False for an unknown room. Checks no gold, phase or outcome.
func would_drive_mad_room(id: String) -> bool:
	var room := room_def(id)
	return room != null and _sanity.reserve_drives_mad(room.sanity_reserve)


## LT-223 (§3.1, owner Q2): what would be stranded if room `id` were sold now, as display
## names: first the built rooms whose `needs` list it (rooms.json order), then each standing
## tower whose tower or L3 branch it alone opens (no other built room opens the same target),
## named by its L3 branch name or its tower name, once each, in tower order. Empty when
## nothing depends on it, with rooms off, or for an unknown or unbuilt room.
func room_users(id: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var room := room_def(id)
	if room == null or not _state.rooms.has(id):
		return out
	for r: String in _config.rooms.rooms:
		if r != id and _state.rooms.has(r) and _config.rooms.rooms[r].needs.has(id):
			out.append(_config.rooms.rooms[r].name)
	for t in _state.towers:
		var name := ""
		if _sole_opener(id, RoomsConfig.tower_target(t.def.id)):
			name = t.def.name
		elif t.branch != "" and _sole_opener(id, RoomsConfig.branch_target(t.def.id, t.branch)):
			name = t.def.branches[t.branch].name
		if name != "" and not out.has(name):
			out.append(name)
	return out


## Whether built room `id` opens `target` and no other built room does.
func _sole_opener(id: String, target: String) -> bool:
	var openers := _config.rooms.openers_of(target)
	if not openers.has(id):
		return false
	for o in openers:
		if o != id and _state.rooms.has(o):
			return false
	return true


## Whether sell_room(id) would be applied now; OK or the first failing reason in this order:
## OUTCOME_REACHED, UNKNOWN_ROOM (rooms off or no such room), NOT_BUILT, ROOM_PERMANENT (built
## before today's dawn; built-in rooms always), ROOM_IN_USE (room_users(id) is not empty),
## NOT_BUILD_PHASE (at night). Changes nothing.
func can_sell_room(id: String) -> SimCommand.CommandResult:
	if _state.outcome != SimEnums.Outcome.NONE:
		return SimCommand.CommandResult.OUTCOME_REACHED
	if room_def(id) == null:
		return SimCommand.CommandResult.UNKNOWN_ROOM
	if not _state.rooms.has(id):
		return SimCommand.CommandResult.NOT_BUILT
	if not _state.rooms_today.has(id):
		return SimCommand.CommandResult.ROOM_PERMANENT
	if not room_users(id).is_empty():
		return SimCommand.CommandResult.ROOM_IN_USE
	return _ctx.day_only()


## Player command (LT-223 §3.1, day only): sells room `id`, built today, for
## roundi(cost x economy.same_day_refund_ratio) (LT-169, the tower rule) and frees its slot
## (only its own: every other room keeps its slot, LT-290 §2.2).
## Logs [tick, "sell_room", id]; emits ROOM_SOLD (id 0) {room, slot, refund}, then
## GOLD_CHANGED "sell_room" (id 0); a sanity_reserve then raises the cap back
## (SANITY_CAP_CHANGED "sell_room"). Men already hired stay in the reserve.
func sell_room(id: String) -> SimCommand.CommandResult:
	var result := can_sell_room(id)
	if result != SimCommand.CommandResult.OK:
		return result
	var room := room_def(id)
	var slot: String = _state.rooms[id]
	var refund := roundi(room.cost * _config.economy.same_day_refund_ratio)
	_state.rooms.erase(id)
	_state.rooms_today.erase(id)
	_ctx.log_command([_state.tick, "sell_room", id])
	_ctx.emit(SimEvent.Type.ROOM_SOLD, 0, {"room": id, "slot": slot, "refund": refund})
	_economy.add_gold(refund, "sell_room", 0)
	_sanity.change_room_reserve(-room.sanity_reserve, "sell_room")
	return SimCommand.CommandResult.OK


## LT-223: the ids of the rooms built today (sellable for a full refund), state order.
func rooms_today() -> PackedStringArray:
	return PackedStringArray(_state.rooms_today.keys())


## LT-211 §4, after the posts return: for each built room with people (rooms.json order),
## when the kind's men (reserve + on towers) are below its beds, min(arrive, beds - men) join
## the reserve (CREW_CHANGED "arrive"). No RNG. No-op with rooms or crew off. LT-223: first
## clears rooms_today (no room sells after its first dawn).
func on_dawn() -> void:
	_state.rooms_today.clear()  # LT-223: every room is permanent after dawn
	if not rooms_on():
		return
	for id: String in _config.rooms.rooms:
		if not _state.rooms.has(id):
			continue
		var p: RoomsConfig.People = _config.rooms.rooms[id].people
		if p == null:
			continue
		var n := mini(p.arrive, p.beds - _crew.men_of(p.kind))
		_crew.arrive(p.kind, n)
