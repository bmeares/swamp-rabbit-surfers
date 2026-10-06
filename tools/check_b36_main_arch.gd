extends SceneTree
# b36: S Main St's single masonry arch over the Reedy (falls_district.gd _s_main_arch, terrain.gd S_MAIN_ARCH): nothing
# stands in either bank's path under it (horizontal rays), >= 3.5 m headroom over both paths, the deck collides at the
# street's level, a bike ridden (real physics, Input) along the Falls Park Trail (east bank) and the SRT (west bank)
# passes under, and a rider on the deck crosses at street level; traffic reads the deck too.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b36_main_arch.gd
var host: Node
var failures := 0
var T: GDScript  # loaded at run time (a preload compiles terrain.gd before the autoloads under -s)

func check(ok: bool, label: String):
	print("ARCH ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize(): call_deferred("run")

func ray(a: Vector3, b: Vector3, exclude := []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.exclude = exclude
	return root.get_world_3d().direct_space_state.intersect_ray(q)

func run():
	T = load("res://world/terrain.gd")
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	host.content.zones_enabled = false
	var w = host.get_node("World")
	var p: CharacterBody3D = host.me()
	var dir: Vector2 = (T.S_MAIN_NORTH - T.S_MAIN_SOUTH).normalized()
	var nrm := Vector2(dir.y, -dir.x)
	var P := func(al: float, l: float) -> Vector2: return T.S_MAIN_SOUTH + dir * al + nrm * l
	var fd: Node = null
	for n in w.find_children("*", "Node3D", true, false):
		if n.get("s_main_arch_report") != null and not (n.s_main_arch_report as Dictionary).is_empty(): fd = n; break
	check(fd != null, "the arch is built: %s" % [fd.s_main_arch_report if fd else {}])
	if fd: check(float(fd.s_main_arch_report.min_path_headroom_m) >= 3.5, "headroom over the Falls Park paths under the vault >= 3.5 m (%.2f)" % float(fd.s_main_arch_report.min_path_headroom_m))
	await host.teleport(host.ground(P.call(95.0, 0.0)))
	for i in 30: await physics_frame
	p.set_physics_process(false)
	# under the deck at each bank crossing and over the river: the soffit, and the ground clear below it
	var spots := {"east bank trail": Vector2(-6.8, -70.1), "west bank SRT": Vector2(-38.7, -27.2), "river": Vector2(-23.0, -48.4)}
	for k in spots:
		var q: Vector2 = spots[k]
		var bed: float = w.surface_y(q, true)
		var up := ray(Vector3(q.x, bed + 0.3, q.y), Vector3(q.x, bed + 20.0, q.y))
		var head: float = (up.position.y - bed) if not up.is_empty() else INF
		var down := ray(Vector3(q.x, 30.0, q.y), Vector3(q.x, -10.0, q.y))
		var deck_y: float = down.position.y if not down.is_empty() else NAN
		var ax: Vector2 = T.s_main_axis(q)
		print("ARCH spot %s along %.1f: ground %.2f, soffit hit %.2f m above, deck %.2f (street grade %.2f)" % [k, ax.x, bed, head, deck_y, T.s_main_bridge_grade(q).x])
		if k != "river": check(head >= 3.5, "%s: %.2f m of headroom (>= 3.5)" % [k, head])
		check(absf(deck_y - (T.s_main_bridge_grade(q).x + 0.025)) < 0.25, "%s: the deck above is the street (%.2f vs %.2f)" % [k, deck_y, T.s_main_bridge_grade(q).x])
	# no column / wall in either path: horizontal rays across the whole deck width at 0.4 .. 3.2 m above each path
	for k in ["east bank trail", "west bank SRT"]:
		var q: Vector2 = spots[k]
		var blocked := []
		for h in [0.4, 1.2, 2.0, 3.2]:
			for off in [-1.2, 0.0, 1.2]:
				var c: Vector2 = q + dir * off
				var a: Vector2 = c - nrm * (T.S_MAIN_ARCH_HW + 4.0)
				var b: Vector2 = c + nrm * (T.S_MAIN_ARCH_HW + 4.0)
				var ya: float = w.surface_y(a, true) + h
				var yb: float = w.surface_y(b, true) + h
				var hit := ray(Vector3(a.x, ya, a.y), Vector3(b.x, yb, b.y), [p.get_rid()])
				if not hit.is_empty(): blocked.append("%s h%.1f at %s" % [hit.collider.name, h, Vector2(hit.position.x, hit.position.z).snappedf(0.1)])
		check(blocked.is_empty(), "%s: nothing stands in the path under the bridge %s" % [k, blocked.slice(0, 4)])
	# rides: a bike along each bank's path, straight under the deck (real physics, held throttle)
	p.set_physics_process(true)
	for k in ["east bank trail", "west bank SRT"]:
		var q: Vector2 = spots[k]
		var start: Vector2 = q - nrm * 30.0
		await host.teleport(Vector3(start.x, w.surface_y(start, true) + 0.4, start.y), true)
		for i in 20: await physics_frame
		p.mode = "bike"
		p.rotation.y = atan2(-nrm.x, -nrm.y)
		p.velocity = Vector3.ZERO
		var maxy := -INF
		var steer_ok := true
		Input.action_press("move_forward")
		for i in 60 * 9:
			await physics_frame
			var here := Vector2(p.global_position.x, p.global_position.z)
			var ax: Vector2 = T.s_main_axis(here)
			if absf(ax.y) < T.S_MAIN_ARCH_HW: maxy = maxf(maxy, p.global_position.y - w.surface_y(here, true))
			# keep the line: aim at the far side
			var want := atan2(-nrm.x, -nrm.y)
			var err := wrapf(want - p.rotation.y, -PI, PI)
			Input.action_release("move_left"); Input.action_release("move_right")
			if err > 0.03: Input.action_press("move_left", clampf(err * 2.0, 0, 1))
			elif err < -0.03: Input.action_press("move_right", clampf(-err * 2.0, 0, 1))
			if (here - start).dot(nrm) > 60.0: break
		Input.action_release("move_forward"); Input.action_release("move_left"); Input.action_release("move_right")
		var got: float = (Vector2(p.global_position.x, p.global_position.z) - start).dot(nrm)
		check(got > 45.0 and maxy < 2.5, "bike along the %s rides under the bridge: %.1f m covered, at most %.2f m over the path under the deck" % [k, got, maxy])
	# over the deck: a rider at street level along S Main, and traffic's ground there
	var s0: Vector2 = P.call(45.0, 3.0)
	await host.teleport(Vector3(s0.x, T.s_main_bridge_grade(s0).x + 0.6, s0.y), true)
	for i in 20: await physics_frame
	p.mode = "bike"
	p.rotation.y = atan2(-dir.x, -dir.y)
	var lo := INF
	var hi := -INF
	Input.action_press("move_forward")
	for i in 60 * 10:
		await physics_frame
		var here := Vector2(p.global_position.x, p.global_position.z)
		var ax: Vector2 = T.s_main_axis(here)
		if ax.x > T.S_MAIN_ARCH.x and ax.x < T.S_MAIN_ARCH.y:
			var d: float = p.global_position.y - T.s_main_bridge_grade(here).x
			lo = minf(lo, d); hi = maxf(hi, d)
		var want := atan2(-dir.x, -dir.y)
		var err := wrapf(want - p.rotation.y, -PI, PI)
		Input.action_release("move_left"); Input.action_release("move_right")
		if err > 0.03: Input.action_press("move_left", clampf(err * 2.0, 0, 1))
		elif err < -0.03: Input.action_press("move_right", clampf(-err * 2.0, 0, 1))
		if ax.x > T.S_MAIN_ARCH.y + 10.0: break
	Input.action_release("move_forward")
	var end_ax: Vector2 = T.s_main_axis(Vector2(p.global_position.x, p.global_position.z))
	check(end_ax.x > T.S_MAIN_ARCH.y and lo > -0.2 and hi < 0.6, "a rider on the deck crosses at street level (along %.0f, height over the grade %.2f .. %.2f)" % [end_ax.x, lo, hi])
	var gy: float = host.ground(P.call(95.0, -4.0), false, false).y
	check(absf(gy - T.s_main_bridge_grade(P.call(95.0, -4.0)).x) < 0.3, "traffic's ground on the deck is the street (%.2f)" % gy)
	print("ARCH COMPLETE failures=%d" % failures)
	quit(1 if failures else 0)
