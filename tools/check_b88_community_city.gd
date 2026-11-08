extends SceneTree
# Real asynchronous Story, native terrain, real two-player crew and conversation
# buttons. Optional --render captures the same test on an allocated GPU display.
var host: Node
var content: Node
var ride: Node
var world: Node
var one: Node3D
var two: Node3D
var checks := 0
var failures := 0
var render := false
var output := "user://community-city"
var report := {"checks":[], "ground":[], "captures":[], "layout":[]}
func _initialize():
	var overlay := OS.get_environment("SRS_STORY_OVERLAY")
	if overlay != "" and not ProjectSettings.load_resource_pack(overlay, true): quit(2); return
	call_deferred("run")
func check(ok: bool, label: String, detail: Variant = ""):
	checks += 1; failures += int(not ok)
	print("B88_RIDE_CITY ", "PASS " if ok else "FAIL ", label, " " + str(detail) if not ok else "")
	report.checks.append({"ok":ok, "label":label, "detail":detail})
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds: float) -> bool:
	var stop := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < stop: await process_frame
	return test.call()
func ticks(n: int):
	for i in n: ride.tick(.1)
func stream(at: Vector3):
	one.position = at + Vector3.UP * .1
	world.terrain.stream(Vector2(at.x, at.z)); world.stream_focus = Vector2(at.x, at.z)
	world.stream([Vector2(at.x, at.z)]); world.update_colliders([at])
	await until(func(): return world.ring_progress(Vector2(at.x, at.z), 35, false) >= .999, 15)
	for i in 5: await physics_frame
	content._settle_npcs()
func quiet_fixture_toast():
	# Foraging during the fixture's boot queued an unrelated Found card in
	# Progression. Clear only that category; keep mission and reward UI visible.
	var progression: Node = host.lifestyle.progression
	progression._toasts = progression._toasts.filter(func(row): return not str(row[0]).begins_with("Found"))
	if is_instance_valid(progression._toast):
		var labels: Array = progression._toast.find_children("*", "Label", true, false)
		if labels.any(func(label): return label.text.begins_with("FOUND")):
			progression._toast.queue_free(); progression._toast = null
	# The sparse post-Mike fixture also schedules his already-earned home key
	# and pizza plaque. Quiet those boot-only queues, never the ride's HUD.
	for home in get_nodes_in_group("home"): home._toasts.clear()
	var interaction := root.get_node_or_null("/root/Interact")
	var exploration: Node = interaction.get("explore") if interaction else null
	if exploration:
		if exploration._toast_tw: exploration._toast_tw.kill(); exploration._toast_tw = null
		exploration._toast_modal_held = false
		if is_instance_valid(exploration.toast): exploration.toast.hide()
func settle_riders():
	# Exercise the real floor and animation paths after fixture travel. Frozen
	# bodies otherwise retain an old interpolated pose, making stills float.
	if Vector2(one.position.x - two.position.x,one.position.z - two.position.z).length() < 1.5:
		var beside: Vector3 = one.position + ride.TRAIL_ALONG * 3.0
		two.position = host.ground(Vector2(beside.x,beside.z))
	for i in 6:
		for rider in [one,two]:
			rider.velocity = Vector3.DOWN * 3.0; rider.move_and_slide()
		await physics_frame
	for rider in [one,two]:
		rider.velocity = Vector3.ZERO; rider.reset_physics_interpolation(); rider._animate(.1)
		if rider.rider_anim: rider.rider_anim.advance(.3)
		rider._post_visual(.1)
func capture(label: String, focus: Vector3, offset := Vector3(10, 7, 14)):
	if not render: return
	host.coop.set_shared(true); await frames(3)
	host.coop.set_process(false); host.coop.set_physics_process(false)
	await settle_riders()
	var cam := Camera3D.new(); host.add_child(cam)
	cam.fov = 57; cam.position = focus + offset; cam.look_at(focus + Vector3.UP * 1.25); cam.make_current()
	quiet_fixture_toast()
	await frames(8); await RenderingServer.frame_post_draw
	var path := output.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "native capture " + label)
	report.captures.append(path); cam.free()
