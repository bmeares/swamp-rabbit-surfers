extends SceneTree
# Continuous real 30 Hz controller + solver, repeated wall/floor impacts.
# check_b88_ragdoll_stress.sh runs all three production cases without overrides.
const RAG=preload("res://party/physical_ragdoll.gd")
const DT:=1.0/30.0
class Driver extends Node:
 var rider: CharacterBody3D
 var observer
 func _physics_process(dt: float):
  if is_instance_valid(rider):rider._physics_process_body(dt)
  if observer:observer.observe()
var rider: CharacterBody3D
var driver: Driver
var checks:=0
var failures:=0
var trials: Array=[]
var trace: Array=[]
var recording:=false
var ccd:="default"
var attempts:=32
var variant:="baseline"
var reset_baseline:=0
var loose_joints:=false
var no_guidance:=false
var neck_loose:=false
var joint_priority:=1
var pin_joints:=false
var inertia_floor:=0.0
var equal_mass:=false
var generic_joints:=false
var wall_response:=false
var sweep_brace:=false
var collision:=KinematicCollision3D.new()
var falls:=false
var floor_dives:=false
var no_toy:=false
var slippery:=false
var soft_limits:=false
var stiff_except_head:=false
func _initialize():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--ccd="):ccd=arg.trim_prefix("--ccd=")
  if arg.begins_with("--attempts="):attempts=int(arg.trim_prefix("--attempts="))
  if arg.begins_with("--variant="):variant=arg.trim_prefix("--variant=")
  if arg=="--loose-joints":loose_joints=true
  if arg=="--no-guidance":no_guidance=true
  if arg=="--neck-loose":neck_loose=true
  if arg.begins_with("--priority="):joint_priority=int(arg.trim_prefix("--priority="))
  if arg=="--pin-joints":pin_joints=true
  if arg.begins_with("--inertia="):inertia_floor=float(arg.trim_prefix("--inertia="))
  if arg=="--equal-mass":equal_mass=true
  if arg=="--generic-joints":generic_joints=true
  if arg=="--wall-response":wall_response=true
  if arg=="--sweep-brace":sweep_brace=true
  if arg=="--falls":falls=true
  if arg=="--floor-dives":floor_dives=true
  if arg=="--no-toy":no_toy=true
  if arg=="--slippery":slippery=true
  if arg=="--soft-limits":soft_limits=true
  if arg=="--stiff-except-head":stiff_except_head=true
 Engine.physics_ticks_per_second=30;physics_interpolation=true;call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("RAG88_CONTACT ","PASS " if ok else "FAIL ",label," ",detail)
func step(count: int):
 for i in count:await physics_frame;await create_timer(0).timeout
func place(at: Vector3):
 Input.action_release("move_forward");rider.position=at;rider.velocity=Vector3.ZERO;rider.speed=0;rider.rotation=Vector3.ZERO;rider._dive_t=0;rider._dive_floor_time=-1;rider.knock_t=0;rider._contact_push=Vector2.ZERO;rider._bounce_air_control=false
 if RAG.find_pose(rider):RAG.find_pose(rider).reset_at_owner()
 await step(14)
func spans(pose: Node) -> float:
 var sk: Skeleton3D=pose.rig_maps[0].skeleton;var worst:=0.0
 for i in sk.get_bone_count():
  var parent:=sk.get_bone_parent(i)
  if parent<0:continue
  var expected:=sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(parent).origin)
  var length: float=(sk.global_transform*sk.get_bone_global_pose(i).origin).distance_to(sk.global_transform*sk.get_bone_global_pose(parent).origin)
  worst=maxf(worst,absf(length-expected))
 return worst
