extends SceneTree
# ARCHIVED b93: its crown-attachment capture needs crown_follower.gd and playground_games.head_transform (Crown Chase, deleted in b93); ragdoll behaviour is asserted by check_b88_ragdoll, check_b88_ragdoll_30, check_b88_ragdoll_contacts
var player_script: Script
var rider: CharacterBody3D
var actors: Array[CharacterBody3D]=[]
var camera: Camera3D
var toy: Node3D
var output:=""
var frames_saved:=0
var bmx_frames:=0
var frame_times: Array=[]
var bmx_times: Array=[]
var captures: Array=[]
var report: Dictionary={"checks":[],"grips":[],"captures":[]}
var failures:=0
var badges: Array=[]
var bumper: Node3D
var crown: Node3D
class BouncePreview extends Node:
 var state: Dictionary={"kind":"platform_climb","roster":{"1":{}},"elapsed":0.0}
 func team_of(_id: String) -> int:return 0
class CrownPreview extends Node:
 var rider: Node3D
 var state: Dictionary={"kind":"crown_chase","playground":{"holder":"1"}}
 func _riders() -> Dictionary:return {"1":rider}
 func _game_module() -> Script:return preload("res://party/playground_games.gd")
class Driver extends Node:
 var actors: Array[CharacterBody3D]=[]
 var badges: Array=[]
 var ticks:=0
 var reset_counts: Dictionary={}
 var drift_counts: Dictionary={}
 var teleport_counts: Dictionary={}
 var reset_events: Array=[]
 var joint_peak:=0.0
 func _physics_process(dt: float):
  ticks+=1
  for actor in actors:
   actor._physics_process_body(dt)
   var pose: Node=load("res://party/physical_ragdoll.gd").find_pose(actor)
   if pose and pose.get("joint_resets")!=null:
    if pose.joint_resets>int(reset_counts.get(pose.get_instance_id(),0)):
     reset_events.append({"tick":Engine.get_physics_frames(),"rider":str(actor.name),"mode":actor.mode,"count":pose.joint_resets,"peak_anchor_separation_m":pose.peak_joint_error})
    reset_counts[pose.get_instance_id()]=pose.joint_resets
    drift_counts[pose.get_instance_id()]=pose.drift_resets
    teleport_counts[pose.get_instance_id()]=pose.teleport_resets
    joint_peak=maxf(joint_peak,pose.peak_joint_error)
  for pair: Array in badges:pair[0].sync(pair[1])
const PHYSICS_HZ:=30
const DT:=1.0/PHYSICS_HZ
func _initialize():
 Engine.physics_ticks_per_second=PHYSICS_HZ
 Engine.max_physics_steps_per_frame=3
 physics_interpolation=true
 var overlay:=OS.get_environment("SRS_RAGDOLL_OVERLAY")
 if overlay!="" and not ProjectSettings.load_resource_pack(overlay,true):quit(1);return
 call_deferred("run")
func check(ok: bool,label: String):
 print("RAG88_NATIVE ","PASS " if ok else "FAIL ",label);report.checks.append({"ok":ok,"label":label});failures+=int(not ok)
func physical(actor: Node) -> Node:return load("res://party/physical_ragdoll.gd").find_pose(actor)
func box(size: Vector3,at: Vector3,color: Color):
 var b:=StaticBody3D.new();var c:=CollisionShape3D.new();c.shape=BoxShape3D.new();c.shape.size=size;b.add_child(c)
 var mesh:=MeshInstance3D.new();mesh.mesh=BoxMesh.new();mesh.mesh.size=size;var mat:=StandardMaterial3D.new();mat.albedo_color=color;mat.roughness=.8;mesh.material_override=mat;b.add_child(mesh);root.add_child(b);b.position=at