func player_capture():
	if not render: return
	one.position = content.place("story:ride_meetup"); one.rotation.y = ride.SITE_YAW
	two.position = one.position + ride.TRAIL_ALONG * 4.0; two.rotation.y = one.rotation.y
	await settle_riders()
	one.cam_yaw = 0; one.cam_pitch = deg_to_rad(one.CAM_PITCH0); one._cam_fresh = true
	for i in 45: one._follow_cam(1.0 / 60.0)
	one.cam.make_current(); quiet_fixture_toast(); await frames(8); await RenderingServer.frame_post_draw
	var path := output.path_join("community-meetup-player-camera.png")
	check(root.get_texture().get_image().save_png(path) == OK, "ordinary player camera sees the completed meet-up")
	report.captures.append(path)
func display_proof():
	# Conservative full model bounds: no decorative bench/bike can visually
	# occupy the three-meter through corridor just because it has no collision.
	for node: Node3D in ride._world.get_children():
		var meshes: Array = node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D: meshes.append(node)
		var box := AABB(); var fresh := true
		for mesh: MeshInstance3D in meshes:
			if not mesh.mesh: continue
			var bounds: AABB = mesh.global_transform * mesh.mesh.get_aabb()
			box = bounds if fresh else box.merge(bounds); fresh = false
		if fresh: continue
		var footprint := PackedVector2Array([Vector2(box.position.x,box.position.z), Vector2(box.end.x,box.position.z), Vector2(box.end.x,box.end.z), Vector2(box.position.x,box.end.z)])
		var blocked: bool = world.trail_corridor_hit(footprint, 1.5)
		var tree_clear := INF; var nearest := Vector2.INF
		for i in world.trees_near(Vector2(node.position.x,node.position.z),12.0):
			var tree: Vector2 = world.tree_spots[i]
			var gap := 0.0 if Geometry2D.is_point_in_polygon(tree,footprint) else INF
			for edge in 4: gap = minf(gap,tree.distance_to(Geometry2D.get_closest_point_to_segment(tree,footprint[edge],footprint[(edge + 1) % 4])))
			if gap < tree_clear: tree_clear = gap; nearest = tree
		var expected: Vector3 = host.ground(Vector2(node.position.x,node.position.z))
		var floor_query := PhysicsRayQueryParameters3D.create(expected + Vector3.UP * 2,expected - Vector3.UP * 2,1,[one.get_rid(),two.get_rid()])
		var floor_hit: Dictionary = host.get_world_3d().direct_space_state.intersect_ray(floor_query)
		var grounded: bool = not floor_hit.is_empty() and absf(node.position.y - floor_hit.position.y) < .25 and floor_hit.normal.y > .6
		var capsule := CapsuleShape3D.new(); capsule.radius = .4; capsule.height = 1.8
		var shape := PhysicsShapeQueryParameters3D.new(); shape.shape = capsule; shape.exclude = [one.get_rid(),two.get_rid()]
		shape.collision_mask = 1; shape.transform = Transform3D(Basis.IDENTITY, expected + Vector3.UP * 1.0)
		var collisions: Array = host.get_world_3d().direct_space_state.intersect_shape(shape, 4)
		var detail := {"node":str(node.name),"at":node.position,"trail_overlap":blocked,"tree_clear":tree_clear,"tree":nearest,"bounds":box,"floor":floor_hit.get("position",Vector3.INF),"grounded":grounded,"blockers":collisions.map(func(h):return str(h.collider.get_path()))}
		report.layout.append(detail)
		check(not blocked and tree_clear > .8 and grounded and collisions.is_empty(), "display has grounded clear space beside trail: " + str(node.name), detail)
