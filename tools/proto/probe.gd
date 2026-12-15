extends SceneTree
## LT-64/S3 throwaway FPS probe (uncommitted). godot --path . -s tools/proto/probe.gd -- --mute --view=X --seed=4242 --probe-secs=90 [--shot=/abs.png]
const ORDER := ["rifleman", "rifleman", "harpooner"]
var main: Node
var t := 0.0
var idx := 0
var last_us := 0
var frame_ms: Array[float] = []
var focused_frames := 0
var frames := 0
var refocus_t := 0.0
var refocus_n := 0
var pin_t := 0.0
var T_END := 100.0
var wave0 := -1
var last_fo := true
var foc_ms: Array[float] = []
var shot := ""
var shot_done := false
var en_min := 99999
var en_max := 0
var tw_min := 99999
var tw_max := 0
var draws: Array[float] = []
const T0 := 10.0  ## measure window starts after warm-up


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--probe-secs="):
			T_END = T0 + float(a.split("=")[1])
		elif a.begins_with("--shot="):
			shot = a.trim_prefix("--shot=")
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


func _pct(a: Array[float], q: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(q * (s.size() - 1)), 0, s.size() - 1)]


func _process(delta: float) -> bool:
	t += delta
	var g: Game = main.get("game")
	if g == null or g.sim == null:
		return false
	var now := Time.get_ticks_usec()
	if t < 0.6:
		DisplayServer.window_move_to_foreground()
		print("PROBE_START seed=%d win=%s focused=%s" % [g.run_seed, DisplayServer.window_get_size(), DisplayServer.window_is_focused()])
	if g.sim.state.phase == SimState.Phase.BUILD:
		g.commands.sell_relics()
		for i in 6:
			var c := _best_cell(g)
			if c.x < 0 or g.commands.build(ORDER[idx % ORDER.size()], c) != SimCommand.CommandResult.OK:
				break
			idx += 1
		g.commands.call_wave()
	refocus_t += delta
	if refocus_t > 5.0:
		refocus_t = 0.0
		if not DisplayServer.window_is_focused():
			DisplayServer.window_move_to_foreground()
			OS.execute("osascript", ["-e", 'tell application "System Events" to set frontmost of (first process whose unix id is %d) to true' % OS.get_process_id()])
			refocus_n += 1
	pin_t += delta
	if pin_t > 0.5:
		pin_t = 0.0
		g.sim.state.lighthouse_hp = 100000
	var live := 0
	for e in g.sim.state.enemies:
		if e.is_live():
			live += 1
	var tw: int = g.sim.state.towers.size()
	if t > T0 and t <= T_END and last_us > 0:
		frames += 1
		if wave0 < 0:
			wave0 = g.sim.state.wave_index
		frame_ms.append((now - last_us) / 1000.0)
		if DisplayServer.window_is_focused():
			focused_frames += 1
			foc_ms.append((now - last_us) / 1000.0)
		en_min = mini(en_min, live)
		en_max = maxi(en_max, live)
		tw_min = mini(tw_min, tw)
		tw_max = maxi(tw_max, tw)
		draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if shot != "" and not shot_done and t > 15.0 and ((live >= 5 and tw >= 5) or t > 70.0):
		shot_done = true
		root.get_texture().get_image().save_png(shot)
		print("SHOT t=%.1f towers=%d live=%d" % [t, tw, live])
	var fo := DisplayServer.window_is_focused()
	if fo != last_fo:
		last_fo = fo
		print("FOCUS t=%.1f -> %s" % [t, fo])
	last_us = now
	if t > T_END:
		print("PROBE frames=%d fps_med=%.1f fps_p10=%.1f fps_p1=%.1f focused=%.3f ffps_med=%.1f ffps_p10=%.1f refocus=%d en=%d..%d towers=%d..%d draws_med=%.0f draws_max=%.0f wave=%d wave0=%d" % [
			frames, 1000.0 / _pct(frame_ms, 0.5), 1000.0 / _pct(frame_ms, 0.9), 1000.0 / _pct(frame_ms, 0.99),
			float(focused_frames) / maxf(frames, 1), 1000.0 / _pct(foc_ms if foc_ms.size() > 0 else [1000.0], 0.5), 1000.0 / _pct(foc_ms if foc_ms.size() > 0 else [1000.0], 0.9), refocus_n, en_min, en_max, tw_min, tw_max,
			_pct(draws, 0.5), _pct(draws, 1.0), g.sim.state.wave_index, wave0])
		return true
	return false
