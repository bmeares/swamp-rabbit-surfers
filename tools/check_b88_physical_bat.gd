extends SceneTree
# A real simulated wrist must be both the visible bat mount and the scored shaft.
const RAGDOLL=preload("res://party/physical_ragdoll.gd")
const SWING=preload("res://party/baseball_swing.gd")
const DT:=1.0/60.0
class Round extends Node3D:
 var state: Dictionary={"kind":"baseball","phase":"playing","round":1,"elapsed":0.0,"roster":{"1":{"swing_at":-99.0,"swing_seq":0,"swing_ready":0.0}},"longball":{"phase":"attack","heat":1}}
 func _game_module():return self
 func visual_time() -> float:return float(state.elapsed)
var checks:=0
var failures:=0
var evidence: Array=[]
var rider: CharacterBody3D
var party: Round
var swing: Node
var worst_parity: Dictionary={}

func _initialize():call_deferred("run")
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);evidence.append({"ok":ok,"label":label,"detail":detail})
 print("PHYSICAL_BAT88 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func frames(count: int):
 for frame in count:
  party.state.elapsed+=DT
  rider.velocity=Vector3.DOWN*.5;rider.move_and_slide()
  swing.sync(party.state.elapsed)
  rider._animate(DT);rider._post_visual(DT)
  await physics_frame
  await process_frame
  # DummyRenderer has no frame_post_draw signal. Run the actual presentation
  # callback explicitly after physics, then validate its real attachment nodes.
  var physical: Node=RAGDOLL.find_pose(rider)
  if physical:
   physical._process(0)
   for map: Dictionary in physical.rig_maps:map.skeleton.force_update_all_bone_transforms()
  await create_timer(0).timeout
func visible_parity() -> float:
 var points: Array=swing.shaft()
 var grip: BoneAttachment3D=swing.display_grips[0]
 if points.size()!=2 or not is_instance_valid(grip):return INF
 var error:=maxf(points[0].distance_to(grip.to_global(Vector3.UP*.18)),points[1].distance_to(grip.to_global(Vector3.UP*SWING.REACH)))
 if error>float(worst_parity.get("error",-1)):
  var sk: Skeleton3D=swing.visible_skeleton(0)
  var skin_tip: Vector3=(sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L")))*(Vector3.UP*SWING.REACH)
  worst_parity={"error":error,"raw_skin":points[1].distance_to(skin_tip),"skin_attachment":skin_tip.distance_to(grip.to_global(Vector3.UP*SWING.REACH)),"raw":str(points[1]),"skin":str(skin_tip),"grip":str(grip.to_global(Vector3.UP*SWING.REACH))}
 return error

func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 preload("res://player/feel_prefs.gd").set_reduce_motion(false)
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();shape.shape=BoxShape3D.new();shape.shape.size=Vector3(40,1,40);floor.position.y=-.5;floor.add_child(shape);root.add_child(floor)
 for build_name in ["male","female"]:
  worst_parity={}
  party=Round.new();root.add_child(party)
  rider=load("res://player/player.gd").new();rider.name="1";rider.appearance=rider.normalize({"build":build_name,"outfit":"casual"});root.add_child(rider);rider.set_physics_process(false);rider.position=Vector3(0,.03,0)
  rider.party_stats={"speed":6.6,"hops":1,"vehicles":false}
  if build_name=="male":RAGDOLL.sync(rider)
  swing=SWING.new();swing.name="PartyBatSwing";rider.add_child(swing);swing.setup(party,rider,"1");swing.set_process(false)
  if build_name=="female":RAGDOLL.sync(rider)
  await frames(30)
  var physical: Node=RAGDOLL.find_pose(rider)
  check(physical.bodies.size()==11 and not rider.visual.visible,build_name+" uses the actual eleven-body character")
  check(swing.visible_skeleton(0)==physical.rig_maps[0].skeleton and swing.skeletons[0]==rider.rider_skel,build_name+" visible wrist is simulated while original animation remains the muscle target")
  var mounts:=true
  for index in swing.skeletons.size():
   var sk: Skeleton3D=swing.visible_skeleton(index)
   mounts=mounts and swing.display_grips[index].get_parent()==sk and sk.find_children("PartyBatGrip","BoneAttachment3D",false,false).size()==1
  check(mounts,build_name+" main and LOD each have one visible bat regardless of creation order")
  check(visible_parity()<.003,build_name+" contact shaft matches both endpoints of the rendered bat",visible_parity())
  var identities: Array=swing.display_grips.map(func(grip):return grip.get_instance_id())
  for frame in 90:swing.sync(party.state.elapsed)
  check(identities==swing.display_grips.map(func(grip):return grip.get_instance_id()),build_name+" repeated synchronization reuses its bat mounts")
  rider.visual.set_meta("first_person_active",true);swing.sync(party.state.elapsed)
  var layer:=preload("res://player/first_person_visual.gd").head_layer(rider);var masked:=true
  for grip in swing.display_grips:
   for mesh in grip.find_children("*","MeshInstance3D",true,false):masked=masked and mesh.layers==layer
  check(layer!=0 and masked,build_name+" own first-person camera masks both bats with the body")
  rider.visual.set_meta("first_person_active",false)
  var travel:=0.0;var worst_error:=0.0;var start: Vector3=swing.shaft()[1]
  for attempt in 3:
   party.state.roster["1"].swing_at=party.state.elapsed
   for frame in 43:
    await frames(1)
    var points: Array=swing.shaft()
    travel=maxf(travel,points[1].distance_to(start));worst_error=maxf(worst_error,visible_parity())
  check(travel>.65,build_name+" repeated full swings move the actual physical wrist and bat",travel)
  check(worst_error<.004,build_name+" hit sweep stays on the displayed bat throughout three physical swings",worst_error)
  party.state.roster["1"].swing_at=party.state.elapsed-.20
  swing.sync(party.state.elapsed)
  var sampled_at: float=rider.rider_anim.current_animation_position
  var clock_before: float=party.state.elapsed
  for render_frame in 4:
   party.state.elapsed+=1.0/120.0
   swing._process(1.0/120.0)
  check(is_equal_approx(sampled_at,rider.rider_anim.current_animation_position),build_name+" intervening render frames cannot advance the physics muscle clock")
  party.state.elapsed=clock_before
  physical.set_process(false)
  var before_physics: Vector3=swing.shaft()[1]
  var lower_arm: RigidBody3D=physical.bodies[int(physical.bone_records["forearm.L"])]
  lower_arm.apply_central_impulse(Vector3.RIGHT*lower_arm.mass*4)
  for step in 4:await physics_frame
  var during_physics: Vector3=swing.shaft()[1]
  check(before_physics.distance_to(during_physics)>.01,build_name+" contact wrist advances through real physics while rendered skin is not updated",before_physics.distance_to(during_physics))
  physical.set_process(true);physical._process(0)
  for map: Dictionary in physical.rig_maps:map.skeleton.force_update_all_bone_transforms()
  await create_timer(0).timeout
  check(visible_parity()<.004,build_name+" next presentation update reunites the bat with current physics",visible_parity())
  print("PHYSICAL_BAT88_PARITY ",build_name," ",JSON.stringify(worst_parity))
  var valid_shaft: Array=swing.shaft()
  var arm_before: Transform3D=lower_arm.global_transform
  lower_arm.global_position+=Vector3.RIGHT*2
  check(not physical.contacts_valid() and swing.shaft().is_empty(),build_name+" rejects a separated joint before the next rig safety update can run")
  var batting: RefCounted=load("res://party/bat_chaos.gd").new(party)
  batting.shafts["1"]=valid_shaft
  var before_invalid: Dictionary=party.state.duplicate(true)
  batting._bat_contacts("1",rider,party.state.elapsed)
  check(not batting.shafts.has("1") and party.state==before_invalid,build_name+" invalid physics cannot score or leave a stale swept-contact segment")
  lower_arm.global_transform=arm_before;lower_arm.reset_physics_interpolation()
  check(physical.contacts_valid() and swing.shaft().size()==2,build_name+" a restored joint can provide ordinary contact again")
  swing._clear_prediction();party.state.roster["1"].swing_ready=0.0
  var before: Dictionary=party.state.duplicate(true)
  var predicted_at: float=party.state.elapsed
  check(swing.predict_swing(predicted_at) and party.state==before and rider.hold_clip==SWING.CLIP,build_name+" guest presentation starts immediately without editing score, bag or authoritative swing data")
  check(not swing.predict_swing(predicted_at+.1),build_name+" repeated input cannot restart a pending predicted swing")
  await frames(6)
  party.state.roster["1"].swing_at=predicted_at+.01;party.state.roster["1"].swing_seq=1
  swing.sync(party.state.elapsed)
  check(swing._prediction.is_empty() and absf(rider.rider_anim.current_animation_position-(float(party.state.elapsed)-predicted_at-.01))<.002,build_name+" acknowledgement reconciles elapsed phase without replaying the windup")
  for reason in ["round","heat","phase","pause","timeout","reset"]:
   swing._clear_prediction();party.state.phase="playing";party.state.round=1;party.state.circuit_paused=false;party.state.longball={"phase":"attack","heat":1};party.state.roster["1"].swing_at=float(party.state.elapsed)-2;party.state.roster["1"].swing_seq=1
   var began: bool=swing.predict_swing(party.state.elapsed)
   match reason:
    "round":party.state.round=2
    "heat":party.state.longball.heat=2
    "phase":party.state.longball.phase="result"
    "pause":party.state.circuit_paused=true
    "timeout":swing._prediction.expires=Time.get_ticks_msec()-1
    "reset":party.state.roster["1"].swing_at=-99.0
   swing.sync(party.state.elapsed)
   check(began and swing._prediction.is_empty(),build_name+" clears pending presentation on "+reason)
  var rig: Skeleton3D=physical.rig_maps[0].skeleton
  swing.finish();swing=null;await process_frame
  check(rig.find_children("PartyBatGrip","BoneAttachment3D",false,false).is_empty() and rider.rider_skel.find_children("PartyBatGrip","BoneAttachment3D",false,false).is_empty(),build_name+" teardown removes source and simulated bat mounts")
  rider.party_stats={};RAGDOLL.sync(rider);await process_frame
  check(rider.visual.visible and RAGDOLL.find_pose(rider)==null,build_name+" leaving Party restores the original unarmed character")
  rider.free();party.free();await process_frame
 floor.free()
 var report:={"checks":checks,"failures":failures,"evidence":evidence}
 FileAccess.open("res://../build/b88/ragdoll/physical-bat.json",FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("PHYSICAL_BAT88_RESULT checks=",checks," failures=",failures)
 quit(int(failures>0))
