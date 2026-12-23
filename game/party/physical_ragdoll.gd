extends "res://party/bonk_pose.gd"
# Eleven reused rigid bodies, ten limited joints and animation-driven muscles.
# Party characters stay physical while walking, riding and jumping. Dives, falls
# and impacts relax the muscles. Only the capsule owns movement and scoring.
# Physics is identical across motion preferences: raw wrists can score a hit.
# Reduced Motion remains in the camera, FOV, particles and other presentation.
const BODY=preload("res://party/ragdoll_body.gd")
const CONTACTS=preload("res://party/ragdoll_contacts.gd")
const CONTACT=preload("res://player/contact_pose.gd")
const MAX_BODIES:=11
const MAX_LIFETIME:=2.2
const RECOVERY:=.32
const MAX_JOINT_DRIFT:=.18
const RELAUNCH_COHERE:=8.0     # m/s of vertical relaunch above which the loose body moves as one
const DRIFT_LIMIT:=4.5         # m a loose body may trail its capsule before a safety reset
const FALL_DRIFT_LIMIT:=7.0    # m, only during a fast free fall (ring-out)
const FREE_FALL_SPEED:=15.0    # m/s downward capsule speed that counts as that free fall
const FALL_CATCHUP:=8.0       # m/s a loose body may fall slower than its airborne capsule before it is pulled along
const RELAUNCH_RELATIVE:=2.5   # m/s: largest per-segment velocity kept relative to the rig's mass average
class MuscleTargets extends SkeletonModifier3D:
 var lease: WeakRef
 var rig_index:=0
 func _process_modification_with_delta(_dt: float):
  var pose: Node=lease.get_ref() if lease else null
  var sk:=get_skeleton()
  if is_instance_valid(pose) and not pose.finished and sk:
   for i in sk.get_bone_count():pose.animated_poses[rig_index][i]=sk.get_bone_global_pose(i)
var diving:=false
var state:="upright"
var bodies: Array[RigidBody3D]=[]
var physics_frames: Array[Transform3D]=[]
var joints: Array[Joint3D]=[]
var records: Array=[]
var rig_maps: Array=[]
var live_rigs: Array=[]
var physics_root: Node3D
var registry: Node
var rider_ref: WeakRef
var party_ref: WeakRef
var _rider_at:=Vector3.ZERO
var _owner_velocity:=Vector3.ZERO
var _anchor:=Vector3.ZERO
var _heading:=Basis.IDENTITY
var _hip_height:=.98
var _recover_left:=-1.0
var _recover_duration:=RECOVERY
var _layers: Array=[]
var _first_person:=false
var _initialized:=false
var _recovery_poses: Array=[]
var _last_impact_frame:=-1
var animated_poses: Array=[]
var physics_poses: Array=[]
var physics_local: Array[Transform3D]=[]
var render_world: Array[Transform3D]=[]
var render_local: Array[Transform3D]=[]
var bone_parents:=PackedInt32Array()
var bone_bodies:=PackedInt32Array()
var bone_names: Array[String]=[]
var captures: Array[MuscleTargets]=[]
var targets: Array[Transform3D]=[]
var target_velocities: Array[Vector3]=[]
var target_samples: Array[Vector3]=[]
var target_spins: Array[Vector3]=[]
var _air:=false
var _air_time:=0.0
var _fall_speed:=0.0
var _muscle:=1.0
var _floor_seen:=false
var _soft_left:=0.0
var dive_orientations: Array[Basis]=[]
var dive_centers: Array[Vector3]=[]
var physical_bones: Dictionary={}
var bone_records: Dictionary={}
var mirrors: Array=[]
var vehicle_rigs: Array=[]
var _translation_step:=Vector3.ZERO
var safety_resets:=0
var teleport_resets:=0
var drift_resets:=0
var joint_resets:=0
var momentum_transfers:=0
var last_joint_error:=0.0
var peak_joint_error:=0.0
var _last_remote_dive:=0.0
var _remote_dive_seen:=false
var _locked:=false
var _held_velocities: Array=[]
var _brace_collision:=KinematicCollision3D.new()
var _brace_corrections: Array[Vector3]=[]
var _contact_normals: Array[Vector3]=[]
var brace_events:=0
var brace_queries:=0

static func find_pose(rider: Node) -> Node:
 for pose_name in ["PartyDivePose","PartyBonkPose","PartyBodyPhysics"]:
  var pose:=rider.get_node_or_null(pose_name)
  if pose:return pose
 return null

static func sync(rider: Node3D):
 var pose:=find_pose(rider)
 var enabled: bool=not rider.party_stats.is_empty() and rider.mode!="plane" and is_instance_valid(rider.visual) and not rider.visual.get_meta("party_victory_active",false) and not rider.visual.get_meta("party_physics_unavailable",false) and not rider.get_meta("party_waiting",false) and rider.toybox_holder==""
 if pose and pose.get_script()==load("res://party/physical_ragdoll.gd"):
  if not enabled or not is_instance_valid(pose.original) or pose.original!=rider.visual:
   pose.finish();pose=null
 if not enabled or pose:return
 pose=load("res://party/physical_ragdoll.gd").new();pose.name="PartyBodyPhysics"
 rider.add_child(pose);pose.begin(rider.visual,Vector2.ZERO,MAX_LIFETIME)