func observe():
 if not recording:return
 var pose: Node=RAG.find_pose(rider)
 if not pose:return
 if sweep_brace and pose.state!="upright":
  var corrections: Array[Vector3]=[]
  for body in pose.bodies:
   if body.test_move(body.global_transform,body.linear_velocity*DT,collision,.008):
    var normal:=collision.get_normal()
    if absf(normal.y)<.55:
     var correction: Vector3=normal*maxf(0,-collision.get_remainder().dot(normal)/DT)
     if correction.length()>.3 and corrections.all(func(c):return c.normalized().dot(normal)<.8):corrections.append(correction)
  for correction in corrections:
   for body in pose.bodies:body.apply_central_impulse(correction*body.mass)
 if wall_response and pose.state!="upright":
  var velocity:=Vector3.ZERO
  for body in pose.bodies:velocity+=body.linear_velocity
  velocity/=pose.bodies.size()
  var normals: Array[Vector3]=[]
  for body in pose.bodies:
   var direct:=PhysicsServer3D.body_get_direct_state(body.get_rid())
   for c in direct.get_contact_count():
    var normal:=direct.get_contact_local_normal(c)
    if absf(normal.y)<.55 and velocity.dot(normal)<-1 and normals.all(func(n):return n.dot(normal)<.8):normals.append(normal)
  for normal in normals:
   for body in pose.bodies:body.apply_central_impulse(normal*maxf(0,-velocity.dot(normal))*.9*body.mass)
 var worst:=0.0;var worst_index:=0
 for i in range(1,pose.records.size()):
  var record: Dictionary=pose.records[i]
  var error: float=(pose.bodies[record.parent].global_transform*record.anchor_a).distance_to(pose.bodies[i].global_transform*record.anchor_b)
  if error>worst:worst=error;worst_index=i
 if worst<.04 or pose.joint_resets>reset_baseline:return
 if trace.size()>=20:trace.pop_front()
 var record: Dictionary=pose.records[worst_index];var b: RigidBody3D=pose.bodies[worst_index];var a: RigidBody3D=pose.bodies[record.parent]
 trace.append({"tick":Engine.get_physics_frames(),"elapsed":pose.elapsed,"state":pose.state,"muscle":pose._muscle,"recover_left":pose._recover_left,"dive_t":rider._dive_t,"resets":pose.joint_resets-reset_baseline,"bone":record.bone,"joint_error":worst,"rider":rider.position,"rider_velocity":rider.velocity,"a_position":a.position,"b_position":b.position,"a_velocity":a.linear_velocity,"b_velocity":b.linear_velocity,"a_spin":a.angular_velocity,"b_spin":b.angular_velocity,"a_goal_relative":pose.targets[record.parent].origin-a.global_position,"b_goal_relative":pose.targets[worst_index].origin-b.global_position,"body_wall_contacts":b.wall_contacts,"body_floor_contacts":b.floor_contacts})
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var au:=root.get_node_or_null("Audio")
 if au:au.name="ContactMutedAudio"
 preload("res://player/feel_prefs.gd").set_reduce_motion(false)
 for spec in [[Vector3(140,1,140),Vector3(0,-.5,0)],[Vector3(12,3,.4),Vector3(0,1.5,-7)]]:
  var body:=StaticBody3D.new();var col:=CollisionShape3D.new();col.shape=BoxShape3D.new();col.shape.size=spec[0];body.add_child(col);root.add_child(body);body.position=spec[1]
 driver=Driver.new();root.add_child(driver)
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false);rider.party_stats={"hops":3,"bounce":true,"bounce_bump":true};driver.rider=rider;driver.observer=self
 var toy: Node3D=load("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");rider.add_child(toy)
 if no_toy:toy.free()
 await place(Vector3(0,.03,0))
 var pose: Node=RAG.find_pose(rider);var identities: Array=pose.bodies.map(func(b):return b.get_instance_id());var initial_resets: int=pose.joint_resets
 if equal_mass:
  for body in pose.bodies:body.mass=1.0
 if inertia_floor>0:
  for body in pose.bodies:body.inertia=Vector3.ONE*body.mass*inertia_floor
 if ccd!="default":
  for i in pose.bodies.size():pose.bodies[i].continuous_cd=ccd=="core" and i<3
 for i in pose.joints.size():
  var joint: Joint3D=pose.joints[i]
  joint.solver_priority=joint_priority
  if soft_limits and joint is ConeTwistJoint3D:joint.bias=.05;joint.relaxation=.7
  if stiff_except_head and joint is ConeTwistJoint3D and i!=1:joint.bias=.3;joint.relaxation=1.0
  if generic_joints and joint is ConeTwistJoint3D:
   var record: Dictionary=pose.records[i+1]
   var a: RigidBody3D=pose.bodies[record.parent];var b: RigidBody3D=pose.bodies[i+1]
   var frame: Basis=joint.global_basis
   var spans:=Vector3(joint.twist_span,joint.swing_span,joint.swing_span)
   var new_joint:=Generic6DOFJoint3D.new();pose.physics_root.add_child(new_joint)
   joint.free();joint=new_joint;pose.joints[i]=joint
   PhysicsServer3D.joint_make_generic_6dof(joint.get_rid(),a.get_rid(),Transform3D(a.global_basis.inverse()*frame,record.anchor_a),b.get_rid(),Transform3D(b.global_basis.inverse()*frame,record.anchor_b))
   for axis in 3:
    PhysicsServer3D.generic_6dof_joint_set_flag(joint.get_rid(),axis,int(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT),true)
    PhysicsServer3D.generic_6dof_joint_set_flag(joint.get_rid(),axis,int(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT),true)
    PhysicsServer3D.generic_6dof_joint_set_param(joint.get_rid(),axis,int(Generic6DOFJoint3D.PARAM_ANGULAR_LOWER_LIMIT),-spans[axis])
    PhysicsServer3D.generic_6dof_joint_set_param(joint.get_rid(),axis,int(Generic6DOFJoint3D.PARAM_ANGULAR_UPPER_LIMIT),spans[axis])
   PhysicsServer3D.joint_disable_collisions_between_bodies(joint.get_rid(),true)
  if pin_joints and joint is ConeTwistJoint3D:
   var record: Dictionary=pose.records[i+1]
   PhysicsServer3D.joint_make_pin(joint.get_rid(),pose.bodies[record.parent].get_rid(),record.anchor_a,pose.bodies[i+1].get_rid(),record.anchor_b)
   PhysicsServer3D.joint_disable_collisions_between_bodies(joint.get_rid(),true)
  if joint is ConeTwistJoint3D and (loose_joints or neck_loose and i==1):joint.swing_span=PI;joint.twist_span=PI
 var invalid_frames:=0;var max_span:=0.0;var total_contacts:=0
 var maximum_landed_height:=0.0;var maximum_landed_upward_speed:=0.0
 for attempt in attempts:
  await place(Vector3(-30+(attempt%5-2)*.45,9+(attempt%5),0) if falls else Vector3((attempt%5-2)*.45+(-30 if floor_dives else 0),.03,0));rider.rotation.y=(attempt%7-3)*.055
  if is_instance_valid(toy):toy.set_aim(Vector3(.35,.28,-1).normalized())
  if attempt%3==0 and is_instance_valid(toy):toy.fire(Vector3.FORWARD)
  if not falls:
   Input.action_press("move_forward");await step(9+attempt%5);Input.action_release("move_forward")
  var forward: Vector3=-rider.global_basis.z
  var before: int=pose.joint_resets;var contacts_before:=0
  for b in pose.bodies:contacts_before+=b.floor_contacts if falls or floor_dives else b.wall_contacts
  trace=[];recording=true;reset_baseline=pose.joint_resets
  if not falls:rider.dive(Vector2(forward.x,forward.z)*10)
  if slippery:
   for body in pose.bodies:body.physics_material_override.friction=.05
  if no_guidance:pose.diving=false
  var local_span:=0.0
  for tick in (120 if falls else 64):
   await step(1)
   if not pose.contacts_valid():invalid_frames+=1
   local_span=maxf(local_span,spans(pose))
   if falls and rider.grounded():
    for body in pose.bodies:
     maximum_landed_height=maxf(maximum_landed_height,body.global_position.y-rider.global_position.y)
     maximum_landed_upward_speed=maxf(maximum_landed_upward_speed,body.linear_velocity.y)
  recording=false
  var after_contacts:=0
  for b in pose.bodies:after_contacts+=b.floor_contacts if falls or floor_dives else b.wall_contacts
  total_contacts+=after_contacts-contacts_before;max_span=maxf(max_span,local_span)
  trials.append({"attempt":attempt,"trace":trace,"joint_resets":pose.joint_resets-before,"surface_contacts":after_contacts-contacts_before,"maximum_render_span_error_m":local_span,"recovered":pose.state=="upright" and rider._dive_t==0})
 check(total_contacts>attempts*2 and trials.all(func(row):return row.surface_contacts>0),"all repeated falls reach real rigid-limb floor contacts" if falls else "all repeated dives reach real rigid-limb floor contacts" if floor_dives else "all repeated dives reach real rigid-limb wall contacts",total_contacts)
 check(invalid_frames==0 and max_span<.18,"every post-physics rendered frame keeps connected limbs",{"invalid_frames":invalid_frames,"max_span_m":max_span})
 check(pose.joint_resets==initial_resets,"repeated impacts recover through the solver without safety stand-up resets",pose.joint_resets-initial_resets)
 check(trials.all(func(row):return row.recovered) and identities==pose.bodies.map(func(b):return b.get_instance_id()),"all repeated contacts recover and retain the same bodies")
 if falls:check(maximum_landed_height<2.5 and maximum_landed_upward_speed<12,"floor bracing settles within the standing body envelope without launching the rig",{"height_m":maximum_landed_height,"upward_mps":maximum_landed_upward_speed})
 var impact_peak: float=pose.peak_joint_error
 var normal_resets: int=pose.joint_resets-initial_resets
 var braces: int=pose.brace_events
 var queries: int=pose.brace_queries
 if is_instance_valid(toy):toy.free()
 await place(Vector3(-50,5,20));driver.set_physics_process(false)
 for speed in [14.0,38.0]:
  var start: int=pose.joint_resets
  for tick in 40:
   rider.position.x+=speed*DT;rider.velocity=Vector3(speed,0,0)
   await step(1)
  var arm: RigidBody3D=pose.bodies[4];arm.position+=Vector3.RIGHT*1.0
  check(not pose.contacts_valid(),"fresh contact validation rejects a separated forearm at"+str(speed)+"m/s")
  for tick in 40:
   rider.position.x+=speed*DT;rider.velocity=Vector3(speed,0,0)
   await step(1)
  check(pose.contacts_valid() and pose.joint_resets==start+1 and pose.bodies[0].linear_velocity.x>speed*.8,"a moving guard repair preserves momentum and does not chain-reset at"+str(speed)+"m/s",{"resets":pose.joint_resets-start,"body_mps":pose.bodies[0].linear_velocity.x})
 var report: Dictionary={"variant":variant,"falls":falls,"floor_dives":floor_dives,"held_toy":not no_toy,"ccd":ccd,"physics_hz":30,"checks":checks,"failures":failures,"trials":trials,"invalid_frames":invalid_frames,"maximum_render_span_error_m":max_span,"total_surface_contacts":total_contacts,"total_wall_contacts":0 if falls or floor_dives else total_contacts,"maximum_landed_height_m":maximum_landed_height,"maximum_landed_upward_mps":maximum_landed_upward_speed,"normal_joint_resets":normal_resets,"normal_peak_anchor_error_m":impact_peak,"brace_queries":queries,"brace_events":braces,"peak_joint_error_m":pose.peak_joint_error}
 rider.free();await process_frame;await process_frame
 FileAccess.open("res://../build/b88/ragdoll/contact-stress-"+variant+".json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("RAG88_CONTACT_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
