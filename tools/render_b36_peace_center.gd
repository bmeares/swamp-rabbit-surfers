extends SceneTree
# b36: stills of the Peace Center plaza edges (river side steps + cascade, street side, the corners) for the
# landmark_skirts.gd fix. Godot --path game -s res://../tools/render_b36_peace_center.gd -- --out=/abs/dir [--tag=before]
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
	host.env.load_state({"season": "summer", "hour": 15.5, "frozen": true})
	var w = host.get_node("World")
	if tag == "before":  # the pre-b36 look: landmark_skirts.gd's walls / steps / water taken out again
		for n in get_nodes_in_group("landmark_skirt"): n.free()
	var xf: Transform3D = w.landmarks.peace_center.transform
	var L := func(x: float, z: float, up: float) -> Vector3:  # landmark-local xz, height above the terrain there
		var g: Vector3 = xf * Vector3(x, 0, z)
		return Vector3(g.x, w.terrain.height(g.x, g.z) + up, g.z)
	var P := func(x: float, y: float, z: float) -> Vector3: return xf * Vector3(x, y, z)  # landmark-local, plaza Y 0
	var shots := [
		["river_terrace", L.call(-56.0, -10.0, 2.2), P.call(-40.0, -3.0, 11.0)],  # the west flight + cascade down to the river
		["back_lawn", P.call(5.0, 3.0, 70.0), P.call(0.0, -2.0, 36.0)],  # the flight to the TD Stage lawn
		["river_corner_e", L.call(55.0, 55.0, 2.5), P.call(30.0, -1.0, 30.0)],
		["river_corner_w", L.call(-55.0, 55.0, 2.5), P.call(-30.0, -1.0, 30.0)],
		["side_e", L.call(52.0, 18.0, 12.0), P.call(30.0, -2.0, 0.0)],
		["street_front", P.call(-20.0, 2.5, -58.0), P.call(0.0, 1.0, -20.0)],
		["street_side_wide", L.call(25.0, -85.0, 12.0), P.call(0.0, 2.0, 0.0)],
		# b36: the PEACE CENTER lettering (world/landmark_signs.gd): close from the plaza, ~30 m from S Main St, the lawn,
		# the river, and the same at night
		["sign_plaza_close", P.call(-3.0, 1.7, -29.0), P.call(0.0, 11.6, -16.0)],
		["sign_street_30m", P.call(4.0, 1.7, -46.0), P.call(0.0, 11.0, -16.0)],
		["sign_lawn_30m", L.call(2.0, 56.0, 1.7), P.call(0.0, 19.5, 25.5)],
		["sign_river", L.call(-52.0, 14.0, 2.0), P.call(-21.0, 19.5, 12.0)],
		["sign_street_30m_night", P.call(4.0, 1.7, -46.0), P.call(0.0, 11.0, -16.0), 21.5],
		["sign_lawn_30m_night", L.call(2.0, 56.0, 1.7), P.call(0.0, 19.5, 25.5), 21.5],
	]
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
		host.env.load_state({"season": "summer", "hour": float(s[3]) if s.size() > 3 else 15.5, "frozen": true})
		cam.global_transform = Transform3D(Basis(), s[1]).looking_at(s[2], Vector3.UP)
		cam.make_current()
		await settle(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [tag, s[0]]))
		print("PEACE STILL ", s[0], " cam=", s[1])
	quit(0)
