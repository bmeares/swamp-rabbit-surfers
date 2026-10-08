extends SceneTree
# b40 HERO probe: the ground / SRT ribbon profile along a polyline (read-only, headless).
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/probe_b40_profile.gd -- --pts=x,z;x,z;... [--step=1]
var host: Node
var w: Node
func _initialize(): call_deferred("run")
func run():
	var pts := []
	var step := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pts="):
			for t in a.trim_prefix("--pts=").split(";"):
				var v := t.split(",")
				pts.append(Vector2(float(v[0]), float(v[1])))
		if a.begins_with("--step="): step = float(a.trim_prefix("--step="))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	await host.teleport(host.ground(pts[0]), false)
	host.me().set_physics_process(false)
	var tt := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < tt and w.ring_progress(pts[0], 120.0, false) < 1.0: await process_frame
	for i in 20: await physics_frame
	var space := root.get_world_3d().direct_space_state
	var s0 := 0.0
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var L := a.distance_to(b)
		var s := 0.0
		while s <= L:
			var p := a.lerp(b, s / L)
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x + 0.013, 30.0, p.y + 0.017), Vector3(p.x + 0.013, -60.0, p.y + 0.017))
			q.exclude = [host.me().get_rid()]
			var h := space.intersect_ray(q)
			print("PROF s=%6.1f p=(%7.2f,%7.2f) under=%7.2f surf=%7.2f terrain=%7.2f falls_y=%s hit=%s" % [s0 + s, p.x, p.y, w.surface_y(p, true), w.surface_y(p), w.terrain.height(p.x, p.y),
				"%.2f" % w.falls_y(p, true) if not w._falls_h.is_empty() else "-", "%.2f %s" % [h.position.y, str(h.collider.name).left(22)] if not h.is_empty() else "-"])
			s += step
		s0 += L
	quit(0)
