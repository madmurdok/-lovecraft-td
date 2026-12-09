class_name GameFixture
extends RefCounted
## LT-74 (LT-65 B1, guard G8): the one place tests build a Game and its SubViewport. The
## headless root is 64x64 and drops GUI clicks, so scene/UI suites run the Game inside an
## owned SubViewport. Suites keep their own seed, config dir, viewport size and teardown.

const DEFAULT_SEED := 7
const DEFAULT_SIZE := Vector2i(1200, 675)


## A SubViewport of `size` added under `parent`. `override_2d` (non-zero) also sets
## size_2d_override with stretch, the way the window-scale suites run.
static func make_viewport(
	parent: Node, size: Vector2i = DEFAULT_SIZE, override_2d: Vector2i = Vector2i.ZERO
) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = size
	if override_2d != Vector2i.ZERO:
		vp.size_2d_override = override_2d
		vp.size_2d_override_stretch = true
	parent.add_child(vp)
	return vp


## Game.new().setup(config, seed). With a viewport the Game is added to it with its own
## _process switched off (tests drive it through advance()); with null it is returned
## unparented, for the caller to configure and add. The caller awaits a frame.
## `args` are the launch user args Game.setup reads (LT-87); suites pass their own flags.
static func make_game(
	vp: SubViewport,
	config: GameConfig,
	seed: int = DEFAULT_SEED,
	args: PackedStringArray = OS.get_cmdline_user_args()
) -> Game:
	var game := Game.new()
	game.setup(config, seed, args)
	if vp != null:
		vp.add_child(game)
		game.set_process(false)
	return game



## LT-236: the board the game shipped before spit_01, maps/two_front_s1 (v2, 57 x 18 hex, two
## fronts, raised cells at TerraceBuilder.H), under the rest of res://data. For suites whose
## subject is v2 board geometry or v2 routes, not the shipped map. A v2 map has no sea levels,
## so the shipped waves' level floods are dropped (as ConfigTestBase.own_map_in does).
const V2_BOARD_MAP := "res://maps/two_front_s1/map.json"


static func v2_board_config() -> ConfigLoadResult:
	var roots := {}
	for entry: Array in GameConfig.section_files():
		var path := "res://data".path_join(entry[0])
		if entry[1] or FileAccess.file_exists(path):
			roots[entry[0]] = JSON.parse_string(FileAccess.get_file_as_string(path))
	roots["map.json"] = JSON.parse_string(FileAccess.get_file_as_string(V2_BOARD_MAP))
	for w: Variant in (roots["waves.json"] as Dictionary).get("waves", []):
		if w is Dictionary and w.get("flood") is Dictionary and w["flood"].has("level"):
			w.erase("flood")
	return GameConfig.from_dicts(roots)


## LT-85 §2.3: rebuilds `game.snapshot` (Game.refresh_snapshot). Call it after a block of
## direct sim state / entity pokes, before the next presentation read; game.advance with a
## step and commands through Game / GameCommands rebuild on their own.
static func sync(game: Game) -> void:
	game.refresh_snapshot()
