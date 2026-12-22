# Offline Fly Ball at Fluor Field (interact/fly_ball.gd): stand in the outfield and five balls come down within reach, 6 to
# 14 m away on foot, 15 to 26 m on wheels, always on the grass. The first two are missed on purpose, the rest are caught by
# running there with the left stick from the crack of the bat. Asserts the exact pay per ball, the closing line, that a new
# round only begins after stepping off, and that a trip clears the ball in the air. The fresh save's date can be a game night,
# so Events pays its own "Greenville Drive Game Night: Fly Ball" bonus on arrival: asserted and settled before ball 1 lands.
# Run: tools/run_check.sh --fps check_flyball
extends SceneTree

var FLY: GDScript
var failures: Array[String] = []

func expect(ok: bool, what: String):
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok: failures.append(what)

func until(test: Callable, frames: int) -> bool:
	for i in frames:
		if test.call(): return true
		await physics_frame
	return test.call()

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	FLY = load("res://interact/fly_ball.gd")
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()  # the title screen owns the stick
	var p: Node3D = main.me()
	var field: Transform3D = main.lmx.fluor_field
	var spawn: Vector3 = field * Vector3(0, 0, -25)
	expect(FLY.on_grass(field, spawn) and not FLY.on_grass(field, field * FLY.HOME) and not FLY.on_grass(field, spawn + Vector3.UP * 20.0), "the outfield is the outfield, home plate and the air above are not")

	# where they come down
	p.global_position = spawn + Vector3.UP * 0.5
	for ride in [["walk", 6.0, 14.0], ["bike", 15.0, 26.0]]:
		p.mode = ride[0]
		var near := INF
		var far := 0.0
		var off := 0
		for i in 400:
			p.global_position = field * Vector3(randf_range(-30.0, 30.0), 0.5, randf_range(-62.0, -14.0))
			if not FLY.on_grass(field, p.global_position): continue
			p.rotation.y = randf() * TAU
			var at: Vector3 = FLY.landing(field, p)
			var d := Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length()
			near = minf(near, d)
			far = maxf(far, d)
			if not FLY.on_grass(field, at): off += 1
		expect(near >= ride[1] - 0.01 and far <= ride[2] + 0.01 and off == 0, "%s: balls land %.1f to %.1f m away, %d off the grass" % [ride[0], near, far, off])
	p.mode = "walk"
	main.fly.clear()

	p.global_position = spawn + Vector3.UP * 0.5
	var ev: Node = main.get_node_or_null("/root/Events")
	var night: bool = ev != null and ev.is_active("drive_game_night")
	var ekey: String = ev._key("drive_game_night", "Fly Ball") if ev else ""
	var start: int = main.save.bucks
	if night: await until(func(): return ekey in main.save.get("found", []), 600)
	var bonus: int = main.save.bucks - start
	expect(bonus == (60 if night else 0), "game night %s: arrival bonus +%d" % [night, bonus])
	var got := []
	for ball in FLY.BALLS:
		expect(await until(func(): return main.fly.has(1) and main.fly[1].flying, 600), "ball %d is in the air" % (ball + 1))
		if not main.fly.has(1): break
		expect(get_nodes_in_group("fly_balls").size() == 1, "one ball, one shadow, one ring")
		var land: Vector3 = main.fly[1].land
		if ball == 0: p.global_position = land + Vector3(0, 0.5, FLY.REACH + 1.5)   # just outside the ring
		var n: int = main.fly[1].n
		var before: int = main.save.bucks
		while main.fly[1].n == n:
			if ball >= 2: point(p, land - p.global_position)  # run to the ring
			elif ball == 1: p.global_position = land + Vector3(FLY.REACH + 1.5, 0.5, 0)
			await physics_frame
		point(p, Vector3.ZERO)
		got.append(main.save.bucks - before)
		print("  ball %d: +%d  %s" % [ball + 1, main.save.bucks - before, main.msg])
	expect(got == [0, 0, FLY.BUCKS, FLY.BUCKS, FLY.BUCKS], "two missed, three caught at a run: %s" % [got])
	expect(main.fly.get(1, {}).get("done", false) and main.msg.begins_with("Three out of five!"), "the last ball ends it: " + main.msg)
	await until(func(): return false, 240)
	expect(not main.fly[1].flying and main.fly[1].n == FLY.BALLS, "no sixth ball while she stays")
	p.global_position = field * Vector3(0, 0.5, 60)
	expect(await until(func(): return not main.fly.has(1), 60), "stepping off ends the round")
	p.global_position = spawn + Vector3.UP * 0.5
	expect(await until(func(): return main.fly.has(1) and main.fly[1].flying, 600), "stepping back on begins a new one")
	main._cancel_travel_game(1)
	main.teleport(main.ground(Vector2(-1117, -709)))
	await process_frame
	await process_frame
	expect(get_nodes_in_group("fly_balls").is_empty() and not main.fly.has(1), "a trip takes the ball out of the air")
	await until(func(): return not main.travel_pending, 1200)
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS check_flyball" if failures.is_empty() else "FAIL check_flyball: %s" % [failures])
	quit(0 if failures.is_empty() else 1)

# The left stick toward a direction in the world, as seen in her picture; nothing within a metre of it.
func point(p: Node3D, way: Vector3):
	var view: float = p.rotation.y + p.cam_yaw
	var ahead := Vector2(-sin(view), -cos(view))
	var stick := Vector2(way.x, way.z)
	stick = Vector2(stick.dot(Vector2(-ahead.y, ahead.x)), -stick.dot(ahead)).normalized() if stick.length() > 1.0 else Vector2.ZERO
	for part in [["move_right", stick.x], ["move_left", -stick.x], ["move_back", stick.y], ["move_forward", -stick.y]]:
		if part[1] > 0.0: Input.action_press(part[0], part[1])
		else: Input.action_release(part[0])
