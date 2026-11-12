extends SceneTree
# b93 root-cause probe (read-only): what is actually drawn over the Reedy at the S Main arch, RiverPlace and the Unity
# Park crossing. Boots the real Story world (as tools/render_b93_world_tour.gd), then for sample points along each
# stretch prints every drawn surface in that column: the builder's terrain.height, Terrain3D's own height, every
# MeshInstance3D triangle over the point (node path, y, visible, range, layers, material), and the physics hit; and
# renders the same view four ways: as shipped, terrain hidden, water raised 3 m, everything but water+terrain hidden.
#   python3 tools/render_b93_cup_ui.py tools/probe_b93_river.gd build/b93/root-cause/river/probe --display=:241
var host: Node
var world: Node
var rider: Node3D
var out := "/tmp/srs-b93-river-probe"
var lines: Array = []
func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < deadline: await process_frame
	return test.call()
func gy(xz: Vector2) -> float:
	var p: Vector3 = host.ground(xz)
	return p.y if is_finite(p.y) else 0.0
func say(text: String):
	print(text); lines.append(text)
func stream(xz: Vector2, radius := 80.0):
	var began := Time.get_ticks_msec()
	rider.global_position = Vector3(xz.x, gy(xz) + .1, xz.y)
	world.terrain.stream(xz); world.stream_focus = xz
	# The game's own readiness (main.teleport): ring_progress == 1 (every tile in the ring finished, none in progress).
	# A 30-40 s cap released the first probe / the tour mid-tile under llvmpipe: the tile's river mesh was not committed yet.
	var ready := false
	var last_note := 0
	while Time.get_ticks_msec() - began < 400000:
		world.pump_budget_ms = 500.0; world.terrain.stream(xz); world.stream([xz]); await frames(2)  # (llvmpipe: 2-4 frames a second; the game pumps tiles per frame)
		if Time.get_ticks_msec() - began > 2500 and world.ring_progress(xz, radius, false) >= .999 and world._cm_jobs.is_empty():  # tiles (a landmark glb that never loads must not hold the probe)
			ready = true; break
		if Time.get_ticks_msec() - last_note > 20000:  # what the tile pump is on (is a tile stuck, or slow under llvmpipe?)
			last_note = Time.get_ticks_msec()
			var c: Dictionary = world._cur
			var waits := []
			for j: Dictionary in world._cm_jobs.values(): waits.append("%s stage=%s task=%s done=%s" % [j.key, j.stage, j.task, WorkerThreadPool.is_task_completed(j.task) if j.task >= 0 else "-"])
			say("PROBE pump t=%d ring=%.2f cur=%s item=%d/%d method=%s queue=%d cm_jobs=%d %s fps=%.1f pump_spent=%s" % [(Time.get_ticks_msec() - began) / 1000, world.ring_progress(xz, radius, false), c.get("k", "-"), c.get("i", -1), c.get("items", []).size(),
				c.items[c.i].get_method() if not c.is_empty() and c.i < c.items.size() else "-", world._queue.size(), world._cm_jobs.size(), waits.slice(0, 4), Engine.get_frames_per_second(), world._pump_spent])
	world.pump_budget_ms = world.STREAM_BUDGET_MS
	say("PROBE stream (%.0f,%.0f) ready=%s ms=%d" % [xz.x, xz.y, ready, Time.get_ticks_msec() - began])
	world._dt_stream([xz], true)
	world.update_colliders([Vector3(xz.x, 0, xz.y)])
	for i in 4: await physics_frame
	await frames(4)
func shoot(name: String, eye: Vector3, target: Vector3):
	var cam := Camera3D.new(); host.add_child(cam); cam.fov = 60; cam.far = 4000; cam.global_position = eye
	cam.look_at(target, Vector3.UP if absf((target - eye).normalized().y) < .98 else Vector3.FORWARD)
	cam.make_current(); root.canvas_cull_mask = 0
	for n in host.find_children("*", "CanvasLayer", true, false): n.visible = false
	await frames(4); await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png")); cam.queue_free()
