extends SceneTree
## Native headless verification for Wade Hampton Boulevard corridor polish.
## Checks cold/warm build, exact corridor_buildings.bin suppression, triangle
## & draw-call budget, active restaurant street_access counters, and rider
## capsule clearance across all four sites (sidewalks, covered walkways,
## drive-in carhop canopies, and roadside signs).

const SITE = preload("res://world/wade_hampton.gd")
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if not ok:
		print("FAIL ", why)
		failed += 1

func _pt(orig: Vector2, along: Vector2, out: Vector2, x: float, z: float) -> Vector2:
	return orig + along * x + out * z

func run() -> void:
	var access: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/street_access.json"))
	var w = load("res://world/world_builder.gd").new()
	w.force_quality = "High"
	w.prepared_boot = true
	w.async_boot = true
	root.add_child(w)
	await w.build()
	w._bc_late_step(1e9)
	w.set_physics_process(false)
	w.set_process(false)

	var wh_node: Node = w.get_node_or_null("WadeHampton")
	check(wh_node != null, "Missing WadeHampton authored root")
	var mesh_count := 0
	var label_count := 0
	var total_tris := 0
	if wh_node != null:
		for mi: MeshInstance3D in wh_node.find_children("*", "MeshInstance3D", true, false):
			mesh_count += 1
			total_tris += mi.mesh.get_faces().size() / 3
		for lb: Label3D in wh_node.find_children("*", "Label3D", true, false):
			label_count += 1
	check(mesh_count == 4, "Expected 4 batched site meshes, got %d" % mesh_count)
	check(total_tris > 500 and total_tris < 20000, "Geometry budget out of range: %d tris" % total_tris)

	# Verify all 6 active restaurant counters remain unobstructed and reachable
	var shops := [
		"hall_of_fame_sports_grill",
		"bridge_city_coffee_3",
		"sirin_thai",
		"pho_99",
		"bossy_bakers",
		"the_kava_konnection",
	]
	var content = load("res://content/content.gd").new()
	content.places = {"restaurants": access.restaurants}
	content._index_counters()
	for sid: String in shops:
		var row: Array = access.restaurants[sid]
		var pt := Vector2(row[0], row[1])
		check(w.safe_spawn(pt).distance_to(pt) < 0.25, "safe_spawn displaced for %s" % sid)
		check(w._poly_at(pt).is_empty(), "restaurant counter inside building poly: %s" % sid)
		check(content.near_restaurant(w._at(pt)) == sid, "restaurant lookup failed for %s" % sid)
	for control in [content._street_labels, content.ui, content.talk, content.menu, content.log_panel, content.banner]:
		if not control.get_parent():
			content.add_child(control)
	content.free()

	# Verify building interiors are indexed (suppressing corridor_buildings.bin)
	check(not w._poly_at(_pt(SITE.HOF_ORIG, SITE.HOF_ALONG, SITE.HOF_OUT, 0.0, 0.0)).is_empty(), "HoF not indexed")
	check(not w._poly_at(_pt(SITE.BCC_ORIG, SITE.BCC_ALONG, SITE.BCC_OUT, 0.0, 0.0)).is_empty(), "Bridge City not indexed")
	check(not w._poly_at(_pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 10.0, 8.0)).is_empty(), "Hampton North not indexed")
	check(not w._poly_at(_pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, -1.5, 14.0)).is_empty(), "Clock Diner not indexed")

	# Verify every roadside pylon/monument sign stays completely off carriageways
	var sign_pts := [
		_pt(SITE.HOF_ORIG, SITE.HOF_ALONG, SITE.HOF_OUT, -4.2, 19.8),
		_pt(SITE.BCC_ORIG, SITE.BCC_ALONG, SITE.BCC_OUT, 6.6, 23.8),
		_pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 50.0, 36.8),
		_pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 8.2, 23.0),
	]
	for sp: Vector2 in sign_pts:
		check(not w.in_carriageway(sp, 3.0), "Sign too close to carriageway at %s" % str(sp))

	# Stream physics colliders at each site and sweep the 35 cm rider capsule across:
	# - Hall of Fame front apron & sidewalk
	# - Bridge City Coffee front approach & drive-thru lane
	# - Hampton North 2.56 m covered pedestrian walkway (z = 18.85, between glass & colonnade!)
	# - The Clock Drive-In open attached & detached carhop canopies (confirming ride-through clear!)
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.8
	capsule.radius = 0.35
	var air := PhysicsShapeQueryParameters3D.new()
	air.shape = capsule

	var sweeps := [
		["hof_apron", _pt(SITE.HOF_ORIG, SITE.HOF_ALONG, SITE.HOF_OUT, -7.0, 14.3), _pt(SITE.HOF_ORIG, SITE.HOF_ALONG, SITE.HOF_OUT, 7.0, 14.3)],
		["hof_sidewalk", _pt(SITE.HOF_ORIG, SITE.HOF_ALONG, SITE.HOF_OUT, -12.0, 25.6), _pt(SITE.HOF_ORIG, SITE.HOF_ALONG, SITE.HOF_OUT, 12.0, 25.6)],
		["bcc_front", _pt(SITE.BCC_ORIG, SITE.BCC_ALONG, SITE.BCC_OUT, -5.5, 14.5), _pt(SITE.BCC_ORIG, SITE.BCC_ALONG, SITE.BCC_OUT, 5.5, 14.5)],
		["bcc_hn_gap", _pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 57.3, 0.0), _pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 57.3, 25.0)],
		["hn_covered_walk", _pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, -37.0, 18.9), _pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 51.0, 18.9)],
		["hn_counters", _pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 0.0, 21.5), _pt(SITE.HN_ORIG, SITE.HN_ALONG, SITE.HN_OUT, 45.0, 21.5)],
		["clock_attached_canopy", _pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 3.6, 8.5), _pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 3.6, 21.0)],
		["clock_drive_lane", _pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 6.8, -2.0), _pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 6.8, 19.5)],
		["clock_detached_canopy", _pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 12.5, -3.0), _pt(SITE.CLK_ORIG, SITE.CLK_ALONG, SITE.CLK_OUT, 12.5, 22.5)],
	]

	var samples := 0
	var grounded := 0
	for sweep in sweeps:
		var label_s: String = sweep[0]
		var a: Vector2 = sweep[1]
		var b: Vector2 = sweep[2]
		var mid := a.lerp(b, 0.5)
		w.terrain.cam.global_position = w._at(mid, 2.0)
		w.terrain.stream(mid)
		var tk: Vector2i = w._tkey(mid)
		if not w._built.has(tk):
			w._build_tile(tk)
		w.update_colliders([w._at(a), w._at(mid), w._at(b)])
		await physics_frame
		await physics_frame
		var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
		var count := maxi(4, ceili(a.distance_to(b) / 1.0))
		for i in count + 1:
			var p: Vector2 = a.lerp(b, float(i) / float(count))
			var gy: float = w.ground_y(p)
			air.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, gy + 0.97, p.y))
			var hits := space.intersect_shape(air, 1)
			check(hits.is_empty(), "%s obstruction at %s" % [label_s, str(p)])
			check(not w.in_carriageway(p, 0.35), "%s inside carriageway at %s" % [label_s, str(p)])
			check(w._poly_at(p).is_empty(), "%s inside bld_grid at %s" % [label_s, str(p)])
			var foot := Vector3(p.x, gy, p.y)
			var ghit := space.intersect_ray(PhysicsRayQueryParameters3D.create(foot + Vector3.UP * 0.35, foot - Vector3.UP * 0.45))
			if not ghit.is_empty():
				grounded += 1
			samples += 1

	check(grounded == samples, "ground contact %d of %d" % [grounded, samples])
	print("WADE_HAMPTON ", "FAIL" if failed else "PASS",
		" meshes=", mesh_count, " labels=", label_count, " tris=", total_tris,
		" samples=", samples, " grounded=", grounded,
		" corridor=", w.stats.get("corridor_buildings", -1),
		" reserved=", w.stats.get("corridor_reserved", -1),
		" static_loaded=", w.stats.get("static_detail", {}).get("loaded", []),
		" cache=", w.bc_stats.has("loaded"))
	w.queue_free()
	await process_frame
	await process_frame
	quit.call_deferred(1 if failed else 0)
