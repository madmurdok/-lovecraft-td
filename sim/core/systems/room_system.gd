class_name RoomSystem
extends RefCounted
## LT-220 (LT-211 §1-§4; LT-80 system pattern): rooms, the one-off day purchases. The one
## writer of state.rooms. Built once by the sim facade after Sanity; the facade forwards the
## public names, asks locked() in can_build / can_upgrade, and calls on_dawn() right after
## the crew's dawn (posts return first). Gold goes through EconomySystem, the reserve through
## CrewSystem (arrivals), the sanity cap through SanitySystem. With rooms off
## (GameConfig.rooms_on()) nothing is locked, every kind is hireable, build_room answers
## UNKNOWN_ROOM and on_dawn does nothing, so a config without rooms.json behaves
## byte-identically. Draws no RNG and takes no entity id.

var _ctx: SimContext
var _state: SimState
var _config: GameConfig
var _economy: EconomySystem
var _crew: CrewSystem
var _sanity: SanitySystem


## Construction writes the built-in rooms into state.rooms (floor 0) and emits nothing.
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
		if _config.rooms.rooms[id].slot == RoomsConfig.SLOT_BUILT_IN:
			_state.rooms[id] = 0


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


## Floor slots now: floors_base + floors_per_beam_level x lighthouse level (L1 = level 0);
## built-in rooms take none. 0 with rooms off.
func floor_slots() -> int:
	if not rooms_on():
		return 0
	return _config.rooms.floor_slots_at(_state.lighthouse_level)


## Floor rooms built (built-in rooms not counted).
func floors_used() -> int:
	var n := 0
	for id: String in _state.rooms:
		if _config.rooms.rooms[id].slot == RoomsConfig.SLOT_FLOOR:
			n += 1
	return n


## LT-211 §2: the band side of `cell`: "land" when its centre is west of the lighthouse
## centre, "sea" when east, "" on the lighthouse's centre column (only `any` rooms take it).
func band_side(cell: Vector2i) -> String:
	var x := _state.map.grid.centre(cell).x
	var lx := _state.map.lighthouse_centre().x
	if x < lx:
		return RoomsConfig.SIDE_LAND
	if x > lx:
		return RoomsConfig.SIDE_SEA
	return ""


## LT-211 §2 (owner, LT-220 Q1 "hex steps"): the band cell an annex of `side` would take now:
## the free band cell of that side (any side for "any") with the fewest grid steps to any
## lighthouse cell; ties by lower row, then lower column (band_cells is in ascending index,
## which is row-major, so the first minimum wins). (-1, -1) when none is free (also on a
## v1/v2 map, which has no band).
func annex_cell(side: String) -> Vector2i:
	var taken := {}
	for id: String in _state.rooms:
		var slot: Variant = _state.rooms[id]
		if slot is Vector2i:
			taken[slot] = true
	var grid := _state.map.grid
	var lights := _state.map.lighthouse_cells()
	var best := Vector2i(-1, -1)
	var best_steps := -1
	for c in _state.map.band_cells():
		if taken.has(c):
			continue
		if side != RoomsConfig.SIDE_ANY and band_side(c) != side:
			continue
		var s := -1
		for l in lights:
			var d := grid.steps(c, l)
			if s < 0 or d < s:
				s = d
		if best_steps < 0 or s < best_steps:
			best = c
			best_steps = s
	return best


## The slot room `id` would take now: the lowest free floor index >= 1 (int; LT-223: unique
## after a same-day sell_room) for a floor room, the annex
## cell (Vector2i, (-1, -1) when none is free) for an annex; its slot when already built;
## null with rooms off or an unknown id.
func room_slot(id: String) -> Variant:
	if _state.rooms.has(id):
		return _state.rooms[id]
	var room := room_def(id)
	if room == null:
		return null
	if room.slot == RoomsConfig.SLOT_ANNEX:
		return annex_cell(room.side)
	if room.slot == RoomsConfig.SLOT_FLOOR:
		var taken := {}
		for r: String in _state.rooms:
			if _config.rooms.rooms[r].slot == RoomsConfig.SLOT_FLOOR:
				taken[_state.rooms[r]] = true
		var i := 1
		while taken.has(i):
			i += 1
		return i
	return 0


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


## The built rooms, id -> slot (a copy; empty with rooms off).
func rooms_built() -> Dictionary:
	return _state.rooms.duplicate()


## Whether build_room(id) would be applied now; OK or the first failing reason in this
## order: OUTCOME_REACHED, UNKNOWN_ROOM (rooms off or no such room), ALREADY_BUILT,
## ROOM_NEEDS, NO_FREE_SLOT (floors full; no free band cell of its side), NOT_ENOUGH_GOLD,
## NOT_BUILD_PHASE (at night, day_only, last). The sanity cap is not checked (as for a
## tower). Changes nothing.
func can_build_room(id: String) -> SimCommand.CommandResult:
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
	if room.slot == RoomsConfig.SLOT_FLOOR and floors_used() >= floor_slots():
		return SimCommand.CommandResult.NO_FREE_SLOT
	if room.slot == RoomsConfig.SLOT_ANNEX and annex_cell(room.side) == Vector2i(-1, -1):
		return SimCommand.CommandResult.NO_FREE_SLOT
	if _state.gold < room.cost:
		return SimCommand.CommandResult.NOT_ENOUGH_GOLD
	return _ctx.day_only()


## Player command (LT-211 §3.1, day only): builds room `id` for its cost on room_slot(id).
## Logs [tick, "build_room", id]; emits ROOM_BUILT (id 0) {room, floor | cell, cost}, then
## GOLD_CHANGED "room" (id 0); a sanity_reserve then lowers the cap (SANITY_CAP_CHANGED
## "room", a cap taken to 0 starts MADNESS). The room's opens and people apply at once.
func build_room(id: String) -> SimCommand.CommandResult:
	var result := can_build_room(id)
	if result != SimCommand.CommandResult.OK:
		return result
	var room := room_def(id)
	var slot: Variant = room_slot(id)
	_state.rooms[id] = slot
	_state.rooms_today[id] = true  # LT-223: sellable for a full refund until dawn
	_ctx.log_command([_state.tick, "build_room", id])
	var data := {"room": id, "cost": room.cost}
	data["cell" if slot is Vector2i else "floor"] = slot
	_ctx.emit(SimEvent.Type.ROOM_BUILT, 0, data)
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
## roundi(cost x economy.same_day_refund_ratio) (LT-169, the tower rule) and frees its slot.
## Logs [tick, "sell_room", id]; emits ROOM_SOLD (id 0) {room, floor | cell, refund}, then
## GOLD_CHANGED "sell_room" (id 0); a sanity_reserve then raises the cap back
## (SANITY_CAP_CHANGED "sell_room"). Men already hired stay in the reserve.
func sell_room(id: String) -> SimCommand.CommandResult:
	var result := can_sell_room(id)
	if result != SimCommand.CommandResult.OK:
		return result
	var room := room_def(id)
	var slot: Variant = _state.rooms[id]
	var refund := roundi(room.cost * _config.economy.same_day_refund_ratio)
	_state.rooms.erase(id)
	_state.rooms_today.erase(id)
	_ctx.log_command([_state.tick, "sell_room", id])
	var data := {"room": id, "refund": refund}
	data["cell" if slot is Vector2i else "floor"] = slot
	_ctx.emit(SimEvent.Type.ROOM_SOLD, 0, data)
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
