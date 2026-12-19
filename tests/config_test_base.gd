class_name ConfigTestBase
extends GdUnitTestSuite
## Shared helpers for the config loader suites: builds config directories in user://
## (a copy of the real res://data, then edited) and checks error lists.

const FILES := ["towers.json", "enemies.json", "waves.json", "economy.json", "sanity.json",
	"map.json"]
## Under this checkout's own test root (LT-93), so after() deletes only this worktree's
## fixtures, never those of a concurrent run in another worktree (LT-114).
static var ROOT := TestUserDir.path("config_tests")

var _counter := 0


func after() -> void:
	_rm_rf(ROOT)


## Fresh directory holding a copy of res://data.
func make_dir() -> String:
	_counter += 1
	var dir := "%s/%d_%d" % [ROOT, Time.get_ticks_usec(), _counter]
	DirAccess.make_dir_recursive_absolute(dir)
	for f: String in FILES:
		write_file(dir, f, FileAccess.get_file_as_string("res://data/" + f))
	return dir


func write_file(dir: String, file: String, text: String) -> void:
	var fa := FileAccess.open(dir.path_join(file), FileAccess.WRITE)
	assert_object(fa).is_not_null()
	fa.store_string(text)
	fa.close()


func read_file(dir: String, file: String) -> String:
	return FileAccess.get_file_as_string(dir.path_join(file))


## Parses `file`, lets `fn` mutate the root Dictionary, writes it back.
func edit(dir: String, file: String, fn: Callable) -> void:
	var data: Variant = JSON.parse_string(read_file(dir, file))
	assert_bool(data is Dictionary).is_true()
	fn.call(data)
	write_file(dir, file, JSON.stringify(data, "  "))


## A test map owns every key of map.json: clears `root` (the shipped map's version, grid,
## two_front ...) and writes `rows` with their width/height, plus `extra` keys.
func own_map(root: Dictionary, rows: Array, extra := {}) -> void:
	root.clear()
	root.merge({"width": String(rows[0]).length(), "height": rows.size(), "rows": rows})
	root.merge(extra, true)


## `own_map` for the copy in `dir`, plus: a test map has one front, so the copy's waves lose
## the shipped `side` and `rift` keys (LT-198 T1). A test that wants a side writes it after.
## A test map without `heights` has no sea levels, so the copy also loses the shipped
## sea-level floods (LT-236: shipped floods name a `level` of the shipped v3 map); a test that
## wants a flood writes its own.
func own_map_in(dir: String, rows: Array, extra := {}) -> void:
	edit(dir, "map.json", func(root: Dictionary) -> void: own_map(root, rows, extra))
	var levelled := extra.has("heights")
	if FileAccess.file_exists(dir.path_join("waves.json")):
		edit(dir, "waves.json", func(root: Dictionary) -> void:
			for w: Variant in root.get("waves", []):
				if w is Dictionary:
					w.erase("side")
					w.erase("rift")
					var f: Variant = w.get("flood")
					if not levelled and f is Dictionary and f.has("level"):
						w.erase("flood"))


const ONE_FRONT_MAP := "res://tools/balance/maps/small_s1.map.json"

## A one-front config dir: the LT-184 lab map small_s1 (24x16 hex, entries entry_1..3) over
## `dir`'s data, waves without side/rift (own_map_in). For tests whose subject is one-front
## behaviour; pair with load_edited for route-less waves.
func one_front_in(dir: String) -> void:
	var m: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ONE_FRONT_MAP))
	own_map_in(dir, m["rows"], {"version": 2, "grid": "hex"})


## Replaces exactly one occurrence of `old` in the file text.
func replace_text(dir: String, file: String, old: String, new: String) -> void:
	var text := read_file(dir, file)
	assert_int(text.count(old)).override_failure_message(
		"fixture text '%s' must occur exactly once in %s" % [old, file]).is_equal(1)
	write_file(dir, file, text.replace(old, new))


## Loads a fresh copy of the data after `fn.call(dir)` edited it.
func load_edited(fn: Callable) -> ConfigLoadResult:
	var dir := make_dir()
	_strip_shipped_routes(dir)
	fn.call(dir)
	return ConfigLoader.load_dir(dir)


## The shipped waves.json names `entry_N` routes (the lab's spread over the shipped map's
## three entries). A test map is its own, so its copy of the waves starts route-less; a
## test that wants a route writes it in `fn`.
func _strip_shipped_routes(dir: String) -> void:
	edit(dir, "waves.json", func(root: Dictionary) -> void:
		for w: Variant in root.get("waves", []):
			for g: Variant in w.get("groups", []):
				if g is Dictionary:
					g.erase("route"))


## Load with one JSON file edited through `fn(root)`.
func load_json_edit(file: String, fn: Callable) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void: edit(dir, file, fn))


## Load with one text replacement in `file`.
func load_text_edit(file: String, old: String, new: String) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void: replace_text(dir, file, old, new))


## LT-98: the raw-text edits (duplicate keys, number literals JSON cannot hold) without
## searching live text. `fn(root)` puts RAW_SLOT at the value to replace; the file is
## re-serialized and that one string becomes `raw` verbatim, so the edit reaches exactly the
## targeted def whatever other defs' text repeats.
const RAW_SLOT := "__lt98_raw_slot__"


func load_raw_edit(file: String, fn: Callable, raw: String) -> ConfigLoadResult:
	return load_edited(func(dir: String) -> void:
		edit(dir, file, fn)
		replace_text(dir, file, "\"%s\"" % RAW_SLOT, raw))


## LT-102: the registry files of `dir` parsed in memory (no ConfigLoader), as
## GameConfig.from_dicts takes them: file name -> parsed root. An optional file absent from
## `dir` is left out, as ConfigLoader does (LT-220: rooms.json is optional; shipped from LT-256).
func parsed_roots(dir := "res://data") -> Dictionary:
	var roots := {}
	for entry: Array in GameConfig.section_files():
		if not entry[1] and not FileAccess.file_exists(dir.path_join(entry[0])):
			continue
		var text := FileAccess.get_file_as_string(dir.path_join(entry[0]))
		assert_str(text).override_failure_message("cannot read %s/%s" % [dir, entry[0]]) \
			.is_not_empty()
		roots[entry[0]] = JSON.parse_string(text)
	return roots


## True if some error starts with "<file>: <path>: " (or "<file>: " when path is empty)
## and contains `fragment`.
func has_error(result: ConfigLoadResult, file: String, path: String, fragment := "") -> bool:
	var prefix := "%s: %s: " % [file, path] if not path.is_empty() else "%s: " % file
	for e in result.errors:
		if e.begins_with(prefix) and (fragment.is_empty() or e.contains(fragment)):
			return true
	return false


## Asserts the load was rejected with an error naming `file` and `path`.
func assert_rejected(result: ConfigLoadResult, file: String, path: String, fragment := "") -> void:
	assert_bool(result.ok).override_failure_message(
		"expected rejection (%s: %s) but config loaded ok" % [file, path]).is_false()
	assert_object(result.config).is_null()
	assert_array(result.errors).is_not_empty()
	assert_bool(has_error(result, file, path, fragment)).override_failure_message(
		"no error for '%s: %s' containing '%s'. Errors:\n%s"
		% [file, path, fragment, "\n".join(result.errors)]).is_true()


func _rm_rf(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	for sub in d.get_directories():
		_rm_rf(path.path_join(sub))
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(path)
