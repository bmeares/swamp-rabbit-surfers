extends SceneTree
# Actual nine Cup profiles, current animated targets and solved physical limbs.
var rider: CharacterBody3D
var checks:=0
var failures:=0
var measurements: Array=[]
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("RAG88_RIDES ","PASS " if ok else "FAIL ",label)
func step(count: int):
 for i in count:await physics_frame;rider._physics_process_body(1.0/60)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(200,1,200);shape.position.y=-.5;floor.add_child(shape);root.add_child(floor)
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false)
 var rules: Script=load("res://party/vehicle_rules.gd");var helper: Script=load("res://party/physical_ragdoll.gd")
 for vehicle in rules.RACE_CHOICES:
  var profile: Dictionary=rules.race_profile(vehicle)
  rider.mode=profile.mode;rider.party_stats=profile;rider.position=Vector3(0,.03,0);rider.velocity=Vector3.ZERO;rider.speed=0;rider.rotation=Vector3.ZERO
  await step(12);Input.action_press("move_forward");await step(60)
  var pose: Node=helper.find_pose(rider);var maxima: Dictionary={"hand.L":0.0,"hand.R":0.0,"foot.L":0.0,"foot.R":0.0};var finite:=true;var boot_error:=0.0;var wheel_change:=0.0;var deltas: Dictionary={};var solved_offsets: Dictionary={};var peak_spin:=0.0;var peak_goal_spin:=0.0
  for bone in maxima:deltas[bone]=Vector3.ZERO
  var wheel_before: Array=[]
  for pair: Array in pose.vehicle_rigs:
   for i in pair[1].get_bone_count():wheel_before.append(pair[1].get_bone_pose_rotation(i))
  for i in 60:
   await step(1)
   await create_timer(0).timeout
   pose._process(0)
   for b in pose.bodies:peak_spin=maxf(peak_spin,b.angular_velocity.length())
   for v in pose.target_spins:peak_goal_spin=maxf(peak_goal_spin,v.length())
   for name_value in maxima:
    var index: int=rider.rider_skel.find_bone(name_value)
    var goal: Vector3=rider.rider_skel.global_transform*pose.physics_poses[index].origin
    var solved: Transform3D=pose.bone_world_transform(rider.rider_skel,name_value)
    maxima[name_value]=maxf(maxima[name_value],goal.distance_to(solved.origin));finite=finite and solved.is_finite()
    deltas[name_value]+=solved.origin-goal
   if profile.mode=="skates":
    for j in mini(pose.rig_maps.size(),pose.vehicle_rigs.size()):
     var sk: Skeleton3D=pose.rig_maps[j].skeleton;var vs: Skeleton3D=pose.vehicle_rigs[j][1]
     for foot in ["foot.L","foot.R"]:
      var ri:=sk.find_bone(foot);var vi:=vs.find_bone(foot)
      var desired: Transform3D=sk.global_transform*sk.get_bone_global_pose(ri)*sk.get_bone_global_rest(ri).affine_inverse()*rider.skate_fit(1.0 if foot=="foot.L" else -1.0)*vs.get_bone_global_rest(vi)
      var actual:=vs.global_transform*vs.get_bone_global_pose(vi)
      boot_error=maxf(boot_error,actual.origin.distance_to(desired.origin))
  var k:=0
  for pair: Array in pose.vehicle_rigs:
   for i in pair[1].get_bone_count():wheel_change=maxf(wheel_change,wheel_before[k].angle_to(pair[1].get_bone_pose_rotation(i)));k+=1
  check(finite and rider.speed>1 and pose.bodies.size()==11,vehicle+" rides with the full finite physical character")
  check(pose.joint_resets==0,vehicle+" remains stable without repeatedly resetting its joints")
  if profile.mode=="skates":check(boot_error<.002,"every skate vehicle rig remains fitted to the actual simulated feet")
  elif not pose.vehicle_rigs.is_empty():check(wheel_change>.02,vehicle+" wheel/pedal skeleton continues animating under the physical rider")
  for bone in deltas:deltas[bone]=str(deltas[bone]/60.0)
  for k_body in pose.bodies.size():solved_offsets[pose.records[k_body].bone]=str(pose.bodies[k_body].global_position-pose.targets[k_body].origin)
  var knee_angles: Dictionary={}
  for side in ["L","R"]:
   var upper: Transform3D=pose.physics_poses[rider.rider_skel.find_bone("thigh."+side)];var lower: Transform3D=pose.physics_poses[rider.rider_skel.find_bone("shin."+side)];var foot: Transform3D=pose.physics_poses[rider.rider_skel.find_bone("foot."+side)]
   var up_solved: Transform3D=pose.bone_world_transform(rider.rider_skel,"thigh."+side);var low_solved: Transform3D=pose.bone_world_transform(rider.rider_skel,"shin."+side);var foot_solved: Transform3D=pose.bone_world_transform(rider.rider_skel,"foot."+side)
   knee_angles[side]={"target":(lower.origin-upper.origin).signed_angle_to(foot.origin-lower.origin,Vector3.RIGHT),"solved":(low_solved.origin-up_solved.origin).signed_angle_to(foot_solved.origin-low_solved.origin,rider.global_basis.x)}
  measurements.append({"vehicle":vehicle,"max_target_error_m":maxima,"mean_solved_minus_target_m":deltas,"last_body_minus_target_m":solved_offsets,"knee_angles":knee_angles,"boot_fit_error_m":boot_error,"wheel_change_rad":wheel_change,"peak_spin_rad_s":peak_spin,"peak_goal_spin_rad_s":peak_goal_spin,"joint_resets":pose.joint_resets,"peak_joint_error_m":pose.peak_joint_error})
  Input.action_release("move_forward")
 rider.party_stats={};helper.sync(rider);rider.free();await process_frame
 print("RAG88_RIDES_METRICS ",JSON.stringify(measurements));print("RAG88_RIDES_RESULT ",checks-failures,"/",checks)
 FileAccess.open("res://../build/b88/ragdoll/rides.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"measurements":measurements},"  "))
 quit(int(failures>0))
