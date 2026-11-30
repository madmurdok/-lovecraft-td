class_name RelicLooksDataTest
extends ConfigTestBase
## LT-140: a relic's token colour, rarity and chime are data (economy.json relics.<id>.color
## / .rare), and the end screen counts rare kills, not the literal "star_stone".

const EC := "economy.json"
const EN := "enemies.json"
const CUSTOM := "moon_dust"

var _vp: SubViewport


func after_test() -> void:
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null


# --- helpers ---------------------------------------------------------------------------

## Adds relic CUSTOM (colour `color`, `rare`; null = absent).
func _custom(root: Dictionary, color: Variant, rare: Variant) -> void:
	var row := {"name": "Moon dust", "price": 1}
	if color != null:
		row["color"] = color
	if rare != null:
		row["rare"] = rare
	root["relics"][CUSTOM] = row


func _load(economy: Callable, drop := "") -> GameConfig:
	var r := load_edited(func(dir: String) -> void:
		edit(dir, EC, economy)
		var ids: Array = JSON.parse_string(read_file(dir, EC))["relics"].keys()
		var pick := drop if drop != "" else str(ids[0])
		edit(dir, EN, func(root: Dictionary) -> void:
			for id: String in root["enemies"]:
				var drops := {}
				for k: String in ids:
					drops[k] = 1 if k == pick else 0
				root["enemies"][id]["drops"] = drops))
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	return r.config


func _game(config: GameConfig) -> Game:
	_vp = GameFixture.make_viewport(self)
	var game := GameFixture.make_game(_vp, config, 7)
	await get_tree().process_frame
	return game


## Kills one enemy and runs the sim past the token's arrival; returns the game.
func _kill_and_land(game: Game) -> void:
	var id := game.sim.spawn_enemy("hybrid", false)
	game.sim.apply_damage(id, 1.0e9, "test")
	game.advance(0.0)
	for i in SimTime.ticks(game.sim.config.economy.token_fly_seconds) + 2:
		game.sim.step()
	GameFixture.sync(game)
	game.advance(0.0)


func _rejects(economy: Callable, path_fragment: String) -> void:
	var r := load_json_edit(EC, economy)
	assert_bool(r.ok).override_failure_message("expected rejection at " + path_fragment).is_false()
	var found := false
	for e: String in r.errors:
		found = found or (e.begins_with(EC + ": ") and e.contains(path_fragment))
	assert_bool(found).override_failure_message(
		"no error at '%s'. Errors:\n%s" % [path_fragment, "\n".join(r.errors)]).is_true()


# --- 1. parse --------------------------------------------------------------------------

func test_parse_rejects_a_bad_color_and_a_non_bool_rare() -> void:
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["color"] = [0.5, 0.5],
		"relics.bone.color")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["color"] = [0.1, 0.2, 0.3, 0.4, 0.5],
		"relics.bone.color")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["color"] = [0.5, 1.5, 0.5],
		"relics.bone.color")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["color"] = [0.5, -0.1, 0.5],
		"relics.bone.color")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["color"] = [0.5, "x", 0.5],
		"relics.bone.color")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["color"] = "red",
		"relics.bone.color")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["rare"] = "yes",
		"relics.bone.rare")
	_rejects(func(r: Dictionary) -> void: r["relics"]["bone"]["rare"] = 1,
		"relics.bone.rare")


func test_parse_defaults_absent_fields_and_reads_present_ones() -> void:
	var c := _load(func(r: Dictionary) -> void:
		r["relics"].erase("star_stone")
		r["relics"]["bone"].erase("color")
		r["relics"]["amber"]["color"] = [0.25, 0.5, 0.75, 0.5]
		r["relics"]["idol"]["rare"] = true
		r["relics"]["idol"]["color"] = [0.0, 1.0, 0.5])
	var bone := c.economy.relic("bone")
	assert_array(bone.color).is_equal([0.9, 0.9, 0.9, 1.0])
	assert_bool(bone.rare).is_false()
	assert_array(c.economy.relic("amber").color).is_equal([0.25, 0.5, 0.75, 0.5])
	assert_array(c.economy.relic("idol").color).is_equal([0.0, 1.0, 0.5, 1.0])
	assert_bool(c.economy.relic("idol").rare).is_true()
	# LT-199: a 3-value entry gets alpha 1.0 appended and stays exactly 4 floats.
	assert_int(c.economy.relic("idol").color.size()).is_equal(4)
	assert_float(c.economy.relic("idol").color[3]).is_equal(1.0)


# --- 2. RelicTokens reads the data -----------------------------------------------------

