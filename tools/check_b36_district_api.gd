extends SceneTree
# b36: world_builder.set_district_cleared(ring, cleared, parts) / district_cars_in(ring) / district_hidden(part, xz) for
# the DISTRICT agent's Falls Park Conference District site (game/district/district_site.json "site_ring"): per part, the
# cars / lamps / buildings / roads inside go and come back, survive a tile stream-out / in, and traffic treats the
# absorbed streets as closed.
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b36_district_api.gd
var failures := 0
func check(ok: bool, label: String):
	print("DISTRICT_API ", "PASS " if ok else "FAIL ", label)
	failures += int(not ok)

func _initialize(): call_deferred("run")

func tris_in(w: Node, kind: String, part: String) -> int:
	var n := 0
	for k in w.tiles:
		var t: Node3D = w.tiles[k]
		for c in t.get_children():
			if c is MeshInstance3D and c.mesh and (w.kind_of(str(c.name)) == kind):
				for si in c.mesh.get_surface_count():
					var a: Array = c.mesh.surface_get_arrays(si)
					var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
					var ix = a[Mesh.ARRAY_INDEX]
					var idx: PackedInt32Array = ix if ix is PackedInt32Array else PackedInt32Array(range(v.size()))
					for i in range(0, idx.size(), 3):
						var cen: Vector3 = (t.transform * c.transform) * ((v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0)
						if w.district_hidden(part, Vector2(cen.x, cen.z)) or (part == "ring" and Geometry2D.is_point_in_polygon(Vector2(cen.x, cen.z), _ring)): n += 1
	return n

var _ring := PackedVector2Array()
func dt_in(w: Node) -> Array:  # [visible, hidden] downtown-model building instances inside the ring
	var vis := 0
	var hid := 0
	for n in w.dt_root.find_children("*", "Node3D", true, false):
		var p: Node = n.get_parent()
		if p == null or not (str(p.name).begins_with("near_") or str(p.name).begins_with("detail_")): continue
		if not Geometry2D.is_point_in_polygon(Vector2(n.position.x, n.position.z), _ring): continue
		if n.visible: vis += 1
		else: hid += 1
	return [vis, hid]
func cols_off(w: Node, pred: Callable) -> Array:
	var on := 0
	var off := 0
	for k in w.tile_bodies:
		for cs in w.tile_bodies[k].get_children():
			if cs is CollisionShape3D and pred.call(cs):
				if cs.disabled: off += 1
				else: on += 1
	return [on, off]

func run():
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	var w = host.get_node("World")
	var site = JSON.parse_string(FileAccess.get_file_as_string("res://district/district_site.json"))
	for q in site.site_ring: _ring.append(Vector2(float(q[0]), float(q[1])))
	await host.teleport(host.ground(Vector2(197, 14)))
	for i in 60: await physics_frame
	w.stream([Vector2(197, 14)], -1.0)
	w.update_colliders([Vector3(197, 0, 14)])
	for i in 10: await physics_frame
	var cars: Array = w.district_cars_in(_ring)
	var in_ring := func(cs) -> bool: return Geometry2D.is_point_in_polygon(Vector2(cs.transform.origin.x, cs.transform.origin.z), _ring)
	var parked := func(cs) -> bool: return cs.has_meta("parked") and in_ring.call(cs)
	var lamp := func(cs) -> bool: return cs.shape is BoxShape3D and absf(cs.shape.size.x - 0.3) < 0.01 and cs.shape.size.y > 5.0 and in_ring.call(cs)
	var p0: Array = cols_off(w, parked)
	var l0: Array = cols_off(w, lamp)
	var b0 := tris_in(w, "buildings", "ring")
	var d0 := dt_in(w)
	var near_cars := 0
	for tk in w._parked:
		for cell in w._parked[tk]:
			for kind in w._parked[tk][cell]:
				for xf: Transform3D in w._parked[tk][cell][kind][0]:
					if Vector2(xf.origin.x, xf.origin.z).distance_to(Vector2(197, 14)) < 200.0: near_cars += 1
	print("DISTRICT_API parked cars within 200 m of the site centre: %d; downtown-model buildings in the ring visible/hidden %s" % [near_cars, d0])
	print("DISTRICT_API before: %d parked cars in the ring, parked colliders on/off %s, lamp colliders %s, building tris %d" % [cars.size(), p0, l0, b0])
	check(cars.size() > 0 and p0[0] > 0, "the site has parked cars and their colliders")
	w.set_district_cleared(_ring, true, ["cars"])
	var p1: Array = cols_off(w, parked)
	check(p1[0] == 0 and p1[1] == p0[0] + p0[1] and w.is_in_group("district_site_host") and w.district_cars_in(_ring).size() == cars.size(), "cars cleared: colliders %s; cars_in still lists %d" % [p1, w.district_cars_in(_ring).size()])
	check(cols_off(w, lamp)[0] == l0[0], "lamps untouched while only cars are cleared")
	get_tree_call_group_test(w)
	w.set_district_cleared(_ring, true, ["lamps", "buildings"])
	var l1: Array = cols_off(w, lamp)
	var b1 := tris_in(w, "buildings", "ring")
	check(l1[0] == 0 and (l0[0] + l0[1] == 0 or l1[1] > 0), "lamps cleared: lamp colliders %s" % [l1])
	var d1 := dt_in(w)
	check((b0 == 0 or b1 < b0 / 4) and d1[0] == 0 and d1[1] == d0[0] + d0[1], "buildings cleared: footprint triangles in the ring %d -> %d, downtown-model buildings visible/hidden %s -> %s" % [b0, b1, d0, d1])
	w.set_district_cleared(_ring, true, ["roads"])
	var web_mid := Vector2(205.0, -56.0)
	var calvin := Vector2(276.5, 0.0)
	var cr: Node = root.get_node("Crowd").traffic
	check(w.district_hidden("roads", web_mid) and w.district_hidden("roads", calvin) and not w.district_hidden("roads", Vector2(280.0, -27.9)) and not w.district_hidden("roads", Vector2(147.1, -78.5)),
		"roads: Webster mid and Calvin south of Webster absorbed, both junctions kept")
	check(cr._closed(web_mid) and cr._closed(calvin) and not cr._closed(Vector2(300.0, -20.3)), "traffic treats the absorbed streets as closed (Webster east of Calvin stays open)")
	check(tris_in(w, "streets", "roads") == 0, "no street ribbon triangles left on the absorbed stretches")
	# stream the site's tiles out and back: the state is re-applied
	var ks: Array = w.tiles.keys().filter(func(k): return Rect2(Vector2(k) * w.TILE, Vector2.ONE * w.TILE).has_point(Vector2(197, 14)))
	for k in ks:
		w._free_tile(k)
		w._build_tile(k)
	w.update_colliders([Vector3(197, 0, 14)])
	for i in 5: await physics_frame
	check(cols_off(w, parked)[0] == 0 and tris_in(w, "streets", "roads") == 0, "after a stream-out / in the site stays cleared")
	w.set_district_cleared(_ring, false, ["cars", "lamps", "buildings", "roads"])
	var p2: Array = cols_off(w, parked)
	check(dt_in(w)[1] == 0 and p2[0] == p0[0] + p0[1] and cols_off(w, lamp)[0] == l0[0] + l0[1] and tris_in(w, "buildings", "ring") == b0 and not cr._closed(web_mid), "restored: parked %s, lamps %s, building tris %d" % [p2, cols_off(w, lamp), tris_in(w, "buildings", "ring")])
	print("DISTRICT_API COMPLETE failures=%d" % failures)
	quit(1 if failures else 0)

func get_tree_call_group_test(w: Node):
	call_group("district_site_host", "set_district_cleared", _ring, true, ["cars"])  # the group path DISTRICT can use
	check(w.district_hidden("cars", Vector2(197, 14)) or not Geometry2D.is_point_in_polygon(Vector2(197, 14), _ring), "the group call reaches the world")
