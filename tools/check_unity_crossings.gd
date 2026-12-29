extends SceneTree
# tools/run_check.sh check_unity_crossings
# Build just the two street crossings, the actual SRT decks and their river
# segments. A low raster alone cannot catch a road that clips the water mesh.
const Bridges = preload("res://world/unity_trail_bridges.gd")
const SITES := [
	["Willard", 0, 7, Vector2(-1385.5,-1015.3), Vector2(-1400.7,-1001.8)],
	["Hagins / S Hudson", 25, 4, Vector2(-819.1,-490.), Vector2(-830.,-469.7)]
]
var city
var failures := 0
var water := PackedVector3Array()

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	print("UNITY_CROSSINGS ", "PASS " if ok else "FAIL ", label)
	if not ok: failures += 1

func mesh_y(faces: PackedVector3Array, p: Vector2) -> float:
	for i in range(0,faces.size(),3):
		var a := faces[i]
		var b := faces[i+1]
		var c := faces[i+2]
		var hit = Geometry3D.segment_intersects_triangle(Vector3(p.x,10.,p.y),Vector3(p.x,-1.,p.y),a,b,c)
		if hit != null: return hit.y
	return -INF

func channel(site: Array, trail: Dictionary, space: PhysicsDirectSpaceState3D):
	var line: Array = city.world_json.river[site[1]]
	var a: Vector2 = city._v2(line[site[2]])
	var b: Vector2 = city._v2(line[site[2]+1])
	var flow := a.direction_to(b)
	var path: Vector2 = Geometry2D.segment_intersects_segment(a,b,trail.a,trail.b)
	var street: Vector2 = Geometry2D.segment_intersects_segment(a,b,site[3],site[4])
	var lo := minf(a.distance_to(path), a.distance_to(street)) - 8.
	var hi := maxf(a.distance_to(path), a.distance_to(street)) + 8.
	var depth := INF
	var low := INF
	var high := -INF
	var gaps := 0
	var count := ceili((hi-lo)/.25)
	for i in count + 1:
		var p := a + flow * lerpf(lo,hi,float(i)/count)
		for offset: float in [-2.,0.,2.]:
			var q := p + flow.orthogonal()*offset
			var y := mesh_y(water,q)
			if not is_finite(y):
				gaps += 1
				continue
			depth = minf(depth, y-city.terrain.height(q.x,q.y))
			low = minf(low,y)
			high = maxf(high,y)
	check(gaps == 0 and depth > .10 and high-low < .15,
		"%s water, %d points, %d missing, min depth %.3f m, range %.3f m" % [site[0],(count+1)*3,gaps,depth,high-low])
	if gaps > 0: return
	# The swimmer checks for obstructions 30 cm above the surface.
	for side: float in [-2.,0.,2.]:
		var from := a + flow*lo + flow.orthogonal()*side
		var to := from + flow*(hi-lo)
		var ray := PhysicsRayQueryParameters3D.create(Vector3(from.x,low+.3,from.y),Vector3(to.x,low+.3,to.y))
		check(space.intersect_ray(ray).is_empty(), "%s open channel at offset %d m" % [site[0],side])
	for p: Vector2 in [street,path]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,low+.1,p.y),Vector3(p.x,9.,p.y)))
		check(not hit.is_empty() and hit.position.y - high > 2., "%s overhead clearance at %s" % [site[0],p])
		check(city.ground_y(p,false,true,low) < low, "%s below-deck height at %s" % [site[0],p])

