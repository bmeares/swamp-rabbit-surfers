extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B23_SWIM ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
 for suffix in ["rider_casual","rider_casual_lod1","rider_wardrobe_male","rider_wardrobe_male_lod1","rider_wardrobe_female","rider_wardrobe_female_lod1"]:
  var rig=load("res://assets/v2/rider/"+suffix+".glb").instantiate();root.add_child(rig)
  var sk:Skeleton3D=rig.find_children("*","Skeleton3D",true,false)[0]
  var ap:AnimationPlayer=rig.find_children("*","AnimationPlayer",true,false)[0]
  ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
  load("res://player/water_motion.gd").install(ap,sk)
  for clip in ["swim","tread","dive"]:
   var anim=ap.get_animation("water/"+clip)
   var finite:=true
   var loops:=true
   for t in anim.get_track_count():
    if anim.track_get_type(t)==Animation.TYPE_POSITION_3D:
     for k in anim.track_get_key_count(t):finite=finite and anim.track_get_key_value(t,k).is_finite()
     loops=loops and anim.track_get_key_value(t,0).distance_to(anim.track_get_key_value(t,32))<.0001
   check(finite and (clip=="dive" or loops),clip+suffix+" finite continuous poses")
   ap.play("water/"+clip,0);ap.seek(anim.length*.25,true);ap.advance(0);sk.force_update_all_bone_transforms()
   var head:Vector3=sk.get_bone_global_pose(sk.find_bone("head")).origin
   var hips:Vector3=sk.get_bone_global_pose(sk.find_bone("hips")).origin
   check(head.y>0 if clip!="dive" else head.y<0,clip+suffix+" head surface position "+str(head))
   check(absf(head.z-hips.z)>.3 if clip!="tread" else head.y-hips.y>.4,clip+suffix+" body orientation")
   var lengths:=true
   for i in sk.get_bone_count():
    var parent:int=sk.get_bone_parent(i)
    if parent<0:continue
    var expected:float=sk.get_bone_global_rest(i).origin.distance_to(sk.get_bone_global_rest(parent).origin)
    var actual:float=sk.get_bone_global_pose(i).origin.distance_to(sk.get_bone_global_pose(parent).origin)
    lengths=lengths and absf(expected-actual)<.005
   check(lengths,clip+suffix+" bone lengths preserved")
  rig.queue_free();await process_frame
 await inspect_player()
 quit(1 if failures else 0)

func inspect_player():
 var player=load("res://player/player.gd").new();player.name="1";player.mode="walk";root.add_child(player)
 player.set_physics_process(false);player.parked=true
 for clip in ["water/swim","water/tread","water/dive"]:
  player.hold_clip=clip;player._animate(.016)
  check(player.rider_anim.current_animation==clip,"player selects "+clip)
  check(player.rider_anim_lod1.current_animation==clip,"LOD player selects "+clip)
 player.hold_clip="water/swim";player.sprinting=true;player._animate(.016)
 check(player.rider_anim.speed_scale>1 and player.rider_anim_lod1.speed_scale==player.rider_anim.speed_scale,"sprint stroke synchronized")
 player.hold_clip="";player.sprinting=false;player.parked=false;player._animate(.016)
 check(not player.rider_anim.current_animation.begins_with("water/"),"water exit restores locomotion")
 player.queue_free();await process_frame
