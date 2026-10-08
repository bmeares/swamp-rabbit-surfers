extends SceneTree
# b40 CANOPY before / after stills: Falls Park, Main St and Unity Park at fixed poses, in summer day (15:00), summer golden
# hour (sun at 8 deg in the evening) and autumn day. Run once with -- --no-canopy (before) and once with -- --canopy (after).
# Mac (Metal), High, 1280x800:
# Godot --path game -s res://../tools/render_b40_canopy.gd -- --out=/abs/dir --tag=before --no-canopy [--only=prefix,...]
var host: Node
var w: Node

func _initialize(): call_deferred("run")

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 24: await process_frame

func E(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, w.surface_y(Vector2(x, z)) + up, z)

func A(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, w.terrain.height(x, z) + up, z)

func shots() -> Array:  # [name, eye, look]; the b39 WORLD poses (tools/render_b39_world.gd) plus a follow-cam height
	return [
		["falls_liberty_deck", E(-14.0, 104.0, 1.8), E(21.0, 75.6, -2.0)],
		["falls_lawn_west", E(-70.0, 100.0, 1.8), E(0.0, 95.6, 4.0)],
		["falls_drone", A(-45.0, 165.0, 42.0), A(18.0, 78.0, 0.0)],
		["main_smain_north", E(40.0, -160.0, 2.5), E(0.0, -80.0, 3.0)],
		["main_pizza", E(52.0, -196.0, 2.2), E(36.0, -210.0, 3.0)],
		["falls_below", E(14.0, 128.0, 1.8), E(21.0, 75.6, 2.0)],
		["main_dt1_e", E(208.4, -586.8, 1.8), E(218.7, -631.0, 3.0)],
		["main_aerial", A(40.0, -300.0, 55.0), A(170.0, -560.0, 0.0)],
		["unity_lawn", E(-1069.8, -721.5, 2.0), E(-1130.0, -700.0, 3.0)],
		["unity_srt", E(-906.8, -480.1, 3.5), E(-960.0, -500.0, 1.5)],
		["unity_aerial", A(-990.0, -560.0, 55.0), A(-1100.0, -710.0, 0.0)],
	]

func golden() -> float:
	var h := 16.0
	while h < 21.5 and host.env.solar(h).x > 8.0:
		h += 0.05
	return h

func run():
	var out := ""
	var tag := "shot"
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--tag="): tag = a.trim_prefix("--tag=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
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
	host.env.load_state({"season": "summer", "hour": 15.0, "frozen": true})
	w = host.get_node("World")
	print("B40C canopy=", load("res://world/canopy.gd").on())
	host.save.owned = ["bike"]
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	w.stream_focus = Vector2(0.0, 95.0)
	w.stream([Vector2(0.0, 95.0)])
	await settle(40)
	var cam := Camera3D.new()
	cam.fov = 62
	cam.far = 4000.0
	host.add_child(cam)
	var looks := [["day", "summer", 15.0], ["golden", "summer", golden()], ["autumn", "fall", 15.0], ["night", "summer", 22.5]]
	print("B40C golden hour=", looks[1][2])
	var t0 := Time.get_ticks_msec()
	for s0 in shots():
		var nm: String = s0[0]
		if only != "" and not Array(only.split(",")).any(func(o): return nm.begins_with(o)): continue
		var e0: Vector3 = s0[1]
		w.stream_focus = Vector2(e0.x, e0.z)
		p.global_position = e0
		cam.global_transform = Transform3D(Basis(), e0)
		cam.make_current()
		w.stream([Vector2(e0.x, e0.z)])
		await settle(14)
		var s: Array = shots().filter(func(x): return x[0] == nm)[0]
		for l in host.find_children("*", "CanvasLayer", true, false): l.visible = false
		for l in root.find_children("*", "CanvasLayer", true, false): l.visible = false
		p.global_position = s[1]
		cam.global_transform = Transform3D(Basis(), s[1]).looking_at(s[2], Vector3.UP)
		for lk in looks:
			host.env.load_state({"season": lk[1], "hour": float(lk[2]), "frozen": true})
			await settle(4)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(out.path_join("%s_%s_%s.jpg" % [tag, nm, lk[0]]), 0.85)
		print("B40C STILL %s t=%d s" % [nm, (Time.get_ticks_msec() - t0) / 1000])
	print("B40C DONE")
	quit(0)
