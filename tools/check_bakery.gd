extends SceneTree
## A real bag, the road graph, and all five rotations of mill village porches.
## Run with tools/run_check.sh check_bakery in a disposable game profile.
const BAKERY = preload("res://content/bakery.gd")
const PLAN = preload("res://world/mill_village.gd")
var main:Node
var city:Node
var rider:CharacterBody3D
var checks:=0
var doors:={}
var failures:=0
var capsule:=PhysicsShapeQueryParameters3D.new()

func _initialize():
	run.call_deferred()

func check(ok:bool,note:String):
	checks+=1
	if not ok:
		failures+=1
		print("BREAD FAIL ",note)

func wait_frames(n:int):
	for i in n: await physics_frame

func address(at:Vector3) -> Array:
	for row in city.bakery_stops:
		if row[0]==at: return row
	return []

func obstructed(point:Vector2) -> String:
	var at:Vector3=main.ground(point)
	capsule.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*1.019)
	var solids:=rider.get_world_3d().direct_space_state.intersect_shape(capsule,8)
	for hit in solids:
		var who=hit.collider
		if not who is StaticBody3D: continue
		var owner=who.shape_find_owner(hit.shape)
		var transform=who.global_transform*who.shape_owner_get_transform(owner)
		print("SOLID ",who.get_path()," at ",at," terrain=",city.terrain.height(at.x,at.z)," center=",transform.origin," shape=",who.shape_owner_get_shape(owner,0))
		return str(who.get_path())+" at "+str(point)
	return ""

func clear_walk(a:Vector2,b:Vector2,street:String):
	var steps:=maxi(1,ceili(a.distance_to(b)*2.5))
	for i in range(steps+1):
		var point:=a.lerp(b,float(i)/steps)
		var obstruction:=obstructed(point)
		if obstruction!="":
			check(false,street+" obstructed by "+obstruction)
			return
	check(true,street)

func check_counter():
	var before:=int(main.save.bucks)
	main.bakery_run.rpc_id(1,false)
	check(main.bakery.is_empty(),"cannot collect remotely")
	rider.global_position=main.counter()
	main._dlv_tick(1,rider,main.clock)
	check(main.bakery.is_empty(),"visiting the coffee window alone starts no job")
	main.party_session=true
	main.bakery_run.rpc_id(1,false)
	check(main.bakery.is_empty(),"Party Mode stays separate")
	main.party_session=false
	main.econ[1].quests.q_mike_pizza={}
	main.bakery_run.rpc_id(1,false)
	check(main.bakery.is_empty(),"chapter in progress")
	main.econ[1].quests.erase("q_mike_pizza")
	main.trial[1]={"next":1}
	main.bakery_run.rpc_id(1,false)
	check(main.bakery.is_empty(),"time trial in progress")
	main.trial.erase(1)
	main.bakery_run.rpc_id(1,false)
	check(main.bakery.get("stop")==1,"first request")
	main.bakery_run.rpc_id(1,true)
	check(not main.busy(1) and main.bakery.is_empty() and main.target==null,"cancel returns bag and clears guidance")
	check(main.save.bucks==before and rider._loaves==0 and main.save.get("bakery_loops",0)==0,"no reward for a returned bag")

func complete_route(day:int):
	rider.global_position=main.counter()
	var at:=Vector2(rider.global_position.x,rider.global_position.z)
	main.bakery_run.rpc_id(1,false)
	check(main.dlv.has(1) and not main.dlv[1].timed and main.target_end==0.,"untimed solo bag")
	if main.bakery.is_empty(): return
	var road=main.lifestyle.guide.road
	var route:Dictionary=main.dlv[1]
	var start:=int(main.save.bucks)
	var now:=float(main.clock)+14400.
	main._dlv_tick(1,rider,now)
	check(main.dlv.has(1),"still active after four hours")
	print("ROUND ",day+1," ",route.streets," ",route.pool)
	for leg in BAKERY.ROUNDS[day].size():
		if main.bakery.is_empty(): check(false,"missing stop");return
		var street:String=main.bakery.street
		var goal:Vector3=main.target
		var point:=Vector2(goal.x,goal.z)
		var row:=address(goal)
		check(not doors.has(goal),street+" distinct porch")
		doors[goal]=true
		check(not row.is_empty(),street+" is a real address")
		if row.is_empty(): return
		check(street==BAKERY.ROUNDS[day][leg][0],"wrong street on round "+str(day+1)+", leg "+str(leg+1)+": "+street)
		check(rider._loaves==3-leg and main.bakery.stop==leg+1,street+" bag count")
		var bag:=rider.visual.get_node_or_null("BreadBag") as MeshInstance3D
		check(bag!=null and bag.mesh==rider.LOAF_BAGS[3-leg],street+" bag model")
		road._solve(at,point)
		check(road.path.size()>1 and road.path[-1].distance_to(point)<34.,street+" route over road graph")
		check(road.length()<1250. and road.length()>25.,street+" leg distance "+str(road.length()))
		city.stream([point],-1.)
		city.update_colliders([goal])
		await wait_frames(2)
		check(city.trees_near(point,1.55).is_empty(),street+" tree trunk")
		clear_walk(row[3],point,street)
		rider.global_position=goal+Vector3.UP*7.
		main._dlv_tick(1,rider,now)
		check(main.target==goal,street+" flying overhead")
		rider.global_position=goal
		rider.parked=true
		main._dlv_tick(1,rider,now)
		check(main.target==goal,street+" parked in a menu")
		rider.parked=false
		rider.global_position=goal.lerp(Vector3(row[3].x,goal.y,row[3].y),.24)
		if rider.global_position.distance_to(goal)>3.7:
			rider.global_position=goal.move_toward(rider.global_position,3.7)
		main._dlv_tick(1,rider,now)
		main._dlv_tick(1,rider,now)
		check(main.save.bucks-start==(leg+1)*main.DELIVERY_BUCKS,street+" exactly one payment")
		at=point
	check(main.save.bakery_loops==day+1 and not main.busy(1),"round complete")
	check(main.bakery.is_empty() and main.target==null and rider._loaves==0,"no guide or bag after "+str(day))
	check(rider.visual.get_node_or_null("BreadBag")==null,"old bag freed")