func deck(site: Array, trail: Dictionary, road: bool, space: PhysicsDirectSpaceState3D):
	var a: Vector2 = site[3] if road else trail.a
	var b: Vector2 = site[4] if road else trail.b
	var side := a.direction_to(b).orthogonal()
	var error := 0.
	var step := 0.
	var count := ceili(a.distance_to(b)/.35)
	var lanes := [-1.5,0.,1.5]
	var hudson: bool = road and site[1] == 25
	if hudson: lanes.append_array([-5.,5.])
	# Willard's path is nine feet wide between the median and the wall.
	if trail.has("lane") and not road: lanes = [-1.1,0.,1.1]
	for i in count+1:
		for offset: float in lanes:
			var p := a.lerp(b,float(i)/count) + side*offset
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x,9.,p.y),Vector3(p.x,0.,p.y)))
			var y: float = city.ground_y(p,not road)
			error = maxf(error,absf(hit.position.y-y) if hit and is_finite(y) else INF)
			if i == 0 or i == count:
				step = maxf(step,absf(y-city.terrain.height(p.x,p.y)))
			elif road and absf(offset) <= 1.5:
				var vehicle: float = city.bridge_road_y(p,false)+city.Y.roads
				error = maxf(error,absf(vehicle-y))
	var label := "%s %s" % [site[0],"street" if road else "trail"]
	check(error < .02 and step < ((.18 if hudson else .10) if road else .30),
		"%s floor error %.3f m, end step %.3f m" % [label,error,step])

func approaches(site: Array, trail: Dictionary, space: PhysicsDirectSpaceState3D):
	# Sample the real collision mesh at each grade station, including
	# the outsides of the turns and the ties into the bank paths.
	var error := 0.
	var count := 0
	for ramp: Array in trail.ramps:
		for i in ramp.size():
			var v: Vector3 = ramp[i]
			var direction: Vector3 = ramp[mini(ramp.size()-1,i+1)] - ramp[maxi(0,i-1)]
			var side := Vector2(direction.z,-direction.x).normalized()
			for offset: float in [-.75,0.,.75]:
				var p := Vector2(v.x,v.z) + side*offset
				var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,9.,p.y),Vector3(p.x,0.,p.y))
				var hit := space.intersect_ray(ray)
				var y: float = city.ground_y(p,true)
				error = maxf(error,absf(hit.position.y-y) if hit and is_finite(y) else INF)
				count += 1
	check(trail.ramps.size() == 3 and error < .02,
		"%s three bank paths, %d floor samples, error %.3f m" % [site[0],count,error])
	# Both Willard and Hudson carry two road approaches; keep north and
	# south approaches free of steep ledges.
	var a: Vector2 = site[3]
	var b: Vector2 = site[4]
	var worst := 0.
	for end: Vector2 in [a,b]:
		var heading := b.direction_to(a) if end == a else a.direction_to(b)
		for offset: float in [-1.5,0.,1.5]:
			var origin := end + heading.orthogonal()*offset
			var prev: float = city.terrain.height(origin.x,origin.y)
			for i in range(1,33):
				var p := origin + heading*(i*.5)
				var y: float = city.terrain.height(p.x,p.y)
				worst = maxf(worst,absf(y-prev)/.5)
				prev = y
	check(worst < .08, "%s road approach grade %.2f%%" % [site[0],worst*100.])
	# HeightMapShape3D chooses the opposite diagonal across the bank
	# cells. The short strips of road over them need their own support.
	var apron_error := 0.
	var d := a.direction_to(b)
	var probes := [b+d*.4]
	if site[1] == 0: probes.append(a-d*1.3)
	for q: Vector2 in probes:
		for lane: float in [-1.5,0.,1.5]:
			var p := q + d.orthogonal()*lane
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,9.,p.y),Vector3(p.x,0.,p.y))
			var hit := space.intersect_ray(ray)
			var ground: float = city.terrain.height(p.x,p.y)
			apron_error = maxf(apron_error,absf(hit.position.y-ground) if hit else INF)
	check(apron_error < .12, "%s street approach support %.3f m from grade" % [site[0],apron_error])
	if site[1] == 0:
		# Riders leave the landings straight onto the painted crossings.
		var lip := 0.
		for station: float in [-3.2,22.62]:
			for lane: float in [-1.5,0.,1.5]:
				var p: Vector2 = Bridges._willard(station+lane,2.35)
				lip = maxf(lip,absf(Bridges.floor_y([trail],p)-city.terrain.height(p.x,p.y)))
		check(lip < .05, "Willard crossing lips %.3f m" % lip)