func ground_proof(at: Vector3, label: String):
	await stream(at)
	var target: Vector3 = host.ground(Vector2(at.x, at.z))
	var query := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 2, target - Vector3.UP * 2, 1, [one.get_rid(),two.get_rid()])
	var hit: Dictionary = host.get_world_3d().direct_space_state.intersect_ray(query)
	var capsule := CapsuleShape3D.new(); capsule.radius = .4; capsule.height = 1.8
	var shape := PhysicsShapeQueryParameters3D.new(); shape.shape = capsule; shape.exclude = [one.get_rid(),two.get_rid()]
	shape.collision_mask = 1; shape.transform = Transform3D(Basis.IDENTITY, target + Vector3.UP * 1.0)
	var collisions: Array = host.get_world_3d().direct_space_state.intersect_shape(shape, 4)
	var detail := {"place":label,"target":target,"hit":hit.get("position",Vector3.INF),"blocking":collisions.map(func(h): return str(h.collider.get_path()))}
	report.ground.append(detail)
	check(not hit.is_empty() and absf(hit.position.y - target.y) < .3 and collisions.is_empty(), "clear grounded rider access: " + label, detail)
func travel(rider: Node3D, target: Vector3):
	for i in 600:
		if rider.position.distance_to(target) < .15: break
		rider.position = rider.position.move_toward(target, 1.5)
		ride.tick(.1)
	ticks(12)
