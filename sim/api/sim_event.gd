class_name SimEvent
extends RefCounted
## A one-shot fact the sim reports to scenes and tests (design note LT-4 §2).

## New types are appended so existing values never change.
enum Type {SPAWNED, LEAKED, DIED, OUTCOME, TOWER_BUILT, TOWER_SOLD, GOLD_CHANGED, SHOT,
		BUILD_STARTED, WAVE_STARTED, WAVE_CLEARED, SANITY_CHANGED, SANITY_STATE_CHANGED,
		FAKE_DISSOLVED, TOWER_UPGRADED, TARGET_PRIORITY_SET,
		## LT-23 {delta, cap, reason: "build" | "upgrade" | "sell"}; id = the tower
		SANITY_CAP_CHANGED,
		## LT-27 §1.3, id = the token: {token, kind, at, arrive_tick} (same for real and fake);
		## {token} (a ghost token dissolved); {kind, delta, count, reason: "kill" | "sell",
		## token (kill only)}
		RELIC_DROPPED, RELIC_VANISHED, RELICS_CHANGED,
		## LT-30, id 0: {level, beams, cost}; id = the tower: {lit, shadowed} (LT-70: net
		## flags, emitted when either flips); id 0: {ticks, cooldown};
		## id 0: {delta, oil, reason: "buy" | "flare"}
		LIGHTHOUSE_UPGRADED, TOWER_LIT, FLARE_FIRED, OIL_CHANGED,
		## LT-47, id = the blast (SimState.next_blast_id): {tower, def, at, radius, hits}
		## when a fused charge (SHOT {fuse: true, blast}) explodes; hits in id order
		BLAST,
		## LT-52 (P10), id = the ally: {tower, source, at, hp, flying, expires_tick} when
		## spawn_ally places it; {tower, reason: "killed" | "expired" | "dismissed", by
		## (killed only: the enemy id)} when it is gone (removed at the end of the tick)
		ALLY_SUMMONED, ALLY_GONE,
		## LT-117, id = the tower: {from, to, by (the gaunt id), ticks (disabled for)} when a
		## night-gaunt lifts it; to == from when no free cell was found (it stays, disabled)
		TOWER_LIFTED,
		## LT-32 §2.3, id 0: {kind, reserve, delta, reason: "hire" | "build" | "sell" |
		## "deploy" | "dawn" | "arrive" (LT-220: a room's dawn arrivals)} when a crew kind's reserve changes
		CREW_CHANGED,
		## LT-32, id = the post: {kind, cell, crew} when deployed; {kind, cell, reason: "dawn"}
		## when removed (posts never emit TOWER_BUILT / TOWER_SOLD)
		POST_DEPLOYED, POST_REMOVED,
		## LT-172, id 0: {wave, routes: Array[String]} when RouteSystem plans the routes of
		## `wave` at the build start (v2 maps only); routes = the ids Simulation.planned_routes()
		## returns, same order (re-query it for the cells)
		ROUTE_PLANNED,
		## LT-176, id = the barricade: {cell, cost, hp} built; {cell, cost, hp} repaired (hp =
		## max); {cell, refund} removed by day; {cell, by (the enemy id)} broken by a breach
		BARRICADE_BUILT, BARRICADE_REPAIRED, BARRICADE_REMOVED, BARRICADE_BROKEN,
		## LT-179, id 0: {wave, cells: Array[Vector2i] (take order), rise_ticks} when the
		## wave's flood starts to rise (the set frozen at the wave start)
		FLOOD_RISING,
		## LT-179, id 0: {wave, deep_ones: int} at the flood's peak, before the Deep Ones'
		## SPAWNEDs
		FLOOD_PEAK,
		## LT-179, id 0: {wave, cut: bool} when the water is gone; cut = the dawn came before
		## the fall ended
		FLOOD_RECEDED,
		## LT-192, id 0: {wave, cells: Array[Vector2i] (the sites, draw order), wanted: int (the
		## rift block's count; cells.size() < wanted = fewer sites)} when RiftSystem draws the
		## sites of `wave` at the build start, before BUILD_STARTED
		RIFT_PLANNED,
		## LT-192, id 0: {wave, cells: Array[Vector2i], lit: Array[bool], counts:
		## Array[Dictionary] (type -> int, spawns order)} when the wave's rifts open, before the
		## SPAWNEDs of that tick; LT-192/S4: a 0-site wave (cells/lit/counts []) adds route_row:
		## {route: String, counts, lit: false}, the creatures entering on the wave's default route
		RIFT_OPENED,
		## LT-192, id 0: {wave, cut: bool} when the rifts close; cut = the dawn came first
		RIFT_CLOSED,
		## LT-220, id 0: {room, floor: int, cost} for a floor room, {room, cell: Vector2i, cost}
		## for an annex, when build_room places a room
		ROOM_BUILT,
		## LT-223, id 0: {room, floor: int | cell: Vector2i, refund} when sell_room removes a
		## room built today
		ROOM_SOLD}

var type: Type
var tick: int
var id: int  ## entity id; 0 when the event is not about an entity (OUTCOME)
var data: Dictionary


func _init(p_type: Type, p_tick: int, p_id: int, p_data: Dictionary = {}) -> void:
	type = p_type
	tick = p_tick
	id = p_id
	data = p_data


func _to_string() -> String:
	return "%s@%d#%d%s" % [Type.keys()[type], tick, id, data]
