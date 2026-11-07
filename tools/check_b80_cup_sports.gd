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
  check(party._world.find_children("*","StaticBody3D",true,false).size()==6,"only two grounded goal frames add collision; no artificial arena floor/walls")
  var teams: Dictionary={}
  for id in party.state.roster: teams[id]=party.team_of(id)
  game._ensure()
  check(party.state.roster.keys().all(func(id): return game.team_of(id)==teams[id]),"Soccer never rewrites fixed Cup teams")
  actor.position=game.ball_start()+Vector3(-2,0,0); actor.rotation.y=-PI/2
  var event:=InputEventMouseButton.new(); event.button_index=MOUSE_BUTTON_LEFT; event.pressed=true; actor._unhandled_input(event)
  var clicked: bool=actor.party_fire_pressed()
  if clicked: party.rider_action(actor,"use")
  await frames()
  check(clicked and body.linear_velocity.x>15 and body.linear_velocity.y>1,"real PC click kicks physical ball")
  var kicks: int=party.state.roster["1"].kicks; paused=true; game.action("1","use"); paused=false
  check(party.state.roster["1"].kicks==kicks,"pause cannot generate kicks")
  var before: float=game.team_score(1); game._score(1)
  check(game.team_score(1)==before+1 and game.team_score(0)==0 and not game.finished(),"Soccer exposes team goal metric and plays full match clock")
  var held: bool=party.toybox().grab_prop("1",game.BALL_ID,true)
  check(not held,"Cup ball cannot be picked up, even by a forced toybox request")
  actor.position=Vector3(game.center().x,-40,game.center().y); game.tick(.016,party._riders())
  check(actor.position.distance_to(game.spawn("1",0))<.1,"Soccer recovers a fallen player without losing team goal")
  await clear()
 for n in [1,2,6]:
  await build(n,"baseball")
  var game: RefCounted=party._game_module().baseball(); var actor: Node3D=party._riders()["1"]; var row: Dictionary=party.state.roster["1"]
  check(game.ball_ids.size()==party.state.roster.size() and party.state.toybox.props.size()==party.state.roster.size(),"Longball gives each active station exactly one ball")
  check(party.state.toybox.props.values().all(func(prop): return not prop.grabbable) and party._world.find_children("*","StaticBody3D",true,false).is_empty(),"Longball uses real field support without toy props or artificial floor")
  for swing in 48: party.state.elapsed=swing*.43; game.action("1","use"); game.action("1","use")
  check(row.swing_seq==48,"unlimited swings use only short animation recovery")
  var lane: Dictionary=party.state.longball.lanes["1"]; var seat: int=lane.seat
  lane.phase="pitch"; lane.pitch_at=30.0; party.state.elapsed=30+game.PITCH_TRAVEL-.08; row.swing_at=float(party.state.elapsed)-.18
  actor.position=game.plate(seat); actor.rotation.y=0
  game._lane_tick("1",party.state.elapsed); game.shafts.clear(); game.prepare_rider(actor)
  var body: RigidBody3D=party.toybox().body(game._ball_id("1")); var expected: Vector3=game.pitch_start(seat).lerp(game.pitch_end(seat),(float(party.state.elapsed)-30)/game.PITCH_TRAVEL)
  check(body.position.distance_to(expected)<.01,"pitch follows predictable individual lane")
  var before:=int(row.bat_hits); game._bat_contacts("1",actor,party.state.elapsed); await frames()
  check(row.bat_hits==before+1 and lane.phase=="flight" and body.linear_velocity.dot(-game.field.basis.z)>10 and body.linear_velocity.y>4,"timed real wrist-bat contact produces physical longball flight")
  var team: int=game.team_of("1"); var score: float=game.team_score(team)
  lane.distance=61.0
  check(game.team_score(team)==score+3,"airborne final hit counts already-crossed distance stripes at whistle")
  game._award("1")
  check(game.team_score(team)==score+3 and int(row.points)==3 and int(row.best)>=61,"long distance zone earns three runs for fixed team")
  lane.phase="pitch"; lane.pitch_at=40; party.state.elapsed=40+game.PITCH_TRAVEL+.35; row.swing_at=float(party.state.elapsed)-.18
  game._lane_tick("1",party.state.elapsed); game.shafts.clear(); before=int(row.bat_hits); game._bat_contacts("1",actor,party.state.elapsed)
  check(row.bat_hits==before,"late swing cannot score without actual ball contact")
  var original_x: float=game.lane_x(seat)
  if party.state.roster.size()>2:
   var other: String=str(party.state.roster.keys()[-1]); party._remove_rider(other)
   check(game.lane_x(seat)==original_x and game.team_score(team)==score+3,"disconnect keeps remaining stations and earned team runs fixed")
  var old: Node=actor.get_node("PartyBatSwing"); var old_id:=old.get_instance_id(); actor._build_visual(); game.prepare_rider(actor)
  var pose: Node=actor.get_node("PartyBatSwing")
  check(pose.get_instance_id()!=old_id and pose.skeletons[0]==actor.rider_skel,"replicated visual rebuild rebinds live wrist and bat")
  await clear()
 print("CUP_SPORTS_RESULT failures=",failures); quit(failures)
