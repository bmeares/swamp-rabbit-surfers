extends SceneTree
# b36 wrap-up stills: the Springer tunnel, the S Main arch bridge from both banks with a cyclist under it, the Grand
# Bohemian corners, the Peace Center plaza sign + steps, the Falls Tower roof HVAC.
# Godot --path game -s res://../tools/render_b36_wrap.gd -- --out=/abs/dir [--tag=after] [--only=prefix]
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
	var tun: Node3D = w.landmarks.springer_street_tunnel
	var tb := tun.global_transform
	var T := func(x: float, y: float, z: float) -> Vector3: return tb * Vector3(x, y, z)
	var pc: Transform3D = w.landmarks.peace_center.transform
	var P := func(x: float, y: float, z: float) -> Vector3: return pc * Vector3(x, y, z)
	w.stream_focus = Vector2(51.0, -87.0)
	w.stream([Vector2(51.0, -87.0)])
	await settle(40)
	var roof_mi: Node = host.find_child("falls_tower_roof", true, false)
	var tower: Node3D = roof_mi.get_parent() as Node3D if roof_mi else null
	print("WRAP tower roof node: ", roof_mi)
	var R := func(u: float, v: float, up: float) -> Vector3:  # falls_tower_roof frame -> world
		var l := Vector3(-14.37, 0.0, -32.26) + Vector3(0.9297, 0.0, 0.3685) * u + Vector3(-0.3685, 0.0, 0.9297) * v + Vector3.UP * (73.76 + up)
		return tower.global_transform * l if tower else Vector3(51, 77 + up, -87)
	# [name, eye, target, hour, rider (xz, yaw dir) or null]
	var shots := [
		["tunnel_mouth_n", T.call(0.0, 1.9, -30.0), T.call(0.0, 1.4, -10.0), 15.0, null],
		["tunnel_inside", T.call(0.0, 1.7, -14.0), T.call(0.0, 1.5, 4.0), 15.0, null],
		["tunnel_mouth_s", T.call(0.0, 2.4, 30.0), T.call(0.0, 1.8, 8.0), 15.0, null],
		["tunnel_inside_night", T.call(0.0, 1.7, -14.0), T.call(0.0, 1.5, 4.0), 21.5, null],
		["bridge_bank_east", low.call(trail_e + perp * 26.0, 1.8), low.call(trail_e, 3.0), 15.0, [trail_e, -perp]],
		["bridge_bank_west", low.call(srt - perp * 26.0, 1.8), low.call(srt, 3.0), 15.0, [srt, perp]],
		["bridge_river_both", low.call(river + perp * 40.0, 5.0), low.call(river, 4.0), 15.0, [trail_e, -perp]],
		["bohemian_from_liberty", Vector3(25.0, 14.0, 70.0), Vector3(100.0, 12.0, 121.0), 15.0, null],
		["bohemian_west_corner", Vector3(20.0, 10.0, 135.0), Vector3(55.0, 10.0, 118.0), 15.0, null],
		["bohemian_north_east", Vector3(190.0, 22.0, 185.0), Vector3(110.0, 12.0, 125.0), 15.0, null],
		["bohemian_west_corner_night", Vector3(20.0, 10.0, 135.0), Vector3(55.0, 10.0, 118.0), 21.5, null],
		["peace_sign_plaza", P.call(-3.0, 1.7, -29.0), P.call(0.0, 11.6, -16.0), 15.5, null],
		["peace_sign_street", P.call(4.0, 1.7, -46.0), P.call(0.0, 11.0, -16.0), 15.5, null],
		["peace_steps_river", low.call(Vector2(P.call(-56.0, 0, -10.0).x, P.call(-56.0, 0, -10.0).z), 2.2), P.call(-40.0, -3.0, 11.0), 15.5, null],
		["peace_steps_lawn", P.call(5.0, 3.0, 70.0), P.call(0.0, -2.0, 36.0), 15.5, null],
		["tower_hvac_a", R.call(26.0, -6.0, 3.0), R.call(26.0, 5.5, 0.8), 15.0, null, [[26.0, -6.0, 3.0], [26.0, 5.5, 0.8]]],
		["tower_hvac_b", R.call(14.0, 14.0, 4.0), R.call(26.0, 5.5, 0.8), 15.0, null, [[14.0, 14.0, 4.0], [26.0, 5.5, 0.8]]],
		["tower_hvac_c", R.call(38.0, 16.0, 6.0), R.call(26.0, 5.5, 0.8), 17.5, null, [[38.0, 16.0, 6.0], [26.0, 5.5, 0.8]]],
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
		if s.size() > 5:  # the tower roof: find it once streamed, then aim from its own frame
			var rm: Node = host.find_child("falls_tower_roof", true, false)
			if rm == null: rm = root.find_child("falls_tower_roof", true, false)
			print("WRAP roof node ", rm)
			if rm and rm.get_parent() is Node3D:
				var tg: Transform3D = (rm.get_parent() as Node3D).global_transform
				var lf := func(q: Array) -> Vector3:
					return tg * (Vector3(-14.37, 0.0, -32.26) + Vector3(0.9297, 0.0, 0.3685) * float(q[0]) + Vector3(-0.3685, 0.0, 0.9297) * float(q[1]) + Vector3.UP * (73.76 + float(q[2])))
				cam.global_transform = Transform3D(Basis(), lf.call(s[5][0])).looking_at(lf.call(s[5][1]), Vector3.UP)
				await settle(10)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, s[0]]))
		print("WRAP STILL ", s[0], " cam=", eye)
	quit(0)
