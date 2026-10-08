extends SceneTree
# b40 BRIDGES probe (read-only, headless): heights and stacked colliders along given points.
#   godot --headless --path game -s res://../tools/probe_b40_bridges.gd -- --at=x,z;x,z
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
	for g in w._span_geo: print("SPAN ", g)
	for s in w.span_decks: print("SPANDECK ", s)
	var space := root.get_world_3d().direct_space_state
	var first := true
	for p: Vector2 in pts:
		if first or p.distance_to(Vector2(host.me().global_position.x, host.me().global_position.z)) > 80.0:
			await host.teleport(host.ground(p), false)
			host.me().set_physics_process(false)
			var tt := Time.get_ticks_msec() + 20000
			for i in 10: await physics_frame
			while Time.get_ticks_msec() < tt and w.ring_progress(p, 60.0, false) < 1.0: await process_frame
			for i in 6: await physics_frame
			first = false
		var th: float = w.terrain.height(p.x, p.y)
		var hits := []
		var ex: Array[RID] = []
		for k in 4:
			var rq := PhysicsRayQueryParameters3D.create(Vector3(p.x, th + 30.0, p.y), Vector3(p.x, th - 30.0, p.y))
			rq.exclude = ex
			var h := space.intersect_ray(rq)
			if h.is_empty(): break
			hits.append("%.2f:%s" % [h.position.y - th, str(h.collider.get_parent().name + "/" + h.collider.name).right(40) if h.collider else "?"])
			ex.append(h.rid)
		print("PROBE (%.1f,%.1f) terr=%.2f surf=%+.2f under=%+.2f ground=%+.2f deck_y=%+.2f span_top=%+.2f lift=%.2f hits(rel terr)=[%s]" % [p.x, p.y, th,
			w.surface_y(p) - th, w.surface_y(p, true) - th, w.ground_y(p) - th, w.deck_y(p) - th, w._span_deck_top(p) - th, w.lift_at(p), ", ".join(hits)])
		for k in w.bld_grid:
			for poly: PackedVector2Array in w.bld_grid[k]:
				var r := Rect2(poly[0], Vector2.ZERO)
				for q in poly: r = r.expand(q)
				if r.grow(1.5).has_point(p):
					print("PROBE   footprint near: rect %s verts %d inside=%s" % [r, poly.size(), Geometry2D.is_point_in_polygon(p, poly)])
		var bq := PhysicsShapeQueryParameters3D.new()
		var bx := BoxShape3D.new(); bx.size = Vector3(1.2, 1.4, 1.2); bq.shape = bx
		bq.transform = Transform3D(Basis(), Vector3(p.x, w.surface_y(p, true) + w.lift_at(p) + 1.15, p.y))
		bq.exclude = [host.me().get_rid()]
		for h in space.intersect_shape(bq, 6):
			var hc = h.collider
			var sh = PhysicsServer3D.body_get_shape(h.rid, h.shape) if h.rid.is_valid() else RID()
			print("PROBE   box hit %s shape#%d type=%s xf=%s" % [str(hc.get_parent().name) + "/" + str(hc.name), h.shape, PhysicsServer3D.shape_get_type(sh), PhysicsServer3D.body_get_shape_transform(h.rid, h.shape).origin])
	quit(0)
