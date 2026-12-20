class_name TowerAimTest
extends GdUnitTestSuite
## LT-249 (docs/design/LT-249-aiming-towers.md §3): the aiming tower parts. Part 1 drives
## TowerAim on hand-made snapshot records with explicit times (no clocks, no frames): turn
## rate and the dt clamp, tracking, pre-aim targets, the rest return and what interrupts it,
## aim.arc, elevation by range, recoil, the sold / disabled rules. Part 2 runs a v2-board Game
## over fixture art (tests/fixtures/aim_buildings; its keys are tower def ids, so the game's
## towers use them): the aim transform and muzzle point, the searchlight heading, the shot
## origin latch and the muzzle flash of each shot kind (frame-driven spy: run 5x). Part 3:
## shipped art and the source-level isolation of tower_aim.gd.

const DIR := "res://tests/fixtures/aim_buildings"
const RIFLE := "rifleman"
const BATTERY := "coast_battery"
const HARP := "harpooner"
const LIGHT := "searchlight"
const WIDE := "aim_wide"  ## arc [-120, 120], rest 100 (clamped to 100: inside)
const C := Vector2(5.5, 5.5)  ## the hand-made towers' centre, cells
const EPS := 0.001  ## rad


# --- part 1: TowerAim on hand-made records ------------------------------------------------------

func _aim() -> TowerAim:
	var a := TowerAim.new()
	a.art = BuildingArt.new(DIR)
	return a


## A tower record of def id `key` (its art key): fire interval `fi`, range 6, dead zone `min_r`.
func _tower(key: String, fi := 2.0, min_r := 0.0, targets := "all", id := 1) -> TowerRecord:
	var t := TowerRecord.new()
	t.id = id
	t.def = TowerDef.new()
	t.def.id = key
	t.def.targets = targets
	t.stats = TowerDef.Level.new()
	t.stats.range_cells = 6.0
	t.stats.min_range = min_r
	t.stats.fire_interval = fi
	t.centre = C
	t.cell = Vector2i(5, 5)
	t.branch = ""
	return t


func _enemy(id: int, flying := false, revealed := false) -> EnemyRecord:
	var e := EnemyRecord.new()
	e.id = id
	e.def = EnemyDef.new()
	e.def.flying = flying
	e.revealed = revealed
	return e


## A snapshot of `towers` and `enemies` (ascending ids).
func _snap(towers: Array, enemies: Array = []) -> SimSnapshot:
	var s := SimSnapshot.new()
	for t: TowerRecord in towers:
		s.towers.append(t)
	for e: EnemyRecord in enemies:
		s.enemies.append(e)
	return s


## An enemy `d` cells from C along heading `deg`, as the drawn-position map entry.
func _at(deg: float, d: float) -> Vector2:
	return C + Vector2.from_angle(deg_to_rad(deg)) * d


## |angle difference| of two headings (the sign of a half turn is not defined: PI and -PI).
func _off(a: float, b: float) -> float:
	return absf(angle_difference(a, b))


func _near(a: float, b: float) -> bool:
	return absf(angle_difference(a, b)) < EPS


## Runs `a.update` from board time `from` (exclusive) to `to` in steps of `dt`.
func _run(a: TowerAim, s: SimSnapshot, lp: Dictionary[int, Vector2], from: float, to: float,
		dt := 0.0625) -> void:
	var now := from
	while now < to - 0.0001:
		now += dt
		a.update(s, lp, now)


func _no_pos() -> Dictionary[int, Vector2]:
	return {}


func _pos(id: int, p: Vector2) -> Dictionary[int, Vector2]:
	return {id: p}


func test_a_new_entry_starts_at_the_cards_rest_and_lowest_elevation() -> void:
	var a := _aim()
	var t := _tower(BATTERY)
	assert_float(a.heading(t.id, 9.0)).is_equal(9.0)  # no entry yet: the fallback
	a.update(_snap([t]), _no_pos(), 0.0)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(20.0), EPS)
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(5.0), EPS)


func test_only_towers_whose_card_has_aim_get_an_entry_with_art_else_all_do() -> void:
	var a := _aim()
	var plain := _tower("aim_unused", 2.0, 0.0, "all", 2)  # an -aim.png, no `aim` block
	var other := _tower("no_such_key", 2.0, 0.0, "all", 3)
	a.update(_snap([_tower(RIFLE), plain, other]), _no_pos(), 0.0)
	assert_bool(a.has(1)).is_true()
	assert_bool(a.has(2)).is_false()
	assert_bool(a.has(3)).is_false()
	var bare := TowerAim.new()  # no art: every non-post tower is tracked
	var post := _tower("x", 2.0, 0.0, "all", 4)
	post.post = true
	bare.update(_snap([plain, post]), _no_pos(), 0.0)
	assert_bool(bare.has(2)).is_true()
	assert_bool(bare.has(4)).is_false()


