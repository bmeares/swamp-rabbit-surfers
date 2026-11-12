extends "res://../tools/soccer_check_base.gd"
func check(value: bool,label: String):
 checks+=1;print("SOCCER88 ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func held_kick(game: RefCounted,actor: Node3D,hold: float,when: float) -> float:
 var body: RigidBody3D=game.soccer_body();var row: Dictionary=party.state.roster["1"]
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0);actor.rotation.y=-PI/2;actor.party_locked=false;actor.knock_t=0;actor._dive_t=0
 party.toybox().reset_prop(game.BALL_ID,game.ball_start());party.state.team_game.reset=0;row.ready=0;row.kick_charging_at=-1.0
 party._clock=when;party.state.elapsed=when;game.action("1","use")
 check(game.charge_info("1").active and not row.kick_pending,"press begins readable charge without an instant ball impulse")
 party._clock+=hold;party.state.elapsed+=hold;game.action("1","use_release")
 var seq: int=row.kick_seq;game.action("1","use_release")
 check(row.kick_seq==seq and row.kick_pending and not game.charge_info("1").active,"release produces one visible kick and duplicate release is inert")
 party.state.elapsed+=game.KICK.CONTACT+.001;game._kick_tick("1",actor);game._kick_tick("1",actor)
 await frames(2)
 return body.linear_velocity.length()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await build(2)
 var game: RefCounted=party._game_module();var actor: Node3D=party._riders()["1"];var row: Dictionary=party.state.roster["1"];var body: RigidBody3D=game.soccer_body()
 var pass_speed: float=await held_kick(game,actor,.04,10)
 var shot_speed: float=await held_kick(game,actor,.8,12)
 print("SOCCER88_PACE pass=",pass_speed," shot=",shot_speed)
 check(pass_speed>10 and pass_speed<15 and shot_speed>24 and shot_speed>pass_speed*1.5,"tap passes and held shots have useful distinct physical pace")
 check(row.kick_hits==2 and party.state.team_game.kick_seq==2,"both real toe contacts produce exactly one contact/sound event")
 row.ready=0;party.state.elapsed=15;party._clock=15;game.action("1","use");var seq: int=row.kick_seq
 party.state.elapsed=15.81;game._kick_tick("1",actor);game.action("1","use_release")
 check(row.kick_seq==seq+1 and row.kick_power==1 and row.kick_charging_at<0,"maximum hold auto-releases once and late release cannot fire twice")
 party.state.elapsed=18;party._clock=18;row.ready=0;row.kick_pending=false;game.action("1","use");party.state.circuit_paused=true;game.tick(.016,party._riders())
 check(row.kick_charging_at<0,"pausing cancels an unfinished charge")
 party.state.circuit_paused=false;seq=row.kick_seq;game.action("1","use_release")
 check(row.kick_seq==seq,"resume cannot release a canceled shot")
 actor.position=game.floor_at(game.center())+Vector3(-15,0,0);row.ready=0;party._clock=20;party.state.elapsed=20;game.action("1","use");game.action("1","use_release")
 var hits: int=party.state.team_game.kick_seq;party.state.elapsed=20.2;game._kick_tick("1",actor)
 check(party.state.team_game.kick_seq==hits,"charge never expands the real foot-contact reach")
 var left: float=game.center().x-game.HALF_LENGTH;var y: float=game.ball_start().y
 actor.position=Vector3(left+.9,0,game.center().y);actor._dive_t=.6;actor.velocity=Vector3(-7,0,0);row.save_ready=0
 game._previous_ball=Vector3(left+2.5,y,game.center().y);body.global_position=Vector3(left-.5,y,game.center().y);body.linear_velocity=Vector3(-24,0,0)
 var goals: int=party.state.team_game.goal_seq;game._ball_tick(.1,party._riders())
 await frames(2)
 print("SOCCER88_SAVE velocity=",body.linear_velocity," at=",body.global_position," edge=",left," saves=",row.get("saves",0)," goals=",party.state.team_game.goal_seq)
 check(body.linear_velocity.x>10 and body.global_position.x>left and party.state.team_game.goal_seq==goals,"swept diving contact parries a fast shot before it crosses the goal")
 var saves: int=row.get("saves",0);game._ball_tick(.01,party._riders())
 check(row.saves==saves and saves==1,"a diving save has bounded one-contact feedback")
 actor._dive_t=0
 await clear();await physics_cases()
 print("SOCCER88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
