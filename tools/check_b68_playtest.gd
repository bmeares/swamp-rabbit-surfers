extends SceneTree
var host: Node
var failures := 0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	print("B68_PLAYTEST ", "PASS " if ok else "FAIL ",label)
	if not ok: failures+=1
func run():
	load("res://world/env.gd").save_quality("Low")
	host=load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	host.save={"new_slot":true,"owned":[],"free_play":false}
	await host.begin(false)
	var p: Node3D=host.me()
	var cs: Node=host.cutscenes
	if p.cam==null:
		p.cam=Camera3D.new()
		host.add_child(p.cam)
		p.cam.make_current()
	p._ensure_passive_camera()
	cs._stage_opening(p)
	print("B68_STAGE player=",p.global_position)
	check(cs._opening_clear(p.global_position,p),"opening player stands clear of buildings, roads and solid props")
	cs.playing="opening"
	cs._cast(cs.scenes.opening.lines,cs.scenes.opening.actors,cs.opening_quest())
	for id in cs.actors:
		var actor: Node3D=cs.actors[id]
		print("B68_STAGE ",id,"=",actor.global_position)
		check(cs._opening_clear(actor.global_position,p),id+" stands on clear Main Street sidewalk")
		check(actor.global_position.distance_to(p.global_position)>2,"speaker stands clear of player")
	cs._close()
	cs.playing=""
	var env=host.env
	var day_seconds:=0.0
	for seconds in env.BAND_S.values(): day_seconds+=seconds
	check(is_equal_approx(day_seconds,5130),"clock takes 85.5 real minutes per day")
	var origin: Vector3=p.global_position
	host.content.start_quest("q_mike_pizza")
	cs.mark("meet:q_mike_pizza")  # Mike has said hello at his oven (content/first_ride.gd): the next step into the beacon is the pickup
	var audio=root.get_node("Audio")
	audio.played.clear()
	p.global_position=host.content.place("story:mikes_pizza")
	host.content._quest_tick(p,.01)
	check(audio.played.count("quest_complete")==1,"pizza pickup beacon plays the victory jingle")
	host.content._quest_tick(p,.01)
	check(audio.played.count("quest_complete")==1,"remaining inside a beacon does not repeat its jingle")
	host.content.st().quests.clear()
	p.global_position=origin
	var feel=load("res://player/feel_prefs.gd")
	feel.set_first_person(true)
	p._follow_cam(.033)
	host.lifestyle.actions.start(host.lifestyle.actions.ITEMS[6])
	for i in 6: await process_frame
	check(host.lifestyle.actions.active=="Drink a coffee" and p.cam.global_position.distance_to(p.global_position)>2,"coffee camera stays outside the animated body")
	check(not p.visual.get_meta("first_person_active",false),"activity camera restores complete rider")
	host.lifestyle.actions.stop()
	for i in 6: await process_frame
	check(feel.first_person() and p.visual.get_meta("first_person_active",false),"ending activity restores the selected first-person view")
	feel.set_first_person(false)
	check(InputMap.has_action("toggle_view") and InputMap.action_get_events("toggle_view").any(func(e):return e is InputEventJoypadButton and e.button_index==JOY_BUTTON_DPAD_LEFT),"gameplay perspective has a controller button")
	quit(1 if failures else 0)
