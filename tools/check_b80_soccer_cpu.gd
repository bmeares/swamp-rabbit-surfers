extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("SOCCER_CPU ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd"); var fx=load("res://../tools/party_bots_fixture.gd")
 for count in [2,6]:
  var main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
  var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
  var party=load("res://party/competition.gd").new(); party.name="Party"; party.main=main; main.party=party; main.add_child(party)
  var crew: Array=[{"type":"human","id":"1"}]
  for i in count-1: crew.append({"type":"bot","difficulty":"normal","vehicle":"bike"})
  while crew.size()<6: crew.append({"type":"open"})
  check(party.start_round("soccer","unity",{"participants":crew,"duration":45,"score_target":3}),"starts "+str(count)+" players")
  var max_kicks:=0; var max_goals:=0; var finite:=true; var frames_seen:=0
  while party.state.phase!="results" and frames_seen<60*50:
   await physics_frame; frames_seen+=1
   human._physics_process_body(1.0/60)
   var kicks:=0
   for id in party.state.roster: kicks+=int(party.state.roster[id].get("kicks",0))
   max_kicks=maxi(max_kicks,kicks); max_goals=maxi(max_goals,int(party.state.team_game.scores[0])+int(party.state.team_game.scores[1]))
   var body: RigidBody3D=party._game_module().soccer_body()
   finite=finite and body.position.is_finite() and body.linear_velocity.is_finite()
  print("SOCCER_CPU_METRIC count=",count," kicks=",max_kicks," goals=",max_goals," frames=",frames_seen)
  check(max_kicks>=3,"CPUs use actual physical kicks for "+str(count)+" players")
  check(max_goals>=1,"CPUs can score through real giant-ball goals for "+str(count)+" players")
  check(finite and party.state.phase=="results","bounded physical round ends normally")
  party.stop_round(); main.free(); await process_frame
 print("SOCCER_CPU_RESULT failures=",failures); quit(failures)
