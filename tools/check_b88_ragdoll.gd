extends SceneTree
# Real Godot bodies/joints and imported wardrobe, with dynamic collision isolation.
# tools/run_check.sh --fps check_b88_ragdoll
const RAG=preload("res://party/physical_ragdoll.gd")
var PLAYER: Script
const DT:=1.0/60.0
var rider: CharacterBody3D
var actors: Array[CharacterBody3D]=[]
var checks:=0
var failures:=0
var evidence: Array=[]
var metrics: Dictionary={}
class FixtureCoop extends Node:
 var members := []
 func host_device() -> int: return -1

class FixtureMain extends Node:
 var coop := FixtureCoop.new()
 var menus: Node
 var map: Control
 var lifestyle: Node
 var content: Node
 var travel: Control
 var menu: Control
 var shop: Control
 func me() -> Node:return null
class PartyState extends Node:
 var state: Dictionary={"circuit_paused":false}
 var _arena_camera: Node
 func active() -> bool:return false
var party: Node
func _initialize():call_deferred("run")
func check(value: bool,label: String):
 checks+=1;failures+=int(not value);evidence.append({"ok":value,"label":label})
 print("RAG88 ","PASS " if value else "FAIL ",label)
func box(size: Vector3,at: Vector3,layer:=1) -> StaticBody3D:
 var body:=StaticBody3D.new();var col:=CollisionShape3D.new();col.shape=BoxShape3D.new();col.shape.size=size
 body.collision_layer=layer;body.collision_mask=0;col.position=at;body.add_child(col);root.add_child(body);return body
func step(count:=1):
 for i in count:
  await physics_frame
  for actor in actors:
   if not actor.get_meta("party_physics_hold",false):actor._physics_process_body(DT)
func pose() -> Node:return RAG.find_pose(rider)
func place(at: Vector3):
 for action in ["move_forward","move_right","jump","sprint"]:Input.action_release(action)
 rider.knock_t=0;rider._dive_t=0;rider._dive_floor_time=-1;rider._contact_push=Vector2.ZERO;rider._bounce_air_control=false
 rider.velocity=Vector3.ZERO;rider.rotation=Vector3.ZERO;rider.speed=0;rider.global_position=at
 if pose():pose().reset_at_owner()
 await step(3)
func joint_error(p: Node) -> float:
 var maximum:=0.0
 var sk: Skeleton3D=p.skeletons[0]
 for names in [["upper_arm.L","forearm.L"],["forearm.L","hand.L"],["upper_arm.R","forearm.R"],["forearm.R","hand.R"],["thigh.L","shin.L"],["shin.L","foot.L"],["thigh.R","shin.R"],["shin.R","foot.R"]]:
  var a:=sk.find_bone(names[0]);var b:=sk.find_bone(names[1])
  var rest:=sk.get_bone_global_rest(a).origin.distance_to(sk.get_bone_global_rest(b).origin)
  maximum=maxf(maximum,absf(sk.get_bone_global_pose(a).origin.distance_to(sk.get_bone_global_pose(b).origin)-rest))
 return maximum
func contacts(p: Node,kind: String) -> int:
 var count:=0
 for b in p.bodies:count+=int(b.get(kind))
 return count
func held_error(toy: Node3D) -> Dictionary:
 var rig: Skeleton3D=pose().rig_maps[0].skeleton
 var right: Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("hand.R")).origin
 var left: Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("hand.L")).origin
 var held: Script=load("res://party/held_blaster_pose.gd")
 return {"right_m":right.distance_to(toy.to_global(held.RIGHT_GRIP)),"left_m":left.distance_to(toy.to_global(held.LEFT_GRIP)),"aim_rad":toy.global_basis.orthonormalized().get_rotation_quaternion().angle_to(toy.aim_basis.get_rotation_quaternion())}
