extends SceneTree
# ARCHIVED b93: trail_sprint is unreachable (greenville_events.gd deleted in b93); trail racing is the Cup's Unity course; see check_b87_racing_cpu, check_b85_racing_bots
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("TRAIL81_CPU_FLAT ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new();world.name="Main";root.add_child(world)
 var human=fx.Human.new();human.name="1";world.players.add_child(human)
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(10000,1,10000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 var party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 for count in [2,6]:
  var kind: String="trail_sprint"
  var crew: Array=[{"type":"human","id":"1"}]
  for index in count-1:crew.append({"type":"bot","difficulty":"normal"})
  check(party.start_round(kind,"unity",{"format":"practice","participants":crew}),str(count)+"-seat Normal CPU round starts")
  party.set_physics_process(false);party._bots.set_physics_process(false)
  var bots: Array=party._bots.actors.values()
  for actor in bots:actor.set_physics_process(false)
  var bot: Node=bots[0]
  party.state.phase="playing";party._prepare()
  var game: RefCounted=party._game_module();var toys: Node=party.toybox();var row: Dictionary=party.state.roster[str(bot.name)]
  var distance:=0.0;var previous: Vector3=bot.position
  human.position=Vector3(500,2,500)
  var dt:=1.0/60
  for frame in 180*60:
   party._clock+=dt;party.state.elapsed+=dt
   for actor in bots:actor._physics_process(dt)
   toys.tick(dt,party._riders());game.tick(dt,party._riders())
   distance+=previous.distance_to(bot.position);previous=bot.position
   if frame%12==0: await physics_frame
   if bots.all(func(actor):return float(party.state.roster[str(actor.name)].finish)>=0):break
  print("TRAIL81_CPU_FLAT_STATS kind=",kind," elapsed=",party.state.elapsed," distance=",distance," gates=",row.ring," deliveries=",row.relay_deliveries," points=",row.points," at=",bot.position)
  check(bots.all(func(actor):return float(party.state.roster[str(actor.name)].finish)>=0),"every Normal CPU finishes extended course inside180seconds")
  check(bots.all(func(actor):return float(party.state.roster[str(actor.name)].trail_penalty)==0),"1–5 ordinary CPUs receive no false grass penalty")
  check(bot.position.is_finite(),kind+" CPU stays finite throughout real movement")
  party.stop_round();await process_frame
 world.free();await process_frame
 print("TRAIL81_CPU_FLAT_RESULT failures=",failures)
 quit(failures)
