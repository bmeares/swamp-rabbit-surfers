extends SceneTree
# b40 CANOPY frame-cost A/B by pose: GPU render time (RenderingServer measured GPU time, which a CPU / paging stall does not
# inflate) and CPU frame time, median over N frames, at fixed poses with the camera still, 1920x1080, 3D scale 1.0, High.
# At each pose it also measures with every tree / grass MultiMesh hidden ("nature_*"), which gives the foliage share.
# Run once with -- --no-canopy and once with -- --canopy (Mac, Metal):
# Godot --path game --resolution 1920x1080 -s res://../tools/gpu_b40_canopy.gd -- --out=/abs/file.json [--canopy] [--frames=240]
var host: Node
var w: Node

func _initialize(): call_deferred("run")

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 30: await process_frame

func E(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, w.surface_y(Vector2(x, z)) + up, z)

func A(x: float, z: float, up: float) -> Vector3:
	return Vector3(x, w.terrain.height(x, z) + up, z)

func poses() -> Array:  # follow-cam height (~3 m) except the aerials; the b39 hot spots (River St / Academy, Unity trail)
	return [
		["falls_lawn", E(-70.0, 100.0, 3.0), E(0.0, 95.6, 4.0)],
		["falls_drone", A(-45.0, 165.0, 42.0), A(18.0, 78.0, 0.0)],
		["main_smain", E(40.0, -160.0, 3.0), E(0.0, -80.0, 3.0)],
		["main_dt1", E(208.4, -586.8, 3.0), E(218.7, -631.0, 3.0)],
		["river_st", E(-200.0, -340.0, 3.0), E(-230.0, -400.0, 3.0)],
		["unity_lawn", E(-1069.8, -721.5, 3.0), E(-1130.0, -700.0, 3.0)],
		["unity_srt", E(-906.8, -480.1, 3.0), E(-960.0, -500.0, 1.5)],
		["unity_aerial", A(-990.0, -560.0, 55.0), A(-1100.0, -710.0, 0.0)],
	]

func measure(vp: RID, n: int) -> Array:
	var g := PackedFloat32Array()
	var c := PackedFloat32Array()
	var t := Time.get_ticks_usec()
	for i in n:
		root.scaling_3d_scale = 1.0
		await process_frame
		var now := Time.get_ticks_usec()
		c.append((now - t) / 1000.0)
		t = now
		g.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	g.sort()
	c.sort()
	return [snappedf(g[n / 2], 0.01), snappedf(c[n / 2], 0.01), snappedf(g[int(n * 0.9)], 0.01)]

func run():
	var out := ""
	var frames := 240
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--frames="): frames = int(a.trim_prefix("--frames="))
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	root.size = Vector2i(1920, 1080)
	host.env.load_state({"season": "summer", "hour": 15.0, "frozen": true})
	w = host.get_node("World")
	var canopy: bool = load("res://world/canopy.gd").on()
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	for l in host.find_children("*", "CanvasLayer", true, false): l.visible = false
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 4000.0
	host.add_child(cam)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var res := {"canopy": canopy, "frames": frames, "size": str(root.size), "swap": "", "poses": {}}
	w.stream_focus = Vector2(0.0, 95.0)
	w.stream([Vector2(0.0, 95.0)])
	await settle(40)
	for s in poses():
		var e0: Vector3 = s[1]
		w.stream_focus = Vector2(e0.x, e0.z)
		p.global_position = e0
		cam.global_transform = Transform3D(Basis(), e0)
		cam.make_current()
		w.stream([Vector2(e0.x, e0.z)])
		await settle(16)
		var s2: Array = poses().filter(func(x): return x[0] == s[0])[0]
		p.global_position = s2[1]
		cam.global_transform = Transform3D(Basis(), s2[1]).looking_at(s2[2], Vector3.UP)
		await settle(3)
		var on := await measure(vp, frames)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var hidden := []
		for m: MultiMeshInstance3D in w.find_children("nature_*", "MultiMeshInstance3D", true, false):
			if m.visible:
				m.visible = false
				hidden.append(m)
		var off := await measure(vp, frames / 2)
		for m in hidden: m.visible = true
		res.poses[s[0]] = {"gpu_ms": on[0], "gpu_p90": on[2], "cpu_ms": on[1], "gpu_ms_no_nature": off[0], "cpu_ms_no_nature": off[1],
			"prims": prims, "draws": draws}
		print("B40G %s canopy=%s %s" % [s[0], canopy, res.poses[s[0]]])
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, " "))
	f.close()
	print("B40G DONE")
	quit(0)