func test_a_shot_snaps_the_heading_to_its_end_and_tracks_its_target() -> void:
	var a := _aim()
	var t := _tower(RIFLE)
	a.update(_snap([t]), _no_pos(), 3.0)  # the clock at 3 s, so the next step is 1/16 s
	a.on_shot(t, {"to": _at(135.0, 4.0), "target": 7}, 3.0)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(135.0), EPS)
	# the target moves: the part follows its drawn position, not the shot's end
	var s := _snap([t], [_enemy(7)])
	a.update(s, _pos(7, _at(-90.0, 3.0)), 3.0625)
	var want := deg_to_rad(135.0) + TowerAim.turn_rate(t) * 0.0625  # the short way: via 180
	assert_float(angle_difference(a.heading(t.id), want)).is_equal_approx(0.0, EPS)


func test_a_turn_is_at_most_rate_times_dt_and_dt_is_clamped() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 2.0)  # TAU / 2 s = 180 deg/s
	assert_float(TowerAim.turn_rate(t)).is_equal_approx(PI, EPS)
	var s := _snap([t], [_enemy(5)])
	var lp := _pos(5, _at(90.0, 3.0))
	a.update(s, lp, 0.0)  # entry at rest 20 deg
	a.update(s, lp, 0.0625)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(20.0) + PI * 0.0625, EPS)
	var h := a.heading(t.id)
	a.update(s, lp, 5.0)  # a 5 s hitch turns by MAX_DT, not by 5 s
	assert_float(a.heading(t.id)).is_equal_approx(h + PI * TowerAim.MAX_DT, EPS)
	_run(a, s, lp, 5.0, 6.0)  # it does arrive, and stays
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(90.0), EPS)


func test_the_turn_rate_is_a_turn_per_fire_interval_clamped() -> void:
	assert_float(TowerAim.turn_rate(_tower(RIFLE, 10.0))).is_equal_approx(TowerAim.TURN_MIN, EPS)
	assert_float(TowerAim.turn_rate(_tower(RIFLE, 2.0))).is_equal_approx(PI, EPS)
	assert_float(TowerAim.turn_rate(_tower(RIFLE, 0.01))).is_equal_approx(TowerAim.TURN_MAX, EPS)
	assert_float(TowerAim.turn_rate(_tower(RIFLE, 0.0))).is_equal_approx(TowerAim.TURN_MAX, EPS)


func test_the_tracked_target_beats_a_nearer_enemy_until_it_is_gone_or_out_of_reach() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 0.5)  # fast: 720 deg/s, arrives within a step
	a.on_shot(t, {"to": _at(180.0, 3.0), "target": 7}, 0.0)
	var s := _snap([t], [_enemy(7), _enemy(8)])
	var lp: Dictionary[int, Vector2] = {7: _at(180.0, 3.0), 8: _at(90.0, 1.0)}  # 8 is nearer
	_run(a, s, lp, 0.0, 0.5)
	assert_float(_off(a.heading(t.id), PI)).is_less(EPS)
	lp[7] = _at(180.0, 6.4)  # past the range 6 but within the slack: still followed
	_run(a, s, lp, 0.5, 1.0)
	assert_float(_off(a.heading(t.id), PI)).is_less(EPS)
	lp[7] = _at(180.0, 6.0 + TowerAim.TRACK_SLACK + 0.1)  # beyond it: dropped, 8 is pre-aimed
	_run(a, s, lp, 1.0, 1.5)
	assert_float(a.heading(t.id)).is_equal_approx(PI / 2.0, EPS)


func test_a_tracked_target_that_left_the_snapshot_or_became_revealed_is_dropped() -> void:
	for revealed in [false, true]:
		var a := _aim()
		var t := _tower(RIFLE, 0.5)
		a.on_shot(t, {"to": _at(180.0, 3.0), "target": 7}, 0.0)
		var seven := _enemy(7, false, revealed)
		var s := _snap([t], [seven, _enemy(8)] if revealed else [_enemy(8)])
		var lp: Dictionary[int, Vector2] = {7: _at(180.0, 3.0), 8: _at(90.0, 2.0)}
		_run(a, s, lp, 0.0, 0.5)
		assert_float(a.heading(t.id)).override_failure_message("revealed %s" % revealed) \
			.is_equal_approx(PI / 2.0, EPS)


func test_pre_aim_turns_to_the_nearest_enemy_in_range_before_any_shot() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 0.5)
	var s := _snap([t], [_enemy(1), _enemy(2)])
	var lp: Dictionary[int, Vector2] = {1: _at(270.0, 5.0), 2: _at(0.0, 2.0)}
	_run(a, s, lp, 0.0, 0.5)
	assert_float(a.heading(t.id)).is_equal_approx(0.0, EPS)  # 2 is nearer
	lp[2] = _at(0.0, 5.5)
	_run(a, s, lp, 0.5, 1.0)
	assert_float(angle_difference(a.heading(t.id), deg_to_rad(270.0))).is_equal_approx(0.0, EPS)


func test_pre_aim_ignores_enemies_outside_range_and_inside_the_dead_zone() -> void:
	var a := _aim()
	var t := _tower(BATTERY, 0.5, 2.0)  # dead zone 2, range 6
	var s := _snap([t], [_enemy(1), _enemy(2)])
	var lp: Dictionary[int, Vector2] = {1: _at(90.0, 1.5), 2: _at(180.0, 6.5)}
	_run(a, s, lp, 0.0, 0.9)  # both out: the part holds its rest heading (idle < 1 s)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(20.0), EPS)
	lp[2] = _at(180.0, 5.99)  # just inside the range: counts
	_run(a, s, lp, 0.9, 1.5)
	assert_float(_off(a.heading(t.id), PI)).is_less(EPS)


