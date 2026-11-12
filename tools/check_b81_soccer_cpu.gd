extends SceneTree
# Full fixed physics frames, real host CPU actors, one real ball per station.
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("SOCCER81_CPU ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd"); var fx=load("res://../tools/party_bots_fixture.gd")
 var kinds: Array=["soccer"]
 for count in [2,6]:
  for kind in kinds:
   var main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
   var floor:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(2500,.4,2000); shape.shape=box; floor.add_child(shape); floor.position=Vector3(-500,-.2,-400); main.add_child(floor)
   # b93: the input-less host seat plays as a CPU (real bot brain + rider physics), so 1v1 is a real match.
   var human=load("res://party/party_bot_rider.gd").new(); human.name="1"; human.set_meta("party_bot",true); human.set_meta("bot_card",{"difficulty":"normal"}); main.players.add_child(human)
   var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party)
   var crew: Array=[{"type":"human","id":"1"}]
   for i in count-1: crew.append({"type":"bot","difficulty":"normal"})
   while crew.size()<6: crew.append({"type":"open"})
   check(party.start_round(kind,"unity",{"participants":crew,"duration":90,"practice":true}),kind+" starts with "+str(count)+" competitors")
   human.manager=party._bots
   var frames:=0; var kicks:=0; var hits:=0; var swings:=0; var finite:=true; var contained:=true; var runs:=0; var recoveries:=0; var bounces:=0
   while party.state.phase!="results" and frames<60*200:
    await physics_frame; frames+=1
    var ks:=0; var hs:=0; var ss:=0; var rs:=0
    for row in party.state.roster.values(): ks+=int(row.get("kicks",0)); hs+=int(row.get("kick_hits",0)); ss+=int(row.get("swing_seq",0)); rs+=int(row.points)
    kicks=maxi(kicks,ks); hits=maxi(hits,hs); swings=maxi(swings,ss); runs=maxi(runs,rs)
    for body in party.toybox()._bodies.values():
     finite=finite and body.position.is_finite() and body.linear_velocity.is_finite()
     var module: RefCounted=party._game_module(); var offset: Vector2=Vector2(body.position.x,body.position.z)-module.center()
     contained=contained and absf(offset.y)<module.HALF_WIDTH+.3 and (absf(offset.x)<module.HALF_LENGTH+.3 or absf(offset.x)<module.HALF_LENGTH+module.GOAL_DEPTH+.3 and absf(offset.y)<module.GOAL_HALF_WIDTH+.3)
    recoveries=maxi(recoveries,int(party.state.team_game.get("recoveries",0))); bounces=maxi(bounces,int(party.state.team_game.get("bounce_seq",0)))
   var game: RefCounted=party._game_module(); var score: float=game.team_score(0)+game.team_score(1)
   print("SOCCER81_CPU_METRIC ",kind," count=",count," kicks=",kicks," swings=",swings," hits=",hits," score=",score," frames=",frames," phase=",party.state.phase," remaining=",party.state.remaining," contained=",contained," recoveries=",recoveries," bounces=",bounces)
   check(kicks>=4 and hits>=4 and score>=1,"CPU teams produce real animated-foot contacts and score")
   check(contained and recoveries==0 and bounces>0,"entire match keeps the physical ball in the arena without ball-out recovery")
   check(finite and party.state.phase=="results","full event clock and all physical bodies remain valid")
   party.stop_round(); main.free(); await process_frame
 print("SOCCER81_CPU_RESULT failures=",failures); quit(failures)
