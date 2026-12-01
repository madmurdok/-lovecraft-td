class_name BoardV2RouteGameTest
extends ConfigTestBase
## LT-175 (LT-168 §6.1 I6, view pins for I5 / LT-174; LT-18 §11 P2; owner: the route highlight
## shows by day only) through a running Game (headless, GameFixture). The RouteLayer shows the
## next wave's SimReader.planned_routes() at dawn (entry ... L each), hides at night with the
## same routes object through the wave, and re-reads the next wave's plan at the next dawn; a
## v1 game never has routes. Under b2 a ROCK cell's surface point is lifted by ROCK_H and picks
## that cell; the flat view keeps it at 0.
##
## Fixture: res://data with map.json replaced by a v2 map (two entries, rock blocks, islands)
## and wave 2's first group routed to "entry_2", so wave 2's plan differs from wave 1's.
##
## FRAMES: every test awaits one process_frame after building the Game (verify runs this suite
## 5x). No timers; the Game is stepped by advance(dt).
##
## Controls (revert production code, never the test; each named test must fail):
## - terrace_builder.gd height_of: drop the ROCK -> ROCK_H arm:
##   test_b2_v2_game_lifts_rock_to_rock_h_and_a_rock_top_picks_its_cell.
## - board.gd Board.on_event: drop route_layer.on_event(ev): the two v2 dawn tests.
## - route_layer.gd shows: drop the BUILD-phase condition: the v2 night test.
## - route_layer.gd on_event: re-query on every event: the v2 night test and the v1 test.
## - route_layer.gd on_event: re-query only while routes is empty (never re-read at dawn):
##   test_v2_next_dawn_re_reads_the_next_waves_plan.

const V2_ROWS: Array = [
	"S####^^...",
	"~...#^^.~~",
	"~...#####L",
	"~...#^^..~",
	"S####^^..~",
	"~~~~~~~~~~",
]
const DT := 1.0 / 20.0
const MAX_STEPS := 400

var _vp: SubViewport
var _game: Game


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_game = null


func _v2_config() -> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		edit(dir, "map.json", func(root: Dictionary) -> void:
			root["version"] = 2
			root["width"] = String(V2_ROWS[0]).length()
			root["height"] = V2_ROWS.size()
			root["rows"] = V2_ROWS)
		edit(dir, "waves.json", func(root: Dictionary) -> void:
			root["waves"][1]["groups"][0]["route"] = "entry_2"))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _v1_config() -> GameConfig:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _start(config: GameConfig, args: Array = []) -> void:
	_vp = GameFixture.make_viewport(self)
	_game = GameFixture.make_game(_vp, config, GameFixture.DEFAULT_SEED, PackedStringArray(args))
	await get_tree().process_frame


func _layer() -> RouteLayer:
	return _game.board.route_layer


func _ids(routes: Array) -> Array[String]:
	var out: Array[String] = []
	for r: Dictionary in routes:
		out.append(String(r["id"]))
	return out


## Lights the lamp and steps into the night.
func _night() -> void:
	assert_int(_game.commands.call_wave()).is_equal(SimCommand.CommandResult.OK)
	_game.advance(DT)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.WAVE)


## Ends the night (debug) and steps to the next dawn; `each` runs after every step at night.
func _to_dawn(each := Callable()) -> void:
	assert_int(_game.sim.debug_end_night()).is_equal(SimCommand.CommandResult.OK)
	for i in MAX_STEPS:
		_game.advance(DT)
		if _game.snapshot.phase != SimEnums.Phase.WAVE:
			break
		if each.is_valid():
			each.call()
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.BUILD)


# --- v2: the route layer over day and night ------------------------------------------------

func test_v2_dawn_shows_the_planned_routes_from_each_entry_to_l() -> void:
	await _start(_v2_config())
	var rl := _layer()
	var m: MapDef = _game.snapshot.map
	assert_int(m.version).is_equal(2)
	assert_int(_game.snapshot.phase).is_equal(SimEnums.Phase.BUILD)
	var want := _game.sim.planned_routes()
	assert_array(want).is_not_empty()
	assert_array(_game.reader.planned_routes()).is_equal(want)
	assert_array(rl.routes).is_equal(want)
	for r: Dictionary in rl.routes:
		var cells: Array = r["cells"]
		assert_array(cells).is_not_empty()
		assert_bool(m.entries.has(cells[0])).override_failure_message(str(cells[0])).is_true()
		assert_that(cells[-1]).is_equal(m.lighthouse)
	assert_bool(rl.shows()).is_true()


