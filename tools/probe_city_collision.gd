# Read-only first-two-second collision trace for the native city benchmark.
# Run with isolated user data and the normal --bench=city arguments.
extends SceneTree

class Probe extends Node:
	func _physics_process(_dt: float):
		var bench = get_node("/root/Bench")
		if bench.state != "run" or bench._game_t > 2.0: return
		var main = get_node_or_null("/root/Main")
		var p = main.me() if main else null
		if p == null: return
		var terrain = main.get_node("World").terrain
		var collision = terrain.t3d.get_collision()
		var rid: RID = collision.get_rid()
		var at: Vector3 = p.global_position
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * (1.5 if p.is_on_floor() else 60.0))
		q.exclude = [p.get_rid(), rid]
		var hit: Dictionary = p.get_world_3d().direct_space_state.intersect_ray(q)
		var th: float = terrain.height(at.x, at.z)
		var row := {"game_t": bench._game_t, "frame": Engine.get_physics_frames(), "at": at, "velocity": p.velocity,
			"speed": p.speed, "floor": p.is_on_floor(), "terrain_height": th,
			"control_hole": terrain.t3d.data.get_control_hole(at), "near_hole": p._near_hole(at),
			"terrain_excluded": p._falls_hole_terrain_rid == rid,
			"support": {"path": str(hit.collider.get_path()), "at": hit.position, "normal": hit.normal,
				"shape": hit.shape, "safe": hit.position.y >= th - 0.3 or th > at.y + 0.3} if not hit.is_empty() else {}}
		# Read the actual physics shapes, not only the control-map hole flag.
		var shapes := []
		var body_xf: Transform3D = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM)
		for i in PhysicsServer3D.body_get_shape_count(rid):
			var local_xf := PhysicsServer3D.body_get_shape_transform(rid, i)
			if not is_equal_approx(local_xf.basis.x.length(), terrain.px): continue
			var shape := PhysicsServer3D.body_get_shape(rid, i)
			var data = PhysicsServer3D.shape_get_data(shape)
			if not data is Dictionary or not data.has("heights"): continue
			var xf: Transform3D = body_xf * local_xf
			var local := xf.affine_inverse() * at
			var width := int(data.width)
			var depth := int(data.depth)
			if absf(local.x) > (width - 1) * 0.5 + 4.0 or absf(local.z) > (depth - 1) * 0.5 + 4.0: continue
			var heights: PackedFloat32Array = data.heights
			var nearest := INF
			var nearest_at := Vector3.ZERO
			var bad := 0
			for v in heights.size():
				if is_finite(heights[v]): continue
				bad += 1
				var vertex: Vector3 = xf * Vector3(v % width - (width - 1) * 0.5, 0, v / width - (depth - 1) * 0.5)
				var distance := Vector2(vertex.x - at.x, vertex.z - at.z).length()
				if distance < nearest:
					nearest = distance
					nearest_at = vertex
			shapes.append({"index": i, "nonfinite": bad, "nearest_distance": nearest, "nearest_at": nearest_at, "origin": xf.origin, "basis": xf.basis, "width": width})
		row.shapes = shapes
		print("CITY_COLLISION ", JSON.stringify(row))

func _initialize():
	var probe := Probe.new()
	probe.process_physics_priority = -100  # before the player; warnings follow the matching frame record
	root.add_child(probe)
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
