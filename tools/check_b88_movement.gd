extends SceneTree
# Actual capsule movement, input edges, real wardrobe rigs and bounded contact.
# tools/run_check.sh --fps check_b88_movement
var rider: CharacterBody3D
var checks:=0
var failures:=0
var evidence: Array=[]
var timings: Dictionary={}
var negative:=false
const DT:=1.0/60.0

func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label})
 print("MOVE88 ","PASS " if ok else "FAIL ",label)
func box(size: Vector3,at: Vector3,pad:=false):
 var node:=StaticBody3D.new();var shape:=CollisionShape3D.new()
 shape.shape=BoxShape3D.new();shape.shape.size=size;node.position=at;node.add_child(shape)
 if pad:node.set_meta("party_trampoline",true)
 root.add_child(node)
func release():
 for action in ["move_forward","move_back","move_left","move_right","jump","sprint","gear","cycle_mode"]:Input.action_release(action)
func step(count:=1):
 for i in count:
  await physics_frame
  rider._physics_process_body(DT)
func place(at: Vector3,mode:="walk"):
 release()
 for name_value in ["PartyDivePose","PartyBonkPose"]:
  var pose: Node=rider.get_node_or_null(name_value)
  if pose:pose.finish()
 rider._dive_t=0;rider._dive_floor_time=-1;rider.knock_t=0;rider._contact_push=Vector2.ZERO;rider._bounce_air_control=false;rider._bounce_window=0;rider._bounce_press_age=99
 rider.party_stats={};rider.mode=mode;rider.rotation=Vector3.ZERO;rider.velocity=Vector3.ZERO;rider.speed=0;rider.air_hops_used=0;rider.air_hops_max=0;rider.position=at
 await step(3)