func test_pre_aim_skips_revealed_fakes_and_flyers_for_a_ground_only_tower() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 0.5, 0.0, "ground")
	var s := _snap([t], [_enemy(1, false, true), _enemy(2, true), _enemy(3)])
	var lp: Dictionary[int, Vector2] = {1: _at(90.0, 1.0), 2: _at(180.0, 2.0), 3: _at(270.0, 4.0)}
	_run(a, s, lp, 0.0, 0.5)
	assert_float(angle_difference(a.heading(t.id), deg_to_rad(270.0))).is_equal_approx(0.0, EPS)
	# a tower that also shoots air does pre-aim the nearer flyer; a revealed one still never
	var b := _aim()
	var air := _tower(RIFLE, 0.5, 0.0, "all")
	_run(b, _snap([air], s.enemies), lp, 0.0, 0.5)
	assert_float(angle_difference(b.heading(air.id), deg_to_rad(180.0))).is_equal_approx(0.0, EPS)
	assert_bool(TowerAim.can_target(air, _enemy(9, false, true))).is_false()
	assert_bool(TowerAim.can_target(t, _enemy(9, true))).is_false()
	assert_bool(TowerAim.can_target(t, _enemy(9))).is_true()


func test_the_part_holds_for_a_second_then_returns_to_rest_at_90_deg_per_second() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 2.0)  # its own rate 180 deg/s: the return is the slower 90
	var s := _snap([t])
	a.on_shot(t, {"to": _at(180.0, 3.0)}, 0.0)
	_run(a, s, _no_pos(), 0.0, 0.9375)  # 15 steps of 1/16 s: still inside the hold
	assert_float(_off(a.heading(t.id), PI)).is_less(EPS)
	a.update(s, _no_pos(), 1.0)  # one second without a target: the return starts
	assert_float(_off(a.heading(t.id), PI - PI / 2.0 * 0.0625)).is_less(EPS)
	var rest := deg_to_rad(20.0)
	var prev := absf(angle_difference(a.heading(t.id), rest))
	var steps := 1
	while not _near(a.heading(t.id), rest) and steps < 200:
		a.update(s, _no_pos(), 1.0 + 0.0625 * (steps + 1))
		var d := absf(angle_difference(a.heading(t.id), rest))
		assert_float(d).is_less(prev)  # monotone, never overshoots
		prev = d
		steps += 1
	assert_float(a.heading(t.id)).is_equal_approx(rest, 0.0)
	# 160 deg at 90 deg/s: 1.78 s -> 29 steps of 1/16 s
	assert_int(steps).is_between(28, 30)


func test_the_return_also_eases_the_elevation_to_its_lowest() -> void:
	var a := _aim()
	var t := _tower(BATTERY, 2.0, 2.0)
	var s := _snap([t])
	a.on_shot(t, {"to": C + Vector2(6.0, 0.0)}, 0.0)  # at the range: elevation 30 deg
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(30.0), EPS)
	_run(a, s, _no_pos(), 0.0, 6.0)
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(5.0), EPS)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(20.0), EPS)


func test_an_enemy_in_range_during_the_return_turns_the_part_back_at_once() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 2.0)
	a.on_shot(t, {"to": _at(180.0, 3.0)}, 0.0)
	_run(a, _snap([t]), _no_pos(), 0.0, 1.5)
	var h := a.heading(t.id)
	assert_float(_off(h, PI)).is_greater(0.1)  # returning towards 20 deg
	# an enemy on the left: the part turns up towards it at its own rate, not on to the rest
	var s := _snap([t], [_enemy(1)])
	a.update(s, _pos(1, _at(180.0, 4.0)), 1.5 + 0.0625)
	assert_float(a.heading(t.id)).is_equal_approx(h + PI * 0.0625, EPS)
	# it goes again: the one-second wait starts over from the last frame with a target
	var s2 := _snap([t])
	var last := 1.5625
	a.update(s2, _no_pos(), last + 0.5)
	assert_float(a.heading(t.id)).is_equal_approx(h + PI * 0.0625, EPS)  # held


func test_a_shot_during_the_return_snaps_the_part_and_restarts_the_wait() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 2.0)
	var s := _snap([t])
	a.on_shot(t, {"to": _at(180.0, 3.0)}, 0.0)
	_run(a, s, _no_pos(), 0.0, 2.0)  # returning
	assert_float(_off(a.heading(t.id), PI)).is_greater(0.05)
	a.on_shot(t, {"to": _at(90.0, 3.0)}, 2.0)
	assert_float(a.heading(t.id)).is_equal_approx(PI / 2.0, EPS)
	_run(a, s, _no_pos(), 2.0, 2.9375)  # held for the next second
	assert_float(a.heading(t.id)).is_equal_approx(PI / 2.0, EPS)


