# Focused dynamic Terrain3D collider-hole diagnostic. Not a coverage report.
extends SceneTree

func _initialize():
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	for sample in [
		["park16", Vector2(-8.0, -1674.0)],
		["park40", Vector2(2730.0, 28.0)],
		["road1511", Vector2(-392.29999, 28.0)],
	]:
		var p: Vector2 = sample[1]
		var y: float = world.terrain.height(p.x, p.y)
		world.terrain.cam.global_position = Vector3(p.x, y + 2.0, p.y)
		world.terrain.stream(p)
		world.update_colliders([world.terrain.cam.global_position])
		for frame in 6:
			await physics_frame
		for stage in ["focused", "forced_rebuild"]:
			if stage == "forced_rebuild":
				world.terrain.t3d.get_collision().update(true)
				for frame in 3:
					await physics_frame
			for shift in [Vector2.ZERO, Vector2(2, 0), Vector2(0, 2)]:
				var q: Vector2 = p + shift
				var h: float = world.terrain.height(q.x, q.y)
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 20.0, q.y),
						Vector3(q.x, h - 20.0, q.y)))
				var back: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(q.x, h - 20.0, q.y),
						Vector3(q.x, h + 20.0, q.y)))
				print("MISSING_PROBE %s %s at=%s expected=%.5f hit=%s back_hit=%s collider=%s loaded=%s" % [
					sample[0], stage, q, h, str(hit.get("position", "none")),
					str(back.get("position", "none")),
					str(hit.collider.get_path()) if hit.get("collider") is Node else "none",
					world.terrain.t3d.data.has_region(Vector2i((q / world.terrain._reg_m).floor()))])
		if sample[0] == "park16":
			var data = world.terrain.t3d.data
			var wp := Vector3(p.x, 0.0, p.y)
			print("MISSING_DATA terrain_height=%.5f terrain3d_height=%s control=%s" % [
				y, str(data.get_height(wp)) if data.has_method("get_height") else "unavailable",
				str(data.get_control(wp)) if data.has_method("get_control") else "unavailable"])
		var data = world.terrain.t3d.data
		var holes := []
		var controls := {}
		for dz in range(-8, 9):
			for dx in range(-8, 9):
				var q: Vector2 = p + Vector2(dx, dz) * world.terrain.px
				var control: int = int(data.get_control(Vector3(q.x, 0, q.y)))
				controls[control] = int(controls.get(control, 0)) + 1
				if (control & 4) != 0:
					holes.append([q, control])
		print("MISSING_CONTROL_GRID %s at=%s controls=%s hole_count=%d holes=%s" % [
			sample[0], p, controls, holes.size(), holes.slice(0, 30)])
		for offset in [Vector2.ZERO, Vector2(16, 0), Vector2(-16, 0),
			Vector2(0, 16), Vector2(0, -16), Vector2(32, 32)]:
			var focus: Vector2 = p + offset
			world.terrain.cam.global_position = Vector3(focus.x, y + 2.0, focus.y)
			world.terrain.t3d.get_collision().update(true)
			for frame in 3:
				await physics_frame
			var fixed: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 20.0, p.y),
					Vector3(p.x, y - 20.0, p.y)))
			print("MISSING_SHIFT_FOCUS %s at=%s focus=%s hit=%s collider=%s" % [
				sample[0], p, focus, str(fixed.get("position", "none")),
				str(fixed.collider.get_path()) if fixed.get("collider") is Node else "none"])
		world.terrain.cam.global_position = Vector3(p.x, y + 2.0, p.y)
		world.terrain.t3d.get_collision().update(true)
		for frame in 3:
			await physics_frame
		for dz in range(-16, 17):
			var row := ""
			for dx in range(-16, 17):
				var q: Vector2 = p + Vector2(dx, dz) * 2.0
				var h: float = world.terrain.height(q.x, q.y)
				var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
					PhysicsRayQueryParameters3D.create(Vector3(q.x, h + 20.0, q.y),
						Vector3(q.x, h - 20.0, q.y)))
				row += "X" if hit.is_empty() else "."
			print("MISSING_MAP %s z=%.1f %s" % [sample[0], p.y + dz * 2.0, row])
	quit()
