extends SceneTree
## Real café seating, menu, story prices, market activity and street access. Run via run_check.sh.
const PLAN = preload("res://world/coffee_patio.gd")
var host: Node
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		print("LUNCH STOP FAIL ", description)

func wait_frames(n: int):
	for i in n: await physics_frame

func run():
	seed(1048)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://lunch-stop.json"
	root.add_child(host)
	current_scene = host
	await wait_frames(4)
	host.save.free_play = true
	host.save.new_slot = true
	host.save.done = []
	host.save.story_completed = []
	host.save.quests = {}
	host.save.time = {"hour":10.17,"season":"spring","day":0}
	host.save.calendar_month = 4
	await host.begin(false)
	await wait_frames(12)
	var ex = root.get_node("Interact").explore
	var w = host.get_node("World")
	var sit = ex.sit
	var p: CharacterBody3D = host.me()
	var c := host.content as Node
	check(c.access.restaurants.size()==434,"complete set of reachable frontages")
	for key in c.access.restaurants:
		var rec: Array = c.access.restaurants[key]
		var q := Vector2(rec[0],rec[1])
		check(not w.in_carriageway(q,.25) and not w._on_trail(q) and w._poly_at(q).is_empty(),"clear board at "+key+" "+str(q))
		check(c.near_restaurant(Vector3(q.x,0,q.y))==key,"correct counter at "+key)
	for i in c.access.bcycle.size():
		var rec: Array = c.access.bcycle[i]
		check(c.near_bcycle(Vector3(rec[0],0,rec[1]))==c.places.bcycle[i].name,"rack and bike sign "+str(i))
	for key in c.access.hammocks:
		var rec: Array = c.access.hammocks[key]
		var q: Array = c.places.hammock_spots[key]
		check(Vector2(q[0],q[1]).distance_to(Vector2(rec[0],rec[1]))<4.1,"hammock post accompanies resting spot")
	var plates := 0
	var trips := 0
	for b in c.buses:
		check(b.stop_xz.size()==b.route.stops.size(),"route keeps every stop")
		for i in b.stop_xz.size():
			var key := "%s_%d"%[b.route.id,i]
			var row: Array = c.access.stops[key]
			if row.size()==1:
				check(not c.get_node_or_null("BusStop_"+key),"no duplicate "+key)
				key=row[0]
				row=c.access.stops[key]
			else:
				plates+=1
			var sign: Node3D = c.get_node_or_null("BusStop_"+key)
			check(sign and b.route.id in sign.get_child(1).text.split("
") and b.route.id in sign.get_child(2).text.split("
"),"both faces list "+key)
			var at: Vector2 = b.stop_xz[i]
			check(sign and at.distance_to(Vector2(sign.position.x,sign.position.z))<.02,"waiting at "+key)
			check(not w.in_carriageway(at,.15) and w._poly_at(at).is_empty(),"post on curb "+key)
			trips+=1
	check(c.stop_signs.size()==plates and plates<trips and trips==458,"served by shared signs")
	var site: Transform3D = host.lmx[PLAN.ID]
	var patio = c.patio
	var inverse := site.affine_inverse()
	p.select_vehicle("walk")
	await host.teleport(site*Vector3(-3.3,.24,-4.),true)
	await wait_frames(32)
	var available := {}
	for chair in patio.riders + patio.guests:
		var pos: Vector3 = inverse * chair[0]
		var target := pos + inverse.basis * (Basis(Vector3.UP,chair[1])*Vector3.FORWARD) * .72
		var valid := false
		for point: Vector2 in PLAN.TABLES:
			if absf(target.z-point.y)<.005 and absf(target.x-point.x)<.56:
				valid = true
		check(valid and absf(pos.y-.59)<.005,"aligned bench, facing table "+str(pos))
		check(not available.has(chair[0]),"no double booking")
		available[chair[0]] = true
	var taken := {}
	for chair in patio.guests:
		check(patio.seat_guest(taken)==chair,"guest follows plan")
	check(patio.seat_guest(taken).is_empty(),"no seats left")
	check(patio.riders.size()==11,"all clear approaches on the trail side")
	var guests := 0
	for id in c.npcs:
		var n: Node3D = c.npcs[id]
		if not n.get_meta("sit",false) or site.origin.distance_to(n.position)>12.: continue
		guests += 1
		check(n.get_meta("bench",false) and n.position==n.get_meta("anchor"),"guest sits without placeholder stool")
		var found := false
		for chair in patio.guests:
			if n.position.distance_to(chair[0]-Vector3.UP*.58)<.01: found = true
		check(found,"guest sits on an actual bench")
	check(guests>0,"breakfast neighbors")
	for chair in patio.riders:
		var approach: Vector3 = chair[0]+site.basis*Vector3(0.,-.46,-.549)
		p.global_position = approach
		p.velocity = Vector3.ZERO
		p.rotation.y = chair[1]
		p.reset_physics_interpolation()
		await wait_frames(5)
		var start := p.global_transform
		check("sit" in c.npc_prompt(p),"invitation at "+str(inverse*p.global_position))
		check(c.use(p) and c.seat_name==PLAN.NAME,"sit")
		await wait_frames(8)
		check(sit.seated and p.parked and p.hold_clip=="sit","parked with hip on bench")
		check(p.global_position.distance_to(chair[0]+Vector3.DOWN*.58)<.01,"selected own seat")
		check(c._breakfast.is_visible_in_tree() and absf(c._breakfast.global_position.y-site.origin.y-.824)<.01,"plate on table")
		check(p.regen_mult>=3.,"patio rest bonus")
		check(not c.menu.visible and root.get_node("Events/Lore").prompt.text.is_empty(),"no popups while seated")
		check(c.use(p) and not c.sitting,"stand")
		check(not c._breakfast.visible and p.global_position.distance_to(start.origin)<.01,"clean table and return to the aisle")
		await wait_frames(4)
	p.global_position = host.counter()+site.basis*Vector3(.04,.1,-.56)
	p.velocity = Vector3.ZERO
	await wait_frames(12)
	check(not c.menu.visible and not root.get_node("ControllerUI").blocks_gameplay(),"no automatic shop")
	print("WINDOW ",inverse*p.global_position," center ",inverse*host.counter()," signs ",c.places.restaurants[PLAN.ID]," near ",c.near_restaurant(p.global_position)," prompt ",host.hud_prompt," lore ",root.get_node("Events/Lore").prompt.text)
	check(c.near_restaurant(p.global_position)==PLAN.ID,"correct ordering window")
	check(c._ride_stock().is_empty(),"Free Play already has every ride")
	Input.action_press("use")
	await wait_frames(3)
	Input.action_release("use")
	await wait_frames(3)
	check(c.menu.visible and not c.sitting,"one button opens the café menu")
	check(not c.menu.items.any(func(it): return it.buff.has("ride")),"no repeats in Free Play")
	var before: int = c.st().bucks
	check(before>=6 and not c._street_labels.visible,"can afford breakfast, labels out of the way")
	c.menu._select(0)
	c.menu._place_order()
	c.menu._place_order()
	await wait_frames(3)
	check(c.st().bucks==before-6 and p.regen_mult>=2.0,"biscuit charged only once and stamina restored")
	check(not c.menu.visible and c._street_labels.visible,"walk away with the view restored")
	# Keep this test on isolated slots and exercise the same host-side
	# inventory check as a new Story character.
	for record in [host.save,host.econ[1]]:
		record.free_play = false
		record.owned = []
		record.bucks = 2890
	c.open_menu(PLAN.ID)
	var idx: int = c.menu.items.find_custom(func(it): return it.buff.get("ride","")=="bike")
	check(idx>=0,"rides offered at the window")
	if idx>=0:
		c.menu._select(idx+1)
		check(c.menu.purchase.disabled,"buy a bike before upgrading")
		c.menu._place_order()
		check(c.st().bucks==2890,"locked purchase costs nothing")
		c.menu._select(idx)
		c.menu._place_order()
		await wait_frames(4)
		check(not c.menu.visible and c.st().bucks==2390 and "bike" in c.st().owned,"host bills exactly once")
		c.open_menu(PLAN.ID)
		idx = c.menu.items.find_custom(func(it): return it.buff.get("ride","")=="ebike")
		c.menu._select(idx)
		check(not c.menu.purchase.disabled,"e-bike now available")
		c.menu._place_order()
		await wait_frames(4)
		check(not c.menu.visible and c.st().bucks==390 and "ebike" in c.st().owned,"e-bike goes to same inventory")
	for i in w.food_trucks.size():
		var pose: Transform3D = w.food_trucks[i][1]
		var at := Vector2(pose.origin.x,pose.origin.z)
		check(not w._in_river_water(at,1.5) and not w._in_pond(at),"dry pitch")
		for pt in w.tree_spots:
			if pt.distance_to(at)<3.95: check(false,"tree at service window "+str(i))
		for x: float in [-1.071,1.071]:
			for z: float in [-2.024,1.976]:
				var foot := pose*Vector3(x,0.,z)
				var q := Vector2(foot.x,foot.z)
				check(absf(foot.y-w.surface_y(q)-w.lift_at(q))<.065,"grounded wheel "+str(foot))
	var models := {}
	for i in 12:
		var id := "market_tent_%d"%i if i<8 else "food_truck_%d"%(i-8)
		var vendor := w.get_node(id)
		check(vendor.get_child_count()==1,"only the real shape blocks the approach")
		var resource: String = vendor.get_child(0).scene_file_path
		check(not models.has(resource),"distinct vendor "+resource)
		models[resource]=true
	print("LUNCH STOPS DONE %d checks failures=%d"%[checks,failures])
	host.queue_free()
	await wait_frames(5)
	quit(1 if failures else 0)
