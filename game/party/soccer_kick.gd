extends Node3D
# Rest-proportion leg IK. The displayed toe and the authoritative strike use
# the same pose, including a backswing, planted support foot and follow-through.
const CLIP:="party_kick/kick"
const LENGTH:=.50
const CONTACT:=.18
var party: Node
var rider: Node3D
var rider_id:=""
var skeletons: Array[Skeleton3D]=[]
var animators: Array[AnimationPlayer]=[]
var previous:=-99.0
var _manual:=false
var _callback_modes: Array[int]=[]
var _contact_local:=Vector3.INF
static var _clips: Dictionary={}

func setup(owner: Node,actor: Node3D,id: String):
 party=owner; rider=actor; rider_id=id
 process_priority=150
 _install(actor.get("rider_anim"),actor.get("rider_skel"))
 var lod: Node3D=actor.get("rider_lod1")
 if is_instance_valid(lod):
  var rigs: Array=lod.find_children("*","Skeleton3D",true,false)
  if not rigs.is_empty(): _install(actor.get("rider_anim_lod1"),rigs[0])
func _install(animator: AnimationPlayer,skeleton: Skeleton3D):
 if not is_instance_valid(animator) or not is_instance_valid(skeleton) or skeleton.find_bone("foot.R")<0: return
 if not animator.has_animation_library("party_kick"):
  var library:=AnimationLibrary.new()
  var path:=String(animator.get_node(animator.root_node).get_path_to(skeleton))
  library.add_animation("kick",_clip(skeleton,path)); animator.add_animation_library("party_kick",library)
 skeletons.append(skeleton); animators.append(animator); _callback_modes.append(animator.callback_mode_process)
 if skeletons.size()==1: _contact_local=pose(skeleton,CONTACT)["toe.R"].origin
static func _clip(skeleton: Skeleton3D,path: String) -> Animation:
 var signature: Array=[path]
 for bone in skeleton.get_bone_count(): signature.append([skeleton.get_bone_name(bone),skeleton.get_bone_parent(bone),skeleton.get_bone_rest(bone)])
 var key:=hash(signature)
 if _clips.has(key) and _clips[key].signature==signature: return _clips[key].animation
 var animation:=bake(skeleton,path)
 if _clips.size()>=32: _clips.erase(_clips.keys()[0])
 _clips[key]={"signature":signature,"animation":animation}
 return animation
static func _curve(seconds: float) -> Vector3:
 var times: Array=[0.0,.09,CONTACT,.28,LENGTH]
 var offsets: Array=[Vector3.ZERO,Vector3(0,.18,.40),Vector3(0,.34,-.70),Vector3(0,.43,-.74),Vector3.ZERO]
 for index in range(1,times.size()):
  if seconds<=float(times[index]): return offsets[index-1].lerp(offsets[index],smoothstep(float(times[index-1]),float(times[index]),seconds))
 return Vector3.ZERO
static func pose(skeleton: Skeleton3D,seconds: float) -> Dictionary:
 var rest: Dictionary={}
 for bone in skeleton.get_bone_count(): rest[skeleton.get_bone_name(bone)]=skeleton.get_bone_global_rest(bone)
 var scale: float=rest.hips.origin.y/.98
 var envelope:=sin(clampf(seconds/LENGTH,0,1)*PI)
 var hips: Vector3=rest.hips.origin+Vector3(.055,-.075,-.03)*scale*envelope
 var twist:=Basis(Vector3.UP,-.13*envelope)*Basis(Vector3.RIGHT,-.08*envelope)
 var spine: Vector3=hips+(rest.spine.origin-rest.hips.origin)
 var neck: Vector3=spine+twist*(rest.neck.origin-rest.spine.origin)
 var head: Vector3=neck+twist*(rest.head.origin-rest.neck.origin)
 var positions: Dictionary={"hips":hips,"spine":spine,"neck":neck,"head":head}
 var ends: Dictionary={"head":head+Vector3.UP*.23*scale}
 for side in ["L","R"]:
  var sign_side:=1.0 if side=="L" else -1.0
  var hip: Vector3=hips+rest["thigh."+side].origin-rest.hips.origin
  var ankle: Vector3=rest["foot."+side].origin+(_curve(seconds)*scale if side=="R" else Vector3(.015,0,-.035)*scale*envelope)
  var upper: float=rest["thigh."+side].origin.distance_to(rest["shin."+side].origin)
  var lower: float=rest["shin."+side].origin.distance_to(rest["foot."+side].origin)
  if hip.distance_to(ankle)>upper+lower-.001: ankle=hip+(ankle-hip).normalized()*(upper+lower-.001)
  positions["thigh."+side]=hip
  positions["shin."+side]=preload("res://player/locomotion.gd").joint(hip,ankle,upper,lower,Vector3.FORWARD)
  positions["foot."+side]=ankle
  var toe_pitch: float=-.18*envelope if side=="R" else 0.0
  positions["toe."+side]=ankle+Basis(Vector3.RIGHT,toe_pitch)*(rest["toe."+side].origin-rest["foot."+side].origin)
  ends["toe."+side]=positions["toe."+side]+Vector3(0,0,-.09)*scale
  var shoulder: Vector3=neck+twist*(rest["upper_arm."+side].origin-rest.neck.origin)
  var wrist:=shoulder+Vector3(sign_side*(.06+.18*envelope),-.40,sign_side*.18*envelope)*scale
  upper=rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
  lower=rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
  if shoulder.distance_to(wrist)>upper+lower-.001: wrist=shoulder+(wrist-shoulder).normalized()*(upper+lower-.001)
  positions["upper_arm."+side]=shoulder
  positions["forearm."+side]=preload("res://player/locomotion.gd").joint(shoulder,wrist,upper,lower,Vector3.BACK)
  positions["hand."+side]=wrist
  ends["hand."+side]=wrist+(wrist-positions["forearm."+side]).normalized()*.09*scale
 var endpoints: Dictionary={"hips":"spine","spine":"neck","neck":"head"}
 for side in ["L","R"]:
  for pair in [["upper_arm","forearm"],["forearm","hand"],["thigh","shin"],["shin","foot"],["foot","toe"]]: endpoints[pair[0]+"."+side]=pair[1]+"."+side
 var poses: Dictionary={}
 for bone in skeleton.get_bone_count():
  var key:=skeleton.get_bone_name(bone); var original: Transform3D=rest[key]
  var at: Vector3=positions.get(key,original.origin)
  var end: Vector3=positions[endpoints[key]] if endpoints.has(key) else ends.get(key,at+Vector3.UP)
  var original_end: Vector3=rest[endpoints[key]].origin if endpoints.has(key) else original.origin+original.basis.y*(end-at).length()
  poses[key]=Transform3D(Basis(Quaternion((original_end-original.origin).normalized(),(end-at).normalized()))*original.basis,at)
 return poses
