class_name TownWalkerRecord
extends RefCounted
## LT-244 (docs/design/LT-244-innsmouth-town.md §4.1): a read-only copy of one queued town
## walker for presentation, built by Simulation.snapshot(): an enemy walking an Innsmouth street
## toward its land entry, not on the board yet (no id, no HP, not a target, not clickable). Like
## EnemyRecord it has no is_fake field: a real walker and a fake of the same kind look the same
## (a walker is never revealed: it is in no tower's reach). Fields are read-only by contract.

var def: EnemyDef  ## shared immutable config (the enemy look)
var route_id: String  ## the land route it enters (a TownRules town route)
var start_tick: int  ## the tick of its spawn event (at the street's west end)
var due_tick: int  ## the tick it enters the board at the entry (> start_tick)
## The street, cell units, west end -> entry centre (TownRules.street_points with the walk's
## cells); shared, never mutated.
var points := PackedVector2Array()


static func make(p_def: EnemyDef, p_route_id: String, p_start: int, p_due: int,
		p_points: PackedVector2Array) -> TownWalkerRecord:
	var r := TownWalkerRecord.new()
	r.def = p_def
	r.route_id = p_route_id
	r.start_tick = p_start
	r.due_tick = p_due
	r.points = p_points
	return r


## How far along the street it is, 0 (west end) .. 1 (entry centre), at snapshot tick `tick`
## plus the frame's `alpha` (0..1): (tick + alpha - start) / (due - start), clamped.
func progress(tick: int, alpha: float) -> float:
	var span := due_tick - start_tick
	if span <= 0:
		return 1.0
	return clampf((tick + alpha - start_tick) / float(span), 0.0, 1.0)


## Position in cell units at `tick` + `alpha`: `points` lerped by progress (the points are 1
## cell apart on a straight line, so a lerp of the ends is the walk). Vector2.ZERO when empty.
func position(tick: int, alpha: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	return points[0].lerp(points[-1], progress(tick, alpha))


## LT-261: the side it walks toward, -1 = left, 1 = right (EnemyRecord.facing).
func facing() -> int:
	return 1 if not points.is_empty() and points[-1].x > points[0].x else -1
