class_name GenMap
extends RefCounted
## LT-130: a generated (or fixture) map v2: a grid, one LT-18 §2 terrain kind per cell, the
## entries and L, plus generator-only extras for the viewer (pockets, loop links, trunk, Rq).
## Not a MapDef: today's MapDef parses one non-forking path; LT-109's MapDef v2 reads
## to_map_dict() and the Terrain enum moves there. Per-cell data is indexed by grid.index.

## LT-18 §2 terrain kinds; LEGEND[kind] is the map text character.
enum Terrain {SEA, CHANNEL, ISLAND, ROCK, ENTRY, LIGHTHOUSE}

const LEGEND := "~#.^SL"
const NO_CELL := Vector2i(-1048576, -1048576)  ## "no cell": outside any board

var grid: GridTopology
var width := 0
var height := 0
var terrain := PackedByteArray()  ## Terrain per grid.index
var entries: Array[Vector2i] = []  ## ascending grid.index
var lighthouse := NO_CELL
## Generator extras (empty for fixtures, LT-141): each pocket's cells, mouth side first (the
## node it opens from is not included); required loop ends as flat (from, to) pairs of node
## cells; the cell of the funnel node F next to the trunk; the trunk cells from L to F; per
## grid.index 1 on the required network Rq (the viewer's shade); how many entries were drawn
## (S2 check); and
## "<code>: <detail>" when the layout stopped early (S1, S4, S5, S6, S7), else "".
var pockets: Array = []  ## of Array[Vector2i]
var links: Array[Vector2i] = []
var funnel := NO_CELL
var trunk: Array[Vector2i] = []
var required := PackedByteArray()
var entries_drawn := 0
var layout_error := ""
## LT-168 two-front maps: the flag (§2.1; the side of a cell is derived from it, never stored),
## then per side (west, east) the F cell and the trunk cells L -> F. `funnel` is then the east F
## and `trunk` the west trunk followed by the east one. Empty on one-front maps.
var two_front := false
var funnels: Array[Vector2i] = []
var trunks: Array = []  ## of Array[Vector2i]
## LT-228 (LT-210 §3): the ground level 0-9 per grid.index; empty = a map without heights
## (every preset before `spit`). A map with levels is written as map v3 (to_map_dict) and
## holds the 4-cell lighthouse diamond (LighthouseFootprint.of), `lighthouse` being its anchor.
var levels := PackedByteArray()


## A `width` x `height` map of `kind`, all ISLAND; null for an unregistered kind.
static func blank(kind: String, w: int, h: int) -> GenMap:
	var g := GridFactory.make(kind, w, h)
	if g == null:
		return null
	var m := GenMap.new()
	m.grid = g
	m.width = w
	m.height = h
	m.terrain.resize(g.cell_count())
	m.terrain.fill(Terrain.ISLAND)
	return m


## A fixture from text rows in the §2 legend (`~ # . ^ S L`), read like map.json. Null when
## the kind is unknown, the rows are ragged or empty, a character is not in the legend, or
## there is not exactly one L. Entries are the S cells in ascending index.
## LT-228: with `heights` (map v3 digit rows, same size) the map also gets `levels`, and its
## L cells must be exactly 4 forming the lighthouse diamond (`lighthouse` = its anchor); null
## when a heights row is ragged or holds a non-digit.
static func from_rows(kind: String, rows: Array, heights: Array = []) -> GenMap:
	if rows.is_empty() or not (rows[0] is String) or str(rows[0]).is_empty():
		return null
	var w := str(rows[0]).length()
	for row: Variant in rows:
		if not (row is String) or str(row).length() != w:
			return null
	var m := blank(kind, w, rows.size())
	if m == null:
		return null
	var lights: Array[Vector2i] = []
	for c in m.grid.cells():
		var t := m.grid.text_of(c)
		var k := LEGEND.find(str(rows[t.y])[t.x])
		if k < 0:
			return null
		m.terrain[m.grid.index(c)] = k
		if k == Terrain.ENTRY:
			m.entries.append(c)
		elif k == Terrain.LIGHTHOUSE:
			m.lighthouse = c
			lights.append(c)
	if heights.is_empty():
		if lights.size() != 1:
			return null
	else:
		m.lighthouse = LighthouseFootprint.anchor(m.grid, lights)
		if m.lighthouse == NO_CELL or heights.size() != rows.size():
			return null
		m.levels.resize(m.grid.cell_count())
		for c in m.grid.cells():
			var t := m.grid.text_of(c)
			var row: Variant = heights[t.y]
			if not (row is String) or str(row).length() != w:
				return null
			var d := "0123456789".find(str(row)[t.x])
			if d < 0:
				return null
			m.levels[m.grid.index(c)] = d
	m.entries_drawn = m.entries.size()
	return m


func kind_at(cell: Vector2i) -> int:
	return terrain[grid.index(cell)]


