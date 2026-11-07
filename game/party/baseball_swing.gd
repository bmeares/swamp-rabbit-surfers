extends Node3D
# The bat belongs to the animated wrist. Both arms, shoulders and torso swing;
# gameplay samples the same posed wrist/shaft that the renderer displays.
const CLIP := "party_bat/swing"
const READY := "party_bat/ready"
const LENGTH := .66
const CONTACT_TIME := .28
const REACH := 1.65
var party: Node
var rider: Node3D
var rider_id := ""
var skeletons: Array[Skeleton3D] = []
var animators: Array[AnimationPlayer] = []
var grips: Array[BoneAttachment3D] = []
var previous := -999.0
var _manual := false
var _callback_modes: Array[int] = []
var _hand := -1
# Rig proportions and track paths define the clip. Reuse immutable clips across
# identical riders/LODs; bound the cache for future user-supplied appearances.
static var _clips: Dictionary = {}

func setup(owner: Node, actor: Node3D, id: String):
 party=owner; rider=actor; rider_id=id
 process_priority=150
 _install(actor.get("rider_anim"),actor.get("rider_skel"),false)
 var lod: Node3D=actor.get("rider_lod1")
 if is_instance_valid(lod):
  var sk: Array=lod.find_children("*","Skeleton3D",true,false)
  if not sk.is_empty(): _install(actor.get("rider_anim_lod1"),sk[0],true)

func _install(ap: AnimationPlayer, sk: Skeleton3D, lod: bool):
 if not is_instance_valid(ap) or not is_instance_valid(sk) or sk.find_bone("hand.L")<0: return
 var path:=String(ap.get_node(ap.root_node).get_path_to(sk))
 if not ap.has_animation_library("party_bat"):
  var library:=AnimationLibrary.new(); library.add_animation("swing",_clip(sk,path)); ap.add_animation_library("party_bat",library)
 if not ap.has_animation(READY): ap.get_animation_library("party_bat").add_animation("ready",ap.get_animation(CLIP))
 skeletons.append(sk); animators.append(ap); _callback_modes.append(ap.callback_mode_process)
 if _hand<0: _hand=sk.find_bone("hand.L")
 var grip:=BoneAttachment3D.new(); grip.name="PartyBatGrip"; grip.bone_name="hand.L"; sk.add_child(grip); grips.append(grip)
 var shaft:=CylinderMesh.new(); shaft.top_radius=.115; shaft.bottom_radius=.045; shaft.height=REACH
 var barrel:=MeshInstance3D.new(); barrel.mesh=shaft; barrel.position.y=REACH*.5
 var wood: StandardMaterial3D=preload("res://party/arena_art.gd").mat("wood",Color("e7bb72")); barrel.material_override=wood; grip.add_child(barrel)
 var handle:=CylinderMesh.new(); handle.top_radius=.058; handle.bottom_radius=.058; handle.height=.32
 var wrap:=MeshInstance3D.new(); wrap.mesh=handle; wrap.position.y=.12
 var tape: StandardMaterial3D=preload("res://party/arena_art.gd").mat("rubber",Color("e65775")); wrap.material_override=tape; grip.add_child(wrap)
 var knob:=SphereMesh.new(); knob.radius=.09; knob.height=.10; knob.radial_segments=12; knob.rings=6
 var cap:=MeshInstance3D.new(); cap.mesh=knob; cap.position.y=-.04; cap.material_override=tape; grip.add_child(cap)
 for mesh: MeshInstance3D in [barrel,wrap,cap]:
  mesh.visibility_range_begin=40 if lod else 0
  mesh.visibility_range_end=400 if lod else 40

static func _clip(sk: Skeleton3D,path: String) -> Animation:
 var signature: Array=[path]
 for bone in sk.get_bone_count(): signature.append([sk.get_bone_name(bone),sk.get_bone_parent(bone),sk.get_bone_rest(bone)])
 var key:=hash(signature)
 if _clips.has(key) and _clips[key].signature==signature: return _clips[key].animation
 var animation:=_bake(sk,path)
 if _clips.size()>=32: _clips.erase(_clips.keys()[0])
 _clips[key]={"signature":signature,"animation":animation}
 return animation

