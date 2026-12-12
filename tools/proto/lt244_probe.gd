extends SceneTree
## LT-244/S1 PROTOTYPE (throwaway): boots the game, adds the town prototype mesh
## (lt244_town_proto.gd) to Board3D and saves screenshots for camera variants, printing the
## px per cell of each zoom-1 fit. Run (window, muted):
##   godot --path . --resolution 1920x1080 -s tools/proto/lt244_probe.gd -- --mute --out=<dir>

const Proto := preload("res://tools/proto/lt244_town_proto.gd")
const DEPTH := 4
const HEATH := 2

var _out := ""
var _lines: PackedStringArray = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	root.add_child(load("res://scenes/main.tscn").instantiate())
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var main := root.get_child(root.get_child_count() - 1)
	while main.get("game") == null or main.game.board_3d == null:
		await process_frame
	await _frames(240)
	var game: Game = main.game
	game.toggle_pause()
	var board := game.board
	var view := board.view
	var m: MapDef = game.snapshot.map
	var look := view.look
	var cells := Proto.plan(m, DEPTH, HEATH)
	var walkers: Array = []
	var g := m.grid
	for e in m.entries:
		var t := g.text_of(e)
		if t.x != 0:
			continue
		for x in [-3.6, -2.3, -1.1]:
			var c := g.centre(g.cell_of_text(0, t.y))
			walkers.append(Vector2(c.x + x, c.y + 0.08))
	var arrays := Proto.build(m, look, cells, walkers)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "TownProto"
	mi.mesh = am
	mi.material_override = mat
	game.board_3d.add_child(mi)
	_lines.append("town cells %d, triangles %d" % [cells.size(),
		(arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3])
	var cam := board.camera
	var p := view.proj
	var v := cam.visible_rect
	var top := maxf(view.top_h(), view.lighthouse_top())
	var land := FrontView.fit_rect(m, -1)
	_lines.append("visible_rect %s, land fit_rect %s, top %.2f" % [v, land, top])
	var base_px := 0.0
	for k: float in [0.0, 1.0, 1.5, 2.0, 3.0, 4.0]:
		var r := Rect2(land.position.x - k, land.position.y, land.size.x + k, land.size.y)
		p.fit(r, v, top)
		view.set_target(p.target, p.distance)
		await _frames(4)
		var px := (view.project(Vector2(15, 8.5)) - view.project(Vector2(14, 8.5))).length()
		if k == 0.0:
			base_px = px
		_lines.append("fit west +%.1f cells: distance %.3f, px/cell at (14.5, 8.5) %.2f (%+.1f%%)"
			% [k, p.distance, px, (px / base_px - 1.0) * 100.0])
		if k in [0.0, 1.5, 4.0]:
			_shot("fit_town_%s.png" % str(k).replace(".", "_"))
	# whole map + town (overview)
	var b := g.bounds()
	var whole := Rect2(b.position.x - DEPTH, b.position.y, b.size.x + DEPTH, b.size.y)
	p.fit(whole, v, top)
	view.set_target(p.target, p.distance)
	await _frames(4)
	_shot("overview_with_town.png")
	# close-up of the transition at zoom ~2.2 of the land fit
	p.fit(land, v, top)
	var d := p.distance / 2.2
	var t := Vector2(1.5, 8.0)
	view.set_target(t, d)
	await _frames(4)
	_shot("close_transition.png")
	view.set_target(Vector2(4.0, 3.5), d)
	await _frames(4)
	_shot("close_north.png")
	FileAccess.open(_out.path_join("probe.txt"), FileAccess.WRITE).store_string(
		"\n".join(_lines) + "\n")
	print("\n".join(_lines))
	quit(0)


func _shot(file: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(_out.path_join(file))
	_lines.append("saved " + file)
