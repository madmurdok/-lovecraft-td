class_name MapDef
extends RefCounted
## map.json: the grid and its single enemy path (design note LT-4 §3.1).
## Legend: "." buildable, "#" path, "~" water, "S" path start, "L" lighthouse (path end).
## The path is derived by walking from S through neighbouring path cells to L (the grid's
## neighbours: 4 on square). The topology comes from GridFactory (LT-108).
## LT-109: the walk is also route DEFAULT_ROUTE ("main"), the one route id of a v1 map;
## route_provider() is the sim's route source (RouteSystem), so a later map version (LT-18)
## only changes which provider it returns.
## LT-170 (LT-18 §2, LT-168 I1): `"version": 2` reads the map v2 legend `~ # . ^ S L`
## (SEA, CHANNEL, ISLAND, ROCK, ENTRY, LIGHTHOUSE): any number (>= 1) of S entries, a channel
## network that may fork and loop, and a connectivity check (every entry reaches L) instead
## of the single-walk derivation. Kinds keep today's values (SEA = WATER, CHANNEL/ENTRY/L =
## PATH, ISLAND = BUILDABLE) plus ROCK. Entry i (ascending grid.index) gets route id
## route_ids[i] = "entry_<i+1>"; its cells come from the field provider (LT-172), so a v2 map
## holds no authored `path` or `routes`. Without `version` (or with 1) the map is v1 and
## parses exactly as before.
## LT-172: route_provider() of a v2 map is a FieldRouteProvider over the PATH cells (`#`, `S`,
## `L`) toward L, entry i starting route_ids[i]; a v1 map keeps its FixedRouteProvider.
## LT-190 (LT-168 §2.1): `"two_front": true` (v2 only) splits the map at the spine column
## (width / 2, all `^` except L): S west of it are land entries, S east of it sea entries.
## Entries are the land ones then the sea ones (each in ascending grid.index), route ids
## `land_1..k` then `sea_1..m`, so entries[i] <-> route_ids[i] still holds. A one-front v2 map
## keeps `entry_<i+1>` in ascending grid.index.
## LT-228 (LT-210 §2.3, §5): `"version": 3` is a two-front hex v2 map plus authored data:
## `heights` (a digit per cell, the ground level; `~` at 0), `footprint` (the 4-cell lighthouse
## diamond, its two path pairs and its rock band, written out and checked against the fixed
## rule LighthouseFootprint.of) and optional `rift_cells`. The 4 `L` cells must form the diamond; its
## anchor (the west cell of the middle row) is `lighthouse`, so v1/v2 code paths keep one cell.
## The sim still routes to the anchor (the goal set is LT-234).

enum Kind {BUILDABLE, PATH, WATER, ROCK}

const FIELDS := ["width", "height", "rows", "grid", "version", "two_front", "heights",
	"footprint", "rift_cells"]
## LT-228: the keys only a v3 map may hold.
const V3_FIELDS: PackedStringArray = ["heights", "footprint", "rift_cells"]
const DEFAULT_ROUTE := "main"  ## LT-109: the route id of a v1 map's single S ... L walk
const ENTRY_ROUTE_PREFIX := "entry_"  ## LT-170: v2 route id of entry i is "entry_<i+1>"
const MAX_VERSION := 3
## LT-190: the fronts of a two-front map, the one list (WavesConfig, EnemyDef read it).
const FRONTS: PackedStringArray = ["land", "sea"]
const LAND_ROUTE_PREFIX := "land_"  ## LT-190: route id of land entry i is "land_<i+1>"
const SEA_ROUTE_PREFIX := "sea_"  ## LT-190: route id of sea entry i is "sea_<i+1>"
const KIND_OF := {".": Kind.BUILDABLE, "#": Kind.PATH, "~": Kind.WATER, "S": Kind.PATH,
	"L": Kind.PATH}