# August 2026: one bridge. The path runs on its upstream edge behind a
# median fence, and nothing of the wooden deck downstream may linger.
func willard_2026(space: PhysicsDirectSpaceState3D):
	var before := JSON.stringify([city.world_json.trail,city.world_json.sidewalks])
	Bridges.reroute(city.world_json)
	check(before == JSON.stringify([city.world_json.trail,city.world_json.sidewalks]),"Willard reroute applies once")
	var ghosts := 0
	for i in range(3,18):
		for offset: float in [-6.4,-5.,-3.9]:
			var p: Vector2 = Bridges._willard(i,offset)
			var ray := PhysicsRayQueryParameters3D.create(Vector3(p.x,12.,p.y),Vector3(p.x,2.5,p.y))
			if not is_nan(Bridges.floor_y(city._unity_trail_bridges,p)) or not space.intersect_ray(ray).is_empty(): ghosts += 1
	check(ghosts == 0,"no trace of the wooden deck, %d hits" % ghosts)
	# The guide's own graph has to take the same way over.
	var guide: Dictionary = JSON.parse_string(preload("res://packed_json.gd").read("res://data/story_routes.json").get_string_from_utf8())
	Bridges.reroute_guide(guide)
	var after := JSON.stringify(guide)
	Bridges.reroute_guide(guide)
	var graph := AStar2D.new()
	for i in guide.points.size(): graph.add_point(i,city._v2(guide.points[i]))
	for edge: Array in guide.edges: graph.connect_points(int(edge[0]),int(edge[1]))
	var wrong := 0
	for goal: Vector2 in [Vector2(-1407.5,-1036.2),Vector2(-1362.,-999.8)]:
		var way := graph.get_point_path(graph.get_closest_point(Bridges.WILLARD_PARK),graph.get_closest_point(goal))
		if way.is_empty() or not way.has(Bridges.CROSSINGS[0][1]): wrong += 1
		for i in way.size()-1:
			var crossing = Geometry2D.segment_intersects_segment(way[i],way[i+1],city._v2(city.world_json.river[0][7]),city._v2(city.world_json.river[0][8]))
			if crossing != null and crossing.distance_to(Bridges.CROSSINGS[0][1].lerp(Bridges.CROSSINGS[0][2],.5)) > 2.: wrong += 1
	check(wrong == 0 and after == JSON.stringify(guide),"guidance uses the new bridge, %d wrong turns" % wrong)
	# A rider's shoulders fit the whole way, and both edges are guarded.
	var tight := 0
	var open := 0
	for i in range(1,40):
		for height: float in [6.6,7.1]:
			var c: Vector2 = Bridges._willard(i*.5,4.97)
			for side: float in [-1.,1.]:
				var q: Vector2 = Bridges._willard(i*.5,4.97+side*1.2)
				if not space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x,height,c.y),Vector3(q.x,height,q.y))).is_empty(): tight += 1
				q = Bridges._willard(i*.5,4.97+side*1.9)
				if i in range(2,39) and space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x,height,c.y),Vector3(q.x,height,q.y))).is_empty(): open += 1
	check(tight == 0 and open == 0,"nine-foot path clear for 2.4 m, %d snags, %d unguarded" % [tight,open])
	# The trail still joins up: park, bridge, north and the second crossing.
	var line: Array = city.world_json.trail[4]
	var north: Array = city.world_json.trail[75]
	var park: Array = city.world_json.trail[5]
	check(city._v2(line[0]).is_equal_approx(city._v2(north[-1])) and city._v2(park[-1]).is_equal_approx(city._v2(line[0])) and city._v2(line[4]).is_equal_approx(Bridges.WILLARD_PARK),"Willard path meets the trail on both banks")
	var worst := 0.
	var samples := 0
	for route: Array in [[north[-2],line[0]],[park[-3],park[-2],line[0]],line.slice(0,6)]:
		for i in route.size()-1:
			var a: Vector2 = city._v2(route[i])
			var b: Vector2 = city._v2(route[i+1])
			for k in ceili(a.distance_to(b)/.25):
				var p := a.move_toward(b,k*.25)
				var q := a.move_toward(b,k*.25+.25)
				worst = maxf(worst,absf(ride_y(p)-ride_y(q))/maxf(.05,p.distance_to(q)))
				samples += 1
	check(worst < .20,"continuous ride, %d steps, steepest %.1f%%" % [samples,worst*100.])

