extends SceneTree
# b37 WORLD stills: Peace Center signs, S Main bridge surface, Court Square, Eugenia Duke bridge, trail under the arch, Springer tunnel mouth, Unity sign.
# Godot --path game -s res://../tools/render_b37_world.gd -- --out=/abs/dir [--tag=after] [--only=prefix]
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
	var shots := [
		["peace_sign_street", P.call(4.0, 1.7, -46.0), P.call(0.0, 11.0, -16.0), 15.5, null],
		["peace_sign_street_far", P.call(-6.0, 1.7, -80.0), P.call(0.0, 11.0, -16.0), 15.5, null],
		["peace_sign_street_left", P.call(-25.0, 1.7, -50.0), P.call(0.0, 11.0, -16.0), 15.5, null],
		["peace_sign_street_right", P.call(25.0, 1.7, -50.0), P.call(0.0, 11.0, -16.0), 15.5, null],
		["peace_sign_night", P.call(4.0, 1.7, -46.0), P.call(0.0, 11.0, -16.0), 21.5, null],
		["peace_monument", P.call(1.0, 1.6, -40.5), P.call(1.0, 1.4, -31.0), 15.5, null],
		["peace_monument_far", P.call(1.0, 1.7, -52.0), P.call(1.0, 1.4, -31.0), 15.5, null],
		["peace_stage_rear", P.call(0.0, 1.7, 60.0), P.call(0.0, 20.0, 25.5), 15.5, null],
		["bridge_deck_south", SP.call(30.0, 0.0, 14.0), SP.call(75.0, 0.0, 0.0), 15.0, null],
		["bridge_deck_mid", SP.call(80.0, 3.0, 2.2), SP.call(130.0, 0.0, 0.5), 15.0, null],
		["bridge_deck_north", SP.call(150.0, 3.0, 14.0), SP.call(105.0, 0.0, 0.0), 15.0, null],
		["bridge_walk", SP.call(88.0, 14.0, 1.7), SP.call(120.0, 14.0, 0.5), 15.0, null],
		["bridge_end_s", SP.call(40.0, 2.0, 3.5), SP.call(62.0, 6.0, 0.0), 15.0, null],
		["bridge_end_n", SP.call(150.0, 2.0, 3.5), SP.call(128.0, 6.0, 0.0), 15.0, null],
		["court_air", Vector3(cs.x, w.surface_y(cs) + 28.0, cs.y + 18.0), Vector3(cs.x, w.surface_y(cs), cs.y), 15.0, null],
		["court_street", Vector3(cs.x + 22.0, w.surface_y(cs) + 2.0, cs.y + 22.0), Vector3(cs.x, w.surface_y(cs), cs.y), 15.0, null],
		["court_street2", Vector3(cs.x - 22.0, w.surface_y(cs) + 2.0, cs.y - 14.0), Vector3(cs.x, w.surface_y(cs), cs.y), 15.0, null],
		["eugenia_side", Vector3(em.x + en.x * 16.0, w.surface_y(em) + 6.0, em.y + en.y * 16.0), Vector3(em.x, w.surface_y(em) + 1.0, em.y), 15.0, null],
		["eugenia_a", Vector3(ea.x - ed.x * 12.0, w.surface_y(ea) + 2.2, ea.y - ed.y * 12.0), Vector3(ea.x + ed.x * 6.0, w.surface_y(ea) + 0.5, ea.y + ed.y * 6.0), 15.0, null],
		["eugenia_a_side", Vector3(ea.x - ed.x * 7.0 + en.x * 9.0, w.surface_y(ea) + 4.0, ea.y - ed.y * 7.0 + en.y * 9.0), Vector3(ea.x - ed.x * 2.0, w.surface_y(ea) + 0.5, ea.y - ed.y * 2.0), 15.0, null],
		["eugenia_a_side2", Vector3(ea.x - ed.x * 7.0 - en.x * 9.0, w.surface_y(ea) + 4.0, ea.y - ed.y * 7.0 - en.y * 9.0), Vector3(ea.x - ed.x * 2.0, w.surface_y(ea) + 0.5, ea.y - ed.y * 2.0), 15.0, null],
		["eugenia_b", Vector3(eb.x + ed.x * 14.0 + en.x * 6.0, w.surface_y(eb) + 4.5, eb.y + ed.y * 14.0 + en.y * 6.0), Vector3(eb.x - ed.x * 2.0, w.surface_y(eb) + 0.5, eb.y - ed.y * 2.0), 15.0, null],
		["eugenia_b_side", Vector3(eb.x + ed.x * 6.0 - en.x * 9.0, w.surface_y(eb) + 4.0, eb.y + ed.y * 6.0 - en.y * 9.0), Vector3(eb.x + ed.x * 1.0, w.surface_y(eb) + 0.5, eb.y + ed.y * 1.0), 15.0, null],
		["trail_under_a", low.call(trail_e + perp * 12.0, 1.7), low.call(trail_e - perp * 14.0, 0.5), 15.0, null],
		["trail_under_b", low.call(trail_e - perp * 30.0, 1.7), low.call(trail_e + perp * 4.0, 0.5), 15.0, null],
		["srt_under_a", low.call(srt + perp * 16.0, 1.8), low.call(srt - perp * 8.0, 0.3), 15.0, null],
		["srt_under_b", low.call(srt - perp * 24.0, 2.5), low.call(srt, 0.3), 15.0, null],
		["srt_under_c", low.call(srt + dir * 12.0, 7.0), low.call(srt, 0.0), 15.0, null],
		["tunnel_mouth_s", T.call(0.0, 2.4, 30.0), T.call(0.0, 1.8, 8.0), 15.0, null],
		["tunnel_mouth_s2", T.call(-9.0, 2.0, 24.0), T.call(-3.0, 1.5, 6.0), 15.0, null],
		["tunnel_mouth_s3", T.call(10.0, 2.0, 22.0), T.call(-2.0, 1.5, 6.0), 12.0, null],
		["unity_sign", Vector3(uc.x + uf.x * 14.0, w.surface_y(uc) + 2.0, uc.y + uf.y * 14.0), Vector3(uc.x, w.surface_y(uc) + 1.4, uc.y), 15.0, null],
		["unity_sign_wide", Vector3(uc.x + uf.x * 28.0, w.surface_y(uc) + 6.0, uc.y + uf.y * 28.0), Vector3(uc.x, w.surface_y(uc) + 1.0, uc.y), 15.0, null],
		["unity_sign_air", Vector3(uc.x + uf.x * 8.0, w.surface_y(uc) + 40.0, uc.y + uf.y * 8.0), Vector3(uc.x, w.surface_y(uc), uc.y), 15.0, null],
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
