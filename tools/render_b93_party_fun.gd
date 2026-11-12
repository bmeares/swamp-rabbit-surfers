extends SceneTree
# b93 software-render evidence for the Soccer / Bounce Bump / Downtown After Dark
# moments (tackle POW!, GOAL!, golden goal, STOMP BOING!, double points,
# lanterns, GOTCHA!, pings). Flat fixture ground, real riders and real game
# worlds; UI/visual evidence only, never performance evidence.
#   python3 tools/render_b93_cup_ui.py tools/render_b93_party_fun.gd build/b93/round-flow/visual --display=:195
var out:="res://../build/b93/round-flow/visual"
var main: Node
var party: Node
var camera: Camera3D
var failures:=0
func _initialize(): call_deferred("run")
func frames(n:=3):
 for i in n: await process_frame
func capture(name: String,wait:=4):
 await frames(wait)
 var image: Image=root.get_texture().get_image()
 image.save_png(out.path_join(name+".png"));print("RENDER93 ",name," ",image.get_size())
func world(count: int):
 var sports=load("res://../tools/check_b80_sports.gd");var fx=load("res://../tools/party_bots_fixture.gd")
 main=sports.SportsWorld.new();main.name="Main";root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(4000,.4,4000);shape.shape=box;floor.add_child(shape);floor.position=Vector3(-500,-.2,-400);main.add_child(floor)
 var ground:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(4000,4000);ground.mesh=plane;ground.position=Vector3(-500,-.01,-400)
 var paint:=StandardMaterial3D.new();paint.albedo_color=Color("4f6b44");ground.material_override=paint;main.add_child(ground)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-55,35,0);sun.light_energy=1.2;main.add_child(sun)
 var env:=WorldEnvironment.new();env.environment=Environment.new();env.environment.background_mode=Environment.BG_COLOR;env.environment.background_color=Color("9cc7e0")
 env.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.environment.ambient_light_color=Color("c9d6dc");env.environment.ambient_light_energy=.7;main.add_child(env)
 for i in count:
  var rider=fx.Human.new();rider.name="1" if i==0 else "local%d"%(i+1);main.players.add_child(rider);rider._build_visual()
 party=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 camera=Camera3D.new();camera.fov=58;camera.far=2000;main.add_child(camera);camera.make_current()
func begin(kind: String,course: String,count: int) -> RefCounted:
 await world(count)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 party.start_round(kind,course,{"format":"practice","participants":crew,"arena_camera":"shared"})
 party.state.phase="playing";party._prepare();party.set_physics_process(false)
 if is_instance_valid(party._bots):party._bots.set_physics_process(false)
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):layer.visible=false
 party._clock=30;party.state.elapsed=30
 return party._game_module()
func look(from: Vector3,at: Vector3):camera.global_position=from;camera.look_at(at);camera.make_current()
func done():
 party.stop_round();main.free();await frames(3)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out) if out.begins_with("res://") else out)
 await soccer();await bounce();await downtown()
 print("RENDER93_RESULT failures=",failures);quit(failures)
func soccer():
 var game: RefCounted=await begin("soccer","unity",4)
 var riders: Dictionary=party._riders();var ids: Array=party.state.roster.keys();var center: Vector3=game.ball_start()
 var blue:="";var gold:=""
 for id in ids:
  if game.team_of(id)==0 and blue=="":blue=id
  if game.team_of(id)==1 and gold=="":gold=id
 var a: Node3D=riders[blue];var b: Node3D=riders[gold]
 party.toybox().reset_prop(game.BALL_ID,center+Vector3(0,0,0));b.global_position=center+Vector3(1.0,-.9,0);a.global_position=center+Vector3(2.4,-.9,0);a.rotation.y=PI/2
 party.state.team_game.reset=0;party._action(blue,"dive");await frames(2)
 a.global_position=b.global_position+Vector3(.9,0,0);game.plays.tackle_tick(party._riders())
 look(center+Vector3(-3,3.5,8),center+Vector3(1,1,0))
 await capture("soccer-tackle-pow",1)
 game._score(0)
 var goal: Vector3=game.floor_at(game.center()+Vector2(game.HALF_LENGTH,0))
 look(goal+Vector3(-14,6,10),goal+Vector3(0,3,0))
 await capture("soccer-goal",1)
 party.state.team_game.scores=[1,1];party.state.remaining=0;game.tick(.016,party._riders())
 look(center+Vector3(0,9,18),center+Vector3(0,3,0))
 await capture("soccer-golden-goal",1)
 await done()
func bounce():
 var game: RefCounted=await begin("platform_climb","unity",3)
 var riders: Dictionary=party._riders();var ids: Array=party.state.roster.keys();var pad: Dictionary=game.pads[0]
 var stomper: String=ids[0];var rival:=""
 for id in ids:
  if not game._teammate(stomper,id):rival=id
 if rival=="":rival=ids[1];party.state.roster[rival].team=1-int(party.state.roster[stomper].team)
 for row in party.state.roster.values():row.shield=0
 for rider in riders.values():rider.party_locked=false;rider.knock_t=0
 var a: Node3D=riders[stomper];var b: Node3D=riders[rival]
 b.global_position=pad.at+Vector3(2.5,.6,0);b.velocity=Vector3.ZERO
 a.global_position=pad.at+Vector3(0,3,0);party._action(stomper,"dive");a.global_position=pad.at+Vector3(0,.1,0);a.velocity=Vector3(0,-8,0)
 party.state.arcade.goal_ready=999.0;game._bumps.reset();game.tick(.02,party._riders())
 look(pad.at+Vector3(-9,7,13),pad.at+Vector3(0,2,0))
 b.global_position+=Vector3(b.velocity.x,b.velocity.y,b.velocity.z)*.18 # show the launch the fixture cannot simulate
 print("RENDER93_STOMP seq=",party.state.arcade.get("stomp_seq",0)," victim_velocity=",b.velocity)
 await capture("bounce-stomp-boing",1)
 party.state.remaining=game._rules.FINAL_SECONDS-1;game.tick(.02,party._riders());game.sync_visuals()
 look(pad.at+Vector3(0,12,30),pad.at+Vector3(0,6,0))
 await capture("bounce-double-points",1)
 await done()
func downtown():
 var game: RefCounted=await begin("manhunt","downtown",3)
 var mode: RefCounted=game.pursuit();var run_state: Dictionary=party.state.playground.pursuit;party.state.playground.headstart=0
 var spot: Vector3=mode.lantern(0);var hunter: String=run_state.hunter;var runner:=""
 for id in party.state.roster:
  if id!=hunter:runner=id
 var riders: Dictionary=party._riders()
 riders[runner].global_position=spot+Vector3(3,0,2);riders[hunter].global_position=spot+Vector3(9,0,6)
 game.sync_visuals();look(spot+Vector3(-4,3.2,7),spot+Vector3(1.5,1,0))
 await capture("downtown-lantern")
 riders[runner].global_position=spot;game.tick(.016,party._riders())
 await capture("downtown-lantern-snag",1)
 party.state.roster[runner].immunity=0;party.state.roster[hunter].immunity=0;riders[runner].global_position=spot+Vector3(6,0,0);riders[hunter].global_position=spot+Vector3(6.6,0,0)
 game.tick(.016,party._riders())
 look(spot+Vector3(2,3.5,9),spot+Vector3(6,1.4,0))
 await capture("downtown-gotcha",1)
 await done()
