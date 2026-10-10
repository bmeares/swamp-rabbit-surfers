extends SceneTree
# b48 (implementer C): before / after stills of the N Main / N Academy St junction, the building slot at (385, -977) and the
# on-foot sidewalk guide chevrons (plus one riding frame for comparison). Offscreen SubViewport, HUD hidden.
# Godot --path game --rendering-driver metal -s res://../tools/render_b48_junction.gd -- --out=/abs/dir [--only=a,b]
var host: Node
var w: Node
var vp: SubViewport
var cam: Camera3D
var out := ""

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

func shots() -> Array:
	var J := Vector2(453.5, -1299.4)
	return [
		["jn_drone", A(486.0, -1262.0, 30.0), A(J.x, J.y, 0.0), 60.0],
		["jn_top", A(J.x + 2.0, J.y + 14.0, 55.0), A(J.x, J.y - 2.0, 0.0), 60.0],
		["jn_main", E(441.0, -1262.0, 1.7), E(J.x, J.y, 0.5), 65.0],
		["jn_academy_w", E(410.0, -1313.0, 1.7), E(J.x, J.y, 0.5), 65.0],
		["jn_academy_e", E(492.0, -1281.0, 1.7), E(J.x, J.y, 0.5), 65.0],
		["slot_drone", A(410.0, -950.0, 26.0), A(385.0, -977.0, 4.0), 55.0],
		["slot_street", E(392.0, -1000.0, 1.7), E(385.0, -977.0, 2.0), 65.0],
	]

func shoot(name: String):
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_jpg(out.path_join("%s.jpg" % name), 0.9)
	print("B48 STILL ", name)

func g(xz: Vector2) -> Vector3:
	return host.ground(xz)

# The rider walks (or rides) a route at speed; the guide's chevrons are driven frame by frame as in play.
func arrows(tag: String, start: Vector2, goal: Vector2, walk: bool):
	var guide = host.lifestyle.guide
	var p = host.me()
	p.mode = "walk" if walk else "bike"
	guide.set_process(false)
	guide.arrows.clear()
	guide._arrow_ver = -1
	guide._arrow_k = 0.55 if walk else 1.0
	guide.target = g(goal)
	var road = guide.road
	road.destination = Vector2(1e6, 1e6)
	var pos := start
	w.stream_focus = start
	w.stream([start])
	p.global_position = g(start)
	await settle(16)
	if is_instance_valid(guide.road_arrows): guide.road_arrows.visible = true
	var dt := 1.0 / 60.0
	var speed := 1.6 if walk else 6.0
	for f in 420:
		road.update(pos, goal, dt)
		var dir := (goal - pos).normalized()
		if road.ready and road.path.size() > 1:
			var aim: Vector2 = road.sample(road.progress + 4.0, 3.0)[0]
			pos = pos.move_toward(aim, speed * dt)
			dir = road.sample(road.progress, 3.0)[1]
		p.global_position = g(pos)
		guide._tick_arrows(dt, pos)
		var back := 4.2 if walk else 6.0
		var up := 2.1 if walk else 3.0
		cam.global_transform = Transform3D(Basis.looking_at(Vector3(dir.x, -0.32, dir.y), Vector3.UP), g(pos - dir * back) + Vector3.UP * up)
		await process_frame
		if f == 300 or f == 419:
			await shoot("%s_%d" % [tag, f])
	if walk and not guide.arrows.is_empty():  # a walker's eye on the sidewalk, a few metres behind the nearest chevron
		var near: Dictionary = guide.arrows[0]
		for ar in guide.arrows:
			if float(ar.s) < float(near.s): near = ar
		var ap: Vector3 = near.pos
		var ad: Vector2 = road.sample(float(near.s), 3.0)[1]
		var eye := g(Vector2(ap.x, ap.z) - ad * 4.5) + Vector3.UP * 1.9
		cam.global_transform = Transform3D(Basis(), eye).looking_at(ap + Vector3(ad.x, 0.0, ad.y) * 6.0, Vector3.UP)
		await shoot("%s_side" % tag)
	var d2: Vector2 = road.sample(road.progress, 3.0)[1]
	cam.global_transform = Transform3D(Basis.looking_at(Vector3(d2.x, -0.9, d2.y), Vector3.UP), g(pos - d2 * 3.0) + Vector3.UP * 9.0)
	await shoot("%s_high" % tag)

func run():
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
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
	RenderingServer.frame_pre_draw.connect(func():
		for l in root.find_children("*", "CanvasLayer", true, false):
			l.visible = false
			if l.get("beacon") is Node3D: (l.beacon as Node3D).visible = false)
	host.env.load_state({"season": "summer", "hour": 13.0, "frozen": true})
	w = host.get_node("World")
	var p: Node3D = host.me()
	p.set_physics_process(false)
	if p.get("visual"): p.visual.visible = false
	vp = SubViewport.new()
	vp.world_3d = root.world_3d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	vp.use_debanding = true
	vp.size = Vector2i(1600, 1000)
	host.add_child(vp)
	cam = Camera3D.new()
	cam.far = 4000.0
	vp.add_child(cam)
	for s in shots():
		if only != "" and not s[0] in only.split(","): continue
		var e0: Vector3 = s[1]
		w.stream_focus = Vector2(e0.x, e0.z)
		p.global_position = e0
		w.stream([Vector2(e0.x, e0.z)])
		await settle(16)
		var s2: Array = shots().filter(func(x): return x[0] == s[0])[0]
		cam.fov = s2[3]
		cam.global_transform = Transform3D(Basis(), s2[1]).looking_at(s2[2], Vector3.UP)
		cam.make_current()
		await settle(6)
		for i in 60: await process_frame
		await shoot(s[0])
	if only == "" or "arrows" in only:
		await arrows("walk_main", Vector2(186.0, -560.0), Vector2(96.6, -212.3), true)
		await arrows("walk_washington", Vector2(212.0, -582.0), Vector2(340.0, -534.0), true)
		await arrows("ride_main", Vector2(186.0, -560.0), Vector2(96.6, -212.3), false)
	print("B48 DONE")
	quit(0)
