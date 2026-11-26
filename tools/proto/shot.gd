extends SceneTree
## LT-64/S2 throwaway: start main.tscn, build riflemen/harpooners on the best cells with a
## tiny bot, call waves, save a screenshot at --shot-at=<s> to --shot=<png> and quit.
## godot --path . -s tools/proto/shot.gd -- --mute --view=a --shot=/abs/a.png --shot-at=25

const ORDER := ["rifleman", "rifleman", "harpooner"]
var main: Node
var t := 0.0
var idx := 0
var shot := ""
var shot_at := 25.0
var done := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
		elif a.begins_with("--shot-at="):
			shot_at = a.trim_prefix("--shot-at=").to_float()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _best_cell(g: Game) -> Vector2i:
	var m: MapDef = g.sim.state.map
	var best := Vector2i(-1, -1)
	var best_s := 0
	for c in m.grid.cells():
		if not m.is_buildable(c) or g.sim.state.tower_at.has(c):
			continue
		var sc := 0
		for p in m.path:
			if Vector2(c - p).length() <= 2.5:
				sc += 1
		if sc > best_s:
			best_s = sc
			best = c
	return best


func _process(delta: float) -> bool:
	t += delta
	var g: Game = main.get("game")
	if g == null or g.sim == null:
		return false
	if g.sim.state.phase == SimState.Phase.BUILD:
		g.commands.sell_relics()
		for i in 6:
			var c := _best_cell(g)
			if c.x < 0 or g.commands.build(ORDER[idx % ORDER.size()], c) != SimCommand.CommandResult.OK:
				break
			idx += 1
		g.commands.call_wave()
	if t >= shot_at and not done:
		done = true
		var live := 0
		for e in g.sim.state.enemies:
			if e.is_live():
				live += 1
		print("SHOT t=%.1f towers=%d live_enemies=%d wave=%d fps=%d" % [t,
			g.sim.state.towers.size(), live, g.sim.state.wave_index, Engine.get_frames_per_second()])
		if not shot.is_empty():
			root.get_texture().get_image().save_png(shot)
		return true
	return false
