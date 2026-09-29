# Real Terrain3D support at the northern Travelers Rest focus edge, beyond the
# surveyed heightmap. Run with fresh XDG_DATA_HOME:
# godot --headless --path game --fixed-fps 60 -s ../tools/check_focus_terrain_extent.gd
extends SceneTree

func _initialize():
	var terrain: Node3D = load("res://world/terrain.gd").new()
	var point := Vector2(-5682.0, -15261.0)
	terrain.focus0 = point
	terrain.radius = 1300.0
	root.add_child(terrain)
	for i in 12:
		await physics_frame
	var expected: float = terrain.height(point.x, point.y)
	var query := PhysicsRayQueryParameters3D.create(
		Vector3(point.x, expected + 15.0, point.y),
		Vector3(point.x, expected - 15.0, point.y))
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
	var actual: float = hit.position.y if hit else NAN
	var valid := hit and absf(actual - expected) <= 0.05
	print("FOCUS_EXTENT north_tr point=%s height=%.3f collider=%.3f delta=%.3f loaded=%s" % [
		point, expected, actual, actual - expected,
		terrain.t3d != null and terrain.t3d.data.has_region(Vector2i((point / terrain._reg_m).floor()))])
	print("FOCUS_EXTENT %s" % ("PASS" if valid else "FAIL"))
	quit(int(not valid))