static func bake(skeleton: Skeleton3D,path: String) -> Animation:
 var animation:=Animation.new(); animation.length=LENGTH
 var tracks: Dictionary={}
 for bone in skeleton.get_bone_count():
  var key:=skeleton.get_bone_name(bone)
  var rotation:=animation.add_track(Animation.TYPE_ROTATION_3D); var position:=animation.add_track(Animation.TYPE_POSITION_3D)
  animation.track_set_path(rotation,NodePath(path+":"+key)); animation.track_set_path(position,NodePath(path+":"+key)); tracks[key]=[rotation,position]
 for frame in 26:
  var seconds:=frame*.02; var poses:=pose(skeleton,seconds)
  for bone in skeleton.get_bone_count():
   var key:=skeleton.get_bone_name(bone); var parent:=skeleton.get_bone_parent(bone)
   var local: Transform3D=poses[skeleton.get_bone_name(parent)].affine_inverse()*poses[key] if parent>=0 else poses[key]
   animation.rotation_track_insert_key(tracks[key][0],seconds,local.basis.get_rotation_quaternion())
   animation.position_track_insert_key(tracks[key][1],seconds,local.origin)
 return animation
# Seek once per distinct sample; manual playback prevents drift between the
# physics/contact caller and the render caller at the same replicated timestamp.
func _sample(seconds: float,restarted: bool):
 if not _manual:
  for index in animators.size():
   var animator:=animators[index]
   if not is_instance_valid(animator): continue
   _callback_modes[index]=animator.callback_mode_process
   animator.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  _manual=true
 for index in animators.size():
  var animator:=animators[index]
  if not is_instance_valid(animator): continue
  var changed:=restarted or animator.current_animation!=CLIP
  if changed: animator.play(CLIP,0)
  if changed or not is_equal_approx(animator.current_animation_position,seconds):
   animator.seek(seconds,true)
   var skeleton:=skeletons[index]
   if is_instance_valid(skeleton): skeleton.force_update_all_bone_transforms()
func _release():
 if not _manual: return
 for index in animators.size():
  var animator:=animators[index]
  if is_instance_valid(animator): animator.callback_mode_process=_callback_modes[index]
 _manual=false
func sync(elapsed: float):
 if not is_instance_valid(rider) or not is_instance_valid(party): return
 var row: Dictionary=party.state.get("roster",{}).get(rider_id,{})
 var started:=float(row.get("kick_at",-99)); var seconds:=elapsed-started
 if party.state.get("phase","")=="playing" and seconds>=0 and seconds<LENGTH:
  rider.hold_clip=CLIP
  _sample(seconds,started!=previous)
 else:
  if rider.hold_clip==CLIP: rider.hold_clip=""
  _release()
 previous=started
func strike_point() -> Vector3:
 if not skeletons.is_empty() and is_instance_valid(skeletons[0]):
  var skeleton:=skeletons[0]
  return skeleton.global_transform*_contact_local
 return rider.global_transform*Vector3(-.13,.45,-.90) if is_instance_valid(rider) else Vector3.INF
func finish():
 _release()
 if is_instance_valid(rider) and rider.hold_clip==CLIP: rider.hold_clip=""
 if get_parent(): get_parent().remove_child(self)
 queue_free()
func _process(_dt: float):
 if not is_instance_valid(party) or party.state.is_empty() or party.state.get("kind","")!="soccer" or not party.state.get("roster",{}).has(rider_id): finish(); return
 sync(party._game_module().visual_time())
