# Exact saddle and Main Street contacts must match the triangle Terrain3D
# actually renders and collides with, including the WP1 north vista ring.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var checks := [
		["park42_high", Vector2(-1386.0, -986.0)],
		["park42_low", Vector2(-1390.0, -986.0)],
		["park43_saddle", Vector2(-1026.0, -650.0)],
		["main_street_gap", Vector2(425.2365, -1206.7239)],
		["north_vista", Vector2(-5682.0, -15261.0)],
	]
	var good := true
	for entry in checks:
		var label: String = entry[0]
		var p: Vector2 = entry[1]
		var expected: float = world.terrain.height(p.x, p.y)
		world.terrain.cam.global_position = Vector3(p.x, expected + 2.0, p.y)
		world.terrain.stream(p)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 5:
			await physics_frame
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(Vector3(p.x, expected + 0.3, p.y),
				Vector3(p.x, expected - 5.0, p.y)))
		var actual: float = float(hit.position.y) if not hit.is_empty() else NAN
		var delta := actual - expected
		var road_y: float = world.ground_y(p) if label == "main_street_gap" else NAN
		var passed := is_finite(delta) and absf(delta) <= 0.05
		if label == "main_street_gap":
			passed = passed and absf(actual - road_y) <= 0.35
		print("TERRAIN_TRIANGLE %s at=%s terrain_y=%.6f collider_y=%.6f delta=%.6f road_y=%s collider=%s pass=%s" % [
			label, p, expected, actual, delta, str(road_y),
			str(hit.collider.get_path()) if hit.get("collider") is Node else "none", passed])
		good = good and passed
	print("TERRAIN_TRIANGLE %s" % ("PASS" if good else "FAIL"))
	quit(int(not good))