# Every MeshInstance3D triangle over xz: [y, path, visible, begin, end, layers, material]
func column(xz: Vector2) -> Array:
	var hits := []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_inside_tree(): continue
		var xf := mi.global_transform
		var box: AABB = xf * mi.get_aabb()
		if xz.x < box.position.x or xz.x > box.end.x or xz.y < box.position.z or xz.y > box.end.z or box.size.x > 3000: continue
		var faces: PackedVector3Array = mi.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var a := xf * faces[i]; var b := xf * faces[i + 1]; var c := xf * faces[i + 2]
			var a2 := Vector2(a.x, a.z); var b2 := Vector2(b.x, b.z); var c2 := Vector2(c.x, c.z)
			var area := (b2 - a2).cross(c2 - a2)
			if absf(area) < 1e-8: continue
			var wb := (xz - a2).cross(c2 - a2) / area; var wc := (b2 - a2).cross(xz - a2) / area
			if wb >= 0 and wc >= 0 and wb + wc <= 1.0:
				var y := a.y * (1 - wb - wc) + b.y * wb + c.y * wc
				var mat: Material = mi.material_override if mi.material_override else mi.mesh.surface_get_material(0)
				var m := "none"
				if mat is ShaderMaterial and mat.shader: m = mat.shader.resource_path.get_file()
				elif mat: m = mat.get_class()
				hits.append([snappedf(y, .01), str(mi.get_path()).right(70), mi.is_visible_in_tree(), mi.visibility_range_begin, mi.visibility_range_end, mi.layers, m])
	hits.sort_custom(func(p, q): return p[0] > q[0])
	return hits
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.trim_prefix("--only=")
	if DisplayServer.get_name() == "headless": quit(77); return
	DirAccess.make_dir_recursive_absolute(out)
	load("res://ui/display_prefs.gd").write("fullscreen", false); load("res://world/env.gd").save_quality("High")
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED; root.size = Vector2i(1280, 800); DisplayServer.window_set_size(root.size)
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-probe.json"; root.add_child(host); await frames(2)
	host.save.free_play = true; host.save.new_slot = false; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]
	await host.begin(false)
	if not await until(func(): return host.world_ready and host.me() != null and host.content != null, 240): print("PROBE FAIL boot"); quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(13); host.env.frozen = true; host.lifestyle.director.set_process(false)
	world = host.get_node("World")
	rider = host.me(); rider.set_physics_process(false)
	var T = world.terrain
	say("PROBE terrain t3d=%s web=%s use_terrain3d=%s" % [T.t3d != null, T._web != null, T.use_terrain3d])
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	# stretches: [name, river line, first vertex, last vertex, view heading]
	for st: Array in [["arch", 16, 19, 21, 0.15], ["unity", 0, 6, 8, PI * .75], ["academy", 16, 3, 5, PI * .5], ["cleveland", 16, 82, 84, 0.0]]:
		if only != "" and not st[0].contains(only): continue
		var line: Array = wj.river[st[1]]
		var pts := PackedVector2Array()
		for i in range(st[2], st[3] + 1): pts.append(Vector2(line[i][0], line[i][1]))
		var mid := pts[0].lerp(pts[pts.size() - 1], .5)
		await stream(mid, 100.0)
		var tk: Vector2i = world._tkey(mid)
		var tile: Node = world._tile(tk)
		say("PROBE %s tile %s built=%s children=%d river children=%s sts river keys=%s cm jobs=%s cur=%s later=%s cache_dir=%s cache_man=%s" % [st[0], tk, world._built.has(tk), tile.get_child_count(),
			tile.get_children().filter(func(c): return str(c.name).begins_with("river")).map(func(c): return str(c.name) + ("" if c.visible else "(hidden)")),
			world.sts.keys().filter(func(k): return str(k).begins_with("river")), world._cm_jobs.values().map(func(j): return j.key).filter(func(k): return str(k).begins_with("river")),
			world._cur.get("k", "-"), world._later.get(tk, []).map(func(f): return f.get_method() + ("/" + str(world._passes[f.get_bound_arguments()[0]][0]) if f.get_method() == "_ribbon_emit" else "")).filter(func(s): return s.contains("river")),
			world._cache_dir, world._cache_man.get(tk, []).map(func(l): return l[0])])
		var water_nodes := []
		for i in pts.size() - 1:
			var a := pts[i]; var b := pts[i + 1]; var n := (b - a).normalized().orthogonal()
			var steps := maxi(2, int(a.distance_to(b) / 12.0))
			for k in steps + 1:
				var c := a.lerp(b, float(k) / steps)
				for off in [0.0, 5.0, -5.0]:
					var q: Vector2 = c + n * off
					var th: float = T.height(q.x, q.y)
					var t3: float = T.t3d.data.get_height(Vector3(q.x, 0, q.y)) if T.t3d else NAN
					var hit := root.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, 60, q.y), Vector3(q.x, -30, q.y)))
					var lvl: float = world.river_water_y(a, b, q)
					say("PROBE %s q=(%.1f,%.1f) off=%+.0f terrain.height=%.2f t3d=%.2f builder_water=%.2f cut=%s in_falls=%s upstream=%s phys=%s" % [st[0], q.x, q.y, off, th, t3, lvl,
						world.river_piece_cut(a, b, q, 2.0), world._in_falls(q), world._falls_upstream_bank(q), ("%.2f %s" % [hit.position.y, str(hit.collider.get_path()).right(40)]) if hit else "none"])
					for h in column(q).slice(0, 7):
						say("PROBE    mesh y=%.2f %s vis=%s range=%s..%s layers=%s mat=%s" % h)
		await shoot(st[0] + "-1-shipped", Vector3(mid.x, gy(mid) + 45, mid.y + 55), Vector3(mid.x, gy(mid), mid.y))
		if T.t3d:
			T.t3d.visible = false
			await shoot(st[0] + "-2-terrain-hidden", Vector3(mid.x, gy(mid) + 45, mid.y + 55), Vector3(mid.x, gy(mid), mid.y))
			T.t3d.visible = true
		for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
			var nm := str(mi.name)
			if (nm.begins_with("river") or nm.contains("Reedy") or nm.contains("water")) and mi.global_position.distance_to(Vector3(mid.x, 0, mid.y)) < 2000:
				water_nodes.append(mi)
		say("PROBE %s water-ish nodes: %s" % [st[0], water_nodes.map(func(m): return str(m.name)).slice(0, 30)])
		for mi in water_nodes: mi.position.y += 3.0
		await shoot(st[0] + "-3-water-raised-3m", Vector3(mid.x, gy(mid) + 45, mid.y + 55), Vector3(mid.x, gy(mid), mid.y))
		for mi in water_nodes: mi.position.y -= 3.0
		var dirv := (pts[pts.size() - 1] - pts[0]).normalized()
		await shoot(st[0] + "-4-low-along", Vector3(mid.x - dirv.x * 34.0, gy(mid) + 16, mid.y - dirv.y * 34.0), Vector3(mid.x + dirv.x * 10.0, gy(mid), mid.y + dirv.y * 10.0))
		await shoot(st[0] + "-5-low-back", Vector3(mid.x + dirv.x * 46.0, gy(mid) + 14, mid.y + dirv.y * 46.0), Vector3(mid.x, gy(mid), mid.y))
	FileAccess.open(out.path_join("probe.txt"), FileAccess.WRITE).store_string("\n".join(lines) + "\n")
	print("PROBE_DONE")
	host.free(); await frames()
	quit(0)
