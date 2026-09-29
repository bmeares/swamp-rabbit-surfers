# Focused 30 Hz Low-tier runtime guard: tier switching, audio surface cadence,
# and the rider ground ray against a streamed collider.
extends SceneTree

var bad := 0

func check(label: String, good: bool, detail: String):
	print("LOW_PHYSICS %s %s %s" % [label, "ok" if good else "FAIL", detail])
	bad += int(not good)

func _initialize():
	load("res://world/env.gd").save_quality("Low")
	call_deferred("run")

func run():
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main  # Audio's runtime finds the active game through current_scene.
	await process_frame
	main._offline()
	while main.get_node_or_null("World") == null or main.me() == null:
		await process_frame
	check("startup", Engine.physics_ticks_per_second == 30 and Engine.max_physics_steps_per_frame == 3 and physics_interpolation,
		"ticks=%d cap=%d interpolation=%s" % [Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, physics_interpolation])
	var p: CharacterBody3D = main.me()
	p.global_position = main.ground(Vector2(-1081.0, -734.5)) + Vector3.UP * 0.7
	var audio: Node = root.get_node("Audio")
	for i in 30: await physics_frame
	var start_count: int = audio._surface_probe_count
	for i in 90: await physics_frame
	var probes: int = audio._surface_probe_count - start_count
	check("audio_10hz", probes >= 27 and probes <= 33, "probes=%d physics_ticks=90" % probes)
	var hit := {}
	for i in 150:
		var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.5,
			p.global_position + Vector3.DOWN * 1.5)
		q.exclude = [p.get_rid()]
		hit = load("res://world/ground_ray.gd").intersect(p.get_world_3d().direct_space_state, q)
		if not hit.is_empty(): break
		await physics_frame
	check("ground_ray", not hit.is_empty(), "hit=%s player=%s" % [str(hit.get("collider", "none")), p.global_position])
	main.env.apply("High")
	await process_frame
	await process_frame
	check("high_restore", Engine.physics_ticks_per_second == 60 and Engine.max_physics_steps_per_frame == 8 and not physics_interpolation,
		"ticks=%d cap=%d interpolation=%s" % [Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, physics_interpolation])
	main.env.apply("Low")
	await process_frame
	await process_frame
	check("low_restore", Engine.physics_ticks_per_second == 30 and Engine.max_physics_steps_per_frame == 3 and physics_interpolation,
		"ticks=%d cap=%d interpolation=%s" % [Engine.physics_ticks_per_second, Engine.max_physics_steps_per_frame, physics_interpolation])
	print("LOW_PHYSICS %s" % ("PASS" if bad == 0 else "FAIL count=%d" % bad))
	quit(0 if bad == 0 else 1)
