extends Node
# A small post-animation modifier on the existing rigs. No cloned rider,
# animation rebakes, manual AnimationPlayer seeks or skeleton signal callbacks.
const FEEL=preload("res://player/feel_prefs.gd")
class HopModifier extends SkeletonModifier3D:
 var lease: WeakRef
 var indices: Dictionary={}
 var scale_value:=1.0
 var applied_frames:=0
 func _ready():
  var sk:=get_skeleton()
  if sk==null:return
  for name_value in ["hips","spine","thigh.L","thigh.R","shin.L","shin.R","foot.L","foot.R","upper_arm.L","upper_arm.R","forearm.L","forearm.R"]:
   var index:=sk.find_bone(name_value)
   if index>=0:indices[name_value]=index
  if indices.has("hips"):scale_value=clampf(sk.get_bone_global_rest(indices.hips).origin.y/.98,.5,1.8)
 func _turn(sk: Skeleton3D,bone: String,angle: float):
  if not indices.has(bone) or absf(angle)<.00001:return
  var index: int=indices[bone];var pose:=sk.get_bone_global_pose(index)
  pose.basis=Basis(Vector3.RIGHT,angle)*pose.basis;sk.set_bone_global_pose(index,pose)
 func _process_modification_with_delta(_dt: float):
  var owner: Node=lease.get_ref() if lease else null
  var sk:=get_skeleton()
  if not is_instance_valid(owner) or sk==null or not owner.enabled:return
  var tuck: float=owner.tuck;var crouch: float=owner.crouch;var launch: float=owner.launch
  if tuck+crouch+launch<.0001:return
  applied_frames+=1
  if indices.has("hips"):
   var index: int=indices.hips;var pose:=sk.get_bone_global_pose(index)
   pose.origin.y-=(.11*tuck+.052*crouch)*scale_value;sk.set_bone_global_pose(index,pose)
  _turn(sk,"spine",-.13*tuck-.07*crouch+.035*launch)
  for side in ["L","R"]:
   _turn(sk,"thigh."+side,.85*tuck+.36*crouch)
   _turn(sk,"shin."+side,-1.45*tuck-.72*crouch)
   _turn(sk,"foot."+side,.60*tuck+.36*crouch)
   _turn(sk,"upper_arm."+side,.10*tuck-.08*launch)
   _turn(sk,"forearm."+side,-.16*tuck-.12*crouch)
var game_ref: WeakRef
var rider_ref: WeakRef
var _visual: WeakRef
var modifiers: Array[HopModifier]=[]
var enabled:=false
var tuck:=0.0
var crouch:=0.0
var launch:=0.0
var landing:=0.0
var _launch_left:=0.0
var _landing_left:=0.0
var _air:=false
var _fall_speed:=0.0
var _finished:=false
func setup(game: RefCounted,rider: Node3D):
 game_ref=weakref(game);rider_ref=weakref(rider);process_priority=140
 if rider.has_signal("jump_started") and not rider.is_connected("jump_started",_takeoff):rider.connect("jump_started",_takeoff)
 _install()
func _clear_modifiers():
 for modifier in modifiers:
  if not is_instance_valid(modifier):continue
  modifier.active=false
  if modifier.get_parent():modifier.get_parent().remove_child(modifier)
  modifier.queue_free()
 modifiers.clear()
func _reset_pose():
 enabled=false;tuck=0;crouch=0;launch=0;landing=0;_air=false;_fall_speed=0;_launch_left=0;_landing_left=0
func _install():
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 if not is_instance_valid(rider):return
 var visual: Node3D=rider.get("visual")
 if not is_instance_valid(visual):return
 _clear_modifiers();_visual=weakref(visual)
 # An inactive modifier still makes Skeleton3D back up every bone each frame.
 # Reduced motion owns no modifier children, including on the unused LOD rig.
 if FEEL.reduce_motion():return
 var rigs: Array[Skeleton3D]=[]
 var main_rig: Skeleton3D=rider.get("rider_skel")
 if is_instance_valid(main_rig):rigs.append(main_rig)
 var lod: Node=rider.get("rider_lod1")
 if is_instance_valid(lod):
  for rig in lod.find_children("*","Skeleton3D",true,false):
   if rig not in rigs:rigs.append(rig)
 for sk in rigs:
  if sk.find_bone("hips")<0 or sk.find_bone("thigh.L")<0:continue
  var modifier:=HopModifier.new();modifier.name="RaceHopModifier";modifier.lease=weakref(self);modifier.active=false;sk.add_child(modifier);modifiers.append(modifier)
func _takeoff():
 if _finished or FEEL.reduce_motion():return
 _launch_left=.18
func sync(dt: float):
 if _finished:return
 var rider: Node3D=rider_ref.get_ref() if rider_ref else null
 var game: RefCounted=game_ref.get_ref() if game_ref else null
 if not is_instance_valid(rider) or game==null or not is_instance_valid(game.party):finish();queue_free();return
 if str(rider.party_stats.get("race_vehicle",""))=="":finish();queue_free();return
 var visual: Node3D=rider.get("visual")
 if is_instance_valid(visual) and (_visual==null or _visual.get_ref()!=visual):_install()
 if FEEL.reduce_motion():
  _reset_pose()
  if not modifiers.is_empty():_clear_modifiers()
  return
 if modifiers.is_empty() and is_instance_valid(visual):_install()
 if get_tree().paused or bool(game.party.state.get("circuit_paused",false)):return
 enabled=game.party.state.get("phase","")=="playing"
 dt=clampf(dt,0,.1)
 if enabled:
  var floor_y: float=game.surface_y(Vector2(rider.global_position.x,rider.global_position.z))
  var above:=rider.global_position.y-floor_y if is_finite(floor_y) else 0.0
  var vy: float=rider.velocity.y
  var airborne:=above>.55 or vy>1.0 or (_air and above>.16)
  if airborne and not _air:_launch_left=.18
  if airborne:_fall_speed=minf(_fall_speed,vy)
  elif _air:
   landing=clampf(-_fall_speed/9.0,.25,1.0);_landing_left=.22;_fall_speed=0.0
  _air=airborne
  _launch_left=maxf(0,_launch_left-dt);_landing_left=maxf(0,_landing_left-dt)
  launch=sin((1.0-_launch_left/.18)*PI) if _launch_left>0 else 0.0
  var target:=.65+.35*(1-clampf(absf(vy)/8.0,0,1)) if airborne else 0.0
  tuck=lerpf(tuck,target,1-exp(-14*dt))
  crouch=launch*.4+landing*sin((_landing_left/.22)*PI) if _landing_left>0 else launch*.4
 else:
  tuck=0;crouch=0;launch=0;landing=0;_air=false;_fall_speed=0;_launch_left=0;_landing_left=0
 for modifier in modifiers:
  if is_instance_valid(modifier):
   var sk:=modifier.get_skeleton()
   modifier.active=enabled and tuck+crouch+launch>.0001 and is_instance_valid(sk) and sk.is_visible_in_tree()
func _process(dt: float):sync(dt)
func finish():
 if _finished:return
 _finished=true;enabled=false;tuck=0;crouch=0;launch=0
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider) and rider.has_signal("jump_started") and rider.is_connected("jump_started",_takeoff):rider.disconnect("jump_started",_takeoff)
 _clear_modifiers()
func _exit_tree():finish()
