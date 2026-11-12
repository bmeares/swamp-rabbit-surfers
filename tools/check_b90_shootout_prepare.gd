extends "res://../tools/check_b81_party_ui.gd"
# Preparation must preserve the same live visuals, tools and rigid bodies.
const PHYSICS=preload("res://party/physical_ragdoll.gd")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("SHOOTOUT_PREPARE90 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for rider in main.local_riders():
  rider._build_visual();rider.cam=Camera3D.new();rider.add_child(rider.cam)
  crew.append({"type":"human","id":party._id(rider)})
 var negative:=false
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--baseline-script="):
   party._modules["res://party/ground_shootout.gd"]=load(argument.trim_prefix("--baseline-script=")).new(party);negative=true
 check(party.start_round("shootout","unity",{"format":"practice","participants":crew,"arena_camera":"split"}),"actual six-rider shootout starts")
 freeze();main.process_mode=Node.PROCESS_MODE_DISABLED;party.state.phase="playing"
 var saved: Dictionary={}
 for rider in main.local_riders():
  rider._animate(0.0);PHYSICS.sync(rider)
  var pose: Node=PHYSICS.find_pose(rider)
  check(is_instance_valid(pose) and pose.bodies.size()==11 and pose.joints.size()==10,"physical rig exists for "+party._id(rider))
  if not is_instance_valid(pose):continue
  var body: RigidBody3D=pose.bodies[0];body.linear_velocity=Vector3(.25,.5,-.4)
  saved[party._id(rider)]={"visual":rider.visual,"skeleton":rider.rider_skel,"pose":pose,"body":body,"velocity":body.linear_velocity,"toy":rider.get_node("PartyToy")}
 for tick in (2 if negative else 60):
  party._prepare()
  for rider in main.local_riders():PHYSICS.sync(rider)
 var preserved:=saved.size()==6
 for rider in main.local_riders():
  var old: Dictionary=saved.get(party._id(rider),{})
  if old.is_empty():preserved=false;continue
  var pose: Node=PHYSICS.find_pose(rider)
  var same: bool=is_instance_valid(old.visual) and old.visual==rider.visual and old.skeleton==rider.rider_skel and old.pose==pose and old.toy==rider.get_node("PartyToy")
  if same:same=pose.bodies[0]==old.body and old.body.linear_velocity.is_equal_approx(old.velocity)
  preserved=preserved and same
 check(preserved,"repeated real preparation ticks retain six visual/skeleton/tool/rig identities and body momentum")
 var actor: Node=main.me();actor.mode="bike"
 var bike_visual: Node=actor.visual;party._game_module().prepare_rider(actor,party.state.roster["1"])
 check(actor.mode=="walk" and actor.visual!=bike_visual,"a genuine non-walking mode still transitions to shootout walking")
 var walking_visual: Node=actor.visual
 for tick in 10:party._game_module().prepare_rider(actor,party.state.roster["1"])
 check(actor.visual==walking_visual,"the corrected walking mode remains stable afterward")
 check(actor.allowed==["walk"] and actor.air_hops_max==0 and actor.party_stats.speed==6.8,"shootout movement rules remain intact")
 main.process_mode=Node.PROCESS_MODE_INHERIT
 await clear()
 print("SHOOTOUT_PREPARE90_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
