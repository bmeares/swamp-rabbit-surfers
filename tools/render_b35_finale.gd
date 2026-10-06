extends SceneTree
# b35 finale shot finder (needs a GPU: the Mac). Boots a story slot, then renders candidate finale cameras through
# content/cutscenes.gd tour_pose (the same framing the finale uses), each after the world has streamed round its look
# point. Candidates come from --shots=/abs/file.json: [{"id", "look", "from", "to"?}, ...]; --t=0,1 renders both ends.
#   Godot --path game --rendering-driver metal -s res://../tools/render_b35_finale.gd -- --shots=/abs/s.json --out=/abs/dir
var host: Node
var out := ""
var shots: Array = []
var ts: Array = [0.0]
var rider_at: Array = []   # --rider=x,z: stand the rider there first (collision and ground near the rider, as in play)

func _initialize(): call_deferred("run")

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a.begins_with("--shots="): shots = JSON.parse_string(FileAccess.get_file_as_string(a.trim_prefix("--shots=")))
		elif a.begins_with("--rider="): rider_at = Array(a.trim_prefix("--rider=").split(",")).map(func(x): return float(x))
		elif a.begins_with("--t="): ts = Array(a.trim_prefix("--t=").split(",")).map(func(x): return float(x))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	host.SAVE = "user://b35_finale_shots.json"
	host.env.load_state({"season": "fall", "hour": 16.5, "frozen": true})
	root.get_node("Weather").force("clear")
	var cs = host._ensure_cutscenes()
	var p = host.me()
	if not rider_at.is_empty():
		await host.teleport(host.ground(Vector2(rider_at[0], rider_at[1])))
		for i in 60: await process_frame
	p.parked = true
	for c in root.find_children("*", "CanvasLayer", true, false): c.visible = false
	var cam := Camera3D.new()
	cam.fov = 55
	cam.far = 4000.0
	host.add_child(cam)
	cam.make_current()
	var w = host.get_node("World")
	for shot in shots:
		for t in ts:
			cam.global_transform = cs.tour_pose(shot, t)
			var t0 := Time.get_ticks_msec()
			for i in 10: await process_frame
			while w.ring_progress(Vector2(float(shot.look[0]), float(shot.look[1])), 160.0, true) < 0.98 and Time.get_ticks_msec() - t0 < 20000:
				await process_frame
			for i in 40: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(out.path_join("%s_t%d.png" % [shot.id, int(t * 10)]))
			print("B35SHOT %s t=%.1f cam=%s" % [shot.id, t, cam.global_position])
	print("B35SHOT DONE")
	quit()
