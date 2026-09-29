# Read-only Terrain3D visual control map state at the #116 connector.
extends SceneTree

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var eye := Vector2(73.0,78.0)
	world.stream([eye],-1)
	world.terrain.stream(eye)
	world.terrain.cam.global_position = Vector3(eye.x,10.0,eye.y)
	for frame in 600:
		await process_frame
		if frame > 30 and world.stream_pending() == 0:
			break
	world.update_colliders([Vector3(eye.x,10.0,eye.y)])
	for frame in 5:
		await physics_frame
	for p in [Vector2(65.563984,73.976398),Vector2(64.75975,72.14522),
		Vector2(62.5,67.0),Vector2(60.37019,63.61416),Vector2(58.6,60.8)]:
		var pos := Vector3(p.x,0.0,p.y)
		var hole: bool = world.terrain.t3d.data.get_control_hole(pos)
		var t3_y: float = world.terrain.t3d.data.get_height(pos)
		var dem_y: float = world.terrain.height(p.x,p.y)
		var surface_y: float = world.surface_y(p)
		var query := PhysicsRayQueryParameters3D.create(Vector3(p.x,20.0,p.y),Vector3(p.x,-30.0,p.y))
		var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(query)
		print("FALLS_T3D_PATH xz=%s hole=%s t3_height=%s dem_height=%.6f surface_y=%.6f walk_top=%.6f first=%s first_y=%s" % [
			p,hole,t3_y,dem_y,surface_y,surface_y+0.055,
			str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
			str(hit.position.y) if not hit.is_empty() else "none"])
	quit()
