extends Node
# The same contact language used in Cup riding also follows ordinary traversal.
# Racing owns its existing modifier; this helper never stacks another one on it.
const FEEL=preload("res://player/feel_prefs.gd")
const CONTACT=preload("res://player/contact_pose.gd")
class BodyModifier extends SkeletonModifier3D:
 var lease: WeakRef
 var indices: Dictionary={}
 var scale_value:=1.0
 func _ready():
  var sk:=get_skeleton()
  if sk==null:return
  for bone in ["hips","spine","thigh.L","thigh.R","shin.L","shin.R","foot.L","foot.R","upper_arm.L","upper_arm.R","forearm.L","forearm.R","hand.L","hand.R"]:
   var index:=sk.find_bone(bone)
   if index>=0:indices[bone]=index
  if indices.has("hips"):scale_value=clampf(sk.get_bone_global_rest(indices.hips).origin.y/.98,.5,1.8)
 func _process_modification_with_delta(_dt: float):
  var motion: Node=lease.get_ref() if lease else null
  var sk:=get_skeleton()
  if not is_instance_valid(motion) or sk==null or not motion.enabled:return
  CONTACT.apply(sk,indices,scale_value,motion.tuck,motion.crouch,motion.launch,motion.planted,motion.inertia)
var rider_ref: WeakRef
var visual_ref: WeakRef
var modifiers: Array[BodyModifier]=[]
var enabled:=false
var planted:=true
var tuck:=0.0
var crouch:=0.0
var launch:=0.0
var inertia:=0.0
var _air:=false
var _sampled:=false
var _fall_speed:=0.0
var _launch_left:=0.0
var _compression:=0.0
var _compression_speed:=0.0
var _last_speed:=0.0
var _finished:=false

func setup(rider: Node3D):
 rider_ref=weakref(rider)
 if not rider.jump_started.is_connected(_takeoff):rider.jump_started.connect(_takeoff)
 set_process(false)

func _takeoff():
 if not FEEL.reduce_motion():_launch_left=.18

func _clear():
 for modifier in modifiers:
  if not is_instance_valid(modifier):continue
  modifier.active=false
  if modifier.get_parent():modifier.get_parent().remove_child(modifier)
  modifier.queue_free()
 modifiers.clear()

func _install(rider: Node3D):
 _clear();visual_ref=weakref(rider.visual)
 var rigs: Array[Skeleton3D]=[]
 if is_instance_valid(rider.rider_skel):rigs.append(rider.rider_skel)
 if is_instance_valid(rider.rider_lod1):
  for rig in rider.rider_lod1.find_children("*","Skeleton3D",true,false):rigs.append(rig)
 for sk in rigs:
  if sk.find_bone("hips")<0 or sk.find_bone("thigh.L")<0:continue
  var modifier:=BodyModifier.new();modifier.name="BodyContactModifier";modifier.lease=weakref(self);modifier.active=false;sk.add_child(modifier);modifiers.append(modifier)

func sync(dt: float):
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(rider) or not is_instance_valid(rider.visual):return
 if FEEL.reduce_motion() or rider.party_stats.get("racing",false) or rider.mode in ["plane","jetpack"]:
  enabled=false;tuck=0;crouch=0;launch=0;inertia=0;_compression=0;_compression_speed=0;_sampled=false
  if not modifiers.is_empty():_clear()
  return
 dt=clampf(dt,.0001,.1)
 if modifiers.is_empty() or visual_ref==null or visual_ref.get_ref()!=rider.visual:_install(rider)
 enabled=not rider.parked and not rider.party_locked and rider.knock_t<=0 and rider._dive_t<=0 and rider.toybox_holder=="" and rider._toybox_throw_t<=0 and rider.trick_kind=="" and rider.hold_clip==""
 planted=bool(rider.motion_hint.y>.5) if not rider.is_multiplayer_authority() else rider.grounded()
 var vy: float=rider.velocity.y if rider.is_multiplayer_authority() else rider.motion_hint.x
 var air:=not planted
 if air:
  _fall_speed=minf(_fall_speed,vy)
  if not _air:_launch_left=.18
 elif _air and _sampled:
  _compression_speed=minf(8.0,maxf(0,-_fall_speed)*.75);_fall_speed=0
 _air=air;_sampled=true
 _launch_left=maxf(0,_launch_left-dt)
 launch=sin((1.0-_launch_left/.18)*PI) if _launch_left>0 else 0.0
 var target: float=(.24 if rider.mode=="walk" else .65)*(.65+.35*(1-clampf(absf(vy)/8.0,0,1))) if air else 0.0
 tuck=lerpf(tuck,target,1-exp(-14*dt))
 var steps:=maxi(1,ceili(dt*120));var step:=dt/steps
 for i in steps:
  _compression_speed+=(-_compression*90.0-_compression_speed*12.0)*step
  _compression=clampf(_compression+_compression_speed*step,0,1.0)
 crouch=launch*.35+_compression
 var acceleration:=clampf((absf(rider.speed)-_last_speed)/dt,-20,20)
 _last_speed=absf(rider.speed)
 inertia=lerpf(inertia,acceleration*.005 if planted and rider.mode!="walk" else 0.0,1-exp(-9*dt))
 var moving:=enabled and tuck+crouch+launch+absf(inertia)>.0001
 for modifier in modifiers:
  if is_instance_valid(modifier):
   var sk:=modifier.get_skeleton()
   modifier.active=moving and is_instance_valid(sk) and (sk==rider.rider_skel if rider.visual.get_meta("party_physical_source",false) else sk.is_visible_in_tree())

func _exit_tree():
 _finished=true;_clear()
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider) and rider.jump_started.is_connected(_takeoff):rider.jump_started.disconnect(_takeoff)
