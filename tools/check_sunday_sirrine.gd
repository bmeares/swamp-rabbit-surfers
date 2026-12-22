# Run with Godot 4.8 --path game --script ../tools/check_sunday_sirrine.gd
# Exercises the imported scenes, including Godot's -colonly conversion.
extends SceneTree

var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	if not ok:
		push_error(detail)
		errors += 1

func run() -> void:
	var original := PackedByteArray()
	for suffix in ["", "_lod1"]:
		var path := "res://assets/v2/landmarks/sirrine_stadium%s.glb" % suffix
		var ps := load(path) as PackedScene
		if ps == null:
			check(false, "Missing " + path)
			continue
		var stadium := ps.instantiate() as Node3D
		root.add_child(stadium)
		await physics_frame
		await physics_frame
		var meshes := stadium.find_children("*", "MeshInstance3D", true, false)
		check(meshes.size() == 1, path + " visual batches")
		for mesh: MeshInstance3D in meshes:
			check(mesh.mesh.get_surface_count() == 1, path + " material batches")
			var bounds := AABB(Vector3(-60, 0, -88), Vector3(120, 25.69, 166))
			check(mesh.get_aabb().is_equal_approx(bounds), path + " extents")
			var mat := mesh.get_active_material(0) as BaseMaterial3D
			check(mat != null and mat.vertex_color_use_as_albedo and mat.emission_enabled, path + " shading")
			if mat:
				check(mat.albedo_texture != null and mat.normal_texture != null and mat.emission_texture != null, path + " external maps")
			var triangles: int = mesh.mesh.surface_get_array_index_len(0) / 3
			check(triangles > 0 and triangles < (55000 if suffix == "" else 16600), path + " triangle count")
			print(path, " visible triangles ", triangles)
		var markers := {"entrance": Vector3(0, 0, -84), "scoreboard": Vector3(0, 5.6, 73.5),
			"home_goal": Vector3(0, 0, -45.72), "away_goal": Vector3(0, 0, 45.72),
			"field_center": Vector3(0, 0.008, 0), "restroom_entry": Vector3(-52, 0, 67.5)}
		for side in [-1, 1]:
			for end in [-1, 1]:
				markers["light_%d_%d" % [side * 56, end * 54]] = Vector3(side * 56, 24.7, -end * 54)
			for z in [-30, 0, 30]:
				markers["stand_entry_%d_%d" % [side, z]] = Vector3(side * (52.14 if z == 0 else 53.39), 0, -z)
		for key in markers:
			var marker := stadium.find_child(key, true, false) as Node3D
			check(marker != null and marker.global_position.is_equal_approx(markers[key]), path + " " + key)
		var shapes := stadium.find_children("*", "CollisionShape3D", true, false)
		check(shapes.size() == 31, path + " collider count")
		var ctx := HashingContext.new()
		ctx.start(HashingContext.HASH_SHA256)
		for node: CollisionShape3D in shapes:
			var collision := node.shape as ConcavePolygonShape3D
			check(collision != null and not node.disabled, path + " collision")
			if collision:
				ctx.update(var_to_bytes(node.global_transform))
				ctx.update(collision.get_faces().to_byte_array())
		var digest := ctx.finish()
		print(path, " collision SHA256 ", digest.hex_encode())
		if suffix == "":
			original = digest
		else:
			check(digest == original, "Imported LOD collision differs")
		var state := root.world_3d.direct_space_state
		for x in [-5.4, 0.0, 5.4]:
			for y in [0.3, 1.4, 2.2]:
				var ray := PhysicsRayQueryParameters3D.create(Vector3(x, y, -87), Vector3(x, y, -79))
				check(state.intersect_ray(ray).is_empty(), path + " gate blocked at x=" + str(x))
		for z in [-45, 0, 45]:
			var ray := PhysicsRayQueryParameters3D.create(Vector3(0, 1, z), Vector3(0, -1, z))
			var hit := state.intersect_ray(ray)
			check(not hit.is_empty() and absf(hit.position.y) < 0.001, path + " turf collision")
		stadium.free()
	print("Sirrine Stadium failures ", errors)
	quit(1 if errors else 0)
