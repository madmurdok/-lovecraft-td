class_name MapGenParams
extends RefCounted
## LT-130, LT-141: the map generator's knobs and the LT-18 §8 metric thresholds. Code defaults (owner
## Q3: no data/ file in P1); the report tool overrides them with from_dict. All integers but
## tower_range, oval_cx and oval_cy (floats) and shape (a string). The default preset is p1_large 32 x 18 (owner: "p1_large 32x18"); the field initialisers
## below are the p1_small values, which the pinned tests rely on.

## Every overridable field, in a fixed order (from_dict / to_dict never iterate a Dictionary).
const KEYS: PackedStringArray = [
	"grid_kind", "width", "height", "entries_min", "entries_max", "sea_min", "sea_max",
	"rock_share_pct", "island_spacing", "size_rounds", "l_zone_x", "route_jitter_pct",
	"loop_len_max", "funnel_steps", "loops_min", "loops_max", "pockets_min",
	"pockets_max", "pocket_len_min", "pocket_len_max", "pocket_sea_steps", "island_min",
	"island_max", "attempt_cap", "terminal_tries", "tower_range", "choke_k", "choke_e",
	"c1_m", "c1_s", "c2_g", "floor_cells", "c3_share_pct", "c4_lmin", "c4_lmax",
	"c4_lmax_square", "c4_ratio_pct", "c5_d", "c6_extra", "c7_hud_rows", "c7_l_cover",
	"fronts", "coast_min", "coast_max", "sink_from", "sink_pct", "rift_count_max", "rift_spread",
	"rift_gap", "shape", "oval_cx", "oval_cy", "oval_a", "oval_b", "oval_jitter",
	"sea_entry_from", "height_top", "ramp_flat", "ramp_step", "c10_margin",
]

## Knobs that are counts, distances or thresholds: a negative value has no meaning (and a
## negative route_jitter_pct would draw randi_range(0, -j)).
const NON_NEGATIVE: PackedStringArray = [
	"route_jitter_pct", "size_rounds", "pocket_sea_steps", "choke_k", "choke_e", "c1_m", "c1_s",
	"c2_g", "floor_cells", "c5_d", "c6_extra", "c7_hud_rows", "c7_l_cover", "sink_pct",
	"rift_count_max", "rift_spread", "rift_gap", "oval_jitter", "ramp_flat", "c10_margin",
]
## The board shapes: SHAPE_RECT the rectangle of every preset before LT-229, SHAPE_SPIT the
## LT-210 oval spit (two-front, hex, fixed 4-cell lighthouse, ground levels).
const SHAPE_RECT := "rect"
const SHAPE_SPIT := "spit"

# --- board --------------------------------------------------------------------------------
var grid_kind := "hex"  ## a GridFactory kind; "square" works too (everything is GridTopology)
var width := 24
var height := 16
var entries_min := 1
var entries_max := 3

# --- generator steps (LT-141 §1.2, §1.5) --------------------------------------------------
var sea_min := 1  ## sea band depth per text row, drawn in [sea_min, sea_max]
var sea_max := 2
var rock_share_pct := 50  ## 0..100: share of optional mesh segments closed to ROCK (0 = all open, 100 = only Rq)
var island_spacing := 4  ## island seeds are >= this many steps apart (dart throwing)
var size_rounds := 4  ## at most this many island merge / split rounds
var l_zone_x := 3  ## L stands at text x in [1, l_zone_x]
var route_jitter_pct := 40  ## per-segment weight jitter, percent
var loop_len_max := 16  ## longest required loop path, cells
var funnel_steps := 7  ## the funnel zone radius + 1 around L, and the F target's text x offset
var loops_min := 1
var loops_max := 2
var pockets_min := 1
var pockets_max := 3
var pocket_len_min := 2
var pocket_len_max := 6
var pocket_sea_steps := 4  ## a pocket mouth is within this many steps of the sea
var island_min := 4  ## islands smaller than this merge into a neighbouring island (or dissolve)
var island_max := 12  ## islands larger than this are split
var attempt_cap := 50
var terminal_tries := 8  ## steps 7-9 (terminals, graph, Rq) tried this many times per mesh (R4)

