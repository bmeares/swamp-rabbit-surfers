extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("LONGBALL_AI ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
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
 for level in ["easy","normal","hard"]:
  row.bot_card={"difficulty":level}; row.swing_seq=0; row.swing_ready=0; row.cpu_pitch=-1; row.bat_hits=0
  var qualities: Array=[]
  for pitch in 15:
   lane.phase="pitch"; lane.pitch_at=pitch*game.PITCH_PERIOD; lane.pitch=pitch+1; lane.distance=0; lane.quality=0; game.shafts.clear()
   for step in 128:
    party.state.elapsed=pitch*game.PITCH_PERIOD+step/60.0; game._lane_tick("1",party.state.elapsed); game.bot_goal("1",actor); game._bat_contacts("1",actor,party.state.elapsed)
    if lane.phase=="flight": qualities.append(float(lane.quality)); break
  var expected: int={"easy":9,"normal":12,"hard":14}[level]
  print("LONGBALL_AI_METRIC level=",level," swings=",row.swing_seq," hits=",row.bat_hits," qualities=",qualities)
  check(row.swing_seq==15 and row.bat_hits==expected,"deterministic "+level+" attempts one real swing per pitch and contacts "+str(expected)+"/15")
  check(qualities.any(func(value): return value<.7) and qualities.any(func(value): return value>.8),"real timing creates weaker and stronger "+level+" hits")
 party.stop_round(); main.free(); await process_frame
 print("LONGBALL_AI_RESULT failures=",failures); quit(failures)
