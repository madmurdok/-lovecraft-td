class_name ArchitectureGuardTest
extends GdUnitTestSuite
## LT-65 architecture guards beyond the sim boundary (docs/design/LT-65-architecture-review.md
## section 4). Static scans reusing SimBoundaryTest's `_gd_files` and `_code_lines` (comments
## and strings blanked). Each guard lands in the block that makes it pass.

const SUPPORT_DIR := "res://tests/support/"


## G8 (LT-74, B1): a Game is built in tests/ only by tests/support/ (GameFixture).
func test_g8_game_is_built_only_by_the_shared_fixture() -> void:
	var scan := SimBoundaryTest.new()
	var re := RegEx.create_from_string("\\bGame\\.new\\(")
	var hits: Array[String] = []
	var scanned := 0
	for f in scan._gd_files("res://tests"):
		if f.begins_with(SUPPORT_DIR):
			continue
		scanned += 1
		for entry: Array in scan._code_lines(FileAccess.get_file_as_string(f)):
			if re.search(entry[1]) != null:
				hits.append("%s:%d" % [f, entry[0]])
	scan.free()
	assert_int(scanned).is_greater(20)  # the scan really walked tests/
	assert_array(hits).override_failure_message(
		"Game.new() outside tests/support/ (use GameFixture.make_game): " + ", ".join(hits)
	).is_empty()



## G1 (LT-76, B2): no rule copies outside the sim. ui/, scenes/ and tools/ name none of the
## light / shadow multipliers, the flare's oil cost (any `.cost_oil`) or speed, the oil
## cap, sanity_factor(, in_cast_radius( or a flare burn rebuilt from flare_seconds() ticks
## (comments and strings blanked, continuation lines joined); they ask TowerRules,
## LightRules or the Simulation facade instead. The denylist is pinned (LT-65 §4, widened
## by the LT-76 review F6).
const G1_DIRS := ["res://ui", "res://scenes", "res://tools"]
const G1_DENY := "\\.(occult_power_mult|mundane_fire_interval_mult|mundane_ignore_miss" \
	+ "|mundane_miss_chance_add|enemy_speed_mult|cost_oil)\\b|oil\\.cap\\b" \
	+ "|sanity_factor\\(|in_cast_radius\\(|ticks\\(\\s*(\\w+\\.)?flare_seconds\\("


