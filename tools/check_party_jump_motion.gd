extends SceneTree
# Actual imported rider rigs and the production 30 Hz physical character.
# Run headless with private XDG data; no rendered/manual bone substitution.
const MOTION = preload("res://player/locomotion.gd")
const JUMP = preload("res://player/jump_motion.gd")
const PHYSICAL = preload("res://party/physical_ragdoll.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const CLIPS = ["jump_rise","jump_fall","jump_land","jump_land_soft"]
var checks := 0
var failures: Array[String] = []
var references := {}
var rows: Array = []
var pose_samples := 0
var max_length_error := 0.0
var max_lod_error := 0.0
var output := ""
var rider: CharacterBody3D
class Driver extends Node:
	var actor: CharacterBody3D
	func _physics_process(dt: float):
		if is_instance_valid(actor): actor._physics_process_body(dt)

func _initialize():
	Engine.physics_ticks_per_second = 30
	physics_interpolation = true
	call_deferred("run")

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures.append(label)
		push_error(label)
	print("JUMP_MOTION ","PASS " if ok else "FAIL ",label)

func pose_at(animator: AnimationPlayer, skeleton: Skeleton3D, clip: String, progress: float) -> Array[Transform3D]:
	animator.play("motion/" + clip,0)
	animator.seek(progress,true)
	animator.advance(0)
	skeleton.force_update_all_bone_transforms()
	var result: Array[Transform3D] = []
	for i in skeleton.get_bone_count():result.append(skeleton.get_bone_global_pose(i))
	return result

func distance(a: Array, b: Array) -> float:
	var peak := 0.0
	for i in a.size():peak=maxf(peak,a[i].origin.distance_to(b[i].origin))
	return peak

func inspect_rig(name_value: String):
	var rig: Node3D = load("res://assets/v2/rider/"+name_value+".glb").instantiate()
	root.add_child(rig)
	var skeleton: Skeleton3D = rig.find_children("*","Skeleton3D",true,false)[0]
	var animator: AnimationPlayer = rig.find_children("*","AnimationPlayer",true,false)[0]
	animator.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	MOTION.install(animator,skeleton)
	var rest: Array[Transform3D]=[]
	for i in skeleton.get_bone_count():rest.append(skeleton.get_bone_global_rest(i))
	var finite := true
	var lengths := 0.0
	var lod_error := 0.0
	var only_bones := true
	var nonlooping := true
	for clip in CLIPS:
		var animation: Animation=animator.get_animation("motion/"+clip)
		nonlooping=nonlooping and animation.loop_mode==Animation.LOOP_NONE
		for track in animation.get_track_count():
			only_bones=only_bones and animation.track_get_type(track) in [Animation.TYPE_POSITION_3D,Animation.TYPE_ROTATION_3D] and str(animation.track_get_path(track)).contains(":")
		for sample in 97:
			var poses:=pose_at(animator,skeleton,clip,sample/96.0)
			pose_samples+=1
			for bone in skeleton.get_bone_count():
				finite=finite and poses[bone].is_finite() and absf(poses[bone].basis.determinant()-1)<.001
				var parent:=skeleton.get_bone_parent(bone)
				if parent>=0:
					lengths=maxf(lengths,absf(poses[bone].origin.distance_to(poses[parent].origin)-rest[bone].origin.distance_to(rest[parent].origin)))
			var key: String=name_value.trim_suffix("_lod1")+":"+str(clip)+":"+str(sample)
			if name_value.ends_with("_lod1"):lod_error=maxf(lod_error,distance(poses,references[key]))
			else:references[key]=poses
	check(finite,name_value+" has finite rigid poses throughout each clip")
	check(lengths<.005,name_value+" preserves native limb lengths")
	check(lod_error<.001,name_value+" matches the full-detail rider")
	check(only_bones and nonlooping,name_value+" uses nonlooping bone-only clips without root or scale tracks")
	max_length_error=maxf(max_length_error,lengths);max_lod_error=maxf(max_lod_error,lod_error)
	var takeoff:=pose_at(animator,skeleton,"jump_rise",0)
	var extension:=pose_at(animator,skeleton,"jump_rise",.24)
	var tuck:=pose_at(animator,skeleton,"jump_rise",.66)
	var apex:=pose_at(animator,skeleton,"jump_rise",1)
	var fall:=pose_at(animator,skeleton,"jump_fall",0)
	var brace:=pose_at(animator,skeleton,"jump_fall",.65)
	var contact:=pose_at(animator,skeleton,"jump_fall",1)
	var landing:=pose_at(animator,skeleton,"jump_land",0)
	var absorb:=pose_at(animator,skeleton,"jump_land",.24)
	var soft:=pose_at(animator,skeleton,"jump_land_soft",.24)
	var hip:=skeleton.find_bone("hips")
	var hand:=skeleton.find_bone("hand.L")
	var foot:=skeleton.find_bone("foot.L")
	var scale:=rest[hip].origin.y/.98
	check(extension[hip].origin.y-takeoff[hip].origin.y>.05*scale and extension[hand].origin.y-takeoff[hand].origin.y>.15*scale,name_value+" extends legs and swings arms out of takeoff")
	check(tuck[foot].origin.y-extension[foot].origin.y>.24*scale,name_value+" visibly gathers knees in flight")
	check(apex[foot].origin.y-brace[foot].origin.y>.16*scale and absf(brace[hand].origin.x)>absf(tuck[hand].origin.x)+.12*scale,name_value+" opens legs and arms before contact")
	check(distance(apex,fall)<.001 and distance(contact,landing)<.001,name_value+" joins rise, fall and landing continuously")
	check(absf(absorb[foot].origin.y-rest[foot].origin.y)<.001 and landing[hip].origin.y-absorb[hip].origin.y>.06*scale and soft[hip].origin.y>absorb[hip].origin.y+.035*scale,name_value+" absorbs impact with planted soles and a lighter soft landing")
	rows.append({"kind":"rig","name":name_value,"length_error_m":lengths,"lod_error_m":lod_error})
	rig.free()

func inspect_timing():
	var motion:=JUMP.new()
	check(motion.update(.033,true,true,0,0).is_empty(),"standing does not invent a landing")
	var first:=motion.update(.033,true,false,8,0)
	var midway:=motion.update(.033,true,false,4,0)
	check(first.clip==JUMP.RISE and first.progress==0 and midway.progress>first.progress,"real upward velocity controls takeoff and tuck")
	var cut:=motion.update(.033,true,false,1.3,0)
	check(cut.progress>midway.progress,"releasing a jump advances the pose without restarting takeoff")
	var fall:=motion.update(.033,true,false,-4,0)
	check(fall.clip==JUMP.FALL and fall.progress>0,"negative velocity lowers feet for landing")
	var hop:=motion.update(.033,true,false,7,0)
	check(hop.clip==JUMP.RISE and hop.progress==0,"a real air hop restarts leg extension")
	for i in 5:motion.update(.033,true,false,-8,0)
	var landed:=motion.update(.033,true,true,0,0)
	var duration: float=motion._land_duration
	check(landed.clip==JUMP.LAND and landed.progress==0,"a hard landing begins one absorption beat at actual contact")
	var last: Dictionary={}
	for i in 20:last=motion.update(.033,true,true,0,0)
	check(last.is_empty(),"landing relinquishes the normal gait without looping")
	motion.reset();motion.update(.033,true,true,0,0)
	for i in 6:motion.update(.033,true,false,-8,5)
	motion.update(.033,true,true,0,5)
	check(motion._land_duration<duration*.65,"running landings return to the gait promptly")
	motion.reset();motion.update(.033,true,true,0,0)
	for i in 4:motion.update(.033,true,false,-2.5,0)
	check(motion.update(.033,true,true,0,0).clip==JUMP.SOFT_LAND,"small drops use a softer absorption")
	motion.reset();motion.update(.033,true,true,0,0);motion.update(.016,true,false,-1,0)
	check(motion.update(.016,true,true,0,0).is_empty(),"a single floor seam does not trigger a landing")
	motion.reset()
	var edge:=motion.update(.033,true,false,-1,0)
	check(edge.clip==JUMP.FALL,"walking off an edge starts with descent, not a fake takeoff")
	var a:=motion.update(.033,true,false,-40,0)
	var b:=motion.update(.033,true,false,-40,0)
	check(a==b and a.progress<=1,"long falls hold their brace instead of looping")
	check(motion.update(.033,false,false,4,0).is_empty() and not motion._initialized,"hold, trick and vehicle ownership clear the walking state")
	check(motion.update(.033,true,false,NAN,0).is_empty(),"invalid motion cannot poison animation timing")

func step(ticks: int):
	var until:=Engine.get_physics_frames()+ticks
	while Engine.get_physics_frames()<until:await physics_frame
	# physics_frame is emitted before the body callbacks; allow that frame's
	# animation, final SkeletonModifier capture and physical rendering to finish.
	await process_frame

func source_sample(p: Node) -> Dictionary:
	var sk: Skeleton3D=rider.rider_skel
	var foot:=sk.find_bone("foot.L")
	var hand:=sk.find_bone("hand.L")
	var thigh: Transform3D=p.render_bone_world_transform(sk,"thigh.L")
	var knee: Transform3D=p.render_bone_world_transform(sk,"shin.L")
	var ankle: Transform3D=p.render_bone_world_transform(sk,"foot.L")
	var bend:=PI-(thigh.origin-knee.origin).angle_to(ankle.origin-knee.origin)
	return {"clip":rider.rider_anim.current_animation,"phase":rider.rider_anim.current_animation_position,"vy":rider.velocity.y,"capsule_y":rider.position.y,"source_foot_y":p.animated_poses[0][foot].origin.y,"solver_foot_y":p.physics_poses[foot].origin.y,"render_knee_bend_rad":bend,"source_hand_y":p.animated_poses[0][hand].origin.y,"capture_error_m":p.get_meta("jump_capture_error",0.0),"source_length_error_m":p.get_meta("jump_source_length_error",0.0),"state":p.state,"muscle":p._muscle}

func inspect_capture(p: Node):
	# SkeletonModifier restores the base pose after its chain has completed.
	# Observe its actual completion signal, before that restoration, rather than
	# incorrectly comparing the captured contact pose with the later base pose.
	var sk: Skeleton3D=p.live_rigs[0]
	var error:=float(p.get_meta("jump_capture_error",0.0))
	for i in sk.get_bone_count():error=maxf(error,p.animated_poses[0][i].origin.distance_to(sk.get_bone_global_pose(i).origin))
	var length_error:=float(p.get_meta("jump_source_length_error",0.0))
	for side in ["L","R"]:
		for pair in [["upper_arm.","forearm."],["forearm.","hand."],["thigh.","shin."],["shin.","foot."]]:
			var a:=sk.find_bone(pair[0]+side);var b:=sk.find_bone(pair[1]+side)
			length_error=maxf(length_error,absf(p.animated_poses[0][a].origin.distance_to(p.animated_poses[0][b].origin)-sk.get_bone_global_rest(a).origin.distance_to(sk.get_bone_global_rest(b).origin)))
	p.set_meta("jump_capture_error",error)
	p.set_meta("jump_source_length_error",length_error)
	p.set_meta("jump_capture_frames",int(p.get_meta("jump_capture_frames",0))+1)
	p.set_meta("jump_capture_last",bool(p.get_meta("jump_capture_last",true)) and p.captures[0].get_index()==sk.get_child_count()-1)

func inspect_player(driver: Driver, build_value: String):
	rider=load("res://player/player.gd").new();rider.name="1"
	rider.appearance=rider.normalize({"build":build_value,"outfit":"casual"})
	rider.mode="walk";rider.party_stats={"hops":2};rider.air_hops_max=2
	root.add_child(rider);rider.set_physics_process(false);driver.actor=rider
	await step(40)
	var p:=PHYSICAL.find_pose(rider)
	check(p!=null and p.bodies.size()==11 and p.joints.size()==10,build_value+" creates the actual physical character")
	p.captures[0].modification_processed.connect(inspect_capture.bind(p))
	var body_ids: Array=[]
	for body in p.bodies:body_ids.append(body.get_instance_id())
	var samples: Array=[]
	var found_rise:=false;var found_fall:=false;var found_land:=false
	var low:=10.0;var high:=-10.0;var capture_error:=0.0
	var solver_low:=10.0;var solver_high:=-10.0;var bend_low:=PI;var bend_high:=0.0
	Input.action_press("jump")
	for i in 55:
		if i==15:Input.action_release("jump")
		await step(1)
		var sample:=source_sample(p);samples.append(sample)
		found_rise=found_rise or sample.clip==JUMP.RISE
		found_fall=found_fall or sample.clip==JUMP.FALL
		found_land=found_land or sample.clip in [JUMP.LAND,JUMP.SOFT_LAND]
		if sample.clip==JUMP.RISE:
			low=minf(low,sample.source_foot_y);high=maxf(high,sample.source_foot_y)
			solver_low=minf(solver_low,sample.solver_foot_y);solver_high=maxf(solver_high,sample.solver_foot_y)
			bend_low=minf(bend_low,sample.render_knee_bend_rad);bend_high=maxf(bend_high,sample.render_knee_bend_rad)
		capture_error=maxf(capture_error,sample.capture_error_m)
	Input.action_release("jump")
	check(found_rise and found_fall and found_land,build_value+" real jump selects all three phases from actual flight and contact")
	check(high-low>.19,build_value+" the physical source capture receives the visible knee tuck")
	check(solver_high-solver_low>.19 and bend_high-bend_low>.25,build_value+" the solver and rendered physical skin follow the animated tuck")
	check(capture_error<.001 and p.get_meta("jump_capture_frames",0)>30 and p.get_meta("jump_capture_last",false),build_value+" the final muscle capture sees the fully evaluated source animation")
	check(p.get_meta("jump_source_length_error",1.0)<.005,build_value+" captured contact modifiers preserve arm and leg lengths")
	var live_ids: Array=[]
	for body in p.bodies:live_ids.append(body.get_instance_id())
	check(body_ids==live_ids and p.joint_resets==0 and p.drift_resets==0 and p.contacts_valid(),build_value+" jump and landing retain connected bodies without a safety reset")
	check(rider.rider_anim.current_animation=="idle" and rider.rider_anim.speed_scale>0,build_value+" ordinary idle playback resumes after landing")
	# Sampling an animation has no authority to move even one live body.
	var capsule: Transform3D=rider.global_transform
	var velocity: Vector3=rider.velocity
	var bodies: Array=[]
	for body in p.bodies:bodies.append([body.global_transform,body.linear_velocity,body.angular_velocity])
	var pose:={"clip":JUMP.RISE,"progress":.66,"phase":"tuck","blend":0.0}
	rider._jump_motion.apply(pose,rider.rider_anim,rider.rider_anim_lod1)
	var untouched:=capsule==rider.global_transform and velocity==rider.velocity
	for i in p.bodies.size():untouched=untouched and bodies[i]==[p.bodies[i].global_transform,p.bodies[i].linear_velocity,p.bodies[i].angular_velocity]
	check(untouched,build_value+" source sampling never rewrites the capsule or simulated limbs")
	rider.rider_anim.speed_scale=1;rider.rider_anim.advance(.3)
	rider._jump_motion._step=0
	rider._jump_motion.apply(pose,rider.rider_anim,rider.rider_anim_lod1)
	FEEL.set_reduce_motion(true)
	var baseline: Array=[]
	for i in rider.rider_skel.get_bone_count():baseline.append(rider.rider_skel.get_bone_global_pose(i))
	rider._jump_motion.apply(pose,rider.rider_anim,rider.rider_anim_lod1)
	var reduced: Array=[]
	for i in rider.rider_skel.get_bone_count():reduced.append(rider.rider_skel.get_bone_global_pose(i))
	check(distance(baseline,reduced)<.0001,build_value+" Reduced Motion keeps the helper's native pose without extra root motion")
	FEEL.set_reduce_motion(false)
	await step(8)
	rider.dive(Vector2(0,-9));await step(8)
	check(p.state=="dive" and p._muscle==0,build_value+" an actual dive still releases the physical muscles")
	await step(80)
	check(p.state=="upright" and p.joint_resets==0 and p.drift_resets==0 and p.contacts_valid(),build_value+" real dive contact recovers the same physical body")
	rows.append({"kind":"physical","build":build_value,"source_tuck_range_m":high-low,"solver_tuck_range_m":solver_high-solver_low,"render_knee_bend_range_rad":bend_high-bend_low,"capture_error_m":capture_error,"source_length_error_m":p.get_meta("jump_source_length_error",0.0),"joint_resets":p.joint_resets,"drift_resets":p.drift_resets,"samples":samples})
	driver.actor=null;rider.free();await step(1)

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
	if output=="":output=ProjectSettings.globalize_path("res://../build/party-fun/jump")
	DirAccess.make_dir_recursive_absolute(output)
	for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
	AudioServer.set_bus_mute(0,true)
	FEEL.set_reduce_motion(false);FEEL.set_first_person(false);FEEL.set_sprint_toggle(false)
	for base in ["rider_casual","rider_wardrobe_male","rider_wardrobe_female"]:
		inspect_rig(base);inspect_rig(base+"_lod1")
	inspect_timing()
	var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new();shape.shape.size=Vector3(2000,1,2000);shape.position.y=-.5
	floor.add_child(shape);root.add_child(floor)
	var driver:=Driver.new();root.add_child(driver)
	for build_value in ["male","female"]:await inspect_player(driver,build_value)
	FileAccess.open(output.path_join("jump-motion.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"pose_samples":pose_samples,"max_length_error_m":max_length_error,"max_lod_error_m":max_lod_error,"cases":rows},"  "))
	print("JUMP_MOTION_RESULT ",checks-failures.size(),"/",checks," poses=",pose_samples," length_error=",max_length_error," lod_error=",max_lod_error)
	quit(int(not failures.is_empty()))
