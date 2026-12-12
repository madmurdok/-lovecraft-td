class_name BeamApexTest
extends WaveTestBase
## LT-243 (docs/design/LT-242-lighthouse-look.md §4.2, §5, §8 "the lit test follows the drawn
## cone"): the sim's lit test with economy beam.apex_north_cells s. s = 0 is the LT-26 cone
## exactly; s > 0 lights exactly the cone the view draws (the light's transform
## Lighting.beam_transform: apex s cells north of the centre, far end unchanged, the texture's
## wedge of half angle atan(half_width_ratio) inside the unit disc). Map: TowerTestBase ROWS.

const ANGLES: Array[float] = [0.3, 1.2, 2.5, -0.7, -2.0, PI]
const STEP := 0.71  ## cells between sample points (not a divisor of the reach: no point on an edge)
const MARGIN := 1.0e-3  ## sample points this close to a drawn edge (reach units) are skipped


func before() -> void:
	lit_beam = true  # the default fixture darkens the beam (SimTestBase)


## tsim (phase NONE: the beam shines) with a still beam, `count` beams and apex s.
func _sim(count: int, s: float) -> Simulation:
	var sim := tsim()
	sim.config.economy.beam.turn_t = 0.0
	sim.config.economy.beam.levels[2].beams = count if count == 8 else 4
	sim.state.lighthouse_level = {1: 0, 2: 1, 4: 2, 8: 2}[count]
	assert_int(sim.beam_count()).is_equal(count)
	sim.config.economy.beam.apex_north_cells = s
	return sim


func _aim(sim: Simulation, angle: float) -> void:
	var d := Vector2.from_angle(angle)
	sim.state.beam_dx = d.x
	sim.state.beam_dy = d.y
	sim.state.prev_beam_dx = d.x
	sim.state.prev_beam_dy = d.y


## The shipped apex (the painted lamp's), > 0.
func _shipped() -> float:
	var s := real_config().economy.beam.apex_north_cells
	assert_float(s).is_greater(0.5)
	return s


## Sample offsets from the lighthouse centre over the reach's square.
func _points(reach: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var y := -reach - 1.0
	while y <= reach + 1.0:
		var x := -reach - 1.0
		while x <= reach + 1.0:
			out.append(Vector2(x, y))
			x += STEP
		y += STEP
	return out


## The LT-26 §1.1 rule as it was before LT-243 (v = p - L): |v|² <= R², v·d > 0,
## cross(v, d)² <= k² (v·d)² for some beam d.
func _lt26(dirs: Array[Vector2], k: float, reach: float, v: Vector2) -> bool:
	if v.x * v.x + v.y * v.y > reach * reach:
		return false
	for d in dirs:
		var dot := v.x * d.x + v.y * d.y
		if dot <= 0.0:
			continue
		var cross := v.x * d.y - v.y * d.x
		if cross * cross <= k * k * dot * dot:
			return true
	return false


## The drawn cone of each beam: the inverse of the light's transform (Lighting.beam_transform
## with the centre at 0 and 1 px per cell, apex s north) per beam direction.
func _inverses(dirs: Array[Vector2], reach: float, s: float) -> Array[Transform2D]:
	var out: Array[Transform2D] = []
	for d in dirs:
		out.append(Lighting.beam_transform(d.angle(), Vector2.ZERO, Vector2(0.0, -s), reach)
			.affine_inverse())
	return out


## The offset v (cells) through each inverse in reach units q: lit inside the unit disc,
## ahead (q.x > 0) and within the half width (|q.y| <= k q.x), the texture's wedge.
## Returns 1 lit, 0 dark, -1 within MARGIN of an edge (not judged).
func _drawn(invs: Array[Transform2D], k: float, reach: float, v: Vector2) -> int:
	var near := false
	for inv in invs:
		var q := inv * v / reach
		for e: float in [q.length() - 1.0, q.x, absf(q.y) - k * q.x]:
			if absf(e) < MARGIN:
				near = true
		if q.length() <= 1.0 and q.x > 0.0 and absf(q.y) <= k * q.x:
			return 1
	return -1 if near else 0


func _lit(sim: Simulation, v: Vector2) -> bool:
	var lh := sim.config.map.lighthouse_centre()
	return sim._is_lit(lh.x + v.x, lh.y + v.y)


# --- s = 0: the LT-26 cone, unchanged ------------------------------------------------------

func test_apex_zero_lights_exactly_the_lt26_cone() -> void:
	for count: int in [1, 2, 4, 8]:
		var sim := _sim(count, 0.0)
		var k := sim.config.economy.beam.half_width_ratio
		var reach := sim.config.economy.beam.reach_cells
		var lit := 0
		for angle in ANGLES:
			_aim(sim, angle)
			var dirs := sim.beam_directions(1.0)
			assert_int(dirs.size()).is_equal(count)
			for v in _points(reach):
				var want := _lt26(dirs, k, reach, v)
				lit += int(want)
				assert_bool(_lit(sim, v)).override_failure_message(
					"%d beams, angle %s, v %s" % [count, angle, v]).is_equal(want)
		assert_int(lit).is_greater(0)


# --- s > 0: the drawn (sheared) cone -------------------------------------------------------

func test_sheared_lit_cells_are_the_drawn_cone() -> void:
	for s: float in [_shipped(), 1.5]:
		for count: int in [1, 2, 4, 8]:
			var sim := _sim(count, s)
			var k := sim.config.economy.beam.half_width_ratio
			var reach := sim.config.economy.beam.reach_cells
			var judged := 0
			var differs := 0  # points where the sheared cone and the LT-26 one disagree
			for angle in ANGLES:
				_aim(sim, angle)
				var dirs := sim.beam_directions(1.0)
				var invs := _inverses(dirs, reach, s)
				for v in _points(reach):
					var want := _drawn(invs, k, reach, v)
					if want < 0:
						continue
					judged += 1
					if (want == 1) != _lt26(dirs, k, reach, v):
						differs += 1
					assert_bool(_lit(sim, v)).override_failure_message(
						"s %s, %d beams, angle %s, v %s" % [s, count, angle, v]).is_equal(want == 1)
			assert_int(judged).is_greater(1000)
			assert_int(differs).override_failure_message("s %s pins nothing" % s).is_greater(10)


func test_sheared_apex_sits_north_and_the_far_end_stays() -> void:
	var s := _shipped()
	var sim := _sim(1, s)
	var reach := sim.config.economy.beam.reach_cells
	for angle in ANGLES:
		var d := Vector2.from_angle(angle)
		_aim(sim, angle)
		var msg := "angle %s" % angle
		# just past the apex, s cells north of the centre, along the axis (apex -> far end)
		var axis := (reach * d + Vector2(0.0, s)).normalized()
		assert_bool(_lit(sim, Vector2(0.0, -s) + axis * 0.3)).override_failure_message(msg) \
			.is_true()
		assert_bool(_lit(sim, Vector2(0.0, -s) - axis * 0.3)).override_failure_message(msg) \
			.is_false()  # behind the apex
		# the far end is where the unsheared cone's is
		assert_bool(_lit(sim, d * reach * 0.99)).override_failure_message(msg).is_true()
		assert_bool(_lit(sim, d * reach * 1.01)).override_failure_message(msg).is_false()
	# by the centre on the axis: lit by the unsheared cone, not by the sheared one (apex moved)
	_aim(sim, PI)
	assert_bool(_lit(sim, Vector2(-0.3, 0.0))).is_false()
	sim.config.economy.beam.apex_north_cells = 0.0
	assert_bool(_lit(sim, Vector2(-0.3, 0.0))).is_true()
