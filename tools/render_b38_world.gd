extends SceneTree
# b38 WORLD stills: Peace Center monument and facade, S Main bridge deck (no cross road).
# Godot --path game -s res://../tools/render_b38_world.gd -- --out=/abs/dir [--tag=after] [--only=prefix]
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
	host.save.owned = ["bike"]
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	var dir := (N - S).normalized()
	var perp := Vector2(dir.y, -dir.x)
	var low := func(q: Vector2, up: float) -> Vector3: return Vector3(q.x, w.terrain.height(q.x, q.y) + up, q.y)
	var trail_e: Vector2 = Vector2(-6.8, -70.1)
	var srt: Vector2 = Vector2(-38.7, -27.2)
	var river: Vector2 = Vector2(-23.0, -48.4)
	w.stream_focus = Vector2(51.0, -87.0)
	w.stream([Vector2(51.0, -87.0)])
	await settle(40)
	var tun: Node3D = w.landmarks.springer_street_tunnel
	var tb := tun.global_transform
	var T := func(x: float, y: float, z: float) -> Vector3: return tb * Vector3(x, y, z)
	var pc: Transform3D = w.landmarks.peace_center.transform
	var P := func(x: float, y: float, z: float) -> Vector3: return pc * Vector3(x, y, z)
	var Terrain = load("res://world/terrain.gd")
	var SM: Vector2 = Terrain.S_MAIN_SOUTH
	var sdir: Vector2 = (Terrain.S_MAIN_NORTH - Terrain.S_MAIN_SOUTH).normalized()
	var snrm := Vector2(sdir.y, -sdir.x)
	var SP := func(al: float, l: float, up: float) -> Vector3:
		var q: Vector2 = SM + sdir * al + snrm * l
		return Vector3(q.x, w.surface_y(q) + up, q.y)
	var cs := Vector2(93.75, -353.0)
	var ea := Vector2(-79.5, -104.1)
	var eb := Vector2(-34.9, -88.6)
	var ed := (eb - ea).normalized()
	var en := Vector2(ed.y, -ed.x)
	var em := (ea + eb) * 0.5
	var us = load("res://world/unity_sign.gd")
	var uc: Vector2 = us.CENTER
	var uf := Vector2(-us.ROW.y, us.ROW.x)
	var Q := func(x: float, z: float, up: float) -> Vector3:
		var g: Vector3 = pc * Vector3(x, 0, z)
		return Vector3(g.x, w.surface_y(Vector2(g.x, g.z)) + up, g.z)
	var shots := [
		["peace_monument_smain", Q.call(1.0, -52.0, 1.7), Q.call(1.0, -30.7, 2.3), 15.5, null],
		["peace_monument_smain_left", Q.call(-22.0, -46.0, 1.7), Q.call(1.0, -30.7, 2.3), 15.5, null],
		["peace_monument_smain_right", Q.call(24.0, -46.0, 1.7), Q.call(1.0, -30.7, 2.3), 15.5, null],
		["peace_monument_plaza", Q.call(-14.0, -22.0, 1.7), Q.call(1.0, -30.7, 2.0), 15.5, null],
		["peace_monument_plaza_e", Q.call(16.0, -24.0, 1.7), Q.call(1.0, -30.7, 2.0), 15.5, null],
		["peace_facade", Q.call(4.0, -46.0, 1.7), Q.call(0.0, 11.0, -16.0) if false else pc * Vector3(0.0, 11.0, -16.0), 15.5, null],
		["peace_facade_far", Q.call(-6.0, -80.0, 1.7), pc * Vector3(0.0, 11.0, -16.0), 15.5, null],
		["peace_monument_night", Q.call(1.0, -46.0, 1.7), Q.call(1.0, -30.7, 2.3), 21.5, null],
		["bridge_deck_south", SP.call(30.0, 0.0, 14.0), SP.call(75.0, 0.0, 0.0), 15.0, null],
		["bridge_deck_mid", SP.call(80.0, 3.0, 2.2), SP.call(130.0, 0.0, 0.5), 15.0, null],
		["bridge_deck_cross", SP.call(40.0, 0.0, 3.0), SP.call(66.0, 0.0, 0.5), 15.0, null],
		["bridge_deck_cross_air", SP.call(40.0, 0.0, 40.0), SP.call(66.0, 0.0, 0.0), 15.0, null],
		["bridge_deck_cross_side", SP.call(64.0, 30.0, 6.0), SP.call(64.0, 0.0, 0.0), 15.0, null],
		["bridge_deck_north", SP.call(150.0, 3.0, 14.0), SP.call(105.0, 0.0, 0.0), 15.0, null],
	]
	var only := ""
	for a2 in OS.get_cmdline_user_args():
		if a2.begins_with("--only="): only = a2.trim_prefix("--only=")
	if only != "": shots = shots.filter(func(x): return Array(only.split(",")).any(func(o): return str(x[0]).begins_with(o)))
	var cam := Camera3D.new()
	cam.fov = 62
	host.add_child(cam)
	for s in shots:
		for l in host.find_children("*", "CanvasLayer", true, false): l.visible = false
		var eye: Vector3 = s[1]
		w.stream_focus = Vector2(eye.x, eye.z)
		w.stream([Vector2(eye.x, eye.z)])
		host.env.load_state({"season": "summer", "hour": float(s[3]), "frozen": true})
		if s[4] != null:  # a cyclist on the trail under the arch
			var rq: Vector2 = s[4][0]
			var rd: Vector2 = s[4][1]
			p.visible = true
			p.mode = "bike"
			p.global_position = Vector3(rq.x, w.surface_y(rq, true) + 0.35, rq.y)
			p.rotation.y = atan2(-rd.x, -rd.y)
		else:
			p.visible = false
			p.global_position = eye
		cam.global_transform = Transform3D(Basis(), eye).looking_at(s[2], Vector3.UP)
		cam.make_current()
		await settle(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, s[0]]))
		print("WRAP STILL ", s[0], " cam=", eye)
	quit(0)