func step(count: int,film:=false,side_view:=false):
 # Call sites describe the same elapsed durations as the original 60 Hz
 # sequence; the actual production solver now runs at the shipped 30 Hz.
 var until:=Engine.get_physics_frames()+int(ceil(count*PHYSICS_HZ/60.0))
 while Engine.get_physics_frames()<until:
  await physics_frame
  if film:
   camera.position=rider.position+(Vector3(4.0,1.65,.2) if side_view else Vector3(4.0,2.5,4.5));camera.look_at(rider.position+Vector3(0,.8,-.25));camera.make_current()
   await RenderingServer.frame_post_draw
   if side_view:
    bmx_times.append(Engine.get_physics_frames()*DT)
    root.get_texture().get_image().save_png(output.path_join("bmx-%04d.png"%bmx_frames));bmx_frames+=1
   else:
    frame_times.append(Engine.get_physics_frames()*DT)
    root.get_texture().get_image().save_png(output.path_join("frame-%04d.png"%frames_saved));frames_saved+=1
func capture(label: String):
 camera.make_current();await process_frame;await RenderingServer.frame_post_draw
 var path:=output.path_join(label+".png");var ok:=root.get_texture().get_image().save_png(path)==OK
 var p:=physical(rider)
 var record: Dictionary={"label":label,"path":path,"ok":ok,"capsule":str(rider.position),"state":p.state,"body_count":p.bodies.size()}
 if p.get("joint_resets")!=null:record.joint_resets=p.joint_resets;record.peak_joint_error_m=p.peak_joint_error
 var skin: Skeleton3D=p.rig_maps[0].skeleton;var raw_stretch:=0.0;var skin_stretch:=0.0;var span_rows: Array=[]
 for i in skin.get_bone_count():
  var parent:=skin.get_bone_parent(i)
  if parent<0:continue
  var bone:=skin.get_bone_name(i);var parent_name:=skin.get_bone_name(parent)
  var expected:=skin.get_bone_global_rest(i).origin.distance_to(skin.get_bone_global_rest(parent).origin)
  var raw: float=p.bone_world_transform(rider.rider_skel,bone).origin.distance_to(p.bone_world_transform(rider.rider_skel,parent_name).origin)
  var rendered: float=(skin.global_transform*skin.get_bone_global_pose(i).origin).distance_to(skin.global_transform*skin.get_bone_global_pose(parent).origin)
  raw_stretch=maxf(raw_stretch,absf(raw-expected));skin_stretch=maxf(skin_stretch,absf(rendered-expected))
  span_rows.append({"bone":bone,"expected":expected,"raw":raw,"skin":rendered})
 record.raw_span_error_m=raw_stretch;record.skin_span_error_m=skin_stretch;record.bone_spans=span_rows
 if is_instance_valid(bumper):
  var sk: Skeleton3D=p.rig_maps[0].skeleton;var hips:=sk.get_bone_global_pose(sk.find_bone("hips"))
  record.bumper_error_m=bumper.global_position.distance_to(sk.global_transform*(hips.origin-Vector3.UP*.03))
 if is_instance_valid(crown):
  var index:=skin.find_bone("head");var fit: Transform3D=skin.get_meta("kit_head_fit",Transform3D.IDENTITY)
  var expected: Vector3=skin.global_transform*skin.get_bone_global_pose(index)*skin.get_bone_global_rest(index).affine_inverse()*fit*Vector3(0,1.79,0)
  record.crown_error_m=crown.global_position.distance_to(expected)
 var badge_error:=0.0
 for i in 2:
  var side: String="L" if i==0 else "R";var index:=skin.find_bone("upper_arm."+side)
  var shoulder:=skin.get_bone_global_pose(index);var motion:=shoulder.basis*skin.get_bone_global_rest(index).basis.inverse()
  var expected: Vector3=skin.global_transform*(shoulder.origin+motion*Vector3(.10 if i==0 else -.10,-.075,.035))
  badge_error=maxf(badge_error,badges[0][0].mounts[i].global_position.distance_to(expected))
 record.badge_error_m=badge_error
 captures.append(record);print("RAG88_CAPTURE ",JSON.stringify(record))
