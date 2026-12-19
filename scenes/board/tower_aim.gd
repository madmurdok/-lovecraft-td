class_name TowerAim
extends RefCounted
## LT-249 §1.2 (docs/design/LT-249-aiming-towers.md): where each tower's turning part (a card
## with `aim`, BuildingArt) points: a heading on the ground (radians, 0 = board right, PI/2 =
## towards the viewer) and an elevation (radians), per tower id. Presentation only: it reads
## snapshot records, the drawn enemy positions (`Board.last_pos`, cells) and SHOT events, holds
## no simulation, uses no sim RNG and writes nothing back, so replays and the sim hash are
## untouched. EntityLayer owns it (`aims`), calls on_shot from its on_event and update once per
## draw, and turns the aim layer by heading / elevation / recoil (EntityLayer.aim_transform).
##
## Per frame the desired point is: the tracked target (the last SHOT's) while it is in the
## snapshot within range + TRACK_SLACK; else the nearest enemy in [min_range, range] (pre-aim,
## owner Q2); else, after AIM_REST_DELAY with neither, the card's rest heading (owner Q1). The
## heading turns towards it at turn_rate (rest: at most AIM_REST_TURN); a SHOT snaps it.

const AIM_REST_DELAY := 1.0  ## s with no target before the part turns back to its rest heading
const AIM_REST_TURN := PI / 2.0  ## rad/s (90 deg/s) of that return: a half turn in 2 s
const TURN_MIN := PI / 2.0  ## rad/s (90 deg/s): the slowest turn of a shooting tower
const TURN_MAX := 6.0 * PI  ## rad/s (1080 deg/s): the fastest
const TRACK_SLACK := 0.5  ## cells past the range a tracked target is still followed
const MAX_DT := 0.1  ## s: one update never turns by more than this much time
const RECOIL_MAX := 0.25  ## s: the recoil's longest return
const RECOIL_SHARE := 0.3  ## of the fire interval: the recoil's return time when shorter


## One tower's aim state.
class Entry:
	extends RefCounted
	var heading := 0.0  ## rad on the ground
	var elevation := 0.0  ## rad above level
	var target := -1  ## the last SHOT's target id while followed, else -1
	var shot_time := -INF  ## board time of the last SHOT (recoil)
	var idle_since := 0.0  ## board time since which the tower has had no target
	var recoil := RECOIL_MAX  ## s: this tower's recoil return time


## Card source for the rest heading, elevation range and arc (EntityLayer sets its `art`).
## Null (a bare test): every non-post tower is tracked with rest 0 and a level barrel; else
## only towers whose card has an aim layer are.
var art: BuildingArt
var _entries: Dictionary[int, Entry] = {}
var _now := 0.0


## The heading of tower `id` (rad), or `fallback` when it has no entry yet.
func heading(id: int, fallback := 0.0) -> float:
	var e: Entry = _entries.get(id)
	return e.heading if e != null else fallback


## The elevation of tower `id` (rad), or `fallback` when it has no entry yet.
func elevation(id: int, fallback := 0.0) -> float:
	var e: Entry = _entries.get(id)
	return e.elevation if e != null else fallback


## The recoil of tower `id` at board time `now`: 1 right at a SHOT, easing out to 0 after its
## recoil time (min(RECOIL_MAX, RECOIL_SHARE * fire interval)); 0 without an entry.
func recoil(id: int, now: float) -> float:
	var e: Entry = _entries.get(id)
	if e == null or e.recoil <= 0.0:
		return 0.0
	var u := (now - e.shot_time) / e.recoil
	if u < 0.0 or u >= 1.0:
		return 0.0
	return (1.0 - u) * (1.0 - u)


## Whether tower `id` has an aim entry (a sold tower's is dropped by update).
func has(id: int) -> bool:
	return _entries.has(id)


## The entry of tower `t`, made at its rest heading and lowest elevation when new.
func _entry(t: TowerRecord) -> Entry:
	var e: Entry = _entries.get(t.id)
	if e == null:
		e = Entry.new()
		var c := _card(t)
		if c != null:
			e.heading = rest_of(c)
			e.elevation = c.aim_elevation.x
		e.idle_since = _now
		_entries[t.id] = e
	return e


## A SHOT of tower `t` (data: SimEvent.data, `to` in cells, `target` id) at board time `now`:
## the heading snaps to the shot's end, the elevation to its distance, the target becomes the
## tracked one and the recoil starts.
func on_shot(t: TowerRecord, data: Dictionary, now: float) -> void:
	if t == null or t.post or not _tracks(t):
		return
	var e := _entry(t)
	var to: Vector2 = data.get("to", t.centre)
	var d := to - t.centre
	if d.length_squared() > 0.0:
		e.heading = _clamp_arc(t, d.angle())
	e.elevation = _elevation_at(t, d.length())
	e.target = int(data.get("target", -1))
	e.shot_time = now
	e.idle_since = now
	e.recoil = minf(RECOIL_MAX, RECOIL_SHARE * t.stats.fire_interval)