func test_an_aim_arc_clamps_a_desired_heading_to_the_nearer_end() -> void:
	var a := _aim()
	var t := _tower(HARP, 0.5)  # arc [-60, 60] clockwise from -60, rest 90 -> clamped to 60
	assert_float(TowerAim.rest_of(BuildingArt.new(DIR).card(HARP))).is_equal_approx(
		deg_to_rad(60.0), EPS)
	var s := _snap([t], [_enemy(1)])
	var lp := _pos(1, _at(170.0, 3.0))  # outside the arc, nearer the +60 end
	_run(a, s, lp, 0.0, 0.5)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(60.0), EPS)
	lp = _pos(1, _at(200.0, 3.0))  # nearer the -60 end
	_run(a, s, lp, 0.5, 1.0)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(-60.0), EPS)
	a.on_shot(t, {"to": _at(100.0, 3.0)}, 1.0)  # a shot snap is clamped too
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(60.0), EPS)


func test_a_turn_inside_an_arc_never_sweeps_the_forbidden_sector() -> void:
	var a := _aim()
	var t := _tower(WIDE, 0.5)  # arc [-120, 120]: 120..240 is forbidden; 100 -> -100 is the
	a.on_shot(t, {"to": _at(100.0, 3.0)}, 0.0)  # short way round through 180, the arc's is 200
	var s := _snap([t], [_enemy(1)])
	var lp := _pos(1, _at(-100.0, 3.0))
	var now := 0.0
	var steps := 0
	var centre_seen := false
	while not _near(a.heading(t.id), deg_to_rad(-100.0)) and steps < 100:
		now += 0.0625
		a.update(s, lp, now)
		var deg := rad_to_deg(wrapf(a.heading(t.id), -PI, PI))
		assert_float(absf(deg)).override_failure_message("heading %.1f deg" % deg).is_less(120.01)
		centre_seen = centre_seen or absf(deg) < 60.0
		steps += 1
	assert_bool(_near(a.heading(t.id), deg_to_rad(-100.0))).is_true()
	assert_bool(centre_seen).is_true()  # it went the arc's way, through the middle


func test_the_rest_heading_is_clamped_into_the_arc_on_a_new_entry_and_on_the_return() -> void:
	var a := _aim()
	var t := _tower(HARP, 2.0)
	a.update(_snap([t]), _no_pos(), 0.0)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(60.0), EPS)  # rest 90 -> 60
	a.on_shot(t, {"to": _at(-50.0, 3.0)}, 0.0)
	_run(a, _snap([t]), _no_pos(), 0.0, 5.0)
	assert_float(a.heading(t.id)).is_equal_approx(deg_to_rad(60.0), EPS)


func test_elevation_follows_the_target_distance_between_the_cards_lo_and_hi() -> void:
	var a := _aim()
	var t := _tower(BATTERY, 2.0, 2.0)  # [5, 30] deg over 2..6 cells
	a.on_shot(t, {"to": C + Vector2(2.0, 0.0)}, 0.0)
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(5.0), EPS)
	a.on_shot(t, {"to": C + Vector2(6.0, 0.0)}, 0.0)
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(30.0), EPS)
	a.on_shot(t, {"to": C + Vector2(4.0, 0.0)}, 0.0)
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(17.5), EPS)
	a.on_shot(t, {"to": C + Vector2(9.0, 0.0)}, 0.0)  # clamped
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(30.0), EPS)
	a.on_shot(t, {"to": C + Vector2(0.5, 0.0)}, 0.0)
	assert_float(a.elevation(t.id)).is_equal_approx(deg_to_rad(5.0), EPS)


func test_recoil_is_one_at_the_shot_and_eases_out_over_min_of_cap_and_a_third_of_the_interval() -> void:
	var a := _aim()
	var slow := _tower(RIFLE, 2.0, 0.0, "all", 1)  # 0.3 * 2 = 0.6 -> the 0.25 s cap
	var quick := _tower(RIFLE, 0.5, 0.0, "all", 2)  # 0.15 s
	a.on_shot(slow, {"to": C + Vector2(3, 0)}, 10.0)
	a.on_shot(quick, {"to": C + Vector2(3, 0)}, 10.0)
	assert_float(a.recoil(1, 10.0)).is_equal_approx(1.0, 0.0001)
	assert_float(a.recoil(1, 10.125)).is_equal_approx(0.25, 0.0001)  # (1 - 0.5)^2
	assert_float(a.recoil(1, 10.25)).is_equal(0.0)
	assert_float(a.recoil(2, 10.075)).is_equal_approx(0.25, 0.0001)
	assert_float(a.recoil(2, 10.16)).is_equal(0.0)
	assert_float(a.recoil(2, 9.0)).is_equal(0.0)  # before the shot
	assert_float(a.recoil(99, 10.0)).is_equal(0.0)  # no entry


func test_a_sold_towers_entry_is_dropped_on_the_next_update() -> void:
	var a := _aim()
	var t := _tower(RIFLE)
	var u := _tower(RIFLE, 2.0, 0.0, "all", 2)
	a.update(_snap([t, u]), _no_pos(), 0.0)
	assert_bool(a.has(1) and a.has(2)).is_true()
	a.update(_snap([u]), _no_pos(), 0.0625)
	assert_bool(a.has(1)).is_false()
	assert_bool(a.has(2)).is_true()