## LT-170: the v2 legend (LT-18 §2): v1's characters plus "^" ROCK.
const KIND_OF_V2 := {".": Kind.BUILDABLE, "#": Kind.PATH, "~": Kind.WATER, "S": Kind.PATH,
	"L": Kind.PATH, "^": Kind.ROCK}

var width: int  ## >= 1
var height: int  ## >= 1
var version := 1  ## LT-170: map format, 1 (one S ... L walk) or 2 (LT-18 terrain, entries)
var two_front := false  ## LT-190: v2 only; land entries west of the spine, sea entries east
var spawn: Vector2i  ## the S cell (path start, docks); entries[0] on a v2 map
## LT-170: the S cells in ascending grid.index; entries[i]'s route id is route_ids[i].
## [spawn] on a v1 map. LT-190: on a two-front map the land entries, then the sea ones.
var entries: Array[Vector2i] = []
var lighthouse: Vector2i  ## the L cell (path end)
var path: Array[Vector2i] = []  ## S ... L inclusive, in walking order
## LT-109: route id -> its cells (Array[Vector2i], start ... L). Lookup only, never iterated:
## the order is route_ids. A v1 map holds {DEFAULT_ROUTE: path}.
var routes: Dictionary[String, Array] = {}
## LT-109: route ids in pinned order; [0] is the default route. [DEFAULT_ROUTE] on a v1 map.
var route_ids: PackedStringArray = []
var grid: GridTopology  ## cell geometry (LT-77); built by GridFactory; "square" or "hex"
var _kinds: PackedByteArray = []  ## Kind per cell, indexed by grid.index
var _land_ids: PackedStringArray = []  ## LT-190: land route ids in route_ids order
var _sea_ids: PackedStringArray = []  ## LT-190: sea route ids in route_ids order
## LT-228, v3 only (empty below): the ground level per grid.index, the lighthouse cells, the
## path cells (west outer, west inner, east inner, east outer) and the band (ascending index).
var _heights := PackedByteArray()
var _lights: Array[Vector2i] = []
var _band_paths: Array[Vector2i] = []
var _band: Array[Vector2i] = []
## LT-228 (LT-210 §2.3): hand-placed rift candidates of a v3 map, file order; empty = the band
## rule (LT-192). Land PATH cells outside the footprint.
var rift_cells: Array[Vector2i] = []
var _rows_ok := false  ## LT-228: every row read into _kinds (the v3 checks need the kinds)



## LT-182: parses `root` as map.json for a caller that may not name ConfigReader (tools, G17).
## Returns the MapDef, or null with the errors appended to `errors`.
static func parse_root(root: Dictionary, errors: Array[String]) -> MapDef:
	var r := ConfigReader.new("map.json")
	var def := parse(r, root)
	errors.append_array(r.errors)
	return def if r.errors.is_empty() else null


## LT-219: parses `root` for a view of a map being edited (the map editor's board). Returns the
## partly read def whenever the rows read (the def may hold errors: no route ids when a route is
## cut), null otherwise. The game never calls it; it keeps parse / parse_root.
static func parse_for_view(root: Dictionary) -> MapDef:
	var r := ConfigReader.new("map.json")
	var def := parse(r, root)
	return def if def._rows_ok else null