## Once per draw (EntityLayer._draw_figures, after `last_pos` is filled): turns every tracked
## tower of snapshot `s` towards its desired point by at most its rate times the board-time
## step (clamped to MAX_DT) and drops the entries of towers no longer in `s` (sold).
func update(s: SimSnapshot, last_pos: Dictionary[int, Vector2], now: float) -> void:
	var dt := clampf(now - _now, 0.0, MAX_DT)
	_now = now
	var seen := {}
	for t in s.towers:
		if t.post or not _tracks(t):
			continue
		seen[t.id] = true
		var e := _entry(t)
		if t.disabled:  # holds its heading; the idle wait starts over once it is back
			e.idle_since = now
			continue
		var p := _desired_point(s, t, e, last_pos)
		var want_h := e.heading
		var want_e := e.elevation
		var rate := turn_rate(t)
		if p.x != INF:
			e.idle_since = now
			var d := p - t.centre
			if d.length_squared() > 0.0:
				want_h = _clamp_arc(t, d.angle())
			want_e = _elevation_at(t, d.length())
		elif now - e.idle_since >= AIM_REST_DELAY:
			var c := _card(t)
			want_h = rest_of(c) if c != null else 0.0
			want_e = c.aim_elevation.x if c != null else 0.0
			rate = minf(rate, AIM_REST_TURN)
		var step := rate * dt
		e.heading = _turn(t, e.heading, want_h, step)
		e.elevation = move_toward(e.elevation, want_e, step)
	for id: int in _entries.keys():
		if not seen.has(id):
			_entries.erase(id)


## The point tower `t` wants to aim at (cells), or (INF, INF) for none: its tracked target's
## drawn position while within range + TRACK_SLACK, else the nearest drawn enemy in
## [min_range, range] of its centre (every enemy alike).
func _desired_point(s: SimSnapshot, t: TowerRecord, e: Entry,
		last_pos: Dictionary[int, Vector2]) -> Vector2:
	var rng := t.stats.range_cells
	if e.target >= 0:
		var te := s.enemy(e.target)
		if te != null and can_target(t, te) and last_pos.has(e.target) \
				and last_pos[e.target].distance_to(t.centre) <= rng + TRACK_SLACK:
			return last_pos[e.target]
		e.target = -1
	var best := Vector2(INF, INF)
	var best_d := INF
	for en in s.enemies:
		if not last_pos.has(en.id) or not can_target(t, en):
			continue
		var p: Vector2 = last_pos[en.id]
		var dist := p.distance_to(t.centre)
		if dist < t.stats.min_range or dist > rng or dist >= best_d:
			continue
		best = p
		best_d = dist
	return best


## LT-249 (review L2): whether tower `t` could ever shoot enemy `en`, read from public record
## state the way the sim's candidates are chosen (CombatSystem._candidates): not a revealed
## fake, and not a flyer for a ground-only tower. An unrevealed fake counts like any enemy.
static func can_target(t: TowerRecord, en: EnemyRecord) -> bool:
	if en.revealed:
		return false
	return not (en.def != null and en.def.flying and t.def != null and t.def.ground_only())


## LT-249 §1.2: how fast tower `t` turns, rad/s: half a turn in half a shot interval,
## clamped to [TURN_MIN, TURN_MAX] (coast battery 120 deg/s, rifleman 450, Gangsters 1080).
static func turn_rate(t: TowerRecord) -> float:
	var fi := t.stats.fire_interval
	if fi <= 0.0:
		return TURN_MAX
	return clampf(TAU / fi, TURN_MIN, TURN_MAX)


## LT-249 §1.4: the elevation of tower `t` aiming `d` cells away: its card's [lo, hi] by where
## d lies in [min_range, range]; 0 without a card.
func _elevation_at(t: TowerRecord, d: float) -> float:
	var c := _card(t)
	if c == null:
		return 0.0
	var lo := t.stats.min_range
	var span := t.stats.range_cells - lo
	var k := clampf((d - lo) / span, 0.0, 1.0) if span > 0.0 else 1.0
	return lerpf(c.aim_elevation.x, c.aim_elevation.y, k)


## Heading `h` clamped into the card's `aim.arc` (clockwise from its start), when it has one.
func _clamp_arc(t: TowerRecord, h: float) -> float:
	var c := _card(t)
	if c == null or not c.has_arc():
		return h
	return c.aim_arc.x + _arc_rel(c, h)


## LT-249 (review L3): card `c`'s rest heading, clamped into its `aim.arc` when it has one.
static func rest_of(c: BuildingArt.Card) -> float:
	if not c.has_arc():
		return c.aim_rest
	return c.aim_arc.x + _arc_rel(c, c.aim_rest)


## Where heading `h` lies in card `c`'s arc, rad clockwise from its start, in [0, span]; a
## heading outside the arc goes to the nearer end.
static func _arc_rel(c: BuildingArt.Card, h: float) -> float:
	var span := fposmod(c.aim_arc.y - c.aim_arc.x, TAU)
	var rel := fposmod(h - c.aim_arc.x, TAU)
	if rel <= span:
		return rel
	return span if rel - span < TAU - rel else 0.0


## LT-249 (review L3): tower `t`'s heading `from` turned towards `to` by at most `step` rad:
## the short way round, or with an `aim.arc` the way that stays inside the arc.
func _turn(t: TowerRecord, from: float, to: float, step: float) -> float:
	var c := _card(t)
	if c == null or not c.has_arc():
		return _turn_towards(from, to, step)
	return c.aim_arc.x + move_toward(_arc_rel(c, from), _arc_rel(c, to), step)


## `from` turned towards `to` by at most `step` rad, the short way round.
static func _turn_towards(from: float, to: float, step: float) -> float:
	var diff := angle_difference(from, to)
	if absf(diff) <= step:
		return to
	return from + signf(diff) * step


## Whether tower `t` gets an entry: any tower without `art`, else one whose card turns a part.
func _tracks(t: TowerRecord) -> bool:
	return art == null or _card(t) != null


## The aim card of tower `t`, or null (no art, no card, or a card without aim).
func _card(t: TowerRecord) -> BuildingArt.Card:
	if art == null:
		return null
	var c := art.tower_card(t)
	return c if c != null and c.has_aim() else null
