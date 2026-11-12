extends "res://../tools/check_b81_launch_off.gd"
var game: RefCounted
func check(value: bool,label: String):
 checks+=1;print("FORT_FIGHT ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func step(n: int):
 for index in n:
  party.state.elapsed+=1.0/60;party._clock=party.state.elapsed
  party.toybox().tick(1.0/60,party._riders());game.tick(1.0/60,party._riders())
  await physics_frame
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 await setup(6);game=party._game_module().baseball()
 check(game.ball_ids.size()==2 and party.state.toybox.props.size()==22,"two baseballs and 20 finite fort blocks (22 bodies) serve six riders")
 check(party.state.toybox.props.values().filter(func(row):return row.kind=="ball").size()==2 and party.state.toybox.props.values().all(func(row):return not row.grabbable),"both physical balls and every fort block reject grabbing")
 check(party.state.longball.phase=="attack" and game.phase_info("1").target_phase=="attack","continuous attack keeps players and Shared camera active")
 await step(40)
 check(game.team_score(0)==0 and game.team_score(1)==0 and party.state.longball.blocks.values().all(func(row):return not row.scored),"forts settle without inventing points or accidental collapse")
 var actor: Node3D=party._riders()["1"];var row: Dictionary=party.state.roster["1"];var team:=int(game.team_of("1"));var body: RigidBody3D=party.toybox().body(game.bag_id(team))
 actor.set_meta("party_shot_aim",game.forward(team))
 check(sweep_hit(game,"1",2.0),"actual native wrist/shaft sweep launches the baseball")
 check(game._team_row(team).phase=="flight" and body.linear_velocity.dot(game.forward(team))>20 and body.linear_velocity.y>8,"physical contact produces the aimed bounded ballistic velocity")
 var launch_count:=int(party.state.longball.launch_seq)
 game._bat_contacts("1",actor,party.state.elapsed)
 check(int(party.state.longball.launch_seq)==launch_count,"one physical swing cannot launch or score twice")
 var before:=int(row.swing_seq)
 for index in 48:
  party.state.elapsed=3+index*(game.SWING.LENGTH+.01);game.action("1","use")
 check(row.swing_seq==before+48,"48 further swings remain available while a ball is away")
 before=int(row.swing_seq);paused=true;game.action("1","use");paused=false;party.state.phase="results";game.action("1","use");party.state.phase="playing"
 check(row.swing_seq==before,"pause and results reject new swings")
 var low: Vector3=game.launch_velocity(team,game.forward(team)+Vector3.DOWN*.5);var high: Vector3=game.launch_velocity(team,game.forward(team)+Vector3.UP*.5)
 check(high.y>low.y+8 and absf(low.length()-26)<.001 and absf(high.length()-26)<.001,"look pitch changes launch arc at a consistent physical speed")
 var enemy:=""
 for id in party.state.roster:
  if game.team_of(id)!=team:enemy=id;break
 var victim: Node3D=party._riders()[enemy];victim.party_locked=false;victim.knock_t=0
 var target: Dictionary=game._team_row(team);target.phase="flight";target.launch_by="1";target.launch_at=party.state.elapsed-.3;body.linear_velocity=game.forward(team)*20
 var score: float=game.team_score(team)
 check(not game._tag_rider(team,"1",body,party.state.elapsed) and game.team_score(team)==score,"own team never takes a friendly-fire tag")
 check(game._tag_rider(team,enemy,body,party.state.elapsed) and game.team_score(team)==score+3,"verified enemy tag awards three team and rider points")
 check(victim.knock_t>.5 and victim.knock_t<=game.mortar.DIRECT_HOLD+.001 and float(party.state.roster[enemy].tag_immune_until)>party.state.elapsed+game.mortar.DIRECT_HOLD+1.7,"direct tag knocks the rider down, then grants get-up immunity")
 check(int(party.state.longball.boom_seq)>=1,"a direct mortar hit also explodes")
 victim.knock_t=0;target.phase="flight"
 check(not game._tag_rider(team,enemy,body,party.state.elapsed+.8) and game.team_score(team)==score+3,"immunity blocks repeated tag farming after early recovery")
 var blockid:="fort_%d_0_0"%(1-team);var block: RigidBody3D=party.toybox().body(blockid)
 var pristine: Vector3=block.global_position
 block.global_position+=game.forward(team)*1.2;game._fort_tick(party.state.elapsed)
 check(game.team_score(team)==score+3,"moving an unstruck block cannot invent attack credit")
 block.global_position=pristine;game._mark_block(blockid,"1",party.state.elapsed);block.global_position+=game.forward(team)*1.2;game._fort_tick(party.state.elapsed)
 check(game.team_score(team)==score+4 and party.state.longball.blocks[blockid].scored and row.fort_hits==1,"a physically displaced struck block awards one point")
 game._fort_tick(party.state.elapsed+.1)
 check(game.team_score(team)==score+4,"fallen fort block never pays twice")
 game._fort_tick(party.state.elapsed+3.2)
 check(not is_instance_valid(party.toybox().body(blockid)) and party.state.longball.blocks[blockid].scored,"spent physical debris expires while authoritative score remains")
 var saved: Dictionary=party.state.longball.duplicate(true)
 party.state.circuit_paused=true;game.tick(10,party._riders());party.state.circuit_paused=false
 check(party.state.longball==saved,"remote circuit pause holds ball flow, immunity and scoring")
 target.phase="return";target.return_at=party.state.elapsed;game.tick(0,party._riders())
 check(target.phase=="ready" and body.global_position.distance_to(game.anchor(team))<.01 and game.team_score(team)==score+4,"the same ball returns to its tee without resetting earned points")
 check(game._visuals._fx._pops.size()==load("res://party/comic_fx.gd").POP_SLOTS and game._visuals._fx._blasts.size()==load("res://party/comic_fx.gd").BLAST_SLOTS and game._visuals.trails.size()==2 and game._visuals._balls.multimesh.instance_count==game.turret.POOL,"comic pop, trail and turret-ball pools remain strictly bounded")
 var visuals_before: Dictionary=party.state.longball.duplicate(true);game._visuals.tick(party.state.elapsed+.1)
 check(party.state.longball==visuals_before,"onscreen hit presentation never mutates score or ball state")
 await clear()
 # Fresh actual fixed-step rigid bodies, all six generated bat rigs, ordinary CPU
 # decisions and wrist contact; no direct _contact calls create these launches.
 await setup(6);game=party._game_module().baseball()
 for member in party.state.roster.values():member.bot=true
 var finite:=true
 for frame in 1200:
  party.state.elapsed=frame/60.0;party._clock=party.state.elapsed
  party.toybox().tick(1.0/60,party._riders())
  for id in party.state.roster:
   var rider: Node3D=party._riders()[id]
   rider.knock_t=maxf(0,rider.knock_t-1.0/60)
   game.bot_goal(id,rider)
  game.tick(1.0/60,party._riders())
  for prop in party.toybox()._bodies.values():finite=finite and prop.position.is_finite() and prop.linear_velocity.is_finite()
  await physics_frame
 print("FORT_FIGHT_PHYSICS launches=",party.state.longball.launch_seq," blocks=",party.state.longball.fort_seq," tags=",party.state.longball.tag_seq," teams=",party.state.longball.teams," scores=",party.state.longball.totals)
 check(game._team_row(0).shot>=2 and game._team_row(1).shot>=2,"both CPU teams repeatedly connect actual wrist-driven shots")
 check(game.team_score(0)>0 and game.team_score(1)>0 and party.state.longball.fort_seq>0,"both CPU teams score through real ball flight and falling fort blocks")
 check(finite and party.state.toybox.props.values().filter(func(member):return member.kind=="ball").size()==2 and party.state.toybox.props.size()<=22,"physical game stays finite with exactly two reusable balls")
 await clear()
 print("FORT_FIGHT RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
