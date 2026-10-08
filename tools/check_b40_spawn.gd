# b40 UX check (Bennett: a new story spawned the rider on top of Cameron Campbell, the camera at the rider's feet).
# A new story slot at the given difficulty through menus.start_new_game, the real opening (auto-advanced), then:
# the rider stands on the ground, clear of every person (residents and the scene's stand-ins), and the view is the
# rider's own follow camera, behind and above at a normal distance. Prints SPAWN lines (positions) as it goes.
#   tools/run_check.sh check_b40_spawn.gd -- --level=2 --cam     (--cam: the real player camera, headless)
extends SceneTree
var failures := 0
func check(ok: bool, what: String):
	print("CHECK %s %s" % ["PASS" if ok else "FAIL", what])
	if not ok: failures += 1
func arg(n: String, f := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n): return a.get_slice("=", 1)
	return f
func _initialize(): call_deferred("run")
func dump(host: Node, tag: String):
	var p: Node3D = host.me()
	var cam := root.get_viewport().get_camera_3d()
	var cx: Transform3D = p.cam_xf
	print("SPAWN %s follow cam_xf=%s d=%.2f dy=%.2f arm=%.2f pitch=%.2f" % [tag, cx.origin, cx.origin.distance_to(p.global_position), cx.origin.y - p.global_position.y, p._cam_arm, p.cam_pitch])
	print("SPAWN %s rider=%s rot=%.2f cam=%s camdist=%.2f camdy=%.2f current=%s" % [tag, p.global_position, p.rotation.y,
		cam.global_position if cam else Vector3.INF, cam.global_position.distance_to(p.global_position) if cam else -1.0,
		(cam.global_position.y - p.global_position.y) if cam else 0.0, cam.get_path() if cam else ""])
	for id in host.content.npcs:
		var n: Node3D = host.content.npcs[id]
		if is_instance_valid(n) and n.global_position.distance_to(p.global_position) < 15.0:
			print("SPAWN   npc %s at %s d=%.2f vis=%s" % [id, n.global_position, n.global_position.distance_to(p.global_position), n.visible])
	for n in root.find_children("*", "Node3D", true, false):
		if n is VisualInstance3D or n == p or not n.is_inside_tree(): continue
		if (n.name.begins_with("cutscene_") or n is CharacterBody3D or n is StaticBody3D) and n.global_position.distance_to(p.global_position) < 3.0:
			print("SPAWN   near %s (%s) d=%.2f" % [n.get_path(), n.get_class(), n.global_position.distance_to(p.global_position)])
func run():
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 3: await process_frame
	host.menus.start_new_game(1, arg("mode", "story"), int(arg("level", "0")), {})
	var t0 := Time.get_ticks_msec()
	var logged := false
	var lines := -1
	while Time.get_ticks_msec() - t0 < 240000:
		host = current_scene
		var cs = host.get("cutscenes") if is_instance_valid(host) else null
		if cs and cs.active() and cs.phase == "world" and cs.line_i != lines:
			lines = cs.line_i
			for i in 30: await process_frame
			dump(host, "line%d" % lines)
			verify_line(host, lines)
			if cs.view: cs.view.advanced.emit()
		elif cs and cs.active() and cs.phase == "cards" and cs.view:
			cs.view.advanced.emit()
		if is_instance_valid(host) and host.get("world_ready") and not host.begin_pending and host.me() and not (cs and cs.active()):
			if not logged:
				for i in 90: await physics_frame
				dump(host, "after")
				for k in 4:
					for i in 30: await physics_frame
					dump(host, "after+%d" % k)
				verify(host)
				logged = true
				break
		await process_frame
	check(logged, "the opening ends and play starts")
	print("B40_SPAWN failures=%d" % failures)
	quit(int(failures > 0))

func verify(host: Node):
	var p: Node3D = host.me()
	var at := Vector2(p.global_position.x, p.global_position.z)
	var g: Vector3 = host.ground(at)
	check(g.is_finite() and absf(p.global_position.y - g.y) < 0.6, "rider stands on the ground (%.2f m above)" % (p.global_position.y - g.y))
	var near := []
	for id in host.content.npcs:
		var n: Node3D = host.content.npcs[id]
		if is_instance_valid(n) and n.visible and n.global_position.distance_to(p.global_position) < 1.5: near.append(id)
	for c in host.get_children():
		if c is Node3D and str(c.name).begins_with("cutscene_") and not c.is_queued_for_deletion(): near.append(str(c.name))
	check(near.is_empty(), "nobody stands in or on the rider %s" % [near])
	var mike: Vector3 = host.content.story_meeting("main_st_mike")
	check(Vector2(mike.x, mike.z).distance_to(at) >= 4.0, "the rider starts a few steps from Mike (%.1f m)" % Vector2(mike.x, mike.z).distance_to(at))
	var cx: Transform3D = p.cam_xf
	var d := cx.origin.distance_to(p.global_position)
	check(d > 2.5 and d < 10.0 and cx.origin.y - p.global_position.y > 1.0, "follow camera behind and above the rider (%.1f m, %.1f m up)" % [d, cx.origin.y - p.global_position.y])
	if p.get("cam"):
		check(root.get_viewport().get_camera_3d() == p.cam, "the view is the rider's camera (%s)" % root.get_viewport().get_camera_3d())

# During the opening: the rider stands on the ground (not hovering where it spawned) and the scene camera is outside
# the rider's body, with the speaker's head in view past it (content/framing.gd's rider rule).
func verify_line(host: Node, i: int):
	var p: Node3D = host.me()
	var g: Vector3 = host.ground(Vector2(p.global_position.x, p.global_position.z))
	check(absf(p.global_position.y - g.y) < 0.4, "line %d: the rider stands on the ground (%.2f m above)" % [i, p.global_position.y - g.y])
	var cam := root.get_viewport().get_camera_3d()
	if cam == null: return
	var c := cam.global_position
	var inside := Vector2(c.x - p.global_position.x, c.z - p.global_position.z).length() < 0.75 and c.y < p.global_position.y + 2.1
	check(not inside, "line %d: the scene camera is outside the rider (%.2f m away)" % [i, c.distance_to(p.global_position)])
