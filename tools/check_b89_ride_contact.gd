extends SceneTree
# Production 30 Hz source targets, actual jointed limbs and constrained vehicle
# controls; no manual pose stepping while a render capture is waiting.
var player_script: Script
const PHYSICAL=preload("res://party/physical_ragdoll.gd")
const RULES=preload("res://party/vehicle_rules.gd")
var rider: CharacterBody3D
var output:=""
var rows: Array=[]
var checks:=0
var failures:=0
var camera: Camera3D
var rendered:=false
var captures: Array=[]
var upright: Dictionary={}
class Driver extends Node:
 var actor: CharacterBody3D
 func _physics_process(dt: float):
  if is_instance_valid(actor):actor._physics_process_body(dt)
func _initialize():
 Engine.physics_ticks_per_second=30
 physics_interpolation=true
 call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("RIDE89 ","PASS " if ok else "FAIL ",label)
func step(ticks: int):
 var until:=Engine.get_physics_frames()+ticks
 while Engine.get_physics_frames()<until:await physics_frame
func point(bone: String,source:=false) -> Vector3:
 var p:=PHYSICAL.find_pose(rider)
 var sk: Skeleton3D=rider.rider_skel
 var i:=sk.find_bone(bone)
 var pose: Transform3D=sk.global_transform*p.physics_poses[i] if source else p.bone_world_transform(sk,bone)
 var offset:=Vector3(0,-.12,-.10) if bone.begins_with("foot") else Vector3.ZERO
 return pose.origin+pose.basis*sk.get_bone_global_rest(i).basis.inverse()*offset
func metrics() -> Dictionary:
 var p:=PHYSICAL.find_pose(rider)
 var sk: Skeleton3D=rider.rider_skel
 var errors:={"hand.L":0.0,"hand.R":0.0,"foot.L":0.0,"foot.R":0.0}
 for bone in errors:errors[bone]=point(bone).distance_to(point(bone,true))
 var contact_errors: Dictionary={};var source_contact: Dictionary={}
 var source_span_error:=0.0
 for side in ["L","R"]:
  for pair in [["upper_arm.","forearm."],["forearm.","hand."],["thigh.","shin."],["shin.","foot."]]:
   var a:=sk.find_bone(pair[0]+side);var b:=sk.find_bone(pair[1]+side)
   var expected: float=sk.get_bone_global_rest(a).origin.distance_to(sk.get_bone_global_rest(b).origin)
   source_span_error=maxf(source_span_error,absf(p.physics_poses[a].origin.distance_to(p.physics_poses[b].origin)-expected))
 for side in ["L","R"]:
  var sign:=1.0 if side=="L" else -1.0
  var hand_i:=sk.find_bone("hand."+side)
  var hand: Transform3D=p.render_bone_world_transform(sk,"hand."+side)
  var source_hand: Transform3D=sk.global_transform*p.physics_poses[hand_i]
  var grip: Vector3
  if rider.mode in ["scooter","bmx"]:
   for mesh in p.copy.get_node("NewRide").get_children():
    if str(mesh.name).begins_with("Grip") and mesh.position.x*sign>0:grip=mesh.global_position;break
  else:
   var vehicle: Skeleton3D=p.vehicle_rigs[0][1];var i:=vehicle.find_bone("handlebar");var rest:=vehicle.get_bone_global_rest(i)
   grip=vehicle.global_transform*vehicle.get_bone_global_pose(i)*rest.affine_inverse()*(rest.origin+Vector3(sign*.265,.14,-.04))
  contact_errors["palm."+side]=(hand.origin+hand.basis.y*.045).distance_to(grip)
  source_contact["palm."+side]=(source_hand.origin+source_hand.basis.y*.045).distance_to(grip)
  if rider.mode!="scooter":
   var pedal: Vector3
   if rider.mode=="bmx":
    for mesh in p.copy.get_node("NewRide/RideCrank").get_children():
     if str(mesh.name).begins_with("Pedal") and mesh.position.x*sign>0:pedal=mesh.global_position+mesh.global_basis.y*mesh.mesh.size.y*.5;break
   else:
    var vehicle: Skeleton3D=p.vehicle_rigs[0][1];var i:=vehicle.find_bone("crank");var rest:=vehicle.get_bone_global_rest(i)
    pedal=vehicle.global_transform*vehicle.get_bone_global_pose(i)*rest.affine_inverse()*(rest.origin+Vector3(.06+sign*.145,sign*.165,0))+p.copy.global_basis.y*.01
   var foot: Transform3D=p.render_bone_world_transform(sk,"foot."+side)
   var sole: Vector3=foot.origin+foot.basis*sk.get_bone_global_rest(sk.find_bone("foot."+side)).basis.inverse()*Vector3(0,-.12,-.10)
   contact_errors["sole."+side]=sole.distance_to(pedal)
 var right_sole_y: float=p.copy.to_local(point("foot.R")).y
 return {"source_error":errors,"contact_error":contact_errors,"source_contact":source_contact,"source_span_error":source_span_error,"right_sole_y":right_sole_y,"resets":p.joint_resets,"drift_resets":p.drift_resets,"joint_error":p.peak_joint_error,"bodies":p.bodies.size(),"state":p.state}
