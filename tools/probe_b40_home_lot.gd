extends SceneTree
# b40 HOME: one-off probe for a cottage lot near the core (Hampton-Pinckney etc.). Prints ranked candidates.
var main: Node
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	print("PROBE world_ready ", main.world_ready, " t=", Time.get_ticks_msec())
	var nt := 0
	while (main.menus == null or main.menus.title_ui == null) and nt < 600:
		await process_frame
		nt += 1
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	print("PROBE offline t=", Time.get_ticks_msec())
	main._offline()
	for i in 10: await physics_frame
	print("PROBE started t=", Time.get_ticks_msec())
	var w: Node = main.get_node("World")
	var region := Rect2(-1400, -2400, 2600, 3600)
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var streets := ["Rowley Street", "Elford Street", "Manly Street", "East Earle Street", "West Earle Street", "James Street", "Rutherford Street", "Hammond Street", "Mills Avenue", "Augusta Street", "Arlington Avenue", "Aiken Street", "Cleveland Street", "Ridge Street", "McHan Street", "Sumner Street", "Sirrine Street", "Haynie Street", "Allen Street", "Ware Street", "Calhoun Street", "Garden Street", "Williams Street", "Pinckney Street", "Atwood Street", "Butler Avenue", "Hampton Avenue", "Lloyd Street", "Mulberry Street", "Rhett Street", "West Elford Street", "Buncombe Street", "Townes Street", "Bennett Street", "Ackley Road", "Wilton Street", "Vardry Street", "Echols Street", "Perry Avenue", "Woodside Avenue", "Leach Street"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--streets="): streets = Array(a.trim_prefix("--streets=").split(","))
	# house kits near the region
	var kit_pts := []
	for id in w.kits:
		if not (str(id).begins_with("house") or str(id).begins_with("mill")): continue
		for xf: Transform3D in w.kits[id]: kit_pts.append(Vector2(xf.origin.x, xf.origin.z))
	var prop_pts := []
	for id in w.props:
		for xf: Transform3D in w.props[id]:
			if region.has_point(Vector2(xf.origin.x, xf.origin.z)): prop_pts.append([Vector2(xf.origin.x, xf.origin.z), str(id)])
	var lamp_pts := []
	for l in wj.lamps:
		if region.has_point(Vector2(l[0], l[1])): lamp_pts.append(Vector2(l[0], l[1]))
	print("PROBE kits ", kit_pts.size(), " props ", prop_pts.size())
	var out := []
	for r in wj.roads:
		var nm := str(r.get("name", ""))
		if not nm in streets: continue
		var pts: Array = r.pts
		for i in pts.size() - 1:
			var a := Vector2(pts[i][0], pts[i][1]); var b := Vector2(pts[i + 1][0], pts[i + 1][1])
			var L := a.distance_to(b)
			if L < 1.0: continue
			var dir := (b - a) / L
			var nrm := Vector2(-dir.y, dir.x)
			var s := 2.0
			while s < L - 2.0:
				var on := a + dir * s
				for side in [-1.0, 1.0]:
					for d in [10.5, 12.0, 13.5]:
						var c: Vector2 = on + nrm * side * d
						var face: Vector2 = -nrm * side
						var bad := _lot_bad(w, c, face, kit_pts, prop_pts, lamp_pts)
						if bad == "":
							var near := 99.0
							var nk := 0
							for k in kit_pts:
								near = minf(near, k.distance_to(c))
								if k.distance_to(c) < 40.0: nk += 1
							if nk >= 3 or near < 30.0:
								out.append([c.distance_to(Vector2(200, -600)), nm, c, face, d, near, nk])
				s += 3.0
	out.sort_custom(func(x, y): return x[0] < y[0])
	var shown := []
	for o in out:
		var dup := false
		for s2 in shown:
			if s2.distance_to(o[2]) < 15.0: dup = true
		if dup: continue
		shown.append(o[2])
		print("PROBE cand d_main=%.0f %s c=(%.1f,%.1f) face=(%.3f,%.3f) off=%.1f nearest_house=%.1f houses40=%d" % [o[0], o[1], o[2].x, o[2].y, o[3].x, o[3].y, o[4], o[5], o[6]])
		if shown.size() >= 30: break
	print("PROBE done ", out.size())
	quit(0)

func _lot_bad(w: Node, c: Vector2, face: Vector2, kit_pts: Array, prop_pts: Array, lamp_pts: Array) -> String:
	var f := Vector3(face.x, 0, face.y).normalized()
	var xf := Transform3D(Basis(Vector3.UP.cross(f).normalized(), Vector3.UP, f), Vector3(c.x, 0, c.y))
	if not main.FOCUS.contains(c): return "focus"
	var lo := INF; var hi := -INF
	for x in range(-5, 6, 1):
		for z in range(-6, 9, 1):
			var q3: Vector3 = xf * Vector3(x, 0, z)
			var q := Vector2(q3.x, q3.z)
			if z < 7 and w.in_carriageway(q, 0.6): return "road"
			for poly in w.bld_grid.get(w._gcell(q), []):
				if Geometry2D.is_point_in_polygon(q, poly): return "bld"
			if z < 6:
				var g: Vector3 = main.ground(q, false, false)
				lo = minf(lo, g.y); hi = maxf(hi, g.y)
	if hi - lo > 1.6: return "slope"
	# dt footprints
	var rect := PackedVector2Array()
	for v in [Vector3(-5.5, 0, -6.5), Vector3(5.5, 0, -6.5), Vector3(5.5, 0, 8), Vector3(-5.5, 0, 8)]:
		var q3: Vector3 = xf * v
		rect.append(Vector2(q3.x, q3.z))
	var ov: Dictionary = w._dt_overlaps(rect)
	for bi in ov:
		if not w.dt_skip.has(w.dt_list[bi].slug): return "dt"
	for k in kit_pts:
		if k.distance_to(c) < 13.0: return "kit"
	for pp in prop_pts:
		if pp[0].distance_to(c) < 8.5: return "prop"
	for l in lamp_pts:
		if l.distance_to(c) < 7.0: return "lamp"
	if w.trees_near(c, 8.0).size() > 0: return "tree"
	return ""
