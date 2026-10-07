# Player-sized clearance through native road bridges and their trail approaches.
extends SceneTree
var failures := []
var samples := 0
func _initialize(): call_deferred("run")
func run():
	var w: Node3D = load("res://world/world_builder.gd").new()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	w.world_json = data
	root.add_child(w)
	await process_frame
	var routes := []
	for road in data.roads:
		if not str(road.get("bridge", "")) in ["yes", "viaduct", "covered", "movable"]: continue
		for i in road.pts.size()-1:
			var a := Vector2(road.pts[i][0],road.pts[i][1])
			var b := Vector2(road.pts[i+1][0],road.pts[i+1][1])
			for line in data.trail:
				for j in line.size()-1:
					var c := Vector2(line[j][0],line[j][1])
					var d := Vector2(line[j+1][0],line[j+1][1])
					var hit = Geometry2D.segment_intersects_segment(a,b,c,d)
					if hit != null:
						routes.append({"name":road.get("name","Road bridge"),"at":hit,"dir":(d-c).normalized(),"reach":maxf(12.0,float(road.get("bridge_deck_width_m",12))/2+5)})
	if "--all-trails" in OS.get_cmdline_user_args():
		var groups := {}
		for line in data.trail:
			for j in line.size()-1:
				var a := Vector2(line[j][0],line[j][1])
				var b := Vector2(line[j+1][0],line[j+1][1])
				var n := maxi(1, ceili(a.distance_to(b)/3.0))
				for step in n+1:
					var p := a.lerp(b,float(step)/n)
					var tile := Vector2i(floori(p.x/256),floori(p.y/256))
					if not groups.has(tile): groups[tile] = []
					groups[tile].append(p)
		for tile in groups:
			routes.append({"name":"Trail tile %s" % tile,"at":Vector2(tile)*256+Vector2.ONE*128,"points":groups[tile],"dir":Vector2.ZERO,"reach":0})
	if "--river" in OS.get_cmdline_user_args(): routes = routes.filter(func(r): return r.name == "River Street")
	var under: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json")).underpasses.main_st_srt
	var main_at := Vector2(under.crossing[0], under.crossing[1])
	var main_points := []
	for q in under.trail_polyline:
		var p := Vector2(q[0], q[1])
		if p.distance_to(main_at) <= 16.0: main_points.append(p)
	routes.append({"name":"South Main Street","at":main_at,"points":main_points,"dir":Vector2.ZERO,"reach":0})
	if "--recheck" in OS.get_cmdline_user_args():
		var prior: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://../build/b6-qa/routes.json"))
		routes.clear()
		for f in prior.failures:
			routes.append({"name":f.route,"at":Vector2(f.x,f.z),"dir":Vector2.ZERO,"reach":0})
	var shape := CapsuleShape3D.new()
	shape.radius = .35
	shape.height = 1.7
	var previous := Vector2.INF
	for route in routes:
		var at: Vector2 = route.at
		if previous.distance_to(at)>100.0:
			w.stream([at], -1)
			w.terrain.stream(at)
			previous=at
		for frame in 4: await physics_frame
		var bad := 0
		var points: Array = route.get("points", [])
		if not route.has("points"):
			for step in range(-ceili(route.reach),ceili(route.reach)+1): points.append(at+route.dir*step)
		for p: Vector2 in points:
			var y: float = w.ground_y(p, true)
			var floor_query := PhysicsRayQueryParameters3D.create(Vector3(p.x,y+.9,p.y),Vector3(p.x,y-2,p.y),1)
			var floor_hit := root.world_3d.direct_space_state.intersect_ray(floor_query)
			if not floor_hit.is_empty() and floor_hit.position.is_finite(): y = maxf(y,floor_hit.position.y)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape
			query.transform = Transform3D(Basis(),Vector3(p.x,y+.94,p.y))
			query.collision_mask = 1
			var hits: Array = root.world_3d.direct_space_state.intersect_shape(query,16)
			samples += 1
			if not hits.is_empty():
				bad += 1
				var paths := []
				for h in hits: paths.append(str(h.collider.get_path()))
				var above := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,y+5,p.y),Vector3(p.x,y-2,p.y),1))
				print("BLOCKED ",route.name," p=",p," y=",y," floor_above=",above.get("position")," ",paths)
				failures.append({"route":route.name,"x":p.x,"z":p.y,"y":y,"colliders":paths})
		print("ROUTE ",route.name," at=",at," blocked_samples=",bad)
	var report := {"routes":routes.size(),"samples":samples,"failures":failures}
	FileAccess.open("res://../build/b6-qa/routes.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
	print("B6_ROUTES ","PASS" if failures.is_empty() else "FAIL"," samples=",samples," blocked=",failures.size())
	quit(int(not failures.is_empty()))
