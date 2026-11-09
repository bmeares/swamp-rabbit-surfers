extends Node
# A small post-animation modifier on the existing rigs. No cloned rider,
# animation rebakes, manual AnimationPlayer seeks or skeleton signal callbacks.
const FEEL=preload("res://player/feel_prefs.gd")
const CONTACT=preload("res://player/contact_pose.gd")
const SOUND=preload("res://party/racing_ride_sound.gd")
class HopModifier extends SkeletonModifier3D:
 var lease: WeakRef
 var indices: Dictionary={}
 var scale_value:=1.0
 var applied_frames:=0
 func _ready():
  var sk:=get_skeleton()
  if sk==null:return
  for name_value in ["hips","spine","neck","head","thigh.L","thigh.R","shin.L","shin.R","foot.L","foot.R","upper_arm.L","upper_arm.R","forearm.L","forearm.R","hand.L","hand.R"]:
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
  if tuck+crouch+launch+absf(owner.inertia)+absf(owner.corner_lean)+owner.speed_tuck<.0001:return
  applied_frames+=1
  # Finish unfolding a deep airborne tuck before planting soles and grips.
  CONTACT.apply(sk,indices,scale_value,tuck,crouch,launch,owner.planted and tuck<.45,owner.inertia)
  owner.corner_pose(sk,indices,scale_value)
var game_ref: WeakRef
var rider_ref: WeakRef
var _visual: WeakRef
var modifiers: Array[HopModifier]=[]
var enabled:=false
var tuck:=0.0
var crouch:=0.0
var launch:=0.0
var landing:=0.0
var planted:=false
var inertia:=0.0
var corner_lean:=0.0
var speed_tuck:=0.0
var _heading:=0.0
var _heading_ready:=false
var sound: Node
var _last_speed:=0.0
var _compression:=0.0
var _compression_speed:=0.0
var _launch_left:=0.0
var _landing_left:=0.0
var _air:=false
var _fall_speed:=0.0
var _finished:=false
func setup(game: RefCounted,rider: Node3D):
 game_ref=weakref(game);rider_ref=weakref(rider);process_priority=140
 sound=SOUND.new();sound.name="RaceMotionSound";add_child(sound)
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
 enabled=false;tuck=0;crouch=0;launch=0;landing=0;inertia=0;corner_lean=0;speed_tuck=0;_heading_ready=false;_compression=0;_compression_speed=0;_air=false;_fall_speed=0;_launch_left=0;_landing_left=0
func corner_pose(sk: Skeleton3D,indices: Dictionary,scale_value: float):
 # The torso leads a real turn while the hands and soles remain at their
 # current animated contacts. This works on both existing wardrobe rigs.
 var chains: Array=[]
 if planted:
  for side in ["L","R"]:
   for names in [["thigh."+side,"shin."+side,"foot."+side],["upper_arm."+side,"forearm."+side,"hand."+side]]:
    if names.all(func(n):return indices.has(n)):
     chains.append([names,[sk.get_bone_global_pose(indices[names[0]]),sk.get_bone_global_pose(indices[names[1]]),sk.get_bone_global_pose(indices[names[2]])]])
 if indices.has("hips"):
  var index: int=indices.hips;var hip:=sk.get_bone_global_pose(index)
  hip.origin.x-=corner_lean*.075*scale_value
  hip.origin.y-=(absf(corner_lean)*.025+speed_tuck*.025)*scale_value
  sk.set_bone_global_pose(index,hip)
 if indices.has("spine"):
  var index: int=indices.spine;var spine:=sk.get_bone_global_pose(index)
  spine.basis=Basis(Vector3.BACK,corner_lean*.12)*Basis(Vector3.RIGHT,-speed_tuck*.08)*spine.basis
  sk.set_bone_global_pose(index,spine)
 if indices.has("head"):
  var index: int=indices.head;var head:=sk.get_bone_global_pose(index)
  head.basis=Basis(Vector3.BACK,-corner_lean*.065)*head.basis;sk.set_bone_global_pose(index,head)
 if planted:
  for chain_data: Array in chains:CONTACT.chain(sk,indices,chain_data[0],chain_data[1])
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
 if is_instance_valid(sound):sound.sync(dt,game,rider)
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
   landing=clampf(-_fall_speed/9.0,.25,1.0);_landing_left=.32;_compression_speed=landing*8.0;_fall_speed=0.0
  _air=airborne;planted=not airborne
  _launch_left=maxf(0,_launch_left-dt);_landing_left=maxf(0,_landing_left-dt)
  launch=sin((1.0-_launch_left/.18)*PI) if _launch_left>0 else 0.0
  var target:=.65+.35*(1-clampf(absf(vy)/8.0,0,1)) if airborne else 0.0
  tuck=lerpf(tuck,target,1-exp(-14*dt))
  var steps:=maxi(1,ceili(dt*120));var step:=dt/steps
  for index in steps:
   _compression_speed+=(-_compression*90.0-_compression_speed*12.0)*step
   _compression=clampf(_compression+_compression_speed*step,0,1.0)
  crouch=launch*.4+_compression
  var acceleration:=clampf((absf(rider.speed)-_last_speed)/maxf(dt,.0001),-20,20)
  inertia=lerpf(inertia,acceleration*.005 if planted else 0.0,1-exp(-9*dt))
  _last_speed=absf(rider.speed)
  var yaw_rate:=wrapf(rider.rotation.y-_heading,-PI,PI)/maxf(dt,.001) if _heading_ready else 0.0
  _heading=rider.rotation.y;_heading_ready=true
  var corner:=clampf(yaw_rate*absf(rider.speed)/18.0,-1,1)
  # Air counter-lean settles toward neutral; the existing full-body lean and
  # flight pitch still belong to player animation, never to physical steering.
  corner_lean=lerpf(corner_lean,corner*(1.0 if planted else -.35),1-exp(-8*dt))
  speed_tuck=lerpf(speed_tuck,clampf((absf(rider.speed)-10.0)/12.0,0,1) if planted else 0.0,1-exp(-5*dt))
 else:
  _reset_pose()
 for modifier in modifiers:
  if is_instance_valid(modifier):
   var sk:=modifier.get_skeleton()
   modifier.active=enabled and tuck+crouch+launch+absf(inertia)+absf(corner_lean)+speed_tuck>.0001 and is_instance_valid(sk) and (sk==rider.rider_skel if visual.get_meta("party_physical_source",false) else sk.is_visible_in_tree())
func _process(dt: float):sync(dt)
func finish():
 if _finished:return
 _finished=true;enabled=false;tuck=0;crouch=0;launch=0
 if is_instance_valid(sound):sound.finish()
 var rider: Node=rider_ref.get_ref() if rider_ref else null
 if is_instance_valid(rider) and rider.has_signal("jump_started") and rider.is_connected("jump_started",_takeoff):rider.disconnect("jump_started",_takeoff)
 _clear_modifiers()
func _exit_tree():finish()