func check_events():
	var net=root.get_node("Net")
	var before:=int(main.save.bucks)
	var start:Vector3=main.counter()
	rider.global_position=start
	main.custom_delivery(1,start,[start+Vector3.RIGHT*17.])
	main.bakery_run.rpc_id(1,false)
	check(main.bakery.is_empty(),"separate event delivery waiting")
	main._dlv_tick(1,rider,main.clock)
	check(main.target_end>0. and not main.bakery and net.races.delivery.starts.has(1),"event timer and race")
	main._dlv_tick(1,rider,main.clock+main.DELIVERY_TIME+1.)
	check(not net.races.has("delivery") and not main.dlv.has(1) and main.target==null,"expiry clears opponent")
	check(before==main.save.bucks,"expiry has no payout")
	main.bakery_run.rpc_id(1,false)
	net.race_started(1,"delivery")
	main.bakery_run.rpc_id(1,true)
	check(not net.races.has("delivery"),"returning a bag clears race")
	check(BAKERY.plan(city.bakery_stops,0)==BAKERY.plan(city.bakery_stops,BAKERY.ROUNDS.size()),"route rotation wraps")

func run():
	if FileAccess.file_exists("user://slots.json"): quit(2);return
	seed(1048)
	load("res://world/env.gd").save_quality("Basic")
	main=load("res://main.tscn").instantiate()
	main.SAVE="user://test-bread.json"
	root.add_child(main)
	current_scene=main
	await wait_frames(7)
	main.save.free_play=true
	main.save.new_slot=true
	main.save.done=[]
	main.save.story_completed=[]
	main.save.quests={}
	main.save.time={"hour":10.17,"season":"spring","day":0}
	main.save.calendar_month=4
	await main.begin(false)
	await wait_frames(28)
	city=main.get_node("World")
	rider=main.me()
	rider.select_vehicle("bike")
	rider.set_physics_process(false)
	rider.parked=false
	var body:=CapsuleShape3D.new()
	body.radius=.35
	body.height=1.46
	capsule.shape=body
	capsule.exclude=[rider.get_rid()]
	check_counter()
	var xy:=PLAN.world(Vector2(17.825,-3.97))
	city.stream([xy],-1.)
	city.update_colliders([rider.global_position])
	await wait_frames(3)
	var road=main.lifestyle.guide.road
	while not road.ready:
		road.update(xy,Vector2(-2137.8,-2687.7),.05)
		if not road.ready: await wait_frames(1)
	check(road.path.size()>2,"road graph available")
	var joins:=0
	for id in road.graph.get_point_ids():
		var p:Vector2=road.points[id]
		if PLAN.BOUNDS.has_point(p) and PLAN.plan(p).length()<45. and p.distance_to(xy)<37.:
			for dest in road.graph.get_point_connections(id):
				if id>dest: continue
				var end:Vector2=road.points[dest]
				if not PLAN.BOUNDS.has_point(end): continue
				clear_walk(p,end,"Café exit "+str(PLAN.plan(p))+" to "+str(PLAN.plan(end)))
				joins+=1
	check(joins>=15,"all exits in graph")
	for i in BAKERY.ROUNDS.size(): await complete_route(i)
	check_events()
	print("BREAD DONE ",checks," checks, failures=",failures)
	quit(1 if failures else 0)
