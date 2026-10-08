extends SceneTree
# b40 TRAIL2 probe (read-only, headless): the trail bed / raster / Terrain3D collider at given points, every collider
# stacked over them (full node path, owner, shape), and what a rider-height box meets.
#   godot --headless --path game -s res://../tools/probe_b40_trail2.gd -- --at=x,z;x,z [--ring=r]
var host: Node
var w: Node
func _initialize(): call_deferred("run")

func _desc(c) -> String:
	if not c is Node: return "?"
	var n: Node = c
	var o := n.owner
	var s := "%s (%s)" % [str(n.get_path()), n.get_class()]
	if o: s += " owner=%s" % str(o.get_path())
	var par := n.get_parent()
	if par: s += " parent=%s(%s)" % [par.name, par.get_class()]
	for m in n.get_meta_list(): s += " meta.%s=%s" % [m, str(n.get_meta(m)).left(60)]
	return s

func run():
	var pts := []
	var ring := 0.0
	var arg_dump := ""
	var dumps := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			for t in a.trim_prefix("--at=").split(";"):
				var v := t.split(",")
				pts.append(Vector2(float(v[0]), float(v[1])))
		if a.begins_with("--ring="): ring = float(a.get_slice("=", 1))
		if a.begins_with("--dump="): arg_dump = a.get_slice("=", 1)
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
	var me: Node3D = host.me()
	print("T2STATS srt_level=%s lm_pad_px=%s hampton_water_tower=%s" % [str(w.stats.get("srt_level")), str(w.stats.get("lm_pad_px")), str(w.stats.get("hampton_water_tower"))])
	for a in OS.get_cmdline_user_args():  # --pad=ox,oz,a(deg, Basis(UP, a)): raster heights over Hampton's 110 x 164 m pad, 10 m grid
		if a.begins_with("--pad="):
			var v := a.trim_prefix("--pad=").split(",")
			var xf := Transform3D(Basis(Vector3.UP, deg_to_rad(float(v[2]))), Vector3(float(v[0]), 0, float(v[1])))
			for lz in range(-82, 83, 10):
				var row := []
				for lx in range(-58, 53, 10):
					var q: Vector3 = xf * Vector3(lx, 0, lz)
					row.append("%6.1f" % w.terrain.height(q.x, q.z))
				print("T2PAD z=%4d %s" % [lz, " ".join(row)])
	for p0: Vector2 in pts:
		await host.teleport(host.ground(p0), false)
		me.set_physics_process(false)
		w.stream_focus = p0
		var tt := Time.get_ticks_msec() + 20000
		for i in 10: await physics_frame
		while Time.get_ticks_msec() < tt and w.ring_progress(p0, 120.0, true) < 1.0: await process_frame
		for i in 6: await physics_frame
		var plist := [p0]
		if ring > 0.0:
			for k in 8: plist.append(p0 + Vector2.from_angle(k * TAU / 8.0) * ring)
		for p: Vector2 in plist:
			var th: float = w.terrain.height(p.x, p.y)
			var gh: float = w.terrain._grid_height(p.x, p.y)
			var hits := []
			var ex: Array[RID] = [me.get_rid()]
			for k in 5:
				var rq := PhysicsRayQueryParameters3D.create(Vector3(p.x, th + 40.0, p.y), Vector3(p.x, th - 40.0, p.y))
				rq.exclude = ex
				rq.hit_back_faces = true
				var h := space.intersect_ray(rq)
				if h.is_empty(): break
				hits.append("%+.2f:%s" % [h.position.y - th, str(h.collider.get_path()).right(70) if h.collider else "?"])
				ex.append(h.rid)
			for e in w._bench_segs:
				var ea: Vector2 = e[0]
				var eb: Vector2 = e[1]
				var tt2 := clampf((p - ea).dot(eb - ea) / maxf((eb - ea).length_squared(), 1e-6), 0.0, 1.0)
				if p.distance_to(ea.lerp(eb, tt2)) <= float(e[4]) + 0.5:
					print("T2BENCH (%.1f,%.1f) seg %s-%s y %.2f-%.2f hw %.2f core=%s steps=%s d=%.2f" % [p.x, p.y, ea, eb, e[2], e[3], e[4], str(e[5]), str(e[7]) if e.size() > 7 else "-", p.distance_to(ea.lerp(eb, tt2))])
			var t3h := NAN
			if w.terrain.t3d and w.terrain.t3d.data: t3h = w.terrain.t3d.data.get_height(Vector3(p.x, 0, p.y))
			print("T2P (%.1f,%.1f) height=%.2f grid=%.2f t3d=%.2f surf=%+.2f under=%+.2f ground=%+.2f groundU=%+.2f lift=%.2f falls=%s berm=%s found_cells=%d | %s" % [p.x, p.y, th, gh, t3h,
				w.surface_y(p) - th, w.surface_y(p, true) - th, w.ground_y(p) - th, w.ground_y(p, true) - th, w.lift_at(p),
				str(w._in_falls(p)), str(w._berm_rect.has_point(p)), w.terrain._foundation_cells.size(), ", ".join(hits)])
		var bq := PhysicsShapeQueryParameters3D.new()
		var bx := BoxShape3D.new(); bx.size = Vector3(3.0, 1.4, 3.0); bq.shape = bx
		bq.transform = Transform3D(Basis(), Vector3(p0.x, w.surface_y(p0, true) + w.lift_at(p0) + 1.15, p0.y))
		bq.exclude = [me.get_rid()]
		for h in space.intersect_shape(bq, 8):
			var sh = PhysicsServer3D.body_get_shape(h.rid, h.shape)
			var sxf: Transform3D = (PhysicsServer3D.body_get_state(h.rid, PhysicsServer3D.BODY_STATE_TRANSFORM) as Transform3D) * PhysicsServer3D.body_get_shape_transform(h.rid, h.shape)
			var data = PhysicsServer3D.shape_get_data(sh)
			if data is Dictionary and data.has("faces"): data = data.faces
			var ds := str(data) if not data is PackedVector3Array else "faces %d" % (data as PackedVector3Array).size()
			print("T2P   box hit shape#%d type=%d at %s data=%s | %s" % [h.shape, PhysicsServer3D.shape_get_type(sh), sxf.origin, ds.left(120), _desc(h.collider)])
			if data is PackedVector3Array and arg_dump != "":
				var wf := []
				for q in (data as PackedVector3Array):
					var wq := sxf * q
					wf.append([wq.x, wq.y, wq.z])
				dumps[str(h.collider.get_path())] = wf
			if data is PackedVector3Array and (data as PackedVector3Array).size() < 400:
				var near := []
				var fv: PackedVector3Array = data
				for q in fv:
					var wq := sxf * q
					if Vector2(wq.x, wq.z).distance_to(p0) < 4.0: near.append("(%.1f,%.1f,%.1f)" % [wq.x, wq.y, wq.z])
				print("T2P     faces near: ", " ".join(near.slice(0, 24)))
	if arg_dump != "":
		var f := FileAccess.open(arg_dump, FileAccess.WRITE)
		f.store_string(JSON.stringify(dumps))
	quit(0)
