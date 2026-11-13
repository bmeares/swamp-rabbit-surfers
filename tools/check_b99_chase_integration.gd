extends "res://../tools/check_b81_party_ui.gd"
func check(ok: bool,label: String,detail: Variant=""):
 checks+=1;failures+=int(not ok);print("CHASELIVE99 ","PASS " if ok else "FAIL ",label," "+str(detail) if not ok else "")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("manhunt","downtown",{"format":"practice","participants":crew}),"real Downtown Chase starts")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var game: RefCounted=party._game_module();var state: Dictionary=party.state.playground
 var hunter: String=str(state.pursuit.hunter);var runner: String=party.state.roster.keys().filter(func(id):return id!=hunter)[0]
 var people: Dictionary=party._riders();var row: Dictionary=party.state.roster[runner]
 var center: Vector3=game.downtown().safe_recovery(Vector2(60,-495))
 var close:=center+Vector3.RIGHT*3
 for n in 16:
  var candidate:=center+Vector3.FORWARD.rotated(Vector3.UP,n*TAU/16)*3
  if game.downtown().clear_between(center,candidate):close=candidate;break
 var far:=0
 for id in people:
  people[id].position=center+Vector3(80+far*20,0,0);far+=1
  party.state.roster[id].immunity=0
 people[hunter].position=center;people[runner].position=close
 state.headstart=0;party.state.elapsed=10;party._clock=10
 for n in state.pursuit.lanterns.size():state.pursuit.lanterns[n]=[10000+n*30,10000]
 game.tick(1,people);game.tick(1,people)
 check(row.points==2 and row.proximity_points==2,"rotating pursuit awards the real runner +2 for a two-second close call",row)
 check(game.status(runner).contains("Close call") and state.proximity_award==2,"actual runner HUD and replicated award expose proximity scoring")
 people[hunter].position=people[runner].position+Vector3(.5,0,0)
 game.tick(.1,people)
 check(row.hits==1 and row.points==2 and row.proximity_time==0,"a real pursuit tag takes precedence and clears unfinished bonus progress")
 state.pursuit_mode=false;state.done=false;state.headstart=0
 for id in party.state.roster:
  var member: Dictionary=party.state.roster[id];member.searcher=id==hunter;member.tagged_at=-1.0;member.immunity=0;member.points=0;member.proximity_points=0;game.PROXIMITY.reset(member)
 people[hunter].position=center;people[runner].position=close
 game.tick(1,people);game.tick(1,people)
 check(row.points==2 and row.proximity_points==2 and game.status(runner).begins_with("2 pts"),"separate-screen hiding rules award and display the same close-call points",row)
 var other: String=party.state.roster.keys().filter(func(id):return id not in [hunter,runner])[0]
 check(game.ahead(runner,other),"close-call points break ties between surviving hiders")
 game._tag(runner)
 check(row.points==12 and row.proximity_points==2 and row.proximity_time==0,"classic capture preserves earned close-call points alongside survival credit",row)
 var fx: Node=party._world.get_node_or_null("DowntownFX")
 fx._round=int(party.state.round);fx.seen.proximity_seq=int(state.proximity_seq)-1
 fx._process(0);var seen: Dictionary=fx.seen.duplicate();fx._process(0)
 check(fx.seen==seen and fx.seen.proximity_seq==state.proximity_seq,"repeated replicated snapshots show each Close Call event once")
 await clear()
 print("CHASELIVE99 RESULT checks=",checks," failures=",failures);quit(0 if failures==0 else 1)
