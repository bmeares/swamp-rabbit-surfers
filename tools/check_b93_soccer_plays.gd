extends "res://../tools/soccer_check_base.gd"
# b93 Soccer: slide tackle (Dive into the rider on the ball), save zone,
# golden-goal overtime, goal credit, CPU tackle/keeper decisions and the
# comic presentation counters. Real rigs, real ball body, host authority.
func check(value: bool,label: String):
 checks+=1;print("SOCCER93 ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func place(actor: Node3D,at: Vector3):
 actor.global_position=at;actor.velocity=Vector3.ZERO;actor.knock_t=0;actor._dive_t=0;actor.party_locked=false
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await build(4)
 var game: RefCounted=party._game_module();var plays: RefCounted=game.plays;var body: RigidBody3D=game.soccer_body()
 var riders: Dictionary=party._riders();var blue:="";var gold:=""
 for id in party.state.roster:
  if game.team_of(id)==0 and blue=="":blue=id
  if game.team_of(id)==1 and gold=="":gold=id
 var a: Node3D=riders[blue];var b: Node3D=riders[gold];var center: Vector3=game.ball_start()
 party.state.team_game.reset=0;party._clock=20;party.state.elapsed=20
 # Gold is on the ball; Blue dives into them.
 party.toybox().reset_prop(game.BALL_ID,center);place(b,center+Vector3(1.2,0,0));place(a,center+Vector3(2.6,0,0))
 a.rotation.y=atan2(1,0) # face -x toward the carrier
 var seq: int=party.state.team_game.tackle_seq
 party._action(blue,"dive");await frames(1)
 check(float(a._dive_t)>0 and plays.dive_age(party.state.roster[blue])<plays.TACKLE_WINDOW,"Dive starts a host-timed slide tackle window")
 a.global_position=b.global_position+Vector3(.9,0,0);plays.tackle_tick(party._riders())
 var victim: Dictionary=party.state.roster[gold]
 check(int(party.state.team_game.tackle_seq)==seq+1 and int(party.state.roster[blue].tackles)==1 and int(victim.tackled)==1,"diving into the rider on the ball is one tackle")
 check(float(b.knock_t)>0,"the tackled rider is physically knocked down (ragdoll bonk)")
 await frames(2)
 check(body.linear_velocity.length()>4,"the ball squirts loose from the tackle")
 plays.tackle_tick(party._riders())
 check(int(party.state.team_game.tackle_seq)==seq+1,"one dive can tackle only once")
 # Away from the ball nobody can be flattened.
 party._clock+=3;party.state.elapsed+=3;victim.tackle_grace=0
 party.toybox().reset_prop(game.BALL_ID,center+Vector3(0,0,15));place(b,center+Vector3(-8,0,0));place(a,center+Vector3(-6.6,0,0));party.state.roster[blue].dive_ready=0
 party._action(blue,"dive");await frames(1);a.global_position=b.global_position+Vector3(.8,0,0);plays.tackle_tick(party._riders())
 check(int(party.state.team_game.tackle_seq)==seq+1 and float(b.knock_t)<=0,"diving into a rider who is not on the ball is not a tackle")
 # Teammates are never tackled.
 var mate:=""
 for id in party.state.roster:
  if id!=blue and game.team_of(id)==0:mate=id
 party._clock+=3;party.state.elapsed+=3;party.state.roster[blue].dive_ready=0
 party.toybox().reset_prop(game.BALL_ID,center);place(riders[mate],center+Vector3(1,0,0));place(a,center+Vector3(2.5,0,0));place(b,center+Vector3(0,0,12))
 party._action(blue,"dive");await frames(1);a.global_position=riders[mate].global_position+Vector3(.8,0,0);plays.tackle_tick(party._riders())
 check(int(party.state.team_game.tackle_seq)==seq+1,"teammates on the ball cannot be tackled")
 # Saves count only near a rider's own goal.
 check(plays.in_save_zone(blue,game.floor_at(game.center()+Vector2(-game.HALF_LENGTH+3,0))) and not plays.in_save_zone(blue,center),"diving parries count as saves only in the defending third")
 # Goal credit: a defender brushing the ball cannot steal the scorer.
 game.plays.reset();party.state.team_game.kicker_0=[blue,float(party.state.elapsed)];party.state.team_game.last_touch=gold
 var goals: int=int(party.state.roster[blue].goals);game._score(0)
 check(int(party.state.roster[blue].goals)==goals+1,"the scoring team's last kicker keeps the goal after a defender's touch")
 # Review item 6: after the kickoff, a Gold own goal must not re-credit Blue's previous scorer.
 party.state.elapsed+=2.0;party.state.team_game.last_touch=gold;goals=int(party.state.roster[blue].goals)
 game._score(0)
 check(int(party.state.roster[blue].goals)==goals,"an own goal after a kickoff never credits the previous scorer")
 # Comeback rush: the conceding team sprints into the next kickoff, briefly.
 var rush_seq: int=int(party.state.team_game.get("rush_seq",0));game._score(0)
 game.prepare_rider(b,party.state.roster[gold]);game.prepare_rider(a,party.state.roster[blue])
 check(int(party.state.team_game.rush_seq)==rush_seq+1 and int(party.state.team_game.rush_team)==1,"conceding Gold gets the kickoff rush")
 check(is_equal_approx(float(b.party_stats.speed),6.6*plays.RUSH_SPEED) and is_equal_approx(float(a.party_stats.speed),6.6),"only the conceding team runs faster")
 party.state.elapsed+=game.GOAL_KICKOFF+plays.RUSH_SECONDS+.1;game.prepare_rider(b,party.state.roster[gold])
 check(is_equal_approx(float(b.party_stats.speed),6.6),"the rush ends a few seconds after kickoff")
 # Golden goal.
 # The hub asks the module for overtime when the clock reaches zero (competition._clock_expired).
 party.state.team_game.scores=[2,2];party.state.remaining=0.0;var ot: int=party.state.team_game.overtime_seq
 game.tick(.016,party._riders());party._clock_expired(game)
 check(bool(party.state.team_game.overtime) and int(party.state.team_game.overtime_seq)==ot+1 and float(party.state.remaining)>=plays.OVERTIME_SECONDS-.1 and not game.finished(),"a tied whistle starts golden-goal overtime instead of a shared result")
 check(game.status(blue).contains("GOLDEN GOAL"),"status announces golden goal")
 game._score(1)
 check(game.finished() and party.state.team_game.scores==[2,3],"the next goal ends overtime")
 party.state.team_game.overtime=false;party.state.team_game.scores=[3,1];party.state.remaining=0.0;ot=party.state.team_game.overtime_seq
 game.tick(.016,party._riders());party._clock_expired(game)
 check(not party.state.team_game.overtime and int(party.state.team_game.overtime_seq)==ot,"a decided whistle never goes to overtime")
 party.state.config.warmup=true;party.state.team_game.scores=[1,1];party.state.remaining=0.0;game.tick(.016,party._riders());party._clock_expired(game)
 check(not party.state.team_game.overtime,"warm-up never plays overtime")
 party.state.config.warmup=false
 # Presentation: counters advance once and the FX observer consumes them.
 var fx: Node=party._world.get_node_or_null("SoccerFX")
 check(is_instance_valid(fx) and int(fx.seen.get("tackle_seq",0))<=int(party.state.team_game.tackle_seq),"every peer builds the soccer comic observer")
 fx._process(0);var before: Dictionary=fx.seen.duplicate()
 fx._process(0)
 check(fx.seen==before,"a repeated snapshot cannot pop twice")
 # CPU decisions.
 party.state.team_game.overtime=false;party.state.team_game.scores=[0,0];party.state.remaining=60
 party._clock+=10;party.state.elapsed+=10;party.state.roster[blue].dive_ready=0;plays.reset()
 # Blue defends the -x half; the gold carrier is in it.
 var defend: Vector3=center+Vector3(-8,0,0)
 party.toybox().reset_prop(game.BALL_ID,defend);party.state.team_game.ball=[defend.x,defend.y,defend.z];await frames(1);place(b,defend+Vector3(.8,0,0));place(a,defend+Vector3(3.0,0,0))
 a.set_meta("party_bot",true)
 game.bot_goal(blue,a)
 check(float(party.state.roster[blue].dive_ready)>party._clock,"a CPU losing the ball race commits to a slide tackle")
 var dive: float=float(party.state.roster[blue].dive_ready);game.bot_goal(blue,a)
 check(float(party.state.roster[blue].dive_ready)==dive,"CPU tackles have a think cooldown")
 party.state.roster[blue].dive_ready=0;plays.reset();a._dive_t=0
 party.toybox().reset_prop(game.BALL_ID,center+Vector3(8,0,0));party.state.team_game.ball=[center.x+8,center.y,center.z];await frames(1);place(b,center+Vector3(8.8,0,0));place(a,center+Vector3(11,0,0))
 game.bot_goal(blue,a)
 check(float(party.state.roster[blue].dive_ready)<=party._clock,"CPUs do not slide-tackle in the opponent's half")
 a.remove_meta("party_bot")
 await clear()
 print("SOCCER93_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
