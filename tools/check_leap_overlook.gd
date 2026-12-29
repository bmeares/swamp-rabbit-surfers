extends "res://../tools/check_survivors_park.gd"
## Ride and walk trail 58 across both timber legs of the Leap of Faith
## Overlook, out to the rail and back, in the running game with a fresh
## private XDG_DATA_HOME.
## godot --headless --path game -s ../tools/check_leap_overlook.gd -- --quality=Low

func trail_point(x: float, z: float) -> Vector3:
	return Vector3(x, SITE.LEAP_Y, z)

func inside(p: Vector2, margin: float) -> bool:
	if not Geometry2D.is_point_in_polygon(p,SITE.LEAP_EDGE): return false
	for i in SITE.LEAP_EDGE.size():
		if Geometry2D.get_closest_point_to_segment(p,SITE.LEAP_EDGE[i],SITE.LEAP_EDGE[(i+1)%SITE.LEAP_EDGE.size()]).distance_to(p) < margin: return false
	return true

func meshes_over_deck(kind: String) -> int:
	var count := 0
	for node: MeshInstance3D in city.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not str(node.name).contains(kind) and not str(node.get_meta("kind", "")).contains(kind): continue
		var box: AABB = node.global_transform * node.mesh.get_aabb()
		if not SITE.LEAP_CORRIDOR.intersects(Rect2(box.position.x,box.position.z,box.size.x,box.size.z)): continue
		var faces: PackedVector3Array = node.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var c: Vector3 = node.global_transform * ((faces[i]+faces[i+1]+faces[i+2])/3.)
			if SITE.leap_near(Vector2(c.x,c.z), 0.) and c.y > SITE.LEAP_Y-2.: count += 1
	return count

# Use the actual trail and the crowd's offsets, independent of the baked
# ramp stations. At a corner each adjacent segment has its own normal.
func approaches():
	var geo := preload("res://crowd/geo.gd")
	var crowd := root.get_node("Crowd")
	var line: Dictionary = crowd.lines.trail[SITE.LEAP_TRAIL]
	var route := []
	# Start and finish on the old City paving, beyond both run-ins.
	for k in range(10,27):
		var p: Vector2 = line.pts[k]
		route.append(top(p,city.ground_y(p,true)))
	route.push_front(top(Vector2(215.1,527.54),-1.8))
	route.push_front(top(Vector2(209.65,530.02),-1.54))
	route.append(top(Vector2(211.19,514.73),-4.4))
	route.append(top(Vector2(207.4,515.86),-4.53))
	await exercise(route,"Boardwalk")
	var count := 0
	var worst := 0.
	var missing := 0
	for i in range(10,26):
		var a: Vector2 = line.pts[i]
		var b: Vector2 = line.pts[i+1]
		var normal := geo.right(a.direction_to(b))
		var n := ceili(a.distance_to(b)/.12)
		for k in n+1:
			for offset: float in [-1.2,-.7,.7,1.2]:
				var p := a.lerp(b,float(k)/n)+normal*offset
				var y: float = city.ground_y(p,true)
				var hit := floor_hit(top(p,y))
				if hit.is_empty() or (p.x > 225.7 and hit.collider.name != "deck"):
					if missing<4: print("MISS ",p," ",hit.collider.name if not hit.is_empty() else "none")
					missing += 1
				else:
					worst = maxf(worst,absf(y-hit.position.y))
				count += 1
	print("LEAP crowd lanes ",count," missing ",missing," largest floor error ",worst)
	check(not missing and worst<.02, "walkers and bikes follow the timber")
	for station in [[Vector2(234.,511.39),Vector2(.007,1.)], [Vector2(248.65,514.26),Vector2(-.424,.906)],
			[Vector2(237.8,517.21),Vector2(-.041,1.)], [Vector2(245.45,518.86),Vector2(-.333,.943)]]:
		var at_point: Vector2 = station[0]
		for side: float in [-1.,1.]:
			railing(top(at_point,city.ground_y(at_point,true)),top(station[1]*side,0.),1.73,"guard at %s" % at_point)

	# Run a passing walker through the crowd's own movement and height code.
	# Request the full open-trail sidestep on the narrowest part of each leg.
	var walker: Dictionary = crowd._agent("walker","trail",line.pts[12])
	walker.kind = "trail"
	walker.li = SITE.LEAP_TRAIL
	walker.lane = crowd.LANE.trail
	walker.shift = .65
	for i in [12,14,21,23]:
		for direction in [-1,1]:
			walker.dir = direction
			walker.s = (line.cum[i]+line.cum[i+1])*.5
			walker.gxz = Vector2.INF
			crowd._step(walker,0.,0.,[0.,0,Vector2.ZERO],true)
			var center: Vector2 = geo.at(line,walker.s)
			check(absf(center.distance_to(walker.xz)-1.2)<.01,"walker keeps the passing lane")
			var hit := floor_hit(top(walker.xz,walker.gy))
			check(not hit.is_empty() and hit.collider.name=="deck" and absf(hit.position.y-walker.gy)<.01,
				"walker clear of the rail and on the deck at %s" % walker.xz)
	crowd._far_drop(walker)
	crowd.agents.erase(walker)
	return true

