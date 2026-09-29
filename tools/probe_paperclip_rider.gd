# CharacterBody proof for the road-pinned Paperclip climb in railbed.json.
# Run after the Paperclip ribbon/collider and terrain binary share one source freeze.
extends SceneTree

const STEP_M := 0.8
const FOOT_M := 0.9
const TOP_LIFT_M := 0.2

func _initialize() -> void:
	var output := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.trim_prefix("--out=")
	if output.is_empty():
		push_error("PAPERCLIP_RIDER needs --out=PATH")
		quit(2)
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/railbed.json"))
	if not data.has("paperclip"):
		push_error("PAPERCLIP_RIDER missing railbed.paperclip")
		quit(2)
		return
	var pc: Dictionary = data.paperclip
	var samples := _resample(pc.profile)
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var rider := CharacterBody3D.new()
	rider.collision_layer = 2
	rider.collision_mask = 1
	rider.floor_snap_length = 0.6
	rider.floor_max_angle = 0.8
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	rider.add_child(shape)
	root.add_child(rider)
	var built := {}
	var routes := []
	var failures := []
	for direction in ["uphill", "downhill"]:
		var points: Array = samples.duplicate(true)
		if direction == "downhill":
			points.reverse()
		var contacts := []
		var prev_foot := NAN
		var max_step := 0.0
		var max_gap := 0.0
		for i in points.size():
			var row: Array = points[i]
			var xz := Vector2(float(row[0]), float(row[1]))
			var expected := float(row[2]) + TOP_LIFT_M
			var key := Vector2i(floori(xz.x / world.TILE), floori(xz.y / world.TILE))
			if not built.has(key):
				if not world._built.has(key):
					world._build_tile(key)
				built[key] = true
			var camera := Vector3(xz.x, expected + 2.0, xz.y)
			world.terrain.cam.global_position = camera
			if i == 0 or i % 8 == 0:
				world.terrain.stream(xz)
				world.update_colliders([camera])
				if world.terrain.t3d:
					world.terrain.t3d.get_collision().update(true)
				for frame in 3:
					await physics_frame
			else:
				await physics_frame
			if i == 0:
				rider.global_position = Vector3(xz.x, expected + 3.0 + FOOT_M, xz.y)
				await physics_frame
			else:
				var delta := xz - Vector2(rider.global_position.x, rider.global_position.z)
				rider.velocity = Vector3(delta.x * Engine.physics_ticks_per_second, -4.0, delta.y * Engine.physics_ticks_per_second)
				rider.move_and_slide()
				rider.velocity = Vector3.ZERO
			var horizontal_gap := Vector2(rider.global_position.x, rider.global_position.z).distance_to(xz)
			var support: KinematicCollision3D = null
			for sweep in 12:
				var hit: KinematicCollision3D = rider.move_and_collide(Vector3.DOWN * 0.5)
				if hit != null:
					support = hit
					break
				await physics_frame
			var ray_query := PhysicsRayQueryParameters3D.create(Vector3(xz.x, expected + 2.0, xz.y),
				Vector3(xz.x, expected - 6.0, xz.y))
			ray_query.exclude = [rider.get_rid()]
			var ray := root.get_world_3d().direct_space_state.intersect_ray(ray_query)
			var ray_owner := str(ray.collider.get_path()) if ray.get("collider") is Node else "none"
			var owner := str(support.get_collider().get_path()) if support != null and support.get_collider() is Node else "none"
			var foot := rider.global_position.y - FOOT_M
			var gap := absf(foot - expected)
			var step := absf(foot - prev_foot) if is_finite(prev_foot) else 0.0
			max_step = maxf(max_step, step)
			max_gap = maxf(max_gap, gap)
			var row_out := {"i": i, "xz": [xz.x, xz.y], "target_top_y": expected,
				"foot_y": foot, "step_m": step, "target_gap_m": gap,
				"horizontal_gap_m": horizontal_gap, "owner": owner,
				"ray_owner": ray_owner, "ray_y": ray.position.y if not ray.is_empty() else null}
			contacts.append(row_out)
			if horizontal_gap > 0.05 or support == null or support.get_normal().dot(Vector3.UP) < 0.4 \
					or gap > 0.05 or step > 0.05:
				row_out["reason"] = "horizontal_block" if horizontal_gap > 0.05 else \
					"no_support" if support == null else "nonfloor" if support.get_normal().dot(Vector3.UP) < 0.4 else \
					"top_gap" if gap > 0.05 else "step_over_5cm"
				failures.append(row_out.duplicate(true))
			prev_foot = foot
		routes.append({"direction": direction, "samples": points.size(), "max_step_m": max_step,
			"max_target_gap_m": max_gap, "contacts": contacts})
	var report := {"schema": 1, "feature": pc.id, "grade": pc.grade,
		"method": "CharacterBody3D radius .35m height 1.8m along <=.8m profile segments, 0.5m incremental downward sweeps and independent rays; both directions",
		"routes": routes, "failures": failures}
	var file := FileAccess.open(output, FileAccess.WRITE)
	file.store_string(JSON.stringify(report) + "\n")
	file.close()
	print("PAPERCLIP_RIDER directions=%d samples=%d failures=%d" % [routes.size(), samples.size(), failures.size()])
	quit(int(not failures.is_empty()))

func _resample(profile: Array) -> Array:
	var out := [profile[0]]
	for i in profile.size() - 1:
		var a: Array = profile[i]
		var b: Array = profile[i + 1]
		var d := Vector2(float(a[0]), float(a[1])).distance_to(Vector2(float(b[0]), float(b[1])))
		var count := maxi(1, ceili(d / STEP_M))
		for j in range(1, count + 1):
			var t := float(j) / count
			out.append([lerpf(float(a[0]), float(b[0]), t), lerpf(float(a[1]), float(b[1]), t),
				lerpf(float(a[2]), float(b[2]), t)])
	return out
