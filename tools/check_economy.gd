# Offline session: run the Unity Park time trial twice (teleporting), buy bike at the cafe, try ebike,
# assert bucks/owned and user://save.json. Backs up and restores any real save.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_economy.gd
extends SceneTree

func _initialize():
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	DirAccess.remove_absolute("user://save.json")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	main.content.zones_enabled = false  # Park Finder / neighborhood banners pay out on their own (check_activities)
	await process_frame
	var p: Node3D = main.me()
	var log := []
	for run in 2:
		for cp in main.checkpoints:
			p.global_position = cp
			for i in 3: await physics_frame
		log.append("trial %d -> bucks=%d msg=%s" % [run + 1, main.save.bucks, main.msg])
	var earned: int = main.save.bucks
	main.buy.rpc_id(1, "bike")
	log.append("buy bike away from cafe -> %s" % main.msg)
	p.global_position = main.counter()
	for i in 3: await physics_frame
	for item in ["ebike", "bike", "ebike"]:
		main.buy.rpc_id(1, item)
		log.append("buy %s at cafe -> bucks=%d owned=%s msg=%s" % [item, main.save.bucks, main.save.owned, main.msg])
	var before: int = main.save.bucks
	for visit in 2:  # Springer St tunnel stash pays once per save
		p.global_position = main.lm.springer_street_tunnel + Vector3.UP * 0.5
		for i in 5: await physics_frame
		log.append("tunnel visit %d -> bucks=%d found=%s coin_visible=%s" % [visit + 1, main.save.bucks, main.save.found,
			main.get_node("World/springer_street_tunnel/pickup").visible])
		p.global_position = main.lm.unity_park + Vector3.UP
		for i in 5: await physics_frame
	var tunnel_ok: bool = main.save.bucks == before + 250 and main.save.found == ["springer_tunnel"]
	# photo hunt: every statue once, a second shot pays nothing
	before = main.save.bucks
	for sid in main.statues:
		p.global_position = main.lm[sid] + Vector3(1.5, 0.5, 0)
		for i in 3: await physics_frame
		main.use_action.rpc_id(1)
		main.use_action.rpc_id(1)
	log.append("photos of %d statues -> +%d msg=%s" % [main.statues.size(), main.save.bucks - before, main.msg])
	var photo_ok: bool = main.save.bucks - before == 100 * main.statues.size() and main.statues.size() >= 5
	# The door is a race finish and a travel point. Bread is opt-in.
	var bread_ok:=true
	before = main.save.bucks
	p.global_position = main.door() + Vector3.UP * 0.5
	for i in 5: await physics_frame
	bread_ok = not main.dlv.has(1) and main.target==null
	p.global_position=main.counter()+Vector3.UP*.14
	main.content.open_menu("swamp_rabbit_cafe")
	var counter=main.content.menu
	var button:int=counter.items.find_custom(func(row): return row.buff.has("job"))
	if button>=0:
		counter._select(button)
		counter._place_order()
	else: bread_ok=false
	for i in 4: await physics_frame
	bread_ok=bread_ok and main.dlv.has(1) and not main.dlv[1].timed and main.bakery.get("stop")==1
	if main.dlv.has(1):
		main.dlv[1].t0-=1000.
		for i in 4: await physics_frame
		bread_ok=bread_ok and main.dlv.has(1)
	var visited:=[]
	log.append("delivery pool=%d first target=%s (%.0f m from door)" % [main.dlv[1].pool.size() if main.dlv.has(1) else 0,
		main.dlv[1].target.snappedf(0.1) if main.dlv.has(1) else null, main._flat(main.dlv[1].target, main.door()) if main.dlv.has(1) else -1.0])
	for k in 3:
		if not main.dlv.has(1): break
		bread_ok=bread_ok and main.bakery.street not in visited and main.bakery.stop==k+1
		visited.append(main.bakery.street)
		p.global_position = main.dlv[1].target + Vector3.UP * 0.5
		for i in 3: await physics_frame
	log.append("3 deliveries -> +%d active=%s msg=%s" % [main.save.bucks - before, main.dlv.has(1), main.msg])
	log.append("bakery opt-in + untimed=%s streets=%s"%[bread_ok,visited])
	var dlv_ok: bool = bread_ok and main.save.bucks-before==450 and not main.dlv.has(1) and main.bakery.is_empty() and main.save.get("bakery_loops")==1
	# Once around Unity Park with Miss Lottie (content/trishaw_ride.gd): she lends the trishaw, a scripted drive along her way, own wheels back
	before = main.save.bucks
	p.set_physics_process(false)  # the script drives; no move_and_slide nudges
	p.mode = "walk"
	var way: PackedVector2Array = main.trishaw.WAY
	p.global_position = main.trishaw.lady.global_position + Vector3(1, 0, 0)
	for i in 3: await physics_frame
	var early: bool = main.trishaw.offers(p)  # a new Story has other things to do first
	main.trishaw.ask.rpc_id(1)
	for i in 3: await process_frame
	var started: bool = main.trishaw.host == 1 and p.mode == "trishaw" and p.carrying == main.trishaw.lady and main.busy(1)
	var spd := 0.0
	var frames := 0
	var corner := 1
	while main.trishaw.host == 1 and frames < 60 * 400:  # steer toward the next corner, move along the heading
		var goal := way[mini(corner, way.size() - 1)]
		var dt := 1.0 / 60.0
		var dir := goal - Vector2(p.global_position.x, p.global_position.z)
		if dir.length() < 6.0 and corner < way.size() - 1: corner += 1
		var want := atan2(-dir.x, -dir.y)
		spd = move_toward(spd, 6.0 if absf(wrapf(want - p.rotation.y, -PI, PI)) < 0.8 else 3.0, 2.0 * dt)  # slow for corners
		if corner == way.size() - 1 and dir.length() < 12.0: spd = minf(spd, 2.5)
		p.rotation.y = rotate_toward(p.rotation.y, want, deg_to_rad(60) * dt)
		p.global_position += -p.global_transform.basis.z * spd * dt
		p.velocity = -p.global_transform.basis.z * spd
		p.speed = spd
		frames += 1
		await physics_frame
	log.append("trishaw offered too early=%s started=%s loop=%.0f m, %d s -> +%d, back on %s" % [early, started, main.trishaw.length, frames / 60, main.save.bucks - before, p.mode])
	var ride_ok: bool = not early and started and main.save.bucks - before == main.trishaw.PAY and main.trishaw.host == 0 and p.mode == "walk"
	var ride_award: int = main.save.bucks - before
	# Off the trishaw in the middle: no pay, nobody aboard, and she waits.
	var b2: int = main.save.bucks
	p.global_position = main.trishaw.lady.global_position + Vector3(1, 0, 0)
	p.speed = 0.0
	for i in 3: await physics_frame
	main.trishaw.ask.rpc_id(1)
	for i in 3: await process_frame
	var again: bool = main.trishaw.host == 1 and main.trishaw.next == 0
	p.mode = "walk"
	for i in 3: await process_frame
	log.append("off in the middle: aboard=%s -> host=%d +%d" % [again, main.trishaw.host, main.save.bucks - b2])
	ride_ok = ride_ok and again and main.trishaw.host == 0 and main.save.bucks == b2 and p.carrying == null
	p.set_physics_process(true)
	# fast travel: from a trail sign to Unity Park; blocked while a delivery is running
	var sign: Transform3D = main.get_node("World").props.trail_sign[0]
	p.global_position = sign.origin + Vector3(1, 0.5, 0)
	for i in 3: await physics_frame
	main.fast_travel.rpc_id(1, 1)
	for i in 3: await physics_frame
	for i in 900:  # b36: teleport() is async (travel cover fade + landing-area stream); the server skips the rider meanwhile
		if not main.travel_pending: break
		await process_frame
	for i in 3: await physics_frame
	var hub: Vector3 = main.hubs()[1][1]
	var travel_ok: bool = main._flat(p.global_position, hub) < 2.0
	log.append("fast travel sign->Unity Park -> at %s (%.1f m from hub) msg=%s" % [p.global_position.snappedf(0.1), main._flat(p.global_position, hub), main.msg])
	p.global_position = main.door() + Vector3.UP * 0.5
	for i in 5: await physics_frame
	main.bakery_run.rpc_id(1,false)
	var restart:bool=main.dlv.has(1)
	main.fast_travel.rpc_id(1,3)
	for i in 4: await physics_frame
	while main.travel_pending: await process_frame
	var cancelled:bool=restart and not main.dlv.has(1) and main.target==null and main.bakery.is_empty()
	log.append("fast travel ends bread route=%s msg=%s" % [cancelled, main.msg])
	# F1 debug free-fly: toggles a current camera and parks the rider
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	main._unhandled_input(f1)
	var cam_on: bool = main.freecam != null and not p.is_physics_processing()
	main._unhandled_input(f1)
	var cam_off: bool = main.freecam == null and p.is_physics_processing()
	log.append("F1 free-fly on=%s off=%s" % [cam_on, cam_off])
	log.append("cafe counter world=%s door world=%s" % [main.counter().snappedf(0.01), main.door().snappedf(0.01)])
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	log.append("save.json=%s allowed=%s" % [saved, p.allowed])
	for l in log: print(l)
	var ok: bool = tunnel_ok and photo_ok and dlv_ok and ride_ok and travel_ok and cancelled and cam_on and cam_off and earned >= 500 and saved.bucks == earned - 500 + 250 + 100 * main.statues.size() + 450 + ride_award and saved.owned == ["bike"] and p.allowed == ["walk", "bike"]
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