func begin(source: Node3D,push: Vector2,seconds: float):
 diving=name=="PartyDivePose"
 state="dive" if diving else "bonk" if name=="PartyBonkPose" else "upright"
 rider_ref=weakref(get_parent())
 super.begin(source,push,seconds)
 transform=Transform3D.IDENTITY;copy.transform=source.transform
 # This subtree is authored once at render time. Its explicit world-space
 # root keeps the skin and attachments on the same sample as the bodies.
 copy.top_level=true;copy.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 copy.global_transform=source.global_transform
 for node: Node3D in copy.find_children("*","Node3D",true,false):node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
 source.set_meta("party_physical_source",true)
 process_priority=100
 process_physics_priority=100
 var rider: Node3D=rider_ref.get_ref()
 var party:=get_node_or_null("/root/Main/Party")
 if party:party_ref=weakref(party)
 _rider_at=rider.global_position;_heading=rider.global_basis.orthonormalized()
 physics_root=Node3D.new();physics_root.name="RigidSegments";physics_root.top_level=true
 add_child(physics_root);physics_root.global_transform=Transform3D.IDENTITY
 for sk: Skeleton3D in skeletons:
  if sk.find_bone("hips")<0 or sk.find_bone("head")<0:continue
  sk.set_meta("party_physical_render",true)
  var indices: Dictionary={}
  for i in sk.get_bone_count():indices[sk.get_bone_name(i)]=i
  rig_maps.append({"skeleton":sk,"indices":indices})
  # A single launch stance gives the joints room to fold. After this frame,
  # only the engine's bodies drive the bones until the brief recovery blend.
  if diving:
   for side in ["L","R"]:
    CONTACT.turn(sk,indices,"upper_arm."+side,2.55)
    CONTACT.turn(sk,indices,"forearm."+side,.35)
    CONTACT.turn(sk,indices,"shin."+side,-.75)
 for sk: Skeleton3D in source.find_children("*","Skeleton3D",true,false):
  if sk.find_bone("hips")>=0:
   live_rigs.append(sk)
   if animated_poses.is_empty():
    var poses: Array=[]
    for i in sk.get_bone_count():poses.append(sk.get_bone_global_pose(i))
    animated_poses.append(poses)
    var capture:=MuscleTargets.new();capture.name="PartyMuscleTargets";capture.lease=weakref(self);capture.rig_index=0
    sk.add_child(capture);captures.append(capture)
   else:animated_poses.append(animated_poses[0]) # wardrobe LODs share the same rig and clip
 if rig_maps.is_empty():source.set_meta("party_physics_unavailable",true);finish();return
 var rig: Skeleton3D=rig_maps[0].skeleton
 _hip_height=clampf(rig.get_bone_global_rest(rig.find_bone("hips")).origin.y,.6,1.6)
 _build(rig,push)
 if finished:return
 _prepare_dive(rig)
 for i in rig.get_bone_count():
  bone_parents.append(rig.get_bone_parent(i));bone_names.append(rig.get_bone_name(i));bone_bodies.append(int(bone_records.get(rig.get_bone_name(i),-1)))
 physics_local.resize(bone_names.size());render_world.resize(bone_names.size());render_local.resize(bone_names.size())
 _cache_visual(source,copy)
 registry=CONTACTS.acquire(get_tree());registry.register(self)
 for mesh: MeshInstance3D in copy.find_children("*","MeshInstance3D",true,false):_layers.append([mesh,mesh.layers])
 _first_person=bool(source.get_meta("first_person_active",false))
 _initialized=true
 _sample_owner(1.0/60.0)
 _update_targets(1.0/60.0,true)
 _sync_skeletons()

func _cache_visual(source: Node,target: Node):
 for child in source.get_children():
  var clone:=target.get_node_or_null(NodePath(str(child.name)))
  if clone==null:continue
  # Bone attachments must follow the simulated bones, never the hidden rig.
  if child is BoneAttachment3D:continue
  if child is Node3D and clone is Node3D:mirrors.append([child,clone])
  if child is Skeleton3D and clone is Skeleton3D and child.find_bone("hips")<0:vehicle_rigs.append([child,clone])
  _cache_visual(child,clone)

func _mirror_visual():
 copy.global_transform=original.get_global_transform_interpolated()
 for pair: Array in mirrors:
  var source: Node3D=pair[0];var clone: Node3D=pair[1]
  if not is_instance_valid(source) or not is_instance_valid(clone):continue
  if clone.transform!=source.transform:clone.transform=source.transform
  if clone.visible!=source.visible:clone.visible=source.visible
  if source is VisualInstance3D and clone is VisualInstance3D:clone.layers=source.layers
 for pair: Array in vehicle_rigs:
  var source: Skeleton3D=pair[0];var clone: Skeleton3D=pair[1]
  for i in source.get_bone_count():
   clone.set_bone_pose_position(i,source.get_bone_pose_position(i));clone.set_bone_pose_rotation(i,source.get_bone_pose_rotation(i));clone.set_bone_pose_scale(i,source.get_bone_pose_scale(i))

func activate(kind: String,push: Vector2,seconds: float):
 if finished:return
 state=kind;diving=kind=="dive";elapsed=0;duration=clampf(seconds,.20,MAX_LIFETIME)
 if diving:
  var rider: Node=rider_ref.get_ref()
  if not rider.is_multiplayer_authority():
   _remote_dive_seen=true;_last_remote_dive=float(rider.get("_dive_t"))
 _recover_left=-1;_soft_left=0;_muscle=0.0
 name="PartyDivePose" if diving else "PartyBonkPose" if kind=="bonk" else "PartyBodyPhysics"
 if not push.is_finite():push=Vector2.ZERO
 direction=-1.0 if push.x<0 else 1.0
 for i in bodies.size():
  var body:=bodies[i]
  body.sleeping=false
  if kind!="fall":
   var velocity:=Vector3(push.x,maxf(_owner_velocity.y,4.2 if diving else 1.5),push.y)
   body.apply_central_impulse((velocity-body.linear_velocity).limit_length(12)*body.mass*.65)
   body.angular_velocity+=_heading*Vector3(-2.8 if diving else .6,0,direction*.8)

