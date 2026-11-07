extends SceneTree
# A delayed replicated mode/appearance rebuild must replace the bat attachment,
# both animation players and both skeletons without restarting the round.
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("BAT_REBIND ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd"); var fx=load("res://../tools/party_bots_fixture.gd")
 var main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
 var actor=fx.Human.new(); actor.name="1"; main.players.add_child(actor); actor._build_visual()
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]
 check(party.start_round("soccer","unity",{"participants":crew}),"real transition begins in Soccer")
 check(party.start_round("baseball","unity",{"participants":crew}),"real transition enters Bat Chaos")
 party.state.phase="playing"; party._prepare(); party.toybox().tick(0,party._riders())
 for i in 3: await physics_frame
 var game: RefCounted=party._game_module().baseball()
 for gender in ["male","female"]:
  var old: Node=actor.get_node("PartyBatSwing"); var old_id:=old.get_instance_id()
  actor.appearance=actor.normalize({"build":gender,"outfit":"rainshell","gear":{"costume":"party_costume_duck","head":"party_hat_duck"}})
  actor._build_visual()
  party._prepare()
  var pose: Node=actor.get_node("PartyBatSwing")
  check(pose.get_instance_id()!=old_id and pose.skeletons.size()==2 and pose.skeletons.all(func(sk): return is_instance_valid(sk)) and pose.skeletons[0]==actor.rider_skel,"same-round "+gender+" visual rebuild refreshes both live bat rigs")
  var row: Dictionary=party.state.roster["1"]; party.state.elapsed=10; row.swing_at=10; row.swing_ready=10.42
  pose.sync(10.18)
  var shaft: Array=pose.shaft()
  check(shaft.size()==2 and shaft[0].is_finite() and shaft[0].distance_to(shaft[1])>1.4,"rebuilt posed shaft remains a real finite bat")
  if shaft.size()==2:
   var ball: RigidBody3D=party.toybox().body(game.ball_ids[0]); ball.position=shaft[0].lerp(shaft[1],.6); ball.linear_velocity=Vector3.ZERO
   game.contact_ready.clear(); game.shafts.clear(); var before:=int(row.bat_hits)
   game._bat_contacts("1",actor,10.18); await physics_frame
   check(row.bat_hits==before+1 and ball.linear_velocity.length()>20,"rebuilt "+gender+" rig still makes authoritative physical ball contact")
 party.stop_round(); main.free(); await process_frame
 print("BAT_REBIND_RESULT failures=",failures); quit(failures)