func ride_y(p: Vector2) -> float:
	var y: float = Bridges.floor_y(city._unity_trail_bridges,p)
	return y if not is_nan(y) else city.terrain.height(p.x,p.y)

func willard_bend():
	# The immediately upstream segment is visible through the Willard
	# truss. Make sure the channel reaches it without a vertical water step.
	var line: Array = city.world_json.river[0]
	var a: Vector2 = city._v2(line[6])
	var b: Vector2 = city._v2(line[7])
	var depth := INF
	var low := INF
	var high := -INF
	for i in range(1,81):
		var p := a.lerp(b,float(i)/81.)
		var y := mesh_y(water,p)
		depth = minf(depth,y-city.terrain.height(p.x,p.y))
		low = minf(low,y)
		high = maxf(high,y)
	check(depth > .10 and high-low < .15, "Willard inlet depth %.3f m, range %.3f m" % [depth,high-low])

func bank_trail(label: String, line: Array, start: int, steps: int):
	# The cuts share 4 m terrain cells with paths paralleling the river.
	# Apply the bridge audit's 4% cross-slope limit on both banks.
	var a: Vector2 = city._v2(line[start])
	var heading := a.direction_to(city._v2(line[start+1]))
	var edge := heading.orthogonal()*2.
	var worst := 0.
	for i in steps:
		var p := a + heading*(i*.25)
		var mid: float = city.surface_y(p,true)
		var left: float = city.surface_y(p-edge,true)
		var right: float = city.surface_y(p+edge,true)
		worst = maxf(worst,(maxf(mid,maxf(left,right))-minf(mid,minf(left,right)))/4.)
	check(worst < .04, "%s trail, worst cross-slope %.2f%%" % [label,worst*100.])

func ribbon_faces(kind: String, segments: PackedInt32Array) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var next: Array = city._ribbon_emit(city._passes.size()-1,segments)
	while not next.is_empty(): next = next[0].call()
	for item: Array in city.sts.values():
		if item[3].get_slice("+",0) != kind: continue
		var mesh = item[0].commit()
		if mesh != null: faces.append_array(mesh.get_faces())
	return faces

func paving_joins():
	# Dropping a whole draped strip by its midpoint leaves a narrow
	# wedge of turf at the outside of a turn, even on a rideable ramp.
	var ends := []
	for trail: Dictionary in city._unity_trail_bridges:
		for path: Array in trail.ramps:
			var d: Vector3 = path[-1] - path[-2]
			ends.append([Vector2(path[-1].x,path[-1].z),Vector2(d.x,d.z).normalized()])
	city._ribbons("trail",city.world_json.trail,4.,city.Y.trail,city.COL.trail)
	var lines: Array = city._passes[-1][1]
	var segments := PackedInt32Array()
	for i in lines.size():
		for j in lines[i].size()-1:
			for end: Array in ends:
				var near := Geometry2D.get_closest_point_to_segment(end[0],lines[i][j],lines[i][j+1])
				if near.distance_to(end[0]) > 3.: continue
				segments.append(i)
				segments.append(j)
				break
	var faces := ribbon_faces("trail",segments)
	var gaps := 0
	for end: Array in ends:
		for step in range(1,11):
			for offset: float in [-1.5,0.,1.5]:
				var p: Vector2 = end[0]+end[1]*(step*.05)+end[1].orthogonal()*offset
				if is_nan(Bridges.floor_y(city._unity_trail_bridges,p)) and mesh_y(faces,p) <= city.terrain.height(p.x,p.y):
					gaps += 1
	check(ends.size()==6 and gaps==0,"Six paved approaches, %d gaps to the draped trail" % gaps)

