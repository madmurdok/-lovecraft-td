class_name FrontView
extends RefCounted
## LT-194 §1 (LT-168 §4.5, Q5): the active front of a two-front map, for the view. Pure and
## static (no state): the active wave from the snapshot, its side from the shared config
## (`WavesConfig.Wave.side`), and the rect the camera fits at zoom 1 for that side. Day (BUILD)
## shows the wave the night will bring (the one the route preview, the rift preview and the
## flood forecast are for); night shows the running one. Reads; writes nothing. Never
## instanced.


## The wave the view is about: the running one at night (WAVE), else the next one
## (wave_index + 1), clamped to [1, waves_total]; 0 when there are no waves.
static func active_wave(s: SimSnapshot) -> int:
	if s.waves_total <= 0:
		return 0
	var n := s.wave_index if s.phase == SimEnums.Phase.WAVE else s.wave_index + 1
	return clampi(n, 1, s.waves_total)


## The active side: -1 land (west), 1 sea (east), 0 on a one-front map or for a wave with no
## side (cannot load on a two-front map; kept as a safe default: the whole-map fit).
static func active_side(s: SimSnapshot, waves: WavesConfig) -> int:
	if s.map == null or not s.map.two_front or waves == null:
		return 0
	var n := active_wave(s)
	if n < 1 or n > waves.waves.size():
		return 0
	match waves.waves[n - 1].side:
		"land":
			return -1
		"sea":
			return 1
	return 0


## The zoom-1 fit rect (cells) of `side` on `m`: the x-extent of every cell of that side and
## of the spine column (so L is in the fit), the full map depth in y. Rect2() (the whole map)
## when `side` is 0 or the map is one-front. LT-244 (§5): the land side grows west by
## TownRules.FIT_CELLS when the map has a town (TownRules.fits); the sea side never does.
static func fit_rect(m: MapDef, side: int) -> Rect2:
	if side == 0 or m == null or not m.two_front:
		return Rect2()
	var lo := INF
	var hi := -INF
	for c in m.grid.cells():
		var s := m.side_of(c)
		if s != side and s != 0:
			continue
		for p in m.grid.polygon(c):
			lo = minf(lo, p.x)
			hi = maxf(hi, p.x)
	if lo > hi:
		return Rect2()
	if side < 0 and TownRules.fits(m):  # LT-244 §5: the street mouths and first houses
		lo -= TownRules.FIT_CELLS
	var b := m.grid.bounds()
	return Rect2(lo, b.position.y, hi - lo, b.size.y)


## "land" / "sea" / "" for side -1 / 1 / 0.
static func side_name(side: int) -> String:
	match side:
		-1:
			return "land"
		1:
			return "sea"
	return ""
