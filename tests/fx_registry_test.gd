class_name FxRegistryTest
extends GdUnitTestSuite
## LT-137 pins P1, P3, P4, P6, P7 (docs/design/LT-137-fx-registry.md section 5): the fx renderer
## registry is complete, shares one instance per kind, carries the built-in look colours as
## fallbacks, an unknown kind draws nothing, and fx_layer.gd holds no kind ladder any more.

const UPRIGHT := ["astray", "dynamite", "harpoon", "lift", "shell", "tracer"]
const GROUND := ["astray", "banish", "beam", "blast", "death", "dissolve", "dynamite", "leak",
	"lift", "shell", "wave"]
const EVENT_KINDS := ["astray", "blast", "death", "dissolve", "leak", "lift"]
const FX_LAYER := "res://scenes/board/fx_layer.gd"

# The built-in looks that carry an accent, with the FxLayer constant it must be.
const ACCENTS := {"wave": FxLayer.WAVE_FILL, "shell": FxLayer.SHELL_SMOKE,
	"beam": FxLayer.BEAM_CORE, "dynamite": FxLayer.DYN_SMOKE, "banish": FxLayer.BANISH_GHOST}


func after_test() -> void:
	LookCatalog.use(null)


static func _sorted(d: Dictionary) -> Array:
	var k := d.keys()
	k.sort()
	return k


# --- P1: completeness ----------------------------------------------------------------------

func test_every_look_fx_and_event_kind_has_a_renderer() -> void:
	var all := FxRegistry.all()
	assert_int(all.size()).is_equal(13)
	var rows := LookCatalog.builtin()
	for id: String in rows:
		var fx: String = rows[id].get("fx", "")
		if not fx.is_empty():
			assert_bool(all.has(fx)).override_failure_message("look %s: fx %s" % [id, fx]).is_true()
	for k: String in EVENT_KINDS:
		assert_bool(all.has(k)).override_failure_message(k).is_true()


func test_the_upright_and_ground_passes_hold_exactly_their_kinds() -> void:
	assert_array(_sorted(FxRegistry.upright())).is_equal(UPRIGHT)
	assert_array(_sorted(FxRegistry.ground())).is_equal(GROUND)
	for k: String in FxRegistry.upright():
		assert_bool(FxRegistry.upright()[k].upright).override_failure_message(k).is_true()
	for k: String in FxRegistry.ground():
		assert_bool(FxRegistry.ground()[k].ground).override_failure_message(k).is_true()


# --- P3: fallback colours are the built-in rows ----------------------------------------------

func _assert_fallbacks_are_the_code_rows() -> void:
	var rows := LookCatalog.builtin()
	var all := FxRegistry.all()
	for k: String in ["tracer", "harpoon", "wave", "shell", "beam", "dynamite", "banish", "blast"]:
		var row: Dictionary = rows["dynamite" if k == "blast" else k]
		var r: FxRenderer = all[k]
		assert_that(r.fallback_color).override_failure_message(k).is_equal(row["color"])
		assert_that(r.fallback_accent).override_failure_message(k) \
			.is_equal(row.get("accent", Color.BLACK))
	for k: String in ["astray", "lift", "death", "dissolve", "leak"]:
		assert_that((all[k] as FxRenderer).fallback_accent).override_failure_message(k) \
			.is_equal(Color.BLACK)


func test_fallback_colour_and_accent_are_the_built_in_rows() -> void:
	_assert_fallbacks_are_the_code_rows()
	for k: String in ACCENTS:
		assert_that((FxRegistry.all()[k] as FxRenderer).fallback_accent) \
			.override_failure_message(k).is_equal(ACCENTS[k])


func test_a_recolouring_table_leaves_the_fallbacks_on_the_code_rows() -> void:
	assert_array(LookCatalog.use({"looks": {"tracer": {"color": [1, 0, 0]},
		"dynamite": {"color": [0, 1, 0], "accent": [0, 0, 1]}}})).is_empty()
	assert_that(LookCatalog.color("tracer")).is_equal(Color(1, 0, 0))
	_assert_fallbacks_are_the_code_rows()


# --- P4: shared instances ------------------------------------------------------------------

func test_the_registry_returns_the_same_renderers_on_every_call_and_to_every_layer() -> void:
	var first := FxRegistry.all()
	for k: String in first:
		assert_object(FxRegistry.all()[k]).override_failure_message(k).is_same(first[k])
	var a: FxLayer = auto_free(FxLayer.new())
	var b: FxLayer = auto_free(FxLayer.new())
	for k: String in UPRIGHT:
		assert_object(a._up[k]).override_failure_message(k).is_same(b._up[k])
		assert_object(a._up[k]).override_failure_message(k).is_same(first[k])
	for k: String in GROUND:
		assert_object(a._ground[k]).override_failure_message(k).is_same(b._ground[k])
	for k: String in first:
		assert_object(a._all[k]).override_failure_message(k).is_same(b._all[k])
	assert_object(FxRegistry.upright()).is_same(FxRegistry.upright())


# --- P6: an unknown kind draws nothing and does not fail -----------------------------------------

func test_an_unknown_kind_in_effects_is_skipped_by_the_upright_pass() -> void:
	var l: FxLayer = auto_free(FxLayer.new())
	l.effects.append({"kind": "no_such_kind", "ttl": 1.0})
	l._draw_effects()
	assert_int(l.effects.size()).is_equal(1)
	assert_bool(l._line_drawn or l._polyline_drawn or l._polygon_drawn).is_false()


# --- P7: no kind ladder in fx_layer.gd ---------------------------------------------------------

func _body(src: String, name: String) -> String:
	var start := src.find("\nfunc %s(" % name)
	assert_int(start).override_failure_message(name).is_greater_equal(0)
	var end := src.find("\nfunc ", start + 1)
	return src.substr(start, end - start if end >= 0 else -1)


func test_fx_layer_has_no_kind_match_and_no_per_kind_draw_funcs() -> void:
	var src := FileAccess.get_file_as_string(FX_LAYER)
	assert_int(src.length()).is_greater(0)
	assert_bool(src.contains("match fx[\"kind\"]")).is_false()
	assert_bool(src.contains("match kind")).is_false()
	var funcs := RegEx.create_from_string("(?m)^func (_draw\\w*)\\(")
	var names: Array[String] = []
	for m in funcs.search_all(src):
		names.append(m.get_string(1))
	names.sort()
	assert_array(names).is_equal(["_draw", "_draw_effects", "_draw_warmup"])
	# The SHOT builder and the event handler dispatch by renderer, not by `kind ==`.
	for f: String in ["_shot_fx", "base_shot_fx", "on_event"]:
		assert_bool(_body(src, f).contains("kind\"] ==")).override_failure_message(f).is_false()
		assert_bool(_body(src, f).contains("kind ==")).override_failure_message(f).is_false()
