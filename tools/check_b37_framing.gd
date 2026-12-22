extends SceneTree
# b37 STORY: automated camera framing check for every world cutscene (pre / post / district scenes) and the finale tour.
# Each world line's camera must pass content/framing.gd: ray camera -> head clear, >= MIN_DIST, not inside or under
# geometry (bridge decks), head inside the frame. The finale tour is checked against under-bridge / in-geometry cameras.
#   Headless:  XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b37_framing.gd
#   Stills:    Godot --path game -s res://../tools/check_b37_framing.gd -- --render --out=/abs/dir [--only=post:q_tima_daycare]
var host: Node
var render := false
var out := ""
var only := ""
var failures := 0
var passes := 0

func check(ok: bool, label: String):
	print("B37F ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func settle(secs: float):
	var w = host.get_node_or_null("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 20: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 20: await process_frame

func where(id: String) -> Variant:
	var c = host.content
	var giver := "knox_white" if id.begins_with("district:") or id.ends_with("q_knox_district") else ""
	if giver == "":
		var q: String = id.trim_prefix("pre:").trim_prefix("post:").trim_prefix("meet:")
		giver = str(c.data.quests.get(q, {}).get("giver", ""))
	var n = c.npcs.get(giver)
	if n and is_instance_valid(n): return n.global_position
	if id.begins_with("district:"): return c.place("story:conference_bowater")
	var home := str(host.cutscenes.npc_rows.get(giver, {}).get("home", ""))
	if home != "":
		var pl = c.place(home)
		if pl is Vector3: return pl
	return null

func run():
	var args := OS.get_cmdline_user_args()
	render = "--render" in args
	for a in args:
		if a.begins_with("--out="): out = a.trim_prefix("--out=")
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	if out == "": out = ProjectSettings.globalize_path("res://../build/b37-framing")
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High" if render else "Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280, 720))
		root.size = Vector2i(1280, 720)
	host.save.free_play = false
	host.env.load_state({"season": "fall", "hour": 14.0, "frozen": true})
	var cs = host._ensure_cutscenes()
	var p = host.me()
	var ids: Array = []
	for id in cs.scenes:
		if cs.scenes[id].has("lines") and (only == "" or id in only.split(",")) and id != "opening": ids.append(id)
	if only != "" and "finale" in only.split(",") and ids.is_empty(): ids = []
	for id in ids:
		var at = where(id)
		if at == null:
			check(false, "%s: no place to stage it" % id)
			continue
		await host.teleport(host.ground(Vector2(at.x, at.z)) + Vector3.ZERO)
		await settle(12)
		p.global_position = (at as Vector3) + Vector3(2.5, 0.2, 2.5)
		await settle(4)
		cs.framing_log.clear()
		cs.play(id, Callable(), true)
		var seen_line := -2
		var guard := 0
		var duplicates := false
		var suppressed_ids := []
		var respawned := false
		while cs.active() and guard < 4000:
			guard += 1
			await process_frame
			if cs.view and cs.line_i != seen_line and cs.phase == "world":
				seen_line = cs.line_i
				if id.contains("knox") and not respawned:
					host.content.spawn_npcs()  # scene must survive the normal resident replacement
					respawned = true
				for actor_id in cs.actors:
					var resident: Node3D = host.content.npcs.get(actor_id)
					if resident and resident != cs.actors[actor_id]:
						if actor_id not in suppressed_ids: suppressed_ids.append(actor_id)
						duplicates = duplicates or resident.is_visible_in_tree()

				if render:
					for i in 60: await process_frame
					await RenderingServer.frame_post_draw
					var sp := str(cs.framing_log[-1].speaker)
					root.get_texture().get_image().save_png(out.path_join("%s_%02d_%s.png" % [id.replace(":", "_"), seen_line, sp]))
				else:
					for i in 12: await process_frame
				cs.view.advanced.emit()
		check(not duplicates, "%s: one visible model per cutscene actor, including resident respawns" % id)
		var restored := true
		for actor_id in suppressed_ids:
			var resident: Node3D = host.content.npcs.get(actor_id)
			restored = restored and resident != null and resident.visible
		check(restored, "%s: residents return when the cutscene ends" % id)
		var bad: Array = cs.framing_log.filter(func(e): return not e.ok)
		check(not cs.framing_log.is_empty() and bad.is_empty(), "%s: %d lines framed, %d failing %s" % [id, cs.framing_log.size(), bad.size(), str(bad.map(func(e): return "%d %s %s" % [e.line, e.speaker, e.why])) if not bad.is_empty() else ""])
		for e in cs.framing_log: print("B37F   ", id, " line ", e.line, " ", e.speaker, " ok=", e.ok, " cam=", e.cam, " head=", e.head)
		for i in 30: await process_frame
	# finale tour: every shot's camera (start and end) must not sit inside or under geometry
	if only == "" or "finale" in only.split(","):
		var sc: Dictionary = cs.scenes.get("finale", {})
		var space = p.get_world_3d().direct_space_state
		for shot in sc.get("tour", []):
			for t in [0.0, 1.0]:
				var look: Array = shot.look
				var tgt := Vector3(float(look[0]), cs._gy(float(look[0]), float(look[1])) + float(look[2]), float(look[1]))
				await host.teleport(host.ground(Vector2(tgt.x, tgt.z)))
				await settle(8)
				var xf: Transform3D = cs.tour_pose(shot, t)
				var F = load("res://content/framing.gd")
				var covered: bool = F.covered(space, xf.origin, [p.get_rid()])
				var q := PhysicsRayQueryParameters3D.create(xf.origin, tgt)
				q.exclude = [p.get_rid()]
				var blocked: bool = not space.intersect_ray(q).is_empty()
				print("B37F   finale ", shot.get("id", ""), " t=", t, " cam=", xf.origin, " covered=", covered, " blocked=", blocked)
				check(not covered, "finale %s t=%.0f: camera not under a bridge or roof" % [shot.get("id", ""), t])
				if render and t == 0.0 and shot == sc.tour[0]:  # the finale's first shot, as the tour frames it
					var fc := Camera3D.new()
					fc.fov = 55
					fc.far = 4000.0
					host.add_child(fc)
					fc.global_transform = xf
					fc.make_current()
					await settle(14)
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png(out.path_join("finale_first_shot.png"))
					fc.queue_free()
	print("B37F DONE passes=%d failures=%d" % [passes, failures])
	quit(1 if failures > 0 else 0)