func react(push: Vector3,seconds:=.30):
 if finished or not push.is_finite():return
 _soft_left=maxf(_soft_left,clampf(seconds,.12,.5))
 if not bodies.is_empty():bodies[0].apply_central_impulse(push.limit_length(8)*bodies[0].mass*.35)

func restart(push: Vector2,seconds: float):
 if finished:return
 # Repeated bonks cannot extend a loss of control or accumulate physics energy.
 if _initialized:
  impact(Vector3(push.x,0,push.y).normalized(),minf(push.length(),10.0));return
 super.restart(push,minf(seconds,MAX_LIFETIME))

func _build(sk: Skeleton3D,push: Vector2):
 var specs: Array=[
  ["hips","",.18,4.0,-1], ["spine","neck",.16,5.0,0], ["head","",.14,1.3,1],
  ["upper_arm.L","forearm.L",.075,1.0,1], ["forearm.L","hand.L",.065,.7,3],
  ["upper_arm.R","forearm.R",.075,1.0,1], ["forearm.R","hand.R",.065,.7,5],
  ["thigh.L","shin.L",.10,2.0,0], ["shin.L","foot.L",.08,1.3,7],
  ["thigh.R","shin.R",.10,2.0,0], ["shin.R","foot.R",.08,1.3,9]]
 var scale_value:=_hip_height/.98
 var velocity: Vector3=Vector3(push.x,4.2 if diving else 2.2 if state=="bonk" else 0.0,push.y).limit_length(20)
 var rider: Node3D=rider_ref.get_ref()
 if rider.get("velocity") is Vector3:velocity.y=maxf(velocity.y,minf(24,rider.velocity.y))
 for i in specs.size():
  var spec: Array=specs[i];var bone: int=sk.find_bone(spec[0])
  if bone<0:original.set_meta("party_physics_unavailable",true);finish();return
  var bone_world:=sk.global_transform*sk.get_bone_global_pose(bone)
  var body_frame:=bone_world.orthonormalized()
  var radius: float=spec[2]*scale_value
  var shape: Shape3D
  if spec[1]=="":
   shape=SphereShape3D.new();shape.radius=radius
   if spec[0]=="head":
    var fit: Transform3D=sk.get_meta("kit_head_fit",Transform3D.IDENTITY)
    var center:=fit*Vector3(0,1.642,-.015)
    body_frame.origin=(sk.global_transform*sk.get_bone_global_pose(bone)*sk.get_bone_global_rest(bone).affine_inverse())*center
    shape.radius=clampf(maxf(radius,.114*fit.basis.get_scale().x/.93+.01),.12,.24)
  else:
   var end:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone(spec[1])).origin
   var length_value:=bone_world.origin.distance_to(end)
   shape=CapsuleShape3D.new();shape.radius=radius;shape.height=maxf(radius*2,length_value+radius*.5)
   body_frame.origin=(bone_world.origin+end)*.5
   body_frame.basis=Basis(Quaternion(body_frame.basis.y.normalized(),(end-bone_world.origin).normalized()))*body_frame.basis
  var body:=BODY.new();body.name=str(spec[0]).replace(".","_");body.set_meta("party_ragdoll_body",true)
  body.pose_ref=weakref(self);body.segment=i;body.mass=spec[3]
  body.collision_layer=0;body.collision_mask=rider.collision_mask
  body.continuous_cd=true;body.max_contacts_reported=3;body.can_sleep=false
  body.linear_damp=.25;body.angular_damp=1.2
  var material:=PhysicsMaterial.new();material.friction=.55;material.bounce=.08;body.physics_material_override=material
  var collider:=CollisionShape3D.new();collider.shape=shape;body.add_child(collider)
  physics_root.add_child(body);body.global_transform=body_frame
  body.reset_physics_interpolation()
  body.linear_velocity=velocity
  body.angular_velocity=_heading*Vector3(-3.8 if diving else .8,0,direction*1.8) if state!="upright" else Vector3.ZERO
  bodies.append(body)
  physics_frames.append(body_frame)
  records.append({"bone":spec[0],"offset":body_frame.affine_inverse()*bone_world,"parent":int(spec[4]),"joint":bone_world.origin})
  physical_bones[spec[0]]=true
  bone_records[spec[0]]=i
 for i in range(1,bodies.size()):
  var record: Dictionary=records[i];var parent: int=record.parent
  record.anchor_a=bodies[parent].global_transform.affine_inverse()*Vector3(record.joint)
  record.anchor_b=bodies[i].global_transform.affine_inverse()*Vector3(record.joint)
  var joint: Joint3D
  if str(record.bone).begins_with("forearm"):
   # Elbows bend and forearms roll for a two-handed grip. A single world-axis
   # hinge incorrectly locks pronation and makes the physical gun twist out
   # of its supporting hand. The frame follows the upper arm's anatomy.
   var elbow:=ConeTwistJoint3D.new();elbow.swing_span=2.5;elbow.twist_span=1.6
   joint=elbow
  elif str(record.bone).begins_with("shin") and rider.mode=="longboard":
   # The sideways board stance bends the knees across the heading, where the
   # hinge below would lock them. A bounded cone permits that stance;
   # ordinary walking, skating and pedalling retain their knee hinges.
   var knee:=ConeTwistJoint3D.new();knee.swing_span=2.8;knee.twist_span=1.6
   joint=knee
  elif str(record.bone).begins_with("shin"):
   var hinge:=HingeJoint3D.new()
   hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT,true)
   # Joint zero is the pose at construction, which may already be seated
   # with a deeply bent knee. Keep anatomical extension/flexion limits rather
   # than preventing the pedal stroke from straightening that initial bend.
   var bend:=bodies[parent].global_basis.y.signed_angle_to(bodies[i].global_basis.y,_heading.x)
   # Godot's hinge angle is the opposite sign of the segment bend around X.
   hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER,-.12+bend)
   hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER,2.8+bend)
   joint=hinge
  else:
   var cone:=ConeTwistJoint3D.new();cone.swing_span=1.1 if i==2 else .45 if i==1 else 2.9 if str(record.bone).begins_with("upper_arm") else 2.05;cone.twist_span=.85 if i==2 else .4 if i==1 else 1.1
   joint=cone
  if joint is ConeTwistJoint3D:
   # Soft angular stops avoid an explosive correction when a prone head or
   # shoulder meets the floor. Linear anchors stay constrained, and bounded
   # angular spans plus active muscles still limit the resting pose.
   joint.bias=.05;joint.relaxation=.7
  physics_root.add_child(joint)
  # Knees hinge around the leg's transverse axis. Cone twist is its local X:
  # align that with the segment's length so bending belongs to the swing cone.
  joint.global_transform=Transform3D(_heading*Basis(Vector3.UP,PI/2) if joint is HingeJoint3D else _heading,record.joint)
  if joint is ConeTwistJoint3D:joint.global_basis=bodies[i].global_basis.orthonormalized()*Basis(Vector3.BACK,PI/2)
  joint.node_a=joint.get_path_to(bodies[parent]);joint.node_b=joint.get_path_to(bodies[i])
  joint.exclude_nodes_from_collision=true;joints.append(joint)

