extends SceneTree
# ARCHIVED b93: press-to-kick cases predate the b88 charge-and-release shot (check_b88_soccer covers it); harness, rigs and rebounds moved to soccer_check_base.gd.
# Real rigs and real rigid-body containment. No artificial clamp/ball-out resets.
var failures:=0
var checks:=0
var main: Node
var party: Node
var fixture: Script
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 checks+=1; print("SOCCER81 ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(count:=2):
 for index in count: await physics_frame
func build(count: int):
 var sports=load("res://../tools/check_b80_sports.gd")
 main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
 var floor:=StaticBody3D.new(); floor.name="RealTestGround"; var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(2500,.4,2000); shape.shape=box; floor.add_child(shape); floor.position=Vector3(-500,-.2,-400); main.add_child(floor)
 var crew: Array=[]
 for index in count:
  var actor=fixture.Human.new(); actor.name=str(index+1); main.players.add_child(actor); actor.set_multiplayer_authority(1)
  if index==0: actor._build_visual()
  crew.append({"type":"human","id":str(index+1)})
 while crew.size()<6: crew.append({"type":"open"})
 party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 check(party.start_round("soccer","unity",{"participants":crew,"duration":120,"practice":true}),"start enclosed Soccer with %d players" % count)
 if is_instance_valid(party._bots): party._bots.set_physics_process(false)
 party.state.phase="playing"; party._prepare(); party.toybox().tick(0,party._riders()); await frames()
 for row in party.state.roster.values(): row.ready=0; row.shield=0
func clear():
 party.stop_round(); main.free(); await process_frame
func request_kick(actor: Node3D,game: RefCounted,at: float):
 var row: Dictionary=party.state.roster[party._id(actor)]
 party._clock=at; party.state.elapsed=at; row.ready=0; actor.party_locked=false
 game.action(party._id(actor),"use")
func kick_case(count: int):
 await build(count)
 var game: RefCounted=party._game_module(); var body: RigidBody3D=game.soccer_body(); var actor: Node3D=party._riders()["1"]; var row: Dictionary=party.state.roster["1"]
 check(party.state.toybox.props.size()==1 and not party.toybox().prop_state(game.BALL_ID).grabbable,"one large ball remains non-grabbable")
 var boards: StaticBody3D=party._world.get_node("SoccerReboundBoards"); var net: StaticBody3D=party._world.get_node("SoccerBallContainment")
 check(boards.get_child_count()>=10 and net.get_child_count()>=12 and net.collision_layer==game.BALL_NET_LAYER and (body.collision_mask&game.BALL_NET_LAYER)!=0,"physical boards, goal pockets, high nets and roof fully contain the ball")
 check((net.collision_layer&1)==0 and (actor.collision_mask&game.BALL_NET_LAYER)==0,"upper containment leaves normal player/camera world rays clear")
 var team_assignments: Dictionary={}
 for id in party.state.roster: team_assignments[id]=party.team_of(id)
 game._ensure(); check(party.state.roster.keys().all(func(id):return party.team_of(id)==team_assignments[id]),"Cup team assignments remain stable")
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0); actor.rotation.y=-PI/2
 party.toybox().reset_prop(game.BALL_ID,game.ball_start()); await frames()
 var click:=InputEventMouseButton.new(); click.button_index=MOUSE_BUTTON_LEFT; click.pressed=true; actor._unhandled_input(click)
 var clicked: bool=actor.party_fire_pressed()
 party._clock=10; party.state.elapsed=10
 if clicked: party.rider_action(actor,"use")
 check(clicked and row.kicks==1 and row.kick_seq==1 and row.kick_pending,"PC left click starts exactly one visible kick")
 game.action("1","use")
 check(row.kick_seq==1 and int(party.state.team_game.kick_seq)==0 and body.linear_velocity.length()<2,"windup does not instantly launch ball or double fire")
 party.state.elapsed=10+game.KICK.CONTACT-.01; game._kick_tick("1",actor)
 check(int(party.state.team_game.kick_seq)==0 and row.kick_pending,"ball waits for the foot-contact frame")
 party.state.elapsed=10+game.KICK.CONTACT+.001; game._kick_tick("1",actor); game._kick_tick("1",actor); await frames()
 check(int(row.kick_hits)==1 and int(party.state.team_game.kick_seq)==1 and body.linear_velocity.x>17,"posed foot contact launches once and emits one kick-sound counter")
 var seq: int=row.kick_seq; var hits: int=party.state.team_game.kick_seq
 actor.position=game.floor_at(game.center())+Vector3(-12,0,0); party.toybox().reset_prop(game.BALL_ID,game.ball_start()); await frames()
 request_kick(actor,game,12); party.state.elapsed=12.2; game._kick_tick("1",actor); await frames()
 check(row.kick_seq==seq+1 and party.state.team_game.kick_seq==hits and not row.kick_pending,"a distant whiff animates but cannot magically hit the ball")
 seq=row.kick_seq; paused=true; request_kick(actor,game,14); paused=false
 check(row.kick_seq==seq,"paused actions cannot start a kick")
 party.state.phase="countdown"; request_kick(actor,game,15); check(row.kick_seq==seq,"countdown rejects kicking"); party.state.phase="playing"
 var goals: int=party.state.team_game.goal_seq; var score: float=game.team_score(1); game._score(1)
 check(game.team_score(1)==score+1 and party.state.team_game.goal_seq==goals+1 and party.state.team_game.goal_team==1 and party.state.team_game.reset>0,"a goal scores once and exposes goal feedback before a proper kickoff")
 var pose: Node=actor.get_node("PartyKickPose"); party.stop_round(); await frames(1)
 check(not is_instance_valid(pose) and actor.hold_clip!=game.KICK.CLIP,"leaving Soccer releases kick animation without retaining its pose")
 main.free(); await process_frame
