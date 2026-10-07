# Focused P13 probe: all named fast-travel hubs must land on open, collider-backed ground.
# Run from game/: godot --headless --path . -s ../tools/check_fast_travel_spawns.gd
extends SceneTree

const GROUND_RAY = preload("res://world/ground_ray.gd")
const FOCUS = preload("res://world/focus.gd")

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	var world: Node3D = main.get_node("World")
	if "--all-map-geometry" in OS.get_cmdline_user_args():
		var tested := 0
		var failures := 0
		var worst_ms := 0
		var old_furman: Vector3 = main.lmx.furman_bell_tower * Vector3(0, 0, -15)
		for source in ["old_furman_pin"] + main.lm.keys():
			var target: Vector2 = Vector2(old_furman.x, old_furman.z) if source == "old_furman_pin" else Vector2(main.lm[source].x, main.lm[source].z)
			if not FOCUS.contains(target): continue
			var start_ms := Time.get_ticks_msec()
			var q: Vector2 = main._travel_open_xz(target)
			worst_ms = maxi(worst_ms, Time.get_ticks_msec() - start_ms)
			var clear: bool = q.is_finite() and world._poly_at(q).is_empty()
			var landmark_clear: bool = clear and not world._under_landmark(q)
			if clear and not landmark_clear and source in ["old_furman_pin", "furman_bell_tower"]:
				var local: Vector3 = world.landmarks.furman_bell_tower.global_transform.affine_inverse() * main.ground(q)
				landmark_clear = absf(local.x) < 4.0 and local.z >= 28.0 and local.z <= 40.0
			clear = clear and landmark_clear
			tested += 1
			if not clear:
				failures += 1
				print("TRAVEL_MAP_FAIL %s requested=%s resolved=%s landmark=%s" % [source, target, q, world._under_landmark(q) if q.is_finite() else "none"])
		print("TRAVEL_MAP_RESULT failures=%d tested=%d worst_ms=%d" % [failures, tested, worst_ms])
		quit(1 if failures else 0)
		return
	var player: CharacterBody3D = main.me()
	player.parked = true
	var failed := 0
	for hub in main.hubs():
		var name: String = hub[0]
		var requested: Vector3 = hub[1]
		var q: Vector2 = main._travel_open_xz(Vector2(requested.x, requested.z))
		if not q.is_finite():
			print("TRAVEL_SPAWN FAIL %s no finite open candidate" % name)
			failed += 1
			continue
		world.terrain.stream(q)
		world.stream([q], -1.0)
		player.global_position = main.ground(q) + Vector3.UP
		world.update_colliders([player.global_position])
		for settle_frame in 16:
			await physics_frame
		var ground: Vector3 = main.ground(q)
		var ray := PhysicsRayQueryParameters3D.create(ground + Vector3.UP * 8.0, ground + Vector3.DOWN * 6.0)
		ray.exclude = [player.get_rid()]
		var hit: Dictionary = GROUND_RAY.intersect(main.get_world_3d().direct_space_state, ray)
		var in_building: bool = not world._poly_at(q).is_empty()
		var in_landmark: bool = world._under_landmark(q)
		var supported: bool = not hit.is_empty() and absf(hit.position.y - ground.y) < 1.0 and hit.normal.y > 0.65
		var landmark_clear: bool = not in_landmark
		var tower_local := Vector3.INF
		if name == "Furman":
			tower_local = world.landmarks.furman_bell_tower.global_transform.affine_inverse() * ground
			landmark_clear = absf(tower_local.x) < 4.0 and tower_local.z >= 28.0 and tower_local.z <= 40.0
		var ok: bool = not in_building and landmark_clear and supported
		print("TRAVEL_SPAWN %s %s requested=%s resolved=%s building=%s landmark=%s support=%s hit=%s tower_local=%s" % [
			"PASS" if ok else "FAIL", name, requested.snappedf(0.1), ground.snappedf(0.1),
			in_building, in_landmark, supported, hit.get("collider", null), tower_local.snappedf(0.1)])
		failed += int(not ok)
	print("TRAVEL_SPAWN_RESULT failures=%d hubs=%d" % [failed, main.hubs().size()])
	quit(1 if failed else 0)