# --- two-front map (LT-168 §1; fronts 1 = the one-front LT-141 generator, the knobs below unused) ---
var fronts := 1  ## 2: two-front, L on the centre column Lx = width / 2, ROCK spine, land west, sea east
var coast_min := 1  ## west coast water depth per text column, north and south, in [coast_min, coast_max]
var coast_max := 3
var sink_from := 12  ## islands wholly at text x >= Lx + sink_from may drown (§1.3)
var sink_pct := 60  ## the drowning chance at the east edge, percent (rises linearly from sink_from)
## C9 rift room (LT-168 §4.2): the land side needs this many rift sites in the hardest band ...
var rift_count_max := 3
var rift_spread := 4  ## ... [floor_cells, floor_cells + rift_spread] cells of route-field cost
var rift_gap := 2  ## sites at least this many steps apart (LT-201; C9 and the §3.1 dawn draw)

# --- the spit (LT-210 §1-§3, §5; shape "spit" only, the knobs below unused on "rect") -------
var shape := SHAPE_RECT  ## SHAPE_RECT or SHAPE_SPIT (needs fronts 2 on hex)
var oval_cx := 18.0  ## the oval's centre, text x (odd rows count half a column more) ...
var oval_cy := 8.5  ## ... and text y
var oval_a := 37  ## semi-axis in columns, + a per-row east-end jitter
var oval_b := 8  ## semi-axis in rows, + a per-column north / south jitter
var oval_jitter := 1  ## the jitters are drawn in [-oval_jitter, oval_jitter]
var sea_entry_from := 14  ## sea entries at text x >= Lx + sea_entry_from (the tip)
var height_top := 4  ## TOP: the ground level of the plateau west of the ramp, at most 9
var ramp_flat := 4  ## the east ramp stays at TOP for text x <= Lx + ramp_flat ...
var ramp_step := 5  ## ... then drops one level every ramp_step columns, to 0
var c10_margin := 2  ## C10: nearest flooded cell >= floor_cells + c10_margin cells from L

# --- metric (LT-18 §8) --------------------------------------------------------------------
var tower_range := 3.0  ## R: the rifleman L1 range in cells
var choke_k := 3  ## K: buildable cells near a chokepoint ...
var choke_e := 5  ## E: ... each seeing at least this many route cells
var c1_m := 2  ## M: spaced chokepoints per route
var c1_s := 6  ## S: their spacing in route cells
var c2_g := 8  ## G: longest blind stretch
var floor_cells := 6  ## flood floor in route cells from L (LT-18 §6.2, §13)
var c3_share_pct := 100  ## max share of route cells common to every route (100 = no cap, Q-C3)
var c4_lmin := 20  ## route length bounds, in steps
var c4_lmax := 52  ## on hex (Q-C4)
var c4_lmax_square := 60  ## c4_lmax on a square grid (walks are Manhattan, Q-C4)
var c4_ratio_pct := 200  ## longest * 100 <= shortest * c4_ratio_pct (Q-C4)
var c5_d := 4  ## D: detour around one barricade, in cells
var c6_extra := 3  ## some route cell at cost >= floor_cells + c6_extra cells
var c7_hud_rows := 0  ## P1 proxy for LT-64: no ISLAND in the top text rows ...
var c7_l_cover := 1  ## ... nor within this many steps of L


## Owner Q1 (a): 24 x 16 hex, 1-3 entries (today's board width).
static func p1_small() -> MapGenParams:
	return MapGenParams.new()


## Owner Q1 (c): 32 x 18 hex, 1-4 entries (the full LT-18 §2 range).
static func p1_large() -> MapGenParams:
	var p := MapGenParams.new()
	p.width = 32
	p.height = 18
	p.entries_max = 4
	return p


