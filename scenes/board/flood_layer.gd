class_name FloodLayer
extends BoardLayer
## LT-180 (LT-168 §6.1 I11, LT-18 §6.4, LT-179 §6): the flood, on the ground (in GroundRoot,
## right above the MapLayer, under the route highlight). By day (BUILD) a faint outline of the
## cells the next wave would flood with today's barricades (snapshot.flood_forecast, rebuilt
## after every command, so it follows a barricade build / repair / removal live). During the
## wave a water layer: the first ceil(progress x size) cells of snapshot.flood_cells in take
## order (water advancing from the sea while RISING, retreating while FALLING), tinted by band
## (band 0, nearest the sea, deepest). The events only drive presentation: FLOOD_PEAK a short
## brightening pulse, FLOOD_RECEDED {cut} a fade of the last drawn water (the dawn clears the
## sim's flood state at once), FLOOD_RISING resets both. RECEDED without PEAK and RISING
## without PEAK both work: the water itself always comes from the snapshot. Reads the sim;
## writes nothing.
## LT-237 (LT-210 §4.3, §4.4): a level flood (snapshot.flood_level > 0) with a `water` sheet
## (the b2 board's WaterSurface) draws no 2D fill: by day the sheet is the tide line (the
## forecast cells at level x STEP, TIDE_COLOR), during the wave the water rises from 0 to
## level x STEP with flood_progress (falls back with it) over the flood cells plus the open
## sea, band-tinted; the peak pulse and the cut fade tint the sheet. A volume flood, or no
## sheet, keeps the 2D fill.

const FORECAST_COLOR := Color(0.45, 0.75, 1.0, 0.45)  ## the day's faint outline
const FORECAST_WIDTH := 1.5  ## outline width (px)
const FORECAST_INSET := 3.0  ## outline inset (px), inside the tile edge
const WATER_DEEP := Color(0.10, 0.30, 0.55, 0.70)  ## band 0, nearest the sea
const WATER_SHALLOW := Color(0.30, 0.60, 0.80, 0.45)  ## the farthest band
const WATER_INSET := 1.0  ## water inset (px)
const PEAK_PULSE_S := 0.8  ## how long the peak brightening lasts (s)
const PEAK_LIGHTEN := 0.35  ## how much the peak pulse lightens the water at its start
const CUT_FADE_S := 0.6  ## how long cut water (dawn before the fall ended) takes to fade (s)
const TIDE_COLOR := Color(0.55, 0.80, 1.0, 0.30)  ## LT-237: the day's faint tide-line sheet

var water: WaterSurface  ## LT-237: the b2 board's sea sheet (Game sets it); null: 2D fill only

var _pulse_t := 0.0  ## seconds left of the peak pulse
var _fade_t := 0.0  ## seconds left of the cut fade
## The water drawn last frame, kept for the cut fade: the dawn clears the snapshot's flood
## before FLOOD_RECEDED {cut} reaches the view. The arrays are the snapshot's own (replaced
## by the sim, never mutated), so holding them is safe.
var _held_cells: Array[Vector2i] = []
var _held_bands := PackedInt64Array()
var _held_shown := 0.0
var _held_level := 0  ## LT-237: the held water's sea level (0: a volume flood)
var _band_src := PackedInt64Array()  ## LT-237: the bands _band_colors was made from
var _band_colors := PackedColorArray()


## FLOOD_RISING: a fresh flood (no pulse, no fade). FLOOD_PEAK: the peak pulse.
## FLOOD_RECEDED: cut -> fade the water held from the last frame; else (the fall ended, no
## water left) drop it. Every other event is ignored.
func on_event(ev: SimEvent) -> void:
	match ev.type:
		SimEvent.Type.FLOOD_RISING:
			_pulse_t = 0.0
			_fade_t = 0.0
		SimEvent.Type.FLOOD_PEAK:
			_pulse_t = PEAK_PULSE_S
		SimEvent.Type.FLOOD_RECEDED:
			_pulse_t = 0.0
			var cut: bool = ev.data.get("cut", false)
			_fade_t = CUT_FADE_S if cut and _held_shown > 0.0 else 0.0
			if _fade_t <= 0.0:
				_clear_held()


## Ages the pulse and the fade by `delta` seconds and holds the water shown now (for a cut
## fade on a later frame). Board.tick_effects calls it once per frame.
func tick(delta: float) -> void:
	_tick_held(delta)
	_sync_water()


func _tick_held(delta: float) -> void:
	_pulse_t = maxf(_pulse_t - delta, 0.0)
	if _fade_t > 0.0:
		_fade_t = maxf(_fade_t - delta, 0.0)
		if _fade_t <= 0.0:
			_clear_held()
		return
	if not has_sim():
		return
	var shown := water_shown()
	if shown > 0.0:
		_held_cells = game.snapshot.flood_cells
		_held_bands = game.snapshot.flood_bands
		_held_shown = shown
		_held_level = game.snapshot.flood_level
	else:
		_clear_held()


## LT-237: whether the sheet draws a flood of sea level `level` (a level flood with a sheet).
func sheet_draws(level: int) -> bool:
	return level > 0 and water != null and is_instance_valid(water)