func _prepare_dive(sk: Skeleton3D):
 sk.reset_bone_poses()
 var indices: Dictionary=rig_maps[0].indices
 for side in ["L","R"]:
  CONTACT.turn(sk,indices,"upper_arm."+side,2.55)
  CONTACT.turn(sk,indices,"forearm."+side,.35)
  CONTACT.turn(sk,indices,"thigh."+side,.12)
  CONTACT.turn(sk,indices,"shin."+side,-.75)
 for record: Dictionary in records:
  var frame: Transform3D=sk.get_bone_global_pose(indices[record.bone])*record.offset.affine_inverse()
  dive_orientations.append(frame.basis.orthonormalized())
  dive_centers.append(frame.origin-sk.get_bone_global_rest(indices.hips).origin)

func _sample_owner(dt: float):
 var rider: Node3D=rider_ref.get_ref()
 var movement:=rider.global_position-_rider_at
 _translation_step=movement
 if movement.length()>6.0:
  # A respawn reuses the rig at its new animated pose. It never sweeps loose
  # bodies between distant venues or waits for them to catch up.
  safety_resets+=1;teleport_resets+=1;_rider_at=rider.global_position;reset_at_owner();return
 _rider_at=rider.global_position;_heading=rider.global_basis.orthonormalized()
 var velocity: Vector3=rider.get("velocity") if rider.get("velocity") is Vector3 else Vector3.ZERO
 if not rider.is_multiplayer_authority():
  # Replication arrives in packets. A zero-displacement tick followed by a
  # position packet must not kick every limb with alternating stop/go impulses.
  velocity=_owner_velocity.lerp(movement/maxf(dt,.0001),1-exp(-12.0*dt))
  # Vertical speed already accompanies movement snapshots. Use that owned
  # value for launch/landing edges instead of differentiating packet jumps.
  velocity.y=rider.motion_hint.x
 var next_velocity:=velocity.limit_length(64)
 # Characters inherit steering acceleration as a shared impulse, including
 # a loose body turning in the air. Applying steering only to the tethered
 # hips lets the chain drift metres away during a sustained player turn.
 # The remaining velocity is physical motion relative to that moving frame;
 # this keeps a boosted Cup rider's body from repeatedly lagging behind.
 var carry: Vector3=next_velocity-_owner_velocity
 if state!="upright":carry.y=0 # the solver owns ordinary falling gravity
 carry=carry.limit_length(40)*.90
 if state!="upright":carry=_no_overshoot(carry,next_velocity)
 if carry.length_squared()>.0001:
  for body in bodies:body.apply_central_impulse(carry*body.mass)
 var grounded: bool=rider.grounded() if rider.is_multiplayer_authority() else rider.motion_hint.y>.5
 if state!="upright" and (next_velocity.y>1.5 or not grounded) and next_velocity.y-_owner_velocity.y>4.0:
  # Pads, air hops and airborne rim deflections can reverse or redirect a
  # fall in one tick. Grounded floor stops do not transfer this impulse:
  # the limbs must reach their own contacts.
  # Transfer that support impulse to the whole loose body, not only its
  # tethered hips. Match actual momentum: some limbs may already have
  # struck the pad, so replaying the capsule's entire fall-to-jump delta
  # would launch them twice. Relative limb motion and joint solving remain.
  var average:=0.0;var mass:=0.0
  for body in bodies:average+=body.linear_velocity.y*body.mass;mass+=body.mass
  var lift:=clampf(next_velocity.y-average/maxf(mass,.001),0.0,64.0)
  if lift>.01:
   momentum_transfers+=1
   # A hard relaunch (trampoline, stomp throw) moves the whole loose body as
   # one: limbs that were still swinging or slamming the pad keep only a small
   # relative velocity, so the uniform lift cannot tear a joint apart.
   if lift>RELAUNCH_COHERE:_cohere_bodies(RELAUNCH_RELATIVE)
   for body in bodies:body.apply_central_impulse(Vector3.UP*lift*body.mass)
 elif state!="upright" and not grounded and next_velocity.y<0:
  # Falling past a pad rim (a ring-out) can leave limbs snagged on the rim while
  # the capsule drops away; pull the whole loose body after it once it lags by
  # more than FALL_CATCHUP so it never trips the 4.5 m drift reset.
  var sink:=0.0;var weight:=0.0
  for body in bodies:sink+=body.linear_velocity.y*body.mass;weight+=body.mass
  var lag:=next_velocity.y-sink/maxf(weight,.001)
  if lag< -FALL_CATCHUP:
   momentum_transfers+=1
   for body in bodies:body.apply_central_impulse(Vector3.UP*(lag+FALL_CATCHUP)*body.mass)
 _owner_velocity=next_velocity
 var flatten:=smoothstep(0,.28,elapsed) if state!="upright" else 0.0
 var height:=lerpf(_hip_height,.30 if diving else .38,flatten)
 _anchor=rider.global_position+Vector3.UP*height