static func parse(r: ConfigReader, root: Dictionary) -> MapDef:
	r.check_keys(root, FIELDS, "")
	var m := MapDef.new()
	var start_errors := r.errors.size()
	m.width = r.req_int(root, "width", "", 1)
	m.height = r.req_int(root, "height", "", 1)
	if root.has("version"):
		m.version = r.as_int(root["version"], "version", 1, MAX_VERSION, 1)
	m.two_front = r.opt_bool(root, "two_front", "", false)
	if m.two_front and m.version < 2:
		r.error("two_front", "needs \"version\": 2")
	for key in V3_FIELDS:
		if root.has(key) and m.version != 3:
			r.error(key, "needs \"version\": 3")
	if m.version == 3 and not m.two_front:
		r.error("two_front", "\"version\": 3 needs \"two_front\": true")
	var grid_kind := r.opt_string(root, "grid", "", "square")
	m.grid = GridFactory.make(grid_kind, m.width, m.height)
	if m.version == 3 and grid_kind != "hex":
		r.error("grid", "\"version\": 3 needs \"grid\": \"hex\" (the lighthouse diamond)")
	if m.grid == null:  # LT-108 F1: report, then go on as square so later checks still run
		var quoted := PackedStringArray()
		for k in GridFactory.kinds():
			quoted.append("\"%s\"" % k)
		r.error("grid", "unknown grid \"%s\" (expected %s)" % [grid_kind, ", ".join(quoted)])
		m.grid = GridFactory.make("square", m.width, m.height)
	var rows: Variant = r.req_array(root, "rows", "")
	if rows == null or r.errors.size() > start_errors:
		return m
	m._read_rows(r, rows)
	if m.version == 3 and m._rows_ok:
		m._read_v3(r, root)
	return m


## Reads the `rows` text into `_kinds`, spawn and lighthouse and derives the path (v1) or
## checks the entries (v2). Text cells map to ids through grid.cell_of_text (LT-108 F6), so a
## hand-set topology works too.
func _read_rows(r: ConfigReader, rows: Array) -> void:
	var start_errors := r.errors.size()
	var legend: Dictionary = KIND_OF_V2 if version >= 2 else KIND_OF
	if rows.size() != height:
		r.error("rows", "expected %d rows (height), got %d" % [height, rows.size()])
	_kinds.resize(grid.cell_count())
	var starts: Array[Vector2i] = []
	var ends: Array[Vector2i] = []
	for y in rows.size():
		var rp := ConfigReader.index("rows", y)
		var n := r.errors.size()
		var row := r.as_string(rows[y], rp)
		if r.errors.size() > n:
			continue
		if row.length() != width:
			r.error(rp, "expected %d characters (width), got %d" % [width, row.length()])
			continue
		for x in row.length():
			var ch := row[x]
			if not legend.has(ch):
				r.error(rp, "unknown character \"%s\" at column %d" % [ch, x])
				continue
			var cell := grid.cell_of_text(x, y)
			if y < height:
				_kinds[grid.index(cell)] = legend[ch]
			if ch == "S":
				starts.append(cell)
			elif ch == "L":
				ends.append(cell)
	if r.errors.size() > start_errors:
		return  # a skipped row may hold S or L; counting them now would mislead
	_rows_ok = true
	if version >= 2:
		_read_entries(r, starts, ends, rows)
		return
	if starts.size() != 1:
		r.error("rows", "expected exactly one S (path start), got %d" % starts.size())
	if ends.size() != 1:
		r.error("rows", "expected exactly one L (lighthouse), got %d" % ends.size())
	if r.errors.size() > start_errors:
		return
	spawn = starts[0]
	lighthouse = ends[0]
	entries = [spawn]
	_derive_path(r)