static func _bake(sk: Skeleton3D, path: String) -> Animation:
 var animation:=Animation.new(); animation.length=LENGTH
 var rest: Dictionary={}; var tracks: Dictionary={}
 for bone in sk.get_bone_count():
  var key:=sk.get_bone_name(bone); rest[key]=sk.get_bone_global_rest(bone)
  var rot:=animation.add_track(Animation.TYPE_ROTATION_3D); var pos:=animation.add_track(Animation.TYPE_POSITION_3D)
  animation.track_set_path(rot,NodePath(path+":"+key)); animation.track_set_path(pos,NodePath(path+":"+key)); tracks[key]=[rot,pos]
 var scale: float=rest.hips.origin.y/.98
 for frame in 25:
  var t:=frame/24.0
  var sweep:=smoothstep(.22,.64,t)
  var angle:=lerpf(-.85,-1.50,smoothstep(0,.22,t)) if t<.22 else lerpf(-1.50,1.65,sweep) if t<.64 else lerpf(1.65,-.85,smoothstep(.64,1,t))
  var bat_dir:=Vector3(sin(angle),.17,-cos(angle)).normalized()
  var grip:=Vector3(.05+sin(angle)*.38,rest["hand.L"].origin.y+.31*scale,-.10-cos(angle)*.34)
  # Rest proportions vary with outfits; the grip remains within two arm lengths.
  grip.y=rest.neck.origin.y-.31*scale
  var twist:=Basis(Vector3.UP,lerpf(-.38,.55,sweep) if t<.64 else lerpf(.55,-.38,smoothstep(.64,1,t)))
  var global_poses: Dictionary={}
  for bone in sk.get_bone_count():
   var key:=sk.get_bone_name(bone); var pose: Transform3D=rest[key]
   if key in ["spine","neck","head"] or key.begins_with("upper_arm") or key.begins_with("forearm") or key.begins_with("hand"):
    pose=Transform3D(twist,rest.hips.origin-twist*rest.hips.origin)*pose
   global_poses[key]=pose
  for side in ["L","R"]:
   var shoulder: Vector3=global_poses["upper_arm."+side].origin
   var wrist:=grip-(bat_dir*.13*scale if side=="R" else Vector3.ZERO)
   var upper: float=rest["upper_arm."+side].origin.distance_to(rest["forearm."+side].origin)
   var lower: float=rest["forearm."+side].origin.distance_to(rest["hand."+side].origin)
   if shoulder.distance_to(wrist)>upper+lower-.002: wrist=shoulder+(wrist-shoulder).normalized()*(upper+lower-.002)
   var elbow:=preload("res://player/locomotion.gd").joint(shoulder,wrist,upper,lower,Vector3(1 if side=="L" else -1,-.5,.5))
   for pair in [["upper_arm."+side,shoulder,elbow],["forearm."+side,elbow,wrist]]:
    var original: Transform3D=rest[pair[0]]
    var end: Vector3=rest["forearm."+side].origin if pair[0].begins_with("upper") else rest["hand."+side].origin
    var rotation:=Quaternion((end-original.origin).normalized(),(pair[2]-pair[1]).normalized())
    global_poses[pair[0]]=Transform3D(Basis(rotation)*original.basis,pair[1])
   var x:=bat_dir.cross(Vector3.UP).normalized(); var z:=x.cross(bat_dir).normalized()
   global_poses["hand."+side]=Transform3D(Basis(x,bat_dir,z),wrist)
  for bone in sk.get_bone_count():
   var key:=sk.get_bone_name(bone); var parent:=sk.get_bone_parent(bone)
   var local: Transform3D=global_poses[sk.get_bone_name(parent)].affine_inverse()*global_poses[key] if parent>=0 else global_poses[key]
   animation.rotation_track_insert_key(tracks[key][0],t*LENGTH,local.basis.get_rotation_quaternion())
   animation.position_track_insert_key(tracks[key][1],t*LENGTH,local.origin)
 return animation

# While Party owns a pose, only its authoritative/replicated time advances it.
# Automatic AnimationPlayer ticks used to advance between contact sampling and
# drawing, then multiple callers replayed/forced the same held pose each frame.
func _sample(clip: String,seconds: float,restarted: bool):
 if not _manual:
  for index in animators.size():
   var ap:=animators[index]
   if not is_instance_valid(ap): continue
   _callback_modes[index]=ap.callback_mode_process
   ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  _manual=true
 for index in animators.size():
  var ap:=animators[index]
  if not is_instance_valid(ap): continue
  var changed:=restarted or ap.current_animation!=clip
  if changed: ap.play(clip,0)
  if changed or not is_equal_approx(ap.current_animation_position,seconds):
   ap.seek(seconds,true)
   var sk:=skeletons[index]
   if is_instance_valid(sk): sk.force_update_all_bone_transforms()

func _release():
 if not _manual: return
 for index in animators.size():
  var ap:=animators[index]
  if is_instance_valid(ap): ap.callback_mode_process=_callback_modes[index]
 _manual=false

func sync(elapsed: float):
 if not is_instance_valid(rider) or not is_instance_valid(party): return
 var row: Dictionary=party.state.get("roster",{}).get(rider_id,{})
 var started:=float(row.get("swing_at",-99)); var phase:=elapsed-started
 var state_phase: String=party.state.get("phase","")
 if state_phase=="playing" and phase>=0 and phase<LENGTH:
  rider.hold_clip=CLIP
  _sample(CLIP,phase,started!=previous)
 elif state_phase in ["playing","countdown"]:
  var moving: bool=Vector2(rider.velocity.x,rider.velocity.z).length()>.5
  if moving and state_phase=="playing":
   if rider.hold_clip in [CLIP,READY]: rider.hold_clip=""
   _release()
  else:
   rider.hold_clip=READY
   _sample(READY,.02,false)
 else:
  if rider.hold_clip in [CLIP,READY]: rider.hold_clip=""
  _release()
 previous=started

func shaft() -> Array[Vector3]:
 if skeletons.is_empty() or not is_instance_valid(skeletons[0]): return []
 var sk: Skeleton3D=skeletons[0]
 var pose:=sk.global_transform*sk.get_bone_global_pose(_hand)
 return [pose.origin+pose.basis.y*.18,pose.origin+pose.basis.y*REACH]

func finish():
 _release()
 if is_instance_valid(rider) and rider.hold_clip in [CLIP,READY]: rider.hold_clip=""
 for grip in grips:
  if is_instance_valid(grip): grip.queue_free()
 grips.clear()
 if get_parent(): get_parent().remove_child(self)
 queue_free()

func _process(_dt: float):
 if not is_instance_valid(party) or party.state.is_empty() or party.state.get("kind","")!="baseball" or not party.state.get("roster",{}).has(rider_id): finish(); return
 var module: RefCounted=party._game_module()
 sync(module.visual_time())
