extends "res://../tools/check_b81_party_ui.gd"
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FINDER91 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("manhunt","downtown",{"format":"practice","participants":crew}),"four local controllers enter the real downtown activity")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var game: RefCounted=party._game_module();var mode: RefCounted=game.pursuit();var state: Dictionary=party.state.playground
 check(game.pursuit_mode() and state.pursuit.total==4,"shared-screen mode selects public pursuit with equal role turns")
 check(party._world.find_children("PursuitRefuge*","MeshInstance3D",true,false).size()==3,"three public physical refuge landmarks are built")
 var refuge_names: Array=party._world.find_children("PursuitRefugeName*","Label3D",true,false)
 check(refuge_names.size()==3 and refuge_names.all(func(n):return n.pixel_size<=.005 and n.visibility_range_begin>=7),"refuge labels are compact and disappear near the runner's own view")
 check(party._world.find_children("*","Label3D",true,false).filter(func(n):return n.text=="COURT PLAZA").is_empty(),"public pursuit has no inherited duplicate plaza billboard")
 var hunter: String=state.pursuit.hunter;var runner:="local2";var actor: Node3D=party._riders()[runner]
 var row: Dictionary=party.state.roster[runner]
 for rider in party._riders().values():rider.position=game.downtown().safe_recovery(Vector2(60,-495))
 game.tick(.1,party._riders())
 check(row.hits==0 and party.state.roster[hunter].points==0,"two-second handoff cannot award spawn tags")
 state.headstart=0
 game.prepare_rider(party._riders()[hunter],party.state.roster[hunter])
 game.prepare_rider(actor,row)
 check(is_equal_approx(float(party._riders()[hunter].party_stats.speed),7.15) and is_equal_approx(float(actor.party_stats.speed),6.6),"Finder has an eight percent chase advantage while hiders keep normal speed")
 state.headstart=1
 game.prepare_rider(party._riders()[hunter],party.state.roster[hunter])
 check(party._riders()[hunter].party_stats.speed==0 and party._riders()[hunter].party_locked,"Finder speed advantage never bypasses hiding headstart")
 state.headstart=0
 for rider in party._riders().values():rider.position+=Vector3(party.state.roster.keys().find(party._id(rider))*10,0,0)
 var index:=posmod(int(row.pursuit_last_refuge)+1,3);actor.position=mode.refuge(index);row.pursuit_next=0;party.state.elapsed=5;party._clock=5
 game.tick(.016,party._riders());var points: int=row.points
 check(points==2 and row.pursuit_escapes==1,"reaching a new visible refuge gives two points")
 for i in 4:party.state.elapsed+=6;game.tick(.016,party._riders())
 check(row.points==points,"camping one refuge cannot repeatedly score")
 check(game.guidance_target(runner).at!=mode.refuge(index),"runner guidance leads to a different refuge")
 row.immunity=0;party.state.roster[hunter].immunity=0
 party._riders()[hunter].position=actor.position;party.state.elapsed=40
 game.tick(.016,party._riders())
 check(party.state.roster[hunter].points==3 and row.hits==1 and not row.searcher and not row.eliminated,"tag earns three points and returns runner to play without infection or elimination")
 check(actor.position.distance_to(party._riders()[hunter].position)>30 and row.immunity>0,"tagged runner returns at a distant refuge with brief protection")
 check(row.points==points,"getting caught preserves already earned refuge points")
 var snapshot: Dictionary=party.state.duplicate(true);party.state.circuit_paused=true
 game.tick(2,party._riders());snapshot.circuit_paused=true
 check(party.state==snapshot,"paused pursuit cannot change roles, scores or clocks")
 party.state.circuit_paused=false
 var hunters: Array=[hunter]
 for i in 3:
  state.headstart=0;state.pursuit.left=.01;game.tick(.02,party._riders())
  hunters.append(str(state.pursuit.hunter))
 var unique: Dictionary={}
 for id: String in hunters:unique[id]=true
 check(hunters.size()==4 and unique.size()==4,"every local player receives one distinct hunter turn")
 state.headstart=0;state.pursuit.left=.01;game.tick(.02,party._riders())
 check(game.finished(),"pursuit ends after equal role turns with no spectating phase")
 check(game.status(runner).contains("pts") and game.ahead(hunter,runner),"status and result ordering use visible earned points")
 var weak_mode: WeakRef=weakref(mode);var weak_game: WeakRef=weakref(game)
 await clear();mode=null;game=null
 check(weak_mode.get_ref()==null and weak_game.get_ref()==null,"leaving pursuit releases both helpers without a retained reference cycle")
 print("FINDER91_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