func rig_cases():
 await build(1)
 var game: RefCounted=party._game_module(); var actor: Node3D=party._riders()["1"]; var row: Dictionary=party.state.roster["1"]
 actor.position=Vector3.ZERO; actor.rotation=Vector3.ZERO
 var looks: Array=[]
 for gender in ["male","female"]:
  looks.append(actor.normalize({"build":gender}))
  for costume in load("res://player/gear_visuals.gd").PARTY_ITEMS:
   if costume.slot=="costume": looks.append(actor.normalize({"build":gender,"outfit":costume.outfit,"gear":{"costume":costume.id,"head":costume.hat}}))
 for look in looks:
  actor.appearance=look; actor._build_visual(); game.prepare_rider(actor,row)
  var pose: Node=actor.get_node("PartyKickPose"); row.kick_at=30; row.kick_seq+=1; party.state.elapsed=30.02; pose.sync(30.02); await frames(1)
  var feet: Array=[]; var knees: Array=[]
  for skeleton: Skeleton3D in pose.skeletons:
   feet.append((skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("toe.R"))).origin)
   knees.append(skeleton.get_bone_pose_rotation(skeleton.find_bone("shin.R")))
  party.state.elapsed=30+game.KICK.CONTACT; pose.sync(party.state.elapsed); await frames(1)
  var moved: bool=pose.skeletons.size()==2; var finite:=true
  for index in pose.skeletons.size():
   var skeleton: Skeleton3D=pose.skeletons[index]; var toe: Vector3=(skeleton.global_transform*skeleton.get_bone_global_pose(skeleton.find_bone("toe.R"))).origin
   moved=moved and toe.distance_to(feet[index])>.4 and not skeleton.get_bone_pose_rotation(skeleton.find_bone("shin.R")).is_equal_approx(knees[index])
   for bone in skeleton.get_bone_count(): finite=finite and skeleton.get_bone_global_pose(bone).origin.is_finite()
  var actual: Vector3=(actor.rider_skel.global_transform*actor.rider_skel.get_bone_global_pose(actor.rider_skel.find_bone("toe.R"))).origin
  check(moved and finite and actual.distance_to(pose.strike_point())<.025,"both LODs swing a real leg and gameplay uses the visible toe: "+str(look.build)+" "+str(look.outfit))
  party.state.elapsed=30.6; pose.sync(30.6); check(actor.hold_clip!=game.KICK.CLIP,"kick recovers to ordinary locomotion")
 await clear()