func run():
 negative="--negative=locked-dive" in OS.get_cmdline_user_args()
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var au:=root.get_node_or_null("Audio")
 if au:au.name="MovementMutedAudio"
 var feel:=load("res://player/feel_prefs.gd")
 feel.set_reduce_motion(false);feel.set_first_person(false);feel.set_sprint_toggle(false)
 box(Vector3(200,1,200),Vector3(0,-.5,0))
 box(Vector3(.5,8,12),Vector3(4.25,4,0))
 box(Vector3(10,.4,10),Vector3(20,1.8,0),true)
 rider=load("res://../tools/fixtures/b88_locked_dive.gd").new() if negative else load("res://player/player.gd").new()
 rider.name="1";root.add_child(rider);rider.set_physics_process(false)
 await place(Vector3(0,.03,20));await step(5)
 check(rider.grounded(),"real capsule settles on the test floor")
 rider.dive(Vector2(0,-10));await step(8)
 Input.action_press("move_right");await step(20);release()
 check(rider.position.x>.55 and rider._dive_push.x>2.5,"held right bends the physical dive trajectory without losing forward travel")
 check(rider._dive_push.length()<=13.001 and rider.position.z<17,"steering cannot manufacture speed and the leap carries useful momentum")
 timings.steering={"seconds":28.0/60.0,"right_m":rider.position.x,"forward_m":20-rider.position.z,"speed_mps":rider._dive_push.length()}
 if negative:
  print("MOVE88_NEGATIVE_RESULT ",failures," detected failures");rider.free();quit(1 if failures else 0);return
 for i in 100:
  await step()
  if rider._dive_floor_time>=0 and not timings.has("touchdown_seconds"):timings.touchdown_seconds=(29.0+i)/60.0
  if rider._dive_t==0 and not timings.has("control_return_seconds"):timings.control_return_seconds=(29.0+i)/60.0
 check(rider._dive_t==0 and rider.get_node_or_null("PartyDivePose")==null and rider.visual.visible,"a normal dive slides to contact and restores its original live rig")
 check(float(timings.get("control_return_seconds",99))-float(timings.get("touchdown_seconds",0))<.51,"natural slide returns control within half a second of physical contact")
 await place(Vector3(0,.03,0))
 rider.dive(Vector2(13,0));var furthest:=0.0;var reflected:=false
 for i in 65:
  await step();furthest=maxf(furthest,rider.position.x);reflected=reflected or rider._dive_push.x<-.5
 check(furthest<3.72 and reflected,"a real wall sweep reflects the dive without clipping through the collider")
 check(rider.position.is_finite() and rider.velocity.is_finite(),"collision response remains finite")
 await place(Vector3(-12,.03,15));rider.dive(Vector2(0,-10))
 for i in 100:
  await step()
  if rider._dive_floor_time>=.12:
   timings.jump_recovery_seconds=(i+2.0)/60.0
   break
 check(rider.grounded() and rider._dive_t>0,"contact opens a short controllable slide phase")
 Input.action_press("jump");await step();Input.action_release("jump")
 check(rider._dive_t==0 and rider.velocity.y>4,"Jump exits a landed slide immediately into a recovery hop")
 await step(18)
 check(rider.visual.visible and rider.get_node_or_null("PartyDivePose")==null,"recovery blends back once and leaves no duplicate character")
 await place(Vector3(-12,.03,15));rider.dive(Vector2(0,-10))
 for i in 100:
  await step()
  if rider._dive_floor_time>=.05:break
 Input.action_press("jump");await step();Input.action_release("jump");await step(4)
 check(rider._dive_t==0 and rider.velocity.y>3.5,"an early slide-recovery tap is buffered instead of being lost")
 await place(Vector3(-20,12,20));rider.dive(Vector2(0,-10));await step(105)
 check(rider._dive_t==0 and rider.position.y>0,"a high dive returns control while still falling instead of trapping the player")
 await place(Vector3(-25,.03,20));rider.dive(Vector2(0,-10));await step(10)
 var pose: Node=rider.get_node("PartyDivePose");pose.set_process(false)
 var dive_rig: Skeleton3D=pose.skeletons[0]
 check(dive_rig.get_bone_global_pose(dive_rig.find_bone("hand.L")).origin.y>dive_rig.get_bone_global_pose(dive_rig.find_bone("spine")).origin.y+.1 and dive_rig.get_bone_global_pose(dive_rig.find_bone("foot.R")).origin.z>dive_rig.get_bone_global_pose(dive_rig.find_bone("shin.R")).origin.z+.1,"actual dive rig reaches forward and bends its knees instead of becoming a rigid plank")
 for i in 60:pose.impact(Vector3.RIGHT,100);pose._process(.12)
 check(pose.transform.is_finite() and absf(pose.rotation.z)<=.281,"repeated collision impulses and low-rate frames keep secondary motion bounded")
 feel.set_reduce_motion(true);pose._process(.02)
 check(absf(pose.rotation.z)<.00001,"Reduced Motion removes dive roll while retaining the readable belly pose")
 pose.finish();rider._dive_t=0;feel.set_reduce_motion(false)

 await place(Vector3(20,2.85,0));rider.party_stats={"bounce":true,"hops":3};rider.air_hops_max=3;rider.velocity.y=-5
 Input.action_press("jump");await step();Input.action_release("jump")
 check(rider.velocity.y<0 and rider.air_hops_used==0 and rider.party_bounce_intent(),"a descending press over a marked membrane reserves a pump instead of spending an air hop")
 var pumped: bool=rider.trampoline_bounce(19)
 check(pumped and is_equal_approx(rider.velocity.y,21.47) and rider.air_hops_used==0,"timed contact adds bounded height and refreshes the normal hop budget")
 var serial: int=rider.bounce_pump_serial
 check(not rider.party_bounce_intent() and not rider._pump_trampoline_jump() and rider.bounce_pump_serial==serial,"the timing press is consumed once")
 await place(Vector3(-10,.03,-20));rider.party_stats={"bounce":true,"hops":3};rider.air_hops_max=3
 check(not rider.trampoline_bounce(19) and is_equal_approx(rider.velocity.y,19),"automatic baseline bounce needs no input")
 await step(2);Input.action_press("jump");await step();Input.action_release("jump")
 check(rider.velocity.y>20 and rider.air_hops_used==0 and rider.bounce_pump_serial==serial+1,"a press just after contact pumps the bounce without charging an air hop")
 await step(10);Input.action_press("jump");await step();Input.action_release("jump")
 check(rider.air_hops_used==1,"later airborne presses retain the ordinary air-hop behavior")
 await place(Vector3(-10,4,-20));rider.party_stats={"bounce":true,"hops":3};rider.air_hops_max=3;rider.velocity.y=-5
 Input.action_press("jump");await step();Input.action_release("jump")
 check(rider.air_hops_used==1 and rider.velocity.y>0,"descending away from marked trampolines keeps immediate air hops")
 rider._bounce_press_age=.181;rider._bounce_window=0
 check(not rider.trampoline_bounce(19),"an expired timing press does not gain a bonus")
 var remote: Node3D=load("res://player/player.gd").new();remote.name="2";root.add_child(remote);remote.set_physics_process(false)
 var at:=remote.position;var vel: Vector3=remote.velocity
 check(not remote.trampoline_bounce(19) and remote.position==at and remote.velocity==vel,"a remote effect never steals capsule movement authority")
 remote.motion_hint=Vector2(0,1);remote._animate(DT);remote._post_visual(DT)
 check(remote.rider_anim.current_animation=="idle","replicated grounded state presents a standing co-op guest instead of a falling pose")
 remote.free()

 await place(Vector3(-30,.03,-20),"bike")
 var contact_script: Script=load("res://player/contact_pose.gd")
 var motion: Node=rider.get_node("BodyMotion");motion.sync(DT)
 var sk: Skeleton3D=rider.rider_skel;sk.reset_bone_poses()
 var modifier: SkeletonModifier3D=motion.modifiers[0]
 var foot_before:=sk.get_bone_global_pose(sk.find_bone("foot.L"))
 var hand_before:=sk.get_bone_global_pose(sk.find_bone("hand.L"))
 var hip_before:=sk.get_bone_global_pose(sk.find_bone("hips"))
 var knee_before:=sk.get_bone_global_pose(sk.find_bone("shin.L"))
 var upper_length:=sk.get_bone_global_pose(sk.find_bone("thigh.L")).origin.distance_to(knee_before.origin)
 var lower_length:=knee_before.origin.distance_to(foot_before.origin)
 contact_script.apply(sk,modifier.indices,modifier.scale_value,0,.8,0,true,.06)
 check(sk.get_bone_global_pose(sk.find_bone("hips")).origin.y<hip_before.origin.y-.06,"landing compression visibly lowers the real hips")
 check(sk.get_bone_global_pose(sk.find_bone("foot.L")).origin.distance_to(foot_before.origin)<.001 and sk.get_bone_global_pose(sk.find_bone("hand.L")).origin.distance_to(hand_before.origin)<.001,"contact keeps soles and grips planted while knees and elbows bend")
 var knee_after:=sk.get_bone_global_pose(sk.find_bone("shin.L"))
 check(absf(sk.get_bone_global_pose(sk.find_bone("thigh.L")).origin.distance_to(knee_after.origin)-upper_length)<.002 and absf(knee_after.origin.distance_to(sk.get_bone_global_pose(sk.find_bone("foot.L")).origin)-lower_length)<.002,"contact IK preserves the actual character's limb lengths")
 rider.party_stats={"racing":true};motion.sync(DT)
 check(motion.modifiers.is_empty(),"ordinary body motion relinquishes all modifiers to Cup riding")
 rider.party_stats={};feel.set_reduce_motion(true);motion.sync(DT)
 check(motion.modifiers.is_empty(),"Reduced Motion owns no body modifier callbacks")
 feel.set_reduce_motion(false);motion.sync(DT)
 check(motion.modifiers.size()==2,"ordinary traversal reuses the two live wardrobe rigs after preferences change")
 modifier=motion.modifiers[0]
 var samples:=600;var started:=Time.get_ticks_usec()
 for i in samples:motion.sync(DT)
 print("MOVE88_SYNC_US ",float(Time.get_ticks_usec()-started)/samples)
 sk.reset_bone_poses();started=Time.get_ticks_usec()
 for i in samples:
  sk.reset_bone_poses();contact_script.apply(sk,modifier.indices,modifier.scale_value,0,.7,0,true,.04)
 print("MOVE88_CONTACT_US ",float(Time.get_ticks_usec()-started)/samples)
 print("MOVE88_TIMINGS ",JSON.stringify(timings))
 release();rider.free();await process_frame
 FileAccess.open("user://movement88.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence,"timings":timings},"  "))
 print("MOVE88_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