func set_kind(cell: Vector2i, k: int) -> void:
	terrain[grid.index(cell)] = k


## Ground units walk it: CHANNEL, ENTRY, LIGHTHOUSE (LT-18 §2).
func is_walkable(cell: Vector2i) -> bool:
	var k := kind_at(cell)
	return k == Terrain.CHANNEL or k == Terrain.ENTRY or k == Terrain.LIGHTHOUSE


## LT-229 (LT-210 §5.3): the cells a route ends at: the 4 footprint L cells of a map with
## levels (LighthouseFootprint.of), the one `lighthouse` cell otherwise.
func lighthouse_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if levels.is_empty():
		out.append(lighthouse)
	else:
		out.assign(LighthouseFootprint.of(grid, lighthouse)["lighthouse"])
	return out


## LT-228: the ground level of `cell`, 0 on a map without levels.
func level_at(cell: Vector2i) -> int:
	return 0 if levels.is_empty() else levels[grid.index(cell)]


## LT-228: the highest ground level (TOP), 0 on a map without levels.
func top_level() -> int:
	var top := 0
	for h in levels:
		top = maxi(top, h)
	return top


## LT-228: the levels as map v3 `heights` text, one digit string per text row; empty without
## levels.
func height_rows() -> PackedStringArray:
	var out := PackedStringArray()
	if levels.is_empty():
		return out
	var line := ""
	for c in grid.cells():
		line += str(levels[grid.index(c)])
		if grid.text_of(c).x == width - 1:
			out.append(line)
			line = ""
	return out


## A tower may stand on it: ISLAND only.
func is_buildable(cell: Vector2i) -> bool:
	return kind_at(cell) == Terrain.ISLAND


## The map text, one string per text row (cells() is row-major in text order).
func rows() -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for c in grid.cells():
		line += LEGEND[terrain[grid.index(c)]]
		if grid.text_of(c).x == width - 1:
			out.append(line)
			line = ""
	return out


## The map.json shape (`version` 2, `width`, `height`, `grid`, `rows`) LT-109's MapDef v2
## parses. A two-front map adds "two_front": true (LT-168 §2.1); a one-front map has no such
## key. LT-190: carries "version": 2, so a generated map loads as MapDef as is.
## LT-228 (LT-210 §2.3): a map with levels is written as `"version": 3` with `heights` and the
## `footprint` around `lighthouse` (LighthouseFootprint.of, text coords); no `rift_cells` (the
## generator places none: the band rule applies).
func to_map_dict() -> Dictionary:
	var out := {"version": 2, "width": width, "height": height, "grid": grid.kind(),
		"rows": Array(rows())}
	if two_front:
		out["two_front"] = true
	if not levels.is_empty():
		out["version"] = 3
		out["heights"] = Array(height_rows())
		var fp := LighthouseFootprint.of(grid, lighthouse)
		var written := {}
		for key in LighthouseFootprint.KEYS:
			var cells: Array = []
			for c: Vector2i in fp[key]:
				var t := grid.text_of(c)
				cells.append([t.x, t.y])
			written[key] = cells
		out["footprint"] = written
	return out


## LT-168 §1.1: the spine column (text x) of a two-front map, -1 on a one-front one.
@warning_ignore("integer_division")
func spine_x() -> int:
	return width / 2 if two_front else -1


## LT-168 §1.1: the side of `cell`, sign(text x - spine): -1 west (land), 1 east (sea), 0 on the
## spine; always 0 on a one-front map.
func side_of(cell: Vector2i) -> int:
	if not two_front:
		return 0
	return signi(grid.text_of(cell).x - spine_x())


## Every pocket cell, in ascending grid.index.
func pocket_cells() -> Array[Vector2i]:
	var idx := PackedInt64Array()
	for pocket: Array in pockets:
		for c: Vector2i in pocket:
			idx.append(grid.index(c))
	idx.sort()
	var out: Array[Vector2i] = []
	for i in idx:
		out.append(grid.cells()[i])
	return out


## The text the digest hashes: kind, size, rows, entries and pocket cells as text coords in
## ascending grid.index. The seed is not part of it (it names the map, not how it was found).
## LT-228: a map with levels appends "|H:" and its height rows, so a map without them (every
## older preset) keeps its digest.
func canonical() -> String:
	var text := "mapv2|%s|%dx%d|%s|E:%s|P:%s" % [grid.kind(), width, height, "\n".join(rows()),
		_coords(entries), _coords(pocket_cells())]
	if not levels.is_empty():
		text += "|H:%s" % "\n".join(height_rows())
	return text


## sha256 of canonical(), hex.
func digest() -> String:
	return canonical().sha256_text()


func _coords(cells: Array[Vector2i]) -> String:
	var parts := PackedStringArray()
	for c in cells:
		var t := grid.text_of(c)
		parts.append("%d,%d" % [t.x, t.y])
	return ";".join(parts)
