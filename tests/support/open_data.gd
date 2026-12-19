class_name OpenData
extends RefCounted
## LT-256: the "open data" test profile, res://data as the game shipped before rooms: no
## rooms.json (rooms off, every tower buildable), starting_gold 1000, build_phase_seconds 40
## (the day timer) and no summoning_circle crew row. A test whose subject is not rooms, the
## day timer or the shipped numbers loads this, so a room or price edit of data/ does not
## break it. Patches by key, so every other balance edit of data/ still reaches the tests.
## RefCounted without gdUnit, so the SimNoTreeLoop MainLoop can use it.

const STARTING_GOLD := 1000
const BUILD_PHASE_SECONDS := 40


## Every GameConfig.section_files() file of res://data parsed (optional ones only when
## present), with the profile's patches applied.
static func roots() -> Dictionary:
	var out := {}
	for entry: Array in GameConfig.section_files():
		var path := "res://data".path_join(entry[0])
		if entry[1] or FileAccess.file_exists(path):
			out[entry[0]] = JSON.parse_string(FileAccess.get_file_as_string(path))
	out.erase("rooms.json")
	(out["economy.json"] as Dictionary)["starting_gold"] = STARTING_GOLD
	(out["waves.json"] as Dictionary)["build_phase_seconds"] = BUILD_PHASE_SECONDS
	if out.has("crew.json"):
		((out["crew.json"] as Dictionary).get("crews", {}) as Dictionary).erase("summoning_circle")
	return out


static func config() -> ConfigLoadResult:
	return GameConfig.from_dicts(roots())
