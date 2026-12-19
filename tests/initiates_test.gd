class_name InitiatesTest
extends ConfigTestBase
## LT-222 (docs/design/LT-211-base-building.md §4): Initiates crew the Summoning Circle, a
## kind with `"post": false`, supplied by the Ritual chamber (1 per dawn, 4 beds). Data lives in
## fixtures (tests/fixtures/crew_rooms.json + rooms_full.json); the shipped crew.json carries
## the same row since rooms ship (LT-256). Expected numbers come from the spec and
## the fixtures: circle frame $100 (tower $160 = frame + 2 men x $30), 2 men per circle.

const R := SimCommand.CommandResult
const Strategies := preload("res://tools/bot/bot_strategies.gd")
const Table := preload("res://tools/bot/strategy_table.gd")
const ROOMS := "res://tests/fixtures/rooms_full.json"
const CREW := "res://tests/fixtures/crew_rooms.json"
const CIRCLE := "summoning_circle"
const FRAME := 100
const FULL := 160
const SEED := 7


func _cfg(crew_text := "") -> GameConfig:
	var dir := make_dir()
	write_file(dir, "crew.json", crew_text if crew_text != "" else FileAccess.get_file_as_string(CREW))
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(ROOMS))
	var r := ConfigLoader.load_dir(dir)
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _sim() -> Simulation:
	var sim := Simulation.new(_cfg(), SEED)
	sim.state.gold = 100000
	return sim


## The Ritual chamber's chain: Sigil room, Library, Ritual chamber.
func _chamber(sim: Simulation) -> void:
	for room in ["sigil_room", "library", "ritual_chamber"]:
		assert_int(sim.build_room(room)).override_failure_message(room).is_equal(R.OK)


func _cell(sim: Simulation) -> Vector2i:
	var band := sim.state.map.band_cells()
	for c in sim.state.map.grid.cells():
		if sim.state.map.is_buildable(c) and not band.has(c):
			return c
	return Vector2i(-1, -1)


func _circles(sim: Simulation) -> Array:
	return sim.state.towers.filter(func(t: SimTower) -> bool: return t.def.id == CIRCLE)


func _initiates(sim: Simulation) -> int:
	return sim.crew_reserve().get(CIRCLE, 0)


# --- the chamber supplies, the circle takes ------------------------------------------------------

func test_circle_locked_and_initiates_not_hireable_before_the_chamber() -> void:
	var sim := _sim()
	var cell := _cell(sim)
	assert_int(sim.can_build(CIRCLE, cell)).is_equal(R.LOCKED)
	assert_int(sim.build_tower(CIRCLE, cell)).is_equal(R.LOCKED)
	assert_int(sim.can_hire(CIRCLE)).is_equal(R.NO_HIRE)
	assert_int(sim.hire(CIRCLE)).is_equal(R.NO_HIRE)
	assert_int(_initiates(sim)).is_equal(0)
	sim.on_dawn(1)
	assert_int(_initiates(sim)).is_equal(0)  # no chamber, no arrivals


## The acceptance case: the chamber, two dawns, then a circle built takes both initiates.
func test_chamber_two_dawns_then_a_circle_takes_both_initiates() -> void:
	var sim := _sim()
	var cell := _cell(sim)
	_chamber(sim)
	assert_int(sim.can_hire(CIRCLE)).is_equal(R.OK)
	assert_int(_initiates(sim)).is_equal(0)
	sim.on_dawn(1)
	assert_int(_initiates(sim)).is_equal(1)
	sim.on_dawn(2)
	assert_int(_initiates(sim)).is_equal(2)
	assert_int(sim.can_build(CIRCLE, cell)).is_equal(R.OK)
	assert_int(sim.build_price(CIRCLE)).is_equal(FRAME)
	var gold := sim.state.gold
	assert_int(sim.build_tower(CIRCLE, cell)).is_equal(R.OK)
	assert_int(gold - sim.state.gold).is_equal(FRAME)
	assert_int(_initiates(sim)).is_equal(0)
	var circles := _circles(sim)
	assert_int(circles.size()).is_equal(1)
	assert_int(circles[0].crew).is_equal(2)