# A loose body in a free fall (a ring-out off a pad edge) may graze the rim and
# trail its fast-dropping capsule by more than the ordinary leash for the few
# ticks before the authoritative return; snapping it then would be the visible
# glitch. Everywhere else the ordinary 4.5 m leash applies.
func _drift_limit() -> float:
 return FALL_DRIFT_LIMIT if state=="fall" and _owner_velocity.y< -FREE_FALL_SPEED else DRIFT_LIMIT

# The shared steering carry assumes the loose body already moves with the
# capsule. After a one-tick capsule spike (a dive push that then stops dead in
# the air) it does not, and the full reverse delta would fling it the other way
# past the capsule. Never push the body's mean horizontal velocity beyond the
# capsule's own.
func _no_overshoot(carry: Vector3,target: Vector3) -> Vector3:
 var flat:=Vector3(carry.x,0,carry.z)
 if flat.length_squared()<.0001:return carry
 var average:=Vector3.ZERO;var mass:=0.0
 for body in bodies:average+=body.linear_velocity*body.mass;mass+=body.mass
 if mass<=.001:return carry
 average/=mass
 var room:=Vector3(target.x-average.x,0,target.z-average.z).dot(flat.normalized())
 flat=flat.normalized()*clampf(room,0.0,flat.length())
 return Vector3(flat.x,carry.y,flat.z)

# Clamp every segment's velocity to within `relative` of the rig's mass-weighted
# average (momentum-preserving for the average; no positions change).
func _cohere_bodies(relative: float):
 var average:=Vector3.ZERO;var mass:=0.0
 for body in bodies:average+=body.linear_velocity*body.mass;mass+=body.mass
 if mass<=.001:return
 average/=mass
 for body in bodies:body.linear_velocity=average+(body.linear_velocity-average).limit_length(relative)

func _update_targets(dt: float,first:=false):
 if live_rigs.is_empty() or not is_instance_valid(live_rigs[0]):return
 var live: Skeleton3D=live_rigs[0]
 if physics_poses.size()!=animated_poses[0].size():physics_poses.resize(animated_poses[0].size())
 for i in physics_poses.size():physics_poses[i]=animated_poses[0][i]
 for i in physics_local.size():
  var parent: int=bone_parents[i]
  physics_local[i]=physics_poses[parent].affine_inverse()*physics_poses[i] if parent>=0 else physics_poses[i]
 for i in records.size():
  var bone:=live.find_bone(records[i].bone)
  var target: Transform3D=live.global_transform*animated_poses[0][bone]*records[i].offset.affine_inverse()
  var sample:=target.origin
  # The solver consumes these goals on its next step. Advancing the moving
  # frame by one step keeps the rider at the controls at Cup speeds, while
  # the actual jointed bodies still resolve every intervening collision.
  target.origin+=_owner_velocity*dt
  if first:
   targets.append(target);target_velocities.append(_owner_velocity);target_samples.append(sample);target_spins.append(Vector3.ZERO)
  else:
   # Differentiate the unpredicted animation sample. A sudden controller
   # stop must not count the removed lead as extra backward limb velocity.
   var local_velocity: Vector3=((sample-target_samples[i]-_translation_step)/maxf(.0001,dt)).limit_length(16)
   var turn:=target.basis.orthonormalized().get_rotation_quaternion()*targets[i].basis.orthonormalized().get_rotation_quaternion().inverse()
   if turn.w<0:turn=-turn
   var spin: Vector3=turn.get_axis()*turn.get_angle()/maxf(.0001,dt)
   target_spins[i]=spin.limit_length(12) if spin.is_finite() else Vector3.ZERO
   target_velocities[i]=_owner_velocity+local_velocity
   targets[i]=target;target_samples[i]=sample

