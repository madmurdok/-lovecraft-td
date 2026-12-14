class_name IslandArt
extends RefCounted
## LT-238 (LT-210 §9): islands as painted shapes. Presentation and tooling only; nothing in sim/
## reads this.
##
## Island (§9.1): a connected component of BUILDABLE cells by grid.neighbours (on hex the same
## sets as MapGenerator._land_components: hex cells meeting at a corner share an edge). ROCK, PATH
## and WATER are never part of one.
## Id: "isl_<x>_<y>", the text coords (GridTopology.text_of) of the island's lowest grid.index
## cell, stable while the island keeps that cell.
## Hash: sha1 (hex) of the island's cells as text coords "x,y" in grid.index order joined by
## ";" (cell_hash). Only the cell set counts: heights and the rest of the map do not.
##
## map_art/islands.svg (svg): viewBox = grid.bounds() in board units (1 unit = 1 cell); in
## <g id="islands"> one <path id="isl_x_y" data-hash data-level data-bbox> per island, the union
## outline of its CellLook 12-gons (plain grid polygons on a square map), evenodd, one closed
## subpath per boundary loop (holes included); in <g id="context"> the union outlines of the
## sea, channels, rock and lighthouse cells, for reference. data-level is the ground level
## (MapDef.height_at), "lo-hi" when the island's cells differ. data-bbox "x y w h" is the
## outline's bounding box (the painting's frame). Byte-stable for one map.
##
## A painting (§9.3) is map_art/island_<id>.png plus the sidecar island_<id>.json
## {"hash": <the island's hash when painted>, "px_per_cell": 64, "bbox": [x, y, w, h]}.
## It fits when the island exists and the sidecar's hash equals the island's current hash;
## the view then draws the png over that island (bbox from the sidecar, else the outline's),
## otherwise the procedural look stays and check_map warns (paintings).

const PX_PER_CELL := 64  ## §9.3 default painting resolution
const SVG_NAME := "islands.svg"
const _KEY := 4096.0  ## outline points are matched on a 1/4096-cell lattice


## One island: id, cells (grid.index order), hash, ground levels.
class Island:
	var id: String
	var cells: Array[Vector2i] = []
	var hash: String
	var level_lo := 0
	var level_hi := 0

	func level_text() -> String:
		return str(level_lo) if level_lo == level_hi else "%d-%d" % [level_lo, level_hi]


## Every island of `m`, ordered by its lowest cell's grid.index.
static func islands(m: MapDef) -> Array[Island]:
	var g := m.grid
	var seen := {}
	var out: Array[Island] = []
	for c in g.cells():  # grid.index order
		if seen.has(c) or m.kind_at(c) != MapDef.Kind.BUILDABLE:
			continue
		var comp: Array[Vector2i] = [c]
		seen[c] = true
		var head := 0
		while head < comp.size():
			var cur := comp[head]
			head += 1
			for nb in g.neighbours(cur):
				if not seen.has(nb) and m.kind_at(nb) == MapDef.Kind.BUILDABLE:
					seen[nb] = true
					comp.append(nb)
		comp.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return g.index(a) < g.index(b))
		var isl := Island.new()
		var t := g.text_of(comp[0])
		isl.id = "isl_%d_%d" % [t.x, t.y]
		isl.cells = comp
		isl.hash = cell_hash(g, comp)
		isl.level_lo = m.height_at(comp[0])
		isl.level_hi = isl.level_lo
		for k in comp:
			isl.level_lo = mini(isl.level_lo, m.height_at(k))
			isl.level_hi = maxi(isl.level_hi, m.height_at(k))
		out.append(isl)
	return out


## §9.1 hash of `cells` (already in grid.index order).
static func cell_hash(g: GridTopology, cells: Array[Vector2i]) -> String:
	var parts := PackedStringArray()
	for c in cells:
		var t := g.text_of(c)
		parts.append("%d,%d" % [t.x, t.y])
	return ";".join(parts).sha1_text()