## LT-170, v2: one L, at least one S; entries in ascending grid.index, one route id each;
## then the connectivity check. route_ids is set only when the map has no error.
## LT-190: a two-front map also checks the spine (L on it, every other cell `^`) and that each
## side has an entry, then orders the land entries before the sea ones.
func _read_entries(r: ConfigReader, starts: Array[Vector2i], ends: Array[Vector2i],
		rows: Array) -> void:
	var n := r.errors.size()
	if starts.is_empty():
		r.error("rows", "expected at least one S (entry), got 0")
	var lights := 4 if version == 3 else 1
	if ends.size() != lights:
		r.error("rows", "expected exactly %s L (lighthouse), got %d"
			% ["4" if lights == 4 else "one", ends.size()])
	if r.errors.size() > n:
		return
	var by_index: Array[Vector2i] = starts.duplicate()
	by_index.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return grid.index(a) < grid.index(b))
	lighthouse = ends[0] if lights == 1 else LighthouseFootprint.anchor(grid, ends)
	if lighthouse == LighthouseFootprint.NO_CELL:
		var t := grid.text_of(ends[0])
		r.error(ConfigReader.index("rows", t.y),
			"the 4 L cells must form the lighthouse diamond (one cell, two side by side below "
			+ "it, one cell below them), got %s" % _texts(ends))
		return
	if version == 3:
		var fp := LighthouseFootprint.of(grid, lighthouse)
		_lights.assign(fp["lighthouse"])
		_band_paths.assign(fp["paths"])
		_band.assign(fp["band"])
	if two_front:
		_check_spine(r, rows)
		var land: Array[Vector2i] = []
		var sea: Array[Vector2i] = []
		for cell in by_index:
			var side := side_of(cell)
			if side < 0:
				land.append(cell)
			elif side > 0:
				sea.append(cell)
		if land.is_empty():
			r.error("rows",
				"two_front needs at least one land entry (S west of column %d)" % spine_x())
		if sea.is_empty():
			r.error("rows",
				"two_front needs at least one sea entry (S east of column %d)" % spine_x())
		if r.errors.size() > n:
			return
		land.append_array(sea)
		by_index = land
	entries = by_index
	spawn = entries[0]
	_check_connected(r)
	if r.errors.size() > n:
		return
	var ids := PackedStringArray()
	if two_front:
		for cell in entries:
			if side_of(cell) < 0:
				_land_ids.append("%s%d" % [LAND_ROUTE_PREFIX, _land_ids.size() + 1])
			else:
				_sea_ids.append("%s%d" % [SEA_ROUTE_PREFIX, _sea_ids.size() + 1])
		ids.append_array(_land_ids)
		ids.append_array(_sea_ids)
	else:
		for i in entries.size():
			ids.append("%s%d" % [ENTRY_ROUTE_PREFIX, i + 1])
	route_ids = ids


## LT-190 (LT-168 §1.1): on a two-front map L stands on the spine column and every other
## spine cell is `^` (ROCK), one error per offending row.
func _check_spine(r: ConfigReader, rows: Array) -> void:
	var spine := spine_x()
	var lt := grid.text_of(lighthouse)
	if lt.x != spine:
		r.error(ConfigReader.index("rows", lt.y),
			"L must be on the spine column %d (two_front), got column %d" % [spine, lt.x])
	for y in rows.size():
		var ch: String = rows[y][spine]
		if ch != "^" and ch != "L":
			r.error(ConfigReader.index("rows", y),
				"spine column %d must be \"^\" or L (two_front), got \"%s\"" % [spine, ch])


## LT-170, v2 connectivity check (LT-18 §10): every entry reaches L through walkable (PATH)
## cells, the grid's neighbours. One flood fill from L; each entry it misses is an error.
## LT-234: from every lighthouse cell (the goal set of the route field).
func _check_connected(r: ConfigReader) -> void:
	var reached := {}
	var frontier: Array[Vector2i] = lighthouse_cells()
	for l in frontier:
		reached[l] = true
	while not frontier.is_empty():
		var cur: Vector2i = frontier.pop_back()
		for nb in _path_neighbours(cur):
			if not reached.has(nb):
				reached[nb] = true
				frontier.append(nb)
	for i in entries.size():
		if not reached.has(entries[i]):
			var t := grid.text_of(entries[i])
			r.error(ConfigReader.index("rows", t.y),
				"S at column %d does not reach L (no channel connects them)" % t.x)


