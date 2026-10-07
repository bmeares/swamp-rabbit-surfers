extends SceneTree
# b39 WORLD probe: what is under the SRT at the spots check_b39_world flags (read-only, headless).
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/probe_b39_srt.gd -- --at=x,z;x,z
var host: Node
var w: Node
func _initialize(): call_deferred("run")
func run():
	var pts := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			for t in a.trim_prefix("--at=").split(";"):
				var v := t.split(",")
				pts.append(Vector2(float(v[0]), float(v[1])))
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var space := root.get_world_3d().direct_space_state
	for p: Vector2 in pts:
		await host.teleport(host.ground(p), false)
		host.me().set_physics_process(false)
		var tt := Time.get_ticks_msec() + 20000
		for i in 10: await physics_frame
		while Time.get_ticks_msec() < tt and w.ring_progress(p, 60.0, false) < 1.0: await process_frame
		for i in 6: await physics_frame
		var fl := Vector3.ZERO
		if w.falls != null: fl = w.falls.affine_inverse() * Vector3(p.x, 0, p.y)
		print("PROBE at %s in_falls=%s falls_local=(%.1f, %.1f) surf=%.2f under=%.2f terrain=%.2f falls_y=%s" % [p, w._in_falls(p), fl.x, fl.z,
			w.surface_y(p), w.surface_y(p, true), w.terrain.height(p.x, p.y), w.falls_y(p, true) if not w._falls_h.is_empty() else "-"])
		for dz in range(-2, 3):
			var row := ""
			for dx in range(-2, 3):
				var q := p + Vector2(dx, dz)
				var hits := []
				var ex: Array[RID] = []
				for k in 3:
					var rq := PhysicsRayQueryParameters3D.create(Vector3(q.x, 40.0, q.y), Vector3(q.x, -60.0, q.y))
					rq.exclude = ex
					var h := space.intersect_ray(rq)
					if h.is_empty(): break
					hits.append("%.2f:%s" % [h.position.y, str(h.collider.name).left(18) if h.collider else "?"])
					ex.append(h.rid)
				row += " [%s]" % ",".join(hits)
			print("PROBE   dz=%+d%s" % [dz, row])
	quit(0)
