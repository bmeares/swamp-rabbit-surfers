extends "res://../tools/check_b81_launch_off.gd"
# Tick-cost probe (same method as profile_b93_cup_hud_draw.gd: Time.get_ticks_usec
# around the real calls, headless CPU, relative numbers only). Six riders, both
# turrets mounted and firing continuously, both sluggers at a ready tee with the
# aim guide drawn, CPU decisions for every seat. Counts terrain queries per tick
# (the fixture floor is flat, so a real world_builder.ground_y costs more).
#   tools/run_check.sh --timeout=300 profile_b93_fort_tick -- --label=before
class CountingWorld extends "res://../tools/check_b80_sports.gd".SportsWorld:
 var ground_calls:=0
 func ground(xz: Vector2,_under:=false,_lift:=true,_near_y:=NAN) -> Vector3:
  ground_calls+=1;return Vector3(xz.x,0,xz.y)
var label:="run"
func setup_counting(count: int):
 main=CountingWorld.new();main.name="Main";main.lmx.fluor_field=Transform3D(Basis(Vector3.UP,-PI/4),Vector3(-637,0,349.2));root.add_child(main);current_scene=main
 var floor:=StaticBody3D.new();var shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(2500,.6,2000);shape.shape=box;floor.position.y=-.3;floor.add_child(shape);main.add_child(floor)
 var cards: Array=[]
 for i in count:
  var actor=fx.Human.new();actor.name=str(i+1);main.players.add_child(actor);actor.set_multiplayer_authority(1);actor._build_visual()
  cards.append({"type":"human","id":str(actor.name)})
 party=load("res://party/competition.gd").new();party.name="Party";party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 party.start_round("baseball","unity",{"format":"practice","participants":cards,"duration":90})
 party.state.phase="playing";party._prepare();party.toybox().tick(0,party._riders());await frames()
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--label="):label=arg.trim_prefix("--label=")
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 await setup_counting(6)
 var game: RefCounted=party._game_module().baseball()
 var teams: Array=[[],[]]
 for id in party.state.roster:teams[game.team_of(id)].append(id)
 for team in 2:
  var gunner: String=teams[team][0]
  var rider: Node3D=party._riders()[gunner];rider.global_position=game.turret.mount_point(team);game.turret.mount(gunner)
  for id in teams[team].slice(1):party.state.roster[id].bot=true
 var samples: Array=[];var grounds: Array=[];var live: Array=[]
 var dt:=1.0/30.0
 for tick in 420:
  party.state.elapsed+=dt;party._clock=party.state.elapsed
  for team in 2:
   var gunner: String=teams[team][0];game.turret.row(team).heat=0.0
   game.turret._request_at.erase(gunner);game.turret.request_fire(gunner,(game.forward(team)+game.field.basis.z*sin(tick*.05)*.4).normalized(),party.state.elapsed)
  main.ground_calls=0
  var began:=Time.get_ticks_usec()
  party._prepare()
  party.toybox().tick(dt,party._riders())
  for team in 2:
   for id in teams[team].slice(1):game.bot_goal(id,party._riders()[id])
  game.tick(dt,party._riders())
  var spent:=Time.get_ticks_usec()-began
  if tick>=60:samples.append(spent/1000.0);grounds.append(main.ground_calls);live.append(game.turret.balls.filter(func(ball):return ball.live).size())
  await physics_frame
 samples.sort();grounds.sort()
 var result:={"label":label,"ticks":samples.size(),"median_ms":snappedf(samples[samples.size()/2],.001),"p95_ms":snappedf(samples[int(samples.size()*.95)],.001),"max_ms":snappedf(samples.back(),.001),"ground_calls_median":grounds[grounds.size()/2],"ground_calls_p95":grounds[int(grounds.size()*.95)],"live_turret_balls_mean":snappedf(live.reduce(func(a,b):return a+b,0)/float(live.size()),.1)}
 print("FORT_TICK ",JSON.stringify(result))
 DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://../build/b93/fort-fight"))
 var path:="res://../build/b93/fort-fight/tick-profile-%s.json"%label
 FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(result,"  "))
 await clear();quit(0)
