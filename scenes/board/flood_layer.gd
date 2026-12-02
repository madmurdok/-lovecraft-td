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

const FORECAST_COLOR := Color(0.45, 0.75, 1.0, 0.45)  ## the day's faint outline
const FORECAST_WIDTH := 1.5  ## outline width (px)
const FORECAST_INSET := 3.0  ## outline inset (px), inside the tile edge
const WATER_DEEP := Color(0.10, 0.30, 0.55, 0.70)  ## band 0, nearest the sea
const WATER_SHALLOW := Color(0.30, 0.60, 0.80, 0.45)  ## the farthest band
const WATER_INSET := 1.0  ## water inset (px)
const PEAK_PULSE_S := 0.8  ## how long the peak brightening lasts (s)
const PEAK_LIGHTEN := 0.35  ## how much the peak pulse lightens the water at its start
const CUT_FADE_S := 0.6  ## how long cut water (dawn before the fall ended) takes to fade (s)

var _pulse_t := 0.0  ## seconds left of the peak pulse
var _fade_t := 0.0  ## seconds left of the cut fade
## The water drawn last frame, kept for the cut fade: the dawn clears the snapshot's flood
## before FLOOD_RECEDED {cut} reaches the view. The arrays are the snapshot's own (replaced
## by the sim, never mutated), so holding them is safe.
var _held_cells: Array[Vector2i] = []
var _held_bands := PackedInt64Array()
var _held_shown := 0.0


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
	else:
		_clear_held()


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
		_draw_water(game.snapshot.flood_cells, game.snapshot.flood_bands, shown, 1.0)
	elif _fade_t > 0.0:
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