## Walks S -> L and reports forks, dead ends and orphan path cells.
func _derive_path(r: ConfigReader) -> void:
	var n := r.errors.size()
	for end: Array in [["S", spawn], ["L", lighthouse]]:
		var cell: Vector2i = end[1]
		var count := _path_neighbours(cell).size()
		if count != 1:
			var t := grid.text_of(cell)
			r.error(ConfigReader.index("rows", t.y),
				"%s must be a path end (column %d has %d path neighbours, needs 1)"
				% [end[0], t.x, count])
	if r.errors.size() > n:
		return
	for cell in grid.cells():
		if kind_at(cell) == Kind.PATH and _path_neighbours(cell).size() > 2:
			var t := grid.text_of(cell)
			r.error(ConfigReader.index("rows", t.y), "path forks at column %d" % t.x)
	if r.errors.size() > n:
		return
	var visited := {spawn: true}
	var walk: Array[Vector2i] = [spawn]
	var cur := spawn
	while cur != lighthouse:
		var next: Array[Vector2i] = []
		for nb in _path_neighbours(cur):
			if not visited.has(nb):
				next.append(nb)
		var t := grid.text_of(cur)
		if next.size() > 1:
			r.error(ConfigReader.index("rows", t.y), "path forks at column %d" % t.x)
			return
		if next.is_empty():
			r.error(ConfigReader.index("rows", t.y),
				"path from S ends at column %d without reaching L" % t.x)
			return
		cur = next[0]
		visited[cur] = true
		walk.append(cur)
	for cell in grid.cells():
		if kind_at(cell) == Kind.PATH and not visited.has(cell):
			var t := grid.text_of(cell)
			r.error(ConfigReader.index("rows", t.y),
				"path cell at column %d is not on the walk from S to L" % t.x)
	if r.errors.size() == n:
		path = walk
		routes = {DEFAULT_ROUTE: walk}
		route_ids = PackedStringArray([DEFAULT_ROUTE])


## LT-228 (LT-210 §2.3): the v3 keys, after the rows parsed clean. `heights`: `height`
## strings of `width` digits, `~` cells at 0. `footprint`: equal (as cell sets) to
## LighthouseFootprint.of(lighthouse); band cells `^`, path cells `#` (R1-R3, one error per cell).
## `rift_cells` (optional): land PATH cells outside the footprint.
func _read_v3(r: ConfigReader, root: Dictionary) -> void:
	_read_heights(r, root)
	if _lights.is_empty():
		return  # the L cells did not form the diamond: reported already
	_read_footprint(r, root)
	_read_rift_cells(r, root)


func _read_heights(r: ConfigReader, root: Dictionary) -> void:
	var rows: Variant = r.req_array(root, "heights", "")
	if rows == null:
		return
	var n := r.errors.size()
	if rows.size() != height:
		r.error("heights", "expected %d rows (height), got %d" % [height, rows.size()])
		return
	var out := PackedByteArray()
	out.resize(grid.cell_count())
	for y in rows.size():
		var rp := ConfigReader.index("heights", y)
		var m := r.errors.size()
		var row := r.as_string(rows[y], rp)
		if r.errors.size() > m:
			continue
		if row.length() != width:
			r.error(rp, "expected %d characters (width), got %d" % [width, row.length()])
			continue
		for x in row.length():
			var ch := row[x]
			if not "0123456789".contains(ch):
				r.error(rp, "expected a digit 0-9 at column %d, got \"%s\"" % [x, ch])
				continue
			var cell := grid.cell_of_text(x, y)
			out[grid.index(cell)] = ch.to_int()
			if kind_at(cell) == Kind.WATER and ch != "0":
				r.error(rp, "sea cell at column %d must be at level 0, got %s" % [x, ch])
	if r.errors.size() == n:
		_heights = out


