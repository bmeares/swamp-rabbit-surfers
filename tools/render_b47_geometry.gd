extends SceneTree
# b47 GEOMETRY: before / after stills of the Main St building glitches tools/audit_geometry.gd found (a copy of
# tools/render_b47_court.gd; the before is rendered from a copy without the fixes). Offscreen SubViewport, HUD hidden.
# Godot --path game --rendering-driver metal -s res://../tools/render_b47_geometry.gd -- --out=/abs/dir --only=name[,name]
#   [--quality=Ultra] [--res=WxH] (overrides the shot's own size) [--hour=H] [--png]
var host: Node
var w: Node

func _initialize(): call_deferred("run")

func settle(secs: float):
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 24: await process_frame

func E(x: float, z: float, up: float) -> Vector3:  # on the street / deck surface
	return Vector3(x, w.surface_y(Vector2(x, z)) + up, z)

func A(x: float, z: float, up: float) -> Vector3:  # above the terrain only (drone / river shots)
	return Vector3(x, w.terrain.height(x, z) + up, z)

func shots() -> Array:
	# [name, eye, look, hour, size, fov (vertical), season]. b47 GEOMETRY (tools/audit_geometry.gd findings): the S Main
	# block west of Main between Court Sq and Washington (City massing dt_p0088_m0416 under the Westin Poinsett and
	# main_st_block hero skins), Wells Fargo Place's skin, M. Judson, and OSM boxes that stood inside City buildings.
	var L := Vector2i(1600, 1000)
	return [
		["msb_street", E(139.0, -398.0, 1.7), E(118.0, -414.0, 9.0), 13.0, L, 60.0, "summer"],
		["msb_north", E(124.0, -368.0, 3.0), E(128.0, -440.0, 9.0), 13.0, L, 55.0, "summer"],
		["msb_high", A(170.0, -372.0, 32.0), A(105.0, -418.0, 16.0), 13.0, L, 55.0, "summer"],
		["msb_court", A(98.0, -384.0, 24.0), A(108.0, -400.0, 12.0), 13.0, L, 60.0, "summer"],
		["wfp_street", E(166.0, -503.0, 1.7), E(190.0, -530.0, 9.0), 13.0, L, 60.0, "summer"],
		["dt128_street", E(168.0, -508.0, 1.7), E(132.0, -518.0, 7.0), 13.0, L, 60.0, "summer"],
		["dt167_street", E(224.0, -622.0, 1.7), E(192.0, -640.0, 10.0), 13.0, L, 60.0, "summer"],
		["dt167_high", A(250.0, -600.0, 45.0), A(170.0, -645.0, 15.0), 13.0, L, 55.0, "summer"],
		["judson_street", E(112.0, -350.0, 1.7), E(86.0, -362.0, 9.0), 13.0, L, 60.0, "summer"],
		["msb_front", E(136.0, -404.0, 1.7), E(122.0, -412.0, 9.0), 13.0, L, 60.0, "summer"],
		["msb_drone", A(150.0, -432.0, 30.0), A(112.0, -404.0, 14.0), 13.0, L, 55.0, "summer"],
		["sf_side", E(152.0, -391.0, 1.7), E(146.0, -402.0, 6.0), 13.0, L, 60.0, "summer"],
		["wfp_main", E(172.0, -515.0, 1.7), E(192.0, -524.0, 10.0), 13.0, L, 60.0, "summer"],
		["wfp_high", A(150.0, -492.0, 36.0), A(205.0, -530.0, 14.0), 13.0, L, 55.0, "summer"],
	]

# A postcard needs people in the frame: the evening's sidewalk walkers that the census put far round the ring are moved
# onto sidewalk lines in view (12-110 m ahead, inside the frame's cone). Only the still is staged; nothing is saved.
func _postcard_crowd(crowd: Node, eye: Vector3, look: Vector3):
	var GEO = load("res://crowd/geo.gd")
	var e := Vector2(eye.x, eye.z)
	var fwd := (Vector2(look.x, look.z) - e).normalized()
	var spots := []
	for li in crowd.lines.sidewalk.size():
		var l: Dictionary = crowd.lines.sidewalk[li]
		if float(l.len) < 15.0: continue
		var st := 0.0
		while st < float(l.len):
			var q: Vector2 = GEO.at(l, st)
			var v := q - e
			var d := v.length()
			if d > 12.0 and d < 110.0 and v.normalized().dot(fwd) > cos(deg_to_rad(30.0)):
				spots.append([li, st])
			st += 3.0
	if spots.is_empty(): return
	var r := RandomNumberGenerator.new()
	r.seed = 4040
	var moved := 0
	for a in crowd.agents:
		if a.cat != "sidewalk" or not a.has("li") or moved >= 70: continue
		if (a.xz as Vector2).distance_to(e) < 110.0: continue
		var sp: Array = spots[r.randi() % spots.size()]
		a.li = sp[0]
		a.s = sp[1] + r.randf_range(-1.0, 1.0)
		a.xz = GEO.at(crowd.lines.sidewalk[sp[0]], a.s)
		moved += 1
	print("T2S postcard crowd moved %d (spots %d)" % [moved, spots.size()])