func run():
 PLAYER=load("res://player/player.gd")
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var main:=FixtureMain.new();main.name="Main";root.add_child(main);party=PartyState.new();party.name="Party";main.add_child(party)
 var au:=root.get_node_or_null("Audio")
 if au:au.name="RagdollMutedAudio"
 var feel:=load("res://player/feel_prefs.gd");feel.set_reduce_motion(false);feel.set_first_person(false);feel.set_sprint_toggle(false)
 box(Vector3(200,1,200),Vector3(0,-.5,0))
 var wall:=box(Vector3(.3,4,6),Vector3(3.8,2,0))
 var track:=box(Vector3(10,.4,10),Vector3(25,2,0),16384)
 rider=PLAYER.new();rider.name="1";root.add_child(rider);rider.set_physics_process(false);rider.party_stats={"hops":3,"bounce":true,"bounce_bump":true};actors.append(rider)
 await place(Vector3(0,.03,15));await step(40)
 var initial: Node=pose();var ids: Array=[]
 for b in initial.bodies:ids.append(b.get_instance_id())
 check(initial.bodies.size()==11 and initial.joints.size()==10 and initial.bodies.all(func(b):return b is RigidBody3D and not b.freeze and b.collision_layer==0),"upright Party character uses eleven dynamic bodies and ten real joints without extra hitboxes")
 check(not rider.visual.visible and initial.copy.visible and initial.skeletons.size()==2,"one visible physical wardrobe keeps both existing LOD rigs")
 var sk: Skeleton3D=initial.skeletons[0]
 var body_before: Transform3D=initial.bodies[4].global_transform
 initial.bodies[4].apply_impulse(Vector3(2,0,-2),Vector3(.05,.10,0));await step(8)
 check(not initial.bodies[4].global_transform.is_equal_approx(body_before) and initial.bodies[4].angular_velocity.length()>.15,"an off-center forearm impulse changes a real limb's rotation through the joint solver")
 check(joint_error(initial)<.09,"physical joints preserve wardrobe segment lengths under an impulse")
 await step(45)
 Input.action_press("move_forward");await step(30);Input.action_release("move_forward")
 check(rider.position.z<14 and initial.bodies[0].global_position.distance_to(rider.global_position+Vector3.UP*.98)<.45,"active muscles follow normal walking without dragging the controller")
 rider.dive(Vector2(0,-10));var dive: Node=pose();var max_error:=0.0
 for i in 80:
  await step();max_error=maxf(max_error,joint_error(dive))
  if i==24:
   var rig: Skeleton3D=dive.skeletons[0]
   var forward: Vector3=rig.global_basis*(rig.get_bone_global_pose(rig.find_bone("head")).origin-rig.get_bone_global_pose(rig.find_bone("hips")).origin)
   check(forward.z<-.25,"physics launch turns the torso into a readable forward dive")
 var floor_contacts:=contacts(dive,"floor_contacts")
 await step(45)
 check(pose()==initial and initial.bodies.map(func(b):return b.get_instance_id())==ids,"dive and recovery reuse the existing bodies instead of allocating a new rig")
 check(rider._dive_t==0 and pose().state=="upright" and floor_contacts>5,"a dive makes physical floor contacts and returns to upright control")
 check(max_error<.13,"diving and contact keep joints connected without stretching limbs")
 metrics.dive={"floor_contacts":floor_contacts,"max_segment_error_m":max_error}
 rider.dive(Vector2(0,-8));await step(5);rider._finish_dive(false)
 var quick_recovery: Node=pose();rider.dive(Vector2(0,-8))
 check(pose()==quick_recovery and pose().bodies.map(func(b):return b.get_instance_id())==ids,"a quick re-dive during physical recovery retains the same eleven bodies")
 await step(110)
 await place(Vector3(0,.03,0));rider.rotation.y=-PI/2;rider.dive(Vector2(10,0))
 var wall_before:=contacts(pose(),"wall_contacts");var furthest:=rider.position.x
 for i in 95:await step();furthest=maxf(furthest,rider.position.x)
 check(contacts(pose(),"wall_contacts")>wall_before and furthest<3.6,"wall collision reaches the actual rigid limbs while the capsule remains outside the obstacle")
 check(pose().state=="upright" and rider._dive_t==0,"wall tumble recovers without a controller lock or stuck capsule")
 metrics.wall={"contacts":contacts(pose(),"wall_contacts")-wall_before,"furthest_capsule_x":furthest}
 # Isolate physical contact: the capsule is excluded from a shoulder obstacle.
 await place(Vector3(-10,.03,0));await step(20)
 var limb: RigidBody3D=pose().bodies[4]
 var obstacle:=box(Vector3(.20,1.3,1.0),Vector3(-9.5,1.1,0));rider.add_collision_exception_with(obstacle)
 var contact_before: int=limb.contacts_seen
 for i in 30:
  limb.apply_central_impulse(Vector3.RIGHT*.8)
  await step()
 check(limb.contacts_seen>contact_before and limb.global_position.x< -9.62,"a forearm meets an obstacle independently of the gameplay capsule")
 obstacle.free()
 # Existing and later dynamic gameplay bodies are excluded symmetrically.
 var toy:=RigidBody3D.new();var tc:=CollisionShape3D.new();tc.shape=SphereShape3D.new();tc.shape.radius=.25;toy.add_child(tc);toy.gravity_scale=0;toy.position=pose().bodies[0].global_position;root.add_child(toy)
 var other:=CharacterBody3D.new();var oc:=CollisionShape3D.new();oc.shape=CapsuleShape3D.new();other.add_child(oc);other.position=toy.position;root.add_child(other)
 await step(8)
 check(pose().bodies.all(func(b):return toy in b.get_collision_exceptions() and other in b.get_collision_exceptions() and rider in b.get_collision_exceptions()),"new balls, toys and other riders receive collision exceptions before their first step")
 check(toy.linear_velocity.length()<.001,"overlapping physical character cannot impart an unowned gameplay impulse to a ball")
 toy.free();other.free()
 await place(Vector3(-20,.03,0));Input.action_press("jump");await step();Input.action_release("jump")
 var normal_jump:=true
 for i in 55:await step();normal_jump=normal_jump and pose().state=="upright"
 check(normal_jump,"an intentional normal jump stays active and never becomes a hard-fall tumble")
 await place(Vector3(-20,12,0));var transitions:=0;var last_state:="upright";var velocity_on_release:=0.0;var was_down:=false
 for i in 165:
  await step()
  if pose().state=="fall" and last_state!="fall":transitions+=1;velocity_on_release=pose().bodies[0].linear_velocity.y
  was_down=was_down or rider.velocity.y< -7
  last_state=pose().state
 check(was_down and transitions==1 and velocity_on_release<0,"a long fall releases muscles once while preserving downward body momentum")
 check(pose().state=="upright" and rider.knock_t==0 and rider.grounded(),"hard landing returns to active upright physics without adding a gameplay stun")
 metrics.fall={"activations":transitions,"release_vertical_mps":velocity_on_release}
 await place(Vector3(-20,12,0));await step(55)
 var falling_before_hop: bool=pose().state=="fall"
 Input.action_press("jump");await step();Input.action_release("jump");await step(21)
 check(falling_before_hop and pose().state=="upright" and not rider.grounded(),"an intentional air-hop recovers the falling body before landing")
 await place(Vector3(-30,3,0));await step(8)
 var body_v: Vector3=pose().bodies[0].linear_velocity
 rider.party_bump(Vector2(5,0),3);await step(8)
 check(pose()._soft_left>0 and pose().bodies[0].linear_velocity.x>body_v.x+1 and rider.knock_t==0,"an aerial body bump produces a loose physical response while preserving steering")
 # A raised race-only collider must support physical bodies as well as capsule.
 rider.collision_mask|=16384;await place(Vector3(25,3.5,0));await step(65)
 var track_contacts:=contacts(pose(),"floor_contacts")
 check(rider.position.y>2.15 and pose().bodies.all(func(b):return b.collision_mask & 16384) and track_contacts>0,"rig follows the capsule mask and contacts a raised Cup track collider")
 rider.collision_mask=1;await step(3)
 check(pose().bodies.all(func(b):return b.collision_mask==1),"leaving Cup restores ordinary world collision masking on every body")
 # Pausing physics cannot leave limbs coasting while the owner is stopped.
 var paused_at: Array=[]
 for b in pose().bodies:paused_at.append(b.global_transform)
 paused=true
 for i in 12:await process_frame
 var frozen:=true
 for i in pose().bodies.size():frozen=frozen and pose().bodies[i].global_transform.is_equal_approx(paused_at[i])
 paused=false
 check(frozen,"tree pause stops every physical segment with the owner")
 # Speeds beyond ordinary walking must not run into a world-speed cap.
 await place(Vector3(-50,5,-30));var high_speed_pose:=pose();var max_lag:=0.0
 rider.set_multiplayer_authority(2);rider.motion_hint=Vector2(0,0)
 for i in 150:
  rider.position.x+=38*DT;rider.velocity=Vector3(38,0,0)
  await step();max_lag=maxf(max_lag,pose().bodies[0].global_position.distance_to(rider.global_position+Vector3.UP*.98))
 check(pose()==high_speed_pose and max_lag<2.2 and pose().bodies[0].linear_velocity.x>34,"38 m/s owner movement retains one bounded physical rig without recurring safety resets")
 metrics.fast_owner={"max_lag_m":max_lag,"body_mps":pose().bodies[0].linear_velocity.x,"owner_velocity":str(pose()._owner_velocity),"target_velocity":str(pose().target_velocities[0]),"rig_state":pose().state}
 rider.set_multiplayer_authority(1)
 # Owner-only movement: local secondary forces never change remote coordinates.
 var remote_at:=rider.position;var remote_v:=rider.velocity;rider.set_multiplayer_authority(2)
 pose().react(Vector3.RIGHT*8);await step(10)
 check(rider.position==remote_at and rider.velocity==remote_v,"a peer's physical reaction cannot modify its authoritative movement")
 await step(45)
 var sparse: Node=pose();var reset_before: int=sparse.safety_resets;var sparse_start:=rider.position;var next_packet:=0;var packet:=0;var max_sparse_lag:=0.0;var max_sparse_speed:=0.0
 for i in 180:
  if i>=next_packet:
   rider.position=sparse_start+Vector3.RIGHT*12*i*DT
   next_packet=i+[6,4,7,5][packet%4];packet+=1
  await step()
  max_sparse_lag=maxf(max_sparse_lag,sparse.bodies[0].global_position.distance_to(rider.position+Vector3.UP*.98))
  max_sparse_speed=maxf(max_sparse_speed,(sparse.bodies[0].linear_velocity-sparse._owner_velocity).length())
 check(sparse.safety_resets==reset_before and max_sparse_lag<2 and max_sparse_speed<18,"sparse jittered movement packets stay bounded without alternating launch impulses or safety resets")
 metrics.sparse={"max_lag_m":max_sparse_lag,"max_relative_mps":max_sparse_speed,"packets":packet}
 await step(45);var fast_packet_start:=rider.position;var fast_resets: int=sparse.safety_resets;var maximum_fast_packet_lag:=0.0;var velocity_sum:=0.0
 for i in 180:
  if i%3==0:rider.position=fast_packet_start+Vector3.RIGHT*38*i*DT
  await step()
  maximum_fast_packet_lag=maxf(maximum_fast_packet_lag,sparse.bodies[0].global_position.distance_to(rider.position+Vector3.UP*.98))
  if i>60:velocity_sum+=sparse._owner_velocity.x
 check(sparse.safety_resets==fast_resets and maximum_fast_packet_lag<3 and absf(velocity_sum/119-38)<2,"fast Cup snapshots at20 Hz preserve mean38 m/s movement without body resets")
 metrics.fast_packets={"max_lag_m":maximum_fast_packet_lag,"mean_filtered_mps":velocity_sum/119}
 # Vertical snapshots retain their owned velocity between packets. Sparse
 # positions must not look like repeated upward acceleration while falling.
 rider.position=Vector3(-50,35,-30);rider.motion_hint=Vector2(-12,0);pose().reset_at_owner()
 var descend_start:=rider.position;var transfer_before: int=pose().momentum_transfers;var vertical_resets: int=pose().safety_resets
 for i in 60:
  if i%6==0:rider.position=descend_start+Vector3.DOWN*12*i*DT
  await step()
 var falling_y:=0.0
 for body in pose().bodies:falling_y+=body.linear_velocity.y/pose().bodies.size()
 check(pose().momentum_transfers==transfer_before and falling_y< -8 and pose().safety_resets==vertical_resets,"ten-Hz falling snapshots never manufacture support impulses during packet gaps")
 var ascent_start:=rider.position;rider.motion_hint=Vector2(19,0)
 var minimum_ascent:=INF;var previous_authority_velocity:=rider.velocity
 for i in 30:
  if i%6==0:rider.position=ascent_start+Vector3.UP*19*i*DT
  var supplied:=rider.position
  await step()
  if i==2:check(rider.position==supplied and rider.velocity==previous_authority_velocity,"remote support response leaves the supplied capsule snapshot unchanged")
  if i>=3:minimum_ascent=minf(minimum_ascent,pose().bodies[0].linear_velocity.y)
 check(pose().momentum_transfers==transfer_before+1 and minimum_ascent>10 and pose().safety_resets==vertical_resets,"one remote launch snapshot carries the loose body upward once without drift or joint resets")
 metrics.vertical_packets={"falling_body_y":falling_y,"minimum_ascent_y":minimum_ascent,"transfers":pose().momentum_transfers-transfer_before,"resets":pose().safety_resets-vertical_resets}
 rider._dive_t=.85;rider.motion_hint=Vector2(-2,0);await step(2)
 check(pose().state=="dive" and pose().name=="PartyDivePose","a replicated dive timer activates the remote body before its reliable effect arrives")
 var remote_rig: Node=pose();var remote_elapsed: float=remote_rig.elapsed;var snapshot_at:=rider.position;var snapshot_velocity:=rider.velocity
 rider.dive(Vector2(0,-10));await step(2)
 check(pose()==remote_rig and pose().elapsed>remote_elapsed and rider.position==snapshot_at and rider.velocity==snapshot_velocity,"the later dive effect is idempotent and cannot restart physics or move a peer")
 party.state.circuit_paused=true;rider.party_locked=true;await step(2)
 var paused_timer: float=rider._dive_t;var paused_elapsed: float=pose().elapsed;var paused_body: Transform3D=pose().bodies[0].global_transform
 await step(24)
 check(not paused and is_equal_approx(rider._dive_t,paused_timer) and is_equal_approx(pose().elapsed,paused_elapsed) and pose().bodies[0].global_transform.is_equal_approx(paused_body),"a replicated host pause holds guest dive timer and physical bodies while its SceneTree continues")
 party.state.circuit_paused=false;rider.party_locked=false;await step(2)
 check(pose().bodies.all(func(b):return not b.freeze) and rider._dive_t<paused_timer,"guest bodies and dive clock resume together when the host unpauses")
 rider._dive_t=.11;await step(2)
 var before_correction: float=pose().elapsed;var recovery_before: float=pose()._recover_left
 rider._dive_t=.28;await step(2)
 check(pose().elapsed>before_correction and pose()._recover_left<recovery_before,"a late correction of the same dive timer cannot replay its launch or cancel recovery")
 rider._dive_t=0;await step(20)
 pose().activate("fall",Vector2.ZERO,.65);rider._dive_t=1.5;await step(2)
 check(pose().state=="dive","a new replicated dive can override an already loose falling body")
 var fresh_elapsed: float=pose().elapsed;rider.dive(Vector2(0,-10));await step(2)
 check(pose().elapsed>fresh_elapsed,"the reliable effect after a fall-to-dive snapshot does not repeat takeoff")
 rider._dive_t=0;await step(20)
 rider.set_multiplayer_authority(1)
 await place(Vector3(0,.03,30));await step(20)
 var old_ids: Array=pose().bodies.map(func(b):return b.get_instance_id())
 rider.position=Vector3(40,.03,30);await step(5)
 check(pose().state=="upright" and pose().bodies[0].global_position.distance_to(rider.position+Vector3.UP*.98)<.4 and old_ids==pose().bodies.map(func(b):return b.get_instance_id()),"a teleport resets reused bodies at the owner instead of sweeping through the world")
 feel.set_first_person(true);rider._follow_cam(DT);await step(3)
 var layer: int=preload("res://player/first_person_visual.gd").head_layer(rider)
 check(layer!=0 and pose().copy.find_children("*","MeshInstance3D",true,false).all(func(m):return m.layers==0 or m.layers==layer),"physical wardrobe preserves the owner's first-person render mask")
 feel.set_first_person(false);rider._follow_cam(DT);await step(3)
 feel.set_reduce_motion(true);rider.dive(Vector2(0,-10));await step(25)
 check(pose().bodies.all(func(b):return b.angular_velocity.length()<=11.01),"Reduced Motion preserves the same bounded physical body and collision response")
 feel.set_reduce_motion(false);await step(100)
 var appearance: Dictionary=rider.appearance.duplicate(true);appearance.build="female";rider.appearance=appearance;await step(6)
 check(pose().original==rider.visual and pose().bodies.size()==11 and pose().skeletons[0].get_bone_count()==rider.rider_skel.get_bone_count(),"appearance rebuild creates one matching physical wardrobe and releases the old source")
 metrics.grips=[]
 var held_toy: Node3D=load("res://party/toy_visuals.gd").weapon("foam");held_toy.name="PartyToy";held_toy.set_meta("weapon","foam");rider.add_child(held_toy)
 for build_name in ["male","female"]:
  rider.appearance=rider.normalize({"build":build_name,"outfit":"casual"});await step(80)
  for phase in ["idle","aim","recoil"]:
   if phase=="aim":held_toy.set_aim(Vector3(.35,.28,-1).normalized());await step(60)
   if phase=="recoil":held_toy.fire(Vector3.FORWARD);await step(6)
   var measured:=held_error(held_toy);measured.build=build_name;measured.phase=phase;metrics.grips.append(measured)
   check(measured.right_m<.03 and measured.left_m<.10 and measured.aim_rad<.18,build_name+" actual physical "+phase+" wrists meet the tool and retain its aimed direction")
 rider.dive(Vector2(0,-10));await step(24)
 check(not held_toy.pose_enabled and held_error(held_toy).right_m<.03,"the loose dive retains its real wrist-mounted tool without muscle IK overriding physics")
 await step(100)
 var recovered_grip:=held_error(held_toy);recovered_grip.phase="recovered";recovered_grip.state=pose().state;recovered_grip.dive_t=rider._dive_t;metrics.grips.append(recovered_grip)
 check(recovered_grip.left_m<.10 and recovered_grip.aim_rad<.18,"physical recovery returns both hands and the blaster aim to the held stance")
 held_toy.free();await step(5)
 rider.dive(Vector2(0,-8));await step(10);rider.set_meta("party_physics_hold",true);await step(2)
 var held_elapsed: float=pose().elapsed;var held_at: Transform3D=pose().bodies[0].global_transform;var held_velocity: Vector3=pose()._held_velocities[0][0]
 await step(30)
 check(is_equal_approx(pose().elapsed,held_elapsed) and pose().bodies[0].global_transform.is_equal_approx(held_at) and pose().bodies.all(func(b):return b.freeze),"prepared-scene hold freezes every body and its physical recovery clock while the tree runs")
 rider.remove_meta("party_physics_hold");await step(2)
 check(pose().bodies.all(func(b):return not b.freeze) and pose().bodies[0].linear_velocity.distance_to(held_velocity)<2.0,"releasing the prepared-scene hold preserves captured body momentum")
 await step(110)
 var config: SceneReplicationConfig=rider.get_node("Sync").replication_config
 check(config.get_properties().all(func(path):return not str(path).contains("Rigid") and not str(path).contains("ragdoll")),"existing movement replication gains no per-bone or body messages")
 # Six simultaneous bodies, actual solver work and recovery on the same floor.
 await place(Vector3(-15,.03,40))
 for i in range(2,7):
  var actor: CharacterBody3D=PLAYER.new();actor.name=str(i);actor.coop_index=i;root.add_child(actor);actor.set_physics_process(false);actor.party_stats={"hops":3};actor.position=Vector3(-15+i*3,.03,40);actors.append(actor)
 await step(20)
 var started:=Time.get_ticks_usec()
 for actor in actors:actor.dive(Vector2(0,-10))
 var count_bodies:=0
 for actor in actors:count_bodies+=RAG.find_pose(actor).bodies.size()
 for i in 120:
  await step()
 check(count_bodies==66 and actors.all(func(a):return RAG.find_pose(a).state=="upright" and a._dive_t==0),"all six Party characters solve 66 bodies and recover from simultaneous dives")
 metrics.six={"bodies":count_bodies,"joints":60,"simulation_steps":120,"probe_wall_seconds":float(Time.get_ticks_usec()-started)/1000000,"timing_note":"Forced-step headless functional fixture; not a hardware frame-rate measurement."}
 for actor in actors:
  actor.party_stats={};actor._post_visual(DT)
 check(actors.all(func(a):return RAG.find_pose(a)==null and a.visual.visible),"Party teardown restores the original Story rigs and removes every physical helper")
 for actor in actors:actor.free()
 actors.clear();await process_frame
 var registry:=root.get_node_or_null("PartyRagdollContacts")
 check(registry==null or registry.rigs.is_empty(),"round teardown leaves no active ragdoll registrations")
 var report: Dictionary={"checks":checks,"failures":failures,"evidence":evidence,"metrics":metrics}
 print("RAG88_METRICS ",JSON.stringify(metrics));print("RAG88_RESULT ",checks-failures,"/",checks)
 FileAccess.open("user://ragdoll88.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 quit(int(failures>0))
