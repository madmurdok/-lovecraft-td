class_name BaseArtTest
extends ConfigTestBase
## LT-226 (docs/design/LT-226-cutaway-art.md §3.4, §3.5; §6.2 items 8-9; S20 behaviour 26):
## BaseArt, the painted base screen's layout (assets/base/screen.json) and its pictures. The
## shipped file validates and covers every room id; layout_error names the check that fails on
## a copy of the shipped layout with one field broken; a broken file push_errors and gives an
## empty art; shared() loads once per process; the pictures import lossless with mipmaps and
## the web export ships the JSON. No frames: run once.

var _layout: Dictionary


func before_test() -> void:
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string(BaseArt.LAYOUT))
	assert_bool(root is Dictionary).is_true()
	_layout = root


## layout_error of a copy of the shipped layout changed by `fn`.
func _err(fn: Callable) -> String:
	var d: Dictionary = _layout.duplicate(true)
	fn.call(d)
	return BaseArt.layout_error(d)


static func _slot(d: Dictionary, id: String) -> Dictionary:
	for s: Dictionary in d["slots"]:
		if s["id"] == id:
			return s
	return {}


static func _room_ids(path: String) -> Array:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return (d["rooms"] as Dictionary).keys()


## Each [fragment, fn]: layout_error of the shipped layout changed by fn contains fragment.
func _assert_rejects(cases: Array) -> void:
	for c: Array in cases:
		assert_str(_err(c[1])).override_failure_message("want an error with '%s'" % c[0]) \
			.contains(c[0])


# --- 8. the shipped file -----------------------------------------------------------------------

func test_the_shipped_layout_validates() -> void:
	assert_str(BaseArt.layout_error(_layout)).is_empty()


func test_every_room_of_the_shipped_and_the_fixture_table_has_an_entry() -> void:
	var art := BaseArt.shared()
	assert_bool(art.ok()).override_failure_message(art.error).is_true()
	assert_array(art.missing_rooms(_room_ids("res://data/rooms.json"))).is_empty()
	assert_array(art.missing_rooms(_room_ids("res://tests/fixtures/rooms_full.json"))).is_empty()
	assert_array(art.missing_rooms(["no_such_room"])).contains_exactly(["no_such_room"])


## LT-290 §2.2, §10 item 18: every slot id of the shipped and the fixture rooms.json has its
## geometry in assets/base/screen.json (a box with a size), so no shipped place falls back to
## an overflow button.
func test_every_slot_of_the_shipped_and_the_fixture_table_has_geometry() -> void:
	var art := BaseArt.shared()
	assert_bool(art.ok()).override_failure_message(art.error).is_true()
	for path: String in ["res://data/rooms.json", "res://tests/fixtures/rooms_full.json"]:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		var slots: Dictionary = d["slots"]
		assert_bool(slots.is_empty()).override_failure_message(path).is_false()
		for sid: String in slots:
			assert_bool(art.slot(sid).is_empty()).override_failure_message(
				"%s: slot %s has no entry in screen.json" % [path, sid]).is_false()
			var r := art.slot_rect(sid)
			assert_bool(r.size.x > 0.0 and r.size.y > 0.0).override_failure_message(
				"%s: slot %s has an empty box %s" % [path, sid, r]).is_true()


func test_every_named_picture_loads_as_a_texture() -> void:
	var art := BaseArt.shared()
	var pics: Dictionary = _layout["pictures"]
	assert_int(pics.size()).is_greater(0)
	for name: String in pics:
		assert_object(art.texture(name)).override_failure_message(name).is_not_null()


# --- 8. loaded once per process ----------------------------------------------------------------

func test_shared_loads_once_per_process_until_forgotten() -> void:
	BaseArt.forget_shared()
	assert_bool(BaseArt.is_loaded()).is_false()
	var before := BaseArt.loads
	var art := BaseArt.shared()
	assert_bool(BaseArt.is_loaded()).is_true()
	assert_int(BaseArt.loads).is_equal(before + 1)
	assert_object(BaseArt.shared()).is_same(art)
	assert_object(BaseArt.shared()).is_same(art)
	assert_int(BaseArt.loads).is_equal(before + 1)
	BaseArt.forget_shared()
	assert_object(BaseArt.shared()).is_not_same(art)
	assert_int(BaseArt.loads).is_equal(before + 2)


