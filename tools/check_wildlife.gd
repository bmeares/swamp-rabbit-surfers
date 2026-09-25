# Ambient life near Unity Park: spring 07:00 (birds busy, ducks on the Reedy, squirrels in the park,
# butterflies over wildflowers once the sun is up) and 23:00 (birds gone, crickets on in Audio's beds);
# a heron takes off when approached; a resident with a dog keeps it on the leash.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_wildlife.gd
extends SceneTree

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	var p: Node3D = main.me()
	var wl: Node3D = main.wildlife
	var bad := 0
	main.env.frozen = true
	main.env.set_season("spring")
	p.global_position = main.lm.unity_park + Vector3.UP
	for h in [7.0, 9.0, 23.0]:
		main.env.set_hour(h)
		for i in 130: await physics_frame
		var c: Dictionary = wl.counts()
		var beds: Dictionary = root.get_node("Audio").time_beds(h, "spring") if root.has_node("Audio") else {}
		print("spring %05.2f near Unity Park: %s; crickets bed %.2f" % [h, c, beds.get("crickets_night", -1.0)])
		if h == 7.0:
			bad += int(c.birds == 0 or c.mallard == 0 or c.squirrel == 0)
		if h == 9.0:
			bad += int(c.butterfly == 0 and wl.world.nature.get("wildflowers_coneflower", []).any(func(x): return Vector2(x.origin.x - p.global_position.x, x.origin.z - p.global_position.z).length() < 40.0))
		if h == 23.0:
			bad += int(c.birds != 0 or beds.get("crickets_night", 0.0) <= 0.0)
	# heron: walk up to the nearest one
	main.env.set_hour(12.0)
	var home: Vector2 = wl.heron_homes[0]
	for hh in wl.heron_homes:
		if hh.distance_to(Vector2(p.global_position.x, p.global_position.z)) < home.distance_to(Vector2(p.global_position.x, p.global_position.z)):
			home = hh
	p.global_position = main.ground(home + Vector2(30, 0)) + Vector3.UP
	for i in 70: await physics_frame
	p.global_position = main.ground(home + Vector2(5, 0)) + Vector3.UP
	for i in 480: await physics_frame  # takeoff + 6 s flight away
	print("heron at %s: flew off when approached=%d" % [home.snappedf(1), wl.herons_flown])
	bad += int(wl.herons_flown == 0)
	var dogs: Dictionary = wl.dogs
	var leash_ok := dogs.values().all(func(d): return d.leash.scale.y > 0.2 and d.leash.scale.y < 4.0)
	print("dog walkers %d %s leash ok=%s" % [dogs.size(), dogs.keys(), leash_ok])
	bad += int(not leash_ok)
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
