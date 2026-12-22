extends SceneTree
## Test both city bicycles with their real animation, steering and crank rigs.
## --render --out=/absolute/path also photographs the same riders in motion.
const CONTACT := preload("res://player/ride_contact.gd")
var fails := 0
var checked := 0
var crowd: Node
var camera: Camera3D
var agents: Array[Dictionary] = []
var dest := ""
var max_grip := 0.
var max_pedal := 0.
var tested := 0

func _initialize(): call_deferred("run")

func check(ok: bool, text: String):
	checked += 1
	if not ok:
		fails += 1
		print("CYCLISTS FAIL ",text)

func photograph(tag: String, at: Vector3, aim: Vector3):
	camera.position = at
	camera.look_at(aim)
	for j in 3: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dest.path_join(tag+".png"))

func probe(modifier: SkeletonModifier3D):
	var rig: Skeleton3D = modifier.get_skeleton()
	var bike: Skeleton3D = modifier._cycle
	if not is_instance_valid(rig) or not modifier.active: return
	var local := bike.global_transform.affine_inverse()*rig.global_transform
	for side in ["L","R"]:
		var sign := 1. if side=="L" else -1.
		var palm: Vector3 = local*rig.get_bone_global_pose(rig.find_bone("hand."+side)).origin+CONTACT.PALM_DIRECTION.normalized()*CONTACT.PALM_LENGTH
		var foot: Vector3 = local*rig.get_bone_global_pose(rig.find_bone("foot."+side)).origin+CONTACT.SOLE
		var bar := bike.find_bone("handlebar")
		var crank := bike.find_bone("crank")
		var handle := bike.get_bone_global_pose(bar)*(bike.get_bone_global_rest(bar).basis.inverse()*Vector3(sign*.265,.14,-.04))
		var pedal := bike.get_bone_global_pose(crank)*(bike.get_bone_global_rest(crank).basis.inverse()*Vector3(.06+sign*.145,sign*.165,0.))+Vector3.UP*.01
		max_grip = maxf(max_grip,palm.distance_to(handle))
		max_pedal = maxf(max_pedal,foot.distance_to(pedal))
		tested += 1

func run():
	var render := "--render" in OS.get_cmdline_user_args()
	if render:
		for opt in OS.get_cmdline_user_args():
			if opt.begins_with("--out="): dest=opt.trim_prefix("--out=")
		DirAccess.make_dir_recursive_absolute(dest)
		root.size = Vector2i(1280,800)
		var env = load("res://world/env.gd").new()
		root.add_child(env)
		env.load_state({"season":"spring","hour":11.75,"frozen":true})
		camera = Camera3D.new()
		camera.fov = 34.
		root.add_child(camera)
		var base := MeshInstance3D.new()
		var surface := PlaneMesh.new()
		surface.size = Vector2(245,245)
		var finish := StandardMaterial3D.new()
		finish.albedo_color = Color("c7bc92")
		surface.material = finish
		base.mesh = surface
		root.add_child(base)
	crowd = load("res://crowd/crowd.gd").new()
	root.add_child(crowd)
	crowd.enabled = false
	crowd.set_physics_process(false)
	crowd.rng.seed = 10801
	var colors := {}
	for i in 8:
		var kind := "cyclist" if i%2==0 else "ebike"
		var body: Node3D = crowd.build(kind)
		crowd.add_child(body)
		body.position = Vector3((i-3.5)*1.6,0.,0.)
		body.rotation.y = .21 if i%2==0 else -.21
		check(body.has_meta("touring_fit"),kind+" near rider assembled")
		if not body.has_meta("touring_fit"): continue
		var fit: SkeletonModifier3D = body.get_meta("touring_fit")
		fit.modification_processed.connect(probe.bind(fit))
		var frame: MeshInstance3D = body.find_child("bike" if kind=="cyclist" else "ebike",true,false)
		check(frame.mesh==fit.BIKE and frame.visibility_range_end<=40.,kind+" touring mesh and range")
		check((body.find_child("Battery",true,false)!=null)==(kind=="ebike"),kind+" battery")
		colors[frame.get_instance_shader_parameter("accent_tint")] = true
		agents.append({"type":kind,"node":body,"v":5.1,"hold":"","coast":false,"wheel":0.,"yaw":0.,"bar":0.,"slots":[]})
	check(colors.size()>=4,"four or more distinct enamel colors")
	for t in 57:
		for a in agents:
			a.yaw = .18*sin(t*.15)
			crowd._pose(a,1./60.,8.)
			for ap: AnimationPlayer in a.node.get_meta("aps"):
				ap.seek(t/57.,true)
		await process_frame
	check(tested>480,"skeleton applied through the pedal cycle")
	check(max_grip<.046,"both hands on bars")
	check(max_pedal<.072,"both shoes on moving pedals")
	if render:
		await photograph("club",Vector3(.3,1.72,-10.1),Vector3(.2,1.09,0.))
		await photograph("helmets",Vector3(-2.68,1.87,-3.),Vector3(-1.72,1.301,0.))
		await photograph("pedal",Vector3(3.78,1.18,-3.56),Vector3(2.45,1.022,0.))
		await photograph("side",Vector3(9.45,1.253,-.7),Vector3(5.6,.995,0.))
	for a in agents:
		crowd._pose(a,1./60.,53.)
		check(not a.node.get_meta("touring_fit").active,"distant riders skip hand and foot solving")
		var shell: Node = a.node
		crowd.remove_child(shell)
		crowd.add_child(shell)
		crowd._pose(a,1./60.,8.)
		check(shell.get_meta("touring_fit").active,"pooled rider resumes steering")
	print("CYCLISTS DONE checks=",checked," samples=",tested," worst grip=",max_grip," worst pedal=",max_pedal," failures=",fails)
	crowd.queue_free()
	for i in 3: await process_frame
	quit(1 if fails else 0)
