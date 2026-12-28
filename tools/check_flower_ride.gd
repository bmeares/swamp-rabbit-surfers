extends SceneTree
## A first Free Play ride through the bouquet route, using actual trail
## clearances and the same buttons that the player sees.
var failures := 0
var checks := 0
var host: Node
var out := ""
var visits := 0

func _initialize(): run.call_deferred()
func frames(n := 5):
	for i in n: await process_frame
func expect(ok: bool, what: String):
	checks += 1
	if ok: return
	print("FLOWER RIDE FAIL ",what)
	failures += 1
func shot(id: String):
	if out=="" or DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(id+".png"))

func open_guide() -> bool:
	host.menus.open_pause()
	await frames()
	var book = host.menus.open_scrapbook()
	await frames()
	expect(book.tab=="Journal", "a new rider sees activities when opening the scrapbook")
	book.show_tab("Journal")
	await frames()
	var go = book.find_child("FlowerRide",true,false)
	expect(go != null and go.is_visible_in_tree(), "activities offers flower directions")
	if not go: return false
	go.grab_focus()
	await frames()
	visits += 1
	await shot("ride-start%d" % visits)
	go.pressed.emit()
	await frames()
	return true

func run():
	if FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--render="): out = a.trim_prefix("--render=")
	if out!="": DirAccess.make_dir_recursive_absolute(out)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://flower-guide-test.json"
	root.add_child(host)
	current_scene = host
	await frames()
	host.save.free_play = true
	host.save.new_slot = true
	host.save.calendar_month = 4
	host.save.calendar_year = 2026
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	await host.begin(false)
	await frames(12)
	var sec := get_first_node_in_group("secrets")
	var finds = sec.finds
	var guide = host.lifestyle.guide
	var rider = host.me()
	var home: Vector3 = rider.global_position
	if not await open_guide():
		quit(1)
		return
	expect(not paused and not host.menus.pause_ui, "one press gets back on the trail")
	await frames(6)
	await shot("guide")
	var dest = guide.outing.get("patch")
	var activities = sec.explore().minigames
	activities.state().selected = ""
	activities.cancel(true)
	expect(guide.outing.get("patch") == dest, "fast travel keeps flower directions without another activity")
	if not finds.guiding_flowers(): finds.start_flower_ride()
	var found := {}
	finds.set_process(false)
	for i in 5:
		var stop: Dictionary = guide.outing
		if stop.get("id","")!="trail_flowers":
			expect(false,"a destination for each of five bunches")
			break
		var id: String = stop.patch
		var pos: Vector3 = stop.position
		print("FLOWER STOP ",i," ",id," ",pos," ",stop.title)
		expect(pos.is_finite() and not found.has(id), "new destination on the trail")
		expect(stop.step==i, "progress stays in step with the basket")
		if i==0:
			expect(pos.distance_to(home)<360., "short ride from Unity Park")
			var forward: Vector2 = host.FREE_FACING - host.FREE_START
			expect(forward.dot(Vector2(pos.x-home.x,pos.z-home.z))>0., "first flowers follow the rider out of Unity Park")
			expect(guide.road._wants_trail(Vector2(pos.x,pos.z)), "route prefers the trail over parallel streets")
			expect(guide.objective_key.begins_with("outing:trail_flowers"), "pin reaches the HUD")
		found[id] = true
		rider.global_position = pos
		for j in 6: finds._process(.26)
		if not finds.taken(id): expect(false,"the pointed-to flowers are collectible")
		expect(finds.state().stems.size()==i+1, "one bunch per stop")
		if i==1:
			var next = guide.outing
			if await open_guide():
				expect(guide.outing.is_empty() and finds.state().stems.size()==2,"stopping directions keeps flowers")
			if paused:
				host.menus.close_pause()
				await frames()
			if await open_guide():
				expect(guide.outing.get("patch")==next.patch,"resumes from existing progress")
	expect(guide.outing.is_empty(), "a whole bouquet ends the route")
	expect("pressed_flowers" in sec.explore().journal().frames,"frame ready at the end")
	var friends := get_first_node_in_group("friends")
	expect(friends.bag().get("wildflowers",0)==1,"one bouquet")
	if await open_guide():
		expect(guide.outing.get("step")==0, "another ride can start")
		var unavailable: String = guide.outing.patch
		var original = finds._live.get(unavailable)
		finds._live[unavailable] = {"kind":"coins", "done":false}
		finds._follow_flowers()
		expect(not guide.outing.is_empty() and guide.outing.patch != unavailable, "a blocked verge redirects the ride")
		if original: finds._live[unavailable] = original
		else: finds._live.erase(unavailable)
		expect(host.content.guide_visit("ty_houck"),"choose a neighbor instead")
		finds._process(.5)
		expect(guide.outing.is_empty() and host.content.visiting=="ty_houck","a new destination always wins")
		host.content.guide_visit("")
		var progress: Dictionary = finds.state()
		progress.got.assign(finds.spots.map(func(spot): return spot.id))
		expect(not finds.start_flower_ride() and guide.outing.is_empty(), "no false directions once all flowers are gone")
	print("FLOWER RIDE ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
