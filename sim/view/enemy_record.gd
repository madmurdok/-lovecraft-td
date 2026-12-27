class_name EnemyRecord
extends RefCounted
## LT-85 §3.1: a read-only copy of one live enemy for presentation, built by
## Simulation.snapshot(). Holds no SimEnemy and has no is_fake / status field: every field is
## the same for a real enemy and a fake of the same kind on the same tick (LT-12), so a
## presentation script cannot tell them apart. Fields are read-only by contract.

## LT-261: the least sideways change (cells) over the route from one cell behind to one cell
## ahead that turns the figure; a hex column's half-cell zigzag stays under it.
const FACE_MIN_DX := 0.6

var id: int
var def: EnemyDef  ## shared immutable config (name, flying, traits, base armor)
var hp: float
var max_hp: float
var speed: float  ## cells/s this tick: the units it moves by (wave multiplier, slows, madness)
var base_speed: float  ## cells/s with the wave multiplier, no per-tick modifiers
var armor: float  ## effective armor, the apply_damage formula: max(0, def.armor + bonus)
var markers: PackedStringArray  ## SimEnemy.markers() at build time
var madness_buffed: bool  ## got the MADNESS buff this tick (SimEnemy.madness_buffed, slot 2)
var lit: bool
var revealed: bool  ## a revealed fake (LT-12): a game rule, shown on the board
var prev_distance: int  ## route distance before the last tick's move (interpolation)
var distance: int
var pos: Vector2  ## cell units at alpha 1 (= position(1.0))
var _route: SimRoute  ## shared immutable route; read only by position()


## Same as EnemyRecord.new(e).
static func from_enemy(e: SimEnemy) -> EnemyRecord:
	return EnemyRecord.new(e)


## The only code that reads a live SimEnemy for presentation; `e` null leaves a blank record.
## Built in _init so the field writes are member writes, not named sets (LT-85/S15: the
## snapshot builds one per live enemy every tick).
func _init(e: SimEnemy = null) -> void:
	if e == null:
		return
	id = e.id
	def = e.def
	hp = e.hp
	max_hp = e.max_hp
	var units := e.base_units_per_tick
	speed = roundi(units * e.speed_mult) * float(SimTime.TICK_RATE) / SimTime.UNITS_PER_CELL
	base_speed = units * float(SimTime.TICK_RATE) / SimTime.UNITS_PER_CELL
	armor = maxf(0.0, def.armor + e.armor_bonus)
	markers = e.markers()
	madness_buffed = e.madness_buffed
	lit = e.lit
	revealed = e.revealed
	prev_distance = e.prev_distance
	distance = e.distance
	_route = e.route
	pos = _route.position_at(distance)


## Position in cell units between the last two ticks by `alpha` (0..1): the exact
## Simulation.enemy_position formula (along the route, not a straight lerp).
func position(alpha: float) -> Vector2:
	return _route.position_at(roundi(lerpf(float(prev_distance), float(distance), alpha)))


## LT-261: the side it walks toward, -1 = left, 1 = right, read off the route (a push back does
## not turn it). `last` is the side it was drawn with before (0 = first draw): kept while the
## route goes up or down. On a first draw there it is the side of the next sideways stretch.
func facing(last: int) -> int:
	if _route == null:
		return last if last != 0 else -1
	var step := SimTime.UNITS_PER_CELL
	var dx := _route.position_at(distance + step).x - _route.position_at(distance - step).x
	if absf(dx) >= FACE_MIN_DX:
		return 1 if dx > 0.0 else -1
	if last != 0:
		return last
	var x := _route.position_at(distance).x
	for d in range(distance + step, _route.length + step, step):
		dx = _route.position_at(d).x - x
		if absf(dx) >= FACE_MIN_DX:
			return 1 if dx > 0.0 else -1
	return -1
