class_name RoomText
extends RefCounted
## LT-223 (§2, §3.2-3.3): player-facing text for rooms: the effect line, the slot tag, a
## refused build_room / sell_room, "Needs: <room>" for a locked tower or branch, the People
## beds line. Presentation only; static, no nodes. Rooms come from GameConfig.rooms.

## Slot tag of a build-list row: FLOOR / LAND / SEA / ANNEX ("any" side).
static func slot_tag(room: RoomsConfig.Room) -> String:
	if room.slot == RoomsConfig.SLOT_FLOOR:
		return "FLOOR"
	if room.slot == RoomsConfig.SLOT_BUILT_IN:
		return "BUILT IN"
	return "ANNEX" if room.side == RoomsConfig.SIDE_ANY else room.side.to_upper()


## Player name of an `opens` target: "Harpooner" for a tower, "Rifleman L3 Marksman" for a
## branch; the raw target when the config does not know it.
static func target_name(config: GameConfig, target: String) -> String:
	if target.begins_with(RoomsConfig.TOWER_PREFIX):
		var def: TowerDef = config.towers.get(target.trim_prefix(RoomsConfig.TOWER_PREFIX))
		return def.name if def != null else target
	var parts := target.trim_prefix(RoomsConfig.BRANCH_PREFIX).split(".")
	var tdef: TowerDef = config.towers.get(parts[0]) if parts.size() == 2 else null
	if tdef == null or not tdef.branches.has(parts[1]):
		return target
	return "%s L3 %s" % [tdef.name, tdef.branches[parts[1]].name]


## The room's effect, one line: "opens Harpooner, + Harpooners: 4 beds, +1 at dawn",
## "night luck ×1.8", "sanity cap -5"; "" for a room with no effect.
static func effect(config: GameConfig, room: RoomsConfig.Room) -> String:
	var parts: PackedStringArray = []
	for target in room.opens:
		parts.append("opens " + target_name(config, target))
	if room.people != null:
		parts.append("+ %s: %s" % [kind_name(config, room.people.kind),
			beds_text(room.people.beds, room.people.arrive)])
	if room.night_luck > 0.0:
		parts.append("night luck ×" + TowerText.fmt(room.night_luck))
	if room.sanity_reserve > 0.0:
		parts.append("sanity cap -" + TowerText.fmt(room.sanity_reserve))
	return ", ".join(parts)


## "4 beds, +1 at dawn".
static func beds_text(beds: int, arrive: int) -> String:
	return "%d beds, +%d at dawn" % [beds, arrive]


## Plural name of crew kind `kind` ("Harpooners"); the tower name when crew is off.
static func kind_name(config: GameConfig, kind: String) -> String:
	if config.crew_on() and config.crew.crews.has(kind):
		return config.crew.crews[kind].name
	var def: TowerDef = config.towers.get(kind)
	return def.name if def != null else kind


## The first room in `room.needs` not in `built` (room id -> slot), "" when none.
static func first_missing(room: RoomsConfig.Room, built: Dictionary) -> String:
	for n in room.needs:
		if not built.has(n):
			return n
	return ""


## Why build_room(room) is refused (§2): "Needs: Shooting range", "No free floor: upgrade the
## beam" ("No free floor" when no beam upgrade adds one), "No free land rock", "Not enough
## gold", "By day only"; anything else from CommandText. `level` is the lighthouse level now.
static func build_refusal(config: GameConfig, room: RoomsConfig.Room,
		r: SimCommand.CommandResult, built: Dictionary, level: int) -> String:
	match r:
		SimCommand.CommandResult.ROOM_NEEDS:
			var miss := first_missing(room, built)
			return "Needs: " + (config.rooms.rooms[miss].name if miss != "" else "another room")
		SimCommand.CommandResult.NO_FREE_SLOT:
			if room.slot == RoomsConfig.SLOT_FLOOR:
				return "No free floor: upgrade the beam" if more_floors_later(config, level) \
					else "No free floor"
			if room.side == RoomsConfig.SIDE_ANY:
				return "No free rock"
			return "No free %s rock" % room.side
		SimCommand.CommandResult.NOT_ENOUGH_GOLD:
			return "Not enough gold"
		SimCommand.CommandResult.NOT_BUILD_PHASE:
			return "By day only"
	return capitalized(CommandText.reason(r))


## Why sell_room is refused: "In use: Harpooner, Library" (ROOM_IN_USE, owner Q2), else the
## CommandText reason.
static func sell_refusal(r: SimCommand.CommandResult, users: PackedStringArray) -> String:
	if r == SimCommand.CommandResult.ROOM_IN_USE and not users.is_empty():
		return "In use: " + ", ".join(users)
	return capitalized(CommandText.reason(r))


## Whether a beam upgrade above lighthouse level `level` adds a floor slot.
static func more_floors_later(config: GameConfig, level: int) -> bool:
	var top := config.economy.beam.levels.size() - 1
	return level < top and config.rooms.floor_slots_at(top) > config.rooms.floor_slots_at(level)


## Floor slots at the top beam level: the cut-away's floor rows.
static func max_floors(config: GameConfig) -> int:
	return config.rooms.floor_slots_at(config.economy.beam.levels.size() - 1)


## The beam level (1-based, "L3") whose upgrade opens floor row `k`; 0 when none does.
static func floor_opens_at(config: GameConfig, k: int) -> int:
	for level in config.economy.beam.levels.size():
		if config.rooms.floor_slots_at(level) >= k:
			return level + 1
	return 0


## LT-223 §3.2-3.3: "Needs: Watch gallery" for a locked tower / branch target (its openers'
## names, " or " between them); "" when no room opens it.
static func needs_for_target(config: GameConfig, target: String) -> String:
	var names: PackedStringArray = []
	for id in config.rooms.openers_of(target):
		names.append(config.rooms.rooms[id].name)
	return "" if names.is_empty() else "Needs: " + " or ".join(names)


## People line for crew kind `kind`: "beds 4, +1 at dawn" summed over the built rooms whose
## people are of that kind, or "no room: cannot hire" when none is built.
static func people_line(config: GameConfig, built: Dictionary, kind: String) -> String:
	var beds := 0
	var arrive := 0
	for id: String in built:
		var room: RoomsConfig.Room = config.rooms.rooms.get(id)
		if room != null and room.people != null and room.people.kind == kind:
			beds += room.people.beds
			arrive += room.people.arrive
	if beds == 0:
		return "no room: cannot hire"
	return "beds %d, +%d at dawn" % [beds, arrive]


static func capitalized(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)
