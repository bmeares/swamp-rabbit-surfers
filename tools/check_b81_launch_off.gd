extends SceneTree
var failures:=0
var checks:=0
var main: Node
var party: Node
var fx: Script
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 checks+=1;print("LAUNCH_OFF ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(n:=2):
 for i in n: await physics_frame
func setup(count: int):
 var source=load("res://../tools/check_b80_sports.gd")
 main=source.SportsWorld.new();main.name="Main";main.lmx.fluor_field=Transform3D(Basis(Vector3.UP,-PI/4),Vector3(-637,0,349.2));root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var mesh:=BoxShape3D.new();mesh.size=Vector3(2500,.6,2000);shape.shape=mesh;floor.position.y=-.3;floor.add_child(shape);main.add_child(floor)
 var cards: Array=[]
 for i in count:
  var actor=fx.Human.new();actor.name=str(i+1);main.players.add_child(actor);actor.set_multiplayer_authority(1);actor._build_visual()
  cards.append({"type":"human","id":str(actor.name)})
 while cards.size()<6: cards.append({"type":"open"})
 party=load("res://party/competition.gd").new();party.name="Party";party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 check(party.start_round("baseball","unity",{"format":"practice","participants":cards,"duration":90}),"starts with %d actual rider rigs" % count)
 party.state.phase="playing";party._prepare();party.toybox().tick(0,party._riders());await frames()
func clear():
 party.stop_round();main.free();await process_frame
func sweep_hit(game: RefCounted,id: String,at: float) -> bool:
 var actor: Node3D=party._riders()[id];var row: Dictionary=party.state.roster[id]
 var before: int=row.bat_hits;party.state.elapsed=at;row.swing_ready=0;game.action(id,"use")
 for frame in range(5,26):
  party.state.elapsed=at+frame*.02;game._bat_contacts(id,actor,party.state.elapsed)
  if int(row.bat_hits)>before: return true
 var pose: Node=actor.get_node("PartyBatSwing");print("LAUNCH_OFF_CONTACT_DEBUG id=",id," actor=",actor.position," bag=",party.toybox().body(game.bag_id(game.team_of(id))).position," shaft=",pose.shaft())
 return false
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 for count in [1,2,6]:
  await setup(count)
  var game: RefCounted=party._game_module().baseball()
  check(game.ball_ids.size()==2 and party.state.toybox.props.size()==2,"always exactly two shared team bags for %d riders" % count)
  check(party.state.toybox.props.values().all(func(prop):return prop.kind=="launch_bag" and not prop.grabbable),"bags are unique ungrabbable physical targets")
  check(party._world.find_children("*","StaticBody3D",true,false).is_empty(),"Fluor support stays native with no added platform")
  check(party._riders().values().all(func(rider):return rider.party_stats.speed>6 and rider.party_stats.hops==1 and not rider.party_stats.stationary),"all batters can move and jump in their bays")
  check(party.state.roster.keys().all(func(id):return game.guidance_target(id).is_empty()),"no P1 dot or label can hide either bag")
  for team in 2:
   check(party.toybox().body(game.bag_id(team)).get_node_or_null("LaunchBagModel")!=null,"bag has crafted cloth model for team%d" % team)
  var actor: Node3D=party._riders()["1"];var row: Dictionary=party.state.roster["1"];var team: int=game.team_of("1")
  check(sweep_hit(game,"1",0),"actual wrist/shaft sweep hits own spring bag")
  var power: float=game._team_row(team).power;var hit_seq: int=party.state.longball.hit_seq
  game._bat_contacts("1",actor,party.state.elapsed)
  check(power>0 and game._team_row(team).power==power and party.state.longball.hit_seq==hit_seq,"one physical swing adds power once and never duplicates contact")
  var opposite: float=game._team_row(1-team).power
  check(opposite==0,"one team's bat cannot charge the opponent bag")
  var before: int=row.swing_seq
  paused=true;party.state.elapsed=1;row.swing_ready=0;game.action("1","use");paused=false
  check(row.swing_seq==before,"pause rejects swings")
  party.state.phase="results";game.action("1","use");party.state.phase="playing"
  check(row.swing_seq==before,"results reject swings")
  # There is no pitch-count cap: only the visible animation recovery.
  for index in 48:
   party.state.elapsed=2+index*(game.SWING.LENGTH+.01);row.swing_ready=0;game.action("1","use")
  check(row.swing_seq==before+48,"48 further warm-up swings have no arbitrary quota")
  row.swing_ready=0;party.state.elapsed=40;game.action("1","use");var once: int=row.swing_seq;game.action("1","use")
  check(row.swing_seq==once,"one-frame repeat cannot bypass swing recovery")
  var pose: Node=actor.get_node("PartyBatSwing");row.swing_at=40;pose.sync(40.04)
  var initial: Array=[]
  for sk: Skeleton3D in pose.skeletons: initial.append(sk.get_bone_pose_rotation(sk.find_bone("forearm.L")))
  pose.sync(40.30);var changed: bool=pose.skeletons.size()==2
  for i in pose.skeletons.size(): changed=changed and not initial[i].is_equal_approx(pose.skeletons[i].get_bone_pose_rotation(pose.skeletons[i].find_bone("forearm.L")))
  check(changed,"windup and strike animate actual arms in both LODs")
  var old_id:=pose.get_instance_id();actor._build_visual();game.prepare_rider(actor);pose=actor.get_node("PartyBatSwing")
  check(pose.get_instance_id()!=old_id and pose.skeletons[0]==actor.rider_skel,"outfit/appearance changes rebind the actual live bat grip")
  party.state.elapsed=50;party.state.longball.phase="launch";party.state.longball.phase_at=50;party.state.longball.next_at=55
  for target in party.state.longball.teams.values(): target.phase="launch";target.power=85;target.last_contact=-99
  party.toybox().reset_prop(game.bag_id(team),game.anchor(team));game.shafts.clear();row.hit_swing=-1
  check(sweep_hit(game,"1",50),"launch requires the same real wrist/bag contact")
  var target: Dictionary=game._team_row(team);var body: RigidBody3D=party.toybox().body(game.bag_id(team))
  check(target.phase=="flight" and body.linear_velocity.dot(-game.field.basis.z)>10 and body.linear_velocity.y>5,"real contact sends the heavy bag into a physical tumbling flight")
  check(party.state.longball.launch_seq==1 and body.angular_velocity.length()>3,"launch animation produces one bounded launch event and actual tumble")
  target.distance=42;game._land(team)
  var score: float=game.team_score(team);game._land(team)
  check(roundi(score*3.28084)==roundi(42*3.28084) and game.team_score(team)==score and target.history.size()==1,"landing awards measured distance once")
  if count>2:
   var departed: String=str(party.state.roster.keys()[1]);party._remove_rider(departed)
   check(game.team_score(team)==score,"earned team launch distance survives a rider departure")
  check(game.phase_info("1").heats==3 and game.camera_target("1").is_finite(),"phase and camera APIs expose the three-heat target flow")
  actor.position=game.anchor(team)+Vector3(30,0,0);game.tick(.016,party._riders())
  check(actor.position.distance_to(game.spawn("1",0))<.1,"leaving a bay recovers the player without touching team scores")
  await clear()
 # CPU teammates charge the bag without taking a human's early launch moment.
 await setup(6)
 var assisted: RefCounted=party._game_module().baseball()
 var human_team: int=assisted.team_of("1");var helper:=""
 for id in party.state.roster:
  party.state.roster[id].bot=id!="1"
  if id!="1" and assisted.team_of(id)==human_team: helper=id
 party.state.longball.phase="launch";party.state.longball.phase_at=10.0;party.state.longball.next_at=15.0
 for target in party.state.longball.teams.values(): target.phase="launch";target.power=80.0
 party.state.elapsed=10.5;party.state.roster[helper].swing_ready=0
 var before: int=party.state.roster[helper].swing_seq
 assisted.bot_goal(helper,party._riders()[helper])
 check(party.state.roster[helper].swing_seq==before,"CPU teammate reserves the first three launch seconds for a human")
 for index in 100:
  party.state.elapsed=13+index*.015;assisted.bot_goal(helper,party._riders()[helper])
  if party.state.roster[helper].swing_seq>before: break
 check(party.state.roster[helper].swing_seq==before+1,"late CPU safety assist is a real accepted swing")
 # A team which misses every launch still completes cleanly with zero distance.
 for target in party.state.longball.teams.values(): target.phase="launch";target.distance=0.0;target.landed=false;target.history=[]
 party.state.elapsed=15;assisted._flow(15);assisted._flow(15)
 check(party.state.longball.phase=="result" and party.state.longball.launch_seq==0 and assisted.team_score(0)==0 and assisted.team_score(1)==0,"missed launch has a clear result and never fabricates a hit or distance")
 var saved: Dictionary=party.state.longball.duplicate(true)
 paused=true;assisted.tick(3,party._riders());paused=false
 check(party.state.longball==saved,"host pause holds all heat clocks, power and totals")
 await clear()
 # Run the complete three-heat flow against actual Godot rigid-body physics.
 await setup(6)
 var game: RefCounted=party._game_module().baseball()
 Engine.physics_ticks_per_second=720;Engine.max_physics_steps_per_frame=24;Engine.time_scale=12
 for row in party.state.roster.values(): row.bot=true
 var dt:=1.0/60;var heat_history: Array=[];var all_finite:=true
 for frame in 5200:
  party.state.elapsed=float(frame)*dt;party._clock=party.state.elapsed
  party.toybox().tick(dt,party._riders())
  for id in party.state.roster: game.bot_goal(id,party._riders()[id])
  game.tick(dt,party._riders())
  for body in party.toybox()._bodies.values(): all_finite=all_finite and body.position.is_finite() and body.linear_velocity.is_finite()
  if game.finished(): break
  await physics_frame
 print("LAUNCH_OFF_SIM elapsed=",party.state.elapsed," hits=",party.state.longball.hit_seq," launches=",party.state.longball.launch_seq," landings=",party.state.longball.land_seq," totals=",party.state.longball.totals," phase=",party.state.longball.phase)
 check(game.finished() and party.state.longball.heat==3,"complete physical three-heat game reaches a clear final result")
 check(party.state.longball.launch_seq==6 and party.state.longball.land_seq==6,"both teams physically launch once in each heat")
 check(party.state.longball.teams.values().all(func(target):return target.history.size()==3 and target.best>15),"each team stores three physical launch distances")
 check(game.team_score(0)>40 and game.team_score(1)>40 and all_finite,"CPU timing earns real measured distance while all bodies stay finite")
 check(game.ball_ids.size()==2 and party.state.toybox.props.size()==2,"no additional balls accumulate over an entire match")
 Engine.time_scale=1;Engine.physics_ticks_per_second=60
 await clear()
 print("LAUNCH_OFF_RESULT checks=",checks," failures=",failures);quit(failures)