func run():
	if FileAccess.file_exists("user://slots.json"):
		push_error("Use a fresh private XDG_DATA_HOME for this check")
		quit(2)
		return
	var host: Node = load("res://main.tscn").instantiate()
	host.SAVE = "user://leap-overlook-check.json"
	root.add_child(host)
	current_scene = host
	for i in 6: await process_frame
	host.save.new_slot = true
	host.save.free_play = true
	host.save.position = [262.,-3.,518.6]
	host.save.calendar_month = 4
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	await host.begin(false)
	city = host.get_node_or_null("World")
	player = host.me()
	if city == null or player == null:
		check(false,"gameplay startup did not produce a world and player")
		quit(1)
		return
	player.set_physics_process(false)
	host.set_process(false)
	host.set_physics_process(false)
	city.set_process(false)
	city.tier = city.tier.duplicate()
	city.tier.stream = 195.
	city.stream_focus = SITE.LEAP
	city.terrain.stream(SITE.LEAP)
	city.stream([SITE.LEAP],140.)
	city._dt_stream([SITE.LEAP],true)
	city.update_colliders([trail_point(270.,520.),trail_point(248.,515.),trail_point(235.,517.)])
	for j in 10: await physics_frame
	var leap := city.find_child("Leap_of_Faith_Overlook",true,false)
	check(leap != null, "overlook loaded")
	if leap:
		for lod in ["Detail","Silhouette"]:
			check(leap.get_node(lod).mesh.get_surface_count()==1,"single surface "+lod)
		print("LEAP road ribbons over deck ", meshes_over_deck("roads_pedestrian"), " trail ribbons over deck ", meshes_over_deck("trail"))
		check(meshes_over_deck("roads_pedestrian")==0,"the survey ring is not a road")
		check(meshes_over_deck("trail")==0,"no trail ribbon over the boards")
		check(city.road_stats.get("leap_perimeter_replaced",1)==1,"one survey ring replaced")
		# The whole platform is one floor, and the hidden spot covers it.
		var spots = load("res://interact/spots.gd").new()
		var spot := {}
		for row in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/spots.json")).spots:
			if row.id == "leap_of_faith": spot = row
		var tallest := 0.
		var count := 0
		for x in range(0,42):
			for z in range(0,28):
				var p: Vector2 = SITE.LEAP_AREA.position+Vector2(x,z)*.5
				if not inside(p,.1): continue
				var hit := floor_hit(top(p,SITE.LEAP_Y))
				check(not hit.is_empty() and hit.position.y-SITE.LEAP_Y>-.01 and hit.position.y-SITE.LEAP_Y<1.3,"floor at %s" % p)
				check(absf(city.ground_y(p,true)-SITE.LEAP_Y)<.02,"level at %s %s" % [p,city.ground_y(p,true)])
				var h: float = SITE.LEAP_Y-city.terrain.height(p.x,p.y)
				tallest = maxf(tallest,h)
				if p.distance_to(Vector2(spot.x,spot.z)) < spot.radius_m:
					count += 1
					check(h>=spot.above_ground_m[0] and h<=spot.above_ground_m[1],"hidden spot at %s height %.2f" % [p,h])
		print("LEAP deck stands up to %.2f m over the hill, hidden spot samples %d" % [tallest,count])
		spots.free()
		# Guards on both legs and right around the rounded platform.
		for row in [[Vector2(263.5,518.79),Vector2(.1196,-.993),1.73],[Vector2(263.5,518.79),Vector2(-.1196,.993),1.73],
				[Vector2(264.,523.47),Vector2(-.1305,.9915),1.73],[Vector2(264.,523.47),Vector2(.1305,-.9915),1.73]]:
			railing(top(row[0],SITE.LEAP_Y),top(row[1],0.),row[2],"leg %s" % row[0])
		var center := Vector2(272.4,520.4)
		for i in range(3,11):
			var a: Vector2 = SITE.LEAP_EDGE[i]
			var b: Vector2 = SITE.LEAP_EDGE[i+1]
			var n := (b-a).orthogonal().normalized()
			if n.dot(center-a) > 0.: n = -n
			railing(top((a+b)*.5-n*1.4,SITE.LEAP_Y),top(n,0.),1.33 if i<9 else 1.4,"platform %d" % i)
		# In along the lower leg, round the hairpin, back on the upper leg.
		var pass_through := []
		for v in [Vector2(248.4,513.95),Vector2(254.9,517.2),Vector2(259.4,518.3),Vector2(267.7,519.3),
				Vector2(269.3,520.7),Vector2(269.2,522.7),Vector2(268.,524.),Vector2(260.4,523.),Vector2(252.8,521.5),Vector2(247.6,519.6)]:
			pass_through.append(top(v,maxf(city.terrain.height(v.x,v.y)+.1,SITE.LEAP_Y if v.x>257.5 else -9.)))
		await exercise(pass_through,"Hairpin")
		# Out to the corner over the river and around inside the benches.
		var tour := []
		for v in [Vector2(254.9,517.2),Vector2(259.4,518.3),Vector2(267.6,519.35),Vector2(268.7,519.45),Vector2(271.4,518.3),Vector2(272.7,517.1),
				Vector2(273.8,518.6),Vector2(273.4,520.8),Vector2(271.8,522.8),Vector2(268.4,524.),Vector2(260.4,523.),Vector2(252.8,521.5)]:
			tour.append(top(v,SITE.LEAP_Y))
		await exercise(tour,"Platform")
		check(await approaches() == true, "approach survey completed")
	print("LEAP RESULT samples=",samples," failures=",failures)
	host.queue_free()
	for i in 4: await process_frame
	quit(0 if not failures else 1)