func capture(label: String):
 if not rendered:return
 var at:=rider.get_global_transform_interpolated().origin
 camera.position=at+rider.global_basis*Vector3(-3.3 if rider.mode=="scooter" else 3.3,1.55,2.0);camera.look_at(at+Vector3(0,.95,-.08))
 camera.make_current()
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(output.path_join(label+".png"));captures.append(label)
func run():
 player_script=load("res://player/player.gd")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if output=="":output=ProjectSettings.globalize_path("res://../build/b89/movement")
 DirAccess.make_dir_recursive_absolute(output)
 rendered=DisplayServer.get_name()!="headless"
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true)
 if rendered:
  root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
  var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("25383c");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("c2d0db");environment.environment.ambient_light_energy=.65;root.add_child(environment)
  var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-35,0);sun.light_color=Color("fff0cd");sun.light_energy=1.3;sun.shadow_enabled=true;root.add_child(sun)
  camera=Camera3D.new();camera.fov=40;camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF;root.add_child(camera);camera.make_current()
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(2000,1,2000);shape.position.y=-.5;floor.add_child(shape);root.add_child(floor)
 if rendered:
  var mesh:=MeshInstance3D.new();mesh.mesh=BoxMesh.new();mesh.mesh.size=Vector3(2000,1,2000);mesh.position.y=-.5;var material:=StandardMaterial3D.new();material.albedo_color=Color("7b998c");material.roughness=.9;mesh.material_override=material;floor.add_child(mesh)
 var driver:=Driver.new();root.add_child(driver)
 for build in ["male","female"]:
  for vehicle in ["scooter","bmx","bike","ebike","cargo_bike","trishaw"]:
   rider=player_script.new();rider.name="1";rider.appearance=rider.normalize({"build":build,"outfit":"casual"});rider.mode=vehicle;root.add_child(rider);rider.set_physics_process(false);rider.party_stats=RULES.race_profile(vehicle);driver.actor=rider
   await step(45)
   await capture(build+"-"+vehicle+"-idle")
   var states:={"idle":metrics()}
   Input.action_press("move_forward");await step(50)
   var samples: Array=[]
   for i in 30:
    await step(1);await process_frame;samples.append(metrics())
    if vehicle in ["bmx","scooter"] and i in [0,8,16,24]:await capture(build+"-"+vehicle+"-drive-"+str(i))
   states.drive=samples
   Input.action_press("move_right");await step(24);states.turn=metrics();Input.action_release("move_right");Input.action_release("move_forward")
   await capture(build+"-"+vehicle+"-turn")
   await step(3)
   var coast_phase: float=rider._cycle_phase
   await step(32);states.coast=metrics()
   await capture(build+"-"+vehicle+"-coast")
   if vehicle!="scooter":
    check(absf(wrapf(rider._cycle_phase-coast_phase,-PI,PI))<.0001,build+" "+vehicle+" freewheel holds the last pedal position while coasting")
    # physics_frame fires before the Driver callback. Finish that coast tick
    # before pressing throttle, so the first sample covers one actual update.
    await process_frame
    var previous: float=rider._cycle_phase;var peak_step:=0.0;var previous_tick:=Engine.get_physics_frames()
    var resume_samples: Array=[]
    Input.action_press("move_forward")
    for tick in 3:
     await step(1);await process_frame
     var ticks:=maxi(1,Engine.get_physics_frames()-previous_tick)
     var change:=absf(wrapf(rider._cycle_phase-previous,-PI,PI))
     peak_step=maxf(peak_step,change/ticks);previous=rider._cycle_phase;previous_tick=Engine.get_physics_frames()
     resume_samples.append({"ticks":ticks,"angle_change":change})
    Input.action_release("move_forward")
    states.resume=resume_samples
    check(peak_step>.01 and peak_step<.40,build+" "+vehicle+" resumes pedaling continuously from the coast angle")
   var p:=PHYSICAL.find_pose(rider)
   check(p.bodies.size()==11 and p.joints.size()==10,build+" "+vehicle+" keeps the complete physical rig")
   check(p.joint_resets==0 and p.drift_resets==0,build+" "+vehicle+" rides, turns and coasts without a pose reset")
   check(p.contacts_valid(),build+" "+vehicle+" retains finite connected scoring geometry")
   check(states.idle.contact_error.values().all(func(v):return v<.05),build+" "+vehicle+" settles palms and soles within five centimetres of the actual controls")
   check(samples.all(func(sample):return sample.source_span_error<.002),build+" "+vehicle+" solves control targets without stretching arm or leg segments")
   check(samples.all(func(sample):return sample.contact_error.values().all(func(v):return v<.10)),build+" "+vehicle+" follows its grips and pedal mechanism through a full driving cycle")
   if vehicle=="scooter":
    var low:=10.0;var high:=-10.0
    for sample: Dictionary in samples:low=minf(low,sample.right_sole_y);high=maxf(high,sample.right_sole_y)
    check(high-low>.16 and low<.09,build+" scooter makes a visible pavement push and lifted recovery")
   rows.append({"build":build,"vehicle":vehicle,"states":states})
   rider.free();driver.actor=null;await step(1)
 rider=player_script.new();rider.name="1";rider.appearance=rider.normalize({"build":"male","outfit":"casual"});root.add_child(rider);rider.set_physics_process(false);rider.party_stats={"hops":3};driver.actor=rider
 await step(45)
 var p:=PHYSICAL.find_pose(rider)
 var hip: Transform3D=p.bone_world_transform(rider.rider_skel,"hips");var head: Transform3D=p.bone_world_transform(rider.rider_skel,"head")
 upright={"torso_angle_deg":rad_to_deg((head.origin-hip.origin).angle_to(Vector3.UP)),"left_sole_y":point("foot.L").y,"right_sole_y":point("foot.R").y}
 check(upright.torso_angle_deg<5 and absf(upright.left_sole_y)<.04 and absf(upright.right_sole_y)<.04,"settled upright body is vertical with both soles on the floor")
 await capture("walk-upright")
 rider.dive(Vector2(0,-9));await step(8);await capture("walk-dive-air");await step(16);await capture("walk-dive-contact");await step(48);await capture("walk-recovered")
 check(p.state=="upright" and p.joint_resets==0 and p.drift_resets==0 and p.contacts_valid(),"actual dive, contact and recovery retain the same connected physical body")
 rider.free();driver.actor=null
 FileAccess.open(output.path_join("contact.json"),FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"cases":rows,"upright":upright,"rendered":rendered,"captures":captures},"  "))
 print("RIDE89_RESULT ",checks-failures,"/",checks)
 quit(int(failures>0))