## The union outline of `cells` (a set: cell -> true) as closed loops (first point not
## repeated) in board units: every polygon segment of a member cell whose cell across is not a
## member, chained end to start. `look` null: plain grid polygons.
static func outline(m: MapDef, look: CellLook, cells: Dictionary) -> Array[PackedVector2Array]:
	var g := m.grid
	var nexts := {}  # start key -> Array of end keys
	var pts := {}  # key -> point
	var starts: Array[Vector2i] = []  # in insertion order, for a stable result
	var ordered: Array = cells.keys()
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return g.index(a) < g.index(b))
	for c: Vector2i in ordered:
		var poly := look.polygon(c) if look != null else g.polygon(c)
		var n := poly.size()
		var segs := 2 if look != null else 1  # polygon segments per grid edge
		for e in n / segs:
			if cells.has(_across(g, c, e)):
				continue
			for k in segs:
				var a := poly[segs * e + k]
				var b := poly[(segs * e + k + 1) % n]
				var ka := _key(a)
				var kb := _key(b)
				pts[ka] = a
				pts[kb] = b
				if not nexts.has(ka):
					nexts[ka] = []
				(nexts[ka] as Array).append(kb)
				starts.append(ka)
	var loops: Array[PackedVector2Array] = []
	for s in starts:
		if (nexts[s] as Array).is_empty():
			continue
		var loop := PackedVector2Array()
		var cur := s
		while not (nexts[cur] as Array).is_empty():
			loop.append(pts[cur])
			cur = (nexts[cur] as Array).pop_front()
			if cur == s:
				break
		loops.append(loop)
	return loops


## The bounding box of `loops`.
static func loops_bbox(loops: Array[PackedVector2Array]) -> Rect2:
	var r := Rect2()
	var first := true
	for l in loops:
		for p in l:
			if first:
				r = Rect2(p, Vector2.ZERO)
				first = false
			else:
				r = r.expand(p)
	return r


## The islands.svg text of map `m` (see the header).
static func svg(m: MapDef) -> String:
	var g := m.grid
	var look := CellLook.for_map(m)
	var b := g.bounds()
	var out := PackedStringArray()
	out.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>")
	out.append("<!-- LT-210 §9.1 island outlines, board units (1 = 1 cell); written by"
		+ " check_map, do not edit -->")
	out.append("<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"%s\" data-px-per-cell=\"%d\">"
		% [_rect_text(b), PX_PER_CELL])
	out.append("<g id=\"islands\" fill=\"#8a9a6a\" stroke=\"#20281a\" stroke-width=\"0.04\">")
	for isl in islands(m):
		var set := {}
		for c in isl.cells:
			set[c] = true
		var loops := outline(m, look, set)
		out.append("<path id=\"%s\" data-hash=\"%s\" data-level=\"%s\" data-bbox=\"%s\""
			% [isl.id, isl.hash, isl.level_text(), _rect_text(loops_bbox(loops))]
			+ " fill-rule=\"evenodd\" d=\"%s\"/>" % _path_d(loops))
	out.append("</g>")
	out.append("<g id=\"context\" fill-opacity=\"0.5\">")
	var kinds := [["sea", MapDef.Kind.WATER, "#203848"], ["channels", MapDef.Kind.PATH, "#6a7a80"],
		["rock", MapDef.Kind.ROCK, "#505050"]]
	var lights := {}
	for l in m.lighthouse_cells():
		lights[l] = true
	for k: Array in kinds:
		var set := {}
		for c in g.cells():
			if m.kind_at(c) == k[1] and not lights.has(c):
				set[c] = true
		out.append("<path id=\"%s\" fill=\"%s\" fill-rule=\"evenodd\" d=\"%s\"/>"
			% [k[0], k[2], _path_d(outline(m, look, set))])
	out.append("<path id=\"lighthouse\" fill=\"#e0c060\" fill-rule=\"evenodd\" d=\"%s\"/>"
		% _path_d(outline(m, look, lights)))
	out.append("</g>")
	out.append("</svg>")
	return "\n".join(out) + "\n"