func test_a_disabled_tower_holds_its_heading_and_waits_a_second_after_it_is_back() -> void:
	var a := _aim()
	var t := _tower(RIFLE, 0.5)
	a.on_shot(t, {"to": _at(180.0, 3.0)}, 0.0)
	t.disabled = true
	var s := _snap([t], [_enemy(1)])
	var lp := _pos(1, _at(90.0, 3.0))
	_run(a, s, lp, 0.0, 3.0)  # an enemy in range for 3 s, and no return either
	assert_float(_off(a.heading(t.id), PI)).is_less(EPS)
	t.disabled = false
	_run(a, _snap([t]), _no_pos(), 3.0, 3.9375)  # no enemy: held for a full second again
	assert_float(_off(a.heading(t.id), PI)).is_less(EPS)
	_run(a, _snap([t]), _no_pos(), 3.9375, 4.5)
	assert_float(_off(a.heading(t.id), PI)).is_greater(0.05)


# --- part 2: a running game over fixture art ----------------------------------------------------

## Logs every muzzle flash a real draw pass asks for.
class SpyFx:
	extends FxLayer
	var flashes: Array[Dictionary] = []

	func draw_muzzle_flash(at: Vector2, dir: Vector2, r_cells: float, col: Color, k: float) -> void:
		flashes.append({"at": at, "dir": dir, "r": r_cells, "col": col, "k": k})
		super(at, dir, r_cells, col, k)


## A Board over the game's view with the spy fx layer and the fixture-art entity layer.
class SpyBoard:
	extends Board
	var spy := SpyFx.new()

	func _init(v: BoardView, art: BuildingArt) -> void:
		view = v
		camera = BoardCamera.new(view)
		fx_layer = spy
		entity_layer = EntityLayer.new()
		entity_layer.art = art


var _vp: SubViewport
var _game: Game
var _art: BuildingArt


func before_test() -> void:
	var r := GameFixture.v2_board_config()
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7, PackedStringArray())
	await get_tree().process_frame
	_game.sim.state.gold = 100000
	_art = BuildingArt.new(DIR)
	_game.board.entity_layer.art = _art
	_game.board.entity_layer.aims.art = _art


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _land(n: int) -> Vector2i:
	var m := _game.sim.state.map
	var seen := 0
	for y in m.height:
		for x in m.width:
			if m.is_buildable(Vector2i(x, y)):
				if seen == n:
					return Vector2i(x, y)
				seen += 1
	return Vector2i(-1, -1)


func _build(id: String, n := 0) -> TowerRecord:
	var cell := _land(n)
	assert_int(_game.commands.build(id, cell) as int).is_equal(SimCommand.CommandResult.OK)
	GameFixture.sync(_game)
	for t in _game.snapshot.towers:
		if t.cell == cell:
			return t
	return null


## Snaps tower `t`'s aim to ground point `to` (cells) at board time `now` (SHOT data).
func _shot(t: TowerRecord, to: Vector2, now: float) -> void:
	_game.board.entity_layer.aims.on_shot(t, {"to": to, "target": -1}, now)


## Far in the past: a recoil of a shot long ago is 0.
const LONG_AGO := -100.0


func test_a_card_with_an_aim_block_and_a_png_loads_its_part() -> void:
	var c := _art.card(RIFLE)
	assert_bool(c.has_aim()).is_true()
	assert_vector(c.barrel()).is_equal(Vector2(52, 0))


func test_at_heading_zero_without_recoil_the_aim_transform_is_the_plain_card_placement() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var c := _art.card(RIFLE)
	var k := _game.board.view.figure_scale(t.centre)
	_shot(t, t.centre + Vector2(3, 0), LONG_AGO)
	var s := el.card_scale(c, k)
	var top := el.building_top(t.cell)
	var want := top + (c.muzzle - c.foot) * s
	assert_vector(el.muzzle_anchor(t)).is_equal_approx(want, Vector2(1.5, 1.5))
	assert_vector(el.muzzle_at(t.cell)).is_equal_approx(want, Vector2(1.5, 1.5))
	var tr := el.aim_transform(t, c, k)
	assert_vector(tr * c.pivot).is_equal_approx(top + (c.pivot - c.foot) * s, Vector2(1.5, 1.5))
	assert_vector(tr * Vector2.ZERO).is_equal_approx(top - c.foot * s, Vector2(1.5, 1.5))


func test_a_card_without_aim_keeps_its_plain_muzzle() -> void:
	# the mirror of the pins in visual_buildings_test: a card with no aim block is not turned
	var t := _build(RIFLE)
	_game.board.entity_layer.art = BuildingArt.new("res://tests/fixtures/buildings")
	var el := _game.board.entity_layer
	var k := _game.board.view.figure_scale(t.centre)
	var c := el.art.tower_card(t)
	assert_bool(c.has_aim()).is_false()
	var want := el.building_top(t.cell) + (c.muzzle - c.foot) * el.card_scale(c, k)
	assert_vector(el.muzzle_anchor(t)).is_equal_approx(want, Vector2(1.5, 1.5))


func test_heading_west_puts_the_muzzle_left_of_the_pivot_and_never_flips_the_layer_upside_down() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var c := _art.card(RIFLE)
	var k := _game.board.view.figure_scale(t.centre)
	_shot(t, t.centre + Vector2(-3, 0), LONG_AGO)
	var tr := el.aim_transform(t, c, k)
	assert_float((tr * c.muzzle).x).is_less((tr * c.pivot).x - 20.0 * el.card_scale(c, k))
	assert_float(tr.y.y).is_greater(0.0)  # the art's down stays down (mirrored, not rotated)
	_shot(t, t.centre + Vector2(3, 0), LONG_AGO)
	assert_float(el.aim_transform(t, c, k).y.y).is_greater(0.0)


