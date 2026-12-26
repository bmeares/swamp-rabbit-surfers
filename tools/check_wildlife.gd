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
	print("dog breeds %s" % [dogs.values().map(func(d): return d.kind)])
	bad += int(not dogs.values().all(func(d): return d.kind in wl.DOG_KINDS))
	# swamp rabbits (the rigged glb) at night beside the Reedy by Unity Park; mallard hens in the duck pool
	var up: Vector2 = Vector2(main.lm.unity_park.x, main.lm.unity_park.z)
	var rp: Vector2 = wl.river_pts[0][0]
	for q in wl.river_pts:
		if q[0].distance_to(up) < rp.distance_to(up): rp = q[0]
	p.global_position = main.ground(rp + Vector2(0, 30)) + Vector3.UP
	main.env.set_hour(22.0)
	for i in 240: await physics_frame
	var rc: int = wl.counts().swamp_rabbit
	var rig: bool = wl.rabbits.any(func(r): return r.anim != null)
	var hens: int = wl.ducks.filter(func(d): return d.kind == "mallard_hen").size()
	print("swamp rabbits at 22:00 by the Reedy (%s): %d showing, rigged=%s, states %s, fled %d, player %s; mallard hens in the pool %d" % [rp.snappedf(1), rc, rig, wl.rabbits.map(func(r): return r.state), wl.rabbits_fled, p.global_position.snappedf(1), hens])
	bad += int(rc == 0 or not rig or hens == 0)
	# white-tailed deer at dawn on Paris Mountain's edges, bolting when approached; a red fox at night on the upper trail
	main.env.set_season("fall")
	var pm: Vector3 = main.lm.paris_mountain_state_park
	p.global_position = main.ground(Vector2(pm.x, pm.z)) + Vector3.UP
	var hr := 5.0
	while hr < 9.0:
		main.env.set_hour(hr)
		if main.env.sun_elevation() > 2.0: break
		hr += 0.1
	for i in 600: await physics_frame
	var dc: int = wl.counts().deer
	var dg: Array = wl.deer.filter(func(d): return d.state == "graze")
	print("deer at %05.2f (sun %.1f deg) near Paris Mountain State Park: %d showing %s" % [hr, main.env.sun_elevation(), dc, wl.deer.map(func(d): return "%s:%s" % [d.kind, d.state])])
	bad += int(dc == 0)
	if dg:
		p.global_position = main.ground(dg[0].pos + Vector2(10, 0)) + Vector3.UP
		for i in 420: await physics_frame
		print("deer bolted when approached=%d" % wl.deer_fled)
		bad += int(wl.deer_fled == 0)
	var fb: Vector3 = main.lm.furman_bell_tower
	var tp := Vector2.INF
	for l in main.wj.trail:
		for q in l:
			if Vector2(q[0], q[1]).distance_to(Vector2(fb.x, fb.z)) < tp.distance_to(Vector2(fb.x, fb.z)): tp = Vector2(q[0], q[1])
	p.global_position = main.ground(tp) + Vector3.UP
	main.env.set_hour(23.0)
	for i in 600: await physics_frame
	var fc: int = wl.counts().fox
	print("red fox at 23:00 on the trail by Furman (%s): %d showing" % [tp.snappedf(1), fc])
	if fc == 0: print("  fox debug: sun %.1f deg, wild %s, hour %.2f, foxes %s" % [main.env.sun_elevation(), wl._wild(tp), main.env.hour, wl.foxes.map(func(f): return f.state)])
	bad += int(fc == 0)
	# WP12: the real client lazily builds Greenville Zoo at the Cleveland Park gate;
	# the WP13 journal discovers residents through zoo_animal/species_id.
	p.global_position = main.ground(Vector2(1177.4,-20.6)) + Vector3.UP
	for i in 120: await physics_frame
	var zoo: Node3D = main.zoo
	var zoo_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/zoo.json"))
	var expected: Array = zoo_data.animals.map(func(row): return row.species_id)
	var present: Array = zoo.animals.keys()
	expected.sort()
	present.sort()
	var zoo_ok: bool = zoo._built and present == expected and not present.has("elephant")
	var meta_ok: bool = zoo.animals.values().all(func(a): return a.is_in_group("zoo_animal") and a.get_meta("species_id","") in expected)
	print("Greenville Zoo: built=%s residents=%d verified=%s journal metadata=%s" % [zoo._built,present.size(),zoo_ok,meta_ok])
	bad += int(not zoo_ok or not meta_ok)
	# The small encounter fixture covers timing. Here verify the real trail,
	# benches and terrain give the rabbits and a visiting squirrel a clear run.
	var crossing := false
	p.parked = false
	for line in main.wj.trail:
		for i in line.size() - 1:
			var q := Vector2(line[i][0], line[i][1])
			if q.distance_to(up) > 500.0: continue
			var dir := q.direction_to(Vector2(line[i+1][0], line[i+1][1]))
			p.global_position = main.ground(q)
			p.velocity = Vector3(dir.x, 0, dir.y) * 9.0
			wl._watch_riders(.1)
			wl._crossing_wait = 0.0
			wl._trail_pair()
			crossing = wl.rabbits[-1].state == "sit" and wl.rabbits[-2].state == "sit"
			if crossing: break
		if crossing: break
	var sit: Node = root.get_node("Interact/explore/sit")
	p.parked = true
	sit.watching = true
	sit.idle = 6.0
	var visit := false
	for seat in main.content.seats():
		if seat[2] != "bench" or Vector2(seat[0].x, seat[0].z).distance_to(up) > 500.0: continue
		p.global_position = seat[0]
		p.rotation.y = seat[1]
		wl._watch_riders(.1)
		wl._visit_wait = 0.0
		wl._seat_visitor()
		visit = (wl.squirrels + wl.rabbits).any(func(e): return e.state == "visit")
		if visit: break
	sit.watching = false
	print("Unity Park trail pair=%s, bench visit=%s" % [crossing, visit])
	bad += int(not crossing or not visit)
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
