extends SceneTree
# Loading-screen stills, re-rendered with NO vehicles (Bennett: "there are cars in the Honor Tower Unity Park render").
# The four poses match the shipped b40 stills (game/ui/loading/b40_*.png) exactly, drawn into an offscreen SubViewport
# at 1920x1080 so it runs headless (Xvfb + llvmpipe) as well as on a Mac.
#
#   godot --path game --rendering-driver vulkan -s res://../tools/render_loading_stills.gd \
#       -- --out=/abs/dir [--only=falls,liberty,unity,main] [--quality=High] [--msaa=4] [--png]
#
# Hides: crowd traffic cars (moving), the Greenlink trolley, the Bike Taxi pedicabs and every parked-car MultiMesh.
# Keeps: people, wildlife, the rider is hidden (postcard, no player).
var host: Node
var w: Node
var _parked_hidden := 0

func _initialize(): call_deferred("run")

func E(x: float, z: float, up: float) -> Vector3:  # on the street / deck surface
	return Vector3(x, w.surface_y(Vector2(x, z)) + up, z)

func A(x: float, z: float, up: float) -> Vector3:  # above the terrain only (drone / river shots)
	return Vector3(x, w.terrain.height(x, z) + up, z)

func shots() -> Array:
	# [name, eye, look, hour, fov]  -- eye/look are Callables so they resolve after the area streams
	var L := Vector2i(1920, 1080)
	return [
		["falls",   func(): return A(-6.0, 156.0, 30.0),   func(): return A(6.0, 88.0, -8.0),      19.6, 62.0, L],
		["liberty", func(): return A(8.0, 140.0, 4.0),     func(): return A(0.0, 90.0, 12.0),      21.5, 62.0, L],
		["unity",   func(): return A(-1172.0, -660.0, 8.5), func(): return A(-1129.8, -607.1, 21.0), 17.6, 62.0, L],
		["main",    func(): return E(204.0, -607.0, 2.3),  func(): return E(152.0, -468.0, 3.2),   20.95, 50.0, L],
	]

# Every frame is expensive under software rendering, so settle on stream completion with a frame cap rather than wall time.
func settle(max_frames: int):
	for i in 12: await process_frame
	var n := 0
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and n < max_frames:
		await process_frame
		n += 1
	for i in 24: await process_frame

func hide_vehicles():
	var crowd := root.get_node_or_null("Crowd")
	if crowd:
		for nm in ["traffic", "trolley", "pedicab"]:
			var n = crowd.get(nm)
			if n is Node3D: (n as Node3D).visible = false
	_parked_hidden = 0
	for n in root.find_children("parked_*", "MultiMeshInstance3D", true, false):
		(n as Node3D).visible = false
		_parked_hidden += 1

func run():
	var out := ""
	var only := ""
	var quality := "High"
	var msaa := Viewport.MSAA_4X
	var png := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
		if a.begins_with("--quality="): quality = a.trim_prefix("--quality=")
		if a.begins_with("--msaa="): msaa = int(a.trim_prefix("--msaa="))
		if a == "--png": png = true
	DirAccess.make_dir_recursive_absolute(out)
	print("LOADING start quality=%s msaa=%d only=%s out=%s" % [quality, msaa, only, out])
	load("res://world/env.gd").save_quality(quality)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	RenderingServer.frame_pre_draw.connect(func():
		for l in root.find_children("*", "CanvasLayer", true, false): l.visible = false)
	host.env.load_state({"season": "summer", "hour": 15.0, "frozen": true})
	w = host.get_node("World")
	host.save.owned = ["bike"]
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	w.stream_focus = Vector2(0.0, 95.0)
	w.stream([Vector2(0.0, 95.0)])
	await settle(400)
	var vp := SubViewport.new()
	vp.world_3d = root.world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = msaa
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_debanding = true
	vp.positional_shadow_atlas_size = root.positional_shadow_atlas_size
	vp.mesh_lod_threshold = 1.0
	vp.scaling_3d_scale = 1.0
	host.add_child(vp)
	var cam := Camera3D.new()
	cam.far = 4000.0
	vp.add_child(cam)
	var crowd: Node = root.get_node_or_null("Crowd")
	var t0 := Time.get_ticks_msec()
	for s0 in shots():
		var nm: String = s0[0]
		if only != "" and not Array(only.split(",")).has(nm): continue
		# first position resolves from the streamed world, so stream the pose before evaluating eye/look
		var e_pre: Vector3 = s0[1].call()
		w.stream_focus = Vector2(e_pre.x, e_pre.z)
		p.global_position = e_pre
		w.stream([Vector2(e_pre.x, e_pre.z)])
		await settle(400)
		var eye: Vector3 = s0[1].call()
		var look: Vector3 = s0[2].call()
		vp.size = s0[5]
		cam.fov = s0[4]
		host.env.load_state({"season": "summer", "hour": float(s0[3]), "frozen": true})
		p.global_position = eye
		cam.global_transform = Transform3D(Basis(), eye).looking_at(look, Vector3.UP)
		cam.make_current()
		await settle(400)
		# The shipped stills predate the crowd's SPAWN_MIN (agents now appear only 130 m out). Clear, then fill the ring
		# so the postcard keeps its people; the fill places a share of them within the camera's fine radius.
		if crowd and crowd.has_method("clear"):
			crowd.clear()
		if crowd and crowd.has_method("census"):
			crowd.census(true)
		for i in 60: await process_frame  # crowds take their visuals; lamps / string lights switch on at dusk
		if crowd:
			var near_n: int = crowd.agents.filter(func(a): return (a.xz as Vector2).distance_to(Vector2(eye.x, eye.z)) < 64.0).size()
			var with_node: int = crowd.agents.filter(func(a): return a.node != null).size()
			var pl = crowd.get("player")
			var near_d := 99999.0
			for a in crowd.agents: near_d = minf(near_d, (a.xz as Vector2).distance_to(Vector2(eye.x, eye.z)))
			print("LOADING crowd agents=%d near64=%d with_node=%d nearest=%.1f crowd_player=%s me=%s" % [crowd.agents.size(), near_n, with_node, near_d, pl.global_position if pl else "null", (host.me().global_position if host.me() else "null")])
		hide_vehicles()
		for i in 4: await process_frame
		hide_vehicles()
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if png: img.save_png(out.path_join("b40_%s.png" % nm))
		else: img.save_jpg(out.path_join("b40_%s.jpg" % nm), 0.88)
		print("LOADING STILL %s hour=%.2f eye=%s look=%s hidden_parked=%d t=%d s" % [nm, float(s0[3]), eye, look, _parked_hidden, (Time.get_ticks_msec() - t0) / 1000])
	print("LOADING DONE")
	quit(0)
