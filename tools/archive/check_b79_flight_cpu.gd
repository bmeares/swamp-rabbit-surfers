extends SceneTree
# ARCHIVED b93: same; see check_cup_jetpack_motion
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("B79_FLIGHT_CPU ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.set_process(false); node.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var world=fx.World.new(); world.name="Main"; root.add_child(world)
 var human=fx.Human.new(); human.name="1"; world.players.add_child(human)
 var party=load("res://party/competition.gd").new();party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 var floor:=StaticBody3D.new();var col:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(10000,1,10000);col.shape=box;floor.position.y=-.5;floor.add_child(col);world.add_child(floor)
 check(party.start_round("jetpack_race","unity",{"participants":[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal"}]}),"expanded course starts with a normal CPU")
 party.state.phase="playing";party._prepare();party._bots.set_physics_process(false)
 var module: RefCounted=party._game_module();var bot: Node=party._bots.actors.values()[0];bot.set_physics_process(false)
 var row: Dictionary=party.state.roster[party._id(bot)]
 human.position=Vector3(1000,100,1000)
 var travel:=0.0;var previous: Vector3=bot.position
 for step in 60*90:
  var dt:=1.0/60
  party._clock+=dt;party.state.elapsed+=dt;party.state.remaining=maxf(0,float(party.state.remaining)-dt)
  bot._physics_process(dt);module.tick(dt,party._riders())
  travel+=previous.distance_to(bot.position);previous=bot.position
  if step%60==0: await physics_frame
  if row.points>=14: break
 print("B79_FLIGHT_CPU_STATS hoops=",row.ring," score=",row.points," elapsed=",party.state.elapsed," distance=",travel," position=",bot.position)
 check(row.ring>=7 and row.points>=14,"normal CPU completes the wider treasure set within a 90-second round")
 check(travel>500,"CPU traverses the larger space with real jetpack movement")
 check(bot.position.is_finite() and module.play_bounds().has_point(Vector2(bot.position.x,bot.position.z)),"CPU finishes inside expanded play bounds")
 party.stop_round();world.free();await process_frame
 print("B79_FLIGHT_CPU_RESULT failures=",failures)
 quit(failures)
