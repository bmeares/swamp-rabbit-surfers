# Map screen fast travel (offline session): a click on the map teleports the rider to that point at
# terrain height, the search box filters landmarks, and travel is refused during a mini-game (time trial).
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_map.gd
extends SceneTree

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	var p: Node3D = main.me()
	var map: Control = main.map
	map.size = Vector2(1280, 720)
	var bad := 0
	# click the KGMU apron area on the map
	var want := Vector2(main.lm.kgmu_downtown_airport.x, main.lm.kgmu_downtown_airport.z)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = map.to_map(want)
	map.visible = true
	map._gui_input(click)
	for i in 5: await physics_frame
	var got := Vector2(p.global_position.x, p.global_position.z)
	var ground: float = main.get_node("World").terrain.height(got.x, got.y)
	var err := got.distance_to(want)
	print("map click -> at %s, %.1f m from KGMU (map px ~%.1f m), y-terrain=%.2f, map closed=%s msg=%s" % [got.snappedf(0.1), err,
		map.world_rect.size.x / map.map_rect().size.x, p.global_position.y - ground, not map.visible, main.msg])
	bad += int(err > map.world_rect.size.x / map.map_rect().size.x * 1.5 or absf(p.global_position.y - ground) > 1.5 or map.visible)
	map.search.text = "kgmu"
	map._filter()
	print("search 'kgmu' -> %s" % [map.shown.map(func(s): return s[0])])
	bad += int(map.shown.size() != 1)
	# during the Unity Park time trial: refused, rider stays put
	p.global_position = main.checkpoints[0]
	for i in 3: await physics_frame
	var at := p.global_position
	map.travel.emit(want)
	for i in 3: await physics_frame
	var blocked: bool = main.busy(1) and p.global_position.distance_to(at) < 1.0 and main.msg.begins_with("No fast travel")
	print("during time trial: busy=%s moved=%.1f m msg=%s" % [main.busy(1), p.global_position.distance_to(at), main.msg])
	bad += int(not blocked)
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
