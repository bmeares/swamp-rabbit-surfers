extends SceneTree
## Real graded terrain, streamed park and interacting rider. Run via run_check.sh.
const Chute = preload("res://interact/playground_slide.gd")
var host: Node
var failures := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		print("CHUTES FAIL ", description)

func wait_frames(n: int):
	for i in n: await physics_frame

# Test the actual animated skeleton. Sampling only the player origin
# would miss early knee tucks burying the shoes in the chute.
func tick_pose(p:Node3D, state:Dictionary, inv:Transform3D) -> float:
	p._animate(1./60.)
	p.rider_anim.advance(1./60.)
	if state.is_empty() or state.t<state.mount or state.t>state.mount+Chute.DURATION: return INF
	var skel:Skeleton3D=p.rider_skel
	skel.force_update_all_bone_transforms()
	var frame:=inv*skel.global_transform
	var a:Vector3=inv*state.from
	var b:Vector3=inv*state.to
	var minimum:=INF
	for name in ["foot.L","foot.R"]:
		var q:Vector3=frame*skel.get_bone_global_pose(skel.find_bone(name)).origin
		var t:=clampf((q.z-a.z)/(b.z-a.z),0.,1.)
		var height:=lerpf(b.y-.1,a.y-.16,(1.-t)*(1.-t))
		minimum=minf(minimum,q.y-height)
	return minimum

func run():
	seed(1048)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://unity-slides-check.json"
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
	host.save.position = [-935.,3.,-759.]
	await host.begin(false)
	await wait_frames(12)
	var world = host.get_node("World")
	var p: CharacterBody3D = host.me()
	var c = host.content
	var f:Transform3D=host.lmx.unity_park_playground
	var fi := f.affine_inverse()
	p.select_vehicle("walk")
	await host.teleport(f*Vector3(1,1,0),true)
	await wait_frames(13)
	var slides: Array = world.slides
	print("CHUTES loaded ",slides)
	if slides.size()!=3:
		push_error("Expected three Unity Park slides")
		quit(1)
		return
	c.set_physics_process(false)
	p.set_physics_process(false)
	p.rider_anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var tree := world.landmarks.unity_park_playground as Node3D
	for i in 3:
		var a:Vector3=slides[i][0]
		var b:Vector3=slides[i][1]
		var model := tree.find_child("slide_%s*" % i,true,false)
		var shape:CollisionShape3D
		for item in tree.find_children("*","CollisionShape3D",true,false):
			if item.get_parent().name.begins_with("slide_%d" % i): shape=item
		if shape==null:
			print("CHUTES no chute ",model," ",tree.find_children("*","CollisionShape3D",true,false))
			check(false,"slide body named")
			continue
		# Compare against cross sections of the imported collision mesh,
		# independent of the equations used by the game.
		var points:PackedVector3Array=shape.shape.get_faces()
		# Local samples are 10 cm and 18.75 cm apart. Group by station
		# before transforming. Millimetre errors in a full world transform
		# can split one cross section across two rounded coordinates.
		var sections:Dictionary={}
		var local:Transform3D=fi*shape.global_transform
		for v in points:
			var mark:Vector3=local*v
			var key:=roundi(mark.z*32.)
			if not sections.has(key) or sections[key].y>mark.y: sections[key]=mark
		var sorted:=sections.keys()
		sorted.sort()
		check(sorted.size()>=48,"sampled collision bed")
		var side:=((b-a)*Vector3(1,0,1)).normalized().cross(Vector3.UP)
		var worst:=0.
		for j in sorted.size():
			var t:=1.-j/float(sorted.size()-1)
			var at:=fi*Chute.centre(a,b,side*Chute.BEND[i],t)
			worst=maxf(worst,at.distance_to(sections[sorted[j]]))
		check(worst<.012,"centre follows collider to within 12 mm")
		print("CHUTES ",i," sections ",sections.size()," error ",worst)
		# A player standing on the hill should have a Use prompt and a
		# player stepping from the lip should start without a button.
		var foot:Vector3=a+f.basis.z*.55
		var query:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP,foot-Vector3.UP*4)
		query.exclude=[p.get_rid()]
		var hit:=p.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			check(false,"turf on approach")
			continue
		print("CHUTES mount ",i," ",fi*hit.position)
		p.global_position=hit.position+Vector3.UP*.01
		p.mode="bike"
		check(Chute.at_top(p,slides,true)<0,"riding past")
		p.mode="walk"
		check("slide" in c.npc_prompt(p),"can climb from turf")
		check(c.use(p) and c.sliding.has("bend"),"use from mound")
		var climb:=INF
		for step in 168:
			c._slide_tick(p,1./60.)
			climb=minf(climb,tick_pose(p,c.sliding,fi))
		check(is_finite(climb) and climb>.09,"ankles clear after climb")
		var landed:=p.global_position
		check(c.sliding.is_empty() and not p.parked,"climb and ride finished")
		p.global_position=a-Vector3.UP*.145
		c._slide_tick(p,1./60.)
		check(c.sliding.has("bend") and p.parked and p.hold_clip=="motion/slide","auto ride from lip")
		check(c.use(p) and not c.sitting,"no double input")
		var prior:=p.global_position
		var ride:=INF
		for step in 148:
			c._slide_tick(p,1./60.)
			ride=minf(ride,tick_pose(p,c.sliding,fi))
			check(p.global_position.distance_to(prior)<.206,"no position jumps")
			prior=p.global_position
		print("CHUTES ankle clearance ",i," climb ",climb," direct ",ride)
		check(is_finite(ride) and ride>.09,"ankles clear on direct approach")
		check(p.chute_phase<0. and p.rider_anim.speed_scale>0.,"normal movement resumes")
		check(landed.distance_to(p.global_position)<.004,"same dismount")
		query.from=landed+Vector3.UP*.15
		query.to=landed-Vector3.UP*.15
		hit=p.get_world_3d().direct_space_state.intersect_ray(query)
		check(not hit.is_empty() and absf(hit.position.y-landed.y)<.023,"feet meet downslope")
		check(not p.parked and p.hold_clip=="" and p.speed==0.,"walk controls")
	print("CHUTES DONE %d checks failures=%d"%[checks,failures])
	host.queue_free()
	await wait_frames(5)
	quit(1 if failures else 0)
