extends Node3D
# The toy already belonged to its animated wrist. A two-arm grip now raises
# that wrist into a held stance; the puppet hand owns the tool during tumbles.
const HELD=preload("res://party/held_blaster_pose.gd")
const FEEL=preload("res://player/feel_prefs.gd")
const FIRST=preload("res://player/first_person_visual.gd")
var modifiers: Array[SkeletonModifier3D]=[]
var pieces: Array[MeshInstance3D]=[]
var pose_enabled:=false
var following_physics:=false
var aim_basis:=Basis.IDENTITY
var recoil:=0.0
var _rider: WeakRef
var _visual: WeakRef
var _rig: WeakRef
var _right_hand:=-1
var _right_rest:=Basis.IDENTITY
var _scale:=1.0
var _aim:=Vector3.ZERO
var _aim_age:=99.0
var _yaw:=0.0
var _pitch:=0.0
var _kick:=0.0
var _layer:=-1
var _held:=false

func _ready():
 process_priority=165
 var rider: Node3D=get_parent()
 if not rider is CharacterBody3D:set_process(false);return
 _rider=weakref(rider);_held=str(get_meta("weapon",""))=="foam"
 for child in get_children():
  if child is MeshInstance3D:pieces.append(child)
 aim_basis=rider.global_basis.orthonormalized()
 _install(rider)

func set_aim(direction: Vector3):
 if not direction.is_finite() or direction.length_squared()<.001:return
 _aim=direction.normalized();_aim_age=0

func fire(direction:=Vector3.ZERO):
 _kick=1.0
 set_aim(direction)

func _clear():
 for modifier in modifiers:
  if not is_instance_valid(modifier):continue
  modifier.active=false
  if modifier.get_parent():modifier.get_parent().remove_child(modifier)
  modifier.queue_free()
 modifiers.clear()

func _install(rider: Node3D):
 _clear()
 var sk: Skeleton3D=rider.get("rider_skel")
 if not is_instance_valid(sk) or not is_instance_valid(rider.get("visual")):return
 _visual=weakref(rider.visual);_rig=weakref(sk);_right_hand=sk.find_bone("hand.R")
 if _right_hand<0:return
 _right_rest=sk.get_bone_global_rest(_right_hand).basis
 var hips:=sk.find_bone("hips")
 _scale=clampf(sk.get_bone_global_rest(hips).origin.y/.98,.6,1.6) if hips>=0 else 1.0
 # Mounted toys retain their wrist attachment; they never steal vehicle grips.
 if rider.mode!="walk" or not _held:return
 var modifier:=HELD.new();modifier.name="HeldBlasterModifier";modifier.setup(self,true);sk.add_child(modifier);modifiers.append(modifier)
 var lod: Node=rider.get("rider_lod1")
 if is_instance_valid(lod):
  for rig: Skeleton3D in lod.find_children("*","Skeleton3D",true,false):
   modifier=HELD.new();modifier.name="HeldBlasterModifier";modifier.setup(self,false);rig.add_child(modifier);modifiers.append(modifier)

func _follow_hand(sk: Skeleton3D):
 var hand:=sk.find_bone("hand.R")
 if hand<0:return
 var grip:=sk.global_transform*sk.get_bone_global_pose(hand)
 var basis_at:=grip.basis*sk.get_bone_global_rest(hand).basis.inverse()
 global_transform=Transform3D(basis_at.scaled(Vector3.ONE*_scale),grip.origin-basis_at*HELD.RIGHT_GRIP*_scale)

func _process(dt: float):
 var rider: Node3D=_rider.get_ref() if _rider else null
 if not is_instance_valid(rider):return
 if _visual==null or _visual.get_ref()!=rider.get("visual"):_install(rider)
 var sk: Skeleton3D=_rig.get_ref() if _rig else null
 if not is_instance_valid(sk):visible=false;return
 dt=clampf(dt,0,.1);_aim_age+=dt;_kick=move_toward(_kick,0,dt*7)
 recoil=0.0 if FEEL.reduce_motion() else _kick
 var pose: Node=rider.get_node_or_null("PartyDivePose")
 if pose==null:pose=rider.get_node_or_null("PartyBonkPose")
 var body: Node=rider.get_node_or_null("PartyBodyPhysics")
 pose_enabled=_held and pose==null and rider.mode=="walk" and (rider.get("visual").visible or body!=null)
 following_physics=pose!=null or body!=null
 visible=rider.get("visual").visible or following_physics
 for modifier in modifiers:
  if is_instance_valid(modifier):modifier.active=pose_enabled
 if pose_enabled:
  var direction:=rider.global_basis.orthonormalized().inverse()*_aim if _aim_age<1.2 else Vector3.FORWARD
  var yaw:=clampf(atan2(-direction.x,-direction.z),-.70,.70)
  var pitch:=clampf(asin(clampf(direction.y,-1,1)),-.55,.55)
  var weight:=1.0-exp(-18*dt)
  _yaw=lerp_angle(_yaw,yaw,weight);_pitch=lerpf(_pitch,pitch,weight)
  aim_basis=rider.global_basis.orthonormalized()*Basis(Vector3.UP,_yaw)*Basis(Vector3.RIGHT,_pitch+recoil*.06)
 if pose==null:pose=body
 var rendered_physics: bool=pose!=null and pose.has_method("render_bone_world_transform")
 top_level=rendered_physics
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF if rendered_physics else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
 if pose!=null and not pose.skeletons.is_empty():_follow_hand(pose.skeletons[0])
 elif not pose_enabled:_follow_hand(sk)
 var own_layer: int=FIRST.head_layer(rider)
 var layer: int=own_layer if own_layer!=0 and rider.visual.get_meta("first_person_active",false) else 1
 if _layer!=layer:
  _layer=layer
  for piece in pieces:piece.layers=layer

func _exit_tree():
 pose_enabled=false;_clear()