# Run after paving_joins, which tests the bare ribbon before crosswalk cuts.
func willard_rider_lift():
	for i in [4,5,75]: city._index_line(city.world_json.trail[i],3.,true)
	city._trail_crossings(city.world_json)
	var lift := 0.
	for p: Vector2 in [Bridges.WILLARD_JOIN,Bridges._willard(21.,4.97)]:
		lift = maxf(lift,absf(city.lift_at(p,true)))
	var bank := Bridges.WILLARD_JOIN.move_toward(Bridges.WILLARD_NORTH,10.)
	check(lift < .001 and is_equal_approx(city.lift_at(bank,true),city.Y.trail),
		"no extra rider lift on Willard landings, normal lift on bank trail")
	var cross := Bridges._willard(22.62,2.6)
	var paint: float = city.terrain.height(cross.x,cross.y) + city.Y.roads + city.CROSSWALK_ROAD_LIFT
	var paving := Bridges.floor_y(city._unity_trail_bridges,cross)
	check(paint > paving and absf(paving + city.lift_at(cross,true) - paint) < .001,
		"only lift from the landing to the overlapping crosswalk")

func run():
	city = load("res://world/world_builder.gd").new()
	city.world_json = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	load("res://world/deck_clean.gd").clean(city.world_json)
	city.terrain = load("res://world/terrain.gd").new(false)
	city.prepare_ground_raster(false)
	var w: Dictionary = city.world_json
	var roads: Array = w.roads.filter(func(r): return r.get("name") in ["Willard Street","South Hudson Street"])
	city._road_net({"roads":roads,"river":w.river,"srt":w.srt,"trail":w.trail,"sidewalks":[]})
	city._find_bridges(w)
	city._ribbons("river",w.river,14.,city.Y.river,city.COL.river,true)
	var segments := PackedInt32Array([0,6])
	for site: Array in SITES:
		segments.append(site[1])
		segments.append(site[2])
	water = ribbon_faces("river",segments)
	# Use the collision shapes which would be activated by the tile streamer.
	var body := StaticBody3D.new()
	root.add_child(body)
	for cols: Dictionary in city._cols.values():
		for i in cols.shapes.size():
			var shape := CollisionShape3D.new()
			shape.shape = city._cols_shapes[cols.shapes[i]]
			shape.transform = city._col_transform(cols.columns, i)
			body.add_child(shape)
	for trail: Dictionary in city._unity_trail_bridges:
		body.add_child(Bridges.build(trail,"UnityBridge"))
	await physics_frame
	await physics_frame
	var space := body.get_world_3d().direct_space_state
	for site: Array in SITES:
		var matches: Array = city._unity_trail_bridges.filter(func(t): return t.a.distance_to(site[3]) < 40.)
		check(matches.size()==1, "%s mapped trail crossing" % site[0])
		if matches.size()!=1: continue
		channel(site,matches[0],space)
		deck(site,matches[0],true,space)
		deck(site,matches[0],false,space)
		approaches(site,matches[0],space)
	willard_2026(space)
	willard_bend()
	paving_joins()
	bank_trail("Downstream Hudson",w.trail[25],1,120)
	bank_trail("Upstream Willard",w.trail[75],-2,60)
	willard_rider_lift()
	body.free()
	city.terrain.free()
	city.free()
	quit(failures)