## LT-168 §1.1 (owner Q1): 57 x 18 hex, two p1_large halves around the centre column Lx = 28;
## 1-4 entries per side.
static func two_front() -> MapGenParams:
	var p := p1_large()
	p.width = 57
	p.fronts = 2
	return p


## LT-210 §1 (LT-229): the oval spit, two_front() on a 57 x 18 hex board with the oval outline,
## the fixed 4-cell lighthouse and its rock band, ground levels instead of sinking, and no
## C7 cover around L (the band already surrounds it).
static func spit() -> MapGenParams:
	var p := two_front()
	p.shape = SHAPE_SPIT
	p.c7_l_cover = 0
	return p


## The default preset (owner: "p1_large 32x18").
static func default_preset() -> MapGenParams:
	return p1_large()


## A copy of `base` (the field initialisers, = p1_small, when null) with the keys of `d` applied; unknown keys and wrong
## types are errors. Returns {"params": MapGenParams or null, "errors": PackedStringArray}.
static func from_dict(d: Dictionary, base: MapGenParams = null) -> Dictionary:
	var p := MapGenParams.new()
	if base != null:
		for key in KEYS:
			p.set(key, base.get(key))
	var errors := PackedStringArray()
	var unknown := PackedStringArray()
	for key: Variant in d.keys():
		if not (key is String) or not KEYS.has(key):
			unknown.append(str(key))
	unknown.sort()
	for key in unknown:
		errors.append("unknown key \"%s\"" % key)
	for key in KEYS:
		if not d.has(key):
			continue
		var v: Variant = d[key]
		var want: Variant = p.get(key)
		if want is String:
			if v is String:
				p.set(key, v)
			else:
				errors.append("%s: expected a string" % key)
		elif want is float:
			if v is float or v is int:
				p.set(key, float(v))
			else:
				errors.append("%s: expected a number" % key)
		elif v is int:
			p.set(key, v)
		elif v is float and float(v) == floorf(v) and absf(v) < 1e15:
			p.set(key, int(v))
		else:
			errors.append("%s: expected an integer" % key)
	if errors.is_empty():
		errors.append_array(p.check())
	return {"params": p if errors.is_empty() else null, "errors": errors}


## Every knob by name, in KEYS order (the tool prints / saves it).
func to_dict() -> Dictionary:
	var out := {}
	for key in KEYS:
		out[key] = get(key)
	return out


