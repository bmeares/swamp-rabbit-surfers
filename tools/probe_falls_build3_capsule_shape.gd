# Inspect the live Terrain3D HeightMapShape3D tiles behind the five Falls NPC
# ground-ray warnings. This reads PhysicsServer3D shapes; it changes no physics.
extends SceneTree

const FALLS_RAYS := [Vector2(58.0,62.0)]
const COMPARISON := Vector2(128.0, 192.0)

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var t = world.terrain
	var focus := Vector2(58.0, 62.0)
	t.cam.global_position = Vector3(focus.x, t.height(focus.x, focus.y) + 3.0, focus.y)
	t.stream(focus)
	var collision = t.t3d.get_collision()
	collision.update(true)
	for frame in 10:
		await physics_frame
	var ps := PhysicsServer3D
	var body: RID = collision.get_rid()
	var all_shapes := []
	var matched := {}
	for i in ps.body_get_shape_count(body):
		var shape: RID = ps.body_get_shape(body, i)
		var data = ps.shape_get_data(shape)
		if not data is Dictionary or not data.has("heights"):
			continue
		var xf: Transform3D = ps.body_get_shape_transform(body, i)
		var heights: PackedFloat32Array = data.heights
		var nonfinite := 0
		var nan_count := 0
		var inf_count := 0
		var bad_first := []
		for h in heights.size():
			if is_nan(heights[h]):
				nan_count += 1
			elif is_inf(heights[h]):
				inf_count += 1
			if not is_finite(heights[h]):
				nonfinite += 1
				if bad_first.size() < 12:
					bad_first.append(h)
		var width: int = int(data.width)
		var depth: int = int(data.depth)
		var half_x: float = float(width - 1) * xf.basis.x.length() * 0.5
		var half_z: float = float(depth - 1) * xf.basis.z.length() * 0.5
		var rec := {"shape_index": i, "origin": [xf.origin.x, xf.origin.y, xf.origin.z],
			"width": width, "depth": depth, "height_count": heights.size(),
			"nan_count": nan_count, "inf_count": inf_count, "nan_or_inf_count": nonfinite,
			"nonfinite_indices_first12": bad_first,
			"bounds_x": [xf.origin.x-half_x, xf.origin.x+half_x],
			"bounds_z": [xf.origin.z-half_z, xf.origin.z+half_z]}
		all_shapes.append(rec)
		for ri in FALLS_RAYS.size():
			var p: Vector2 = FALLS_RAYS[ri]
			if p.x >= rec.bounds_x[0] and p.x <= rec.bounds_x[1] and p.y >= rec.bounds_z[0] and p.y <= rec.bounds_z[1]:
				matched.get_or_add(str(ri), []).append(rec)
		if COMPARISON.x >= rec.bounds_x[0] and COMPARISON.x <= rec.bounds_x[1] and COMPARISON.y >= rec.bounds_z[0] and COMPARISON.y <= rec.bounds_z[1]:
			matched.get_or_add("comparison", []).append(rec)
	var ray_rows := []
	for ri in FALLS_RAYS.size():
		var p: Vector2 = FALLS_RAYS[ri]
		var expected: float = world.ground_y(p)
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(p.x,expected+15.0,p.y),Vector3(p.x,expected-15.0,p.y))
		query.collision_mask = 1
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		ray_rows.append({"xz": [p.x,p.y], "terrain_control_hole": t.t3d.data.get_control_hole(Vector3(p.x,0,p.y)),
			"shape_indices": matched.get(str(ri), []).map(func(r): return r.shape_index),
			"shape_nonfinite": matched.get(str(ri), []).map(func(r): return r.nan_or_inf_count),
			"ground_y":expected,"first_hit_y":hit.position.y if hit else null,
			"first_owner":str(hit.collider.get_path()) if hit.get("collider") is Node else "none"})
	var result := {"schema": 1, "focus": [focus.x,focus.y], "camera": [t.cam.global_position.x,t.cam.global_position.y,t.cam.global_position.z],
		"shape_count": ps.body_get_shape_count(body), "heightmap_shapes": all_shapes.size(),
		"falls_rays": ray_rows, "falls_shapes": [],
		"comparison": {"xz": [COMPARISON.x,COMPARISON.y], "shape_indices": matched.get("comparison", []).map(func(r): return r.shape_index),
			"control_hole": t.t3d.data.get_control_hole(Vector3(COMPARISON.x,0,COMPARISON.y)),
			"shape_nonfinite": matched.get("comparison", []).map(func(r): return r.nan_or_inf_count)}}
	var used := {}
	for key in matched:
		if key == "comparison":
			continue
		for rec in matched[key]:
			used[rec.shape_index] = rec
	result.falls_shapes = used.values()
	print("FALLS_HEIGHTMAP_NAN ",JSON.stringify(result))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var f := FileAccess.open(arg.trim_prefix("--report="),FileAccess.WRITE)
			if f:
				f.store_string(JSON.stringify(result,"\t")+"\n")
	quit()
