class_name TownPlan
extends RefCounted
## LT-244 (docs/design/LT-244-innsmouth-town.md §2.1, §2.3, §5): the town of Innsmouth west of
## text column 0, the presentation side. Pure static, no random draw: a map always draws the same
## town. Shown only where TownRules.fits (a two-front hex map with a land entry in column 0);
## every other map has an empty plan and keeps its bounds.
## Town cells are off-map hex ids (negative text columns): GridTopology's centre / polygon /
## cell_at and CellLook's polygon / tint work on them, `contains` is false, so the sim, picking
## and routes ignore them. Columns -DEPTH .. -1 hold houses, -DEPTH - HEATH .. -DEPTH - 1 heath.

enum Role {STREET, CHURCH, YARD, LOT, HEATH}

const HOUSE_GAP := 0.05  ## cells: every house vertex has x <= x_limit - HOUSE_GAP (§2.3)
const LANE_COL := -2  ## the north-south street (an odd-r column is a connected zigzag)
const CHURCH_COL := -3  ## the church lot: off column -1, so the spire never leans on the board
const YARD_EVERY := 7  ## about one lot in this many is a yard (hashed), besides column -1's
const _SALT_YARD := 11


## The town of `m`: town cell id -> Role. Empty when TownRules.fits(m) is false.
## Rows: every text row whose column-0 cell is not water. STREET: the whole row of each town
## route's entry, and the lane column; CHURCH: one lot of CHURCH_COL nearest the middle row;
## YARD: odd-row column -1 lots (they straddle x = 0) and a hashed one in YARD_EVERY; HEATH the
## outskirts; LOT the rest.
static func of(m: MapDef) -> Dictionary[Vector2i, Role]:
	var out: Dictionary[Vector2i, Role] = {}
	if not TownRules.fits(m):
		return out
	var g := m.grid
	var rows := town_rows(m)
	var street_rows: Dictionary[int, bool] = {}
	for id in m.side_route_ids(MapDef.FRONTS[0]):
		if TownRules.is_town_route(m, id):
			street_rows[g.text_of(m.entries[m.route_ids.find(id)]).y] = true
	var west := -TownRules.DEPTH - TownRules.HEATH
	for y in rows:
		for x in range(west, 0):
			var c := g.cell_of_text(x, y)
			var role := Role.LOT
			if street_rows.has(y) or x == LANE_COL:
				role = Role.STREET
			elif x < -TownRules.DEPTH:
				role = Role.HEATH
			elif x == -1 and (y & 1) == 1:
				role = Role.YARD
			elif posmod(hash([c, _SALT_YARD]), YARD_EVERY) == 0:
				role = Role.YARD
			out[c] = role
	var church := _church_cell(m, rows, out)
	if church != Vector2i.MAX:
		out[church] = Role.CHURCH
	return out


## The text rows of `m` whose column-0 cell is not water, ascending.
static func town_rows(m: MapDef) -> Array[int]:
	var out: Array[int] = []
	for c in m.grid.cells():
		var t := m.grid.text_of(c)
		if t.x == 0 and m.kind_at(c) != MapDef.Kind.WATER:
			out.append(t.y)
	out.sort()
	return out


## The MapDef kind a role stands for in seams and terraces: STREET a road (PATH), every other
## role land (BUILDABLE).
static func kind_of(role: Role) -> int:
	return MapDef.Kind.PATH if role == Role.STREET else MapDef.Kind.BUILDABLE


## The surface height (cells) of town `cell` with `role`: the ground level of column 0 on its
## row times STEP, plus H for a lot, yard or church (land); a street or heath lies at road
## height. TerraceBuilder's own rule, so a lot next to a land cell of equal level has no wall.
static func top_h(m: MapDef, cell: Vector2i, role: Role) -> float:
	var row := m.grid.text_of(cell).y
	var base := m.height_at(m.grid.cell_of_text(0, row)) * TerraceBuilder.STEP
	if role == Role.STREET or role == Role.HEATH:
		return base
	return base + TerraceBuilder.H


## Every town cell's surface height (top_h), for TerraceBuilder and BoardView. Empty without a
## town.
static func heights(m: MapDef, plan: Dictionary[Vector2i, Role]) -> Dictionary[Vector2i, float]:
	var out: Dictionary[Vector2i, float] = {}
	for c in plan:
		out[c] = top_h(m, c, plan[c])
	return out


## The smallest x (cells) over the drawn polygons (`look`, the map's CellLook) of every cell in
## text column 0: no house may reach east of it minus HOUSE_GAP (§2.3). INF without a look.
static func x_limit(m: MapDef, look: CellLook) -> float:
	var lo := INF
	if look == null:
		return lo
	for c in m.grid.cells():
		if m.grid.text_of(c).x != 0:
			continue
		for p in look.polygon(c):
			lo = minf(lo, p.x)
	return lo


## The ground the board texture covers (cells): the map bounds grown west by the whole town
## (DEPTH + HEATH columns, to x = -(DEPTH + HEATH), the heath's west tip) when the town fits,
## else the map bounds. Board3D adds its SUB_MARGIN round this.
static func ground_bounds(m: MapDef) -> Rect2:
	var b := m.grid.bounds()
	if not TownRules.fits(m):
		return b
	var w := float(TownRules.DEPTH + TownRules.HEATH)
	return Rect2(b.position.x - w, b.position.y, b.size.x + w, b.size.y)


## The camera's pan bounds and overview rect (cells, §5): the map bounds grown west by the
## town minus half a cell (so the sea past the heath barely shows) when the town fits, else the
## map bounds. The same at every zoom (LT-240's pinch jump came from zoom-dependent bounds).
static func pan_bounds(m: MapDef) -> Rect2:
	var b := m.grid.bounds()
	if not TownRules.fits(m):
		return b
	var w := float(TownRules.DEPTH + TownRules.HEATH) - 0.5
	return Rect2(b.position.x - w, b.position.y, b.size.x + w, b.size.y)


## The CHURCH_COL lot nearest the middle town row (ties: the northern one), or Vector2i.MAX
## when that column has no lot.
static func _church_cell(m: MapDef, rows: Array[int],
		plan: Dictionary[Vector2i, Role]) -> Vector2i:
	if rows.is_empty():
		return Vector2i.MAX
	var mid := (rows[0] + rows[rows.size() - 1]) * 0.5
	var best := Vector2i.MAX
	var best_d := INF
	for y in rows:
		var c := m.grid.cell_of_text(CHURCH_COL, y)
		if plan.get(c, Role.STREET) == Role.STREET:
			continue
		var d := absf(y - mid)
		if d < best_d:
			best = c
			best_d = d
	return best
