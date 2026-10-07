extends SceneTree
# b39 WORLD probe: the house kit instances nearest the given points (pizza / daycare drops need a visible house).
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/probe_b39_houses.gd -- --at=x,z;x,z
var host: Node
func _initialize(): call_deferred("run")
func run():
	var pts := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--at="):
			for t in a.trim_prefix("--at=").split(";"):
				var v := t.split(",")
				pts.append(Vector2(float(v[0]), float(v[1])))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	var w = host.get_node("World")
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	for p: Vector2 in pts:
		var best := []
		for id in w.kits:
			if not str(id).begins_with("house") and not str(id).begins_with("townhouse"): continue
			for xf: Transform3D in w.kits[id]:
				var d := Vector2(xf.origin.x, xf.origin.z).distance_to(p)
				if d < 900.0: best.append([d, id, Vector2(xf.origin.x, xf.origin.z), (xf.basis * Vector3(0, 0, -1))])
		best.sort_custom(func(a, b): return a[0] < b[0])
		print("HOUSES at %s: %d within 150 m; nearest %s" % [p, best.size(), best.slice(0, 4)])
	quit(0)
