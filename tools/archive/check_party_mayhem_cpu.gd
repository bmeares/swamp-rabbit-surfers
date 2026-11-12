extends SceneTree
# ARCHIVED b93: same; no live equivalent (the game is gone)
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("PARTY_MAYHEM_CPU ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for node in root.get_children(): node.set_process(false);node.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new();world.name="Main";root.add_child(world)
 var human=fx.Human.new();human.name="1";world.players.add_child(human)
 var party=load("res://party/competition.gd").new();party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 for kind in ["hot_potato","delivery_disaster"]:
  check(party.start_round(kind,"unity",{"participants":[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal"}]}),kind+" starts with normal CPU")
  party.set_physics_process(false);party._bots.set_physics_process(false)
  var bot: Node=party._bots.actors.values()[0];bot.set_physics_process(false)
  party.state.phase="playing";party._prepare()
  var module: RefCounted=party._game_module();var box: Node=party.toybox()
  var row: Dictionary=party.state.roster[str(bot.name)]
  var grabbed:=0;var thrown:=0;var distance:=0.0;var last: Vector3=bot.position
  Engine.time_scale=4
  for _frame in 45*15:
   var dt:=4.0/60
   party._clock+=dt;party.state.elapsed+=dt
   bot._physics_process(dt);box.tick(dt,party._riders());module.tick(dt,party._riders())
   distance+=bot.position.distance_to(last);last=bot.position
   for event in party.state.get("toybox",{}).get("events",[]):
    if str(event.actor)==str(bot.name):
     if event.kind=="grab": grabbed+=1
     if event.kind=="throw": thrown+=1
   if kind=="delivery_disaster" and int(row.deliveries)>=2: break
   await physics_frame
  Engine.time_scale=1
  print("PARTY_MAYHEM_CPU_STATS kind=",kind," elapsed=",party.state.elapsed," points=",row.points," deliveries=",row.deliveries," grabbed_seen=",grabbed," thrown_seen=",thrown," distance=",distance," at=",bot.position)
  check(grabbed>0 and distance>40,kind+" CPU physically moves and grabs actual props")
  if kind=="hot_potato": check(thrown>0 and int(row.points)>0,"CPU throws the potato and scores through repeated active heats")
  else: check(int(row.deliveries)>=1 and int(row.points)>=3,"CPU carries or throws fragile cargo into its own colored bay")
  party.stop_round();await process_frame
 world.free();await process_frame
 print("PARTY_MAYHEM_CPU_RESULT failures=",failures)
 quit(failures)
