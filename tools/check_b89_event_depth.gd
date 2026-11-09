extends "res://../tools/check_b81_party_ui.gd"
# Actual event scenes, toe contact, physical cover and launch impulses.
var crew: Array=[]
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("EVENT89_DEPTH ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func start(kind: String):
 check(party.start_round(kind,"unity",{"format":"practice","participants":crew}),kind+" starts with the actual four-player event")
 freeze();party.state.phase="playing";party.state.elapsed=10.0;party._clock=10.0;party._prepare();freeze()
 for rider in main.local_riders():
  rider.party_locked=false;rider.knock_t=0;rider._dive_t=0;rider.velocity=Vector3.ZERO
  party.state.roster[party._id(rider)].shield=0
 await physics_frame;await physics_frame
func kick(game: RefCounted,id: String,hold: float,now: float,aim: Vector3) -> Vector3:
 var actor: Node3D=party._riders()[id];var row: Dictionary=party.state.roster[id]
 for other: Node3D in party._riders().values():other.position=game.floor_at(game.center()+Vector2(0,12))
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0);actor.rotation.y=-PI/2;actor.set_meta("party_shot_aim",aim)
 party.toybox().reset_prop(game.BALL_ID,game.ball_start());row.ready=0;row.kick_charging_at=-1;row.kick_pending=false;party.state.team_game.reset=0
 party.state.elapsed=now;party._clock=now;game.action(id,"use")
 party.state.elapsed+=hold;party._clock+=hold;game.action(id,"use_release")
 party.state.elapsed+=game.KICK.CONTACT+.001;game._kick_tick(id,actor)
 await physics_frame;await physics_frame
 return game.soccer_body().linear_velocity
func soccer():
 await start("soccer");var game: RefCounted=party._game_module()
 var low: Vector3=await kick(game,"1",.04,10,Vector3(1,.55,0).normalized())
 check(low.x>10 and low.x<15 and absf(low.y)<1.5 and party.state.roster["1"].pass_hits==1,"a real upward-aimed quick kick stays a low physical pass")
 var high: Vector3=await kick(game,"local3",.8,12,Vector3(1,.55,0).normalized())
 check(high.x>22 and high.y>3 and party.state.roster.local3.shot_hits==1,"holding through the marked threshold produces a lofted power shot")
 check(party.state.roster["1"].passes_completed==1,"a teammate's actual next kick credits the completed pass once")
 var body: RigidBody3D=game.soccer_body();var y: float=game.ball_start().y;var edge: float=game.center().x+game.HALF_LENGTH
 game._previous_ball=Vector3(edge-.5,y,game.center().y);body.position=Vector3(edge+.5,y,game.center().y);game._ball_tick(.03,party._riders())
 check(game.team_score(0)==1 and party.state.roster["1"].assists==1 and party.state.roster["1"].points==party.state.roster.local3.points,"a physical goal crossing credits an assist without adding a separate scoring rule")
 check(party._world.find_children("SoccerBankLane*","Node3D",false,false).size()==4,"both open board-rebound lanes have static visible markings")
 await kick(game,"1",.04,20,Vector3.RIGHT);await kick(game,"local2",.04,22,Vector3.RIGHT);await kick(game,"local3",.8,24,Vector3.RIGHT)
 check(str(party.state.team_game.get("assist_by",""))=="" and party.state.roster["1"].passes_completed==1,"an opponent's physical touch breaks old pass and assist credit")
