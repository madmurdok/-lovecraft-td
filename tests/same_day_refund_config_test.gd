class_name SameDayRefundConfigTest
extends ConfigTestBase
## LT-169: economy.json same_day_refund_ratio is required and must be in 0..1.

const EC := "economy.json"
const KEY := "same_day_refund_ratio"


func test_missing_ratio_is_rejected() -> void:
	var r := load_json_edit(EC, func(d: Dictionary) -> void: d.erase(KEY))
	assert_rejected(r, EC, KEY)


func test_out_of_range_ratio_is_rejected() -> void:
	var r := load_json_edit(EC, func(d: Dictionary) -> void: d[KEY] = 1.5)
	assert_rejected(r, EC, KEY, "must be <=")
	var r2 := load_json_edit(EC, func(d: Dictionary) -> void: d[KEY] = -0.1)
	assert_rejected(r2, EC, KEY, "must be >=")


func test_in_range_ratio_is_parsed() -> void:
	var r := load_json_edit(EC, func(d: Dictionary) -> void: d[KEY] = 0.5)
	assert_bool(r.ok).is_true()
	assert_float(r.config.economy.same_day_refund_ratio).is_equal(0.5)