func test_v2_night_hides_the_routes_and_keeps_them_through_the_wave() -> void:
	await _start(_v2_config())
	var rl := _layer()
	var before := rl.routes
	_night()
	assert_bool(rl.shows()).is_false()
	assert_bool(is_same(rl.routes, before)).is_true()
	for i in 20:  # spawns and walking: many events, none of them a ROUTE_PLANNED
		_game.advance(DT)
		assert_bool(rl.shows()).is_false()
		assert_bool(is_same(rl.routes, before)).is_true()
	_to_dawn(func() -> void:
		assert_bool(rl.shows()).is_false()
		assert_bool(is_same(rl.routes, before)).is_true())


func test_v2_next_dawn_re_reads_the_next_waves_plan() -> void:
	await _start(_v2_config())
	var rl := _layer()
	var wave1 := _ids(rl.routes)
	var before := rl.routes
	_night()
	_to_dawn()
	var want := _game.sim.planned_routes()
	# precondition: the fixture's wave 2 plan differs from wave 1's
	assert_array(_ids(want)).is_not_equal(wave1)
	assert_bool(is_same(rl.routes, before)).is_false()
	assert_array(rl.routes).is_equal(want)
	assert_array(_ids(rl.routes)).contains(["entry_2"])
	assert_bool(rl.shows()).is_true()


# --- v1: no route highlight ------------------------------------------------------------------

func test_v1_game_never_has_routes_by_day_or_night() -> void:
	await _start(_v1_config())
	var rl := _layer()
	assert_int(_game.snapshot.map.version).is_equal(1)
	# the reader has the default route; the layer still shows nothing (no ROUTE_PLANNED on v1)
	assert_array(_game.reader.planned_routes()).is_equal(_game.sim.planned_routes())
	assert_array(_game.reader.planned_routes()).is_not_empty()
	assert_array(rl.routes).is_empty()
	assert_bool(rl.shows()).is_false()
	_night()
	assert_array(rl.routes).is_empty()
	_to_dawn()
	assert_array(rl.routes).is_empty()
	assert_bool(rl.shows()).is_false()


# --- v2 under b2 / flat: rock in a running game ------------------------------------------------

func test_b2_v2_game_lifts_rock_to_rock_h_and_a_rock_top_picks_its_cell() -> void:
	await _start(_v2_config(), ["--view=b2"])
	var view := _game.board.view
	var m: MapDef = _game.snapshot.map
	assert_object(view.proj).is_not_null()
	assert_float(view.top_h()).is_equal(TerraceBuilder.ROCK_H)
	var rocks := 0
	for c in m.grid.cells():
		if m.kind_at(c) != MapDef.Kind.ROCK:
			continue
		rocks += 1
		var p := m.grid.centre(c)
		assert_float(view.cell_h(c)).is_equal(TerraceBuilder.ROCK_H)
		assert_vector(view.cell_to_screen(p)).is_equal_approx(
			view.origin() + view.project(p, TerraceBuilder.ROCK_H), Vector2(0.01, 0.01))
		assert_vector(Vector2(view.cell_at_screen(view.cell_to_screen(p)))) \
			.override_failure_message("rock %s" % c).is_equal(Vector2(c))
	assert_int(rocks).is_greater(0)


func test_flat_v2_game_keeps_rock_on_the_ground() -> void:
	await _start(_v2_config())
	var view := _game.board.view
	var m: MapDef = _game.snapshot.map
	assert_object(view.proj).is_null()
	assert_float(view.top_h()).is_equal(0.0)
	for c in m.grid.cells():
		if m.kind_at(c) == MapDef.Kind.ROCK:
			assert_float(view.cell_h(c)).is_equal(0.0)