# --- 8. a broken file --------------------------------------------------------------------------

func test_a_missing_file_push_errors_and_gives_an_empty_art() -> void:
	var path := make_dir().path_join("screen.json")
	var r := {}
	await assert_error(func() -> void: r["art"] = BaseArt.load_from(path)) \
		.is_push_error("BaseArt: %s: no file" % path)
	var art: BaseArt = r["art"]
	assert_bool(art.ok()).is_false()
	assert_array(art.slot_ids()).is_empty()


func test_a_broken_file_push_errors_and_gives_an_art_with_nothing_to_draw() -> void:
	var dir := make_dir()
	var d: Dictionary = _layout.duplicate(true)
	d["version"] = "two"
	write_file(dir, "screen.json", JSON.stringify(d))
	var path := dir.path_join("screen.json")
	var r := {}
	await assert_error(func() -> void: r["art"] = BaseArt.load_from(path)) \
		.is_push_error("BaseArt: %s: version is two, want 1" % path)
	var art: BaseArt = r["art"]
	assert_bool(art.ok()).is_false()
	assert_str(art.error).is_not_empty()
	assert_array(art.slot_ids()).is_empty()
	assert_dict(art.slot("tower_1")).is_empty()
	assert_dict(art.room("keepers_quarters")).is_empty()
	assert_object(art.texture("sky")).is_null()


# --- 26. what layout_error rejects -------------------------------------------------------------

## Gives the Ritual chamber (person "behind") the Library's cut items, so its person needs "h".
static func _ritual_with_items(d: Dictionary) -> void:
	var rc: Dictionary = d["rooms"]["ritual_chamber"]
	var lib: Dictionary = d["rooms"]["library"]
	for k in ["items", "items_size", "items_h", "main"]:
		rc[k] = lib[k].duplicate(true) if lib[k] is Array else lib[k]  # known picture names


func test_layout_error_rejects_a_missing_person_number_of_each_place() -> void:
	_assert_rejects([
		["powder_store: person h", func(d: Dictionary) -> void:
			d["rooms"]["powder_store"]["person"].erase("h")],
		["boathouse: person gap", func(d: Dictionary) -> void:
			d["rooms"]["boathouse"]["person"].erase("gap")],
		["gun_yard: person drop", func(d: Dictionary) -> void:
			d["rooms"]["gun_yard"]["person"].erase("drop")],
		["keepers_quarters: person overlap", func(d: Dictionary) -> void:
			d["rooms"]["keepers_quarters"]["person"].erase("overlap")],
		["keepers_quarters: person whole_drop", func(d: Dictionary) -> void:
			d["rooms"]["keepers_quarters"]["person"].erase("whole_drop")],
		["ritual_chamber: person stack", func(d: Dictionary) -> void:
			d["rooms"]["ritual_chamber"]["person"].erase("stack")],
		["ritual_chamber: person dx", func(d: Dictionary) -> void:
			d["rooms"]["ritual_chamber"]["person"].erase("dx")],
		["ritual_chamber: person h", _ritual_with_items],
	])


func test_layout_error_rejects_a_bad_glow_point_or_glow_shape() -> void:
	var cases := []
	for k in ["x", "y", "whole_x", "whole_y"]:
		cases.append(["library: glow %s" % k, func(d: Dictionary) -> void:
			d["rooms"]["library"]["glow"].erase(k)])
	cases.append(["library: glow item nope", func(d: Dictionary) -> void:
		d["rooms"]["library"]["glow"]["item"] = "nope"])
	for k in ["rings", "half_w", "up", "down", "alpha_step"]:
		cases.append(["glow_shape %s" % k, func(d: Dictionary) -> void:
			d["furniture"]["glow_shape"].erase(k)])
	cases.append(["glow_shape color", func(d: Dictionary) -> void:
		d["furniture"]["glow_shape"]["color"] = [130, 255]])
	_assert_rejects(cases)