func run():
	var out := ""
	var only := ""
	var quality := "High"
	var res := Vector2i.ZERO
	var hour := -1.0
	var png := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
		if a.begins_with("--quality="): quality = a.trim_prefix("--quality=")
		if a.begins_with("--res="): res = Vector2i(int(a.trim_prefix("--res=").get_slice("x", 0)), int(a.trim_prefix("--res=").get_slice("x", 1)))
		if a.begins_with("--hour="): hour = float(a.trim_prefix("--hour="))
		if a == "--png": png = true
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality(quality)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	RenderingServer.frame_pre_draw.connect(func():  # the HUD re-shows itself every frame: hide it right before each draw
		for l in root.find_children("*", "CanvasLayer", true, false):
			l.visible = false
			if l.get("road_arrows") is Node3D: (l.road_arrows as Node3D).visible = false  # the mission guide's road arrows / beacon
			if l.get("beacon") is Node3D: (l.beacon as Node3D).visible = false)
	host.env.load_state({"season": "summer", "hour": 15.0, "frozen": true})
	w = host.get_node("World")
	host.save.owned = ["bike"]
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	w.stream_focus = Vector2(0.0, 95.0)
	w.stream([Vector2(0.0, 95.0)])
	await settle(40)
	var vp := SubViewport.new()
	vp.world_3d = root.world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_debanding = true
	vp.positional_shadow_atlas_size = root.positional_shadow_atlas_size
	vp.mesh_lod_threshold = 1.0
	vp.scaling_3d_scale = 1.0
	host.add_child(vp)
	var cam := Camera3D.new()
	cam.far = 4000.0
	vp.add_child(cam)
	var t0 := Time.get_ticks_msec()
	var jobs := []  # [shot name, hour override or -1, file tag]
	for o in only.split(","):
		var nm := o.get_slice("@", 0)
		jobs.append([nm, float(o.get_slice("@", 1)) if "@" in o else hour, o.replace("@", "_h").replace(".", "")])
	if only == "":
		for s0 in shots(): jobs.append([s0[0], hour, s0[0]])
	var crowd: Node = root.get_node_or_null("Crowd")
	for job in jobs:
		var nm: String = job[0]
		var hits: Array = shots().filter(func(x): return x[0] == nm)
		if hits.is_empty():
			print("T2S no shot ", nm)
			continue
		var s0: Array = hits[0]
		var e0: Vector3 = s0[1]
		w.stream_focus = Vector2(e0.x, e0.z)
		p.global_position = e0
		w.stream([Vector2(e0.x, e0.z)])
		await settle(16)
		var s: Array = shots().filter(func(x): return x[0] == nm)[0]  # re-evaluated once the area (decks) has streamed
		var eye: Vector3 = s[1]
		vp.size = res if res != Vector2i.ZERO else s[4]
		cam.fov = s[5]
		var hr: float = float(job[1]) if float(job[1]) >= 0.0 else float(s[3])
		host.env.load_state({"season": s[6] if s.size() > 6 else "summer", "hour": hr, "frozen": true})
		p.global_position = eye
		cam.global_transform = Transform3D(Basis(), eye).looking_at(s[2], Vector3.UP)
		cam.make_current()
		await settle(8)
		if crowd and crowd.has_method("census"):
			crowd.census(true)  # the evening crowd placed at once (as after a teleport)
			if nm.begins_with("ms_"): _postcard_crowd(crowd, eye, s[2])
		for i in 90: await process_frame  # crowds take their visuals and step off, lamps / string lights switch on at dusk
		for n in root.find_children("*", "", true, false):  # the mission guide's road arrows and beacon are HUD, not scenery
			if n.get("road_arrows") is Node3D: (n.road_arrows as Node3D).visible = false
			if n.get("beacon") is Node3D: (n.beacon as Node3D).visible = false
		for i in 4: await process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		if png: img.save_png(out.path_join("%s.png" % job[2]))
		else: img.save_jpg(out.path_join("%s.jpg" % job[2]), 0.88)
		print("T2S STILL %s hour=%.1f eye=%s look=%s size=%s t=%d s" % [job[2], hr, eye, s[2], vp.size, (Time.get_ticks_msec() - t0) / 1000])
	print("T2S DONE")
	quit(0)