## LT-237 (LT-210 §4.4): the water height (cells) of a sea level `level` at flood progress
## `progress` (0..1): progress x level x STEP.
static func water_height(level: int, progress: float) -> float:
	return clampf(progress, 0.0, 1.0) * level * TerraceBuilder.STEP


## LT-237: drives the sheet from the snapshot: the cut fade of held level water, the wave's
## rising / falling water, the day's tide line, or nothing.
func _sync_water() -> void:
	if water == null or not is_instance_valid(water):
		return
	if not has_sim():
		water.hide_sheet()
		return
	var s := game.snapshot
	var lift := 1.0 + PEAK_LIGHTEN * (_pulse_t / PEAK_PULSE_S)
	if _fade_t > 0.0:
		if sheet_draws(_held_level) and not _held_cells.is_empty():
			var p := _held_shown / _held_cells.size()
			water.show_sheet(s.map, _held_cells, _colors_of(_held_bands),
				water_height(_held_level, p), true,
				Color(lift, lift, lift, _fade_t / CUT_FADE_S))
		else:
			water.hide_sheet()
	elif water_shown() > 0.0 and sheet_draws(s.flood_level):
		water.show_sheet(s.map, s.flood_cells, _colors_of(s.flood_bands),
			water_height(s.flood_level, s.flood_progress), true, Color(lift, lift, lift, 1.0))
	elif forecast_shows() and sheet_draws(s.flood_level):
		water.show_sheet(s.map, s.flood_forecast, PackedColorArray([TIDE_COLOR]),
			water_height(s.flood_level, 1.0), false)
	else:
		water.hide_sheet()


## The band colours of `bands` (band_color per cell), cached while the bands are the same array.
func _colors_of(bands: PackedInt64Array) -> PackedColorArray:
	if bands == _band_src and not _band_colors.is_empty():
		return _band_colors
	var band_count := 0
	for b in bands:
		band_count = maxi(band_count, int(b) + 1)
	_band_src = bands
	_band_colors = PackedColorArray()
	for b in bands:
		_band_colors.append(band_color(int(b), band_count))
	return _band_colors


## Whether the day's forecast outline shows now: it is day (BUILD) and the next wave floods.
func forecast_shows() -> bool:
	return has_sim() and game.snapshot.phase == SimEnums.Phase.BUILD \
		and not game.snapshot.flood_forecast.is_empty()


## How many flood cells are under water now, fractional: progress x size while RISING or
## FALLING, else 0. ceil() of it is the number of cells drawn in take order; the last one
## is drawn with the fractional part as its opacity (a whole number draws them all opaque).
func water_shown() -> float:
	if not has_sim():
		return 0.0
	var s := game.snapshot
	if s.flood_phase != SimEnums.FloodPhase.RISING \
			and s.flood_phase != SimEnums.FloodPhase.FALLING:
		return 0.0
	return clampf(s.flood_progress, 0.0, 1.0) * s.flood_cells.size()


## The water colour of band `band` of `band_count` bands: deepest at band 0 (nearest the
## sea), shallowest at the last band; one band draws deep.
static func band_color(band: int, band_count: int) -> Color:
	if band_count <= 1:
		return WATER_DEEP
	return WATER_DEEP.lerp(WATER_SHALLOW, clampf(float(band) / (band_count - 1), 0.0, 1.0))


func _draw() -> void:
	if not has_sim():
		return
	if forecast_shows():
		for c: Vector2i in game.snapshot.flood_forecast:
			view.outline_cell(self, c, FORECAST_COLOR, FORECAST_WIDTH, FORECAST_INSET)
	var shown := water_shown()
	if shown > 0.0:
		if not sheet_draws(game.snapshot.flood_level):  # LT-237: the sheet shows level water
			_draw_water(game.snapshot.flood_cells, game.snapshot.flood_bands, shown, 1.0)
	elif _fade_t > 0.0 and not sheet_draws(_held_level):
		_draw_water(_held_cells, _held_bands, _held_shown, _fade_t / CUT_FADE_S)


## Draws the first ceil(`shown`) of `cells` (take order) tinted by `bands`, the last one at
## the fractional opacity, all scaled by `alpha`, lightened by the peak pulse.
func _draw_water(cells: Array[Vector2i], bands: PackedInt64Array, shown: float,
		alpha: float) -> void:
	var n := mini(ceili(shown), cells.size())
	var band_count := 0
	for b in bands:
		band_count = maxi(band_count, int(b) + 1)
	var lighten := PEAK_LIGHTEN * (_pulse_t / PEAK_PULSE_S)
	for i in n:
		var band := int(bands[i]) if i < bands.size() else 0
		var col := band_color(band, band_count).lightened(lighten)
		var edge := shown - i  # >= 1 for every cell but the leading one
		col.a *= alpha * clampf(edge, 0.0, 1.0)
		view.fill_cell(self, cells[i], col, WATER_INSET)


func _clear_held() -> void:
	_held_cells = []
	_held_bands = PackedInt64Array()
	_held_shown = 0.0
	_held_level = 0