func reset_at_owner(preserve_velocity:=false):
 if not _initialized:return
 if not is_instance_valid(original) or live_rigs.is_empty() or not is_instance_valid(live_rigs[0]):finish();return
 var rider: Node3D=rider_ref.get_ref()
 _rider_at=rider.global_position;_heading=rider.global_basis.orthonormalized();_owner_velocity=_owner_velocity if preserve_velocity and _owner_velocity.is_finite() else Vector3.ZERO
 _translation_step=Vector3.ZERO
 _recover_left=-1;state="upright";diving=false;_muscle=1;elapsed=0;_fall_speed=0;_air_time=0;_soft_left=0
 name="PartyBodyPhysics"
 _update_targets(1.0/60.0)
 for i in bodies.size():
  bodies[i].global_transform=targets[i].orthonormalized();bodies[i].linear_velocity=_owner_velocity;bodies[i].angular_velocity=Vector3.ZERO
  bodies[i].reset_physics_interpolation()
 # The copy and its vehicle must not retain a pre-respawn parent history.
 rider.reset_physics_interpolation();copy.reset_physics_interpolation()

func bone_world_transform(source: Skeleton3D,bone_name: String) -> Transform3D:
 # Gameplay contacts may need the current solved wrist between rendered
 # frames. This reads bodies directly without dirtying either skin/LOD rig.
 if bone_records.has(bone_name):
  var index: int=bone_records[bone_name]
  return bodies[index].global_transform*records[index].offset
 if not is_instance_valid(source) or animated_poses.is_empty():return Transform3D.IDENTITY
 var bone:=source.find_bone(bone_name)
 if bone<0:return source.global_transform
 var parent: int=bone_parents[bone]
 if parent<0:return source.global_transform*physics_local[bone]
 return bone_world_transform(source,bone_names[parent])*physics_local[bone]

func contacts_valid() -> bool:
 # Scoring can run before this node's late physics callback. Reject a broken
 # current solve immediately, rather than trusting the previous tick's guard.
 if finished or not _initialized or bodies.size()!=MAX_BODIES:return false
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(rider):return false
 for i in bodies.size():
  if not is_instance_valid(bodies[i]):return false
  physics_frames[i]=bodies[i].global_transform
  if not physics_frames[i].is_finite() or physics_frames[i].origin.distance_to(rider.global_position)>4.5:return false
 for i in range(1,records.size()):
  var record: Dictionary=records[i]
  if (physics_frames[record.parent]*record.anchor_a).distance_to(physics_frames[i]*record.anchor_b)>MAX_JOINT_DRIFT:return false
 return true

func render_bone_world_transform(source: Skeleton3D,bone_name: String) -> Transform3D:
 # The last completed presentation snapshot, including physics interpolation.
 # This is for visible attachments/review; scoring continues to use raw bodies.
 var index:=source.find_bone(bone_name) if is_instance_valid(source) else -1
 return render_world[index] if index>=0 and index<render_world.size() else Transform3D.IDENTITY

func integrate_body(body: RigidBody3D,state: PhysicsDirectBodyState3D):
 var dt:=state.step
 if not state.linear_velocity.is_finite():state.linear_velocity=Vector3.ZERO
 if not state.angular_velocity.is_finite():state.angular_velocity=Vector3.ZERO
 var index: int=body.segment
 var muscle:=_muscle
 if muscle>.01 and targets.size()>index:
  var goal:=targets[index]
  # Active muscles support body weight and follow the clip's angular speed.
  # Loose/falling bodies receive neither compensation nor animation torque.
  var acceleration:=((goal.origin-state.transform.origin)*280.0+(target_velocities[index]-state.linear_velocity)*30.0-state.total_gravity).limit_length(150)
  state.apply_central_force(acceleration*body.mass*muscle)
  var rotation_error:=goal.basis.orthonormalized().get_rotation_quaternion()*state.transform.basis.get_rotation_quaternion().inverse()
  if rotation_error.w<0:rotation_error=-rotation_error
  var correction:=rotation_error.get_axis()*rotation_error.get_angle()
  if correction.is_finite():state.angular_velocity+=(correction*100.0+(target_spins[index]-state.angular_velocity)*14.0)*muscle*dt
 if body.segment==0 and muscle<.99:
  var error:=_anchor-state.transform.origin
  var acceleration: Vector3=(error*95.0+(_owner_velocity-state.linear_velocity)*15.0).limit_length(100)
  state.apply_central_force(acceleration*body.mass*(1.0-muscle))
 elif muscle<.99:
  # Carry the crew's momentum through a steering change without pulling a
  # collided hand/foot through a wall to its animated position.
  var carry:=_owner_velocity-state.linear_velocity;carry.y=0
  state.apply_central_force(carry.limit_length(12)*body.mass*2.0*(1.0-muscle))
 if diving and muscle<.99:
  # Muscles reach into takeoff; they relax once the launch has unfolded.
  # Guidance fades completely after takeoff so a struck shoulder can roll.
  var tilt: float=-1.42*smoothstep(0,.22,elapsed)
  var aim: Basis=_heading*Basis(Vector3.RIGHT,tilt)*dive_orientations[index]
  var error:=aim.get_rotation_quaternion()*state.transform.basis.get_rotation_quaternion().inverse()
  if error.w<0:error=-error
  var angular:=error.get_axis()*error.get_angle()
  var launch:=1-smoothstep(.25,.55,elapsed)
  var strength: float=(220 if index==0 else 120 if index==1 else 90)*launch
  if angular.is_finite():state.angular_velocity+=(angular*strength-state.angular_velocity*minf(18,strength*.14))*(1-muscle)*dt
  if index>0:
   var reach: Vector3=bodies[0].global_position+_heading*Basis(Vector3.RIGHT,tilt)*dive_centers[index]
   state.apply_central_force(((reach-state.transform.origin)*70.0+(_owner_velocity-state.linear_velocity)*5.0).limit_length(75)*body.mass*launch*(1-muscle))
 state.linear_velocity=_owner_velocity+(state.linear_velocity-_owner_velocity).limit_length(32)
 state.angular_velocity=state.angular_velocity.limit_length(11.0)