## Writes svg(m) to `path` (its folder created); false when it cannot.
static func write_svg(m: MapDef, path: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(svg(m))
	f.close()
	return true


## One entry per island_<id>.png in `dir` (map_art), by file name: {"id", "png" (path), "ok",
## "reason" ("" when ok), "bbox": Rect2 (board units; the sidecar's, else the outline's)}.
## ok: the island exists and the sidecar island_<id>.json holds its current hash.
static func paintings(m: MapDef, dir: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if dir == "" or not DirAccess.dir_exists_absolute(dir):
		return out
	var pngs: Array[String] = []
	for f in png_names(dir):
		if f.begins_with("island_"):
			pngs.append(f)
	if pngs.is_empty():
		return out
	pngs.sort()
	var by_id := {}
	for isl in islands(m):
		by_id[isl.id] = isl
	var look: CellLook = null
	for f in pngs:
		var id := f.trim_prefix("island_").trim_suffix(".png")
		var e := {"id": id, "png": dir.path_join(f), "ok": false, "reason": "", "bbox": Rect2()}
		out.append(e)
		var isl: Island = by_id.get(id)
		if isl == null:
			e["reason"] = "the map has no island %s" % id
			continue
		var side_path := dir.path_join("island_%s.json" % id)
		var side: Variant = JSON.parse_string(FileAccess.get_file_as_string(side_path)) \
			if FileAccess.file_exists(side_path) else null
		if not side is Dictionary:
			e["reason"] = "no readable sidecar island_%s.json" % id
			continue
		if str(side.get("hash", "")) != isl.hash:
			e["reason"] = "its outline changed (hash %s, painted for %s)" \
				% [isl.hash.substr(0, 12), str(side.get("hash", "")).substr(0, 12)]
			continue
		e["ok"] = true
		var bb: Variant = side.get("bbox")
		if bb is Array and bb.size() == 4 and float(bb[2]) > 0.0 and float(bb[3]) > 0.0:
			e["bbox"] = Rect2(float(bb[0]), float(bb[1]), float(bb[2]), float(bb[3]))
		else:
			if look == null:
				look = CellLook.for_map(m)
			var set := {}
			for c in isl.cells:
				set[c] = true
			e["bbox"] = loops_bbox(outline(m, look, set))
	return out


## LT-246: the .png file names in `dir`, each once. An exported build lists an imported PNG only
## as `<name>.png.import` (and a remapped one as `<name>.png.remap`), never the raw file, so
## those suffixes are stripped; a folder outside res:// (or not imported yet) lists the raw file.
static func png_names(dir: String) -> Array[String]:
	var seen := {}
	for f in DirAccess.get_files_at(dir):
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.ends_with(".png"):
			seen[name] = true
	var out: Array[String] = []
	out.assign(seen.keys())
	return out


## LT-246 (as LT-213/S13's BuildingArt._image): the texture of the painting at `path`, or null.
## An imported PNG loads through ResourceLoader, the only way in an exported build (it ships
## `<png>.import` + the .ctex, not the raw file); a PNG without an import (a user config folder,
## or added while no editor ran) falls back to its raw bytes, which only works outside an export.
static func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path, "Texture2D"):
		return ResourceLoader.load(path, "Texture2D") as Texture2D
	if not FileAccess.file_exists(path):
		return null
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


## check_map's §2.5 step 4 lines: one "WARN island <id>: ..." per painting that does not fit.
static func warnings(m: MapDef, dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for e in paintings(m, dir):
		if not e["ok"]:
			out.append("WARN island %s: %s; the view falls back to the procedural look"
				% [e["id"], e["reason"]])
	return out


## The cell across grid edge `e` of `c` (maybe off the map): `c`'s centre mirrored through the
## edge's midpoint (CellLook.edge_neighbour's rule, without a look).
static func _across(g: GridTopology, c: Vector2i, e: int) -> Vector2i:
	var base := g.polygon(c)
	var ctr := g.centre(c)
	var mid := (base[e] + base[(e + 1) % base.size()]) * 0.5
	return g.cell_at(ctr + (mid - ctr) * 2.0)


static func _key(p: Vector2) -> Vector2i:
	return Vector2i((p * _KEY).round())


static func _rect_text(r: Rect2) -> String:
	return "%s %s %s %s" % [_num(r.position.x), _num(r.position.y), _num(r.size.x),
		_num(r.size.y)]


static func _num(v: float) -> String:
	var s := "%.3f" % v
	s = s.rstrip("0").rstrip(".")
	return "0" if s == "-0" or s == "" else s


static func _path_d(loops: Array[PackedVector2Array]) -> String:
	var parts := PackedStringArray()
	for l in loops:
		var seg := PackedStringArray()
		for i in l.size():
			seg.append("%s%s %s" % ["M" if i == 0 else "L", _num(l[i].x), _num(l[i].y)])
		parts.append(" ".join(seg) + " Z")
	return " ".join(parts)
