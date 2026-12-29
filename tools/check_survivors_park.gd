extends SceneTree
## Launch the game with a fresh private XDG_DATA_HOME. Exercise both banks,
## the turn on the SRT, the branch from trail 52, the overlook and the
## west-bank garden walk, Church Street approaches and lawn loop in play.
## Ride and walk both ways down the centre and each passing lane. The
## eastbound route runs through the city sidewalk at the trail 47 bend.
## godot --headless --path game -s ../tools/check_survivors_park.gd -- --quality=Low
const SITE = preload("res://world/survivors_park.gd")
const U := Vector3.UP
var player: CharacterBody3D
var city: Node3D
var failures := 0
var samples := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, label: String):
	if ok: return
	failures += 1
	print("SURVIVORS FAIL ",label)

func floor_hit(p: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(p+U*.65,p-U*1.2,1,[player.get_rid()])
	return city.get_world_3d().direct_space_state.intersect_ray(q)

func top(p: Vector2,y: float) -> Vector3:
	return Vector3(p.x,y,p.y)

# Survey three lines with the same capsule size as the player. A vehicle
# must be able to pass a walker at the bend as well as on the straight.
func survey(path: Array, name: String):
	var capsule := CapsuleShape3D.new()
	capsule.radius = .35
	capsule.height = 1.8
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	var blocked := []
	var unsupported := []
	var mismatch := []
	var worst := 0.
	for i in path.size()-1:
		var a: Vector3 = path[i]
		var b: Vector3 = path[i+1]
		var lateral := (b-a).cross(U).normalized()
		var steps := ceili(a.distance_to(b)/.31)
		for k in steps:
			for side: float in [-.73,0.,.73]:
				var p := a.lerp(b,float(k)/steps)+lateral*side
				samples += 1
				var hit := floor_hit(p)
				if hit.is_empty():
					unsupported.append(p)
					continue
				var foot: Vector3 = hit.position
				q.transform = Transform3D(Basis.IDENTITY,foot+U*.976)
				var hits := city.get_world_3d().direct_space_state.intersect_shape(q,3)
				if not hits.is_empty():
					blocked.append([p,hits[0].collider.get_path()])
				var y: float = city.ground_y(Vector2(p.x,p.z),true)
				var delta := absf(y-foot.y)
				worst = maxf(delta,worst)
				# On the short transition to terrain the player smoothly
				# transfers from physical deck height to the visual trail lift.
				var exact: bool = hit.collider.name == "deck" and is_finite(city._falls_bench_y(Vector2(p.x,p.z)))
				if delta > (.084 if exact else .23): mismatch.append([p,foot.y,y])
	check(unsupported.is_empty(),name+" unsupported "+str(unsupported.slice(0,3)))
	check(blocked.is_empty(),name+" blocked "+str(blocked.slice(0,3)))
	check(mismatch.is_empty(),name+" floor mismatch "+str(mismatch.slice(0,4)))
	print("SURVIVORS SURVEY ",name," blocked ",blocked.size()," missing ",unsupported.size()," disagreement ",mismatch.size()," peak ",worst)

func ride(path: Array, name: String, mode: String):
	player.mode = mode
	var pace := 14. if mode == "bike" else 4.
	var dt := 1./Engine.physics_ticks_per_second
	var start := floor_hit(path.front())
	check(not start.is_empty(),name+" unsupported start")
	if start.is_empty(): return
	player.global_position = start.position+U*.01
	player.velocity = Vector3.ZERO
	player.speed = 0.
	player.ground_lift = 0.
	player.reset_physics_interpolation()
	await physics_frame
	var next := 1
	var lost := 0
	var stuck := 0
	var peak := 0.
	var rise := 0.
	for tick in 4800:
		var from := player.global_position
		var d: Vector3 = path[next]-from
		d.y = 0.
		if d.length()<maxf(.23,pace*dt*1.15):
			next += 1
			if next >= path.size(): break
			d = path[next]-from
			d.y = 0.
		player.velocity = d.normalized()*pace+U*(player.velocity.y-24.*dt)
		player._move_with_curb_step(dt,player.is_on_floor())
		player._ride_height(dt)
		var p := player.global_position
		if not p.is_finite() or p.y < SITE.WEST-1.: break
		if tick > 8:
			var y: float = city.ground_y(Vector2(p.x,p.z),true)
			peak = maxf(peak,absf(p.y+player.visual.position.y-y))
			rise = maxf(rise,absf(p.y-from.y))
			if not player.is_on_floor(): lost+=1
		stuck = stuck+1 if from.distance_to(p)<.003 else 0
		if stuck>25: break
		if tick%64 == 0: await physics_frame
	var tag := "%s %s" % [name,mode]
	print("SURVIVORS MOTION ",tag," ",next,"/",path.size()," end ",player.global_position," largest step ",rise," height error ",peak," airborne ",lost)
	check(next==path.size() and rise<.12 and peak<.18 and lost==0,tag+" continuous contact")

func railing(at: Vector3, toward: Vector3, expected: float, name: String):
	var a := at+U*.71
	var ray := PhysicsRayQueryParameters3D.create(a,a+toward.normalized()*(expected+.35),1,[player.get_rid()])
	var hit := city.get_world_3d().direct_space_state.intersect_ray(ray)
	check(not hit.is_empty() and hit.collider.name=="rails" and absf(a.distance_to(hit.position)-expected)<.08,name+" guard")

# The same map point can be on the roof or in front of a ground-floor
# door. The floor and the height query must agree for both positions.
func stacked_floors():
	for i in range(9,21):
		var d := Vector2.from_angle(TAU*i/32.)
		for r: float in [7.19,7.85,8.35]:
			var p := SITE.COURT+d*r
			for y: float in [SITE.EAST,SITE.LEVEL]:
				var hit := floor_hit(top(p,y))
				if y==SITE.EAST and (hit.is_empty() or hit.collider.name!="deck"): continue
				check(not hit.is_empty() and absf(hit.position.y-y)<.02,"floor at "+str(p))
				check(absf(city.ground_y(p,false,true,y)-y)<.02,"floor lookup at "+str(p))
	check(not SITE.on_overlook(SITE.COURT+Vector2.UP*10.31,SITE.LEVEL),"north sill")
	check(not SITE.on_overlook(SITE.COURT+Vector2.RIGHT*10.36,SITE.LEVEL),"open lawn")

func exercise(path: Array, name: String):
	survey(path,name)
	for offset: float in [-.73,0.,.73]:
		var lane: Array = []
		for n in range(path.size()):
			var v: Vector3 = path[mini(n+1,path.size()-1)]-path[maxi(0,n-1)]
			lane.append(path[n]+v.cross(U).normalized()*offset)
		for mode in ["bike","walk"]:
			await ride(lane,name+" lane "+str(offset)+" outbound",mode)
			lane.reverse()
			await ride(lane,name+" lane "+str(offset)+" return",mode)
			lane.reverse()

# Follow the City garden walk from the plaza through both bends to the
# stone path. Keep these waypoints independent of the generated slabs.
func garden_walk():
	var approach := [Vector3(240.2,-12.71,400.7), Vector3(238.5,-12.57,404.1),
			Vector3(235.2,-12.2,410.9), Vector3(233.5,-12.,414.3),
			Vector3(233.,-11.9,416.), Vector3(233.,-11.84,417.8)]
	var bends := [Vector3(232.,-11.8,419.5), Vector3(230.2,-11.6,422.9),
			Vector3(228.2,-11.4,426.2), Vector3(226.8,-11.25,427.6),
			Vector3(225.17,-11.15,429.45), Vector3(224.72,-11.15,430.45),
			Vector3(224.86,-11.15,431.28), Vector3(225.33,-11.15,431.91),
			Vector3(226.01,-11.15,432.39), Vector3(226.8,-11.15,432.43),
			Vector3(227.43,-11.15,432.03), Vector3(230.,-11.34,429.5),
			Vector3(233.,-11.52,427.1), Vector3(235.93,-11.75,424.7),
			Vector3(236.81,-11.75,424.02), Vector3(237.76,-11.75,424.1),
			Vector3(238.41,-11.75,424.7), Vector3(238.62,-11.75,425.5),
			Vector3(238.43,-11.75,426.33), Vector3(238.04,-11.75,426.92),
			Vector3(235.7,-11.88,428.6), Vector3(233.32,-12.,430.66),
			Vector3(230.,-12.21,436.3), Vector3(228.5,-12.21,438.)]
	var landing := [Vector3(234.5,-11.84,419.1), Vector3(236.,-11.84,420.3),
			Vector3(236.9,-11.84,421.)]
	await exercise(approach + bends, "Garden")
	await exercise(approach + landing, "Landing")
	var from_bends := bends.slice(0, 4)
	from_bends.reverse()
	await exercise(from_bends + [approach.back()] + landing, "Garden turn")

func run():
	if FileAccess.file_exists("user://slots.json"):
		push_error("Use a fresh private XDG_DATA_HOME for this check")
		quit(2)
		return
	var host: Node = load("res://main.tscn").instantiate()
	host.SAVE = "user://survivors-park-check.json"
	root.add_child(host)
	current_scene = host
	for i in 6: await process_frame
	host.save.new_slot = true
	host.save.free_play = true
	host.save.position = [295.6,-11.71,448.6]
	host.save.calendar_month = 4
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	await host.begin(false)
	city = host.get_node_or_null("World")
	player = host.me()
	if city == null or player == null:
		check(false,"gameplay startup did not produce a world and player")
		host.queue_free()
		quit(1)
		return
	player.set_physics_process(false)
	host.set_process(false)
	host.set_physics_process(false)
	city.set_process(false)
	city.tier = city.tier.duplicate()
	city.tier.stream = 195.
	var focus := Vector2(289.,437.)
	city.stream_focus = focus
	city.terrain.stream(focus)
	city.stream([focus],140.)
	city._dt_stream([focus],true)
	city.update_colliders([SITE.BASE,top(SITE.HIT,SITE.WEST),Vector3(255.,SITE.WEST,406.)])
	for j in 10: await physics_frame
	var park := city.find_child("Cancer_Survivors_Park",true,false)
	var crossing: Node3D = city.landmarks.get("srt_bridge_6")
	check(park!=null and crossing!=null,"both park and crossing loaded")
	if park and crossing:
		var bridge: Array = city.trail_bridges[6]
		check(SITE.crossing(bridge[4]) and is_equal_approx(bridge[1],2.*SITE.HALF),"SRT span and landmark")
		check(absf(bridge[2]-SITE.WEST)<.003 and absf(bridge[3]-SITE.EAST)<.003,"graded landing levels")
		for part in [park,crossing]:
			for lod in ["Detail","Silhouette"]:
				check(part.has_node(lod) and part.get_node(lod).mesh.get_surface_count()==1,"single surface "+lod)
		stacked_floors()
		var xf := crossing.global_transform
		for s: float in [-1.,1.]:
			railing(xf*Vector3(0.,.2,0.),xf.basis.z*s,2.176,"bridge")
			railing(top(SITE.COURT,SITE.LEVEL),Vector3.RIGHT*s,10.19,"terrace")
		var river := [top(SITE.HIT-SITE.AXIS*39.,SITE.WEST),top(SITE.HIT-SITE.AXIS*SITE.HALF,SITE.WEST),
				top(SITE.HIT+SITE.AXIS*SITE.HALF,SITE.EAST)]
		for v in [Vector2(295.6,448.6),Vector2(296.3,453.),Vector2(297.9,457.1),Vector2(300.2,460.8),
				Vector2(303.,464.2),Vector2(306.4,467.),Vector2(308.1,468.),Vector2(313.,470.9),Vector2(316.5,473.7)]:
			river.append(top(v,SITE.EAST))
		await exercise(river,"Reedy")
		var roof := [Vector3(321.32,-9.97,443.2),Vector3(321.51,-9.97,441.32),top(SITE.ENTRY,SITE.ENTRY_Y)]
		for walk in park.get_node("Detail").mesh.get_meta("walks"):
			if top(walk[0],walk[2]).distance_to(roof.back())<.045: roof.append(top(walk[1],walk[3]))
		check(roof.size()>20,"continuous upper boardwalk")
		for i in range(4,roof.size()-1,3):
			var side: Vector3 = (roof[i+1]-roof[i-1]).cross(U).normalized()
			railing(roof[i],side,1.55,"boardwalk")
			railing(roof[i],-side,1.55,"boardwalk")
		roof.append(top(SITE.COURT+Vector2.DOWN*6.,SITE.LEVEL))
		await exercise(roof,"Overlook")
		city.update_colliders([Vector3(233.,-11.84,417.8)])
		for i in 4: await physics_frame
		await garden_walk()
		# Stay on the mapped approaches and around the lawn. The
		# shorter line beside the pavilion (trail 50) is a staircase.
		var trail = root.get_node("Crowd").lines.trail
		for test in [["Church",trail[58].pts.slice(0,11)],
				["Plaza",trail[58].pts.slice(26)],
				["Lawn",trail[49].pts + trail[55].pts.slice(1) + trail[54].pts.slice(1) + trail[53].pts.slice(1)]]:
			var route := []
			for p: Vector2 in test[1]: route.append(top(p,city.ground_y(p,true)))
			city.update_colliders(route)
			for j in 4: await physics_frame
			await exercise(route,test[0])
		# Sample across the first riser of each flight on the direct path.
		for foot in [Vector3(319.3,-11.59,464.6), Vector3(322.65,-10.855,458.7)]:
			var low := floor_hit(foot + Vector3.BACK*.25)
			var high := floor_hit(foot + Vector3.FORWARD*.25)
			check(not low.is_empty() and not high.is_empty() and high.position.y-low.position.y > .10,
					"missing stair beside pavilion at "+str(foot))
	print("SURVIVORS RESULT samples=",samples," failures=",failures)
	host.queue_free()
	for i in 4: await process_frame
	quit(0 if not failures else 1)