## With fewer initiates the missing men are hired at build: $30 each on top of the frame.
func test_missing_men_are_hired_at_build() -> void:
	for have in [0, 1]:
		var sim := _sim()
		_chamber(sim)
		for n in have:
			sim.on_dawn(n + 1)
		assert_int(_initiates(sim)).is_equal(have)
		var want: int = FULL - have * 30
		assert_int(sim.build_price(CIRCLE)).override_failure_message("have %d" % have).is_equal(want)
		var gold := sim.state.gold
		assert_int(sim.build_tower(CIRCLE, _cell(sim))).is_equal(R.OK)
		assert_int(gold - sim.state.gold).override_failure_message("have %d" % have).is_equal(want)
		assert_int(_circles(sim)[0].crew).is_equal(2)
		assert_int(_initiates(sim)).is_equal(0)


## Beds 4 count the men on the circle: with one circle standing, the reserve refills to 2.
func test_later_dawns_refill_the_reserve_up_to_the_free_beds() -> void:
	var sim := _sim()
	_chamber(sim)
	sim.on_dawn(1)
	sim.on_dawn(2)
	assert_int(sim.build_tower(CIRCLE, _cell(sim))).is_equal(R.OK)
	sim.on_dawn(3)
	assert_int(_initiates(sim)).is_equal(1)
	sim.on_dawn(4)
	assert_int(_initiates(sim)).is_equal(2)  # 4 beds - 2 men on the circle
	sim.on_dawn(5)
	assert_int(_initiates(sim)).is_equal(2)


# --- Initiates stand no posts --------------------------------------------------------------------

func test_initiates_cannot_be_deployed_and_have_no_post_def() -> void:
	var sim := _sim()
	sim.set_spawner(WaveDirector.new(sim.config.waves))
	sim.step()
	_chamber(sim)
	sim.on_dawn(1)
	sim.on_dawn(2)
	sim.state.crew["rifleman"] = 2
	sim.state.gold = 100000
	assert_int(sim.call_wave()).is_equal(R.OK)
	var cell := _cell(sim)
	assert_int(sim.can_deploy(CIRCLE, cell)).is_equal(R.NO_CREW)
	assert_int(sim.deploy(CIRCLE, cell)).is_equal(R.NO_CREW)
	assert_object(sim.post_def(CIRCLE)).is_null()
	assert_int(_initiates(sim)).is_equal(2)  # nothing left the reserve
	assert_int(sim.state.towers.size()).is_equal(0)
	# control: a kind that does stand posts has a post def and deploys at night
	assert_object(sim.post_def("rifleman")).is_not_null()
	assert_int(sim.can_deploy("rifleman", cell)).is_equal(R.OK)


# --- config --------------------------------------------------------------------------------------

func _kinds(crew_text: String) -> ConfigLoadResult:
	var dir := make_dir()
	write_file(dir, "crew.json", crew_text)
	write_file(dir, "rooms.json", FileAccess.get_file_as_string(ROOMS))
	return ConfigLoader.load_dir(dir)


func _crew_with(post_value: Variant, has_post := true) -> String:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CREW))
	if has_post:
		d["crews"][CIRCLE]["post"] = post_value
	else:
		d["crews"][CIRCLE].erase("post")
	return JSON.stringify(d, "  ")


