class_name RiftConfigTest
extends FloodTestBase
## LT-193 (docs/design/LT-192-rifts.md §1; owner Q4): the wave `rift` block in waves.json and
## its cross-checks R1-R3. Written from the note's tables (keys, defaults, paths, messages).
## Parse cases use the one-front STRAIGHT map (a rift there is legal, §1) with the block on
## the SECOND wave, so every path must name waves[1].rift. R1/R2 use the two-front
## RiftRulesTest.LONG map.
##
## Behaviour (§11) -> tests:
##   1  test_valid_block_parses_with_defaults, test_bad_rift_block_is_a_load_error_at_its_path,
##      test_unknown_and_duplicate_types_error_at_their_spawn
##   2  test_r1_rift_on_a_sea_wave, test_r2_type_without_a_land_front,
##      test_r3_flying_type_is_a_load_error_on_any_map (owner Q4),
##      test_rift_errors_come_after_the_older_cross_checks

const P := "waves.json: waves[1].rift"


func _block(extra := {}) -> Dictionary:
	var b := {"count": 2, "near": 3, "spread": 1,
		"spawns": [{"type": "hybrid", "count": 4}]}
	b.merge(extra, true)
	return b


func _load(block: Variant, fn := Callable()) -> ConfigLoadResult:
	return fload(STRAIGHT, [wave(one_hybrid()), {"groups": one_hybrid(), "rift": block}],
		{}, fn)


## LONG as a two-front map with `waves`; `fn(dir)` may edit more.
func _tload(waves: Array, fn := Callable()) -> ConfigLoadResult:
	return fload(RiftRulesTest.LONG, waves, BARR_OFF_FLOOR_2, func(dir: String) -> void:
		edit(dir, MAP, func(root: Dictionary) -> void: root["two_front"] = true)
		if fn.is_valid():
			fn.call(dir))


func _side(side: String, rift_block := {}) -> Dictionary:
	var x := {"side": side}
	if not rift_block.is_empty():
		x["rift"] = rift_block
	return wave(one_hybrid(), {}, x)


func _assert_error(r: ConfigLoadResult, prefix: String, fragment := "") -> void:
	var all := "\n".join(r.errors)
	assert_bool(r.ok).override_failure_message("loaded, expected %s" % prefix).is_false()
	var hit := false
	for e in r.errors:
		if e.begins_with(prefix) and (fragment.is_empty() or e.contains(fragment)):
			hit = true
	assert_bool(hit).override_failure_message("no error %s ... %s in:\n%s"
		% [prefix, fragment, all]).is_true()


func _index_of(r: ConfigLoadResult, prefix: String) -> int:
	for i in r.errors.size():
		if r.errors[i].begins_with(prefix):
			return i
	return -1


# --- 1: parse -------------------------------------------------------------------------------------

func test_valid_block_parses_with_defaults() -> void:
	var r := _load(_block())
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_object(r.config.waves.waves[0].rift).is_null()
	var f := r.config.waves.waves[1].rift
	assert_array([f.count, f.near, f.spread, f.at_s, f.open_s]).is_equal([2, 3, 1, 0.0, 8.0])
	assert_int(f.spawns.size()).is_equal(1)
	assert_str(f.spawns[0].enemy_id).is_equal("hybrid")
	assert_int(f.spawns[0].count).is_equal(4)
	var full := _load(_block({"near": 0, "spread": 0, "at_s": 1.5, "open_s": 0.0, "spawns": [
		{"type": "cultist", "count": 1}, {"type": "hybrid", "count": 6}]}))
	assert_bool(full.ok).override_failure_message("\n".join(full.errors)).is_true()
	var g := full.config.waves.waves[1].rift
	assert_array([g.near, g.spread, g.at_s, g.open_s]).is_equal([0, 0, 1.5, 0.0])
	assert_array(g.spawns.map(func(s: WavesConfig.Rift.Spawn) -> String: return s.enemy_id)) \
		.is_equal(["cultist", "hybrid"])  # data order


