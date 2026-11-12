extends SceneTree
var failures:=0
var main: Node
var party: Node
var fixture: Script
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("CUP_SPORTS ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(n:=2):
 for i in n: await physics_frame
func build(count: int,kind: String):
 var sports=load("res://../tools/check_b80_sports.gd")
 main=sports.SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
 var floor:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(2500,.4,2000); shape.shape=box; floor.add_child(shape); floor.position=Vector3(-500,-.2,-400); main.add_child(floor)
 var crew: Array=[]
 for i in count:
  var actor=fixture.Human.new(); actor.name=str(i+1); main.players.add_child(actor); actor.set_multiplayer_authority(1)
  if i==0: actor._build_visual()
  crew.append({"type":"human","id":str(i+1)})
 while crew.size()<6: crew.append({"type":"open"})
 party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 check(party.start_round(kind,"unity",{"participants":crew,"duration":120,"practice":true}),"start grounded "+kind+" with "+str(count)+" humans")
 party.state.phase="playing"; party._prepare(); party.toybox().tick(0,party._riders()); await frames()
 for row in party.state.roster.values(): row.ready=0; row.shield=0
func clear():
 party.stop_round(); main.free(); await process_frame
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 for n in [1,2,6]:
  await build(n,"soccer")
  var game: RefCounted=party._game_module(); var actor: Node3D=party._riders()["1"]; var body: RigidBody3D=game.soccer_body()
  check(party.state.toybox.props.size()==1 and not party.toybox().prop_state(game.BALL_ID).grabbable,"Soccer has one giant ball and no grabbable props")
  check(game.BALL_RADIUS>=1 and actor.mode=="walk" and party.state.remaining>=90,"Soccer retains giant ball, walking and proper match duration")
  # 2.54.1 (10d9296) deliberately added a collision lawn, rider-height rebound boards and a ball-only containment net
  # (team_games.gd _boundaries); the two goal frames are the other six bodies. Nothing else may add collision.
  var statics: Array=party._world.find_children("*","StaticBody3D",true,false)
  var named: Array=statics.map(func(b): return str(b.name)).filter(func(n): return n.begins_with("Soccer"))
  named.sort()
  check(statics.size()==9 and named==["SoccerBallContainment","SoccerPitchGround","SoccerReboundBoards"],"only the pitch, its boards / ball net and two goal frames add collision "+str(statics.size()))
  var teams: Dictionary={}
  for id in party.state.roster: teams[id]=party.team_of(id)
  game._ensure()
  check(party.state.roster.keys().all(func(id): return game.team_of(id)==teams[id]),"Soccer never rewrites fixed Cup teams")
  actor.position=game.ball_start()+Vector3(-2,0,0); actor.rotation.y=-PI/2
  var event:=InputEventMouseButton.new(); event.button_index=MOUSE_BUTTON_LEFT; event.pressed=true; actor._unhandled_input(event)
  var clicked: bool=actor.party_fire_pressed()
  if clicked: party.rider_action(actor,"use")
  await frames()
  # b88: Use is hold-and-release (tap = low pass, hold = lofted shot); the leg's toe contact moves the ball.
  # Release the real mouse button, then run the module's contact step as check_b88_soccer does (the hub tick is off).
  var up:=InputEventMouseButton.new(); up.button_index=MOUSE_BUTTON_LEFT; up.pressed=false; actor._unhandled_input(up)
  var released: bool=actor.party_fire_released()
  if released: party.rider_action(actor,"use_release")
  party.state.elapsed+=game.KICK.CONTACT+.001; game._kick_tick("1",actor)
  await frames()
  check(clicked and released and body.linear_velocity.x>10,"real PC click and release kicks the physical ball "+str(body.linear_velocity))
  var kicks: int=party.state.roster["1"].kicks; paused=true; game.action("1","use"); paused=false
  check(party.state.roster["1"].kicks==kicks,"pause cannot generate kicks")
  var before: float=game.team_score(1); game._score(1)
  check(game.team_score(1)==before+1 and game.team_score(0)==0 and not game.finished(),"Soccer exposes team goal metric and plays full match clock")
  var held: bool=party.toybox().grab_prop("1",game.BALL_ID,true)
  check(not held,"Cup ball cannot be picked up, even by a forced toybox request")
  actor.position=Vector3(game.center().x,-40,game.center().y); game.tick(.016,party._riders())
  check(actor.position.distance_to(game.spawn("1",0))<.1,"Soccer recovers a fallen player without losing team goal")
  await clear()
 # The Longball stations (one ball per lane, pitches, distance stripes) were replaced by Fort Fight in 2.59.0
 # (19da1a3); that game is covered by check_fort_fight, check_fort_fight_cpu and check_b88_physical_bat.
 print("CUP_SPORTS_RESULT failures=",failures); quit(failures)