func test_post_false_parses_and_other_forms_still_work() -> void:
	var c := _cfg()
	assert_bool(c.crew.crews[CIRCLE].posts).is_false()
	assert_int(c.crew.crews[CIRCLE].per_tower).is_equal(2)
	assert_int(c.crew.crews[CIRCLE].hire).is_equal(30)
	assert_bool(c.crew.crews["rifleman"].posts).is_true()  # default
	# `true` = the shared post, still a post kind
	var t := _kinds(_crew_with(true))
	assert_bool(t.ok).override_failure_message("\n".join(t.errors)).is_true()
	assert_bool(t.config.crew.crews[CIRCLE].posts).is_true()
	# no post key = the shared post
	var n := _kinds(_crew_with(null, false))
	assert_bool(n.ok).is_true()
	assert_bool(n.config.crew.crews[CIRCLE].posts).is_true()
	# an own post object keeps working
	var o := _kinds(_crew_with({"crew": 3, "range": 2.0, "damage": 5, "fire_interval": 1.0}))
	assert_bool(o.ok).override_failure_message("\n".join(o.errors)).is_true()
	assert_bool(o.config.crew.crews[CIRCLE].posts).is_true()
	assert_int(o.config.crew.post_of(CIRCLE).crew).is_equal(3)
	# any other type is rejected with a crew.json error
	for bad: Variant in ["no", 1, [true]]:
		var b := _kinds(_crew_with(bad))
		assert_bool(b.ok).override_failure_message("%s accepted" % [bad]).is_false()
		assert_bool(b.errors.any(func(e: String) -> bool:
			return e.begins_with("crew.json: ") and e.contains("post"))) \
			.override_failure_message("\n".join(b.errors)).is_true()


## LT-256: rooms ship, so the shipped crew.json has the Initiates row (post-less, 2 men per
## circle at $30); every other kind keeps its night post.
func test_shipped_crew_json_has_the_initiates_row() -> void:
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/crew.json"))
	assert_bool(shipped["crews"].has(CIRCLE)).is_true()
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).is_true()
	var circle: CrewConfig.CrewKind = r.config.crew.crews[CIRCLE]
	assert_bool(circle.posts).is_false()
	assert_int(circle.per_tower).is_equal(2)
	assert_int(circle.hire).is_equal(30)
	for kind: String in r.config.crew.crews:
		if kind != CIRCLE:
			assert_bool(r.config.crew.crews[kind].posts).is_true()


# --- bot -----------------------------------------------------------------------------------------

## The bot's night posts skip a post-less kind and still field the kinds after it in crew.json
## order (a refused deploy would otherwise end the loop).
func test_bot_night_posts_skip_initiates_and_still_deploy_later_kinds() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CREW))
	var ordered := {CIRCLE: d["crews"][CIRCLE]}  # circle first, then the rest
	for k: String in d["crews"]:
		if k != CIRCLE:
			ordered[k] = d["crews"][k]
	d["crews"] = ordered
	var cfg := _cfg(JSON.stringify(d, "  ", false))
	assert_str(cfg.crew.crews.keys()[0]).is_equal(CIRCLE)
	var sim := Simulation.new(cfg, SEED)
	sim.set_spawner(WaveDirector.new(cfg.waves))
	sim.step()
	sim.state.gold = 100000
	var men := cfg.crew.post.crew
	sim.state.crew[CIRCLE] = 2 * men
	sim.state.crew["rifleman"] = men
	assert_int(sim.call_wave()).is_equal(R.OK)
	for e in sim.state.enemies:
		e.dead = true
	for i in 4:
		sim.spawn_enemy("cultist", false)
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Table.DEFAULT_PATH))
	var table := Table.parse_text(JSON.stringify(raw))
	assert_array(table.errors).is_empty()
	var st := Strategies.new()
	st.cfg = cfg
	st.table = table
	st.night_posts(SimDriver.for_sim(sim))
	var posts := sim.state.towers.filter(func(t: SimTower) -> bool: return t.post)
	assert_int(posts.size()).is_equal(1)
	assert_str(posts[0].crew_kind).is_equal("rifleman")
	assert_int(sim.crew_reserve()["rifleman"]).is_equal(0)
	assert_int(sim.crew_reserve()[CIRCLE]).is_equal(2 * men)  # untouched