func _read_footprint(r: ConfigReader, root: Dictionary) -> void:
	var fp: Variant = r.req_object(root, "footprint", "")
	if fp == null:
		return
	r.check_keys(fp, Array(LighthouseFootprint.KEYS), "footprint")
	var want := LighthouseFootprint.of(grid, lighthouse)
	for key in LighthouseFootprint.KEYS:
		var path := "footprint.%s" % key
		var got: Variant = _read_cells(r, fp, key, path)
		if got == null:
			continue
		var expected: Array = want[key]
		for c: Vector2i in expected:
			if not got.has(c):
				r.error(path, "missing %s (the rule puts it there)" % _text(c))
		for c: Vector2i in got:
			if not expected.has(c):
				r.error(path, "%s is not a %s cell of the rule" % [_text(c), key])
	for c in _band:
		var t := grid.text_of(c)
		if kind_at(c) != Kind.ROCK:
			r.error(ConfigReader.index("rows", t.y),
				"band cell at column %d must be \"^\" (rock), it is not" % t.x)
	for c in _band_paths:
		var t := grid.text_of(c)
		if _char_at(root, t) != "#":
			r.error(ConfigReader.index("rows", t.y),
				"footprint path cell at column %d must be \"#\", got \"%s\""
				% [t.x, _char_at(root, t)])


func _read_rift_cells(r: ConfigReader, root: Dictionary) -> void:
	if not root.has("rift_cells"):
		return
	var got: Variant = _read_cells(r, root, "rift_cells", "rift_cells")
	if got == null:
		return
	var n := r.errors.size()
	for i in got.size():
		var c: Vector2i = got[i]
		var ip := ConfigReader.index("rift_cells", i)
		if kind_at(c) != Kind.PATH or _lights.has(c):
			r.error(ip, "%s must be a PATH cell (\"#\" or \"S\")" % _text(c))
		elif side_of(c) >= 0:
			r.error(ip, "%s must be on the land side (west of column %d)" % [_text(c), spine_x()])
		elif _in_footprint(c):
			r.error(ip, "%s is within %d of the lighthouse (the band)" % [_text(c), LighthouseFootprint.BAND_STEPS])
	if r.errors.size() == n:
		rift_cells.assign(got)


## `[[x, y], ...]` text coords at root[key] as grid cells, null (with errors) when malformed
## or a cell is off the grid or listed twice.
func _read_cells(r: ConfigReader, root: Dictionary, key: String, path: String) -> Variant:
	if not root.has(key):
		r.error(path, "missing required field")
		return null
	var arr: Variant = root[key]
	if not arr is Array:
		r.error(path, "expected an array of [x, y]")
		return null
	var n := r.errors.size()
	var out: Array[Vector2i] = []
	for i in arr.size():
		var ip := ConfigReader.index(path, i)
		var v: Variant = arr[i]
		if not v is Array or v.size() != 2 or not _is_whole(v[0]) or not _is_whole(v[1]):
			r.error(ip, "expected [x, y] (two integers)")
			continue
		var x := int(v[0])
		var y := int(v[1])
		if x < 0 or x >= width or y < 0 or y >= height:
			r.error(ip, "(%d, %d) is off the map" % [x, y])
			continue
		var c := grid.cell_of_text(x, y)
		if out.has(c):
			r.error(ip, "(%d, %d) is listed twice" % [x, y])
			continue
		out.append(c)
	return out if r.errors.size() == n else null


static func _is_whole(v: Variant) -> bool:
	return v is int or (v is float and float(v) == floorf(v))


func _char_at(root: Dictionary, t: Vector2i) -> String:
	return str(root["rows"][t.y])[t.x]


func _in_footprint(c: Vector2i) -> bool:
	for l in _lights:
		if grid.steps(c, l) <= LighthouseFootprint.BAND_STEPS:
			return true
	return false


func _text(c: Vector2i) -> String:
	var t := grid.text_of(c)
	return "(%d, %d)" % [t.x, t.y]


func _texts(cells: Array[Vector2i]) -> String:
	var parts := PackedStringArray()
	for c in cells:
		parts.append(_text(c))
	return ", ".join(parts)


## LT-228: the ground level of `cell`; 0 on v1/v2 maps and off the grid.
func height_at(cell: Vector2i) -> int:
	if _heights.is_empty() or not grid.contains(cell):
		return 0
	return _heights[grid.index(cell)]