func run():
	var profile := ProjectSettings.globalize_path("user://")
	if not (profile.begins_with("/tmp/") or "/build/" in profile): printerr("isolated XDG_DATA_HOME required"); quit(2); return
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): output = arg.trim_prefix("--out=")
	render = "--render" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	DirAccess.make_dir_recursive_absolute(output)
	load("res://world/env.gd").save_quality("Ultra")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://community_fixture.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = ["q_mike_pizza"]; host.save.story_completed = ["q_mike_pizza"]; host.save.owned = ["bike"]
	host.save.difficulty = 0; host.save.bucks = 400
	await host.begin(false)
	check(await until(func(): return host.world_ready and host.me() != null and host.content != null, 120), "actual asynchronous Story boot")
	if host.me() == null: quit(1); return
	if host.menus.title_ui: host.menus.hide_title()
	host.set_process(false); host.set_physics_process(false); root.disable_3d = false
	host.env.set_hour(16.0); host.env.frozen = true; host.lifestyle.director.set_process(false)
	world = host.get_node("World"); world.set_process(false); world.set_physics_process(false)
	content = host.content; content.zones_enabled = false; content.set_process(false); content.set_physics_process(false)
	content.show_banner("", "")
	one = host.me(); one.set_physics_process(false)
	ride = content.community_ride; ride.set_physics_process(false); ride._neighbors.set_physics_process(false)
	var story: Node = host.get_node("StoryCoop"); story.set_physics_process(false)
	var events := root.get_node_or_null("Events")
	if events: events.active = []; events.set_process(false)
	if render: DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); root.size = Vector2i(1280,800)
	var member: Dictionary = host.coop.join(91,0); await frames(4)
	two = member.rider; two.set_physics_process(false)
	check(content.next_mission().id == "q_community_ride" and content.next_chapter().id == "q_steve_concert", "opening guidance is visible and the legacy next chapter stays available")
	host.save.done.append("q_steve_concert")
	check(content.next_mission().id != "q_community_ride", "older progressed saves keep their next chapter")
	host.save.done.erase("q_steve_concert")
	await stream(content.place("story:ty_trail_hub"))
	one.position = content.conversation_spot(content.npcs.ty_houck,one); one.mode = "walk"
	content.open_talk("ty_houck"); await frames(4)
	var buttons: Array = content.talk.get_children().filter(func(n): return n is Button)
	var accept: Array = buttons.filter(func(n): return n.text == "Accept: A Ride for Everyone")
	check(content.talk.visible and not accept.is_empty() and not content.st().quests.has(ride.QUEST), "Ty explicitly offers the new adventure with no autoaccept")
	if not accept.is_empty(): accept[0].pressed.emit()
	check(content.st().quests.has(ride.QUEST), "actual conversation button starts the opening")
	check(host.lifestyle.director.queue.is_empty(), "accepting returns directly to play without a second speech")
	for key in ride.SCOUTS + ["story:ride_supply","story:ride_meetup"] + ride.ROUTE:
		await ground_proof(content.place(key),key)
	for i in 2: await ground_proof(ride.supply_at(i),"banner stand " + str(i + 1))
	await ground_proof(ride.preparation_at(), "welcome table preparation")
	await ground_proof(ride.lawn_at(0,7.7), "meeting lawn")
	one.position = content.place(ride.SCOUTS[0]); two.position = content.place(ride.SCOUTS[1]); one.mode = "bike"; two.mode = "bike"; ticks(20)
	check(ride.phase() == 1, "actual local crew checks both connections")
	await stream(content.place("story:calin_trail_hub"))
	one.position = content.conversation_spot(content.npcs.calin_owens,one); one.mode = "walk"
	content.open_talk("calin_owens"); await frames(3)
	var choices: Array = content.talk.get_children().filter(func(n): return n is Button and n.text == "Let's prepare the meet-up")
	check(not choices.is_empty() and ride.phase() == 1, "Calin gives an actionable city-connection conversation")
	if not choices.is_empty(): choices[0].pressed.emit()
	check(ride.phase() == 2, "Calin's actual choice starts shared physical delivery")
	await stream(ride.supply_at(0))
	one.position = ride.supply_at(0) - ride.LAWN_SIDE * 1.4; two.position = ride.supply_at(1) - ride.LAWN_SIDE * 1.4
	one.rotation.y = ride.SITE_YAW - PI / 2; two.rotation.y = one.rotation.y
	one.mode = "bike"; two.mode = "walk"; ticks(20)
	ride._sync_models(ride.snapshot()); await frames(2)
	check(ride._models.has("roll0") and ride._models.has("roll1") and ride._carriers.size() == 2, "both real player rigs carry distinct visible banner models")
	await capture("two-banner-carriers",(ride.supply_at(0) + ride.supply_at(1)) * .5, -ride.TRAIL_ALONG * 4.0 + ride.LAWN_SIDE * 6.0 + Vector3.UP * 2.7)
	travel(two,content.place("story:ride_meetup")); travel(one,content.place("story:ride_meetup"))
	check(ride.phase() == 2 and ride.snapshot().delivered == [true,true], "physical deliveries remain saved while the welcome area awaits preparation")
	await stream(content.place("story:ride_meetup")); ride._sync_models(ride.snapshot()); await frames(3)
	check(ride._models.raised0.visible and ride._models.raised1.visible and not ride._models.map.visible, "native city shows raised banner sides before welcome preparation")
	await capture("welcome-awaits-preparation",ride.lawn_at(0,5.5), -ride.LAWN_SIDE * 11.0 + Vector3.UP * 3.5)
	travel(two,ride.preparation_at()); ticks(20)
	check(ride.phase() == 3, "preparing the welcome board opens the first park loop")
	await stream(content.place("story:ride_meetup")); ride._sync_models(ride.snapshot()); ride._neighbors._decide(); await frames(4)
	check(ride._neighbors.people.size() == 3, "three animated neighbors join the real route")
	await capture("crew-ready",ride.lawn_at(0,4.0), -ride.LAWN_SIDE * 10.0 + Vector3.UP * 3.2)
	for target in ride.ROUTE: travel(two,content.place(target))
	check(content.quest_completed(ride.QUEST) and not content.st().quests.has(ride.QUEST), "real Content completion records the community ride")
	if is_instance_valid(content.mission_complete): content.mission_complete.queue.clear(); content.mission_complete.dismiss()
	host.lifestyle.director.queue.clear(); ride._neighbors._decide()
	ride._sync_models(ride.snapshot()); await frames(6)
	check(is_instance_valid(ride._models.get("welcome")) and ride._models.welcome.visible, "completed world retains the decorated welcome banner")
	check(ride._world.find_children("*","CollisionObject3D",true,false).is_empty(), "event furniture adds no path-blocking collision")
	display_proof()
	await capture("community-meetup-complete",ride.lawn_at(0,7.0), -ride.LAWN_SIDE * 13.0 + Vector3.UP * 3.8)
	await capture("community-meetup-back",ride.lawn_at(0,10.4), ride.TRAIL_ALONG * 5.0 + ride.LAWN_SIDE * 7.0 + Vector3.UP * 2.5)
	await player_capture()
	report.count = checks; report.failures = failures; report.rendered = render
	FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
	print("B88_COMMUNITY_CITY_RESULT checks=",checks," failures=",failures," out=",output)
	host.free(); await frames(3); quit(int(failures > 0))
