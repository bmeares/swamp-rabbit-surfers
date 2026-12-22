extends SceneTree
## Real graded terrain, streamed park and interacting rider. Run via run_check.sh.
const PLAN = preload("res://world/logan_park.gd")
const Feel = preload("res://player/feel_prefs.gd")
var host: Node
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		print("LOGAN FAIL ", description)

func wait_frames(n: int):
	for i in n: await physics_frame

func run():
	seed(1048)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://logan-check.json"
	root.add_child(host)
	current_scene = host
	await wait_frames(4)
	host.save.free_play = true
	host.save.new_slot = true
	host.save.done = []
	host.save.story_completed = []
	host.save.quests = {}
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	host.save.calendar_month = 4
	await host.begin(false)
	await wait_frames(12)
	var ex = root.get_node("Interact").explore
	var w = host.get_node("World")
	var sit = ex.sit
	var p: CharacterBody3D = host.me()
	var c := host.content as Node
	var park = c._meeting_places.logan
	var local := PLAN.frame().affine_inverse()
	var original := Feel.reduce_motion()
	p.select_vehicle("walk")
	await host.teleport(PLAN.BASE+Vector3.UP*.066,true)
	await wait_frames(24)
	check(w.park_counts.get("playground",0)==1,"single authored playground")
	check(not w.dt_list.any(func(b): return b.slug=="dt_m0252_p0848"),"legacy roof suppressed")
	for t in w.tree_spots:
		if t.distance_squared_to(Vector2(PLAN.BASE.x,PLAN.BASE.z))>800.: continue
		var q := PLAN.plan(t)
		check(not Rect2(-15.99,-.883,31.98,14.21).has_point(q),"trunk outside playground "+str(q))
	for z in range(-8,14):
		for x in range(-16,17):
			if z<0 and (x< -13 or x> -6): continue
			var q := PLAN.world(Vector2(x,z))
			check(absf(w.terrain.height(q.x,q.y)-PLAN.BASE.y)<.012,"level play area "+str(q))
	for i in 3:
		Feel.set_reduce_motion(i==1)
		p.global_position = PLAN.frame()*(PLAN.pivot(i)+Vector3(-.772,.07-PLAN.PIVOT,0.))
		p.velocity = Vector3.ZERO
		p.speed = 0.
		await wait_frames(12)
		var before := p.global_transform
		check("swing" in c.npc_prompt(p),"swing prompt")
		check(c.use(p) and c.park_swing==i,"nearest swing")
		await wait_frames(69)
		var chair: Node3D = park.chairs[i]
		check(sit.seated and p.parked and p.hold_clip=="motion/swing","seated with hands on chains")
		check((absf(chair.rotation.z)>.007)==(i!=1),"follows reduced motion")
		var local_hip := chair.to_local(p.global_transform*(Vector3.UP*.58))
		check(local_hip.distance_to(Vector3.DOWN*PLAN.DROP)<.002,"seat and rider on one arc")
		check(is_instance_valid(sit.cam) and sit.cam.is_position_in_frustum(p.global_position+Vector3.UP),"camera frames sitter")
		sit.stand_up()
		check(not p.parked and not c.sitting and c.park_swing==-1,"released")
		check(before.origin.distance_to(p.global_position)<.003 and p.global_basis.y.dot(Vector3.UP)>.999,"returns to approach")
		check(absf(chair.rotation.z)<.001,"seat reset")
		await wait_frames(3)
	Feel.set_reduce_motion(original)
	# Walk the steps. An invisible guard above a tread makes the
	# top inaccessible even if both ends of the slide are correct.
	p.global_position = PLAN.frame()*(PLAN.TOWER+Vector3(4.416,.057,0.))
	p.velocity = Vector3.ZERO
	p.speed = 0.
	p.global_basis = Basis(Vector3.UP,PLAN.YAW+PI*.5)
	p.reset_physics_interpolation()
	await wait_frames(7)
	Input.action_press("move_forward")
	for i in 146:
		await physics_frame
		if i%16==0: print("LOGAN step ",i," at ",local*p.global_position," yaw ",p.rotation.y," speed ",p.speed," ",p.mode)
		if (local*p.global_position).x<PLAN.TOWER.x+.37: break
	Input.action_release("move_forward")
	await wait_frames(9)
	print("LOGAN stairs ",local*p.global_position)
	check(absf((local*p.global_position).y-PLAN.LEVEL)<.093,"walk upstairs without jumping")
	p.rotation.y = PLAN.YAW
	Input.action_press("move_forward")
	for i in 48:
		await physics_frame
		if not c.sliding.is_empty(): break
	Input.action_release("move_forward")
	check(c.sliding.get("logan",false),"step onto the chute")
	await wait_frames(34)
	check(p.parked and p.hold_clip=="motion/slide","shoes forward")
	check(c.use(p) and c.sitting==false,"no seat changes during slide")
	await wait_frames(107)
	var finish := local*p.global_position
	print("LOGAN finish ",finish)
	check(absf(finish.x-PLAN.TOWER.x)<.201 and finish.z<3.431 and absf(finish.y)<.088,"stand on mulch past the lip")
	check(c.sliding.is_empty() and p.hold_clip=="" and not p.parked,"control restored")
	print("LOGAN DONE %d checks failures=%d"%[checks,failures])
	host.queue_free()
	await wait_frames(5)
	quit(1 if failures else 0)