func test_a_barrel_pointing_at_the_viewer_is_shortened_but_not_below_the_floor() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var c := _art.card(RIFLE)
	var k := _game.board.view.figure_scale(t.centre)
	_shot(t, t.centre + Vector2(3, 0), LONG_AGO)
	var tr0 := el.aim_transform(t, c, k)
	var flat := ((tr0 * c.muzzle) - (tr0 * c.pivot)).length()
	_shot(t, t.centre + Vector2(0, 3), LONG_AGO)
	var tr1 := el.aim_transform(t, c, k)
	var toward := ((tr1 * c.muzzle) - (tr1 * c.pivot)).length()
	assert_float(toward).is_less(flat - 1.0)
	assert_float(toward).is_greater_equal(EntityLayer.AIM_SHORTEST * flat - 0.1)


func test_the_coast_battery_muzzle_rises_with_the_target_distance() -> void:
	var t := _build(BATTERY)
	var el := _game.board.entity_layer
	var lo := t.stats.min_range
	var hi := t.stats.range_cells
	assert_float(hi).is_greater(lo)
	_shot(t, t.centre + Vector2(lo, 0), LONG_AGO)
	var near_y := el.muzzle_anchor(t).y
	_shot(t, t.centre + Vector2(hi, 0), LONG_AGO)
	var far_y := el.muzzle_anchor(t).y
	assert_float(far_y).is_less(near_y - 1.0)  # smaller y: higher on screen


func test_after_a_shot_the_muzzle_lies_on_the_screen_ray_towards_the_shots_end() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var view := _game.board.view
	var c := _art.card(RIFLE)
	var k := view.figure_scale(t.centre)
	for deg: float in [0.0, 40.0, 90.0, 150.0, 180.0, -70.0]:
		var to := t.centre + Vector2.from_angle(deg_to_rad(deg)) * 3.0
		_shot(t, to, LONG_AGO)
		var tr := el.aim_transform(t, c, k)
		var h0 := view.cell_h(t.cell) + EntityLayer.PLINTH_H \
			+ (c.foot.y - c.pivot.y) / c.px_per_cell
		var base := view.project(t.centre, h0)
		var ray := view.project(to, h0) - base
		var barrel := (tr * c.muzzle) - (tr * c.pivot)
		assert_float(absf(rad_to_deg(ray.angle_to(barrel)))).override_failure_message(
			"heading %s: ray %s barrel %s" % [deg, ray, barrel]).is_less(2.0)


func test_a_shot_event_through_the_board_snaps_the_layer_before_the_effect_is_built() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var to := t.centre + Vector2(0, 3)
	var ev := SimEvent.new(SimEvent.Type.SHOT, 0, t.id, {"def": t.def.id, "target": 0,
		"hits": [], "to": to, "miss": false, "astray": false})
	_game.board.on_event(ev)
	assert_float(el.aims.heading(t.id)).is_equal_approx(PI / 2.0, EPS)
	assert_bool(_game.board.fx_layer.effects.is_empty()).is_false()


func test_recoil_pulls_the_muzzle_a_tenth_of_the_barrel_back_and_is_gone_after_its_time() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var board := _game.board
	var c := _art.card(RIFLE)
	var k := board.view.figure_scale(t.centre)
	board.time = 50.0
	_shot(t, t.centre + Vector2(3, 0), board.time)
	var muzzle_shot := el.muzzle_anchor(t)
	board.time = 60.0  # 10 s later, explicitly: no clocks
	var pivot := el.aim_transform(t, c, k) * c.pivot  # recoil-free now
	var len_rest := (el.muzzle_anchor(t) - pivot).length()
	assert_float((muzzle_shot - pivot).length() / len_rest).is_equal_approx(
		1.0 - EntityLayer.AIM_RECOIL, 0.01)


func test_the_searchlight_lamp_follows_the_sweep_angle_at_a_fixed_elevation() -> void:
	var t := _build(LIGHT)
	var el := _game.board.entity_layer
	var board := _game.board
	var c := _art.card(LIGHT)
	assert_bool(c.aim_over).is_true()
	board.time = 1.25
	assert_float(el.aim_heading(t, c)).is_equal_approx(el.searchlight_heading(), 0.0)
	assert_float(el.searchlight_heading()).is_equal_approx(
		1.25 * TAU / EntityLayer.SEARCH_SWEEP_SECONDS, EPS)
	assert_float(el.aim_elevation(t, c)).is_equal_approx(deg_to_rad(-15.0), EPS)
	board.time = 3.5
	assert_float(el.aim_heading(t, c)).is_equal_approx(
		3.5 * TAU / EntityLayer.SEARCH_SWEEP_SECONDS, EPS)
	# its own aim entry (a SHOT would make one) does not steer the lamp
	_shot(t, t.centre + Vector2(3, 0), LONG_AGO)
	assert_float(el.aim_heading(t, c)).is_equal_approx(
		3.5 * TAU / EntityLayer.SEARCH_SWEEP_SECONDS, EPS)


