extends SceneTree
const HELD=preload("res://party/held_blaster_pose.gd")
var rider: Node3D
var toy: Node3D
var checks:=0
var failures:=0
var evidence: Array=[]
var negative:=false
func _initialize():call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label,"detail":detail})
 print("HELD88 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func sample(direction: Vector3,clip:="idle",phase:=.1):
 rider.rider_anim.play(clip,0);rider.rider_anim.seek(phase,true);rider.rider_skel.force_update_all_bone_transforms()
 toy.set_aim(direction);toy._process(.1)
 if not negative:
  for modifier in toy.modifiers:modifier._process_modification_with_delta(.016)
func physical_checks(label: String):
 var sk: Skeleton3D=rider.rider_skel
 var right:=sk.get_bone_global_pose(sk.find_bone("hand.R")).origin
 var left:=sk.get_bone_global_pose(sk.find_bone("hand.L")).origin
 var exact:=sk.global_transform.affine_inverse()*toy.global_transform
 var lift:=right.y-sk.get_bone_global_rest(sk.find_bone("hand.R")).origin.y
 check(lift>.20,label+" raises the trigger hand into a held stance",lift)
 check(right.distance_to(exact*HELD.RIGHT_GRIP)<.001 and left.distance_to(exact*HELD.LEFT_GRIP)<.001,label+" both actual wrists contact the rigid tool grips",{"right":right.distance_to(exact*HELD.RIGHT_GRIP),"left":left.distance_to(exact*HELD.LEFT_GRIP)})
 if label.ends_with("idle"):
  check(rider.to_local(toy.to_global(Vector3(0,.04,.23))).z< -.05,label+" stock remains in front of the shirt instead of protruding through the back")
 var lengths:=true
 for side in ["L","R"]:
  var upper:=sk.find_bone("upper_arm."+side);var fore:=sk.find_bone("forearm."+side);var hand:=sk.find_bone("hand."+side)
  var a:=sk.get_bone_global_rest(upper).origin.distance_to(sk.get_bone_global_rest(fore).origin)
  var b:=sk.get_bone_global_rest(fore).origin.distance_to(sk.get_bone_global_rest(hand).origin)
  lengths=lengths and absf(sk.get_bone_global_pose(upper).origin.distance_to(sk.get_bone_global_pose(fore).origin)-a)<.002 and absf(sk.get_bone_global_pose(fore).origin.distance_to(sk.get_bone_global_pose(hand).origin)-b)<.002
 check(lengths,label+" bends both elbows while preserving actual limb lengths")
func run():
 negative="--negative=no-arm-pose" in OS.get_cmdline_user_args()
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 preload("res://player/feel_prefs.gd").set_reduce_motion(false)
 for build_name in ["male","female"]:
  rider=load("res://player/player.gd").new();rider.name="1";rider.appearance=rider.normalize({"build":build_name,"outfit":"casual"});root.add_child(rider);rider.set_physics_process(false)
  toy=preload("res://party/toy_visuals.gd").weapon("foam");toy.name="PartyToy";toy.set_meta("weapon","foam");rider.add_child(toy);toy.set_process(false)
  check(toy.modifiers.size()==2,build_name+" original main and LOD rigs own one held-arm modifier each")
  sample(Vector3.FORWARD);physical_checks(build_name+" idle")
  if negative:rider.free();await process_frame;print("HELD88_NEGATIVE failures=",failures);quit(int(failures>0));return
  var before: Vector3=rider.rider_skel.get_bone_global_pose(rider.rider_skel.find_bone("foot.R")).origin
  sample(Vector3(-.4,.25,-1).normalized(),"motion/run",.25);physical_checks(build_name+" running aim")
  var foot: Vector3=rider.rider_skel.get_bone_global_pose(rider.rider_skel.find_bone("foot.R")).origin
  check(foot.distance_to(before)>.05,build_name+" running legs remain animated under the held upper-body pose")
  sample(Vector3.UP);sample(Vector3.UP);sample(Vector3.UP)
  check(absf(toy._pitch)<=.551 and absf(toy._yaw)<=.701 and toy.transform.is_finite(),build_name+" extreme aim remains anatomically bounded")
  sample(Vector3.FORWARD);var pose_before: Transform3D=toy.transform
  toy.fire(Vector3.FORWARD);sample(Vector3.FORWARD)
  check(toy.recoil>0 and toy.transform.origin.distance_to(pose_before.origin)>.001 and toy.transform.origin.distance_to(pose_before.origin)<.12,build_name+" shot moves the held gun and both wrists with bounded recoil")
  for i in 4:sample(Vector3.FORWARD)
  check(toy.recoil==0,build_name+" recoil recovers without accumulating drift")
  preload("res://player/feel_prefs.gd").set_reduce_motion(true);toy.fire();sample(Vector3.FORWARD)
  check(toy.recoil==0 and toy.pose_enabled,build_name+" Reduced Motion keeps the readable grip and removes recoil")
  preload("res://player/feel_prefs.gd").set_reduce_motion(false)
  var velocity: Vector3=rider.velocity;var position: Vector3=rider.position;rider.set_multiplayer_authority(2)
  toy.fire(Vector3(.2,.3,-1).normalized());sample(Vector3(.2,.3,-1).normalized())
  check(rider.velocity==velocity and rider.position==position and toy.pose_enabled,build_name+" remote shot poses cannot move the owned capsule")
  rider.set_multiplayer_authority(1);rider.visual.set_meta("first_person_active",true);toy._process(0)
  var layer:=preload("res://player/first_person_visual.gd").head_layer(rider)
  check(toy.pieces.all(func(piece):return piece.layers==layer),build_name+" own first-person camera masks the weapon with the full local rig")
  rider.visual.set_meta("first_person_active",false);sample(Vector3.FORWARD)
  rider.dive(Vector2(0,-8));var dive: Node=rider.get_node("PartyDivePose");dive.set_process(false);dive._process(.2);toy._process(.016)
  var sk: Skeleton3D=dive.skeletons[0];var wrist: Vector3=(sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.R"))).origin
  check(not toy.pose_enabled and toy.visible and toy.to_global(HELD.RIGHT_GRIP).distance_to(wrist)<.001,build_name+" dive hands retain the tool without overriding the active puppet")
  rider.reset_party_bounce();sample(Vector3.FORWARD)
  check(toy.pose_enabled and toy.visible and toy.modifiers.size()==2,build_name+" recovery restores the original grip once")
  var old_rig: Skeleton3D=rider.rider_skel;rider._build_visual();toy._process(.016);sample(Vector3.FORWARD)
  check(toy.modifiers.size()==2 and not is_instance_valid(old_rig) and toy.modifiers[0].get_skeleton()==rider.rider_skel,build_name+" costume rebuild replaces arm leases without stale skeleton references")
  var rig: Skeleton3D=rider.rider_skel;rider.remove_child(toy);toy.free()
  rider.rider_anim.play("idle",0);rider.rider_anim.seek(.1,true);rig.force_update_all_bone_transforms()
  check(rig.find_children("HeldBlasterModifier","",true,false).is_empty() and rig.get_bone_global_pose(rig.find_bone("hand.R")).origin.y<1.1,build_name+" teardown removes modifiers and restores unarmed Story arms")
  rider.free();await process_frame
 FileAccess.open("res://../build/b88/movement/held-blaster.json",FileAccess.WRITE).store_string(JSON.stringify({"checks":checks,"failures":failures,"evidence":evidence},"  "))
 print("HELD88_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
