extends SceneTree
# ARCHIVED b93: same; see check_b87_racing_cpu
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("GREENVILLE_CPU ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new();world.name="Main";root.add_child(world)
 var human=fx.Human.new();human.name="1";world.players.add_child(human)
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(10000,1,10000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 var party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 for kind in ["trail_sprint","market_relay"]:
  check(party.start_round(kind,"unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal"}]}),kind+" normal CPU round starts")
  party.set_physics_process(false);party._bots.set_physics_process(false)
  var bot: Node=party._bots.actors.values()[0];bot.set_physics_process(false)
  party.state.phase="playing";party._prepare()
  var game: RefCounted=party._game_module();var toys: Node=party.toybox();var row: Dictionary=party.state.roster[str(bot.name)]
  var distance:=0.0;var previous: Vector3=bot.position
  human.position=Vector3(500,2,500)
  var dt:=1.0/60
  for frame in 120*60:
   party._clock+=dt;party.state.elapsed+=dt
   bot._physics_process(dt);toys.tick(dt,party._riders());game.tick(dt,party._riders())
   distance+=previous.distance_to(bot.position);previous=bot.position
   if frame%12==0: await physics_frame
   if (kind=="trail_sprint" and float(row.finish)>=0) or (kind=="market_relay" and int(row.relay_deliveries)>=2): break
  print("GREENVILLE_CPU_STATS kind=",kind," elapsed=",party.state.elapsed," distance=",distance," gates=",row.ring," deliveries=",row.relay_deliveries," points=",row.points," at=",bot.position)
  if kind=="trail_sprint":
   check(float(row.finish)>=0 and distance>900,"normal CPU navigates complete trail with ordinary steering/braking inside120seconds")
  else:
   check(int(row.relay_deliveries)>=1 and distance>250,"normal CPU picks up, physically carries and returns a team basket")
  check(bot.position.is_finite(),kind+" CPU stays finite throughout real movement")
  party.stop_round();await process_frame
 world.free();await process_frame
 print("GREENVILLE_CPU_RESULT failures=",failures)
 quit(failures)
