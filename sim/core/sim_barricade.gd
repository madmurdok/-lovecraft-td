class_name SimBarricade
extends RefCounted
## LT-176 (LT-18 §3): a barricade on a channel cell. Built, repaired and removed by day
## (BarricadeSystem); at night ground walkers stop before it and breach it. Its HP fraction
## scales its route and flood weight. Removed from state.barricades the moment it breaks.

var id: int  ## shared entity id counter (SimState.next_id)
var cell: Vector2i
var hp: float
var max_hp: float
var build_tick: int
## LT-169 rule: built this day, removed at the same-day refund ratio; cleared at dawn.
var built_today := false