func bounce_case(game: RefCounted,at: Vector3,velocity: Vector3,axis: String,sign_axis: float,label: String):
 var body: RigidBody3D=game.soccer_body(); party.toybox().reset_prop(game.BALL_ID,at); party.state.team_game.reset=0.0; game._previous_ball=at
 body.linear_velocity=velocity; var turned:=false; var finite:=true; var recovered: int=party.state.team_game.recoveries
 for step in 55:
  party.state.elapsed+=1.0/60; party._clock+=1.0/60; await physics_frame; game.tick(1.0/60,party._riders())
  var speed: float=body.linear_velocity.x if axis=="x" else body.linear_velocity.y if axis=="y" else body.linear_velocity.z
  turned=turned or speed*sign_axis<-.5
  finite=finite and body.position.is_finite() and absf(body.position.x-game.center().x)<game.HALF_LENGTH+game.GOAL_DEPTH+1 and absf(body.position.z-game.center().y)<game.HALF_WIDTH+1
 check(turned and finite and party.state.team_game.recoveries==recovered,label+" rebounds physically and never triggers a ball-out reset")
func physics_cases():
 await build(2)
 var game: RefCounted=party._game_module(); var center: Vector3=game.floor_at(game.center()); var body: RigidBody3D=game.soccer_body()
 for actor in party._riders().values(): actor.position.y+=25
 for sign_axis in [-1.0,1.0]:
  for height in [1.15,4.5]: await bounce_case(game,center+Vector3(0,height,sign_axis*(game.HALF_WIDTH-3)),Vector3(0,0,sign_axis*20),"z",sign_axis,"sidewall "+str(sign_axis)+" height "+str(height))
  await bounce_case(game,center+Vector3(sign_axis*(game.HALF_LENGTH-3),1.15,13),Vector3(sign_axis*20,0,0),"x",sign_axis,"endwall "+str(sign_axis))
 await bounce_case(game,center+Vector3(0,game.CAGE_HEIGHT-2,0),Vector3(0,18,0),"y",1,"high lob ceiling")
 var original: int=party.state.team_game.bounce_seq; var floor: Node=main.get_node("RealTestGround")
 check(original>=7,"real board, upper-net and ceiling contacts reach authoritative bounce feedback")
 party.toybox().reset_prop(game.BALL_ID,center+Vector3.UP*(game.BALL_RADIUS+.02)); game._previous_ball=body.position; body.linear_velocity=Vector3(8,0,0)
 for step in 90:
  party.state.elapsed+=1.0/60; party._clock+=1.0/60; await physics_frame; game.tick(1.0/60,party._riders())
 print("SOCCER81_ROLL counters_before=",original," after=",party.state.team_game.bounce_seq," at=",body.position," velocity=",body.linear_velocity)
 check(party.state.team_game.bounce_seq==original,"a real rolling ball produces no repeated tangential bounce sounds")
 original=int(party.state.team_game.bounce_seq)
 party.state.elapsed=100; party.state.team_game.bounce_ready=0; game.ball_impact(body.position,1.0,floor)
 check(party.state.team_game.bounce_seq==original,"gentle rolling contact makes no bounce-sound spam")
 game.ball_impact(body.position,12.0,floor); game.ball_impact(body.position,12.0,floor)
 check(party.state.team_game.bounce_seq==original+1 and party.state.team_game.bounce_strength>.4,"real hard impact increments one bounded sound counter")
 paused=true; party.state.elapsed=101; game.ball_impact(body.position,12.0,floor); paused=false
 check(party.state.team_game.bounce_seq==original+1,"paused impacts make no sound counters")
 await clear()
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 Engine.physics_ticks_per_second=60
 fixture=load("res://../tools/party_bots_fixture.gd")
 for count in [1,2,6]: await kick_case(count)
 await rig_cases(); await physics_cases()
 print("SOCCER81_RESULT checks=",checks," failures=",failures); quit(failures)
