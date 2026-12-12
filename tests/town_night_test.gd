class_name TownNightTest
extends GdUnitTestSuite
## LT-244 (docs/design/LT-244-innsmouth-town.md §8 behaviour 8): the houses' ambient follows
## Lighting (LT-240's set_light test, ported): by day the town's shader holds the day ambient and
## night 0, at night the night ambient and night 1. Lighting.ease_night is called by hand (no
## timers); one frame is awaited for the Game to build.
## Control: LT-244-S13-controls.md (scratchpad; the verify slice builds it).

const EPS := 1e-4

var _vp: SubViewport
var _game: Game


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func test_lighting_feeds_the_houses_their_ambient_and_night() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, r.config, 7)
	await get_tree().process_frame
	var houses := _game.board_3d.town_houses
	assert_bool(houses.visible).override_failure_message("the shipped map has a town").is_true()
	assert_int(houses.triangles).is_greater(0)
	var mat := houses.material
	var l := _game.lighting
	l.ease_night(0.0)
	var day_amb: Vector3 = mat.get_shader_parameter("ambient")
	assert_float(mat.get_shader_parameter("night")).is_equal(0.0)
	assert_float(day_amb.x).is_equal_approx(Lighting.AMBIENT_DAY.r, EPS)
	assert_float(day_amb.y).is_equal_approx(Lighting.AMBIENT_DAY.g, EPS)
	assert_float(day_amb.z).is_equal_approx(Lighting.AMBIENT_DAY.b, EPS)
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	l.ease_night(10.0)
	var night_amb: Vector3 = mat.get_shader_parameter("ambient")
	assert_float(mat.get_shader_parameter("night")).is_equal(1.0)
	assert_float(night_amb.x).is_equal_approx(Lighting.AMBIENT_NIGHT.r, EPS)
	assert_float(night_amb.y).is_equal_approx(Lighting.AMBIENT_NIGHT.g, EPS)
	assert_float(night_amb.z).is_equal_approx(Lighting.AMBIENT_NIGHT.b, EPS)
	assert_bool(day_amb.is_equal_approx(night_amb)).is_false()
