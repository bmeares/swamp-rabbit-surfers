extends SceneTree
# ARCHIVED b93: tests greenville_events.gd, deleted in b93; see check_b87_racing_flow
var failures:=0
var world: Node3D
var party: Node
var human: Node3D
var game: RefCounted
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("GREENVILLE_EVENTS ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func begin(kind: String,count:=2):
 if not party.state.is_empty(): party.stop_round()
 var crew: Array=[{"type":"human","id":"1"}]
 for _i in range(count-1): crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round(kind,"unity",{"participants":crew,"format":"practice"}),"%s starts with %d active riders" % [kind,count])
 party.set_physics_process(false);party._bots.set_physics_process(false)
 for bot in party._bots.actors.values(): bot.set_physics_process(false)
 game=party._game_module();party._prepare()
 await physics_frame;await physics_frame
func playing(): party.state.phase="playing";party._prepare()
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 world=fx.World.new();world.name="Main";root.add_child(world)
 human=fx.Human.new();human.name="1";world.players.add_child(human)
 var floor_body:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(10000,1,10000);shape.shape=box;floor_body.position.y=-.5;floor_body.add_child(shape);world.add_child(floor_body)
 party=load("res://party/competition.gd").new();party.name="Party";party.main=world;world.party=party;world.add_child(party);party.set_physics_process(false)
 for kind in ["trail_sprint","market_relay"]:
  for count in [1,2,6]:
   await begin(kind,count)
   check(party.state.roster.size()==count and game.points.all(func(at):return at.is_finite()),"%s finite grounded route and full roster" % kind)
   check(game.points.all(func(at):return absf(at.y)<.2),"%s uses actual ground surface without elevated arena" % kind)
   check(party.state.roster.keys().all(func(id):return absf(game.spawn(id,int(party.state.roster[id].event_seat)).y-.03)<.001),kind+" countdown launches stay at foot height without hovering")
   check(party._world.find_children("*","StaticBody3D",true,false).is_empty(),"%s adds signs and paint without replacing city collision" % kind)
   var before: Dictionary=party.state.duplicate(true);game.tick(.5,party._riders());game.action("1","interact")
   check(party.state==before,kind+" countdown holds scoring, pickup and game clocks")
   playing();party.state.circuit_paused=true;before=party.state.duplicate(true)
   game.tick(.5,party._riders());game.action("1","interact")
   check(party.state==before,kind+" host pause rejects all event actions")
   party.state.circuit_paused=false
 await begin("trail_sprint",2);playing()
 var row: Dictionary=party.state.roster["1"]
 human.position=game.points[game.gates[0]];row.last=[];game.tick(.016,party._riders())
 check(int(row.ring)==1,"Trail start checkpoint advances in order")
 var next: Vector3=game.points[game.gates[1]]
 human.position=next+Vector3.RIGHT*20;row.last=[next.x-20,next.y,next.z];game.tick(.016,party._riders())
 check(int(row.ring)==1,"Trail teleport sweep cannot collect a checkpoint")
 human.position=next;row.last=[];game.tick(.016,party._riders())
 check(int(row.ring)==2,"Trail physical contact collects the next ordered checkpoint")
 var gate_before:=int(row.ring);human.position=Vector3(NAN,0,0);game.tick(.016,party._riders())
 check(human.position.is_finite() and int(row.ring)==gate_before,"Trail nonfinite rescue preserves progress without free checkpoint")
 var bot: Node3D=party._bots.actors.values()[0]
 human.position=game.points[20];human.rotation=Vector3.ZERO;bot.position=human.position+Vector3.FORWARD*6;bot.rotation=Vector3.ZERO
 row.last=[];party._clock+=1;game.tick(.016,party._riders())
 check(row.drafting and human.party_stats.speed>14 and human.air_hops_max==1,"visible drafting gives a modest real speed gain and exactly one hop")
 row.finish=90.0;party.state.roster[str(bot.name)].finish=100.0
 check(game.team_score(party.team_of("1"))>game.team_score(party.team_of(str(bot.name))),"faster team finish scores above a slower complete finish")
 await begin("market_relay",6);playing();game.tick(.016,party._riders())
 var toys: Node=party.toybox();var baskets: Dictionary=party.state.greenville.baskets
 check(baskets.size()==4 and baskets.size()<=party.state.roster.size(),"3v3 relay has two real baskets per team and free receivers")
 var id: String=baskets.keys().filter(func(key):return int(baskets[key].team)==party.team_of("1"))[0]
 var body: RigidBody3D=toys.body(id)
 human.position=body.position-Vector3(0,1,0);game.action("1","interact")
 check(toys.held_prop("1")==id and not toys.prop_state(id).fragile,"F picks up a real, durable picnic basket")
 check(float(toys.prop_state(id).held_until)>100,"basket can be carried for the full event without surprise hold expiry")
 var own_team: int=party.team_of("1");var teammate: Node3D=null;var rival: Node3D=null
 for other in party._riders():
  if other=="1":continue
  if party.team_of(other)==own_team and teammate==null: teammate=party._riders()[other]
  elif party.team_of(other)!=own_team and rival==null: rival=party._riders()[other]
 rival.position=human.position+Vector3.RIGHT
 party._clock+=1;game.action(str(rival.name),"interact")
 check(toys.held_prop(str(rival.name))=="" and toys.held_prop("1")==id,"rival team cannot pick up or steal the basket")
 teammate.position=human.position+Vector3.LEFT*1.8;party._clock+=1;game.action("1","interact")
 check(toys.held_prop(str(teammate.name))==id and toys.held_prop("1")=="","F transfers the same physical basket to a nearby free teammate")
 check(int(party.state.roster["1"].relay_passes)==1,"real teammate pass records one relay handoff")
 var holder:=str(teammate.name);var carrier: Node3D=teammate
 for target in [game.stops[1],game.stops[2],game.stops[0]]:
  carrier.position=target;party.state.roster[holder].relay_last=[];party.state.elapsed+=1;toys.tick(.016,party._riders());game.tick(.016,party._riders())
 check(int(party.state.roster[holder].relay_deliveries)==1 and game.team_score(own_team)==5,"Produce, Flowers, return sequence awards five clear team points")
 var score: float=game.team_score(own_team);game.tick(.016,party._riders())
 check(game.team_score(own_team)==score,"staying at depot cannot duplicate deliveries")
 for other in baskets:
  if other!=id and int(baskets[other].team)==own_team: toys.reset_prop(other,game.stops[1]+Vector3.UP*.6)
 human.position=game.stops[0]+Vector3.LEFT*10
 toys.release(holder);game.tick(.016,party._riders());party._clock+=1;game.action(holder,"interact")
 check(toys.held_prop(holder)=="" and int(party.state.roster[holder].relay_drops)==1,"dropped basket costs a brief recoverable pickup delay")
 party.state.elapsed+=1.1;party._clock+=1.1;game.action(holder,"interact")
 check(toys.held_prop(holder)==id,"same basket can be recovered after the short delay")
 party.stop_round();world.free();await process_frame
 print("GREENVILLE_EVENTS_RESULT failures=",failures)
 quit(failures)