func test_bad_rift_block_is_a_load_error_at_its_path() -> void:
	var cases := [
		[_block({"depth": 2}), P + ".depth:"],
		[_block({"count": 0}), P + ".count:"],
		[_block({"near": -1}), P + ".near:"],
		[_block({"spread": -1}), P + ".spread:"],
		[_block({"at_s": -1.0}), P + ".at_s:"],
		[_block({"open_s": -0.5}), P + ".open_s:"],
		[_block({"spawns": []}), P + ".spawns:"],
		[_block({"spawns": [{"type": "hybrid", "count": 0}]}), P + ".spawns[0].count:"],
		[5, P + ":"],
	]
	for c: Array in cases:
		_assert_error(_load(c[0]), c[1])
	for key in ["count", "near", "spread", "spawns"]:
		var b := _block()
		b.erase(key)
		_assert_error(_load(b), P, key)


func test_unknown_and_duplicate_types_error_at_their_spawn() -> void:
	_assert_error(_load(_block({"spawns": [{"type": "hybrid", "count": 1},
		{"type": "zzz", "count": 1}]})), P + ".spawns[1]", "unknown enemy \"zzz\"")
	_assert_error(_load(_block({"spawns": [{"type": "hybrid", "count": 1},
		{"type": "cultist", "count": 1}, {"type": "hybrid", "count": 2}]})),
		P + ".spawns[2]", "duplicate type \"hybrid\"")


# --- 2: cross-checks ------------------------------------------------------------------------------

func test_r1_rift_on_a_sea_wave() -> void:
	var r := _tload([_side("land"), _side("sea", _block())])
	assert_array(r.errors).contains(
		["waves.json: waves[1].rift: a rift needs side \"land\", the wave's side is \"sea\""])
	# the same block on a land wave loads
	var ok := _tload([_side("land"), _side("land", _block())])
	assert_bool(ok.ok).override_failure_message("\n".join(ok.errors)).is_true()


func test_r2_type_without_a_land_front() -> void:
	var r := _tload([_side("land"), _side("land", _block({"spawns": [
		{"type": "hybrid", "count": 1}, {"type": "cultist", "count": 1}]}))],
		func(dir: String) -> void:
			edit(dir, ENEMIES, func(root: Dictionary) -> void:
				root["enemies"]["cultist"]["fronts"] = ["sea"]))
	_assert_error(r, P + ".spawns[1].type: ", "enemy \"cultist\" has no front \"land\"")
	assert_bool(has_error_line(r.errors, P + ".spawns[0]")).is_false()


func test_r3_flying_type_is_a_load_error_on_any_map() -> void:
	const MSG := "enemy \"night_gaunt\" must not be flying (it walks a field route)"
	var spawns := {"spawns": [{"type": "hybrid", "count": 1}, {"type": "night_gaunt", "count": 1}]}
	# one-front map
	var one := _load(_block(spawns))
	assert_array(one.errors).contains([P + ".spawns[1].type: " + MSG])
	# two-front map, land wave
	var two := _tload([_side("land"), _side("land", _block(spawns))])
	assert_array(two.errors).contains([P + ".spawns[1].type: " + MSG])
	# night_gaunt is flying in the data (else the cases above say nothing)
	var plain := _load(_block())
	assert_bool(plain.config.enemies["night_gaunt"].flying).is_true()


func test_rift_errors_come_after_the_older_cross_checks() -> void:
	# wave 0: a route error, wave 1: a missing side (X2), wave 2: R3. Rift errors come last
	# whatever the wave order.
	var r := _tload([
		_side("land", _block({"spawns": [{"type": "night_gaunt", "count": 1}]})),
		wave(one_hybrid()),
		{"groups": [{"type": "hybrid", "count": 1, "interval": 0.0, "delay": 0.0,
			"route": "nowhere"}], "side": "land"},
	])
	var msg := "\n".join(r.errors)
	var at_route := _index_of(r, "waves.json: waves[2].groups[0].route: ")
	var at_side := _index_of(r, "waves.json: waves[1]: ")
	var at_rift := _index_of(r, "waves.json: waves[0].rift.spawns[0].type: ")
	assert_int(at_route).override_failure_message(msg).is_greater_equal(0)
	assert_int(at_side).override_failure_message(msg).is_greater(at_route)
	assert_int(at_rift).override_failure_message(msg).is_greater(at_side)
