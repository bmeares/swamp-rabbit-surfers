# Offline Fly Ball at Fluor Field: stand in the outfield, catch ball 1 (teleport to its landing point),
# let ball 2 drop elsewhere. Asserts exactly +60 for the catch and +0 for the miss, measured per ball. The fresh save's
# date is a Friday game night, so Events pays its own "Greenville Drive Game Night: Fly Ball" go_to bonus on arrival:
# asserted separately (exactly 60 while drive_game_night is active, 0 otherwise) and settled before ball 1 lands.
# Game time ~12 s; run with --fixed-fps 60 to go faster than real time.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_flyball.gd
extends SceneTree

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	var p: Node3D = main.me()
	var spawn: Vector3 = main.lmx.fluor_field * Vector3(0, 0, -25)
	print("fluor_field outfield spawn world=%s home plate world=%s in_outfield=%s" % [spawn.snappedf(0.01),
		(main.lmx.fluor_field * main.HOME).snappedf(0.01), main._outfield(spawn)])
	p.global_position = spawn + Vector3.UP * 0.5
	var ev: Node = main.get_node_or_null("/root/Events")
	var night: bool = ev != null and ev.is_active("drive_game_night")
	var ekey: String = ev._key("drive_game_night", "Fly Ball") if ev else ""
	var start: int = main.save.bucks
	var t0 := 0
	while night and ekey not in main.save.get("found", []) and t0 < 600:
		await physics_frame
		t0 += 1
	var bonus: int = main.save.bucks - start
	print("drive_game_night active=%s arrival bonus +%d msg=%s" % [night, bonus, main.msg])
	var got := []
	for ball in 2:
		var t := 0
		while not (main.fly.has(1) and main.fly[1].flying) and t < 600:
			await physics_frame
			t += 1
		var land: Vector3 = main.fly[1].land
		if ball == 0:
			p.global_position = land + Vector3.UP * 0.5
		var n: int = main.fly[1].n
		var before: int = main.save.bucks
		while main.fly[1].n == n:
			await physics_frame
		got.append(main.save.bucks - before)
		print("ball %d land=%s field_local=%s -> bucks +%d msg=%s" % [ball + 1, land.snappedf(0.1),
			(main.lmx.fluor_field.affine_inverse() * land).snappedf(0.1), main.save.bucks - before, main.msg])
	var ok: bool = got == [60, 0] and bonus == (60 if night else 0) and main.save.bucks - start == 60 + bonus
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