func grip(label: String):
 var sk: Skeleton3D=physical(rider).rig_maps[0].skeleton
 var right: Vector3=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.R")).origin
 var left: Vector3=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L")).origin
 var hand: Script=load("res://party/held_blaster_pose.gd")
 var r:=right.distance_to(toy.to_global(hand.RIGHT_GRIP));var l:=left.distance_to(toy.to_global(hand.LEFT_GRIP))
 var aim:=toy.global_basis.orthonormalized().get_rotation_quaternion().angle_to(toy.aim_basis.get_rotation_quaternion())
 report.grips.append({"label":label,"right_m":r,"left_m":l,"aim_rad":aim})
 check(r<.03 and l<.11 and aim<.20,label+" rendered physical wrists meet the held blaster grips and its aimed direction")
func place(at: Vector3):
 for a in ["move_forward","move_right","jump"]:Input.action_release(a)
 rider.position=at;rider.velocity=Vector3.ZERO;rider.speed=0;rider.knock_t=0;rider._dive_t=0;rider.rotation=Vector3.ZERO
 if physical(rider):physical(rider).reset_at_owner()
 await step(5)
func verify_render_interpolation():
 # Observe real draw frames without PNG work. Distinguish limb interpolation
 # from merely interpolating the character's shared translation.
 var p:=physical(rider)
 if not p.has_method("render_bone_world_transform"):return
 Input.action_press("move_forward");await step(30)
 var last_tick:=-1;var last_raw:=Quaternion.IDENTITY;var last_render:=Quaternion.IDENTITY;var changes:=0;var samples: Array=[]
 var started:=Time.get_ticks_usec()
 for i in 90:
  camera.position=rider.get_global_transform_interpolated().origin+Vector3(4,2,4);camera.look_at(rider.get_global_transform_interpolated().origin+Vector3.UP)
  await RenderingServer.frame_post_draw
  var tick:=Engine.get_physics_frames()
  var raw: Quaternion=p.bone_world_transform(rider.rider_skel,"forearm.L").basis.orthonormalized().get_rotation_quaternion()
  var rendered: Quaternion=p.render_bone_world_transform(rider.rider_skel,"forearm.L").basis.orthonormalized().get_rotation_quaternion()
  var raw_delta:=raw.angle_to(last_raw);var render_delta:=rendered.angle_to(last_render)
  if tick==last_tick and raw_delta<.00001 and render_delta>.0001:changes+=1
  samples.append({"at_ms":float(Time.get_ticks_usec()-started)/1000,"physics_tick":tick,"fraction":Engine.get_physics_interpolation_fraction(),"raw_angle_delta":raw_delta,"render_angle_delta":render_delta})
  last_tick=tick;last_raw=raw;last_render=rendered
 Input.action_release("move_forward")
 report.interpolation={"same_tick_rotating_render_frames":changes,"samples":samples}
 check(changes>=8,"rendered limb rotations advance between fixed physics ticks while raw scoring transforms remain unchanged")
