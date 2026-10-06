extends SceneTree
# b38 DISTRICT: stage every district crew scene at the site sign with the site presentation on, and report what stands
# between the camera / rider / speaker (hoarding, signs, other colliders). Stills with --render.
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://district/tests/probe_b38_scenes.gd [-- --render --out=/abs/dir --only=district:tree_planting]
var main: Node
var p: Node3D
var dist: Node
var render := false
var out := "/tmp/b38_district"
var only := ""
var stage := false
var fails := 0
var passes := 0

func _initialize(): call_deferred("run")

func check(ok: bool, label: String):
	print("B38D ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: fails += 1

func secs(t: float):
	var end := Time.get_ticks_msec() + t * 1000.0
	while Time.get_ticks_msec() < end: await process_frame

func settle(t := 3.0):
	await secs(t)
	var wb: Node = main.get_node_or_null("World")
	var t2 := Time.get_ticks_msec() + 20000
	while wb and wb.has_method("stream_pending") and wb.stream_pending() > 0 and Time.get_ticks_msec() < t2:
		await process_frame

func hit_name(h: Dictionary) -> String:
	if h.is_empty(): return ""
	var c = h.collider
	return "%s/%s@%s" % [str(c.get_parent().name) if c.get_parent() else "", str(c.name), str((h.position as Vector3).snapped(Vector3.ONE * 0.1))]

func run():
	for a in OS.get_cmdline_user_args():
		if a == "--render": render = true
		elif a.begins_with("--out="): out = a.trim_prefix("--out=")
		elif a == "--stage": stage = true
		elif a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	root.disable_3d = false
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 720))
		root.size = Vector2i(1280, 720)
	p = main.me()
	main.env.frozen = true
	main.env.set_hour(14.5)
	main.env.set_season("fall")
	main.save.free_play = false
	main.econ[1] = main.save
	dist = get_first_node_in_group("district")
	var t0 := Time.get_ticks_msec()
	while not dist._ready_world and Time.get_ticks_msec() - t0 < 30000: await process_frame
	dist._ensure_site()
	var F = load("res://content/framing.gd")
	var scenes := [["district:groundbreaking", 1, "dig"], ["district:plan_review", 2, "hotel"], ["district:workers_lunch", 3, "homes"], ["district:tree_planting", 4, "park"]]
	var site_at = main.content.place("story:district_site")
	for sc in scenes:
		var id: String = sc[0]
		if only != "" and id not in only.split(","): continue
		main.save.erase("district")
		var d: Dictionary = dist.state()
		d.started = true
		d.stage = sc[2]
		if sc[2] != "clear":
			for pl in dist.poles: d.done[pl.id] = true
			for k in dist.kiosks: d.done[k.id] = true
			for o in dist.olds: d.done[o.id] = true
			for pa in dist.patches: d.done[pa.id] = true
			for g in dist.data.garage.sections: d.dig[g.id] = 1.0
		main.save.done = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
		main.save.story_completed = main.save.done.duplicate()
		main.save.quests = {"q_knox_district": {"step": int(sc[1]), "n": 0.0, "v": 36}}
		main._ensure_cutscenes()
		var cs = main.cutscenes
		main.save.get_or_add("cutscenes_seen", []).erase(id)
		dist.refresh_world()
		await main.teleport(site_at)
		await settle(6.0)
		dist.refresh_world()
		await secs(0.5)
		print("B38D scene ", id, " pres=", dist.view.pres, " rider=", p.global_position, " sign=", dist.sign_xz())
		for cshape in dist.view.body.get_children():
			var bx: Vector3 = (cshape as CollisionShape3D).global_position
			if Vector2(bx.x, bx.z).distance_to(Vector2(p.global_position.x, p.global_position.z)) < 22.0:
				print("B38D   collider ", cshape.name, " pos=", bx.snapped(Vector3.ONE * 0.1), " size=", (cshape.shape as BoxShape3D).size.snapped(Vector3.ONE * 0.1), " yaw=", snappedf(rad_to_deg(cshape.global_rotation.y), 1.0))
		if stage: print("B38D staged: ", dist.stage_scene_rider(), " rider=", p.global_position)
		cs.framing_log.clear()
		cs.play(id, Callable(), true)
		var t1 := Time.get_ticks_msec()
		while not cs.active() and Time.get_ticks_msec() - t1 < 8000: await process_frame
		var seen := -2
		var guard := 0
		var space = p.get_world_3d().direct_space_state
		while cs.active() and guard < 3000:
			guard += 1
			await process_frame
			if cs.view and cs.line_i != seen and cs.phase == "world":
				seen = cs.line_i
				for i in 30: await process_frame
				var ex := [p.get_rid()]
				var rep := []
				var cam_o: Vector3 = cs.cam.global_position
				for aid in cs.actors:
					var a: Node3D = cs.actors[aid]
					var head: Vector3 = a.global_position + Vector3.UP * 1.65
					var q := PhysicsRayQueryParameters3D.create(cam_o, head)
					q.exclude = ex
					var h := space.intersect_ray(q)
					var q2 := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 1.5, head)
					q2.exclude = ex
					var h2 := space.intersect_ray(q2)
					rep.append("%s cam->head:%s rider->head:%s" % [aid, hit_name(h) if not h.is_empty() else "clear", hit_name(h2) if not h2.is_empty() else "clear"])
				var speaker := str(cs.framing_log[-1].speaker) if not cs.framing_log.is_empty() else ""
				var blocked: Array = rep.filter(func(s: String): return not s.ends_with("clear") or "cam->head:clear" not in s)
				print("B38D   ", id, " line ", seen, " speaker=", speaker, " cam=", cam_o, " :: ", " | ".join(rep))
				var sp_rep: String = ""
				for r in rep:
					if r.begins_with(speaker + " "): sp_rep = r
				check(sp_rep != "" and "cam->head:clear" in sp_rep and "rider->head:clear" in sp_rep, "%s line %d: nothing between camera, rider and %s (%s)" % [id, seen, speaker, sp_rep])
				if render:
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(out.path_join("%s_%02d_%s.png" % [id.replace(":", "_"), seen, speaker]))
				cs.view.advanced.emit()
		await secs(1.0)
	print("B38D DONE passes=%d fails=%d" % [passes, fails])
	quit(1 if fails > 0 else 0)
