# Fable #152: accepted pre-Ellis owner/ground check after City OSM road[2719] suppression.
extends SceneTree

const POINTS := [Vector2(-22.6,82.4),Vector2(-18.1,86.3),Vector2(-17.8,82.8),
	Vector2(-19.9,79.1),Vector2(-22.6,78.1),Vector2(-25.2,78.9),
	Vector2(-27.5,82.8),Vector2(-27.0,84.4),Vector2(-24.1,82.4),
	Vector2(-21.0,82.7),Vector2(-20.0,85.5),Vector2(-19.6,86.8)]

func _mesh_height(mesh: MeshInstance3D, p: Vector2) -> float:
	var top := -INF
	var faces: PackedVector3Array = mesh.mesh.get_faces()
	for i in range(0,faces.size()-2,3):
		var a: Vector3 = mesh.global_transform*faces[i]
		var b: Vector3 = mesh.global_transform*faces[i+1]
		var c: Vector3 = mesh.global_transform*faces[i+2]
		var aa := Vector2(a.x,a.z)
		var bb := Vector2(b.x,b.z)
		var cc := Vector2(c.x,c.z)
		var area := (bb-aa).cross(cc-aa)
		if absf(area) < 0.0000001: continue
		var wb := (p-aa).cross(cc-aa)/area
		var wc := (bb-aa).cross(p-aa)/area
		if wb < -0.000001 or wc < -0.000001 or wb+wc > 1.000001: continue
		top = maxf(top,a.y*(1.0-wb-wc)+b.y*wb+c.y*wc)
	return top

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var focus := Vector2(-22.6,82.4)
	world.terrain.cam.global_position = Vector3(focus.x,world.ground_y(focus)+3.0,focus.y)
	world.terrain.stream(focus)
	world.stream([focus],-1.0)
	world.update_colliders([world.terrain.cam.global_position])
	if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
	for frame in 8: await physics_frame
	var meshes := []
	for node: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if node.mesh and (node.name.contains("falls_park_terrain") or node.name.contains("planted_bank") or node.name.begins_with("gis_")):
			meshes.append(node)
	var rows := []
	var holes := 0
	for p in POINTS:
		var source_y: float = world.falls_y(p)
		var dem_y: float = world.terrain.height(p.x,p.y)
		var top_y := maxf(source_y,dem_y)
		var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,top_y+8.0,p.y),Vector3(p.x,top_y-8.0,p.y))
		query.collision_mask = 1
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		var layers := []
		for mesh: MeshInstance3D in meshes:
			var h := _mesh_height(mesh,p)
			if is_finite(h): layers.append({"name":mesh.name,"y":h})
		layers.sort_custom(func(a,b): return a.y > b.y)
		var visible_y: float = float(layers[0].y) if not layers.is_empty() else NAN
		var first_y: float = hit.position.y if hit else NAN
		var hole: bool = layers.is_empty() or hit.is_empty() or absf(first_y-visible_y)>0.05
		holes += int(hole)
		rows.append({"xz":[p.x,p.y],"falls_y":source_y,"dem_y":dem_y,"layers":layers.slice(0,3),
			"first_owner":str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
			"first_y":first_y,"render_hit_gap_m":absf(first_y-visible_y),"hole":hole})
	var report := {"pass":holes==0,"samples":rows.size(),"holes":holes,"rows":rows,
		"city_overlook_replaced":int(world.road_stats.get("city_overlook_replaced",0)),
		"builder_sha256":FileAccess.get_sha256("res://world/world_builder.gd"),
		"falls_sha256":FileAccess.get_sha256("res://world/falls_district.gd"),
		"plan_sha256":FileAccess.get_sha256("res://data/falls_district.json")}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f: f.store_string(JSON.stringify(report,"\t"))
	print("OVERLOOK_HOLE %s samples=%d holes=%d" % ["PASS" if holes==0 else "FAIL",rows.size(),holes])
	quit(0 if holes==0 else 1)
