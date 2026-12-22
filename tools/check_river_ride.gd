extends SceneTree
## Real controls and swept collisions, no player movement from the harness
## between the Bike Valet and The Commons. Run with --fixed-fps 60.
var RIDE: Script
var host: Node
var rider: CharacterBody3D
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		print("REEDY FAIL ",description)

func frames(count: int):
	for i in count: await physics_frame

func choose(copy: String) -> bool:
	for child in host.content.talk.get_children():
		if child is Button and child.text==copy:
			child.pressed.emit()
			return true
	return false

func choose_mary() -> String:
	host.menus.open_pause()
	await frames(3)
	var book = host.menus.open_scrapbook()
	await frames(4)
	book.show_tab("Neighbors")
	await frames(3)
	var tile = book.current.grid.get_node(RIDE.WHO)
	var where: String = tile.place
	tile.pressed.emit()
	await frames(6)
	return where

func run():
	RIDE = load("res://interact/river_ride.gd")
	seed(4027)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://ride-check.json"
	root.add_child(host)
	current_scene = host
	await frames(4)
	host.save.free_play = true
	host.save.new_slot = true
	host.save.done = []
	host.save.story_completed = []
	host.save.quests = {}
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	host.save.calendar_month = 4
	await host.begin(false)
	await frames(12)
	host.env.set_hour(10.5)
	host.env.frozen = true
	rider = host.me()
	var ex = root.get_node("Interact").explore
	var tour = ex.minigames
	var id: String = RIDE.ID
	var start: Vector3 = host.ground(Vector2(-38.,-26.),true)+Vector3.UP*.07
	check(not tour.start_ride(),"must be at the Bike Valet")
	await host.teleport(start,true)
	await frames(48)
	check(tour.select(id) and tour.is_guided(id),"Journal selects an outing")
	check(tour.route_stop(id).position.distance_to(host.content.npcs[RIDE.WHO].position)<.1,"meet the resident")
	check(host.content.nearby_speaker(rider)==RIDE.WHO,"trail level under South Main")
	host.content.open_talk(RIDE.WHO)
	await frames(5)
	check(choose("Ride to Unity Park"),"invitation in Free Play")
	await frames(3)
	check(choose("Maybe later"),"decline without losing the greeting")
	check(choose("Ride to Unity Park") and choose("I’ll steer myself"),"unassisted option")
	await frames(3)
	if not is_instance_valid(tour.outing):
		check(false,"could depart")
		finish()
		return
	check(not tour.outing.follow and tour.outing.pedal(.7,.16,.03).is_equal_approx(Vector2(.7,.16)),"leave manual controls intact")
	check(not host.content.npcs[RIDE.WHO].visible and host.content.nearby_speaker(rider)!=RIDE.WHO,"no duplicate resident")
	tour.cancel()
	await frames(5)
	check(host.content.npcs[RIDE.WHO].visible and rider.river_ride==null,"cancel restores resident")
	check(tour.start_ride(),"restart with assistance")
	var ride = tour.outing
	if not is_instance_valid(ride):
		finish()
		return
	var course = ride.course
	check(course.length>1378. and course.length<1397. and course.stations.size()==5,"surveyed route and stops")
	check(tour.route_stop(id).trail.size()>10,"actual trail geometry")
	check(not tour.start_ride(),"no duplicate leader")
	tour.toggle_pin(id)
	check(not tour.is_guided(id) and ride.visible,"keeping company without navigation")
	check(not host.content.guide_visit(RIDE.WHO),"no empty pin at the valet while Mary rides")
	var label := await choose_mary()
	check(label=="Riding with you" and not paused,"album shows companion")
	check(tour.is_guided(id) and host.content.visiting=="","return to the river route from Mary's portrait")
	await frames(55)
	check(ride.speed<.1 and ride.guide.planted>.95,"a foot on the ground when waiting")
	check(ride.pedal(.52,.25,.05).is_equal_approx(Vector2(.52,.25)),"steering overrides assistance")
	await frames(45)
	check(ride._manual==0.,"assistance resumes only after the stick settles")
	var progress := 0.
	var high_water := 0.
	var stopped := 0
	var stationary := 0
	var off := 0.
	var moving_time := 0.
	var measured := 0
	for tick in 16000:
		await physics_frame
		if not is_instance_valid(ride) or ride.done: break
		var at := Vector2(rider.position.x,rider.position.z)
		progress = course.curve.get_closest_offset(at)
		off = maxf(off,at.distance_to(course.at(progress)))
		if progress>586. and stopped<900:  # a bike takes about ten seconds to come to rest since the December round
			Input.action_release("move_forward")
			stopped += 1
			if stopped==895:
				check(ride.stopped>1. and ride.speed<.1 and ride.guide.planted>.95,"leader waits on the greenway")
				check(absf(ride.s-progress)<9.,"no flying ahead")
				check(not ride.done and ride.stage==2,"resting has no penalty")
			continue
		if tick%900==0:
			print("REEDY at ",snappedf(progress,.1)," m, guide ",snappedf(ride.s,.1)," m, leg ",ride.stage+1)
		if progress>high_water+.5:
			high_water = progress
			stationary = 0
		else:
			stationary += 1
		if stationary>500:
			check(false,"route blocked near %0.1f m at %s"%[progress,rider.position])
			break
		if tick%15==0 and ride.speed>1.:
			measured += 1
			if ride.s>=progress+2.: moving_time += 1.
		Input.action_press("move_forward",1.)
	Input.action_release("move_forward")
	await frames(63)
	print("REEDY travelled ",progress," max lateral distance ",off)
	check(measured>150 and moving_time/measured>.97,"guide leads consistently")
	check(off<2.65,"remains on the four-metre path, with room to pass")
	check(is_instance_valid(ride) and ride.done and tour.state().completed.has(id),"finish at Unity Park")
	check(tour.state().progress.get(id,{}).size()==5 and not tour.is_guided(id),"five stamps and no stray route")
	check(stopped==900,"took a break")
	check(ex.journal().frames.count(ex.spots.RIVER_FRAME.id)==1,"unlocked the two-bike print")
	if is_instance_valid(ride) and ride.done:
		var arrival := await choose_mary()
		check(arrival=="At The Commons" and not paused and ex.photo.active,"open the postcard camera from Mary's portrait")
		await process_frame
		check(ex.photo._companion==ride.guide and ex.photo.frame().id==ex.spots.RIVER_FRAME.id,"frame both bikes")
		var photo: Dictionary = await ex.photo.save_postcard()
		check(photo.get("ride","")==id and RIDE.WHO in photo.subjects,"postcard records the trip")
		ex.photo.exit(true)
		check(not ex.photo.active and ex.photo._companion==null,"photo closes cleanly")
		check(tour.select(id) and tour.is_guided(id),"completed ride can be repeated")
		await frames(4)
		check(host.content.npcs[RIDE.WHO].visible and tour.route_stop(id).label.contains("Valet"),"Mary returns to the trailhead")
		await host.teleport(start,true)
		await frames(45)
		check(tour.start_ride(),"replay starts")
		check(tour.route_stop(id).step==0 and tour.state().completed.has(id),"replaying keeps all stamps")
		tour.cancel(true)
		await frames(3)
		check(tour.state().selected==id and tour.is_guided(id) and tour.outing==null,"travel leaves a pin for the reunion")
		tour.cancel()
	check(host.save.story_completed.is_empty() and host.save.quests.is_empty(),"story unchanged")
	finish()

func finish():
	Input.action_release("move_forward")
	print("REEDY DONE checks=",checks," failures=",failures)
	host.queue_free()
	await frames(7)
	quit(1 if failures else 0)
