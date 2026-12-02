class_name FloodConfigTest
extends FloodTestBase
## LT-181 (docs/design/LT-179-flood.md §2): the wave `flood` block in waves.json. The block
## sits on the SECOND wave (index 1), so every error path must name waves[1].flood.
##
## Behaviour (LT-179/S2 list) -> tests:
##   2  test_bad_flood_block_is_a_load_error_at_its_path (unknown key, volume 0 / missing,
##      negative deep_ones / at_s / rise_s / fall_s, falloff "exp", non-object),
##      test_valid_block_parses_with_defaults
##   3  test_missing_deep_one_is_a_load_error, test_flying_deep_one_is_a_load_error,
##      test_flying_deep_one_without_a_flood_block_loads


func _waves(block: Variant) -> Array:
	return [wave(one_hybrid()), {"groups": one_hybrid(), "flood": block}]


func _load(block: Variant, fn := Callable()) -> ConfigLoadResult:
	return fload(STRAIGHT, _waves(block), {}, fn)


func _assert_error(r: ConfigLoadResult, prefix: String) -> void:
	assert_bool(r.ok).override_failure_message("loaded, expected %s" % prefix).is_false()
	assert_bool(has_error_line(r.errors, prefix)) \
		.override_failure_message("no error starting %s in:\n%s" % [prefix, "\n".join(r.errors)]) \
		.is_true()


func test_bad_flood_block_is_a_load_error_at_its_path() -> void:
	const P := "waves.json: waves[1].flood"
	var cases := [
		[{"volume": 3, "deep_ones": 1, "depth": 2}, P + ".depth:"],
		[{"volume": 0, "deep_ones": 1}, P + ".volume:"],
		[{"deep_ones": 1}, P],
		[{"volume": 3, "deep_ones": -1}, P + ".deep_ones:"],
		[{"volume": 3, "deep_ones": 1, "at_s": -1.0}, P + ".at_s:"],
		[{"volume": 3, "deep_ones": 1, "rise_s": -0.5}, P + ".rise_s:"],
		[{"volume": 3, "deep_ones": 1, "fall_s": -2.0}, P + ".fall_s:"],
		[{"volume": 3, "deep_ones": 1, "falloff": "exp"}, P + ".falloff:"],
		[5, P + ":"],
		[[1, 2], P + ":"],
	]
	for c: Array in cases:
		_assert_error(_load(c[0]), c[1])
	# the missing `volume` names the key
	var r := _load({"deep_ones": 1})
	assert_bool("\n".join(r.errors).contains("volume")).is_true()


func test_valid_block_parses_with_defaults() -> void:
	var r := _load({"volume": 3, "deep_ones": 0})
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	assert_object(r.config.waves.waves[0].flood).is_null()
	var f := r.config.waves.waves[1].flood
	assert_int(f.volume).is_equal(3)
	assert_int(f.deep_ones).is_equal(0)
	assert_float(f.at_s).is_equal(0.0)
	assert_float(f.rise_s).is_equal(3.0)
	assert_float(f.fall_s).is_equal(3.0)
	assert_str(f.falloff).is_equal("linear")
	var full := _load(flood(5, 4, 1.5, 0.0, 2.0, "front"))
	assert_bool(full.ok).override_failure_message("\n".join(full.errors)).is_true()
	var g := full.config.waves.waves[1].flood
	assert_array([g.volume, g.deep_ones, g.at_s, g.rise_s, g.fall_s, g.falloff]) \
		.is_equal([5, 4, 1.5, 0.0, 2.0, "front"])


func test_missing_deep_one_is_a_load_error() -> void:
	var r := _load({"volume": 3, "deep_ones": 1}, func(dir: String) -> void:
		edit(dir, ENEMIES, func(root: Dictionary) -> void: root["enemies"].erase("deep_one")))
	_assert_error(r, "waves.json: waves[1].flood: needs enemy \"deep_one\"")


func test_flying_deep_one_is_a_load_error() -> void:
	var r := _load({"volume": 3, "deep_ones": 1}, func(dir: String) -> void:
		edit(dir, ENEMIES, func(root: Dictionary) -> void:
			root["enemies"]["deep_one"]["flying"] = true))
	_assert_error(r, "waves.json: waves[1].flood: ")
	assert_bool("\n".join(r.errors).contains("flying")).is_true()


func test_flying_deep_one_without_a_flood_block_loads() -> void:
	var r := fload(STRAIGHT, [wave(one_hybrid()), wave(one_hybrid())], {},
		func(dir: String) -> void:
			edit(dir, ENEMIES, func(root: Dictionary) -> void:
				root["enemies"]["deep_one"]["flying"] = true))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
