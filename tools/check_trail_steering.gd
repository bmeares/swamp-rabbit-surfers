extends SceneTree
## Drive from a fresh Free Play save using just the stick, then exercise the
## opt-in Unity Park time trial. Run with tools/run_check.sh --fps check_trail_steering.
var host: Node
var rider: CharacterBody3D
var checks := 0
var failures := 0
var out := ""

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		print("TRAIL FAIL ",description)
		failures += 1

func shot(tag: String):
	if out.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out+"/"+tag+".png")

func frames(count: int):
	for i in count: await physics_frame

func push(value: float):
	var key := InputEventJoypadMotion.new()
	key.axis = JOY_AXIS_LEFT_Y
	key.axis_value = -value
	key.device = 0
	Input.parse_input_event(key)

func use():
	await process_frame
	for pressed in [true,false]:
		var key := InputEventJoypadButton.new()
		key.device = 0
		key.button_index = JOY_BUTTON_X
		key.pressed = pressed
		Input.parse_input_event(key)
		await process_frame
		await process_frame
	await frames(10)

func place(q: Vector2, facing: Vector2, fast_travel := false):
	var pos: Vector3 = host.ground(q,true)+Vector3.UP*.08
	if fast_travel: await host.teleport(pos,true)
	else: rider.global_position = pos
	rider.rotation.y = atan2(-facing.x,-facing.y)
	rider.speed = 0.
	rider.velocity = Vector3.ZERO
	rider.cam_yaw = 0.
	rider._cam_fresh = true
	await frames(42)

func run():
	if FileAccess.file_exists("user://slots.json"):
		print("Run with isolated XDG_DATA_HOME")
		quit(2)
		return
	var settings = load("res://player/feel_prefs.gd")
	var event = load("res://interact/unity_trial.gd")
	seed(5043)
	if out.is_empty(): load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://bend-check.json"
	root.add_child(host)
	current_scene = host
	await frames(9)
	host.save.new_slot = true
	host.save.free_play = true
	host.save.calendar_month = 4
	host.save.time = {"hour":10.167,"season":"spring","day":0}
	await host.begin(false)
	if not out.is_empty():
		root.mode = Window.MODE_WINDOWED
		root.size = Vector2i(1280,800)
	await frames(36)
	rider = host.me()
	var guide = rider._trail_steering
	var park = host.park_trial
	check(host._optional_trial(),"Free Play opts in at the sign")
	check(park.points.size()>=52 and park.split>8 and park.points[-1].distance_to(event.LAST)<3.5,"through trail and Commons spur")
	check(park.get_child_count()==3 and park.route.is_empty(),"park has three signs and no racing line")
	print("TRAIL points ",park.points.size()," split ",park.split," start ",rider.global_position," cp ",host.checkpoints)
	check(settings.trail_steering(),"default assist")
	check(guide._through.has(Vector2(173.1,328.)),"through trail retained after loading")
	var world = host.get_node("World")
	var j := Vector2(173.1,328.)
	var a := Vector2(174.,323.7)
	var b := Vector2(175.3,330.1)
	check(guide._next(world,j,a.direction_to(j))==b and guide._next(world,j,b.direction_to(j))==a,"both approaches at the fork")
	var stop := INF
	var lost := 0
	var meters := 0.
	var off := 0.
	var last := rider.global_position
	push(1.)
	for tick in 2000:
		await physics_frame
		var here := rider.global_position
		var pos := Vector2(here.x,here.z)
		meters += last.distance_to(here)
		last = here
		stop = minf(stop,pos.distance_to(event.START))
		if tick>30 and not guide._tracking and rider.is_on_floor(): lost += 1
		var gap := INF
		for seg in world._trail_segs.get(world._cell(pos),[]):
			gap = minf(gap,Geometry2D.get_closest_point_to_segment(pos,seg[0],seg[1]).distance_to(pos))
		off = maxf(off,gap)
		if tick==130: await shot("outbound")
		if pos.x>-794. or lost>4 or rider.mode!="bike": break
	push(0.)
	print("TRAIL ride ",meters," m, closest to start ",stop," m, lost ",lost," frames, max deviation ",off," m")
	check(stop<1.65 and meters>390. and meters<480.,"rode through race start")
	check(lost==0 and off<1.95,"kept to the trail through the park")
	check(host.trial.is_empty() and not host.busy(1),"no accidental timer")
	check(guide.pedal(host,rider,.65,.89,.033).is_equal_approx(Vector2(.65,.89)) and not guide._tracking,"steering has immediate priority")
	check(guide.pedal(host,rider,-.5,0.,.033)==Vector2(-.5,0.) and not guide._tracking,"brakes have priority")
	settings.set_trail_steering(false)
	await place(event.START,Vector2(-13.1,-5.8),true)
	check(guide.pedal(host,rider,.8,0.,.033)==Vector2(.8,0.) and not guide._tracking,"live comfort toggle")
	settings.set_trail_steering(true)
	await frames(4)
	print("TRAIL blocked ",root.get_node("ControllerUI").blocks_gameplay()," allowed ",host._can_start_trial(rider))
	await shot("start")
	check(host._can_start_trial(rider),"start within reach")
	await use()
	check(host.trial.get(1,{}).get("next")==1 and park.route.size()>8,"X starts and marks first leg")
	check(not guide._tracking and host.busy(1),"no automatic steering during time trial")
	await shot("leg1")
	check(host._can_end_trial(rider),"end from rest")
	await use()
	check(not host.busy(1) and park.route.is_empty(),"leave trial at rest")
	await use()
	push(1.)
	await frames(7)
	await shot("away")
	check(not guide._tracking and not host._can_end_trial(rider),"pedal manually and never cancel by ringing bell")
	push(0.)
	await place(event.SPLIT,Vector2(-1.,-.4))
	check(host.trial.get(1,{}).get("next")==2 and park.route.size()>20 and park.route[0]==event.SPLIT,"second leg routed from the Commons")
	await shot("leg2")
	var bucks: int = host.econ[1].bucks
	await place(event.LAST,Vector2(-1.,-1.))
	check(not host.busy(1) and park.route.is_empty(),"finish hides both sets of route markers")
	check(host.econ[1].bucks>bucks and host.econ[1].has(event.BEST),"reward and personal record")
	await shot("finish")
	var record := {event.BEST:61.}
	check(event.result(record,62.,200).begins_with("Time trial") and record[event.BEST]==61.,"slower finish retains best")
	check(event.result(record,60.,200).begins_with("Personal best") and record[event.BEST]==60.,"improving time replaces best")
	await place(event.START,Vector2(13.1,5.8),true)
	await shot("inbound")
	print("TRAIL ",checks," checks, failures=",failures)
	quit(1 if failures else 0)
