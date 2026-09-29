# Read-only S Main Street blocker scan; run against exact interim and current projects.
extends SceneTree

const ROAD_IDS := [1623,1622]
const STEP_M := 3.0

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var road_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var pts := []
	for ri in ROAD_IDS:
		var road: Dictionary = road_data.roads[ri]
		for j in range(road.pts.size()-1):
			var aa: Array = road.pts[j]
			var bb: Array = road.pts[j+1]
			var a := Vector2(float(aa[0]),float(aa[1]))
			var b := Vector2(float(bb[0]),float(bb[1]))
			var steps := maxi(1,ceili(a.distance_to(b)/STEP_M))
			for i in steps:
				pts.append({"road_index":ri,"p":a.lerp(b,float(i)/steps)})
	var last: Array = road_data.roads[ROAD_IDS[-1]].pts[-1]
	pts.append({"road_index":ROAD_IDS[-1],"p":Vector2(float(last[0]),float(last[1]))})
	var focus := Vector2(-100,20)
	world.terrain.cam.global_position = Vector3(focus.x,world.ground_y(focus)+3.0,focus.y)
	world.terrain.stream(focus)
	world.stream([focus],-1.0)
	world.update_colliders([world.terrain.cam.global_position])
	if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
	for frame in 8: await physics_frame
	var rows := []
	var high := []
	var previous_expected := NAN
	for i in pts.size():
		var p: Vector2 = pts[i].p
		var expected: float = world.surface_y(p) + float(world.Y.roads)
		if i % 16 == 0:
			world.terrain.cam.global_position = Vector3(p.x,expected+2.0,p.y)
			world.terrain.stream(p)
			world.update_colliders([world.terrain.cam.global_position])
			if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
			for frame in 3: await physics_frame
		var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,expected+10.0,p.y),Vector3(p.x,expected-10.0,p.y))
		query.collision_mask = 1
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		var above: float = hit.position.y-expected if hit else NAN
		var row := {"road_index":pts[i].road_index,"xz":[p.x,p.y],"expected_road_y":expected,
			"first_y":hit.position.y if hit else null,"first_owner":str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
			"above_road_m":above,"expected_step_m":expected-previous_expected if is_finite(previous_expected) else null}
		rows.append(row)
		if not hit or above > 0.5 or (is_finite(previous_expected) and absf(expected-previous_expected)>0.6): high.append(row)
		previous_expected = expected
	var report := {"samples":rows.size(),"high_or_missing":high.size(),"offenders":high,"rows":rows,
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"downtown_catalog_sha256":FileAccess.get_sha256("res://assets/v2/downtown/downtown_catalog.json")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(report,"\t"))
	print("P19_STREET samples=%d high_or_missing=%d builder=%s" % [rows.size(),high.size(),report.builder_sha256])
	quit(0)
