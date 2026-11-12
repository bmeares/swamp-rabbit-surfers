extends "res://../tools/check_b88_physical_bat_net.gd"
# SRS-CHECK: peer - run by tools/check_b89_network_conditions.py --suite=batting
# The same physical-shaft assertions and 30 Hz owner scoring, now driven
# through the external seeded UDP delay/loss proxy. Preserve old evidence.
var sent_aims: Dictionary={}
var diagnostic: RefCounted
var visible_targets: Array=[]
func capture_sample(stage: String,clock_advance:=0.0) -> Dictionary:
 var sample:=super.capture_sample(stage,clock_advance)
 if not sample.is_empty():
  var module: RefCounted=party._game_module().baseball();var body: RigidBody3D=module.toys().body(module.bag_id(module.team_of(guest_id)))
  if is_instance_valid(body):sample.visible_bag=[body.global_position.x,body.global_position.y,body.global_position.z]
 return sample
func report_directory() -> String:
 var directory:=work+"/reports/";DirAccess.make_dir_recursive_absolute(directory)
 if diagnostic:
  FileAccess.open(directory+role+"-diagnostic.json",FileAccess.WRITE).store_string(JSON.stringify({"received":diagnostic.observations,"visible_targets":visible_targets,"delivery":OS.get_environment("SRS_B89_SHAFT_DELIVERY")},"  "))
 return directory
func record_owned_sample(sent: Dictionary):
 super.record_owned_sample(sent)
 var module: RefCounted=party._game_module().baseball();var body: RigidBody3D=module.toys().body(module.bag_id(module.team_of(guest_id)))
 if is_instance_valid(body):visible_targets.append({"seq":sent.seq,"at":sent.at,"bag":[body.global_position.x,body.global_position.y,body.global_position.z],"velocity":[body.linear_velocity.x,body.linear_velocity.y,body.linear_velocity.z]})
func request_swing(actor: Node3D):
 var module: RefCounted=party._game_module().baseball()
 sent_aims[int(party.state.roster[guest_id].swing_seq)+1]=module.local_aim(actor)
 super.request_swing(actor)
func accepted_swing(_actor: Node3D):
 var row: Dictionary=party.state.roster[guest_id];var raw: Array=row.get("swing_aim",[])
 var expected: Vector3=sent_aims.get(int(row.swing_seq),Vector3.INF)
 check(raw.size()==3 and Vector3(raw[0],raw[1],raw[2]).distance_to(expected)<.00001,"accepted remote swing preserves the guest's exact vertical launch aim")
func create_peer() -> MultiplayerPeer:
 if OS.get_environment("SRS_CONDITION_RELAY_URL")=="":return await super.create_peer()
 return await preload("res://../tools/b89_condition_peer.gd").open(self,role,work)
func drive_actor(actor: Node3D,module: RefCounted,_dt: float):
 if diagnostic==null:
  diagnostic=preload("res://../tools/b89_bat_contact_diagnostic.gd").new(party)
  party._game_module()._baseball=diagnostic;diagnostic._ensure();diagnostic.owned_shaft_sample.connect(record_owned_sample)
  module=diagnostic
 if role!="guest":return
 var body: RigidBody3D=module.toys().body(module.bag_id(module.team_of(guest_id)))
 if not is_instance_valid(body):return
 var row: Dictionary=party.state.roster[guest_id]
 var pose: Node=actor.get_node_or_null("PartyBatSwing")
 var began: float=row.get("swing_at",-99)
 if pose and not pose._prediction.is_empty():began=float(pose._prediction.at)
 var swinging: bool=module.visual_time()-began<.5
 var desired: Vector3=body.global_position+body.linear_velocity*.35+module.field.basis*Vector3(0,0,1.75)
 var delta:=desired-actor.global_position;delta.y=0
 var at_spot:=delta.length()<.30
 if at_spot:delta=body.global_position-actor.global_position
 var error:=wrapf(atan2(-delta.x,-delta.z)-actor.rotation.y,-PI,PI)
 var turn:=clampf(error*2.0,-1,1) if not swinging else 0.0
 var forward:=clampf(delta.length()*.60,0,1)*clampf(1.0-absf(error),0,1) if not at_spot and not swinging else 0.0
 for action in ["move_forward","move_back","move_left","move_right"]:Input.action_release(action)
 Input.action_press("move_forward",forward)
 Input.action_press("move_left",maxf(turn,0));Input.action_press("move_right",maxf(-turn,0))