func run():
 player_script=load("res://player/player.gd")
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if output=="":output=ProjectSettings.globalize_path("user://ragdoll-native")
 DirAccess.make_dir_recursive_absolute(output)
 root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 AudioServer.set_bus_mute(0,true)
 var feel:=load("res://player/feel_prefs.gd");feel.set_reduce_motion(false);feel.set_first_person(false);feel.set_sprint_toggle(false)
 var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("25383c");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("c2d0db");environment.environment.ambient_light_energy=.65;environment.environment.tonemap_mode=Environment.TONE_MAPPER_FILMIC;root.add_child(environment)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-45,-35,0);sun.light_color=Color("fff0cd");sun.light_energy=1.3;sun.shadow_enabled=true;root.add_child(sun)
 var driver:=Driver.new();driver.actors=actors;driver.badges=badges;root.add_child(driver);var first_tick:=Engine.get_physics_frames()
 box(Vector3(100,1,100),Vector3(0,-.5,0),Color("7b998c"));box(Vector3(8,2,.4),Vector3(0,1,-7),Color("d7b66c"))
 box(Vector3(2,.3,3),Vector3(-5,.15,-1),Color("7994a4"))
 rider=player_script.new();rider.name="1";rider.appearance=rider.normalize({"build":"male","outfit":"flannel","gear":{"head":"party_hat_propeller"}});root.add_child(rider);rider.set_physics_process(false);rider.party_stats={"hops":3,"bounce":true,"bounce_bump":true};actors.append(rider)
 toy=load("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");rider.add_child(toy)
 var badge: Node3D=load("res://party/bounce_team_badge.gd").new();rider.add_child(badge);badge.setup(0);badges.append([badge,rider])
 var bounce:=BouncePreview.new();root.add_child(bounce)
 bumper=load("res://party/bounce_bumper.gd").new();rider.add_child(bumper);bumper.setup(bounce,rider,"1")
 var crown_preview:=CrownPreview.new();crown_preview.rider=rider;root.add_child(crown_preview)
 crown=load("res://party/crown_follower.gd").new();crown.party=crown_preview;root.add_child(crown)
 var gold:=StandardMaterial3D.new();gold.albedo_color=Color("e8c547")
 var rim:=MeshInstance3D.new();rim.mesh=TorusMesh.new();rim.mesh.inner_radius=.26;rim.mesh.outer_radius=.35;rim.material_override=gold;crown.add_child(rim)
 for i in 5:
  var peak:=MeshInstance3D.new();peak.mesh=PrismMesh.new();peak.mesh.size=Vector3(.14,.26,.12);peak.position=Vector3(cos(i*TAU/5)*.29,.13,sin(i*TAU/5)*.29);peak.material_override=gold;crown.add_child(peak)
 camera=Camera3D.new();camera.fov=43;camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF;root.add_child(camera)
 await place(Vector3.ZERO);await step(100)
 check(physical(rider)!=null and physical(rider).get("bodies")!=null and physical(rider).bodies.size()==11,"native renderer is showing the actual eleven-body active rig")
 if failures:quit(1);return
 camera.position=Vector3(-2.8,2,-4);camera.look_at(Vector3(0,1,-.1));await capture("01-upright-grip");grip("upright")
 toy.set_aim(Vector3(.35,.28,-1).normalized());await step(60);await capture("02-aim");grip("aim")
 toy.fire(Vector3.FORWARD);await step(6);await capture("03-recoil");grip("recoil")
 await step(60);grip("settled")
 Input.action_press("move_forward");await step(22,true);Input.action_release("move_forward");await capture("04-running")
 rider.dive(Vector2(0,-10));await step(12,true);await capture("05-dive-launch");await step(12,true);await capture("06-dive-air")
 await step(18,true);await capture("07-wall-contact");await step(24,true);await capture("08-floor-contact");await step(48,true);await capture("09-recovered");grip("recovered")
 await place(Vector3(-9,4,0));rider.party_bump(Vector2(5,0),3);await step(12,true);await capture("10-air-bump");await step(70,true);await capture("11-fall-landed")
 await place(Vector3(0,.03,10));rider.appearance=rider.normalize({"build":"female","outfit":"casual","gear":{"head":"party_hat_rabbit"}});await step(80)
 camera.position=rider.position+Vector3(-2.8,2,-4);camera.look_at(rider.position+Vector3(0,1,-.1));await capture("12-female-physical-grip");grip("female")
 check(captures.all(func(row):return float(row.get("bumper_error_m",0))<.003),"waist bumper follows the simulated hips through the complete dive and recovery sequence")
 bumper.free();bounce.free()
 toy.queue_free();await step(2)
 await place(Vector3(-15,.03,30));await verify_render_interpolation()
 var rules: Script=load("res://party/vehicle_rules.gd")
 for vehicle in rules.RACE_CHOICES:
  var profile: Dictionary=rules.race_profile(vehicle);var mode_value: String=profile.mode
  rider.mode=mode_value;rider.party_stats=profile;await place(Vector3(-12 if vehicle=="bmx" else 0,.03,12));Input.action_press("move_forward");await step(40);Input.action_release("move_forward")
  camera.position=rider.position+Vector3(3.4,2.2,3.8);camera.look_at(rider.position+Vector3(0,.8,0));await capture("vehicle-"+vehicle)
  var p:=physical(rider);var mirrored:=true
  if mode_value=="skates":
   var boot_error:=0.0
   for j in mini(p.rig_maps.size(),p.vehicle_rigs.size()):
    var sk: Skeleton3D=p.rig_maps[j].skeleton;var vs: Skeleton3D=p.vehicle_rigs[j][1]
    for foot in ["foot.L","foot.R"]:
     var ri:=sk.find_bone(foot);var vi:=vs.find_bone(foot)
     var desired: Transform3D=sk.global_transform*sk.get_bone_global_pose(ri)*sk.get_bone_global_rest(ri).affine_inverse()*rider.skate_fit(1.0 if foot=="foot.L" else -1.0)*vs.get_bone_global_rest(vi)
     boot_error=maxf(boot_error,(vs.global_transform*vs.get_bone_global_pose(vi)).origin.distance_to(desired.origin))
   report.skate_boot_error_m=boot_error
   check(boot_error<.002,"skate boots fit the actual simulated feet at the rendered frame")
  else:
   for pair: Array in p.vehicle_rigs:
    for i in pair[0].get_bone_count():mirrored=mirrored and pair[0].get_bone_pose_rotation(i).angle_to(pair[1].get_bone_pose_rotation(i))<.25
   check(mirrored,vehicle+" physical rider retains current wheel and pedal animation")
  if vehicle=="bmx":
   Input.action_press("move_forward");await step(120,true,true);Input.action_release("move_forward");await capture("vehicle-bmx-side-cycle")
 rider.mode="walk";rider.party_stats={"hops":3};await place(Vector3(-7.5,.03,25))
 for i in range(2,7):
  var actor: CharacterBody3D=player_script.new();actor.name=str(i);actor.coop_index=i;actor.appearance=actor.normalize({"build":"female" if i%2==0 else "male","outfit":"casual","gear":{"head":["party_hat_duck","party_hat_rabbit","party_hat_frog","party_hat_wizard","party_hat_propeller"][i-2]}});root.add_child(actor);actor.set_physics_process(false);actor.party_stats={"hops":3};actor.position=Vector3(-7.5+(i-1)*3,.03,25);actors.append(actor)
 await step(45)
 for actor in actors:actor.dive(Vector2(0,-10))
 await step(26)
 camera.position=Vector3(1,7,31);camera.look_at(Vector3(0,1,22));await capture("13-six-physical-dives")
 await step(100)
 check(actors.all(func(a):return physical(a).state=="upright"),"six native physical characters recover together")
 check(captures.all(func(row):return row.raw_span_error_m<.15 and row.skin_span_error_m<.15),"every captured physical and rendered bone span remains connected through impacts")
 check(captures.all(func(row):return row.badge_error_m<.003 and row.crown_error_m<.003),"shoulder patches and the crown follow the same rendered body snapshot")
 check(absi(driver.ticks-(Engine.get_physics_frames()-first_tick))<=1,"capsules and ragdolls receive every engine physics tick while PNG capture waits")
 var total_joint_resets:=0
 for value: int in driver.reset_counts.values():total_joint_resets+=value
 var total_drift_resets:=0;var total_teleports:=0
 for value: int in driver.drift_counts.values():total_drift_resets+=value
 for value: int in driver.teleport_counts.values():total_teleports+=value
 report.joint_safety={"resets":total_joint_resets,"drift_resets":total_drift_resets,"teleport_resets":total_teleports,"peak_anchor_separation_m":driver.joint_peak,"reset_events":driver.reset_events}
 check(total_joint_resets==0 and total_drift_resets==0,"continuous movement, contacts, falls and recovery need no joint or drift safety resets")
 report.captures=captures;report.frames=frames_saved;report.bmx_frames=bmx_frames;report.physics_hz=PHYSICS_HZ;report.video_timing="variable frame durations from recorded physics tick timestamps";report.frame_times=frame_times;report.bmx_times=bmx_times;report.driver_ticks=driver.ticks;report.engine_ticks=Engine.get_physics_frames()-first_tick
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 driver.set_physics_process(false)
 crown.free();crown_preview.free()
 for actor in actors:actor.free()
 await process_frame
 print("RAG88_NATIVE_RESULT ",report.checks.size()-failures,"/",report.checks.size()," frames=",frames_saved);quit(int(failures>0))
