extends SceneTree
## Real Free Play save, city, conversations and pause book, in a scratch profile.
## GODOT=/path/to/godot tools/run_check.sh check_neighbor_visits
const N = preload("res://content/neighbor_visits.gd")
var host
var content
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func frames(n := 4):
	for i in n: await process_frame

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		print("VISITS FAIL ",description)
		failures += 1

func book():
	host.menus.open_pause()
	await frames()
	var window = host.menus.open_scrapbook()
	await frames()
	window.show_tab("Neighbors")
	await frames()
	return window.current

func run():
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://visit-check.json"
	root.add_child(host)
	current_scene = host
	await frames()
	host.save.free_play = true
	host.save.new_slot = true
	host.save.done = []
	host.save.story_completed = []
	host.save.flags = []
	host.save.quests = {}
	host.save.time = {"hour":10.5, "season":"spring", "day":0}
	host.save.calendar_month = 4
	await host.begin(false)
	await frames(12)
	host.env.set_hour(10.5)
	host.env.frozen = true
	content = host.content
	content.friends.add_gift(content.friends.gifts.keys().front())
	var player = host.me()
	var city = host.get_node("World")
	var start_pos: Vector3 = player.global_position
	var start_mode: String = player.mode
	var stops = content._meeting_places
	check(host.near_travel_point(Vector3(-118.52,5.,-272.61)),"travel from the Huguenot river walk")
	check(stops.get_node("BikeValet").mesh.get_surface_count()==1,"valet checks in on one surface")
	check(stops.get_node("Belladinas").mesh.get_surface_count()==1,"pizzeria is one draw surface")
	var court=preload("res://world/court_terrace.gd").PLACES.size()*2
	var reading = preload("res://world/heritage_green.gd").BENCHES
	var counts := {"Court Square":court,"Peace Center":8,"Ella Mae Logan Park":7,
		"Café on the trail":6,"Greenville Water Splash Pad":24,"The Commons":12,
		"Unity Park":2,"Linky Stone Park":2,"ONE City Plaza":32,"Sirrine Stadium":4,"NOMA Square":20,"Rock Quarry Garden":6,
		"Passerelle Bistro":18,"Falls Cottage":10,
		"Camperdown Plaza":16,
		"Poinsett Plaza":12,
		"Hampton Station":10}  # three two-seat tables and two benches in hampton_yard.gd
	for bench in reading:
		counts[bench[2]]=counts.get(bench[2],0)+2
	for title in counts:
		var actual := 0
		for seat in stops.seats:
			if seat[2]==title: actual+=1
		check(actual==counts[title],"%s seats, expected %d, found %d"%[title,counts[title],actual])
	for seat in stops.seats:
		check(counts.has(seat[2]),"registered seat at "+seat[2])
		# Reserved plaza/park polygons also exclude roadside trees. Check
		# the riding interaction itself for seats inside those boundaries.
		var point:Vector3=seat[0]
		player.global_position=point-Vector3.UP*.58
		var match_seat:Array=content._near_plaza_seat(player)
		var valid:bool=point.is_finite() and seat in content.seats() and not match_seat.is_empty() and match_seat[0]==point
		if seat[2] in ["Falls Cottage","Passerelle Bistro","Poinsett Plaza","Camperdown Plaza"]:
			# Check the authored floors under both balconies and the
			# plazas. The terrain alone dips below some of these chairs.
			var ray:=PhysicsRayQueryParameters3D.create(point-Vector3.UP*.19,point-Vector3.UP*.9)
			ray.exclude=[player.get_rid()]
			var floor_hit:Dictionary=player.get_world_3d().direct_space_state.intersect_ray(ray)
			var supported:bool=not floor_hit.is_empty() and floor_hit.normal.y>.94 and absf(point.y-floor_hit.position.y-.55)<.08
			check(supported,seat[2]+" chair floor at "+str(point))
		elif seat[2] not in ["Peace Center","Ella Mae Logan Park","Café on the trail"]:
			valid=valid and city._poly_at(Vector2(point.x,point.z)).is_empty()
		check(valid,seat[2]+" seat is reachable at "+str(point))
	var arrival: Array = content.story_places.il_porcellino.xz
	player.global_position = host.ground(Vector2(arrival[0],arrival[1]))
	check("Il Porcellino" in content.npc_prompt(player), "the nose is in reach from the map arrival")
	check(content.use(player) and city.has_node("PoinsettPlaza/Il_Porcellino/Good_luck"), "rub the nose at the bronze")
	player.global_position = host.ground(Vector2(117.48,-425.76))
	check("Il Porcellino" not in content.npc_prompt(player), "the plinth blocks an approach from behind")
	player.global_position=start_pos
	var chair: Array = stops.seats[4]
	player.mode = "bike"
	var parked_at: Vector3 = chair[0]+Vector3(.618,-.5,.007)
	player.global_position = parked_at
	player.rotation.y = .724
	check("sit" in content.npc_prompt(player),"a discoverable sit prompt at the chair")
	check(content.use(player) and content.sitting and content.seat_name=="ONE City Plaza","take a café seat")
	check(player.parked and player.mode=="walk" and player.hold_clip=="sit","a cyclist dismounts to sit")
	check((player.global_position+Vector3.UP*.58).distance_to(chair[0])<.01,"closest chair wins")
	content.stand_up(player)
	check(not content.sitting and not player.parked and player.mode=="bike" and player.hold_clip=="","return to riding")
	check(player.global_position.distance_to(parked_at)<.01 and absf(player.rotation.y-.724)<.001,"the bike returns outside the table facing the way it arrived")
	player.global_position = start_pos
	if player.mode!=start_mode: player.mode = start_mode
	var walkers := 0
	for who in content.npcs:
		var body: Node3D = content.npcs[who]
		if body.get_meta("story",false) or body.get_meta("sit",false): continue
		walkers += 1
		var where := Vector2(body.position.x,body.position.z)
		check(city._poly_at(where).is_empty(),who+" starts outside mapped buildings at "+str(where))
	# The library schedule used to put Rosa 10.8 m up, on a roof.
	var inside := Vector2(-86.15,-1276.77)
	check(not city._poly_at(inside).is_empty(),"library fixture inside the mapped building")
	var sidewalk: Vector3 = content._dry_spot_cached(inside)
	check(walkers>0 and sidewalk.is_finite() and city._poly_at(Vector2(sidewalk.x,sidewalk.z)).is_empty(),"residents can reach the library from the sidewalk")
	var before: Array = [host.save.done.duplicate(),host.save.story_completed.duplicate(),host.save.quests.duplicate(true)]
	var album = await book()
	var start: Vector3 = player.global_position
	check(album.grid.get_child_count()==content.data.npcs.npcs.size(),"one card for everybody in town")
	for id in N.STOPS:
		var tile = album.grid.get_node(id)
		check((tile.image!=null)==tile.met and not tile.active and tile.accessibility_name.contains(content.npc(id).name),id+" portrait and accessible action")
	var first: String = N.STOPS.keys().front()
	album.grid.get_node(first).pressed.emit()
	await frames(5)
	check(not paused and content.visiting==first,"a portrait closes both panels and starts directions")
	check(player.global_position.distance_to(start)<3.,"directions never teleport the rider")
	check(not content.guide_visit("unknown") and content.visiting==first,"bad target leaves the current ride in place")
	var guide = host.lifestyle.guide
	guide._process(.35)
	check(guide.visiting() and guide.objective_key=="visit:"+first,"HUD directs the rider to the selected person")
	album = await book()
	check(album.grid.get_node(first).active,"opening the album again shows the current pin")
	album.grid.get_node(first).pressed.emit()
	await frames()
	check(not paused and content.visiting=="" and not guide.visiting(),"same portrait cancels directions")

	var id := first
	var visited := []
	while not visited.has(id) and visited.size()<N.STOPS.size():
		visited.append(id)
		check(is_instance_valid(content.npcs.get(id)),id+" is present before any story unlock")
		if not is_instance_valid(content.npcs.get(id)): break
		if visited.size()==1:
			check(content.guide_visit(id),"can begin without an active mission")
		check(content.visiting==id and content.npcs[id].is_visible_in_tree(),id+" is the next visible neighbor")
		player.global_position = content.npcs[id].global_position + Vector3(.15,0,.15)
		if id=="calin_owens":
			player.global_position = content.npcs["ty_houck"].global_position.lerp(content.npcs[id].global_position,.42)
		check(content.nearby_speaker(player)==id,id+" can be selected even at the shared trail board")
		var neighbor: Vector3 = content.npcs[id].global_position
		var stand: Vector3 = content.conversation_spot(content.npcs[id],player)
		check(stand.is_finite() and absf(stand.y-neighbor.y)<1.2,id+" conversation stand stays on the speaker's level")
		content.open_talk(id,true)
		await frames(2)
		if id=="mary_mcgowan":
			var street: Vector3 = host.ground(Vector2(stand.x,stand.z))
			check(street.y-player.global_position.y>3.0,"greeting Mary keeps the rider under South Main Street")
		check(content.visiting=="" and N.met(content.st(),id),id+" registers one visit and clears the pin")
		check(content.talk.visible and content.talk.get_child(0).text==N.STOPS[id].hello,id+" has a personal greeting")
		check(content.talk.get_child(1).text==N.STOPS[id].ask,id+" has a question")
		var actions: Array = content.talk.get_children().filter(func(child): return child is Button).map(func(b): return b.text)
		check(actions.has("Give a gift"),id+" keeps the gift action alongside ride directions")
		if content.photo_requests and not content.photo_requests.choices(id).is_empty():
			check(actions.has(content.photo_requests.choices(id).front()[0]),id+" keeps photo requests")
		content.choose(0)
		await frames(2)
		check(content.talk.get_child(0).text==N.STOPS[id].tip and content.visiting=="",id+" tip is optional")
		content.choose(1)
		await frames(2)
		check(content.talk.visible and content.visiting=="",id+" can back out of directions")
		content.choose(0)
		var next := N.next(id)
		check(content.talk.get_child(1).text=="Visit "+content.npc(next).name,id+" recommends the correct person")
		content.choose(0)
		await frames(2)
		check(not content.talk.visible and content.visiting==next,id+" starts a new ride")
		check(not N.stamp(content.st(),id) and content.st().flags.count("met_"+id)==1,id+" repeat visit stays unique")
		id = next
	check(id==first and visited.size()==10,"a complete ten-person circuit returns to Unity Park")
	check(before==[host.save.done,host.save.story_completed,host.save.quests],"visits neither accept nor finish missions")
	content.guide_visit("")
	album = await book()
	for who in N.STOPS:
		check(album.grid.get_node(who).met,who+" appears as met after reopening")
	album.grid.get_node(first).pressed.emit()
	await frames()
	content.guide_visit("")
	var friends = content.friends
	for who in ["ty_houck","calin_owens"]:
		var present := "autumn_leaf" if who=="ty_houck" else "coffee_beans"
		friends.add_gift(present,2)
		var gift: Dictionary = friends.give(who,present)
		check(gift.ok and gift.tier=="love",who+" reacts to a favorite gift")
		check(not friends.give(who,present).ok,who+" only accepts one gift per day")
		friends.add(who,2000)
		for token in [friends.keepsake_id(who),friends.special_id(who)]:
			check(token in host.save.friend_items and friends.gift_info(token).npc==who,who+" has a home keepsake")
	check(not N.stamp(host.save,"missing"),"unknown people are never added to the book")
	check(N.met({"friends":{first:{"talk_day":0}}},first),"pre-album friendships count even on day zero")
	host.save.free_play = false
	check(not content.guide_visit(first),"Story keeps its mission guidance")
	host.save.free_play = true
	await check_plaza(player, stops)
	root.remove_child(host)
	host.queue_free()
	await frames()
	print("VISITS DONE checks=%d failures=%d" % [checks,failures])
	quit(1 if failures else 0)

