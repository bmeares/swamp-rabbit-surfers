extends "res://../tools/check_b81_party_ui.gd"
# b93 Downtown After Dark: pursuit lanterns (+1, hop away), final heat x2,
# runner guidance/CPU targets, and classic-mode pings that tighten over time.
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("DOWNTOWN93 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("manhunt","downtown",{"format":"practice","participants":crew}),"four local riders enter Downtown After Dark")
 freeze();party.state.phase="playing";party._prepare();freeze()
 var game: RefCounted=party._game_module();var mode: RefCounted=game.pursuit();var state: Dictionary=party.state.playground;var run_state: Dictionary=state.pursuit
 check(game.pursuit_mode() and run_state.lanterns.size()==mode.LANTERNS,"pursuit places its pooled lanterns")
 check(party._world.find_children("PursuitLantern*","Node3D",true,false).size()==mode.LANTERNS and party._world.find_children("PursuitLantern*","OmniLight3D",true,false).is_empty(),"lanterns are pooled meshes with no lights")
 var hunter: String=run_state.hunter;var runner:="local2";var actor: Node3D=party._riders()[runner];var row: Dictionary=party.state.roster[runner]
 state.headstart=0;party.state.elapsed=10;party._clock=10
 for rider in party._riders().values():rider.position=game.downtown().safe_recovery(Vector2(60,-495))+Vector3(party.state.roster.keys().find(party._id(rider))*14,0,0)
 var spot: Vector3=mode.lantern(0);actor.position=spot;var points: int=row.points;var seq: int=int(run_state.lantern_seq)
 game.tick(.016,party._riders())
 check(int(row.points)==points+1 and int(row.lanterns)==1 and int(run_state.lantern_seq)==seq+1,"a runner touching a lantern scores +1")
 check(mode.lantern(0).distance_to(spot)>=mode.LANTERN_MIN_HOP-.1,"the taken lantern hops to a far block",mode.lantern(0).distance_to(spot))
 var hunter_row: Dictionary=party.state.roster[hunter];var hunter_actor: Node3D=party._riders()[hunter]
 hunter_actor.position=mode.lantern(1);var hunter_points: int=hunter_row.points;game.tick(.016,party._riders())
 check(int(hunter_row.points)==hunter_points and int(hunter_row.get("lanterns",0))==0,"the hunter cannot collect lanterns")
 var guide: Dictionary=game.guidance_target(runner)
 check(guide.has("at") and (str(guide.label).begins_with("LANTERN") or guide.color==Color("7cdfb7")),"runner guidance points at a lantern or the next refuge",guide)
 var goal: Vector3=mode.bot_goal(runner,actor)
 check(goal.is_finite(),"CPU runner routes toward its chosen target")
 # Final heat doubles scores and is announced once.
 var final_seq: int=int(run_state.get("final_seq",0))
 while int(run_state.heat)<int(run_state.total):state.headstart=0;run_state.left=.01;game.tick(.02,party._riders())
 check(mode.final_heat() and mode.multiplier()==2 and int(run_state.final_seq)==final_seq+1,"the last heat is announced once and counts double")
 check(game.status(runner).contains("x2"),"status shows the double-points heat")
 runner=""
 for id in party.state.roster:
  if not party.state.roster[id].searcher:runner=id;break
 actor=party._riders()[runner];row=party.state.roster[runner];state.headstart=0
 for rider in party._riders().values():rider.position=game.downtown().safe_recovery(Vector2(60,-495))+Vector3(party.state.roster.keys().find(party._id(rider))*14,0,0)
 actor.position=mode.lantern(2);points=row.points;game.tick(.016,party._riders())
 check(int(row.points)==points+2,"a final-heat lantern is worth +2")
 # Review item 7: the final-heat hunter's tag stays +3 (x2 is for runners only).
 var final_hunter: String=str(run_state.hunter);hunter_points=int(party.state.roster[final_hunter].points)
 row.immunity=0;party.state.roster[final_hunter].immunity=0;party._riders()[final_hunter].position=actor.position+Vector3(.5,0,0)
 game.tick(.016,party._riders())
 check(int(party.state.roster[final_hunter].points)==hunter_points+mode.TAG_POINTS,"a final-heat tag is still worth +3",party.state.roster[final_hunter].points-hunter_points)
 var fx: Node=party._world.get_node_or_null("DowntownFX")
 check(is_instance_valid(fx),"every peer builds the downtown comic observer")
 fx._process(0);var seen: Dictionary=fx.seen.duplicate();fx._process(0)
 check(fx.seen==seen,"repeated snapshots never repeat a pop")
 var first_round_order: Array=run_state.order.duplicate()
 var crew_again: Array=[]
 for rider in main.local_riders():crew_again.append({"type":"human","id":party._id(rider)})
 party.start_round("manhunt","downtown",{"format":"practice","participants":crew_again});party._game_module()._ensure()
 var next_order: Array=party.state.playground.pursuit.order
 check(next_order.size()==first_round_order.size() and next_order[0]!=first_round_order[0] and next_order.back()!=first_round_order.back(),"hunter order rotates each round, so the double-points heat changes hunter",[first_round_order,next_order])
 await clear()
 # Classic separate-screen hiding: pings.
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(3)
 crew=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 party.start_round("manhunt","downtown",{"format":"practice","participants":crew})
 freeze();party.state.phase="playing";party._prepare();freeze()
 game=party._game_module();state=party.state.playground;state.pursuit_mode=false
 var first: String=party.state.roster.keys()[0]
 for id in party.state.roster:party.state.roster[id].searcher=id==first
 state.headstart=0;party.state.elapsed=20;party._clock=20
 for rider in party._riders().values():rider.position=game.downtown().safe_recovery(Vector2(60,-495))+Vector3(party.state.roster.keys().find(party._id(rider))*30,0,0)
 var down: RefCounted=game.downtown()
 game.tick(down.PING_FIRST-.5,party._riders())
 check(int(state.get("ping_seq",0))==0,"no ping before the first interval")
 game.tick(1.0,party._riders())
 check(int(state.ping_seq)==1 and state.pings.size()==2,"the timer pings every surviving hider")
 check(float(state.ping_every)<down.PING_FIRST and float(state.ping_left)<down.PING_FIRST,"the next ping comes sooner",state.ping_every)
 var seeker: Node3D=party._riders()[first]
 var target: Dictionary=game.guidance_target(first)
 check(str(target.get("label",""))=="PING!" or str(target.get("label",""))=="HIDER IN SIGHT","searcher guidance follows the ping when no hider is in sight",target)
 party.state.elapsed+=down.PING_SHOW+.1
 check(not down.nearest_ping(seeker.global_position).is_finite(),"a ping fades after a moment")
 for i in 12:party.state.elapsed+=40;game.tick(40,party._riders())
 check(float(state.ping_every)>=down.PING_MIN-.01,"pings never come faster than the floor",state.ping_every)
 check(game.status(first).contains("Ping in"),"status counts down to the next ping")
 await clear()
 print("DOWNTOWN93_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
