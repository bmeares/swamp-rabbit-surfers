extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(value: bool,label: String):
 checks+=1;print("FORT_CPU ","PASS " if value else "FAIL ",label)
 if not value:failures+=1
func run():
 Engine.physics_ticks_per_second=240;Engine.max_physics_steps_per_frame=24;Engine.time_scale=4
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var sports=load("res://../tools/check_b80_sports.gd");var fx=load("res://../tools/party_bots_fixture.gd")
 var main=sports.SportsWorld.new();main.name="Main";root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(120,.4,100);shape.shape=box;floor.add_child(shape);floor.position=Vector3(0,-.2,18);main.add_child(floor)
 var human=fx.Human.new();human.name="1";main.players.add_child(human);human._build_visual()
 var party=load("res://party/competition.gd").new();party.name="Party";party.main=main;main.party=party;main.add_child(party)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("baseball","unity",{"format":"practice","participants":crew,"camera_view":"shared"}),"actual Party manager starts five real moving CPU riders")
 party.state.phase="playing";party._prepare()
 var game: RefCounted=party._game_module().baseball();var previous: Dictionary={};var travel: Dictionary={};var finite:=true;var max_bodies:=0;var shots: Array=[];var last_shots: Array=[0,0]
 for id in party._riders():previous[id]=party._riders()[id].global_position;travel[id]=0.0
 var early: Array=[]
 for frame in (300 if OS.get_environment("SRS_FORT_EARLY")=="1" else 5700):
  if party.state.phase=="results":break
  await physics_frame;human._physics_process_body(1.0/60)
  # The fixture seat has no input device: let it play its observed role like a CPU.
  if party.state.roster.has("1"):party.state.roster["1"].bot=true;game.bot_goal("1",human)
  if frame in [0,1,2,3,10,30,60,120,240]:
   var sample: Dictionary={"frame":frame,"blocks":{}}
   for blockid in party.state.longball.blocks:
    var block: RigidBody3D=party.toybox().body(blockid)
    if is_instance_valid(block):sample.blocks[blockid]={"at":game._array(block.global_position),"v":game._array(block.linear_velocity),"contacts":block.get_colliding_bodies().map(func(item):return str(item.get_path()))}
   early.append(sample)
  for id in party._riders():
   var rider: Node3D=party._riders()[id];travel[id]+=rider.global_position.distance_to(previous[id]);previous[id]=rider.global_position
  for team in 2:
   var target: Dictionary=game._team_row(team)
   if int(target.shot)!=last_shots[team]:
    last_shots[team]=int(target.shot);var ball: RigidBody3D=party.toybox().body(game.bag_id(team))
    shots.append({"team":team,"seq":target.shot,"at":party.state.elapsed,"ball":game._array(ball.global_position),"velocity":game._array(ball.linear_velocity),"aim":party.state.roster[target.launch_by].swing_aim})
  max_bodies=maxi(max_bodies,party.toybox()._bodies.size())
  for prop in party.toybox()._bodies.values():finite=finite and prop.position.is_finite() and prop.linear_velocity.is_finite()
 print("FORT_CPU_METRIC launches=",party.state.longball.launch_seq," tags=",party.state.longball.tag_seq," blocks=",party.state.longball.fort_seq," bonks=",party.state.longball.bonk_seq," booms=",party.state.longball.boom_seq," fort_down=",party.state.longball.fort_down_seq," by_source=",party.state.longball.by_source," score=",party.state.longball.totals," roles=",party.state.roster.values().map(func(row):return row.get("role",""))," travel=",travel)
 var stable:=true
 for sample in early:
  if int(sample.frame)>10:continue
  for block in sample.blocks.values():stable=stable and game._vec(block.v).length()<1.0
 check(stable,"all 20 fort blocks enter the first physics steps without kinematic launch energy")
 check(int(party.state.longball.fort_seq)>=6,"ordinary moving CPU teams knock down multiple real cover blocks")
 check(game._team_row(0).shot>=3 and game._team_row(1).shot>=3,"both teams repeatedly connect physical swings through ordinary CPU movement")
 check(game.team_score(0)>0 and game.team_score(1)>0,"both teams score in the actual moving-rider game")
 check(travel.values().filter(func(distance):return distance>10).size()>=5,"CPU riders move around their bases instead of standing in a firing script")
 check(finite and max_bodies==22 and party.toybox()._bodies.size()<=22,"real physical play keeps a fixed 22-body budget (rebuilds included)")
 check(party.state.longball.phase=="attack" and party.state.phase=="results" and party.state.remaining<=0,"full90second ordinary match finishes without repeated launch heats")
 var blocks: Dictionary={}
 for id in party.state.longball.blocks:
  var prop: RigidBody3D=party.toybox().body(id)
  blocks[id]={"state":party.state.longball.blocks[id],"actual":game._array(prop.global_position) if is_instance_valid(prop) else [],"up":game._array(prop.global_basis.y) if is_instance_valid(prop) else []}
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/fort-fight"));FileAccess.open("res://../build/b93/fort-fight/cpu-evidence.json",FileAccess.WRITE).store_string(JSON.stringify({"early":early,"shots":shots,"blocks":blocks,"rows":party.state.roster,"longball":party.state.longball},"  "))
 party.stop_round();main.free();await process_frame
 print("FORT_CPU RESULT ",checks," checks ",failures," failures");quit(1 if failures else 0)
