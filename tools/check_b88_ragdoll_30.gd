extends SceneTree
# The shipped Main uses 30 Hz physics; this scope exercises its real solver step.
const RAG=preload("res://party/physical_ragdoll.gd")
const DT:=1.0/30.0
var rider: CharacterBody3D
var checks:=0
var failures:=0
var evidence: Array=[]
func _initialize():
 Engine.physics_ticks_per_second=30
 call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label,"detail":detail})
 print("RAG88_30 ","PASS " if ok else "FAIL ",label," ",detail)
func step(seconds: float):
 for i in int(ceil(seconds/DT)):
  await physics_frame;rider._physics_process_body(DT)
func pose() -> Node:return RAG.find_pose(rider)
func place(at: Vector3):
 rider.position=at;rider.velocity=Vector3.ZERO;rider.speed=0;rider.knock_t=0;rider._dive_t=0;rider._dive_floor_time=-1
 if pose():pose().reset_at_owner()
 await step(.1)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 preload("res://player/feel_prefs.gd").set_reduce_motion(false)
 for spec in [[Vector3(100,1,100),Vector3(0,-.5,0)],[Vector3(4,3,.4),Vector3(0,1.5,-5)]]:
  var body:=StaticBody3D.new();var col:=CollisionShape3D.new();col.shape=BoxShape3D.new();col.shape.size=spec[0];body.add_child(col);root.add_child(body);body.position=spec[1]
 rider=load("res://player/player.gd").new();rider.name="1";root.add_child(rider);rider.set_physics_process(false);rider.party_stats={"hops":3}
 await place(Vector3(0,.03,0));await step(.6)
 var rig:=pose();var identities: Array=rig.bodies.map(func(b):return b.get_instance_id())
 rider.dive(Vector2(0,-10));await step(.7)
 var contacts:=0;var valid:=true
 for b in rig.bodies:contacts+=b.contacts_seen;valid=valid and b.global_transform.is_finite() and b.angular_velocity.length()<=11.01
 check(Engine.physics_ticks_per_second==30 and valid and contacts>0,"30 Hz dive contacts real floor/wall geometry with bounded finite limbs",contacts)
 await step(1.4)
 check(pose()==rig and rig.state=="upright" and rider._dive_t==0 and identities==rig.bodies.map(func(b):return b.get_instance_id()),"30 Hz wall tumble reuses its bodies and recovers")
 await place(Vector3(-6,9,0));await step(1.0)
 check(rig.state=="fall" and rig.bodies[0].linear_velocity.y<0,"30 Hz fall releases its muscles with downward momentum")
 await step(1.5)
 check(rig.state=="upright" and rider.grounded() and rider.knock_t==0,"30 Hz landing regains control without a stun")
 await place(Vector3(-6,.03,4))
 var toy: Node3D=load("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");rider.add_child(toy)
 await step(1.8)
 toy.set_aim(Vector3(.35,.28,-1).normalized());await step(1.2)
 var errors: Array=[]
 for phase in ["aim","recoil","settled"]:
  if phase=="recoil":toy.fire(Vector3.FORWARD);await step(.10)
  elif phase=="settled":await step(.6)
  rig._process(0);toy._process(0)
  var hand: Transform3D=rig.bone_world_transform(rider.rider_skel,"hand.L")
  var support:=hand.origin.distance_to(toy.to_global(preload("res://party/held_blaster_pose.gd").LEFT_GRIP))
  var aim:=toy.global_basis.orthonormalized().get_rotation_quaternion().angle_to(toy.aim_basis.get_rotation_quaternion())
  errors.append({"phase":phase,"support_m":support,"aim_rad":aim})
  check(support<.10 and aim<.20,"30 Hz "+phase+" holds both the support grip and intended gun direction",errors[-1])
 toy.free();rider.mode="bike";rider.party_stats=preload("res://party/vehicle_rules.gd").race_profile("bike")
 await place(Vector3(0,.03,0));rig=pose();var resets: int=rig.safety_resets
 rider.speed=14;rider.velocity=Vector3(0,0,-14);Input.action_press("move_forward")
 var max_speed:=0.0;var min_wall_z:=0.0;var wall_contacts:=0
 for i in 40:
  await step(DT)
  for b in rig.bodies:max_speed=maxf(max_speed,b.linear_velocity.length());min_wall_z=minf(min_wall_z,b.global_position.z);wall_contacts+=b.wall_contacts
 Input.action_release("move_forward");Input.action_press("move_back");await step(.9);Input.action_release("move_back")
 check(rig.safety_resets==resets and max_speed<40 and min_wall_z> -5.0 and wall_contacts>0,"30 Hz fast ride into a wall and immediate reverse keep real contacts bounded without resetting bodies",{"max_speed":max_speed,"minimum_body_z":min_wall_z,"wall_contacts":wall_contacts})
 rider.party_stats={};RAG.sync(rider)
 check(RAG.find_pose(rider)==null and rider.visual.visible,"30 Hz round teardown returns to the original character")
 rider.free();await process_frame;await process_frame
 FileAccess.open("res://../build/b88/ragdoll/physics-30.json",FileAccess.WRITE).store_string(JSON.stringify({"physics_hz":30,"checks":checks,"failures":failures,"evidence":evidence},"  "))
 print("RAG88_30_RESULT ",checks-failures,"/",checks);quit(int(failures>0))