func _brace_contacts(dt: float):
 if state=="upright":return
 # Once one segment is touching a wall, the rest of the chain must yield
 # its remaining inward momentum too. A stopped head's next motion cast
 # alone cannot see that load. Tangential motion and rotation remain free.
 var velocity:=Vector3.ZERO;var mass:=0.0
 for body in bodies:velocity+=body.linear_velocity*body.mass;mass+=body.mass
 velocity/=maxf(mass,.001)
 _contact_normals.clear()
 for body in bodies:
  var direct:=PhysicsServer3D.body_get_direct_state(body.get_rid())
  for i in direct.get_contact_count():
   var normal:=direct.get_contact_local_normal(i)
   if absf(normal.y)>=.55 or velocity.dot(normal)>=-1:continue
   var found:=false
   for previous in _contact_normals:
    if previous.dot(normal)>.8:found=true;break
   if not found:_contact_normals.append(normal)
 for normal in _contact_normals:
  brace_events+=1
  var correction:=normal*minf(20,-velocity.dot(normal)*.9)
  for body in bodies:body.apply_central_impulse(correction*body.mass)
 # At a coarse physics step, a joint chain can push a single stopped CCD
 # segment through a surface. Share the impending normal deceleration
 # across the body before solving. Floor response keeps a small inward
 # remainder so actual foot/limb contacts settle the body without hovering. This changes momentum, never transforms;
 # the actual contacts and joints still determine the tumble and slide.
 _brace_corrections.clear()
 for body in bodies:
  brace_queries+=1
  if not body.test_move(body.global_transform,body.linear_velocity*dt,_brace_collision,.008):continue
  var normal:=_brace_collision.get_normal()
  # A falling body can share its vertical deceleration even if recovery
  # has just begun. When the body is no longer falling, a downward-moving
  # recovering limb must not lift the whole rig.
  if normal.y>.55 and _muscle>.20 and velocity.dot(normal)> -3.0:continue
  var correction:=normal*maxf(0,-_brace_collision.get_remainder().dot(normal)/dt)*(.9 if normal.y>.55 else 1.0)
  if correction.length_squared()<.09:continue
  var found:=false
  for i in _brace_corrections.size():
   if _brace_corrections[i].normalized().dot(normal)>.8:
    found=true;break
  if not found:_brace_corrections.append(correction)
 for correction in _brace_corrections:
  brace_events+=1
  for body in bodies:body.apply_central_impulse(correction.limit_length(20)*body.mass)

func impact(normal:=Vector3.UP,strength:=6.0):
 if finished or not normal.is_finite() or not is_finite(strength) or normal.length_squared()<.01:return
 if _last_impact_frame==Engine.get_physics_frames():return
 _last_impact_frame=Engine.get_physics_frames()
 # Capsule contact is just a small shared launch cue. Actual limb impacts
 # are resolved by the engine and do not need gameplay RPCs.
 if bodies.size()>1:
  bodies[1].apply_impulse(normal.normalized()*clampf(strength*.10,0,.9),_heading*Vector3(.16,.12,0))

func recover(seconds:=RECOVERY):
 if finished or _recover_left>=0:return
 _recover_duration=clampf(seconds,.28,.40);_recover_left=_recover_duration