func test_the_aim_layer_goes_behind_the_body_only_when_pointing_away_and_not_over() -> void:
	var t := _build(RIFLE)
	var el := _game.board.entity_layer
	var c := _art.card(RIFLE)
	_shot(t, t.centre + Vector2(0, -3), LONG_AGO)  # away from the viewer
	assert_bool(el.aim_behind(t, c)).is_true()
	_shot(t, t.centre + Vector2(0, 3), LONG_AGO)
	assert_bool(el.aim_behind(t, c)).is_false()
	_shot(t, t.centre + Vector2(3, 0), LONG_AGO)  # level: not past the 20 degrees
	assert_bool(el.aim_behind(t, c)).is_false()
	var lamp := _build(LIGHT, 1)
	var lc := _art.card(LIGHT)
	_game.board.time = 0.75 * EntityLayer.SEARCH_SWEEP_SECONDS  # the sweep points away
	assert_float(sin(el.aim_heading(lamp, lc))).is_less(-0.9)
	assert_bool(el.aim_behind(lamp, lc)).is_false()  # `over`


# --- part 2b: the shot origin latch and the muzzle flash ----------------------------------------

## A spy board whose fx layer builds the SHOT effect of tower `t` aimed at `to`; returns the
## effect (the one the layer holds) after the entity layer has taken the same shot.
func _fire(b: SpyBoard, t: TowerRecord, to: Vector2) -> Dictionary:
	b.entity_layer.aims.art = _art
	b.spy.effects.clear()  # an older shot would be drawn (and logged) again
	var ev := SimEvent.new(SimEvent.Type.SHOT, 0, t.id, {"def": t.def.id, "target": 0,
		"hits": [], "to": to, "miss": false, "astray": false})
	b.on_event(ev)
	return b.spy.effects.back()


func _spy_board() -> SpyBoard:
	var b := SpyBoard.new(_game.board.view, _art)
	b.game = _game
	_vp.add_child(b)
	await get_tree().process_frame
	return b


## Draws `fx` once with `elapsed` seconds gone and returns the flashes that pass logged.
func _draw_at(b: SpyBoard, fx: Dictionary, elapsed: float) -> Array[Dictionary]:
	b.spy.flashes.clear()
	fx["ttl"] = float(fx["dur"]) - elapsed
	b.spy.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	return b.spy.flashes.duplicate()


func test_the_shot_origin_is_latched_at_the_first_frame_while_the_barrel_turns_on() -> void:
	var t := _build(BATTERY)
	var b := await _spy_board()
	var el := b.entity_layer
	var fx := {"from": t.centre}
	b.entity_layer.aims.on_shot(t, {"to": t.centre + Vector2(4, 0)}, LONG_AGO)
	var first := b.spy.shot_origin(fx)
	assert_bool(fx.has("muzzle_off")).is_true()
	assert_vector(first).is_equal_approx(el.muzzle_at(t.cell), Vector2(1.5, 1.5))
	# the barrel swings the other way (and up): the muzzle moves, the latched origin does not
	el.aims.on_shot(t, {"to": t.centre + Vector2(-5, 0)}, LONG_AGO)
	assert_float(el.muzzle_at(t.cell).distance_to(first)).is_greater(5.0)
	assert_vector(b.spy.shot_origin(fx)).is_equal(first)


func test_the_latched_origin_rides_with_the_tower_when_the_view_zooms() -> void:
	var t := _build(BATTERY)
	var b := await _spy_board()
	var fx := {"from": t.centre}
	b.entity_layer.aims.on_shot(t, {"to": t.centre + Vector2(4, 0)}, LONG_AGO)
	var at1 := b.spy.shot_origin(fx)
	var anchor1 := b.entity_layer.tower_anchor(t.cell)
	var view := _game.board.view
	view.set_target(view.proj.target, view.proj.distance / 2.0)
	var at2 := b.spy.shot_origin(fx)
	var anchor2 := b.entity_layer.tower_anchor(t.cell)
	assert_float(anchor2.distance_to(anchor1)).is_greater(0.5)  # the view really moved
	# offset from the tower's anchor scales with the figure, not the screen
	assert_float((at2 - anchor2).length()).is_not_equal(0.0)
	assert_vector((at2 - anchor2).normalized()).is_equal_approx((at1 - anchor1).normalized(),
		Vector2(0.02, 0.02))


func test_each_gun_flashes_at_its_muzzle_in_its_first_frame_and_not_after_its_flash_time() -> void:
	var b := await _spy_board()
	var cases := [
		[RIFLE, 0, FxLayer.TRACER_MUZZLE, FxLayer.TRACER_FLASH_CELLS],
		[HARP, 1, FxLayer.HARPOON_MUZZLE, FxLayer.HARPOON_FLASH_CELLS],
		[BATTERY, 2, FxLayer.SHELL_MUZZLE, FxLayer.SHELL_FLASH_CELLS],
	]
	for c: Array in cases:
		var t := _build(c[0], c[1])
		var to := t.centre + Vector2(3.0, 0.0)
		var fx := _fire(b, t, to)
		var want := b.entity_layer.muzzle_at(t.cell)
		var first := await _draw_at(b, fx, 0.0)
		assert_int(first.size()).override_failure_message("%s first frame" % c[0]).is_equal(1)
		assert_vector(first[0]["at"]).override_failure_message("%s at" % c[0]) \
			.is_equal_approx(want, Vector2(1.5, 1.5))
		assert_float(first[0]["r"]).override_failure_message("%s size" % c[0]).is_equal(c[3])
		assert_float(first[0]["k"]).is_equal_approx(1.0, 0.0001)
		var mid := await _draw_at(b, fx, c[2] * 0.5)
		assert_int(mid.size()).override_failure_message("%s mid" % c[0]).is_equal(1)
		assert_float(mid[0]["k"]).is_equal_approx(0.5, 0.01)
		var after := await _draw_at(b, fx, c[2] + 0.01)
		assert_int(after.size()).override_failure_message("%s after" % c[0]).is_equal(0)


