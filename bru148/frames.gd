extends Node
## BRU-148 check driver (untracked): boots main, builds towers, lights the lamp, saves screenshots.
var out := "/tmp"
func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name)
func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
	var m: Node = load("res://scenes/main.tscn").instantiate()
	add_child(m)
	var tries := 0
	while m.loading != null and tries < 3000:
		await get_tree().process_frame
		tries += 1
	await get_tree().create_timer(3.0).timeout
	var g: Game = m.game
	var grid = g.sim.state.map.grid
	var lh: Vector2i = g.sim.state.map.lighthouse
	var cand: Array = []
	for c in grid.cells():
		if g.sim.state.map.is_buildable(c):
			cand.append(c)
	cand.sort_custom(func(x, y): return grid.distance(x, lh) < grid.distance(y, lh))
	var n := 0
	for c in cand.slice(2, 12):
		if n >= 6: break
		var id := "rifleman" if n < 3 else "coast_battery"
		var r = g.commands.build(id, c)
		print("build ", id, c, r)
		if r == SimCommand.CommandResult.OK: n += 1
	await get_tree().create_timer(1.0).timeout
	await shot("day")
	g.commands.skip_ahead()
	await get_tree().create_timer(6.0).timeout
	await shot("night")
	get_tree().quit()
