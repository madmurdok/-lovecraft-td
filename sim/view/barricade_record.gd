class_name BarricadeRecord
extends RefCounted
## LT-176 §7: a read-only copy of one barricade for presentation, built by
## Simulation.snapshot(). Holds no SimBarricade. Fields are read-only by contract.

var id: int
var cell: Vector2i
var centre: Vector2  ## cell centre in cell units
var hp: float
var max_hp: float
var built_today: bool


## The only code that reads a live SimBarricade for presentation. `centre` is the cell's
## centre on the sim's grid (passed in: a SimBarricade holds no grid).
static func from_barricade(b: SimBarricade, centre: Vector2) -> BarricadeRecord:
	var r := BarricadeRecord.new()
	r.id = b.id
	r.cell = b.cell
	r.centre = centre
	r.hp = b.hp
	r.max_hp = b.max_hp
	r.built_today = b.built_today
	return r