func test_the_flash_colours_the_tracer_in_its_look_and_harpoon_and_shell_in_powder() -> void:
	var b := await _spy_board()
	var t := _build(RIFLE, 0)
	var fx := _fire(b, t, t.centre + Vector2(3, 0))
	var f := await _draw_at(b, fx, 0.0)
	var look: Color = fx["color"]
	assert_bool(Color(f[0]["col"], 1.0) == Color(look, 1.0)).override_failure_message(
		"flash %s look %s" % [f[0]["col"], look]).is_true()
	assert_bool(Color(f[0]["col"], 1.0) == Color(FxLayer.FLASH_POWDER, 1.0)).is_false()
	for key: String in [HARP, BATTERY]:
		var u := _build(key, 1 if key == HARP else 2)
		var g := _fire(b, u, u.centre + Vector2(3, 0))
		var gf := await _draw_at(b, g, 0.0)
		assert_int(gf.size()).override_failure_message("%s flashes" % key).is_equal(1)
		assert_bool(Color(gf[0]["col"], 1.0) == Color(FxLayer.FLASH_POWDER, 1.0)) \
			.override_failure_message("%s: %s" % [key, gf[0]["col"]]).is_true()


func test_the_flash_points_along_the_shot_and_the_shell_leaves_the_muzzle() -> void:
	var b := await _spy_board()
	var t := _build(BATTERY)
	var fx := _fire(b, t, t.centre + Vector2(4, 0))
	var f := await _draw_at(b, fx, 0.0)
	var latched := b.spy.shot_origin(fx)
	assert_vector(f[0]["at"]).is_equal_approx(latched, Vector2(0.01, 0.01))
	var dir: Vector2 = f[0]["dir"]
	assert_float(dir.length()).is_greater(0.0)
	var b_end := _game.board.view.on_surface(fx["end"])
	assert_float(absf(rad_to_deg(dir.angle_to(b_end - latched)))).is_less(1.0)
	# and not from the tower's base cell centre
	assert_float(latched.distance_to(_game.board.view.on_surface(fx["from"]))).is_greater(5.0)


# --- part 3: shipped art and isolation -----------------------------------------------------------

func test_the_twelve_shipped_aim_keys_load_with_an_aim_layer_and_no_other_tower_key_does() -> void:
	var shipped := BuildingArt.new()
	var keys := []
	for base: String in ["coast_battery", "harpooner", "searchlight", "rifleman"]:
		keys.append_array([base, base + "-l3a", base + "-l3b"])
	for k: String in keys:
		var c := shipped.card(k)
		assert_object(c).override_failure_message(k).is_not_null()
		assert_bool(c.has_aim()).override_failure_message(k).is_true()
	var d := DirAccess.open("res://assets/buildings")
	for sub in d.get_directories():
		if sub in keys:
			continue
		var c := shipped.card(sub)
		if c != null:
			assert_bool(c.has_aim()).override_failure_message("%s has an aim layer" % sub).is_false()


func test_the_shipped_coast_battery_pivots_at_its_slit_and_the_searchlight_has_a_lit_lamp() -> void:
	var shipped := BuildingArt.new()
	var cb := shipped.card("coast_battery")
	assert_vector(cb.pivot).is_equal(Vector2(80, 170))
	assert_vector(cb.muzzle).is_equal(Vector2(154, 170))
	var sl := shipped.card("searchlight")
	assert_object(sl.aim_glow).is_not_null()
	assert_bool(sl.aim_over).is_true()
	assert_vector(sl.aim_elevation).is_equal_approx(Vector2(deg_to_rad(-15.0), deg_to_rad(-15.0)),
		Vector2(EPS, EPS))
	for k: String in ["harpooner", "harpooner-l3a", "harpooner-l3b", "searchlight",
			"searchlight-l3a", "searchlight-l3b"]:
		assert_object(shipped.card(k).glow).override_failure_message(k).is_null()


func test_tower_aim_reads_no_simulation_and_cannot_tell_a_fake() -> void:
	var src := FileAccess.get_file_as_string("res://scenes/board/tower_aim.gd")
	assert_str(src).is_not_empty()
	for word: String in ["Simulation", "game.sim", ".sim.", "SimTower", "SimEnemy", "is_fake",
			"randi", "randf", "RandomNumberGenerator"]:
		assert_bool(src.contains(word)).override_failure_message(word).is_false()
	for rx: String in ["\\bsim\\.", "\\bSimState\\b", "\\bSimRng\\b"]:
		assert_object(RegEx.create_from_string(rx).search(src)).override_failure_message(rx).is_null()
