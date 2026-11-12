extends SceneTree
# ARCHIVED b93: starts market_relay; no live equivalent (the game is gone)
# Real Party/toybox arrivals preserve earned team points across a lost carrier.
var failures:=0
var checks:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 checks+=1
 print("RELAY_DEPARTURE ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new();main.name="Main";root.add_child(main);current_scene=main
 var cards: Array=[]
 for id in ["1","2","3","4"]:
  var rider=fx.Human.new();rider.name=id;main.players.add_child(rider);rider.set_multiplayer_authority(1)
  cards.append({"type":"human","id":id})
 var floor_body:=StaticBody3D.new();var collision:=CollisionShape3D.new();var floor_shape:=BoxShape3D.new()
 floor_shape.size=Vector3(5000,1,5000);collision.shape=floor_shape;floor_body.position.y=-.5;floor_body.add_child(collision);main.add_child(floor_body)
 var party=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 check(party.start_round("market_relay","downtown",{"format":"practice","participants":cards}),"four humans start a real relay")
 party._bots.set_physics_process(false)
 await physics_frame;await physics_frame
 party.state.phase="playing";party._prepare()
 var game: RefCounted=party._game_module();var toys: Node=party.toybox()
 game.tick(.016,party._riders())
 var team: int=party.team_of("2");var carrier: Node3D=main.players.get_node("2")
 for other in main.players.get_children():
  if other!=carrier: other.position=game.stops[0]+Vector3(15,0,int(str(other.name))*3)
 await physics_frame;await physics_frame
 var baskets: Dictionary=party.state.greenville.baskets
 var id: String=baskets.keys().filter(func(key):return int(baskets[key].team)==team)[0]
 carrier.position=toys.body(id).position-Vector3.UP
 game.action("2","interact")
 check(toys.held_prop("2")==id,"carrier picks up its physical team basket")
 for target in [game.stops[1],game.stops[2],game.stops[0]]:
  carrier.position=target;party.state.roster["2"].relay_last=[];party.state.elapsed+=1;party._clock+=1
  toys.tick(.016,party._riders());game.tick(.016,party._riders())
 check(game.team_score(team)==5 and int(party.state.roster["2"].relay_deliveries)==1,"actual Produce, Flowers and depot arrivals earn five team points")
 var prior: Array=party.state.greenville.relay_totals.duplicate()
 game.tick(.016,party._riders())
 check(party.state.greenville.relay_totals==prior,"remaining at depot never duplicates earned points")
 party._remove_rider("2");carrier.free();toys.tick(.016,party._riders());game.tick(.016,party._riders())
 check(party.state.phase=="playing" and party.state.roster.size()==3,"carrier departure keeps teammates playing")
 check(game.team_score(team)==5 and party._event_metrics()[team]==5,"departure preserves all five earned team points")
 var returning=fx.Human.new();returning.name="2";main.players.add_child(returning);returning.set_multiplayer_authority(1);party._prepare()
 check(not party.state.roster.has("2") and game.team_score(team)==5,"returning rider waits for next event without erasing team score")
 var reconstructed=load("res://party/greenville_events.gd").new(party)
 check(reconstructed.team_score(team)==5,"new module reconstructs earned score from authoritative snapshot")
 for row in party.state.roster.values(): row.points=999
 check(game.team_score(team)==5,"personal statistics cannot inflate earned team total")
 party._finish()
 check(party.state.event_metrics[team]==5 and party.state.cup.events[0].metrics[team]==5,"final event and Cup result retain departed carrier's deliveries")
 party.stop_round()
 check(party.start_round("market_relay","downtown",{"format":"practice","participants":cards}),"returning rider joins a fresh relay")
 party._bots.set_physics_process(false)
 check(party.state.roster.has("2") and party._game_module().team_score(team)==0 and party.state.greenville.relay_totals==[0,0],"fresh event starts both teams at zero without replaying old deliveries")
 party.stop_round();main.free();await process_frame
 print("RELAY_DEPARTURE_RESULT checks=",checks," failures=",failures);quit(failures)