func _physics_process(dt: float):
 if finished or not _initialized:return
 if not is_instance_valid(original) or not is_instance_valid(copy):finish();return
 var rider: Node3D=rider_ref.get_ref()
 if not is_instance_valid(rider):finish();return
 var party: Node=party_ref.get_ref() if party_ref else null
 var paused_by_host: bool=is_instance_valid(party) and party.get("state") is Dictionary and party.state.get("circuit_paused",false)
 var locked: bool=paused_by_host or rider.parked or rider.get_meta("party_physics_hold",false)
 if locked!=_locked:
  _locked=locked
  if locked:
   _held_velocities.clear()
   for body in bodies:_held_velocities.append([body.linear_velocity,body.angular_velocity]);body.freeze=true
  else:
   for i in bodies.size():
    bodies[i].freeze=false
    if i<_held_velocities.size():bodies[i].linear_velocity=_held_velocities[i][0];bodies[i].angular_velocity=_held_velocities[i][1]
   _held_velocities.clear()
 if locked:
  _rider_at=rider.global_position
  return
 elapsed+=maxf(0,dt)
 for body in bodies:
  if body.collision_mask!=rider.collision_mask:body.collision_mask=rider.collision_mask
 _sample_owner(dt)
 if finished:return
 _update_targets(dt)
 var remote_dive: float=float(rider.get("_dive_t"))
 var fresh_remote_dive: bool=not _remote_dive_seen or remote_dive>=float(rider.DIVE_DURATION)-.45
 if not rider.is_multiplayer_authority() and (state!="dive" or _recover_left>=0) and fresh_remote_dive and remote_dive>RECOVERY and remote_dive>_last_remote_dive+.05:
  # The movement snapshot may precede the reliable dive effect. Present it
  # once from either ordering; never write the peer's timer or capsule. A
  # late correction of an old slide timer cannot replay a recovering dive.
  # A first observation may be mid-dive; subsequent starts are near takeoff.
  var push:=Vector2(_owner_velocity.x,_owner_velocity.z)
  if push.length()<1:push=Vector2(-_heading.z.x,-_heading.z.z)*10
  activate("dive",push,float(rider.get("_dive_t")))
 _last_remote_dive=remote_dive
 var grounded_value: bool=rider.grounded() if rider.is_multiplayer_authority() else rider.motion_hint.y>.5
 var vy: float=rider.velocity.y if rider.is_multiplayer_authority() else rider.motion_hint.x
 _soft_left=maxf(0,_soft_left-dt)
 if not grounded_value:
  _air_time+=dt;_fall_speed=minf(_fall_speed,vy)
  if state=="upright" and vy< -7.5 and _air_time>.20:activate("fall",Vector2(_owner_velocity.x,_owner_velocity.z),.65)
  elif state=="fall" and vy>1.5:recover(.18) # a deliberate air-hop/launch regains its active pose
 elif _air:
  if _fall_speed< -6:react(Vector3.UP*minf(7,-_fall_speed*.35),.28)
  if state=="fall":recover(.22)
  _fall_speed=0;_air_time=0
 _air=not grounded_value
 if _recover_left>=0:
  _recover_left=maxf(0,_recover_left-dt)
  _muscle=smoothstep(0,1,1.0-_recover_left/_recover_duration)
  if _recover_left<=0:
   state="upright";diving=false;name="PartyBodyPhysics";_recover_left=-1;elapsed=0
 elif state not in ["upright","fall"] and ((diving and float(rider.get("_dive_t"))<=RECOVERY) or elapsed>=duration-RECOVERY):
  recover(RECOVERY)
 else:_muscle=(.55 if _air else 1.0)*(.35 if _soft_left>0 else 1.0) if state=="upright" else 0.0
 _brace_contacts(dt)
 # An unexpected disconnected joint or grossly stale peer never drags a
 # detached body across the map. Early visual recovery cannot move a player.
 var leash:=_drift_limit()
 for i in bodies.size():
  physics_frames[i]=bodies[i].global_transform
  if not physics_frames[i].is_finite() or physics_frames[i].origin.distance_to(rider.global_position)>leash:
   safety_resets+=1;drift_resets+=1;reset_at_owner(true);return
 last_joint_error=0
 for i in range(1,records.size()):
  var record: Dictionary=records[i]
  last_joint_error=maxf(last_joint_error,(physics_frames[record.parent]*record.anchor_a).distance_to(physics_frames[i]*record.anchor_b))
 peak_joint_error=maxf(peak_joint_error,last_joint_error)
 if last_joint_error>MAX_JOINT_DRIFT:
  # A pathological contact must never display disconnected limbs. Reuse the
  # safe active stance at the capsule; this cannot move or stun its owner.
  joint_resets+=1;safety_resets+=1;reset_at_owner(true)
 # Skin output runs once at render cadence. Contacts use bone_world_transform
 # to sample the same physical wrist without depending on rendered frames.

func _process(_dt: float):
 if finished or not _initialized:return
 if not is_instance_valid(original):finish();return
 original.visible=false
 _mirror_visual()
 for capture in captures:
  if is_instance_valid(capture) and capture.get_index()!=capture.get_parent().get_child_count()-1:capture.get_parent().move_child(capture,-1)
 _sync_skeletons()
 _sync_layers()

func _sync_skeletons():
 # Build the solved hierarchy once, then write local poses to both LOD skins.
 # set_bone_global_pose would repeatedly rebuild ancestor transforms for each
 # segment; local writes defer that work to one normal skeleton update.
 for i in bone_names.size():
  var parent: int=bone_parents[i];var body_index: int=bone_bodies[i]
  render_world[i]=bodies[body_index].get_global_transform_interpolated()*records[body_index].offset if body_index>=0 else render_world[parent]*physics_local[i]
  render_local[i]=render_world[parent].affine_inverse()*render_world[i] if parent>=0 else render_world[i]
 for map_index in rig_maps.size():
  var sk: Skeleton3D=rig_maps[map_index].skeleton
  var inverse:=sk.global_transform.affine_inverse()
  for i in bone_names.size():
   var local: Transform3D=inverse*render_world[i] if bone_parents[i]<0 else render_local[i]
   sk.set_bone_pose_position(i,local.origin);sk.set_bone_pose_rotation(i,local.basis.orthonormalized().get_rotation_quaternion());sk.set_bone_pose_scale(i,local.basis.get_scale())
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider) and rider.mode=="skates":
  for i in mini(rig_maps.size(),vehicle_rigs.size()):rider.sync_skate_feet(rig_maps[i].skeleton,vehicle_rigs[i][1])

func _sync_layers():
 var active: bool=original.get_meta("first_person_active",false)
 if active==_first_person:return
 _first_person=active
 var rider: Node=rider_ref.get_ref()
 var own_layer: int=preload("res://player/first_person_visual.gd").head_layer(rider)
 for record: Array in _layers:
  if is_instance_valid(record[0]):record[0].layers=own_layer if active and int(record[1])!=0 else (1 if int(record[1])==own_layer else int(record[1]))

func finish():
 if finished:return
 if is_instance_valid(original):original.remove_meta("party_physical_source")
 for body in bodies:
  if is_instance_valid(body):body.freeze=true;body.collision_mask=0
 if is_instance_valid(registry):registry.unregister(self)
 for capture in captures:
  if is_instance_valid(capture):
   capture.active=false
   if capture.get_parent():capture.get_parent().remove_child(capture)
   capture.queue_free()
 captures.clear()
 super.finish()

func _exit_tree():
 if is_instance_valid(original):original.remove_meta("party_physical_source")
 for capture in captures:
  if is_instance_valid(capture):capture.active=false;capture.queue_free()
 captures.clear()
 if is_instance_valid(registry):registry.unregister(self)
 super._exit_tree()
