extends SceneTree
# b36: stills of the S Main St bridge over the Reedy at Falls Park (trail on each bank, river, deck).
# Godot --path game -s res://../tools/render_b36_main_bridge.gd -- --out=/abs/dir [--tag=before]
const S := Vector2(34.0, -125.0)
const N := Vector2(-79.0, 27.0)
var host: Node

func _initialize(): call_deferred("run")

func settle(secs: float):
	var w = host.get_node_or_null("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 30: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 30: await process_frame

func run():
	var out := ""
	var tag := "shot"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	host.env.load_state({"season": "fall", "hour": 15.0, "frozen": true})
	var w = host.get_node("World")
	var dir := (N - S).normalized()
	var perp := Vector2(dir.y, -dir.x)
	var at := func(along: float, lat: float) -> Vector2: return S + dir * along + perp * lat
	var trail_e: Vector2 = Vector2(-6.8, -70.1)
	var srt: Vector2 = Vector2(-38.7, -27.2)
	var river: Vector2 = Vector2(-23.0, -48.4)
	var low := func(p: Vector2, up: float) -> Vector3: return Vector3(p.x, w.terrain.height(p.x, p.y) + up, p.y)
	var shots := [
		["trail_east_bank_a", low.call(trail_e + perp * 22.0, 1.7), low.call(trail_e, 2.2)],
		["trail_east_bank_b", low.call(trail_e - perp * 22.0, 1.7), low.call(trail_e, 2.2)],
		["trail_west_bank_srt_a", low.call(srt + perp * 22.0, 1.7), low.call(srt, 2.2)],
		["trail_west_bank_srt_b", low.call(srt - perp * 22.0, 1.7), low.call(srt, 2.2)],
		["river_upstream", low.call(river + perp * 45.0, 4.0), low.call(river, 3.0)],
		["river_downstream", low.call(river - perp * 45.0, 4.0), low.call(river, 3.0)],
		["deck", Vector3(at.call(70.0, 4.0).x, 9.8, at.call(70.0, 4.0).y), Vector3(at.call(120.0, 0.0).x, 8.8, at.call(120.0, 0.0).y)],
		["overview", low.call(river + perp * 60.0 + dir * 40.0, 22.0), low.call(river, 2.0)],
		["bohemian_from_liberty", Vector3(25.0, 14.0, 70.0), Vector3(100.0, 12.0, 121.0)],
		["bohemian_from_river", Vector3(70.0, 6.0, 50.0), Vector3(100.0, 9.0, 115.0)],
		["bohemian_west_corner", Vector3(20.0, 10.0, 135.0), Vector3(55.0, 10.0, 118.0)],
		["bohemian_north_east", Vector3(190.0, 22.0, 185.0), Vector3(110.0, 12.0, 125.0)],
		["bohemian_far", Vector3(-20.0, 40.0, 210.0), Vector3(100.0, 12.0, 121.0)],
	]
	var only := ""
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--only="): only = a2.trim_prefix("--only=")
	if only != "": shots = shots.filter(func(x): return str(x[0]).begins_with(only))
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	cam.fov = 62
	host.add_child(cam)
	var hud = host.get_node_or_null("HUD")
	for s in shots:
		if hud: hud.visible = false
		for l in host.find_children("*", "CanvasLayer", true, false): l.visible = false
		p.global_position = s[1]
		w.stream_focus = Vector2(s[1].x, s[1].z)
		w.stream([Vector2(s[1].x, s[1].z)])
		cam.global_transform = Transform3D(Basis(), s[1]).looking_at(s[2], Vector3.UP)
		cam.make_current()
		await settle(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, s[0]]))
		print("MAINBRIDGE STILL ", s[0], " cam=", s[1])
	quit(0)
