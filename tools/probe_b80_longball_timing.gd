extends SceneTree
func _initialize(): call_deferred("run")
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd"); var fx=load("res://../tools/party_bots_fixture.gd")
 var main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main)
 var actor=fx.Human.new(); actor.name="1"; main.players.add_child(actor); actor._build_visual()
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 party.start_round("baseball","unity",{"practice":true,"participants":[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]})
 party.state.phase="playing"; party._prepare()
 for rider in party._riders().values(): rider.set_physics_process(false)
 var game: RefCounted=party._game_module().baseball(); var lane: Dictionary=party.state.longball.lanes["1"]; var row: Dictionary=party.state.roster["1"]
 actor.position=game.plate(int(lane.seat)); actor.rotation.y=0
 for error in [-.45,-.35,-.28,-.22,-.16,-.10,-.05,0.0,.05,.10,.16,.22,.28,.35,.45]:
  lane.phase="pitch"; lane.pitch_at=0.0; lane.distance=0.0; lane.quality=0.0; row.swing_at=game.PITCH_TRAVEL-.17+error; game.shafts.clear()
  var at:=-1.0
  for step in 125:
   party.state.elapsed=step/60.0; game._lane_tick("1",party.state.elapsed); game._bat_contacts("1",actor,party.state.elapsed)
   if lane.phase=="flight": at=party.state.elapsed; break
  print("LONGBALL_TIMING error=",error," hit=",at," quality=",lane.quality)
 party.stop_round(); main.free(); await process_frame; quit()
