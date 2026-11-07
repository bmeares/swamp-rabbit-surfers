extends SceneTree
# Actual rider rigs, rigid bodies, input events and one/two/six-player layouts.
var failures:=0
var main: Node
var party: Node
var fixture: Script
class SportsWorld extends Node3D:
 var players:=Node3D.new()
 var party: Node
 var save: Dictionary={"free_play":true}
 var menus=null
 var content=null
 var lifestyle=null
 var cutscenes=null
 var world_missions=null
 var trial: Dictionary={}
 var ride: Dictionary={}
 var env=null
 var freecam=null
 var travel_pending:=false
 var map=null
 var travel=null
 var menu=null
 var shop=null
 var msg:=""
 func _ready(): players.name="Players"; add_child(players)
 func me() -> Node: return players.get_node_or_null("1")
 func local_riders() -> Array: return players.get_children()
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3: return Vector3(xz.x,0,xz.y)
 func recover_stuck(_rider=null) -> bool: return false
 func free_play() -> bool: return true
 var lmx: Dictionary={"fluor_field":Transform3D.IDENTITY}
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("SPORTS ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func frames(n:=2):
 for i in n: await physics_frame
func build(count: int,kind: String):
 main=SportsWorld.new(); main.name="Main"; root.add_child(main); current_scene=main
 var floor:=StaticBody3D.new(); var shape:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(1200,.4,700); shape.shape=box; floor.add_child(shape); floor.position=Vector3(-500,-.2,-250); main.add_child(floor)
 var crew: Array=[]
 for i in count:
  var rider=fixture.Human.new(); rider.name=str(i+1); main.players.add_child(rider); rider.set_multiplayer_authority(1)
  if i==0: rider._build_visual()
  crew.append({"type":"human","id":str(i+1)})
 while crew.size()<6: crew.append({"type":"open"})
 party=load("res://party/competition.gd").new(); party.name="Party"; party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 check(party.start_round(kind,"unity",{"participants":crew,"course_vote":false}),"start "+kind+" with "+str(count))
 party.state.phase="playing"; party._prepare(); party.toybox().tick(0,party._riders()); await frames()
 for row in party.state.roster.values(): row.shield=0; row.ready=0
func clear():
 party.stop_round(); main.free(); await process_frame
func run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 for n in [1,2,6]:
  await build(n,"baseball")
  var game: RefCounted=party._game_module().baseball()
  check(game.ball_ids.size()==clampi(n*2+2,4,14) and party.state.toybox.props.size()==game.ball_ids.size(),"baseball physical ball supply scales with roster "+str(n))
  check(party._riders()["1"].party_stats.speed>=7.5,"batters can run and jump between balls")
  var row: Dictionary=party.state.roster["1"]
  for swing in 48:
   party.state.elapsed=swing*.43; game.action("1","use"); game.action("1","use")
  check(row.swing_seq==48 and not party._game_module().finished(),"48 repeated swings have recovery but no pitch or round cap")
  var seq:=int(row.swing_seq)
  party.state.phase="results"; party.state.elapsed+=1; game.action("1","use")
  check(row.swing_seq==seq,"results rejects swings")
  party.state.phase="playing"
  await clear()
 await build(2,"baseball")
 var game: RefCounted=party._game_module().baseball(); var actor: Node3D=party._riders()["1"]
 actor.position=Vector3.ZERO; actor.rotation=Vector3.ZERO
 var looks: Array=[]
 for gender in ["male","female"]:
  looks.append(actor.normalize({"build":gender}))
  for costume: Dictionary in load("res://player/gear_visuals.gd").PARTY_ITEMS:
   if costume.slot=="costume": looks.append(actor.normalize({"build":gender,"outfit":costume.outfit,"gear":{"costume":costume.id,"head":costume.hat}}))
 for look in looks:
  var old:=actor.get_node_or_null("PartyBatSwing")
  if old: actor.remove_child(old); old.finish()
  actor.appearance=look; actor._build_visual(); game.prepare_rider(actor)
  var pose: Node=actor.get_node("PartyBatSwing")
  party.state.elapsed=30; party.state.roster["1"].swing_at=30
  pose.sync(30.02); await frames()
  var starts: Array=[]; var arms: Array=[]
  for sk: Skeleton3D in pose.skeletons:
   starts.append((sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L"))).origin); arms.append(sk.get_bone_pose_rotation(sk.find_bone("forearm.L")))
  party.state.elapsed=30.25; pose.sync(30.25); await frames()
  var moves:=true; var attached:=true
  for i in pose.skeletons.size():
   var sk: Skeleton3D=pose.skeletons[i]; var hand:=sk.global_transform*sk.get_bone_global_pose(sk.find_bone("hand.L"))
   moves=moves and hand.origin.distance_to(starts[i])>.25 and not arms[i].is_equal_approx(sk.get_bone_pose_rotation(sk.find_bone("forearm.L")))
   attached=attached and pose.grips[i].global_position.distance_to(hand.origin)<.03
  check(pose.skeletons.size()==2 and moves and attached,"both LODs really swing arms and wrist-attached bat: "+look.build+" "+look.outfit)
 # Put a real ball in the real posed shaft and require a physical launch.
 var pose: Node=actor.get_node("PartyBatSwing"); var row: Dictionary=party.state.roster["1"]
 party.state.elapsed=40; row.swing_at=40; pose.sync(40.18)
 var shaft: Array=pose.shaft(); var ball: RigidBody3D=party.toybox().body(game.ball_ids[0]); ball.global_position=shaft[0].lerp(shaft[1],.6); ball.linear_velocity=Vector3.ZERO
 game.shafts.clear(); game.contact_ready.clear(); game._bat_contacts("1",actor,40.18); await frames()
 check(row.bat_hits==1 and ball.linear_velocity.length()>20 and str(ball.data.batter)=="1","real posed bat contact launches real rigid ball with credit")
 var target: Dictionary=game.targets[0]; var normal: Vector3=game.field.basis.z
 ball.global_position=target.at+normal*2; game.previous[game.ball_ids[0]]=target.at-normal*2
 ball.data={"batter":"1","hit_at":40.1,"scored":false,"born":40.1}; var before:=int(row.points); game._target_tick(game.ball_ids[0],40.3); game._target_tick(game.ball_ids[0],40.32)
 check(row.points==before+int(target.points),"swept physical ball target awards once per batted flight")
 party.state.phase="results"; row.swing_at=float(party.state.elapsed)-.1; pose.sync(float(party.state.elapsed))
 check(actor.hold_clip!=pose.CLIP,"final whistle releases swing animation for celebration")
 await clear()
 for n in [1,2,6]:
  await build(n,"soccer")
  var soccer: RefCounted=party._game_module(); var body: RigidBody3D=soccer.soccer_body(); var rider: Node3D=party._riders()["1"]
  var sphere: SphereShape3D=body.find_children("*","CollisionShape3D",true,false)[0].shape
  check(sphere.radius>=1 and party.state.toybox.props.size()>=3,"soccer uses giant physical ball and movable props for "+str(n))
  check(soccer.half_length()<=46 and soccer.half_length()>=28 and soccer.guidance_target("1").label=="BALL","compact soccer guidance and participant-scaled field")
  rider.position=soccer.ball_start()+Vector3(-2,0,0); rider.rotation.y=-PI/2; rider.party_locked=false
  var event:=InputEventMouseButton.new(); event.button_index=MOUSE_BUTTON_LEFT; event.pressed=true
  rider._unhandled_input(event)
  var clicked: bool=rider.party_fire_pressed()
  if clicked: party.rider_action(rider,"use")
  await frames()
  check(clicked and body.linear_velocity.x>15 and body.linear_velocity.y>1 and party.state.team_game.last_touch=="1","actual Mouse1 dispatch kicks the giant ball with loft for "+str(n))
  var velocity:=body.linear_velocity; party.state.roster["1"].ready=0
  paused=true; rider._unhandled_input(event); var blocked: bool=not rider.party_fire_pressed(); paused=false
  check(blocked,"menu pause does not leak mouse clicks into soccer kicks")
  var floor: float=soccer.ball_start().y-soccer.BALL_RADIUS
  soccer._previous_ball=Vector3(soccer.center().x+soccer.half_length()-2,floor+soccer.BALL_RADIUS,soccer.center().y)
  body.position=Vector3(soccer.center().x+soccer.half_length()+2,floor+soccer.BALL_RADIUS,soccer.center().y); soccer._ball_tick(.1,party._riders())
  check(party.state.team_game.scores[0]==1,"swept 3D goal crossing scores on field "+str(n))
  party.state.team_game.reset=0; soccer._previous_ball=Vector3(soccer.center().x+soccer.half_length()-2,floor+8,soccer.center().y); body.position=Vector3(soccer.center().x+soccer.half_length()+2,floor+8,soccer.center().y); soccer._ball_tick(.1,party._riders())
  check(party.state.team_game.scores[0]==1,"loft over crossbar cannot score")
  var saved_points: int=party.state.roster["1"].points
  rider.position=Vector3(soccer.center().x,floor-40,soccer.center().y); soccer.tick(.016,party._riders())
  check(rider.position.distance_to(soccer.spawn("1",0))<.1 and party.state.roster["1"].points==saved_points,"fall beneath any arena deck returns player without altering score")
  await clear()
 for n in [1,2,6]:
  await build(n,"platform_climb")
  var bounce: RefCounted=party._game_module(); var rider: Node3D=party._riders()["1"]
  check(bounce.pads.size()>=7 and bounce.radius()<=15 and not bounce.targets.is_empty(),"dense bouncing arena and solo targets for "+str(n))
  rider.position=Vector3(bounce.center().x,bounce.floor_y+.7,bounce.center().y); rider.velocity=Vector3.DOWN; bounce.tick(.016,party._riders())
  check(rider.velocity.y>=18,"spring surface physically launches player")
  var at: Vector3=bounce._target_at(0); party.projectiles=[{"owner":"1","at":at-Vector3.RIGHT*3,"vel":Vector3.RIGHT*60,"life":1,"weapon":"foam"}]; bounce._targets_tick(.1)
  check(party.state.roster["1"].points==1 and party.projectiles.is_empty(),"moving aerial target can score even in solo play")
  await clear()
 await build(2,"crown_chase")
 var crown: RefCounted=party._game_module()
 party.state.roster["1"].hold_time=17; party.state.roster["2"].hold_time=2; party.state.playground.holder="2"
 check(crown.ahead("1","2") and not crown.ahead("2","1"),"cumulative crown time beats last-second possession")
 var carrier: Node3D=party._riders()["2"]; carrier.knock_t=.8; crown._crown_tick(.1,party._riders())
 check(party.state.playground.holder=="","bonking or throwing the carrier drops the crown")
 await clear()
 print("SPORTS_RESULT failures=",failures); quit(failures)
