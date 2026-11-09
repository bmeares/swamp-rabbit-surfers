extends "res://../tools/check_b88_physical_bat_net.gd"
# Keep the existing real ENet/physical wrist fixture and all ownership/history
# rejection cases; aim the new baseball through the fort's actual central gap.
func check(value: bool,label: String):
 var text:=label.replace("Launch Off","Fort Fight").replace("moving bag","baseball").replace("bag history and unchanged radius","ball history and bounded contact radius").replace("bag and owner history","ball and owner history")
 print("FORT_NET ",role," ","PASS " if value else "FAIL ",text)
 if not value:failures+=1
var flight_samples: Array=[]
func _physics_process(dt: float) -> bool:
 var result:=super._physics_process(dt)
 if live and role=="host" and not party.state.is_empty():
  var module: RefCounted=party._game_module().baseball();var team:=int(module.team_of(guest_id));var ball: RigidBody3D=module.toys().body(module.bag_id(team))
  if is_instance_valid(ball) and module._team_row(team).phase=="flight":flight_samples.append({"at":party.state.elapsed,"ball":module._array(ball.global_position),"velocity":module._array(ball.linear_velocity),"target":module._array(session.players.get_node("1").global_position),"aim":party.state.roster[guest_id].swing_aim})
 return result
func request_swing(actor: Node3D):
 var module: RefCounted=party._game_module().baseball();var team:=int(module.team_of(guest_id))
 var victim: Node3D=session.players.get_node("1")
 var aim: Vector3=module._bot_aim(team,victim.global_position+Vector3.UP)
 actor.cam_xf=Transform3D(Basis.looking_at(aim,Vector3.UP),actor.cam.global_position)
 actor.cam.global_basis=actor.cam_xf.basis
 party.rider_action(actor,"use")
func report_directory() -> String:
 var module: RefCounted=party._game_module().baseball();var team:=int(module.team_of(guest_id))
 check(party.state.longball.phase=="attack" and module.phase_info(guest_id).target_phase=="attack","flight never locks the opposing team or redirects its camera")
 check(int(party.state.longball.launch_seq)>0 and party.state.toybox.props.values().filter(func(prop):return prop.kind=="ball").size()==2,"the real owned wrist launches one of exactly two replicated baseballs")
 check(int(party.state.longball.tag_seq)>0 and module.team_score(team)>=3,"an aimed physical baseball tag and its score replicate to this peer")
 var out:=work+"/reports/";DirAccess.make_dir_recursive_absolute(out)
 FileAccess.open(out+role+"-game.json",FileAccess.WRITE).store_string(JSON.stringify({"flights":flight_samples,"score":party.state.longball.totals,"tag_seq":party.state.longball.tag_seq,"launch_seq":party.state.longball.launch_seq,"events":party.state.longball.events,"team":team,"phase":party.state.longball.phase},"  "))
 return out