func foam():
 await start("shootout");var game: RefCounted=party._game_module();var excluded: Array[RID]=[]
 for rider in main.local_riders():excluded.append(rider.get_rid())
 var protected:=0;var exits:=0
 for team in 2:
  for lane: float in game.RETURN_LANES:
   var sign_value:=-1.0 if team==0 else 1.0
   var at: Vector3=game.floor_at(game.center()+Vector2(sign_value*27,lane))+Vector3.UP
   var front: Vector3=game.floor_at(game.center()+Vector2(sign_value*18,lane))+Vector3.UP
   var hit:=main.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(front,at,1,excluded))
   if not hit.is_empty():protected+=1
   for side in [-1,1]:
    if game._clear_line(Vector2(sign_value*27,lane),Vector2(sign_value*27,lane+side*5)):exits+=1
 check(protected==6 and exits==12,"all six return pockets physically block frontal darts and retain two walking exits")
 var camper: Node3D=party._riders().local2;camper.position=game.floor_at(game.center()+Vector2(-28,-12))
 party._riders().local4.position=game.floor_at(game.center()+Vector2(19,12))
 party._riders().local3.position=game.floor_at(game.center()+Vector2(-5,10))
 game.action("1","rescue")
 var row: Dictionary=party.state.roster["1"];var actor: Node3D=main.me()
 check(actor.position.distance_to(camper.position)>9 and row.shield>=2.3 and row.shootout_returns==1,"Return chooses a different covered pocket when an opponent camps the assigned lane")
 var reticle: Control=party.find_child("ShootoutAimFeedback",true,false)
 var entries: Array=reticle.entries()
 check(not entries.is_empty() and entries.filter(func(entry):return entry.id=="1").all(func(entry):return not entry.confirmed),"a protected Return cannot display a confirmed tag at the crosshair")
 var before: int=row.shootout_returns;game.action("1","rescue")
 check(row.shootout_returns==before,"held or duplicate Return cannot farm repeated safety teleports")
 row.ready=0;actor.set_meta("party_shot_aim",Vector3.RIGHT);game.action("1","use")
 check(row.shield==0 and party.projectiles.size()==1,"a protected return can rejoin immediately by firing, ending protection")
 check(not game.status("1").contains("SAFE"),"firing immediately clears the expired safety instruction")
func bounce():
 await start("platform_climb");var game: RefCounted=party._game_module();var joined:=true
 for index in range(7,13):
  var approaches:=0
  for inner in range(1,7):
   if game.pads[index].at.distance_to(game.pads[inner].at)<24:approaches+=1
  joined=joined and approaches==2
 check(game.pads.size()==13 and joined,"each outer landing has two short inner approaches into the same contested flight space")
 var actor: Node3D=main.me();var row: Dictionary=party.state.roster["1"]
 for rider in main.local_riders():rider.position=game.pads[1].at+Vector3.UP*9
 actor.position=game.pads[0].at+Vector3(6,.2,0);actor.velocity=Vector3.DOWN
 game.tick(.02,party._riders())
 check(actor.velocity.y>=16 and row.gold_landings==0,"the broad central membrane rescues an edge landing without awarding the smaller gold claim")
 actor.position=game.pads[0].at+Vector3(.8,.2,0);actor.velocity=Vector3.DOWN;party._clock+=.6;party.state.elapsed+=.6;game.tick(.02,party._riders())
 check(row.gold_landings==1 and actor.velocity.y>=19 and game._next_goal_marker.visible,"landing through the shared gold circle scores, launches and reveals the next route")
 var expected: int=game.next_goal_pad();party.state.elapsed=float(party.state.arcade.goal_closes)+.01;game.tick(.02,party._riders())
 check(int(party.state.arcade.goal_pad)==expected and not game._next_goal_marker.visible,"the preview exactly matches the next authoritative goal when the contest closes")
func launch():
 await start("baseball");var game: RefCounted=party._game_module().baseball();var target: Dictionary=game._team_row(0)
 var body: RigidBody3D=party.toybox().body(game.bag_id(0));var row: Dictionary=party.state.roster["1"]
 target.last_hitter="1";target.contributors={"1":4,"local3":0}
 check(game.next_hitter(0)=="local3","Fort Fight gives the teammate with fewer contacts the next opening")
 var velocities: Array[Vector3]=[]
 for lift in [-.5,.3]:
  var aim: Vector3=game.forward(0)+Vector3.UP*lift
  row.swing_aim=[aim.x,aim.y,aim.z];row.swing_at=10.0-game.SWING.CONTACT_TIME;target.phase="ready"
  game._contact("1",body,1.0,10.0);velocities.append(body.linear_velocity)
 var low: Vector3=velocities[0];var loft: Vector3=velocities[1]
 check(absf(low.length()-loft.length())<.01 and low.y<loft.y-4 and low.dot(game.forward(0))>loft.dot(game.forward(0))+2,"the actual baseball impulse trades a low cover shot for loft through vertical aim at the same speed")
 check(2*loft.y*loft.dot(game.forward(0))>2*low.y*low.dot(game.forward(0))*1.15,"a well-aimed loft has meaningfully more ballistic range than a low line drive")
 check(row.launches==2 and party.state.longball.phase=="attack" and game.team_score(0)==0,"unlimited launched balls do not themselves award points or lock the attack phase")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(4)
 for rider in main.local_riders():
  rider._build_visual();rider.cam=Camera3D.new();rider.add_child(rider.cam);crew.append({"type":"human","id":party._id(rider)})
 await soccer();await foam();await bounce();await launch()
 await clear();print("EVENT89_DEPTH_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
