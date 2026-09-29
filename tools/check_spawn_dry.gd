# Spawn probe (b4 playtest "spawned in the waterfall"): New Game / Continue spawn, the bench route start and every
# fast-travel hub must land on dry ground: no swimmable water (pool, river, lake; the cascade drop is walkable), supported, not swimming, not falling >1 m in 2 s.
# Run from game/: godot --headless --path . -s ../tools/check_spawn_dry.gd
extends SceneTree

# bench.gd needs the PerfTelemetry autoload, which a -s script lacks: read the route start from its source instead.
func _bench_start() -> Vector2:
	var re := RegEx.create_from_string("ROUTE: Array\\[Vector2\\] = \\[\\s*Vector2\\((-?[0-9.]+),\\s*(-?[0-9.]+)\\)")
	var m := re.search(FileAccess.get_file_as_string("res://debug/bench.gd"))
	return Vector2(float(m.get_string(1)), float(m.get_string(2)))

func _initialize() -> void:
	var main: Node3D = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	var world: Node3D = main.get_node("World")
	root.get_node("Interact").enabled = true   # off in headless: the swim volumes and swimming state need it
	var swim = root.get_node("Interact").swim
	var player: CharacterBody3D = main.me()
	var at0 := Vector2(0, 90)
	world.terrain.stream(at0); world.stream([at0], -1.0)
	var t0 := Time.get_ticks_msec()
	while (world.ring_progress(at0, 450.0, true) < 1.0 or not swim._has_falls) and Time.get_ticks_msec() - t0 < 25000:
		await process_frame
	print("LOADED falls=%s in %d ms" % [swim._has_falls, Time.get_ticks_msec() - t0])
	var cases := []
	cases.append(["NewGame/Continue (Unity Park)", Vector2(main.lm.unity_park.x + 8, main.lm.unity_park.z), false])
	cases.append(["Bench start", world.safe_spawn(_bench_start()), false])
	cases.append(["Old hub / bench start (0,96) via safe_spawn (pool rescue)", main._travel_open_xz(Vector2(0, 96)), false])
	cases.append(["Map pin on the plunge pool (6,109)", main._travel_open_xz(Vector2(6, 109)), false])
	cases.append(["Bench start RAW", _bench_start(), true])   # informational: what the un-snapped point is
	for hub in main.hubs():
		var hp: Vector3 = hub[1]
		cases.append(["Hub " + hub[0], main._travel_open_xz(Vector2(hp.x, hp.z)), false])
	var failed := 0
	for c in cases:
		var q: Vector2 = c[1]
		if not q.is_finite():
			print("SPAWN FAIL %s no finite point" % c[0]); failed += 1; continue
		world.terrain.stream(q)
		world.stream([q], -1.0)
		player.parked = false
		player.velocity = Vector3.ZERO
		player.global_position = main.ground(q) + Vector3.UP
		world.update_colliders([player.global_position])
		var gy: float = main.ground(q).y
		var ymin := player.global_position.y
		var swam := false
		for f in 120:
			await physics_frame
			ymin = minf(ymin, player.global_position.y)
			swam = swam or swim.swimming
			world.update_colliders([player.global_position])
		var w: Dictionary = swim.water_at(q)
		var drop := gy - ymin   # below the ground it was placed on (the 1 m placement settle is fine)
		var ok: bool = not world._wet_at(q) and not swam and drop <= 1.0 and player.global_position.y - gy < 2.0 and world._poly_at(q).is_empty()
		print("SPAWN %s %s trail=%s at=%s water=%s depth=%.2f swam=%s drop=%.2f y_end=%.2f" % ["PASS" if ok else ("INFO" if c[2] else "FAIL"), c[0], world._on_trail(q), q.snappedf(0.1), w.kind, w.depth, swam, drop, player.global_position.y])
		if not ok and not c[2]: failed += 1
	print("SPAWN_RESULT failures=%d" % failed)
	quit(1 if failed else 0)