## Range errors that would crash the generator or make it meaningless (empty when fine);
## MapGenerator.generate refuses params with any.
func check() -> PackedStringArray:
	var out := PackedStringArray()
	if GridFactory.make(grid_kind, 1, 1) == null:
		out.append("grid_kind: unknown grid \"%s\"" % grid_kind)
	if width < 8 or height < 4:
		out.append("width x height: at least 8 x 4")
	_check_range(out, "entries", entries_min, entries_max, 1)
	_check_range(out, "sea", sea_min, sea_max, 1)
	_check_range(out, "loops", loops_min, loops_max, 0)
	_check_range(out, "pockets", pockets_min, pockets_max, 0)
	_check_range(out, "pocket_len", pocket_len_min, pocket_len_max, 1)
	_check_range(out, "island", island_min, island_max, 1)
	if entries_max > height:
		out.append("entries_max: at most height (one band per entry)")
	if sea_max > width - 6:
		out.append("sea_max: at most width - 6 (entries and the funnel east of L)")
	if funnel_steps < 1 or attempt_cap < 1 or terminal_tries < 1:
		out.append("funnel_steps, attempt_cap, terminal_tries: at least 1")
	if rock_share_pct < 0 or rock_share_pct > 100:
		out.append("rock_share_pct: in 0..100")
	if island_spacing < 2:
		out.append("island_spacing: at least 2")
	if l_zone_x < 1 or l_zone_x >= width:
		out.append("l_zone_x: in 1..width - 1")
	if loop_len_max < c5_d:
		out.append("loop_len_max: at least c5_d")
	if attempt_cap > MapRng.ATTEMPT_STRIDE:
		out.append("attempt_cap: at most %d (attempt seeds of two map seeds would collide)"
			% MapRng.ATTEMPT_STRIDE)
	if c4_lmin < 0 or c4_lmax < c4_lmin or c4_lmax_square < c4_lmin:
		out.append("c4_lmin / c4_lmax / c4_lmax_square: need 0 <= c4_lmin <= c4_lmax, c4_lmax_square")
	if rift_gap < 1:
		out.append("rift_gap: at least 1")
	if c7_hud_rows >= height:
		out.append("c7_hud_rows: below height")
	for key in NON_NEGATIVE:
		if int(get(key)) < 0:
			out.append("%s: at least 0" % key)
	if c3_share_pct < 0 or c4_ratio_pct < 100:
		out.append("c3_share_pct at least 0; c4_ratio_pct at least 100")
	if tower_range <= 0.0:
		out.append("tower_range: positive")
	if fronts != 1 and fronts != 2:
		out.append("fronts: 1 or 2")
	_check_range(out, "coast", coast_min, coast_max, 0)
	if sink_pct > 100:
		out.append("sink_pct: in 0..100")
	if fronts == 2:
		var lx := spine_x()
		if lx < funnel_steps + 2 or width - 1 - lx < funnel_steps + sea_max + 2:
			out.append("fronts 2: each side needs funnel_steps + 2 columns (and the sea band east)")
		if 4 * coast_max > height - 2:
			out.append("coast_max: the mainland needs the middle half of the rows")
		if sink_from < 1 or lx + sink_from > width - 1:
			out.append("sink_from: in 1..width - 1 - width / 2")
	if shape != SHAPE_RECT and shape != SHAPE_SPIT:
		out.append("shape: \"%s\" or \"%s\"" % [SHAPE_RECT, SHAPE_SPIT])
	if is_spit():
		if fronts != 2 or grid_kind != "hex":
			out.append("shape spit: needs fronts 2 on a hex grid")
		if oval_a < 1 or oval_b < 1 or oval_jitter >= mini(oval_a, oval_b):
			out.append("oval_a, oval_b: at least 1, both above oval_jitter")
		if height_top < 1 or height_top > 9:
			out.append("height_top: in 1..9 (one digit per cell in map v3)")
		if ramp_step < 3:
			out.append("ramp_step: at least 3 (the row shift keeps neighbours 1 level apart)")
		if sea_entry_from < 1 or spine_x() + sea_entry_from > width - 1:
			out.append("sea_entry_from: in 1..width - 1 - width / 2")
		# LT-229 review: the fixed footprint (LighthouseFootprint.of at (Lx, (height - 1) / 2):
		# 4 lighthouse cells, the band 2 steps around them, 2 path cells per side) must lie on
		# the grid, else every attempt fails C12.
		if height < 7 or spine_x() < 3 or width - 1 - spine_x() < 3:
			out.append("shape spit: the lighthouse footprint needs height >= 7 and 3 columns west"
				+ " of the spine, 3 east")
	return out


## LT-229: whether this preset draws the LT-210 spit (shape SHAPE_SPIT).
func is_spit() -> bool:
	return shape == SHAPE_SPIT


## LT-168 §1.1: the spine column (text x) of a two-front map, -1 on a one-front one.
@warning_ignore("integer_division")
func spine_x() -> int:
	return width / 2 if fronts == 2 else -1


## The C4 upper bound for this grid kind: c4_lmax_square on "square", else c4_lmax.
func lmax() -> int:
	return c4_lmax_square if grid_kind == "square" else c4_lmax


static func _check_range(out: PackedStringArray, name: String, lo: int, hi: int, least: int) -> void:
	if lo < least or hi < lo:
		out.append("%s_min / %s_max: need %d <= min <= max" % [name, name, least])
