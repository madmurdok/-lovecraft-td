class_name TownRules
extends RefCounted
## LT-244 (docs/design/LT-244-innsmouth-town.md §4.1, §5): Innsmouth west of text column 0, the
## sim side. Pure static (no RNG, no state). A land enemy on a town route walks `walk_cells`
## cells of street (west end -> entry centre) before it enters the board (SpawnSystem's town
## queue); the view draws the town (TownPlan) and the walkers (SimSnapshot.town_walkers) from
## these answers. Maps where `fits` is false have no town and no walk.

const DEPTH := 3  ## text columns of houses west of column 0 (-DEPTH .. -1); the default walk
const HEATH := 1  ## text columns of bare heath west of the houses
const FIT_CELLS := 1.5  ## cells the land side's zoom-1 fit grows west by (§5)


## True on a two-front hex map with at least one land entry in text column 0.
static func fits(m: MapDef) -> bool:
	if m == null or not m.two_front or m.grid.kind() != "hex":
		return false
	for id in m.side_route_ids(MapDef.FRONTS[0]):
		if is_town_route(m, id):
			return true
	return false


## The street cells a town walker walks before it enters: waves.json `town_walk_cells` when
## given (0 turns the walk off), else DEPTH; 0 on a map where `fits` is false.
static func walk_cells(config: GameConfig) -> int:
	if config == null or not fits(config.map):
		return 0
	if config.waves == null or config.waves.town_walk_cells < 0:
		return DEPTH
	return config.waves.town_walk_cells


## True when `route_id` is a land route of a two-front hex map whose entry is in text column 0.
static func is_town_route(m: MapDef, route_id: String) -> bool:
	if m == null or not m.two_front or m.grid.kind() != "hex":
		return false
	if m.route_side(route_id) != MapDef.FRONTS[0]:
		return false
	var i := m.route_ids.find(route_id)
	if i < 0 or i >= m.entries.size():
		return false
	return m.grid.text_of(m.entries[i]).x == 0


## The street of town route `route_id`, centres in cell units from its west end (text column
## -cells on the entry's row) to the entry centre: cells + 1 points, 1 cell apart on a straight
## line. Empty when the route is not a town route or `cells` <= 0.
static func street_points(m: MapDef, route_id: String, cells := DEPTH) -> PackedVector2Array:
	var out := PackedVector2Array()
	if cells <= 0 or not is_town_route(m, route_id):
		return out
	var entry := m.entries[m.route_ids.find(route_id)]
	var y := m.grid.text_of(entry).y
	for x in range(-cells, 1):
		out.append(m.grid.centre(m.grid.cell_of_text(x, y)))
	return out