func test_layout_error_rejects_a_slot_list_the_plan_cannot_use() -> void:
	_assert_rejects([
		# LT-290: the cellars are painted places now; the cliff `yard` is no longer required
		["no slot under_2", func(d: Dictionary) -> void: _slot(d, "under_2")["id"] = "cliff"],
		["no slot lean_attic", func(d: Dictionary) -> void:
			(d["slots"] as Array).erase(_slot(d, "lean_attic"))],
		["big_1: id twice", func(d: Dictionary) -> void: _slot(d, "big_2")["id"] = "big_1"],
		["tower slots have orders", func(d: Dictionary) -> void:
			_slot(d, "tower_6")["order"] = 7],
		["tower slots have orders", func(d: Dictionary) -> void:
			_slot(d, "tower_6")["kind"] = "house"],
		["no water slot", func(d: Dictionary) -> void: _slot(d, "hut")["kind"] = "house"],
	])


# --- 9. import and export ----------------------------------------------------------------------

static func _imports_under(dir: String, out: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".png.import"):
			out.append(dir.path_join(f))
	for sub in DirAccess.get_directories_at(dir):
		_imports_under(dir.path_join(sub), out)


func test_every_base_picture_imports_lossless_with_mipmaps() -> void:
	var files: PackedStringArray = []
	_imports_under(BaseArt.DIR, files)
	for name: String in _layout["pictures"]:
		assert_array(Array(files)).contains(["%s/%s.png.import" % [BaseArt.DIR, name]])
	for f in files:
		var cfg := ConfigFile.new()
		assert_int(cfg.load(f)).override_failure_message(f).is_equal(OK)
		assert_str(str(cfg.get_value("remap", "uid", ""))).override_failure_message(f) \
			.starts_with("uid://")
		assert_int(cfg.get_value("params", "compress/mode", -1)).override_failure_message(f) \
			.is_equal(0)
		assert_bool(cfg.get_value("params", "mipmaps/generate", false)) \
			.override_failure_message(f).is_true()
		assert_bool(cfg.get_value("params", "process/fix_alpha_border", false)) \
			.override_failure_message(f).is_true()
		assert_int(cfg.get_value("params", "detect_3d/compress_to", -1)) \
			.override_failure_message(f).is_equal(0)


func test_the_web_export_ships_the_layout_json() -> void:
	var cfg := ConfigFile.new()
	assert_int(cfg.load("res://export_presets.cfg")).is_equal(OK)
	var filters: Array = Array(str(cfg.get_value("preset.0", "include_filter", "")).split(",")) \
		.map(func(s: String) -> String: return s.strip_edges())
	assert_array(filters).contains(["assets/base/*.json"])


# --- LT-292 §4.11: the buyers' pictures (S9 behaviour 30) ---------------------------------------

static func _set_when(d: Dictionary, name: String, when: String) -> void:
	for q: Dictionary in d["scenery"]:
		if q["name"] == name:
			q["when"] = when


## A scenery `when` is "always", "closed floors", "open floors", "buyer <id>" or "no buyer <id>";
## the kit's own wording ("yith called") is the import script's to rewrite, not the game's.
func test_layout_error_rejects_a_scenery_when_the_cut_away_does_not_know() -> void:
	_assert_rejects([
		["unknown when", func(d: Dictionary) -> void: _set_when(d, "yith", "yith called")],
		["unknown when", func(d: Dictionary) -> void: _set_when(d, "rift_crack", "yith not called")],
		["unknown when", func(d: Dictionary) -> void: _set_when(d, "smugglers", "smugglers called")],
		["unknown when", func(d: Dictionary) -> void: _set_when(d, "sky", "")],
	])
	assert_str(_err(func(d: Dictionary) -> void: _set_when(d, "sky", "no buyer smugglers"))) \
		.is_empty()


## Every "buyer <id>" / "no buyer <id>" of the shipped layout names a RelicBuyers id, and every
## buyer has at least one picture of its own.
func test_every_buyer_picture_names_a_roster_buyer_and_every_buyer_has_one() -> void:
	var ids := RelicBuyers.ids()
	assert_array(Array(ids)).is_equal(["smugglers", "yith", "nodens"])
	var has := {}
	for q: Dictionary in _layout["scenery"]:
		var w: String = q["when"]
		if not "buyer " in w:
			continue
		var id := w.trim_prefix("no ").trim_prefix("buyer ")
		assert_bool(ids.has(id)).override_failure_message("%s: %s" % [q["name"], w]).is_true()
		if w.begins_with("buyer "):
			has[id] = true
	for id: String in ids:
		assert_bool(has.has(id)).override_failure_message("no picture for " + id).is_true()
