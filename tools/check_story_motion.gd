extends SceneTree
# The real Story rider, with no Party loadout, on a private floor fixture.
const MOTION = preload("res://player/locomotion.gd")
const FEEL = preload("res://player/feel_prefs.gd")
class Driver extends Node:
	var rider: CharacterBody3D
	func _physics_process(dt: float):
		if is_instance_valid(rider): rider._physics_process_body(dt)
var rider: CharacterBody3D
var driver: Driver
var checks := 0
var failures := 0
func _initialize():
	Engine.physics_ticks_per_second = 30
	call_deferred("run")
func check(value: bool, label: String):
	checks += 1
	print("STORY_MOTION ","PASS " if value else "FAIL ",label)
	if not value: failures += 1
func step(count := 1):
	var until := Engine.get_physics_frames() + count
	while Engine.get_physics_frames() < until: await physics_frame
	await process_frame
func release():
	for action in ["move_forward","move_back","sprint","jump"]: Input.action_release(action)
func jump(held: int) -> Dictionary:
	release(); rider.position = Vector3(0,.03,0); rider.velocity = Vector3.ZERO; rider.speed = 0
	await step(15)
	var start := rider.position.y
	var peak := start
	var clips := {}
	var feet := Vector2(INF,-INF)
	Input.action_press("jump")
	for i in 65:
		if i == held: Input.action_release("jump")
		await step()
		peak = maxf(peak,rider.position.y)
		clips[rider.rider_anim.current_animation] = true
		if rider.rider_anim.current_animation == "motion/jump_rise":
			var sk: Skeleton3D = rider.rider_skel
			var y: float = sk.get_bone_global_pose(sk.find_bone("foot.L")).origin.y
			feet.x = minf(feet.x,y); feet.y = maxf(feet.y,y)
	release()
	return {"height":peak-start,"clips":clips,"foot_range":feet.y-feet.x}
func run():
	for n in root.get_children(): n.process_mode = Node.PROCESS_MODE_DISABLED
	FEEL.set_first_person(false); FEEL.set_sprint_toggle(false); FEEL.set_reduce_motion(false)
	var floor := StaticBody3D.new(); var shape := CollisionShape3D.new(); shape.shape = BoxShape3D.new(); shape.shape.size = Vector3(200,1,200); floor.add_child(shape); floor.position.y = -.5; root.add_child(floor)
	rider = load("res://player/player.gd").new(); rider.name = "1"; rider.mode = "walk"; rider.appearance = rider.normalize({"build":"female","outfit":"casual"}); root.add_child(rider); rider.set_physics_process(false)
	driver = Driver.new(); driver.rider = rider; root.add_child(driver)
	await step(20)
	check(rider.party_stats.is_empty() and rider.get_node_or_null("PartyBodyPhysics") == null,"fixture uses ordinary Story movement and skin")
	for pace in [[.25,false,"motion/walk"],[1.0,false,"motion/run"],[1.0,true,"motion/sprint"]]:
		Input.action_press("move_forward",pace[0])
		if pace[1]: Input.action_press("sprint")
		else: Input.action_release("sprint")
		await step(24)
		check(rider.rider_anim.current_animation == pace[2] and rider.rider_anim_lod1.current_animation == pace[2],"actual Story input selects "+str(pace[2])+" on both rider details")
		print("STORY_MOTION PACE ",pace," speed=",rider.speed," cadence=",rider.rider_anim.speed_scale)
	release(); driver.rider = null
	rider.position = Vector3(0,.03,0)
	rider.rider_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	rider.rider_anim_lod1.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	rider.rider_anim.play("motion/walk",0); rider.rider_anim.seek(.63,true)
	rider.sprinting = false; rider.velocity = Vector3(0,-1,-4.8); rider.move_and_slide(); rider._animate(1.0/30)
	check(rider.rider_anim.current_animation == "motion/run" and absf(rider.rider_anim.current_animation_position/.72-.63)<.001,"walk-to-run keeps the leading-foot cycle instead of restarting")
	check(absf(rider.rider_anim_lod1.current_animation_position-rider.rider_anim.current_animation_position)<.001,"both rider details share the same transition phase")
	var library: AnimationLibrary = rider.rider_anim.get_animation_library("")
	var legacy: Animation = library.get_animation("sprint"); library.remove_animation("sprint")
	rider.rider_anim.seek(.41*.72,true); rider.sprinting = true; rider.velocity = Vector3(0,-1,-8.64); rider.move_and_slide(); rider._animate(1.0/30)
	check(rider.rider_anim.current_animation == "motion/sprint" and absf(rider.rider_anim.current_animation_position/.62-.41)<.001,"generated sprint owns selection and preserves phase without a legacy sprint clip")
	library.add_animation("sprint",legacy)
	var before := rider.transform; var velocity := rider.velocity
	MOTION.restore_phase(rider.rider_anim,"motion/sprint",.8)
	check(rider.transform == before and rider.velocity == velocity,"gait phase sampling changes no Story body transform or velocity")
	check(MOTION.transition_phase(rider.rider_anim,"motion/jump_rise")<0,"gait synchronization never seeks a jump or authored action")
	rider.rider_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	rider.rider_anim_lod1.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	driver.rider = rider
	var tap := await jump(1)
	var held := await jump(18)
	for result in [tap,held]:
		check(result.clips.has("motion/jump_rise") and result.clips.has("motion/jump_fall") and (result.clips.has("motion/jump_land") or result.clips.has("motion/jump_land_soft")),"actual Story flight selects takeoff, fall and contact landing")
		check(result.foot_range>.19,"Story skin receives the improved visible knee tuck")
	check(tap.height<held.height*.65 and tap.height>.2 and held.height>1.6,"Story taps make short hops and holds retain full jump height")
	check(rider.rider_anim.current_animation == "idle" and rider.rider_anim.speed_scale>0,"Story returns to ordinary idle after landing")
	print("STORY_MOTION HEIGHT tap=",tap.height," held=",held.height)
	release(); driver.rider = null; rider.free(); driver.free(); floor.free()
	print("STORY_MOTION RESULT ",checks," checks ",failures," failures")
	quit(1 if failures else 0)