func test_g1_no_rule_copies_outside_the_sim() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	for dir: String in G1_DIRS:
		for f in scan._gd_files(dir):
			scanned += 1
			hits.append_array(_find_joined(scan, f, FileAccess.get_file_as_string(f), G1_DENY))
	var probes := ["x = eco.flare.cost_oil", "var f := eco.flare\nx = f.cost_oil",
		"x = maxi(left, SimTime.ticks(\n\tsim.flare_seconds()))", "x = eco.oil.cap",
		"x = cfg.economy.beam \\\n\t.occult_power_mult"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += _find_joined(scan, "probe.gd", p, G1_DENY).size()
	var near := _find_joined(scan, "near.gd", "x = sim.flare_cost_oil()\ny = sim.oil_cap()",
		G1_DENY)
	scan.free()
	assert_int(scanned).is_greater(20)  # the scan really walked ui/, scenes/ and tools/
	assert_int(probe_hits).is_equal(probes.size())  # each copy form is caught
	assert_array(near).is_empty()  # the facade calls are not
	assert_array(hits).override_failure_message(
		"rule copy outside sim/ (use TowerRules / LightRules / the Simulation facade): "
		+ ", ".join(hits)).is_empty()


## G2 (LT-35, B4): pixels only in the view. The pixel scale and the board origin (`CELL`,
## `BOARD_ORIGIN`, `ORIGIN`; `/ CELL` picking included) are named only in
## scenes/board/board_view.gd (BoardView). sim/, tools/, scenes/ (the board layers too),
## ui/ and tests/ (but tests/support/) ask the view: cell_at_screen, cell_to_world,
## cells_to_px, world_rect, play_rect, unproject (LT-66: and origin(), which holds the pan;
## LT-126: and project, depth, ring).
const G2_DIRS := ["res://sim", "res://tools", "res://scenes", "res://ui", "res://tests"]
const G2_HOME := "res://scenes/board/board_view.gd"
const G2_DENY := "\\b(CELL|BOARD_ORIGIN|ORIGIN)\\b"


func test_g2_pixels_only_in_the_view() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	var home_hits := 0
	for dir: String in G2_DIRS:
		for f in scan._gd_files(dir):
			if f.begins_with(SUPPORT_DIR):
				continue
			var found := _find_joined(scan, f, FileAccess.get_file_as_string(f), G2_DENY)
			if f == G2_HOME:
				home_hits = found.size()
				continue
			scanned += 1
			hits.append_array(found)
	var probes := ["p = cells * Board.CELL", "board.position = Game.BOARD_ORIGIN",
		"r = CELL * 0.25", "c = Vector2i(floori(p.x / CELL), 0)", "o = BoardView.ORIGIN",
		"x = Rect2(o, Vector2(\n\tBoard.CELL, 1))"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += _find_joined(scan, "probe.gd", p, G2_DENY).size()
	var clean := _find_joined(scan, "near.gd",
		"r = view.cells_to_px(MARK_SLOW_CELLS)\np = view.cell_to_world(c)\nb = view.world_rect()",
		G2_DENY)
	scan.free()
	assert_int(scanned).is_greater(100)  # sim/, tools/, scenes/, ui/ and tests/ were walked
	assert_int(home_hits).is_greater(0)  # the view itself holds them
	assert_int(probe_hits).is_equal(probes.size())  # each pixel form is caught
	assert_array(clean).is_empty()  # the view calls are not
	assert_array(hits).override_failure_message(
		"pixel scale or board origin outside BoardView (ask the view): " + ", ".join(hits)) \
		.is_empty()


## G2, board-plane roles (LT-126, LT-64 §1.3): under scenes/ and ui/ outside BoardView, no
## raw cell -> px point map and no ground ring drawn by hand. Points go through
## view.project(p, h) (ground, upright anchor, height), lengths and upright shapes through
## view.cells_to_px; so `cell_to_world(` (a point, or a direction times a scalar: the old
## U/H forms) is denied, and so is a `draw_arc(` centred straight on a view call (a ground
## ring: use view.ring). A ring round an already projected body (`draw_arc(px, ...)`) is an
## upright shape and passes; text cannot tell it from a ground ring at a projected point,
## so (LT-126/S3 L2) the two layers with no upright ring left, fx and overlay, deny
## `draw_arc(` outright (G2_ROLE_NO_ARC). `cells_to_px(1)` / `cells_to_px(1.0)` is a point
## scale in disguise (`p * view.cells_to_px(1.0)`, the old cell_to_world) and is denied too.
const G2_ROLE_DIRS := ["res://scenes", "res://ui"]
const G2_ROLE_DENY := "\\bcell_to_world\\(|\\bdraw_arc\\s*\\(\\s*[\\w.]*\\bview\\." \
	+ "|\\bcells_to_px\\(\\s*1(\\.0*)?\\s*\\)"
const G2_ROLE_NO_ARC_FILES := ["res://scenes/board/fx_layer.gd",
	"res://scenes/board/overlay_layer.gd"]
## LT-137: the fx renderer scripts hold FxLayer's draw bodies, so every file there is no-arc too.
const G2_ROLE_NO_ARC_DIRS := ["res://scenes/board/fx/"]
const G2_ROLE_NO_ARC := "\\bdraw_arc\\s*\\("


func _g2_in_no_arc_dir(f: String) -> bool:
	for d: String in G2_ROLE_NO_ARC_DIRS:
		if f.begins_with(d):
			return true
	return false


func test_g2_board_plane_roles_named_in_the_view() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	var home_hits := 0
	var no_arc_scanned := 0
	for dir: String in G2_ROLE_DIRS:
		for f in scan._gd_files(dir):
			var text := FileAccess.get_file_as_string(f)
			var found := _find_joined(scan, f, text, G2_ROLE_DENY)
			if f == G2_HOME:
				home_hits = found.size()
				continue
			scanned += 1
			hits.append_array(found)
			if f in G2_ROLE_NO_ARC_FILES or _g2_in_no_arc_dir(f):
				no_arc_scanned += 1
				hits.append_array(_find_joined(scan, f, text, G2_ROLE_NO_ARC))
	var probes := ["var d := view.cell_to_world(Vector2(1, -1).normalized()) * 0.3",
		"var base := head - view.cell_to_world(dir) * 0.3",
		"draw_circle(a + view.cell_to_world(dir) * 0.3, r, c)",
		"var h := view.cell_to_world(_arc_lift(a, b)) \\\n\t* 2.0",
		"var px := view.cell_to_world(p)",
		"draw_arc(view.project(c), r, 0, TAU, 32, col, 2.0)",
		"draw_arc(\n\tgame.board.view.cell_centre(c), r, 0, TAU, 32, col, 2.0)",
		"draw_circle(fx[\"from\"] * view.cells_to_px(1.0), r, c)",
		"var b := p * view.cells_to_px(1)"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += _find_joined(scan, "probe.gd", p, G2_ROLE_DENY).size()
	# In fx/overlay a ring round a pre-projected point is caught as well (the S3 probe form).
	var arc_probes := ["draw_arc(b, view.cells_to_px(0.2 + 0.3 * k), 0, TAU, 24, c, 2.0)",
		"draw_arc(\n\tpx, r, 0, TAU, 24, c, 2.0)", "draw_arc (px, r, 0, TAU, 24, c, 2.0)"]
	var arc_hits := 0
	for p: String in arc_probes:
		arc_hits += _find_joined(scan, "probe.gd", p, G2_ROLE_NO_ARC).size()
	var clean := _find_joined(scan, "near.gd",
		"view.ring(self, c, r, col, 2.0, 32)\ndraw_arc(px, r, 0, TAU, 24, col, 2.0)\n"
		+ "h = view.project(p, 0.4)\nd = dir * view.cells_to_px(0.3)\nq = view.cell_to_screen(p)"
		+ "\nt = view.cells_to_px(1.2)\ng = view.ground(p)\nw = view.cells_to_px(10.0)",
		G2_ROLE_DENY)
	scan.free()
	assert_int(scanned).is_greater(20)  # scenes/ and ui/ were walked
	assert_int(home_hits).is_greater(0)  # the view itself holds cell_to_world and draw_arc
	# both files exist, and the fx renderer dir (base, registry, 13 kinds) was scanned
	assert_int(no_arc_scanned).is_greater_equal(G2_ROLE_NO_ARC_FILES.size() + 15)
	assert_int(probe_hits).is_equal(probes.size())  # each raw form is caught
	assert_int(arc_hits).is_equal(arc_probes.size())
	assert_array(clean).is_empty()  # the role calls are not
	assert_array(hits).override_failure_message(
		"raw cell -> px or a hand-drawn ground ring outside BoardView (use view.ground / "
		+ "view.project / view.ring / view.cells_to_px): " + ", ".join(hits)).is_empty()


## LT-126/S7: the G2 role matcher on sample lines, one per raw form it must deny and the
## near misses it must let through (the role calls, other lengths, look-alike names).
func test_g2_role_matcher_denies_the_raw_forms_and_passes_the_named_roles() -> void:
	var scan := SimBoundaryTest.new()
	var raw := {
		"cell_to_world point": "var px := game.board.view.cell_to_world(e.position(alpha))",
		"cell_to_world split": "var px := view.cell_to_world(\n\tp + d)",
		"ground ring by hand": "draw_arc(view.ground(c), view.cells_to_px(r), 0, TAU, 32, k, 2.0)",
		"spaced unit scale": "var a := p * view.cells_to_px( 1.0 )",
		"long unit scale": "var a := p * view.cells_to_px(1.00)",
	}
	for name: String in raw:
		assert_array(_find_joined(scan, "probe.gd", raw[name], G2_ROLE_DENY)) \
			.override_failure_message(name).has_size(1)
	var arc_raw := {
		"arc at a projected point": "draw_arc(px, view.cells_to_px(r), 0, TAU, 32, k, 2.0)",
		"split arc": "draw_arc(\n\tpx,\n\tr, 0, TAU, 32, k, 2.0)",
	}
	for name: String in arc_raw:
		assert_array(_find_joined(scan, "probe.gd", arc_raw[name], G2_ROLE_NO_ARC)) \
			.override_failure_message(name).has_size(1)
	var near := ["view.ring(self, c, r, col, 2.0, 32)", "var g := view.ground(p)",
		"var u := view.project(p, 0.4 + dr)", "var w := view.cells_to_px(1.5)",
		"var w := view.cells_to_px(0.1)", "var w := view.cells_to_px(10.0)",
		"var w := view.cells_to_px(12)", "var s := view.cell_to_screen(p)",
		"var my_cell_to_world := 1", "draw_arc_count += 1",
		"# a comment may say cell_to_world(p) or draw_arc(view.ground(c))"]
	for line: String in near:
		assert_array(_find_joined(scan, "near.gd", line, G2_ROLE_DENY)) \
			.override_failure_message(line).is_empty()
	scan.free()


## G3 (LT-76, LT-77, LT-35): one cell centre. Under sim/, tools/, scenes/ and ui/ a
## hand-written centre (`.x + 0.5`, `0.5 + .y`, `Vector2(c) + Vector2(0.5, 0.5)`,
## continuation lines joined) appears only in the topologies' centre(): sim/grid/square_grid.gd
## and sim/grid/hex_grid.gd (LT-108 F5).
## B4: the scan covers BoardView and the board layers (scenes/), which take centres from
## GridTopology.centre and map them with BoardView.cell_to_world.
const G3_DIRS := ["res://sim", "res://tools", "res://scenes", "res://ui"]
const G3_HOME := ["res://sim/grid/square_grid.gd", "res://sim/grid/hex_grid.gd"]
const G3_CENTRE := "\\.(x|y)\\s*\\+\\s*0\\.5\\b|\\b0\\.5\\s*\\+\\s*[\\w.]*\\.(x|y)\\b" \
	+ "|\\+\\s*Vector2\\(\\s*0\\.5\\s*,\\s*0\\.5\\s*\\)"


func test_g3_one_cell_centre() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var home_hits := 0
	var view_scanned := false
	for dir: String in G3_DIRS:
		for f in scan._gd_files(dir):
			view_scanned = view_scanned or f == G2_HOME
			var found := _find_joined(scan, f, FileAccess.get_file_as_string(f), G3_CENTRE)
			if f in G3_HOME:
				home_hits += found.size()
			else:
				hits.append_array(found)
	var probes := ["p = Vector2(cell) + Vector2(0.5, 0.5)", "p = Vector2(0.5 + c.x, 1)",
		"p = Vector2(cell.x\n\t+ 0.5, cell.y)",
		"p = view.cell_to_world(Vector2(cell) + Vector2(0.5, 0.5))"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += _find_joined(scan, "probe.gd", p, G3_CENTRE).size()
	scan.free()
	assert_int(probe_hits).is_equal(probes.size())  # each centre form is caught
	assert_int(home_hits).is_equal(4)  # the rules themselves: x and y in each home
	assert_bool(view_scanned).is_true()  # BoardView is in the scope
	assert_array(hits).override_failure_message(
		"cell centre written by hand (use GridTopology.centre): " + ", ".join(hits)).is_empty()


## G7 (LT-84, B9): selection via the model. Under ui/, scenes/ and tools/ nothing assigns the
## board's selection fields (`selected_cell / _range / _glyph / _cast =`, the 21 UI writes
## LT-65 #12 found) nor a SelectionModel field outside scenes/board/selection_model.gd: the
## panels call its methods, which emit `changed`. Forms caught (LT-84 F2): `selection.cell =`,
## compound `selection.range_cells += 1`, an alias (`var s := game.selection` or any name
## typed `: SelectionModel`) then `s.cell = c`, the private `_assign(` and `selection.set(`.
## LT-66 §4: `enemy_id` too; the monster card writes it only through `show_enemy(id)`.
## Comparisons (`==`, `!=`, `<=`, `>=`) are reads and pass.
const G7_DIRS := ["res://ui", "res://scenes", "res://tools"]
const G7_HOME := "res://scenes/board/selection_model.gd"
const G7_WRITE_OP := "\\s*[-+*/%|&^]?=(?!=)"
const G7_DENY := "\\bselected_(cell|range|glyph|cast)" + G7_WRITE_OP \
	+ "|\\bselection\\.(cell|range_cells|glyph|cast|enemy_id)" + G7_WRITE_OP \
	+ "|\\bselection\\.(set|_assign)\\(|\\b_assign\\("
## A name that holds a SelectionModel: typed `: SelectionModel` (var, parameter) or `var x =
## <anything>.selection` / `SelectionModel.new()`.
const G7_ALIAS := "\\b(\\w+)\\s*:\\s*SelectionModel\\b" \
	+ "|\\bvar\\s+(\\w+)\\s*:?=\\s*(?:[\\w.]*\\.)?selection\\s*$" \
	+ "|\\b(\\w+)\\s*:?=\\s*SelectionModel\\.new\\("


## `file:line: match` for every selection write in `text`: G7_DENY plus a field write through
## any alias of a SelectionModel found in the same file.
func _g7_hits(scan: SimBoundaryTest, file: String, text: String) -> Array[String]:
	var alias_re := RegEx.create_from_string(G7_ALIAS)
	var aliases: Array[String] = []
	for st: Array in _statements(scan, text):
		for m in alias_re.search_all(st[1]):
			for g in range(1, 4):
				var n := m.get_string(g)
				if not n.is_empty() and n != "selection" and not aliases.has(n):
					aliases.append(n)
	var hits := _find_joined(scan, file, text, G7_DENY)
	if not aliases.is_empty():
		hits.append_array(_find_joined(scan, file, text,
			"\\b(" + "|".join(aliases) + ")\\.(cell|range_cells|glyph|cast|enemy_id)"
			+ G7_WRITE_OP))
	return hits


func test_g7_selection_is_written_only_through_the_model() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var home_scanned := false
	for dir: String in G7_DIRS:
		for f in scan._gd_files(dir):
			if f == G7_HOME:
				home_scanned = true
				continue
			hits.append_array(_g7_hits(scan, f, FileAccess.get_file_as_string(f)))
	scan.free()
	assert_bool(home_scanned).is_true()  # the model is in the scope
	assert_array(hits).override_failure_message(
		"selection written outside SelectionModel: " + ", ".join(hits)).is_empty()


## The guard fires on planted violations (each source string is one violation) and not on
## reads, comparisons, method calls or other objects' `.cell`.
func test_g7_catches_planted_writes_and_passes_reads() -> void:
	var scan := SimBoundaryTest.new()
	var planted := {
		"board field": "game.board.selected_cell = c",
		"board field spaced": "board.selected_range=0.0",
		"board glyph": "b.selected_glyph = \"\"",
		"board cast compound": "b.selected_cast += \"x\"",
		"direct cell": "game.selection.cell = c",
		"direct range": "game.selection.range_cells = r",
		"direct compound": "game.selection.range_cells += 1.0",
		"direct compound minus": "selection.range_cells -= 1.0",
		"alias var": "var s = game.selection\ns.cell = c",
		"alias inferred": "var sel := board.selection\nsel.glyph = \"R\"",
		"alias compound": "var sel := board.selection\nsel.range_cells *= 2.0",
		"alias typed var": "var m: SelectionModel = make()\nm.cast = \"light\"",
		"alias typed param": "func f(m: SelectionModel, c: Vector2i) -> void:\n\tm.cell = c",
		"alias new": "var m := SelectionModel.new()\nm.cell = c",
		"alias multiline": "var s := game.selection\ns.range_cells \\\n\t= 3.0",
		"private _assign": "game.selection._assign(c, 0.0, \"\", \"\")",
		"bare _assign": "_assign(c, 0.0, \"\", \"\")",
		"set()": "game.selection.set(\"cell\", c)",
	}
	var missed: Array[String] = []
	for k: String in planted:
		if _g7_hits(scan, "probe.gd", planted[k]).is_empty():
			missed.append(k)
	var reads := {
		"compare": "if game.board.selected_range != r:",
		"equals": "x = sel.cell == c",
		"alias compare": "var s := game.selection\nif s.cell == c and s.range_cells >= 1.0:",
		"alias read": "var s := game.selection\nx = s.cell",
		"alias le": "var s := game.selection\nok = s.range_cells <= 2.0",
		"methods": "game.selection.set_ring(r, cast)\ngame.selection.clear()",
		"other object": "var t := sim.tower_at_cell(c)\nt.cell = c",
		"comment": "# game.selection.cell = c",
		"string": "x = \"selection.cell = c\"",
	}
	var false_hits: Array[String] = []
	for k: String in reads:
		if not _g7_hits(scan, "probe.gd", reads[k]).is_empty():
			false_hits.append(k)
	scan.free()
	assert_array(missed).override_failure_message(
		"G7 did not fire on: " + ", ".join(missed)).is_empty()
	assert_array(false_hits).override_failure_message(
		"G7 fired on a read: " + ", ".join(false_hits)).is_empty()


## G10 (LT-77): one topology. Outside the topology files (sim/grid/*grid*.gd) no
## neighbour arithmetic, board-size loops, bounds test, NEIGHBOURS table or hand-written
## centre-to-centre length: those are GridTopology.neighbours / cells / contains / distance.
const G10_DIRS := ["res://sim", "res://tools", "res://scenes", "res://ui"]
const G10_HOME_DIR := "res://sim/grid/"
const G10_DENY := "Vector2i\\.(LEFT|RIGHT|UP|DOWN)\\b" \
	+ "|\\bfor\\s+\\w+\\s+in\\s+[\\w.]*\\.(width|height)\\b" \
	+ "|\\.in_bounds\\(|\\bNEIGHBOURS\\b" \
	+ "|Vector2\\(\\s*\\w+\\s*-\\s*\\w+\\s*\\)\\.length\\(\\)"


func _is_g10_home(f: String) -> bool:
	return f.begins_with(G10_HOME_DIR) and f.get_file().contains("grid")


func test_g10_one_topology() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	var home_scanned := 0
	for dir: String in G10_DIRS:
		for f in scan._gd_files(dir):
			if _is_g10_home(f):
				home_scanned += 1
				continue
			scanned += 1
			hits.append_array(_find_joined(scan, f, FileAccess.get_file_as_string(f), G10_DENY))
	var probes := ["n = c + Vector2i.LEFT", "for x in map.width:", "for y in m.height:",
		"if map.in_bounds(c):", "for d in NEIGHBOURS:", "d = Vector2(a - b).length()",
		"n = c + Vector2i(\n\tVector2i.UP)"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += _find_joined(scan, "probe.gd", p, G10_DENY).size()
	var clean := _find_joined(scan, "near.gd",
		"for c in grid.cells():\nx = grid.neighbours(c)\nd = grid.distance(a, b)", G10_DENY)
	scan.free()
	assert_int(scanned).is_greater(40)  # sim/, tools/, scenes/ and ui/ really were walked
	# grid_topology.gd, grid_factory.gd, square_grid.gd and hex_grid.gd are the exempt ones
	assert_int(home_scanned).is_equal(4)
	assert_int(probe_hits).is_equal(probes.size())  # each form is caught
	assert_array(clean).is_empty()  # the topology calls are not
	assert_array(hits).override_failure_message(
		"grid geometry outside the topology files (use GridTopology): " + ", ".join(hits)) \
		.is_empty()


## G15 (LT-108): tiles from the polygon. Under sim/, tools/, scenes/ and ui/ (code only,
## statements joined) no `cell_rect` (deleted: tiles are BoardView.cell_polygon /
## fill_cell / outline_cell), no hand-built cell corner `- Vector2(0.5, 0.5)` (G3 owns the
## `+` form) and no topology built outside GridFactory (`<Name>Grid.new(`).
const G15_DIRS := ["res://sim", "res://tools", "res://scenes", "res://ui"]
const G15_FACTORY := "res://sim/grid/grid_factory.gd"
const G15_RECT := "\\bcell_rect\\b|-\\s*Vector2\\(\\s*0\\.5\\s*,\\s*0\\.5\\s*\\)"
const G15_NEW := "\\b[A-Z]\\w*Grid\\.new\\("


func _g15_hits(scan: SimBoundaryTest, file: String, text: String) -> Array[String]:
	var found := _find_joined(scan, file, text, G15_RECT)
	if file != G15_FACTORY:
		found.append_array(_find_joined(scan, file, text, G15_NEW))
	return found


func test_g15_tiles_from_the_polygon() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	var factory_scanned := false
	for dir: String in G15_DIRS:
		for f in scan._gd_files(dir):
			scanned += 1
			factory_scanned = factory_scanned or f == G15_FACTORY
			hits.append_array(_g15_hits(scan, f, FileAccess.get_file_as_string(f)))
	var probes := ["r = view.cell_rect(c).grow(-2)", "func cell_rect(cell: Vector2i) -> Rect2:",
		"q = view.cell_to_world(p - Vector2(0.5, 0.5))", "g = SquareGrid.new(w, h)",
		"g = HexGrid.new(3, 3)", "r = view.cell_rect(\n\tc)"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += _g15_hits(scan, "probe.gd", p).size()
	var clean := _g15_hits(scan, "near.gd",
		"p = view.cell_polygon(c)\nr = _cell_rect(c)\nview.outline_cell(self, c, k, 2.0)" \
		+ "\ng = GridFactory.make(kind, w, h)\nq = p + Vector2(0.5, 0.5)")
	scan.free()
	assert_int(scanned).is_greater(40)  # sim/, tools/, scenes/ and ui/ really were walked
	assert_bool(factory_scanned).is_true()  # the factory is in the scope, exempt only from Grid.new
	assert_int(probe_hits).is_equal(probes.size())  # each form is caught
	assert_array(clean).is_empty()  # the polygon helpers and the factory call are not
	assert_array(hits).override_failure_message(
		"tile drawn or topology built by hand (use BoardView.cell_polygon / GridFactory): "
		+ ", ".join(hits)).is_empty()


## G11 (LT-77): the sim is trig-free (determinism: no libm sin/cos in replayed code). Code
## lines only (comments and strings blanked), a superset of beam_test's raw-text TRIG check
## (adds deg_to_rad and a bare angle(); that test stays as the LT-26 beam proof).
const G11_DENY := "\\b(sin|cos|tan|atan2?|asin|acos|deg_to_rad|rotated|angle)\\("


func test_g11_the_sim_is_trig_free() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var files: Array[String] = scan._gd_files("res://sim")
	for f in files:
		hits.append_array(scan._find(f, scan._code_lines(FileAccess.get_file_as_string(f)),
			G11_DENY))
	var probes := ["a = sin(t)", "a = cos(t)", "a = atan2(y, x)", "a = atan(x)",
		"a = deg_to_rad(d)", "v = v.rotated(1.0)", "a = v.angle()", "a = tan(x)",
		"a = asin(x)", "a = acos(x)"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += scan._find("probe.gd", scan._code_lines(p), G11_DENY).size()
	var clean := scan._find("near.gd", scan._code_lines("x = half_angle(y)\nz = sqrt(w)"),
		G11_DENY)
	scan.free()
	assert_int(files.size()).is_greater(20)
	assert_int(probe_hits).is_equal(probes.size())
	assert_array(clean).is_empty()
	assert_array(hits).override_failure_message(
		"trig in sim/ (cross-platform determinism): " + ", ".join(hits)).is_empty()


## G18 (LT-133): balance values live in data, not as sim constants. The three code defaults
## that moved to data (summon contact 0.4, ally contact, exit_sanity 20) stay gone from the sim's
## code lines (comments and strings blanked).
const G18_DENY := "\\b(DEFAULT_SUMMON_CONTACT|ALLY_CONTACT|DEFAULT_EXIT_SANITY)\\b"


func test_g18_removed_balance_constants_stay_gone() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var files: Array[String] = scan._gd_files("res://sim")
	for f in files:
		hits.append_array(scan._find(f, scan._code_lines(FileAccess.get_file_as_string(f)),
			G18_DENY))
	var probes := ["const DEFAULT_SUMMON_CONTACT := 0.4", "var c := ALLY_CONTACT",
		"x = DEFAULT_EXIT_SANITY"]
	var probe_hits := 0
	for p: String in probes:
		probe_hits += scan._find("probe.gd", scan._code_lines(p), G18_DENY).size()
	var clean := scan._find("near.gd", scan._code_lines("# ALLY_CONTACT was\nx = MY_ALLY_CONTACT_2"),
		G18_DENY)
	scan.free()
	assert_int(files.size()).is_greater(20)
	assert_int(probe_hits).is_equal(probes.size())
	assert_array(clean).is_empty()
	assert_array(hits).override_failure_message(
		"balance constant back in sim/: " + ", ".join(hits)).is_empty()


## G17 (LT-132, architecture review 2026-11-27 M1): block import directions. Every .gd file
## under G17_SOURCE_DIRS belongs to the block of its directory (G17_BLOCK_OF_DIR; a new folder
## fails until it is listed). Each global class name on a code line (comments and strings
## blanked) whose class lives in another block is an edge; an edge must be in G17_ALLOW
## (block -> blocks it may name) or G17_ALLOW_CLASS (one class across an otherwise closed edge),
## or be listed in G17_KNOWN_VIOLATIONS. That list only shrinks: an entry that no longer occurs
## fails too, so fixing a leak means deleting its row. Seeded from the edges of release-0.16.0
## (LT-134 layout); tests/sim_layout_test.gd pins a stricter subset (bottom blocks, defs) and
## agrees with this table. Not covered: the per-guard *_DIRS scopes (each is a guard's own scan
## scope, some include tests/; folding them into this table would couple unrelated guards).
const G17_SOURCE_DIRS := ["res://sim", "res://scenes", "res://ui", "res://tools", "res://io",
	"res://screen"]
const G17_BLOCK_OF_DIR := {
	"res://sim": "sim", "res://sim/kernel": "sim/kernel", "res://sim/api": "sim/api",
	"res://sim/grid": "sim/grid", "res://sim/defs": "sim/defs", "res://sim/rules": "sim/rules",
	"res://sim/mapgen": "sim/mapgen", "res://sim/core": "sim/core",
	"res://sim/core/systems": "sim/core/systems", "res://sim/core/traits": "sim/core/traits",
	"res://sim/view": "sim/view",
	"res://scenes": "scenes", "res://scenes/board": "scenes/board",
	"res://scenes/board/fx": "scenes/board",
	"res://ui": "ui", "res://ui/text": "ui/text", "res://ui/model": "ui/model",
	"res://tools": "tools", "res://tools/bot": "tools", "res://tools/golden": "tools",
	"res://tools/mapgen": "tools", "res://tools/proto": "tools",
	"res://tools/editor": "tools/editor",  # LT-219: the map editor composes the board without a Game
	"res://io": "io",
	"res://screen": "screen",  # LT-136: the fixed screen frame (ScreenFrame)
}
## Blocks that are only edge targets (not scanned): a class below one of these roots.
const G17_TARGET_ROOTS := {"res://tests/": "tests", "res://addons/": "addons"}
const G17_ALLOW := {
	"sim/kernel": [],
	"sim/api": [],
	"sim/grid": [],
	"sim/defs": ["sim/kernel", "sim/grid", "sim/core/traits"],  # defs -> traits: LT-134 Q3a
	"sim": ["sim/kernel", "sim/defs"],
	"sim/rules": ["sim", "sim/kernel", "sim/grid", "sim/defs"],
	"sim/mapgen": ["sim/kernel", "sim/grid"],
	"sim/core": ["sim", "sim/kernel", "sim/api", "sim/grid", "sim/defs", "sim/rules",
		"sim/core/systems", "sim/core/traits"],
	"sim/core/systems": ["sim", "sim/kernel", "sim/api", "sim/grid", "sim/defs", "sim/rules",
		"sim/core", "sim/core/traits"],
	"sim/core/traits": ["sim/kernel", "sim/defs", "sim/core", "sim/core/systems"],
	# sim root: SimDriver (LT-147) takes the GameConfig a run starts from.
	"sim/view": ["sim", "sim/kernel", "sim/api", "sim/defs", "sim/core"],
	"io": ["sim", "sim/kernel"],
	"screen": [],  # LT-136: ScreenFrame names no class
	"ui/model": ["sim", "sim/defs", "sim/rules"],
	"ui/text": ["io", "sim", "sim/api", "sim/defs", "ui/model"],
	"ui": ["screen", "sim", "sim/api", "sim/defs", "sim/view", "ui/model", "ui/text"],
	"scenes/board": ["io", "screen", "sim", "sim/api", "sim/defs", "sim/grid", "sim/rules",
		"sim/view"],
	"scenes": ["io", "scenes/board", "screen", "sim", "sim/api", "sim/core", "sim/defs",
		"sim/view", "ui", "ui/text"],
	# tools reach the runtime only through view/api (owner, LT-132): no sim/core* here; and
	# (LT-147 owner decision B) no sim/rules: rule answers come from SimDriver. Config data
	# (sim, defs, grid) and the pure generator (mapgen) stay.
	"tools": ["io", "sim", "sim/api", "sim/defs", "sim/grid", "sim/mapgen", "sim/view", "tests"],
	# LT-219 (docs/design/LT-219-map-editor.md §2.6): the map editor names the board's classes; no
	# sim/core, sim/rules, sim/api, ui (it runs no sim). Nothing may name it (no class_name).
	"tools/editor": ["io", "screen", "sim", "sim/defs", "sim/grid", "sim/mapgen", "sim/view",
		"scenes", "scenes/board", "tools"],
}
## LT-134 §1: presentation may name SimTime (kernel) and no other kernel class.
## LT-238 (LT-210 §9.1): tools (check_map, export_map) may name IslandArt, the islands.svg writer:
## the outlines are the view's CellLook shapes, so they live with the view.
const G17_ALLOW_CLASS := {"scenes": ["SimTime"], "scenes/board": ["SimTime"], "ui": ["SimTime"],
	"tools": ["IslandArt"]}
## [from file, class it names, why it must go]. Shrink-only: delete a row when its edge is fixed.
const G17_KNOWN_VIOLATIONS := [
	["res://sim/core/simulation.gd", "SimSnapshot", "Fable L4/M7: facade builds the read model"],
	["res://sim/core/simulation.gd", "EnemyRecord", "Fable L4/M7: facade builds the read model"],
	["res://sim/core/simulation.gd", "TowerRecord", "Fable L4/M7: facade builds the read model"],
	["res://sim/core/simulation.gd", "AllyRecord", "Fable L4/M7: facade builds the read model"],
	["res://scenes/board/board_layer.gd", "Board", "Fable L6: board layer knows its parent"],
	["res://scenes/board/board_layer.gd", "Game", "Fable L6 / Opus L15: layer derives Game"],
	["res://scenes/board/entity_layer.gd", "Board", "Fable L6 / Opus L12: colours on Board"],
	["res://scenes/board/fx_layer.gd", "Board", "Fable L6 / Opus L12: colours on Board"],
	["res://scenes/board/overlay_layer.gd", "Board", "Fable L6 / Opus L12: colours on Board"],
	["res://scenes/board/phantom_layer.gd", "Board", "Fable L6: board layer knows its parent"],
]


## The G17 block of a script path: its directory's block, a target-only root's block, or "".
func _g17_block_of(path: String) -> String:
	var dir := path.get_base_dir()
	if G17_BLOCK_OF_DIR.has(dir):
		return G17_BLOCK_OF_DIR[dir]
	for root: String in G17_TARGET_ROOTS:
		if path.begins_with(root):
			return G17_TARGET_ROOTS[root]
	return ""


## Global class name -> its block ("?<dir>" when its directory is in no block).
func _g17_class_blocks() -> Dictionary:
	var out := {}
	for c: Dictionary in ProjectSettings.get_global_class_list():
		var p := str(c["path"])
		var b := _g17_block_of(p)
		out[str(c["class"])] = b if b != "" else "?" + p.get_base_dir()
	return out


## {"file|Class": ["file:line: Class (from -> to)", ...]} for every edge of `text` (a file of
## block `from`) that neither G17_ALLOW nor G17_ALLOW_CLASS permits.
func _g17_edges(scan: SimBoundaryTest, file: String, from: String, text: String,
		class_blocks: Dictionary) -> Dictionary:
	var re := RegEx.create_from_string("\\b(?:" + "|".join(class_blocks.keys()) + ")\\b")
	var allowed: Array = G17_ALLOW.get(from, [])
	var allowed_classes: Array = G17_ALLOW_CLASS.get(from, [])
	var out := {}
	for entry: Array in scan._code_lines(text):
		for m in re.search_all(entry[1]):
			var cls := m.get_string()
			var to: String = class_blocks[cls]
			if to == from or allowed.has(to) or allowed_classes.has(cls):
				continue
			var key := file + "|" + cls
			if not out.has(key):
				out[key] = []
			out[key].append("%s:%d: %s (%s -> %s)" % [file, entry[0], cls, from, to])
	return out


## Edges in `found` (as _g17_edges returns) not in `known` ([file, class, why] rows), and the
## `known` rows that `found` no longer contains.
func _g17_unexpected_and_stale(found: Dictionary, known: Array) -> Dictionary:
	var known_keys := {}
	for row: Array in known:
		known_keys[row[0] + "|" + row[1]] = true
	var unexpected: Array[String] = []
	for key: String in found:
		if not known_keys.has(key):
			unexpected.append_array(found[key])
	var stale: Array[String] = []
	for row: Array in known:
		if not found.has(row[0] + "|" + row[1]):
			stale.append("%s no longer names %s (%s)" % row)
	return {"unexpected": unexpected, "stale": stale}


func test_g17_block_import_directions() -> void:
	var scan := SimBoundaryTest.new()
	var class_blocks := _g17_class_blocks()
	var found := {}
	var unmapped: Array[String] = []
	var walked := 0
	for dir: String in G17_SOURCE_DIRS:
		for f in scan._gd_files(dir):
			walked += 1
			var from := _g17_block_of(f)
			if not G17_ALLOW.has(from):
				unmapped.append(f)
				continue
			found.merge(_g17_edges(scan, f, from, FileAccess.get_file_as_string(f), class_blocks))
	var probe := _g17_edges(scan, "res://sim/kernel/probe.gd", "sim/kernel",
		"var s: Simulation", class_blocks)
	scan.free()
	var r := _g17_unexpected_and_stale(found, G17_KNOWN_VIOLATIONS)
	assert_int(walked).is_greater(100)
	assert_str(class_blocks.get("Simulation", "")).is_equal("sim/core")
	assert_array(probe.keys()).is_equal(["res://sim/kernel/probe.gd|Simulation"])
	assert_array(unmapped).override_failure_message(
		"G17: file in a folder with no block (add it to G17_BLOCK_OF_DIR and G17_ALLOW): "
		+ ", ".join(unmapped)).is_empty()
	assert_array(r["unexpected"]).override_failure_message(
		"G17: edge outside the block allow table: " + "; ".join(r["unexpected"])).is_empty()
	assert_array(r["stale"]).override_failure_message(
		"G17: known violation fixed, delete its G17_KNOWN_VIOLATIONS row: "
		+ "; ".join(r["stale"])).is_empty()


## LT-219 B18 (docs/design/LT-219-map-editor.md §2.6): the map editor is the one tools block that
## may name the board (scenes/board); it runs no sim (no sim/core, sim/rules, sim/api, ui); no class
## in it is global, so nothing can name it; the export leaves it out.
func test_g17_only_the_map_editor_block_among_the_tools_blocks_may_name_the_board() -> void:
	var tools_blocks: Array[String] = []
	for block: String in G17_ALLOW:
		if block == "tools" or block.begins_with("tools/"):
			tools_blocks.append(block)
	assert_array(tools_blocks).contains(["tools", "tools/editor"])
	for block in tools_blocks:
		var may: bool = (G17_ALLOW[block] as Array).has("scenes/board")
		assert_bool(may).override_failure_message(block).is_equal(block == "tools/editor")
	for denied: String in ["sim/core", "sim/rules", "sim/api", "ui"]:
		assert_array(G17_ALLOW["tools/editor"]).not_contains([denied])
	assert_str(G17_BLOCK_OF_DIR["res://tools/editor"]).is_equal("tools/editor")


func test_b18_no_class_name_under_tools_editor_and_the_export_excludes_it() -> void:
	var re := RegEx.create_from_string("(?m)^\\s*class_name\\s+\\w+")
	var files := DirAccess.get_files_at("res://tools/editor")
	var gd := 0
	for f in files:
		if f.ends_with(".gd"):
			gd += 1
			assert_object(re.search(FileAccess.get_file_as_string("res://tools/editor/" + f))) \
				.override_failure_message("class_name in tools/editor/" + f).is_null()
	assert_int(gd).is_greater(2)
	var cfg := FileAccess.get_file_as_string("res://export_presets.cfg")
	var m := RegEx.create_from_string("(?m)^exclude_filter=\"([^\"]*)\"").search(cfg)
	assert_object(m).is_not_null()
	var filters: Array = Array(m.get_string(1).split(",")).map(func(s: String) -> String: return s.strip_edges())
	assert_array(filters).contains(["tools/editor/*"])


## G17 self-checks: the scanner and the judge on synthetic inputs (the real tree is the test above).
const G17_FIXTURE_CLASSES := {
	"Simulation": "sim/core", "SimTime": "sim/kernel", "ConfigReader": "sim/kernel",
	"SimSnapshot": "sim/view", "SimEvent": "sim/api", "Game": "scenes", "Board": "scenes/board",
	"Stray": "?res://stray",
}


func _g17_fixture_edges(from: String, text: String) -> Dictionary:
	var scan := SimBoundaryTest.new()
	var out := _g17_edges(scan, "res://x/probe.gd", from, text, G17_FIXTURE_CLASSES)
	scan.free()
	return out


func test_g17_ignores_class_names_in_comments_and_strings() -> void:
	var text := "# Simulation lives here\nvar s := \"Simulation\"\nvar t := 1 # Simulation"
	assert_dict(_g17_fixture_edges("sim/kernel", text)).is_empty()


func test_g17_unknown_edge_is_reported_with_file_line_class_and_blocks() -> void:
	var found := _g17_fixture_edges("sim/kernel", "var a := 1\nvar s: Simulation")
	assert_array(found.keys()).is_equal(["res://x/probe.gd|Simulation"])
	var r := _g17_unexpected_and_stale(found, [])
	assert_array(r["unexpected"]).is_equal(
		["res://x/probe.gd:2: Simulation (sim/kernel -> sim/core)"])
	assert_array(r["stale"]).is_empty()


func test_g17_word_boundary_does_not_match_longer_names() -> void:
	assert_dict(_g17_fixture_edges("sim/kernel", "var a: MySimulation\nvar b: SimulationX")) \
		.is_empty()


func test_g17_allowed_edges_pass() -> void:
	assert_dict(_g17_fixture_edges("ui", "var a: SimSnapshot\nvar b: SimEvent")).is_empty()
	assert_dict(_g17_fixture_edges("sim/core", "var a: Simulation\nvar b: SimTime")).is_empty()


func test_g17_class_exception_passes_only_for_its_listed_blocks() -> void:
	for from: String in ["scenes", "scenes/board", "ui"]:
		assert_dict(_g17_fixture_edges(from, "var t: SimTime")).is_empty()
	assert_array(_g17_fixture_edges("ui/text", "var t: SimTime").keys()) \
		.is_equal(["res://x/probe.gd|SimTime"])
	# per class, not per block: a sibling class of the same kernel block still fails
	assert_array(_g17_fixture_edges("ui", "var c: ConfigReader").keys()) \
		.is_equal(["res://x/probe.gd|ConfigReader"])


func test_g17_a_class_in_an_unmapped_folder_is_never_allowed() -> void:
	for from: String in G17_ALLOW:
		assert_dict(_g17_fixture_edges(from, "var s: Stray")).is_not_empty()


func test_g17_a_script_in_an_unmapped_folder_has_no_block() -> void:
	assert_str(_g17_block_of("res://newfolder/x.gd")).is_empty()
	assert_bool(G17_ALLOW.has(_g17_block_of("res://newfolder/x.gd"))).is_false()
	assert_str(_g17_block_of("res://ui/hud.gd")).is_equal("ui")
	assert_str(_g17_block_of("res://tests/a.gd")).is_equal("tests")


## LT-147 decision B: tools no longer reach sim/rules (nor sim/core); rule answers come from
## SimDriver.
func test_g17_tools_block_no_longer_allows_sim_rules_or_core() -> void:
	assert_array(G17_ALLOW["tools"]).not_contains(["sim/rules"])
	assert_array(G17_ALLOW["tools"]).not_contains(["sim/core"])
	assert_array(G17_ALLOW["tools"]).contains(["sim/view"])


func test_g17_a_tools_file_naming_a_rules_class_is_flagged() -> void:
	var scan := SimBoundaryTest.new()
	var classes := {"LightRules": "sim/rules", "SimDriver": "sim/view"}
	var bad := _g17_edges(scan, "res://tools/probe.gd", "tools", "var c := LightRules.covers(g)",
		classes)
	var ok := _g17_edges(scan, "res://tools/probe.gd", "tools", "var d: SimDriver", classes)
	scan.free()
	assert_array(bad.keys()).is_equal(["res://tools/probe.gd|LightRules"])
	assert_dict(ok).is_empty()


func test_g17_known_row_that_no_longer_occurs_is_stale() -> void:
	var found := _g17_fixture_edges("sim/kernel", "var s: Simulation")
	var known := [
		["res://x/probe.gd", "Simulation", "present"],
		["res://x/probe.gd", "Game", "gone"],
	]
	var r := _g17_unexpected_and_stale(found, known)
	assert_array(r["unexpected"]).is_empty()
	assert_array(r["stale"]).is_equal(["res://x/probe.gd no longer names Game (gone)"])


func test_g17_a_known_row_excuses_only_its_own_file_and_class() -> void:
	var found := _g17_fixture_edges("sim/kernel", "var s: Simulation\nvar g: Game")
	var known := [["res://other/file.gd", "Simulation", "other file"],
		["res://x/probe.gd", "Game", "own row"]]
	var r := _g17_unexpected_and_stale(found, known)
	assert_array(r["unexpected"]).is_equal(
		["res://x/probe.gd:1: Simulation (sim/kernel -> sim/core)"])
	assert_array(r["stale"]).is_equal(["res://other/file.gd no longer names Simulation (other file)"])


## G6 (LT-78, B8): the UI follows sim events. Four static scans (comments and strings blanked).
## G6a: `drain_events(` is called only in scenes/game.gd, tools/ and tests/ (and defined in
## sim/): one consumer per drain. G6b: every SimEvent.Type is named as `SimEvent.Type.<KEY>`
## in scenes/ or ui/ (a match arm, an if, a REFRESH_ON key), or is pinned in UNCONSUMED_OK
## (the board draws those from state); both ways, so the list stays exact. G6c: no
## `_process` / `_physics_process` in ui/ except PROCESS_OK (decor, gated by set_process:
## B6 pins the gating). G6d: scenes/game.gd calls `.refresh()` on no panel except the one
## `hud.refresh()` in `_ready`.
## LT-147: SimDriver forwards its tool's drain (the tool stays the one consumer).
const G6_DRAIN_HOMES := ["res://scenes/game.gd", "res://sim/view/sim_driver.gd"]
## LT-174: ROUTE_PLANNED is consumed by the board's RouteLayer (LT-172 pinned it here until then).
## LT-177: the BARRICADE_* events (pinned by LT-176) are consumed by the BarricadePanel.
## LT-180: the FLOOD_* events (pinned by LT-179) are consumed by the board's FloodLayer.
## LT-194: the RIFT_* events (pinned by LT-192) are consumed by the board's RiftLayer.
## LT-223: ROOM_BUILT and ROOM_SOLD (pinned by LT-220 / LT-223 S6) are consumed by the
## BaseScreen.
const UNCONSUMED_OK: PackedStringArray = ["SPAWNED", "ALLY_SUMMONED", "ALLY_GONE"]
const PROCESS_OK: PackedStringArray = ["res://ui/sanity_bar.gd"]
const G6_PROCESS := "\\bfunc\\s+_(physics_)?process\\s*\\("
const G6_REFRESH := "\\b(hud|picker|tower_panel|lighthouse_panel)\\.refresh\\(\\)"


func test_g6a_drain_events_only_in_the_frame_driver() -> void:
	var scan := SimBoundaryTest.new()
	var pattern := "(?<!func )\\bdrain_events\\("
	var hits: Array[String] = []
	var files: Array[String] = []
	for dir in ["res://ui", "res://scenes", "res://sim"]:
		files.append_array(scan._gd_files(dir))
	for f in files:
		if G6_DRAIN_HOMES.has(f):
			continue
		hits.append_array(scan._find(f, scan._code_lines(FileAccess.get_file_as_string(f)),
			pattern))
	var home_hits := scan._find("game.gd", scan._code_lines(
		FileAccess.get_file_as_string(G6_DRAIN_HOMES[0])), pattern)
	var probe := scan._find("probe.gd", scan._code_lines("var e = sim.drain_events()"), pattern)
	var decl := scan._find("decl.gd", scan._code_lines("func drain_events() -> void:"), pattern)
	scan.free()
	assert_int(files.size()).is_greater(20)
	assert_int(home_hits.size()).is_greater(0)  # the home really drains
	assert_int(probe.size()).is_equal(1)
	assert_array(decl).is_empty()  # the declaration is not a call
	assert_array(hits).override_failure_message(
		"drain_events( outside scenes/game.gd, tools/, tests/: " + ", ".join(hits)).is_empty()


func test_g6b_every_sim_event_type_is_consumed_by_the_ui_or_pinned() -> void:
	var scan := SimBoundaryTest.new()
	var named := {}  # key -> first "file:line"
	var files: Array[String] = []
	for dir in ["res://scenes", "res://ui"]:
		files.append_array(scan._gd_files(dir))
	var re := RegEx.create_from_string("\\bSimEvent\\.Type\\.([A-Z_0-9]+)\\b")
	for f in files:
		for entry: Array in scan._code_lines(FileAccess.get_file_as_string(f)):
			for m in re.search_all(entry[1]):
				if not named.has(m.get_string(1)):
					named[m.get_string(1)] = "%s:%d" % [f, entry[0]]
	scan.free()
	var keys: Array = SimEvent.Type.keys()
	assert_int(keys.size()).is_greater(20)
	var unconsumed: Array[String] = []
	var wrongly_pinned: Array[String] = []
	for key: String in keys:
		if not named.has(key) and not UNCONSUMED_OK.has(key):
			unconsumed.append(key)
		if named.has(key) and UNCONSUMED_OK.has(key):
			wrongly_pinned.append("%s (%s)" % [key, named[key]])
	for key in UNCONSUMED_OK:
		assert_bool(keys.has(key)).override_failure_message(
			"UNCONSUMED_OK names no SimEvent.Type: " + key).is_true()
	assert_array(unconsumed).override_failure_message(
		"SimEvent.Type never named in scenes/ or ui/ (consume it or pin it in UNCONSUMED_OK): "
		+ ", ".join(unconsumed)).is_empty()
	assert_array(wrongly_pinned).override_failure_message(
		"in UNCONSUMED_OK but consumed (drop it from the list): " + ", ".join(wrongly_pinned)
	).is_empty()


func test_g6c_no_process_in_ui_except_the_pinned_decor() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var files: Array[String] = scan._gd_files("res://ui")
	for f in files:
		if PROCESS_OK.has(f):
			continue
		hits.append_array(scan._find(f, scan._code_lines(FileAccess.get_file_as_string(f)),
			G6_PROCESS))
	var pinned := scan._find("sanity_bar.gd", scan._code_lines(
		FileAccess.get_file_as_string(PROCESS_OK[0])), G6_PROCESS)
	var probes := scan._find("probe.gd", scan._code_lines(
		"func _process(delta: float) -> void:\nfunc _physics_process(d) -> void:"), G6_PROCESS)
	scan.free()
	assert_int(files.size()).is_greater(8)
	assert_int(pinned.size()).override_failure_message(
		"PROCESS_OK entry has no _process: stale pin").is_equal(1)
	assert_int(probes.size()).is_equal(2)
	assert_array(hits).override_failure_message(
		"_process in ui/ (panels change on events; pin decor in PROCESS_OK): "
		+ ", ".join(hits)).is_empty()


func test_g6d_game_refreshes_no_panel_except_the_hud_in_ready() -> void:
	var scan := SimBoundaryTest.new()
	var text := FileAccess.get_file_as_string("res://scenes/game.gd")
	var code := scan._code_lines(text)
	var hits := scan._find("game.gd", code, G6_REFRESH)
	# The one allowed call lives between `func _ready(` and the next top-level `func`.
	var ready_from := 0
	var ready_to := 0
	for entry: Array in code:
		var line: String = entry[1]
		if ready_from == 0 and line.begins_with("func _ready("):
			ready_from = entry[0]
		elif ready_from != 0 and ready_to == 0 and line.begins_with("func "):
			ready_to = entry[0]
	var outside: Array[String] = []
	var inside := 0
	for h in hits:
		var n := int(h.get_slice(":", 1))
		if n > ready_from and n < ready_to and h.ends_with("hud.refresh()"):
			inside += 1
		else:
			outside.append(h)
	var probe := scan._find("probe.gd", scan._code_lines("tower_panel.refresh()"), G6_REFRESH)
	var near := scan._find("near.gd", scan._code_lines("hud.refresh_readouts()"), G6_REFRESH)
	scan.free()
	assert_int(ready_from).is_greater(0)
	assert_int(ready_to).is_greater(ready_from)
	assert_int(probe.size()).is_equal(1)
	assert_array(near).is_empty()
	assert_int(inside).override_failure_message("hud.refresh() in _ready").is_equal(1)
	assert_array(outside).override_failure_message(
		"panel refresh() in game.gd outside _ready (events drive the panels): "
		+ ", ".join(outside)).is_empty()


## `file:line: match` for `pattern` over the code lines of `text` (comments and strings
## blanked) with each statement joined into one line: a line ending in `\` or with an
## unclosed ( [ { takes the next one; the match is reported at the statement's first line.
func _find_joined(scan: SimBoundaryTest, file: String, text: String,
		pattern: String) -> Array[String]:
	return scan._find(file, _statements(scan, text), pattern)


## The statements of `text` as [first line, joined code] (see _find_joined).
func _statements(scan: SimBoundaryTest, text: String) -> Array:
	var joined := []
	var buf := ""
	var first := 0
	var depth := 0
	for entry: Array in scan._code_lines(text):
		var code: String = entry[1]
		if buf.is_empty():
			first = entry[0]
		var cont := code.strip_edges(false, true).ends_with("\\")
		if cont:
			code = code.strip_edges(false, true).trim_suffix("\\")
		buf += " " + code.strip_edges()
		for ch in code:
			if ch in "([{":
				depth += 1
			elif ch in ")]}":
				depth = maxi(0, depth - 1)
		if not cont and depth == 0:
			joined.append([first, buf])
			buf = ""
	if not buf.is_empty():
		joined.append([first, buf])
	return joined


# --- G4 (LT-80, B5): systems are internal, one writer per state field ----------------------

const G4_SYSTEMS_DIR := "res://sim/core/systems/"
## LT-106 T5: enemy trait files see the sim only through TraitHost; G4a covers them too.
const G4_TRAITS_DIR := "res://sim/core/traits/"
const G4_CONTEXT := "res://sim/core/systems/sim_context.gd"
const G4_FACADE := "res://sim/core/simulation.gd"
const G4_STATE := "res://sim/core/sim_state.gd"
const G4_NEW_DIRS := ["res://sim", "res://scenes", "res://ui", "res://tools"]
const G4A_SIMULATION := "\\bSimulation\\b"
const G4A_PRIVATE := "\\b(?!self\\b)\\w+\\._\\w+"
const G4A_RNG := "\\bRandomNumberGenerator\\.new\\("
## Spec gap: §3.4 says SimContext is the only SimRng.new, §4 bans it under systems/ (where
## sim_context.gd lives). Pinned as the §3.4 intent: allowed in sim_context.gd only, like SimEvent.
const G4A_SIM_RNG := "\\bSimRng\\.new\\("
const G4A_EVENT := "\\bSimEvent\\.new\\("
## A state head: `state` / `_state` (bare member, also `self.`), `ctx.state` / `sim.state` behind
## any chain. The field is the first `.name` after it.
const G4B_HEAD := "(?<![\\w.])(?:self\\.)?(?:(?:\\w+\\.)*_?(?:sim|ctx)\\.)?_?state"
## Writer files per SimState field, relative to res://sim/ (LT-80 §4, owner decision Q4:
## every field). B6-B8 edit only this table.
const G4B_OWNERS := {
	"lighthouse_level": ["core/systems/light_system.gd"],
	"beam_dx": ["core/systems/light_system.gd"],
	"beam_dy": ["core/systems/light_system.gd"],
	"prev_beam_dx": ["core/systems/light_system.gd"],
	"prev_beam_dy": ["core/systems/light_system.gd"],
	"beam_sign": ["core/systems/light_system.gd"],
	"flare_ticks_left": ["core/systems/light_system.gd"],
	"flare_cooldown_ticks": ["core/systems/light_system.gd"],
	"oil": ["core/systems/light_system.gd"],
	"sanity": ["core/systems/sanity_system.gd"],
	"sanity_cap": ["core/systems/sanity_system.gd"],
	"sanity_state": ["core/systems/sanity_system.gd"],
	"gold": ["core/systems/economy_system.gd"],
	"command_log": ["core/systems/sim_context.gd"],
	"phase": ["core/wave_director.gd"],
	"wave_index": ["core/wave_director.gd"],
	"waves_total": ["core/wave_director.gd"],
	"build_ticks_left": ["core/wave_director.gd"],
	"night_luck": ["core/simulation.gd", "core/wave_director.gd"],
	"tick": ["core/simulation.gd"],
	"outcome": ["core/simulation.gd"],
	"lighthouse_hp": ["core/simulation.gd", "core/systems/spawn_system.gd"],
	"map": ["core/simulation.gd"],
	"enemies": ["core/systems/spawn_system.gd"],
	"next_id": ["core/systems/sim_context.gd"],
	"relics": ["core/systems/economy_system.gd"],
	"relic_tokens": ["core/systems/economy_system.gd"],
	"next_token_id": ["core/systems/economy_system.gd"],
	"blasts": ["core/systems/combat_system.gd"],
	"next_blast_id": ["core/systems/combat_system.gd"],
	"allies": ["core/systems/ally_system.gd"],
	"towers": ["core/simulation.gd", "core/systems/crew_system.gd"],  # LT-32: posts
	"tower_at": ["core/simulation.gd", "core/systems/crew_system.gd"],
	"crew": ["core/systems/crew_system.gd"],
	"barricades": ["core/systems/barricade_system.gd"],  # LT-176
	"barricade_at": ["core/systems/barricade_system.gd"],
	"route_now": ["core/systems/route_system.gd"],  # LT-109
	"route_next": ["core/systems/route_system.gd"],
	"flood_cells": ["core/systems/flood_system.gd"],  # LT-179
	"flood_bands": ["core/systems/flood_system.gd"],
	"flood_phase": ["core/systems/flood_system.gd"],
	"flood_phase_tick": ["core/systems/flood_system.gd"],
	"flood_phase_ticks": ["core/systems/flood_system.gd"],
	"rift_sites": ["core/systems/rift_system.gd"],  # LT-192
	"rift_lit": ["core/systems/rift_system.gd"],
	"rift_counts": ["core/systems/rift_system.gd"],
	"rift_phase": ["core/systems/rift_system.gd"],
	"rift_phase_tick": ["core/systems/rift_system.gd"],
	"rift_phase_ticks": ["core/systems/rift_system.gd"],
	"rooms": ["core/systems/room_system.gd"],  # LT-220
	"rooms_today": ["core/systems/room_system.gd"],  # LT-223
}


## G4a hits of one systems file, `file:line: match`.
func _g4a_hits(scan: SimBoundaryTest, file: String, text: String) -> Array[String]:
	var code := scan._code_lines(text)
	var out: Array[String] = []
	for p: String in [G4A_SIMULATION, G4A_PRIVATE, G4A_RNG]:
		out.append_array(scan._find(file, code, p))
	if file != G4_CONTEXT:
		out.append_array(scan._find(file, code, G4A_EVENT))
		out.append_array(scan._find(file, code, G4A_SIM_RNG))
	return out


## `\b(A|B|...)\.new\(` for the classes declared in the systems dir.
func _g4_new_pattern(scan: SimBoundaryTest) -> String:
	var names: Array[String] = []
	var re := RegEx.create_from_string("(?m)^class_name\\s+(\\w+)")
	for f in scan._gd_files(G4_SYSTEMS_DIR):
		var m := re.search(FileAccess.get_file_as_string(f))
		if m != null:
			names.append(m.get_string(1))
	return "\\b(?:%s)\\.new\\(" % "|".join(names)


func test_g4a_systems_are_internal() -> void:
	var scan := SimBoundaryTest.new()
	var files := scan._gd_files(G4_SYSTEMS_DIR)
	var trait_files := scan._gd_files(G4_TRAITS_DIR)
	files.append_array(trait_files)
	var hits: Array[String] = []
	for f in files:
		hits.append_array(_g4a_hits(scan, f, FileAccess.get_file_as_string(f)))
	# near misses: each form is caught, its look-alike is not
	var must_hit := [
		"var s: Simulation", "x = Simulation.new(c, 1)", "_ctx._rng.randf()", "sim._emit(1)",
		"r = SimRng.new(3)", "r = RandomNumberGenerator.new()", "e = SimEvent.new(t, 1, 2, {})"]
	var must_miss := [
		"self._x = 1\nself._f()", "var _ctx: SimContext", "_ctx.emit(t, 1, {})",
		"# Simulation._x\nvar a := 1", "var s := \"Simulation SimEvent.new( a._b\"",
		"var r := _ctx.rng(SimRng.Stream.A)", "var x := SimulationX", "func _f() -> void:"]
	var missed: Array[String] = []
	for s: String in must_hit:
		if _g4a_hits(scan, "probe.gd", s).is_empty():
			missed.append(s)
	var false_hits: Array[String] = []
	for s: String in must_miss:
		false_hits.append_array(_g4a_hits(scan, "probe.gd", s))
	var home := _g4a_hits(scan, G4_CONTEXT, "e = SimEvent.new(t, 1, 2, {})\nr = SimRng.new(3)")
	var home_rng := _g4a_hits(scan, G4_CONTEXT, "r = RandomNumberGenerator.new()")
	# G4a also bans every new() of a system class outside simulation.gd
	var pattern := _g4_new_pattern(scan)
	var new_hits: Array[String] = []
	var scanned := 0
	for dir: String in G4_NEW_DIRS:
		for f in scan._gd_files(dir):
			scanned += 1
			if f != G4_FACADE:
				new_hits.append_array(scan._find(f, scan._code_lines(
					FileAccess.get_file_as_string(f)), pattern))
	var facade_hits := scan._find(G4_FACADE, scan._code_lines(
		FileAccess.get_file_as_string(G4_FACADE)), pattern)
	var new_probe := scan._find("p.gd", scan._code_lines("a = LightSystem.new(c, e)"), pattern)
	var new_near := scan._find("p.gd", scan._code_lines(
		"a = Light.new()\nb = HallucinationSystem.new()\nvar s: LightSystem"), pattern)
	scan.free()
	assert_int(files.size()).is_greater_equal(4)
	assert_int(trait_files.size()).is_greater_equal(4)
	assert_int(scanned).is_greater(40)
	assert_array(missed).override_failure_message("G4a misses: " + ", ".join(missed)).is_empty()
	assert_array(false_hits).override_failure_message("G4a near-miss hit: " + ", ".join(false_hits)) \
		.is_empty()
	assert_array(home).is_empty()  # sim_context.gd is the one place SimEvent.new / SimRng.new live
	assert_int(home_rng.size()).is_equal(1)  # but not even there a raw RandomNumberGenerator
	assert_array(facade_hits).is_not_empty()  # the facade really builds the systems
	assert_int(new_probe.size()).is_equal(1)
	assert_array(new_near).is_empty()  # other classes, and a system outside systems/
	for n in ["SimContext", "LightSystem", "SanitySystem", "EconomySystem", "CombatSystem",
			"AllySystem", "SpawnSystem"]:
		assert_bool(pattern.contains(n)).override_failure_message(n + " not in " + pattern).is_true()
	assert_array(hits).override_failure_message(
		"systems must be internal (no Simulation, no foreign _private, no own RNG, SimEvent.new "
		+ "only in sim_context.gd): " + ", ".join(hits)).is_empty()
	assert_array(new_hits).override_failure_message(
		"a system or SimContext is built outside simulation.gd: " + ", ".join(new_hits)).is_empty()


## The `var` names of sim_state.gd's class body, in file order.
func _g4b_fields(scan: SimBoundaryTest, text: String) -> Array[String]:
	var out: Array[String] = []
	var re := RegEx.create_from_string("^var\\s+(\\w+)")
	for entry: Array in scan._code_lines(text):
		var m := re.search(entry[1])
		if m != null:
			out.append(m.get_string(1))
	return out


## Field -> true for every SimState field the text writes: through the state heads and, per
## func, through names bound to the state (`var s := sim.state`, `s: SimState`). Entity writes
## (`t.lit`, `e.hp`) have no state head and are out of scope.
func _g4b_written(scan: SimBoundaryTest, text: String) -> Dictionary:
	var code := scan._code_lines(text)
	var mut := scan._mutators()
	var bind := RegEx.create_from_string(
		"\\bvar\\s+(\\w+)\\s*(?::\\s*SimState\\s*=|:=|=)\\s*(?:self\\.)?(?:\\w+\\.)*_?state\\s*$")
	var typed := RegEx.create_from_string("(\\w+)\\s*:\\s*SimState\\b")
	var state_field := RegEx.create_from_string(
		"^(?:self\\.)?(?:(?:\\w+\\.)*_?(?:sim|ctx)\\.)?_?state\\.(\\w+)")
	var alias_field := RegEx.create_from_string("^(?:self\\.)?\\w+\\.(\\w+)")
	var out := {}
	for s: Dictionary in scan._scopes(code):
		var heads: Array[String] = [G4B_HEAD]
		if s.kind == "func":
			var names: Array[String] = []
			for entry: Array in s.lines:
				var b := bind.search(entry[1])
				if b != null:
					names.append(b.get_string(1))
			for t in typed.search_all(s.lines[0][1]):
				names.append(t.get_string(1))
			if not names.is_empty():
				heads.append("(?<![\\w.])(?:self\\.)?(?:%s)" % "|".join(names))
		for h: String in heads:
			var field_re := state_field if h == G4B_HEAD else alias_field
			for p: String in scan._write_patterns(h, mut):
				var re := RegEx.create_from_string(p)
				for entry: Array in s.lines:
					for m in re.search_all(entry[1]):
						var f := field_re.search(m.get_string())
						if f != null:
							out[f.get_string(1)] = true
	return out


## field -> sorted writer files (relative to res://sim/) over every .gd under res://sim.
func _g4b_writers(scan: SimBoundaryTest) -> Dictionary:
	var writers := {}
	for f in scan._gd_files("res://sim"):
		var rel := f.trim_prefix("res://sim/")
		for field: String in _g4b_written(scan, FileAccess.get_file_as_string(f)):
			if not writers.has(field):
				writers[field] = []
			writers[field].append(rel)
	for field: String in writers:
		writers[field].sort()
	return writers


func test_g4b_one_writer_file_per_state_field() -> void:
	var scan := SimBoundaryTest.new()
	var fields := _g4b_fields(scan, FileAccess.get_file_as_string(G4_STATE))
	var writers := _g4b_writers(scan)
	var wrong: Array[String] = []
	for field in fields:
		var want: Array = G4B_OWNERS.get(field, [])
		var got: Array = writers.get(field, [])
		if want != got:
			wrong.append("%s: written by %s, pinned %s" % [field, got, want])
	var unknown: Array[String] = []
	for field: String in writers:
		if not fields.has(field):
			unknown.append(field)  # a write the scan took for a state field but SimState lacks
	var stale: Array[String] = []
	for field: String in G4B_OWNERS:
		if not fields.has(field):
			stale.append(field)
	scan.free()
	assert_array(fields).contains(["tick", "gold", "command_log", "sanity", "oil", "phase"])
	assert_int(fields.size()).is_equal(G4B_OWNERS.size())
	assert_array(stale).override_failure_message("pinned but not in SimState: %s" % [stale]).is_empty()
	assert_array(unknown).override_failure_message("written, not a SimState field: %s" % [unknown]) \
		.is_empty()
	assert_array(wrong).override_failure_message(
		"state field writers differ from G4B_OWNERS:\n" + "\n".join(wrong)).is_empty()


func test_g4b_scan_hits_each_write_form() -> void:
	var scan := SimBoundaryTest.new()
	var cases := {
		"_state.gold += 1": "gold",
		"self._state.oil = 3": "oil",
		"_ctx.state.command_log.append(e)": "command_log",
		"ctx.state.sanity = clampf(a, 0.0, b)": "sanity",
		"sim.state.phase = P.BUILD": "phase",
		"state.tower_at[c] = 1": "tower_at",
		"_state.relics[\"x\"] += 1": "relics",
		"func f() -> void:\n\tvar s := sim.state\n\ts.night_luck = 1.0": "night_luck",
		"func f() -> void:\n\tvar s: SimState = sim.state\n\ts.towers.append(t)": "towers",
		"func f(st: SimState) -> void:\n\tst.build_ticks_left -= 1": "build_ticks_left",
		"func f() -> void:\n\tvar s := sim.state\n\ts.enemies.clear()": "enemies",
	}
	var missed: Array[String] = []
	for text: String in cases:
		if not _g4b_written(scan, text).has(cases[text]):
			missed.append(text)
	scan.free()
	assert_array(missed).override_failure_message("G4b misses: %s" % [missed]).is_empty()


func test_g4b_scan_skips_near_misses() -> void:
	var scan := SimBoundaryTest.new()
	var near := [
		"var g := _state.gold\nif _state.gold == 3:\n\tpass",
		"label.text = str(_state.gold)\nx = _state.sanity",
		"if _state.oil >= cap and _state.gold <= 2:\n\tpass",
		"_state.gold.to_string()\n_state.towers.size()\n_state.towers.back()",
		# entity writes are out of scope
		"func f(t: SimTower) -> void:\n\tt.lit = true",
		"func f() -> void:\n\tfor e in _state.enemies:\n\t\te.speed_mult = 0.5",
		# an alias of another function does not leak into this one
		"func a() -> void:\n\tvar s := sim.state\n\tvar g := s.gold\nfunc b(s) -> void:\n\ts.phase = 1",
		# the same name bound to something else is not an alias
		"func f() -> void:\n\tvar s := other.thing\n\ts.gold = 1",
		"func f() -> void:\n\tvar s := sim.state.towers\n\ts.size()\nvar _mystate := 1\n_mystate.gold = 1",
		"mystate.gold = 1\nother_state.sanity = 1\nx.state.gold = 1",
		"# _state.gold = 1\nvar s := \"_state.gold = 1\"",
	]
	var false_hits: Array[String] = []
	for text: String in near:
		var got := _g4b_written(scan, text)
		if not got.is_empty():
			false_hits.append("%s -> %s" % [text.replace("\n", " | "), got.keys()])
	scan.free()
	assert_array(false_hits).override_failure_message(
		"G4b near-miss hit:\n" + "\n".join(false_hits)).is_empty()


## wave_director.gd writes through `var s := sim.state` aliases in several funcs (owner
## decision): the scan must resolve them, and only the four wave fields plus night_luck.
func test_g4b_resolves_the_wave_director_aliases() -> void:
	var scan := SimBoundaryTest.new()
	var text := FileAccess.get_file_as_string("res://sim/core/wave_director.gd")
	var written := _g4b_written(scan, text)
	scan.free()
	assert_array(written.keys()).contains(["phase", "wave_index", "build_ticks_left",
		"waves_total", "night_luck"])
	assert_bool(text.contains("var s := sim.state")).is_true()  # the alias form is still in use


## LT-81 (B6): the stash and the tokens belong to EconomySystem alone.
const G4B_ECONOMY_WRITES := {
	"relics": "_state.relics[kind] += 1",
	"relic_tokens": "_state.relic_tokens.append(tok)",
	"next_token_id": "_state.next_token_id += 1",
}


func test_g4b_economy_stash_and_token_fields_have_economy_system_as_the_only_writer() -> void:
	var scan := SimBoundaryTest.new()
	var writers := _g4b_writers(scan)
	scan.free()
	for field: String in G4B_ECONOMY_WRITES:
		assert_array(writers.get(field, [])).override_failure_message(field) \
			.is_equal(["core/systems/economy_system.gd"])
		assert_array(G4B_OWNERS[field]).is_equal(["core/systems/economy_system.gd"])


## A write from a file that is not the owner lands in the writer list, so the guard's
## comparison with G4B_OWNERS fails for that field (and only for it).
func test_g4b_a_planted_write_to_an_economy_field_makes_the_guard_fail() -> void:
	var scan := SimBoundaryTest.new()
	var writers := _g4b_writers(scan)
	for field: String in G4B_ECONOMY_WRITES:
		var planted := "func f() -> void:\n\t%s\n" % G4B_ECONOMY_WRITES[field]
		var hit := _g4b_written(scan, planted)
		assert_bool(hit.has(field)).override_failure_message("scan misses %s" % field).is_true()
		var with_plant: Array = writers.get(field, []).duplicate()
		with_plant.append("core/simulation.gd")
		with_plant.sort()
		assert_array(with_plant).override_failure_message(field).is_not_equal(G4B_OWNERS[field])
	scan.free()


## LT-82 (B7): the charges and the allied units belong to Combat and Ally; the shared entity
## id counter has one writer, SimContext.next_id (LT-83).
const G4B_COMBAT_ALLY_WRITES := {
	"blasts": "_state.blasts.append(b)",
	"next_blast_id": "_state.next_blast_id += 1",
	"allies": "_state.allies.append(a)",
	"next_id": "state.next_id += 1",
}
const G4B_COMBAT_ALLY_OWNERS := {
	"blasts": ["core/systems/combat_system.gd"],
	"next_blast_id": ["core/systems/combat_system.gd"],
	"allies": ["core/systems/ally_system.gd"],
	"next_id": ["core/systems/sim_context.gd"],
}


func test_g4b_blasts_and_allies_have_combat_and_ally_system_as_the_only_writers() -> void:
	var scan := SimBoundaryTest.new()
	var writers := _g4b_writers(scan)
	scan.free()
	for field: String in G4B_COMBAT_ALLY_OWNERS:
		assert_array(writers.get(field, [])).override_failure_message(field) \
			.is_equal(G4B_COMBAT_ALLY_OWNERS[field])
		assert_array(G4B_OWNERS[field]).override_failure_message(field + " pinned row") \
			.is_equal(G4B_COMBAT_ALLY_OWNERS[field])


## A write from a file that is not an owner lands in the writer list, so the guard's
## comparison with G4B_OWNERS fails for that field (and only for it).
func test_g4b_a_planted_write_to_a_combat_or_ally_field_makes_the_guard_fail() -> void:
	var scan := SimBoundaryTest.new()
	var writers := _g4b_writers(scan)
	for field: String in G4B_COMBAT_ALLY_WRITES:
		var planted := "func f() -> void:\n\t%s\n" % G4B_COMBAT_ALLY_WRITES[field]
		var hit := _g4b_written(scan, planted)
		assert_bool(hit.has(field)).override_failure_message("scan misses %s" % field).is_true()
		var with_plant: Array = writers.get(field, []).duplicate()
		with_plant.append("core/wave_director.gd")  # an owner of neither
		with_plant.sort()
		assert_array(with_plant).override_failure_message(field).is_not_equal(G4B_OWNERS[field])
	scan.free()


## LT-83 (B8): next_id has one writer file (SimContext), lighthouse_hp two (facade, SpawnSystem),
## enemies one (SpawnSystem). A write from any other file lands in the writer list and so
## differs from the pinned row.
const G4B_SPAWN_ROWS := {
	"next_id": ["core/systems/sim_context.gd"],
	"lighthouse_hp": ["core/simulation.gd", "core/systems/spawn_system.gd"],
	"enemies": ["core/systems/spawn_system.gd"],
}


func test_g4b_next_id_enemies_and_lighthouse_hp_have_the_pinned_writers() -> void:
	var scan := SimBoundaryTest.new()
	var writers := _g4b_writers(scan)
	scan.free()
	for field: String in G4B_SPAWN_ROWS:
		assert_array(writers.get(field, [])).override_failure_message(field) \
			.is_equal(G4B_SPAWN_ROWS[field])
		assert_array(G4B_OWNERS[field]).override_failure_message(field + " pinned row") \
			.is_equal(G4B_SPAWN_ROWS[field])


## [planted text, field, file the plant is in]: a second next_id writer in the ally system or
## the facade, and a third lighthouse_hp writer, make the guard's comparison fail.
func test_g4b_a_planted_next_id_or_lighthouse_hp_write_makes_the_guard_fail() -> void:
	var scan := SimBoundaryTest.new()
	var writers := _g4b_writers(scan)
	var plants := [
		["_state.next_id += 1", "next_id", "core/systems/ally_system.gd"],
		["_ctx.state.next_id = 5", "next_id", "core/systems/ally_system.gd"],
		["state.next_id += 1", "next_id", "core/simulation.gd"],
		["_state.lighthouse_hp -= 1", "lighthouse_hp", "core/systems/combat_system.gd"],
		["_ctx.state.lighthouse_hp = 0", "lighthouse_hp", "core/systems/economy_system.gd"],
		["state.lighthouse_hp = 0", "lighthouse_hp", "core/wave_director.gd"],
	]
	for p: Array in plants:
		var hit := _g4b_written(scan, "func f() -> void:\n\t%s\n" % p[0])
		assert_bool(hit.has(p[1])).override_failure_message("scan misses %s" % p[0]).is_true()
		var with_plant: Array = writers.get(p[1], []).duplicate()
		if not with_plant.has(p[2]):
			with_plant.append(p[2])
		with_plant.sort()
		assert_array(with_plant).override_failure_message(p[0] + " in " + p[2]) \
			.is_not_equal(G4B_OWNERS[p[1]])
	# the owners themselves stay accepted: a plant in an owner file changes nothing
	for owner: String in G4B_OWNERS["lighthouse_hp"]:
		var same: Array = writers["lighthouse_hp"].duplicate()
		if not same.has(owner):
			same.append(owner)
		same.sort()
		assert_array(same).is_equal(G4B_OWNERS["lighthouse_hp"])
	scan.free()


# --- G12 (LT-105 D8, G4b-style): the tower modifier channel is written only by SimTower ------

const G12_DIRS := ["res://sim", "res://ui", "res://scenes", "res://tools"]
const G12_HOME := "res://sim/core/sim_tower.gd"
const G12_WRITE_OP := "\\s*[-+*/%|&^]?=(?!=)"
## Four channel names no engine class has: any write to them, through any receiver or bare.
const G12_FIELDS := "\\b(power_mult|interval_mult|miss_add|ignore_miss)" + G12_WRITE_OP
## `disabled` is also Button.disabled: under res://sim every write counts; elsewhere only
## a write through a tower (a SimTower alias of the file, or a tower lookup chain).
const G12_DISABLED := "\\bdisabled" + G12_WRITE_OP
## LT-85: TowerRecord copies `disabled` into its own field (a read-only snapshot for
## presentation, never a SimTower). Only that one statement is exempt in that file: any other
## `disabled` write there (`t.disabled = false` in from_tower) still fires, and the four
## channel names stay banned there too.
const G12_DISABLED_COPY := "res://sim/view/tower_record.gd"
const G12_DISABLED_COPY_STMT := "^\\s*r\\.disabled\\s*=\\s*t\\.disabled\\s*$"
const G12_TOWER_CHAIN := "(?:\\b(?:tower_by_id|tower_at_cell)\\([^()]*\\)|\\btowers\\[[^\\]]*\\])" \
	+ "\\.disabled" + G12_WRITE_OP
## Names that hold a SimTower: typed `: SimTower`, `var x := ...tower_by_id(..)` /
## `tower_at_cell(..)`, `for x in ...towers`.
const G12_ALIAS := "\\b(\\w+)\\s*:\\s*SimTower\\b" \
	+ "|\\bvar\\s+(\\w+)\\s*:?=\\s*[\\w.]*\\b(?:tower_by_id|tower_at_cell)\\(" \
	+ "|\\bfor\\s+(\\w+)\\s+in\\s+[\\w.]*\\btowers\\b"
## The files that call add_modifiers (the only write path), relative to res://, sorted.
## LT-106: enemy traits write through TraitHost.modify_tower. LT-32 adds its writer here.
const G12_WRITERS := ["sim/core/systems/light_system.gd", "sim/core/traits/trait_host.gd"]


## `file:line: match` for every channel write in `text` of `file` (the home is not exempt
## here; the caller skips it).
func _g12_hits(scan: SimBoundaryTest, file: String, text: String) -> Array[String]:
	var hits := _find_joined(scan, file, text, G12_FIELDS)
	if file.begins_with("res://sim/"):
		if file != G12_DISABLED_COPY:
			hits.append_array(_find_joined(scan, file, text, G12_DISABLED))
		else:
			var copy_re := RegEx.create_from_string(G12_DISABLED_COPY_STMT)
			var rest := _statements(scan, text).filter(
				func(st: Array) -> bool: return copy_re.search(st[1]) == null)
			hits.append_array(scan._find(file, rest, G12_DISABLED))
		return hits
	hits.append_array(_find_joined(scan, file, text, G12_TOWER_CHAIN))
	var alias_re := RegEx.create_from_string(G12_ALIAS)
	var aliases: Array[String] = []
	for st: Array in _statements(scan, text):
		for m in alias_re.search_all(st[1]):
			for g in range(1, 4):
				var n := m.get_string(g)
				if not n.is_empty() and not aliases.has(n):
					aliases.append(n)
	if not aliases.is_empty():
		hits.append_array(_find_joined(scan, file, text,
			"\\b(?:" + "|".join(aliases) + ")\\.disabled" + G12_WRITE_OP))
	return hits


func test_g12_tower_channel_fields_are_written_only_in_sim_tower() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var home_hits: Array[String] = []
	var callers: Array[String] = []
	var call_re := "(?<!func )\\badd_modifiers\\("
	for dir: String in G12_DIRS:
		for f in scan._gd_files(dir):
			var text := FileAccess.get_file_as_string(f)
			if not scan._find(f, scan._code_lines(text), call_re).is_empty():
				callers.append(f.trim_prefix("res://"))
			if f == G12_HOME:
				home_hits = _g12_hits(scan, f, text)
				continue
			hits.append_array(_g12_hits(scan, f, text))
	scan.free()
	# The scan sees the home's own writes (reset_modifiers, add_modifiers): it is not blind.
	assert_int(home_hits.size()).is_greater_equal(10)
	assert_array(hits).override_failure_message(
		"tower channel written outside SimTower: " + ", ".join(hits)).is_empty()
	callers.sort()
	assert_array(callers).override_failure_message("add_modifiers callers %s" % [callers]) \
		.is_equal(G12_WRITERS)


func test_g12_catches_planted_writes_and_passes_reads_and_buttons() -> void:
	var scan := SimBoundaryTest.new()
	var planted := {
		"res://ui/probe.gd": [
			"var t := game.sim.tower_by_id(id)\nt.power_mult = 2.0",
			"t.interval_mult *= 0.5",
			"tower.miss_add += 0.1",
			"x.ignore_miss = true",
			"game.sim.tower_by_id(id).disabled = true",
			"game.sim.state.towers[0].disabled = true",
			"var t := game.sim.tower_by_id(id)\nt.disabled = true",
			"func f(tw: SimTower) -> void:\n\ttw.disabled = true",
			"for t in game.sim.state.towers:\n\tt.disabled = true",
			"var t := game.sim.tower_by_id(id)\nt.power_mult \\\n\t= 2.0",
		],
		"res://sim/core/systems/probe.gd": [
			"t.disabled = true",
			"func f() -> void:\n\tfor t in _state.towers:\n\t\tt.disabled = t.disabled or x",
			"t.power_mult *= 1.2",
		],
		"res://scenes/probe.gd": [
			"var t: SimTower = sim.tower_by_id(id)\nt.disabled = true",
		],
	}
	var missed: Array[String] = []
	for file: String in planted:
		for text: String in planted[file]:
			if _g12_hits(scan, file, text).is_empty():
				missed.append("%s: %s" % [file, text.replace("\n", " | ")])
	var reads := [
		"var pm := t.power_mult\nif t.interval_mult != 1.0 and t.miss_add == 0.0:\n\tpass",
		"x = t.disabled == false\nif not t.ignore_miss:\n\tpass",
		"sell_button.disabled = r != OK\nb.disabled = true\nupgrade_button.disabled = x",
		"var power_mult := 1.0\nvar fx := {\"power_mult\": 1.0}",
		"# t.power_mult = 2.0\nvar s := \"t.disabled = true\"",
		"t.add_modifiers(1.0, 1.0, 0.0, false, true)",
	]
	var false_hits: Array[String] = []
	for text: String in reads:
		var got := _g12_hits(scan, "res://ui/probe.gd", text)
		if not got.is_empty():
			false_hits.append("%s -> %s" % [text.replace("\n", " | "), got])
	scan.free()
	assert_array(missed).override_failure_message(
		"G12 did not fire on: " + ", ".join(missed)).is_empty()
	assert_array(false_hits).override_failure_message(
		"G12 fired on a read: " + ", ".join(false_hits)).is_empty()


## LT-85 S12: the record's `r.disabled = t.disabled` copy is the only exemption: any other
## `disabled` write in that file still fires, the copy fires in every other sim file, and the
## four channel names stay banned in the record's file.
func test_g12_exempts_only_the_record_copy_line_in_only_the_record_file() -> void:
	var scan := SimBoundaryTest.new()
	var rec := G12_DISABLED_COPY
	var fires := {
		"r.disabled = true in the record file": [rec, "r.disabled = true"],
		"t.disabled = false in the record file": [rec, "t.disabled = false"],
		"copy plus another write": [rec, "r.disabled = t.disabled\nr.disabled = false"],
		"copy with a mutation": [rec, "r.disabled = t.disabled or x"],
		"channel in the record file": [rec, "r.power_mult = t.power_mult"],
		"the copy in another sim file": ["res://sim/core/systems/probe.gd", "r.disabled = t.disabled"],
		"the copy in the view dir other file": ["res://sim/view/enemy_record.gd",
			"r.disabled = t.disabled"],
	}
	var missed: Array[String] = []
	for k: String in fires:
		if _g12_hits(scan, fires[k][0], fires[k][1]).is_empty():
			missed.append(k)
	var quiet := _g12_hits(scan, rec, "r.disabled = t.disabled")
	var real_file := _g12_hits(scan, rec, FileAccess.get_file_as_string(rec))
	scan.free()
	assert_array(missed).override_failure_message("G12 did not fire on: " + ", ".join(missed)) \
		.is_empty()
	assert_array(quiet).is_empty()
	assert_array(real_file).is_empty()


## LT-85 S12 (review N1): G16 also fires on the same names reached by name, and only on them.
func test_g16_catches_by_name_access_and_passes_near_misses() -> void:
	var scan := SimBoundaryTest.new()
	var planted := {
		"get": "x = sim.get(\"state\")",
		"get StringName": "x = sim.get(&\"state\")",
		"index": "x = sim[\"state\"]",
		"call": "x = sim.call(\"enemy_by_id\", 3)",
		"Callable": "var c := Callable(sim, \"tower_by_id\")",
		"get_indexed": "x = sim.get_indexed(\"state:gold\")",
		"member": "x = game.sanity_fx.state",
	}
	var missed: Array[String] = []
	for k: String in planted:
		if _g16_hits(scan, "ui/probe.gd", planted[k]).is_empty():
			missed.append(k)
	var allowed := {
		"plural key": "x = d.get(\"states\")",
		"other key": "x = d[\"status\"]",
		"allowed name": "x = sim.get(\"phase\")",
		"comment": "# sim.get(\"state\")",
		"shown_state": "x = sanity_fx.shown_state",
	}
	var false_hits: Array[String] = []
	for k: String in allowed:
		if not _g16_hits(scan, "ui/probe.gd", allowed[k]).is_empty():
			false_hits.append(k)
	scan.free()
	assert_array(missed).override_failure_message("G16 did not fire on: " + ", ".join(missed)) \
		.is_empty()
	assert_array(false_hits).override_failure_message(
		"G16 fired on an allowed form: " + ", ".join(false_hits)).is_empty()


# --- G14 (LT-106 T8): presentation reads enemy statuses only through SimEnemy.markers -------

const G14_DIRS := ["res://scenes", "res://ui"]
const G14_DENY := "\\.status\\b"


func test_g14_no_enemy_status_read_in_presentation() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	for dir: String in G14_DIRS:
		for f in scan._gd_files(dir):
			scanned += 1
			hits.append_array(scan._find(f, scan._code_lines(FileAccess.get_file_as_string(f)),
				G14_DENY))
	var planted := scan._find("ui/p.gd", scan._code_lines(
		"var b = e.status.get(\"bleed_ticks\", 0)\nif x.status.has(k):"), G14_DENY)
	var near := scan._find("ui/p.gd", scan._code_lines(
		"var m := e.markers()\nvar t := status_text\nvar u := e.status_line\n# e.status\n"), G14_DENY)
	scan.free()
	assert_int(scanned).is_greater(20)
	assert_int(planted.size()).is_equal(2)
	assert_array(near).is_empty()
	assert_array(hits).override_failure_message(
		"enemy status read in presentation (use SimEnemy.markers): " + ", ".join(hits)).is_empty()


# --- G16 (LT-85 §5.3): presentation reads the snapshot, never the sim's state or entities ---

## Under scenes/ and ui/ (code only: comments and strings blanked) nothing reaches SimState
## or a live sim entity: no `.state` member access (so no alias of `sim.state` either), no
## SimState type at all (enums live in SimEnums), no entity class, and none of the entity-returning or
## SimTower-taking queries. Presentation reads `game.snapshot` (records) and the `*_of(id)`
## queries. LT-147 (owner, LT-132: tools only via view/api): tools/ too; a tool holds a
## SimDriver and reads its snapshot(), and `simulation_for_tests(` (the driver's test door to
## the live sim) is denied here as well.
const G16_DIRS := ["res://scenes", "res://ui", "res://tools"]
const G16_DENY := "\\.state\\b" \
	+ "|\\bSimState\\b" \
	+ "|\\b(SimEnemy|SimAlly|SimTower|SimBlast|RelicToken)\\b" \
	+ "|\\b(enemy_by_id|enemy_position|ally_by_id|ally_position|allies_of|tower_by_id" \
	+ "|tower_at_cell|enemies_in_range|enemies_near|debug_is_fake)\\s*\\(" \
	+ "|\\b(upgrade_branches|upgrade_target|has_targeting|sell_refund)\\s*\\(" \
	+ "|\\bsimulation_for_tests\\s*\\("
## The same names reached by name (review N1): `get("state")`, `get(&"state")`,
## `x["state"]`, `call("enemy_by_id", id)`, `Callable(sim, "tower_by_id")`,
## `get_indexed("state:gold")`. Scanned with strings kept (comments blanked).
const G16_NAMES := "(?:state|enemy_by_id|enemy_position|ally_by_id|ally_position|allies_of" \
	+ "|tower_by_id|tower_at_cell|enemies_in_range|enemies_near|debug_is_fake|upgrade_branches" \
	+ "|upgrade_target|has_targeting|sell_refund)"
const G16_DENY_BY_NAME := "\\b(?:get|get_indexed|call|callv|call_deferred|Callable)\\s*\\(" \
	+ "[^()]*?&?[\"']" + G16_NAMES + "[\"':]" \
	+ "|\\[\\s*&?[\"']" + G16_NAMES + "[\"']\\s*\\]"


func _g16_hits(scan: SimBoundaryTest, file: String, text: String) -> Array[String]:
	var hits := scan._find(file, scan._code_lines(text), G16_DENY)
	hits.append_array(scan._find(file, scan._code_lines(text, true), G16_DENY_BY_NAME))
	return hits


func test_g16_presentation_reads_only_the_snapshot() -> void:
	var scan := SimBoundaryTest.new()
	var hits: Array[String] = []
	var scanned := 0
	for dir: String in G16_DIRS:
		for f in scan._gd_files(dir):
			scanned += 1
			hits.append_array(_g16_hits(scan, f, FileAccess.get_file_as_string(f)))
	scan.free()
	assert_int(scanned).is_greater(20)
	assert_array(hits).override_failure_message(
		"sim state or a live entity read in presentation (use game.snapshot): "
		+ ", ".join(hits)).is_empty()


## The guard fires on one planted probe per rule and not on the allowed near misses.
func test_g16_catches_planted_reads_and_passes_the_snapshot_forms() -> void:
	var scan := SimBoundaryTest.new()
	var planted := {
		"state member": "x = game.sim.state.gold",
		"state alias": "var s := game.sim.state",
		"SimState type": "func f(s: SimState) -> void:",
		"SimState enum": "if p == SimState.Phase.BUILD:",
		"entity class": "for e: SimEnemy in x:",
		"entity query": "var e = sim.enemy_by_id(3)",
		"SimTower query": "var g = sim.sell_refund(t)",
	}
	var missed: Array[String] = []
	for k: String in planted:
		if _g16_hits(scan, "ui/probe.gd", planted[k]).is_empty():
			missed.append(k)
	var allowed := {
		"enum": "if p == SimEnums.Phase.BUILD:",
		"sanity_state": "x = sanity_fx.sanity_state",
		"id query": "var g = sim.sell_refund_of(id)",
		"debug id query": "if sim.debug_is_fake_id(id):",
		"comment": "# game.sim.state.gold",
		"string": "x = \"SimTower\"",
	}
	var false_hits: Array[String] = []
	for k: String in allowed:
		if not _g16_hits(scan, "ui/probe.gd", allowed[k]).is_empty():
			false_hits.append(k)
	scan.free()
	assert_array(missed).override_failure_message(
		"G16 did not fire on: " + ", ".join(missed)).is_empty()
	assert_array(false_hits).override_failure_message(
		"G16 fired on an allowed form: " + ", ".join(false_hits)).is_empty()


## LT-147: a planted `simulation_for_tests(` under tools/ makes G16 fire; the snapshot form
## and a longer name do not, and tools/ is among the scanned dirs.
func test_g16_scans_tools_and_denies_simulation_for_tests() -> void:
	var scan := SimBoundaryTest.new()
	var planted := _g16_hits(scan, "res://tools/probe.gd", "var s := drv.simulation_for_tests()")
	var spaced := _g16_hits(scan, "res://tools/probe.gd", "var s := drv.simulation_for_tests ()")
	var near := _g16_hits(scan, "res://tools/probe.gd",
		"var s := drv.snapshot()\nvar t := my_simulation_for_tests_x()\n# drv.simulation_for_tests()")
	scan.free()
	assert_array(G16_DIRS).contains(["res://tools"])
	assert_int(planted.size()).is_equal(1)
	assert_int(spaced.size()).is_equal(1)
	assert_array(near).is_empty()


# --- G19 (LT-140): shipped content ids are data, not presentation code ---

## No relic, tower, enemy or room (LT-256) id of the shipped data files appears as a string
## literal in scenes/ or ui/ (comments stripped, strings kept): a look, colour, rarity or chime
## hangs on the data row, not on a name in code. The one pinned exception is "searchlight",
## which names a look and an area that happen to match a tower id.
const G19_DIRS := ["res://scenes", "res://ui"]
const G19_ALLOW := {
	"res://scenes/board/look_catalog.gd": ["searchlight"],
	"res://scenes/board/entity_layer.gd": ["searchlight"],
}


## Ids of the relics (economy.json), towers, enemies and rooms in the shipped data.
func _g19_ids() -> Array[String]:
	var ids: Array[String] = []
	for entry: Array in [["economy.json", "relics"], ["towers.json", "towers"],
			["enemies.json", "enemies"], ["rooms.json", "rooms"]]:
		var root: Variant = JSON.parse_string(FileAccess.get_file_as_string(
			"res://data/" + entry[0]))
		assert_bool(root is Dictionary and root.has(entry[1])).is_true()
		for id: String in root[entry[1]]:
			if not ids.has(id):
				ids.append(id)
	return ids


## `file:line: "id"` for every string literal in `text` that is exactly one of `ids`.
func _g19_hits(scan: SimBoundaryTest, file: String, text: String, ids: Array[String]
		) -> Array[String]:
	var re := RegEx.create_from_string("([\"'])(" + "|".join(ids) + ")\\1")
	var out: Array[String] = []
	for entry: Array in scan._code_lines(text, true):
		for m in re.search_all(entry[1]):
			out.append("%s:%d: %s" % [file, entry[0], m.get_string()])
	return out


func test_g19_no_shipped_content_id_literal_in_scenes_or_ui() -> void:
	var scan := SimBoundaryTest.new()
	var ids := _g19_ids()
	var hits: Array[String] = []
	var allowed_seen := {}
	var scanned := 0
	for dir: String in G19_DIRS:
		for f in scan._gd_files(dir):
			scanned += 1
			for h in _g19_hits(scan, f, FileAccess.get_file_as_string(f), ids):
				var lit := h.substr(h.find(": ", h.find(":") + 1) + 2).trim_prefix("\"") \
					.trim_prefix("'").trim_suffix("\"").trim_suffix("'")
				if G19_ALLOW.get(f, []).has(lit):
					allowed_seen[f] = true
				else:
					hits.append(h)
	scan.free()
	assert_int(scanned).is_greater(20)
	assert_array(ids).contains(["star_stone", "searchlight", "cultist"])
	# the allow-list is exact: each pinned file still holds its literal
	for f: String in G19_ALLOW:
		assert_bool(allowed_seen.has(f)).override_failure_message(
			"stale G19 allow row (no literal left): " + f).is_true()
	assert_array(hits).override_failure_message(
		"content id literal in presentation (read it from the data): " + ", ".join(hits)
	).is_empty()


func test_g19_catches_planted_id_literals_and_passes_near_misses() -> void:
	var scan := SimBoundaryTest.new()
	var ids := _g19_ids()
	var planted := _g19_hits(scan, "scenes/p.gd",
		"var a = \"star_stone\"\nif k == 'cultist':\nmatch t:\n\t\"rifleman\":", ids)
	var near := _g19_hits(scan, "scenes/p.gd",
		"# \"star_stone\"\nvar a := \"star_stone_glow\"\nvar b := \"my_cultist\"\n"
		+ "var c := star_stone\nvar d := \"\"\n", ids)
	scan.free()
	assert_int(planted.size()).is_equal(3)
	assert_array(near).is_empty()


## LT-256 §7: room ids are scanned too (the pin made `ui/` the place a "watch_gallery" literal
## would be tempting): the id list holds the shipped rooms and a planted room id is a hit.
func test_g19_scans_room_ids_and_catches_a_planted_one() -> void:
	var scan := SimBoundaryTest.new()
	var ids := _g19_ids()
	var planted := _g19_hits(scan, "ui/p.gd",
		"if id == \"watch_gallery\":\n\tvar k := 'sigil_room'\n", ids)
	var near := _g19_hits(scan, "ui/p.gd", "# \"watch_gallery\"\nvar a := \"watch_gallery_x\"\n", ids)
	scan.free()
	assert_array(ids).contains(["watch_gallery", "sigil_room", "keepers_quarters"])
	assert_int(planted.size()).is_equal(2)
	assert_array(near).is_empty()
