extends SceneTree
## Headless native verification & clearance check for Expo / Tower Drive / GMU
## features (res://world/expo_drive.gd). Uses the real terrain, collision world,
## road carriageway queries, and shared 35 cm rider capsule.
const SITE = preload("res://world/expo_drive.gd")
var failed := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, why: String):
	if not ok:
		print("FAIL ", why)
		failed += 1

func run():
	var w = load("res://world/world_builder.gd").new()
	w.force_quality = "High"
	w.prepared_boot = true
	w.async_boot = true
	root.add_child(w)
	await w.build()
	w._bc_late_step(1e9)
	w.set_physics_process(false)
	w.set_process(false)

	# Stream tiles covering Convention Center, Tower Drive & 100 Tower Drive GMU
	var focus_pts := [
		Vector2(4172.0, -542.5),
		Vector2(4103.5, -695.0),
		Vector2(4245.0, -650.0),
		Vector2(4482.0, -547.0),
		Vector2(4550.0, -608.0),
	]
	for fp in focus_pts:
		w.terrain.cam.global_position = w._at(fp, 2.0)
		w.terrain.stream(fp)
		var key: Vector2i = w._tkey(fp)
		if not w._built.has(key):
			w._build_tile(key)
		w.update_colliders([w._at(fp)])
	await physics_frame
	await physics_frame

	var node: Node = w.get_node_or_null("ExpoDrive")
	check(node != null, "missing ExpoDrive root node")
	if node == null:
		quit(1)
		return

	# Count meshes, labels, colliders & triangles
	var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
	var labels: Array = node.find_children("*", "Label3D", true, false)
	var cols: Array = node.find_children("*", "CollisionShape3D", true, false)
	var tris := 0
	for m: MeshInstance3D in meshes:
		if m.mesh:
			tris += m.mesh.get_faces().size() / 3
	check(meshes.size() >= 8 and meshes.size() <= 16, "mesh batch count=%d" % meshes.size())
	check(tris > 500 and tris < 12000, "triangle budget=%d" % tris)
	check(labels.size() >= 6, "label count=%d" % labels.size())
	check(cols.size() >= 10, "collider count=%d" % cols.size())

	# 1. Verify key built structures are NOT inside any mapped roadway carriageway
	var struct_checks := [
		["GCC Woodside SW", SITE.gcc_world(-76.6, 39.7)],
		["GCC Woodside NW", SITE.gcc_world(-49.9, -84.5)],
		["GCC Portico Canopy SW", SITE.gcc_world(-22.0, 65.5)],
		["GCC Portico Canopy NE", SITE.gcc_world(13.0, 65.5)],
		["GCC Stone Sign Wall", SITE.gcc_world(23.0, 62.6)],
		["GCC Hall 2 Front", SITE.gcc_world(148.0, 57.0)],
		["GCC Hall 3 Front", SITE.gcc_world(299.0, 42.1)],
		["Tower Gateway Monument", SITE.GW_ORIGIN],
		["Tower South Lawn Circle", SITE.LAWN_CIRCLE],
		["GMU Island Sign", SITE.GMU_SIGN],
		["GMU Island Flag Center", SITE.GMU_ISLAND],
		["Hangar 101", SITE.H101_ORIGIN],
		["Hangar 103", SITE.H103_ORIGIN],
		["Vintage Taildragger", SITE.PLANE_ORIGIN],
	]
	for item in struct_checks:
		var pt: Vector2 = item[1]
		check(not w.in_carriageway(pt, 2.0), "structure inside roadway: %s at %s" % [item[0], str(pt)])
		check(not w._poly_at(pt).is_empty(), "structure missing _index_poly reservation: %s" % item[0])

	# 2. Verify zero overlap with existing GMU AirportRoadFlightLessonsSign (4540.7, -514.3)
	# and kgmu_terminal center (4554.0, -546.6)
	var existing_sign := Vector2(4540.74, -514.32)
	var terminal_c := Vector2(4554.0, -546.6)
	check(SITE.GMU_SIGN.distance_to(existing_sign) > 50.0, "GMU island sign too close to flight lessons sign")
	check(SITE.H101_ORIGIN.distance_to(terminal_c) > 45.0, "Hangar 101 too close to terminal")
	check(SITE.PLANE_ORIGIN.distance_to(terminal_c) > 55.0, "Vintage plane too close to terminal")

	# 3. Rider capsule clearance sweep along actual streets & walkable plazas!
	var space: PhysicsDirectSpaceState3D = w.get_world_3d().direct_space_state
	var air := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.height = 1.8
	cap.radius = 0.35
	air.shape = cap

	var sweep_paths := [
		# Tower Drive eastbound carriageway past Convention Center & into GMU loop
		["Tower Dr EB", Vector2(4110.0, -521.0), Vector2(4450.0, -536.0)],
		# Tower Drive loop north arm & south arm around the 100 Tower Dr island
		["GMU Loop North", Vector2(4455.0, -544.0), Vector2(4510.0, -578.0)],
		["GMU Loop South", Vector2(4455.0, -534.0), Vector2(4515.0, -512.0)],
		# Eisenhower Drive passing the Woodside circular arrival plaza
		["Eisenhower Dr", Vector2(4035.0, -700.0), Vector2(4152.0, -560.0)],
		# Exposition Drive passing the Convention Center main entrance portico
		["Exposition Dr", Vector2(4254.0, -540.0), Vector2(4365.0, -720.0)],
		# Walkable plaza path: Eisenhower circular plaza rim walk (outside 5.9 m planter!)
		["Eisenhower Plaza Walk", Vector2(4094.0, -695.0), Vector2(4103.5, -685.5)],
		# Walkable drop-off walkway directly under the Exposition Drive brick-pier canopy
		["Expo Canopy Walk", SITE.gcc_world(-18.0, 62.6), SITE.gcc_world(10.0, 62.6)],
	]
	var samples := 0
	var clear_samples := 0
	var grounded := 0
	for seg in sweep_paths:
		var seg_name: String = seg[0]
		var a: Vector2 = seg[1]
		var b: Vector2 = seg[2]
		var mid := a.lerp(b, 0.5)
		w.terrain.cam.global_position = w._at(mid, 2.0)
		w.terrain.stream(mid)
		w.update_colliders([w._at(mid)])
		await physics_frame
		var steps := maxi(4, ceili(a.distance_to(b) / 2.0))
		for i in steps + 1:
			var p := a.lerp(b, float(i) / steps)
			var h: float = w.ground_y(p)
			air.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, h + 1.0, p.y))
			var hits := space.intersect_shape(air, 1)
			var ok_hit := hits.is_empty()
			if not ok_hit:
				print("  OBSTRUCTION on %s at %s: %s" % [seg_name, str(p), str(hits)])
			check(ok_hit, "rider capsule obstruction on %s at %s" % [seg_name, str(p)])
			if ok_hit:
				clear_samples += 1
			var ray := PhysicsRayQueryParameters3D.create(
				Vector3(p.x, h + 0.5, p.y), Vector3(p.x, h - 0.8, p.y))
			if not space.intersect_ray(ray).is_empty():
				grounded += 1
			samples += 1

	check(clear_samples == samples, "clear samples %d / %d" % [clear_samples, samples])
	check(grounded == samples, "ground contact %d / %d" % [grounded, samples])
	# Verify physical collider actually blocks walking into Convention Center & GMU monument
	var gcc_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(SITE.gcc_world(-49.0, 44.0).x, w.ground_y(SITE.gcc_world(-49.0, 44.0)) + 2.0, SITE.gcc_world(-49.0, 44.0).y),
		Vector3(SITE.gcc_world(-49.0, 36.0).x, w.ground_y(SITE.gcc_world(-49.0, 44.0)) + 2.0, SITE.gcc_world(-49.0, 36.0).y)))
	check(not gcc_hit.is_empty(), "missing physical wall collider on Convention Center")

	print("EXPO_DRIVE ", "FAIL" if failed else "PASS",
		" meshes=", meshes.size(), " tris=", tris, " labels=", labels.size(),
		" colliders=", cols.size(), " clear=", clear_samples, "/", samples,
		" grounded=", grounded, "/", samples, " cache=", w.bc_stats.has("loaded"))
	w.queue_free()
	await process_frame
	await process_frame
	quit.call_deferred(1 if failed else 0)
