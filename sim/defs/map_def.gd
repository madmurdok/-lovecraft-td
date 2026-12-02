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

enum Kind {BUILDABLE, PATH, WATER, ROCK}

const FIELDS := ["width", "height", "rows", "grid", "version"]
const DEFAULT_ROUTE := "main"  ## LT-109: the route id of a v1 map's single S ... L walk
const ENTRY_ROUTE_PREFIX := "entry_"  ## LT-170: v2 route id of entry i is "entry_<i+1>"
const MAX_VERSION := 2
const KIND_OF := {".": Kind.BUILDABLE, "#": Kind.PATH, "~": Kind.WATER, "S": Kind.PATH,
	"L": Kind.PATH}
## LT-170: the v2 legend (LT-18 §2): v1's characters plus "^" ROCK.
const KIND_OF_V2 := {".": Kind.BUILDABLE, "#": Kind.PATH, "~": Kind.WATER, "S": Kind.PATH,
	"L": Kind.PATH, "^": Kind.ROCK}

var width: int  ## >= 1
var height: int  ## >= 1
var version := 1  ## LT-170: map format, 1 (one S ... L walk) or 2 (LT-18 terrain, entries)
var spawn: Vector2i  ## the S cell (path start, docks); entries[0] on a v2 map
## LT-170: the S cells in ascending grid.index; entries[i]'s route id is route_ids[i].
## [spawn] on a v1 map.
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


static func parse(r: ConfigReader, root: Dictionary) -> MapDef:
	r.check_keys(root, FIELDS, "")
	var m := MapDef.new()
	var start_errors := r.errors.size()
	m.width = r.req_int(root, "width", "", 1)
	m.height = r.req_int(root, "height", "", 1)
	if root.has("version"):
		m.version = r.as_int(root["version"], "version", 1, MAX_VERSION, 1)
	var grid_kind := r.opt_string(root, "grid", "", "square")
	m.grid = GridFactory.make(grid_kind, m.width, m.height)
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
	return m


## Reads the `rows` text into `_kinds`, spawn and lighthouse and derives the path (v1) or
## checks the entries (v2). Text cells map to ids through grid.cell_of_text (LT-108 F6), so a
## hand-set topology works too.
func _read_rows(r: ConfigReader, rows: Array) -> void:
	var start_errors := r.errors.size()
	var legend: Dictionary = KIND_OF_V2 if version == 2 else KIND_OF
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
	if version == 2:
		_read_entries(r, starts, ends)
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
func _read_entries(r: ConfigReader, starts: Array[Vector2i], ends: Array[Vector2i]) -> void:
	var n := r.errors.size()
	if starts.is_empty():
		r.error("rows", "expected at least one S (entry), got 0")
	if ends.size() != 1:
		r.error("rows", "expected exactly one L (lighthouse), got %d" % ends.size())
	if r.errors.size() > n:
		return
	var by_index: Array[Vector2i] = starts.duplicate()
	by_index.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return grid.index(a) < grid.index(b))
	entries = by_index
	spawn = entries[0]
	lighthouse = ends[0]
	_check_connected(r)
	if r.errors.size() > n:
		return
	var ids := PackedStringArray()
	for i in entries.size():
		ids.append("%s%d" % [ENTRY_ROUTE_PREFIX, i + 1])
	route_ids = ids


## LT-170, v2 connectivity check (LT-18 §10): every entry reaches L through walkable (PATH)
## cells, the grid's neighbours. One flood fill from L; each entry it misses is an error.
func _check_connected(r: ConfigReader) -> void:
	var reached := {lighthouse: true}
	var frontier: Array[Vector2i] = [lighthouse]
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


## LT-109: the route source of this map. A v1 map's routes are fixed (authored). A v2 map
## (LT-170) gets a field provider (LT-172): the walk toward L from each entry, recomputed per
## call of the provider, so `routes` / `path` stay empty on v2.
func route_provider() -> RouteProvider:
	if version >= 2:
		return FieldRouteProvider.new(grid, lighthouse, walk_mask(), entries, route_ids,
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


## The lighthouse cell is a path cell, so it is never buildable.
func is_buildable(cell: Vector2i) -> bool:
	return kind_at(cell) == Kind.BUILDABLE