## LT-228: the highest ground level (TOP on the spit map); 0 on v1/v2 maps.
func max_height() -> int:
	var top := 0
	for h in _heights:
		top = maxi(top, h)
	return top


## LT-228: the lighthouse cells (4 on v3, ascending index), [lighthouse] on v1/v2.
func lighthouse_cells() -> Array[Vector2i]:
	if _lights.is_empty():
		var one: Array[Vector2i] = [lighthouse]
		return one
	return _lights.duplicate()


## LT-228: the board point at the middle of the lighthouse cells (the mean of their
## GridTopology.centre); the cell centre of `lighthouse` on v1/v2.
func lighthouse_centre() -> Vector2:
	var sum := Vector2.ZERO
	var cells := lighthouse_cells()
	for c in cells:
		sum += grid.centre(c)
	return sum / cells.size()


## LT-228: the band cells (rock ring around the lighthouse), ascending index; empty on v1/v2.
func band_cells() -> Array[Vector2i]:
	return _band.duplicate()


## LT-228: the 4 path cells through the band (west outer, west inner, east inner, east
## outer); empty on v1/v2.
func band_paths() -> Array[Vector2i]:
	return _band_paths.duplicate()


## LT-109: the route source of this map. A v1 map's routes are fixed (authored). A v2 map
## (LT-170) gets a field provider (LT-172): the walk toward L from each entry, recomputed per
## call of the provider, so `routes` / `path` stay empty on v2.
func route_provider() -> RouteProvider:
	if version >= 2:
		return FieldRouteProvider.new(grid, lighthouse_cells(), walk_mask(), entries, route_ids,
			SimTime.UNITS_PER_CELL)
	return FixedRouteProvider.new(routes, route_ids)


## LT-172: 1 per walkable cell index (Kind.PATH: `#`, `S`, `L`), 0 for ISLAND, ROCK, SEA.
## LT-176: public, the barricade base field (BarricadeSystem) reads it too.
func walk_mask() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(_kinds.size())
	for i in _kinds.size():
		out[i] = 1 if _kinds[i] == Kind.PATH else 0
	return out


func _path_neighbours(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for nb in grid.neighbours(cell):
		if kind_at(nb) == Kind.PATH:
			out.append(nb)
	return out


## Out-of-bounds cells read as water.
func kind_at(cell: Vector2i) -> Kind:
	if not grid.contains(cell):
		return Kind.WATER
	return _kinds[grid.index(cell)] as Kind


## LT-190: the spine column (text x) of a two-front map, -1 on a one-front one
## (as GenMap.spine_x).
@warning_ignore("integer_division")
func spine_x() -> int:
	return width / 2 if two_front else -1


## LT-190: the side of `cell`, sign(text x - spine): -1 west (land), 1 east (sea), 0 on the
## spine; always 0 on a one-front map (as GenMap.side_of).
func side_of(cell: Vector2i) -> int:
	if not two_front:
		return 0
	return signi(grid.text_of(cell).x - spine_x())


## LT-190: the route ids of `side` ("land" or "sea") in route_ids order; every route id on a
## one-front map.
func side_route_ids(side: String) -> PackedStringArray:
	if not two_front:
		return route_ids
	if side == FRONTS[0]:
		return _land_ids
	if side == FRONTS[1]:
		return _sea_ids
	return PackedStringArray()


## LT-190: "land" or "sea", the side of route `id`; "" on a one-front map or for an unknown id.
func route_side(id: String) -> String:
	if not two_front:
		return ""
	if _land_ids.has(id):
		return FRONTS[0]
	if _sea_ids.has(id):
		return FRONTS[1]
	return ""


## The lighthouse cell is a path cell, so it is never buildable.
func is_buildable(cell: Vector2i) -> bool:
	return kind_at(cell) == Kind.BUILDABLE
