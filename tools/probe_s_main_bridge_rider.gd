# Physical bike-sized capsule traverse across the white S Main bridge.
# Run: godot --headless --path game -s ../tools/probe_s_main_bridge_rider.gd
extends SceneTree

const ROAD := [Vector2(1.2, -81.5), Vector2(-17.7, -56.4), Vector2(-22.6, -49.4),
	Vector2(-27.4, -42.6), Vector2(-48.4, -12.8)]

func _initialize() -> void:
	var world: Node3D = load("res://world/world_builder.gd").new()
	root.add_child(world)
	await process_frame
	var rider := CharacterBody3D.new()
	rider.collision_layer = 2
	rider.collision_mask = 1
	rider.floor_snap_length = 0.6
	rider.floor_max_angle = 0.8
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	collision.shape = capsule
	rider.add_child(collision)
	root.add_child(rider)
	var path := PackedVector2Array()
	for seg in ROAD.size() - 1:
		var a: Vector2 = ROAD[seg]
		var b: Vector2 = ROAD[seg + 1]
		var n := ceili(a.distance_to(b) / 1.0)
		for i in n:
			path.append(a.lerp(b, float(i) / n))
	path.append(ROAD[-1])
	var first := path[0]
	rider.global_position = Vector3(first.x, world.surface_y(first) + 1.4, first.y)
	world.terrain.cam.global_position = rider.global_position
	world.terrain.stream(first)
	world.stream([first], -1.0)
	world.update_colliders([rider.global_position])
	if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
	for frame in 8: await physics_frame
	var blocked := 0
	var unsupported := 0
	var max_gap := 0.0
	var max_step := 0.0
	var last_foot := NAN
	for i in path.size():
		var q := path[i]
		if i % 12 == 0:
			world.terrain.cam.global_position = Vector3(q.x, world.surface_y(q) + 2.0, q.y)
			world.terrain.stream(q)
			world.update_colliders([world.terrain.cam.global_position])
			if world.terrain.t3d: world.terrain.t3d.get_collision().update(true)
			for frame in 2: await physics_frame
		var delta := q - Vector2(rider.global_position.x, rider.global_position.z)
		rider.velocity = Vector3(delta.x * Engine.physics_ticks_per_second, -4.0, delta.y * Engine.physics_ticks_per_second)
		rider.move_and_slide()
		rider.velocity = Vector3.ZERO
		var support: KinematicCollision3D = null
		for sweep in 10:
			support = rider.move_and_collide(Vector3.DOWN * 0.5)
			if support: break
			await physics_frame
		var horizontal_gap := Vector2(rider.global_position.x, rider.global_position.z).distance_to(q)
		var foot_y := rider.global_position.y - 0.9
		var target_y: float = world.surface_y(q) + float(world.Y.roads)
		var gap := absf(foot_y - target_y)
		max_gap = maxf(max_gap, gap)
		if is_finite(last_foot): max_step = maxf(max_step, absf(foot_y - last_foot))
		last_foot = foot_y
		if horizontal_gap > 0.2: blocked += 1
		if support == null or support.get_normal().y < 0.6 or gap > 0.35: unsupported += 1
		if i % 12 == 0 or i == path.size() - 1:
			print("S_MAIN_RIDER_SAMPLE i=%d xz=%s target=%.3f foot=%.3f gap=%.3f horizontal=%.3f support=%s" % [
				i, q.snappedf(0.1), target_y, foot_y, gap, horizontal_gap, support != null])
		await physics_frame
	var pass_ := blocked == 0 and unsupported == 0 and max_step < 0.35
	print("S_MAIN_RIDER %s samples=%d blocked=%d unsupported=%d max_gap=%.3f max_step=%.3f builder=%s terrain=%s" % [
		"PASS" if pass_ else "FAIL", path.size(), blocked, unsupported, max_gap, max_step,
		FileAccess.get_sha256("res://world/world_builder.gd"), FileAccess.get_sha256("res://world/terrain.gd")])
	quit(0 if pass_ else 1)
