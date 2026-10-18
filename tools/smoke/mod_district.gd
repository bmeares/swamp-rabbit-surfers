extends RefCounted
# District API basics (from check_b36_district_api.gd): at the Falls Park Conference District site the
# "district_site_host" group call reaches the world; clearing hides the downtown-model buildings in the ring and absorbs
# Webster / Calvin (traffic treats them as closed, the junctions stay); restoring brings everything back. The District
# node is up. (The site has had no parked cars since b37, so check_b36_district_api's car assertion is not ported.)

func dt_in(w: Node, ring: PackedVector2Array) -> Array:  # [visible, hidden] downtown-model building instances inside the ring
	var vis := 0
	var hid := 0
	for n in w.dt_root.find_children("*", "Node3D", true, false):
		var p: Node = n.get_parent()
		if p == null or not (str(p.name).begins_with("near_") or str(p.name).begins_with("detail_")): continue
		if not Geometry2D.is_point_in_polygon(Vector2(n.position.x, n.position.z), ring): continue
		if n.visible: vis += 1
		else: hid += 1
	return [vis, hid]

func run(s) -> void:
	var host: Node = s.host
	var w: Node = s.w
	var ring := PackedVector2Array()
	var site = s.raw("res://district/district_site.json")
	for q in site.site_ring: ring.append(Vector2(float(q[0]), float(q[1])))
	var dn: Node = host.get_node_or_null("District")
	s.check(ring.size() >= 3 and dn != null and dn.has_method("is_built") and not dn.is_built(), "the District node is up, not built on a fresh save; the site ring is %d points" % ring.size())
	var site_c := Vector2(197, 14)
	# Use the game's travel gate: direct position assignment bypasses destination
	# preparation now that nearby buildings activate over multiple frames.
	await host.teleport(host.ground(site_c) + Vector3.UP * 0.3, true)
	await s.until(func(): return dt_in(w, ring)[0] > 0, 5.0)
	var d0 := dt_in(w, ring)
	s.check(d0[0] > 0, "downtown-model buildings stand in the ring (%d)" % d0[0])
	s.call_group("district_site_host", "set_district_cleared", ring, true, ["cars", "lamps", "buildings", "roads"])
	var d1 := dt_in(w, ring)
	var web_mid := Vector2(205.0, -56.0)
	var calvin := Vector2(276.5, 0.0)
	var cr: Node = s.root.get_node("Crowd").traffic
	s.check(w.is_in_group("district_site_host") and d1[0] == 0 and d1[1] == d0[0] + d0[1], "the group call clears the site: buildings visible/hidden %s -> %s" % [d0, d1])
	s.check(w.district_hidden("roads", web_mid) and w.district_hidden("roads", calvin) and not w.district_hidden("roads", Vector2(280.0, -27.9)) and not w.district_hidden("roads", Vector2(147.1, -78.5)),
		"Webster mid and Calvin absorbed, both junctions kept")
	s.check(cr._closed(web_mid) and cr._closed(calvin) and not cr._closed(Vector2(300.0, -20.3)), "traffic treats the absorbed streets as closed")
	var prior_closures: bool = cr._closures_active
	cr._closures_active = true
	var probe := {"xz":web_mid,"v":5.0,"target":5.0,"dead":false}
	var stopped: bool = cr._stop_for_closure(probe,0.1)
	s.check(stopped and probe.dead and probe.v == 0.0, "a car inside a pedestrian closure stops immediately")
	cr._kill.erase(probe)
	cr._closures_active = prior_closures
	w.set_district_cleared(ring, false, ["cars", "lamps", "buildings", "roads"])
	var d2 := dt_in(w, ring)
	s.check(d2[1] == 0 and d2[0] == d0[0] + d0[1] and not cr._closed(web_mid) and not w.district_hidden("roads", web_mid), "restored: buildings %s, roads open" % [d2])
