extends Node
## BRU-129 check driver (untracked): boots main, saves the whole-map frame and zoomed frames.
var out := "/tmp"
func shot(name: String) -> void:
	for i in 6:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name + ".png")
	print("shot ", name, " fps ", Engine.get_frames_per_second())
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
	var cam = g.board.camera
	var vr: Rect2 = cam.visible_rect
	print("visible_rect ", vr, " zoom_min ", cam.zoom_min)
	await shot("whole")
	var pts := {"left": 0.2, "mid": 0.5, "right": 0.8}
	for k in pts:
		cam.fit()
		await get_tree().create_timer(1.0).timeout
		cam.zoom_by(2.5, Vector2(vr.position.x + vr.size.x * pts[k], vr.position.y + vr.size.y * 0.4), false)
		await get_tree().create_timer(1.0).timeout
		await shot("zoom_" + k)
	get_tree().quit()