func test_relic_tokens_colour_and_rarity_follow_the_data_row() -> void:
	var c := _load(func(r: Dictionary) -> void:
		_custom(r, [0.2, 0.4, 0.6], true)
		r["relics"]["star_stone"]["rare"] = false
		r["relics"]["star_stone"]["color"] = [0.3, 0.2, 0.1])
	var game := await _game(c)
	var view := game.relic_tokens
	assert_bool(view.kind_color(CUSTOM) == Color(0.2, 0.4, 0.6)).is_true()
	assert_bool(view.is_rare(CUSTOM)).is_true()
	assert_bool(view.kind_color("star_stone") == Color(0.3, 0.2, 0.1)).is_true()
	assert_bool(view.is_rare("star_stone")).is_false()
	assert_bool(view.kind_color("no_such_kind") == RelicTokens.COLOR_DEFAULT).is_true()
	assert_bool(view.is_rare("no_such_kind")).is_false()


## LT-199: kind_color builds the Color from the float channels, channel by channel.
func test_kind_color_builds_the_exact_color_from_the_configured_floats() -> void:
	var c := _load(func(r: Dictionary) -> void:
		r["relics"]["star_stone"]["color"] = [0.1, 0.2, 0.3, 0.4]
		r["relics"]["amber"]["color"] = [0.5, 0.6, 0.7]
		r["relics"]["bone"].erase("color"))
	var game := await _game(c)
	var view := game.relic_tokens
	var star := view.kind_color("star_stone")
	assert_float(star.r).is_equal_approx(0.1, 0.0001)
	assert_float(star.g).is_equal_approx(0.2, 0.0001)
	assert_float(star.b).is_equal_approx(0.3, 0.0001)
	assert_float(star.a).is_equal_approx(0.4, 0.0001)
	var amber := view.kind_color("amber")
	assert_float(amber.r).is_equal_approx(0.5, 0.0001)
	assert_float(amber.g).is_equal_approx(0.6, 0.0001)
	assert_float(amber.b).is_equal_approx(0.7, 0.0001)
	assert_float(amber.a).is_equal_approx(1.0, 0.0001)
	var grey := view.kind_color("bone")
	assert_float(grey.r).is_equal_approx(0.9, 0.0001)
	assert_float(grey.g).is_equal_approx(0.9, 0.0001)
	assert_float(grey.b).is_equal_approx(0.9, 0.0001)
	assert_float(grey.a).is_equal_approx(1.0, 0.0001)
	assert_bool(view.kind_color("no_such_kind") == RelicTokens.COLOR_DEFAULT).is_true()


# --- 3. Game counts rare kills ---------------------------------------------------------

func test_game_counts_a_kill_of_a_data_marked_rare_relic() -> void:
	var c := _load(func(r: Dictionary) -> void: _custom(r, null, true), CUSTOM)
	var game := await _game(c)
	_kill_and_land(game)
	assert_int(game.sim.state.relics.get(CUSTOM, 0)).is_equal(1)
	assert_int(game.star_stones_found).is_equal(1)


func test_game_does_not_count_a_non_rare_kill_even_of_star_stone() -> void:
	var edit_fn := func(r: Dictionary) -> void:
		_custom(r, null, false)
		r["relics"]["star_stone"]["rare"] = false
	var c := _load(edit_fn, "star_stone")
	var game := await _game(c)
	_kill_and_land(game)
	assert_int(game.sim.state.relics.get("star_stone", 0)).is_equal(1)  # it did drop and land
	assert_int(game.star_stones_found).is_equal(0)


# --- 4. shipped data keeps today's behaviour -------------------------------------------

## The release-0.18.0 scenes/relic_tokens.gd KIND_COLORS and its STAR_STONE-only rarity.
func test_shipped_relic_colours_and_rarity_equal_the_former_constants() -> void:
	var r := ConfigLoader.load_dir("res://data")
	assert_bool(r.ok).override_failure_message("\n".join(r.errors)).is_true()
	var e := r.config.economy
	var former := {
		"bone": Color(0.95, 0.93, 0.86),
		"amber": Color(1.0, 0.62, 0.18),
		"idol": Color(0.38, 0.85, 0.45),
		"star_stone": Color(0.72, 0.86, 1.0),
	}
	assert_array(Array(e.relic_ids())).is_equal(former.keys())
	for id: String in former:
		var ch: Array[float] = e.relic(id).color
		assert_bool(Color(ch[0], ch[1], ch[2], ch[3]) == former[id]).override_failure_message(id).is_true()
		assert_bool(e.relic(id).rare).override_failure_message(id).is_equal(id == "star_stone")
