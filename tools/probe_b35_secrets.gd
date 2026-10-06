extends SceneTree
# b35 explore: surface probe for secret placement. For each candidate xz, teleports the rider nearby, waits for the
# collision ring, then raycasts down on a grid and prints the top surfaces (height over terrain, collider).
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/probe_b35_secrets.gd -- name=x,z,r ...
var main: Node

func _initialize(): call_deferred("run")

func run():
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	main._offline()
	await process_frame
	var p: Node3D = main.me()
	var w: Node3D = main.get_node("World")
	for arg in OS.get_cmdline_user_args():
		if not "=" in arg: continue
		var nm := arg.get_slice("=", 0)
		var v := arg.get_slice("=", 1).split(",")
		var q := Vector2(float(v[0]), float(v[1]))
		var r := float(v[2]) if v.size() > 2 else 8.0
		var step := float(v[3]) if v.size() > 3 else 2.0
		await main.teleport(main.ground(q) + Vector3.UP)
		for i in 30: await physics_frame
		w.update_colliders([Vector3(q.x, 0, q.y)])
		for i in 10: await physics_frame
		var space := w.get_world_3d().direct_space_state
		var tops := {}
		var t: float = w.terrain.height(q.x, q.y)
		var line := "%s (%.0f,%.0f) terrain %.1f ground %.1f:" % [nm, q.x, q.y, t, main.ground(q).y]
		var x := -r
		while x <= r + 0.01:
			var z := -r
			while z <= r + 0.01:
				var a := Vector3(q.x + x, t + 160.0, q.y + z)
				var rq := PhysicsRayQueryParameters3D.create(a, a + Vector3.DOWN * 200.0)
				rq.exclude = [p.get_rid()]
				var hit := space.intersect_ray(rq)
				if not hit.is_empty():
					var key := "%s@%.0f" % [str(hit.collider.name).left(28), hit.position.y - t]
					if not tops.has(key): tops[key] = []
					tops[key].append("(%.1f,%.2f,%.1f)" % [hit.position.x, hit.position.y, hit.position.z])
				z += step
			x += step
		print(line)
		for k in tops:
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for s: String in tops[k]:
				var c := s.trim_prefix("(").trim_suffix(")").split(",")
				lo = Vector2(minf(lo.x, float(c[0])), minf(lo.y, float(c[2])))
				hi = Vector2(maxf(hi.x, float(c[0])), maxf(hi.y, float(c[2])))
			print("   %-36s n=%d x[%.1f..%.1f] z[%.1f..%.1f] e.g. %s" % [k, tops[k].size(), lo.x, hi.x, lo.y, hi.y, " ".join(tops[k].slice(0, 2))])
	quit(0)