# A pin can be in open ground yet behind a bench back, or on the other
# side of a new planter. Load the physical district before testing clearance.
func check_plaza(player: CharacterBody3D, stops: Node):
	const ONE = preload("res://world/one_city_plaza.gd")
	player.select_vehicle("walk")
	await host.teleport(host.ground(ONE.point(21.,12.8)),true)
	await frames(16)
	var space := player.get_world_3d().direct_space_state
	var body := CapsuleShape3D.new()
	body.radius = .35
	body.height = 1.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.exclude = [player.get_rid()]
	query.collision_mask = player.collision_mask
	for seat in stops.seats:
		if seat[2] != ONE.TITLE: continue
		var p := Vector2(seat[0].x,seat[0].z)
		# Approach benches from the front. The high backs are solid.
		for bench: Vector2 in ONE.BENCHES:
			if p.distance_to(ONE.point(bench.x,bench.y)) < 1.: p += ONE.SOUTH*.52
		query.transform = Transform3D(Basis.IDENTITY,host.ground(p)+Vector3.UP*.98)
		check(space.intersect_shape(query,1).is_empty(),"clear seat approach at "+str(p))
	# Walk from the Laurens end between the rill and the masts, then
	# out through the bollards onto the sidewalk on Main.
	var route := [Vector2(-15,13.5), Vector2(37,13.5), Vector2(44,13.25),
		Vector2(50.2,12.92), Vector2(55.5,12.12), Vector2(69,12.15)]
	for i in range(1,route.size()):
		var a: Vector2 = route[i-1]
		var b: Vector2 = route[i]
		var steps := ceili(a.distance_to(b)*4)
		for j in range(steps+1):
			var uv := a.lerp(b,float(j)/steps)
			var p := ONE.point(uv.x,uv.y)
			query.transform = Transform3D(Basis.IDENTITY,host.ground(p)+Vector3.UP*.98)
			if not space.intersect_shape(query,1).is_empty():
				check(false,"blocked crossing at "+str(p))
				return
	check(true,"North Laurens to Main is open")
