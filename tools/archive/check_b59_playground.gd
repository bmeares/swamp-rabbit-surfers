extends SceneTree
# ARCHIVED b93: starts the unreachable bulldog kind (code deleted in b93); see check_b93_downtown
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
 print("B59_PLAYGROUND ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 var floor:=StaticBody3D.new(); var collision:=CollisionShape3D.new(); var shape:=BoxShape3D.new(); shape.size=Vector3(10000,1,10000); collision.shape=shape; collision.position.y=-.5; floor.add_child(collision); main.add_child(floor)
 var filled: Array=[{"type":"human","id":"1"}]
 for i in 5: filled.append({"type":"bot","difficulty":"hard"})
 for kind in ["manhunt","crown_chase","bulldog"]:
  check(party.start_round(kind,"unity",{"participants":filled}),kind+" starts six participants")
  party.state.phase="playing"; party._prepare()
  var module=party._game_module(); var game: Dictionary=party.state.playground
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
  check(party._riders().values().all(func(r): return r.mode=="walk"),kind+" forces equal on-foot gear")
  var bot_id: String=party._bots.actors.keys()[0]; var bot: Node=party._bots.actors[bot_id]
  if kind=="manhunt":
   var source: String=party.state.roster.keys().filter(func(id): return party.state.roster[id].searcher)[0]
   var hider: String=party.state.roster.keys().filter(func(id): return not party.state.roster[id].searcher)[0]
   party._riders()[hider].global_position=party._riders()[source].global_position
   module.tick(.1,party._riders())
   check(not party.state.roster[hider].searcher,"headstart prevents contact tags")
   game.headstart=0; module.tick(.1,party._riders())
   check(party.state.roster[hider].searcher,"contact infects hider without eliminating their controls")
  elif kind=="crown_chase":
   var red_cap:=false; var small_rim:=false
   for child in module.crown.get_children():
    if child is MeshInstance3D and child.mesh is SphereMesh: red_cap=child.material_override.albedo_color==Color("a6203c")
    if child is MeshInstance3D and child.mesh is TorusMesh: small_rim=child.mesh.outer_radius*module.crown.scale.x<=.245001
   check(red_cap and small_rim and module.crown.scale.is_equal_approx(Vector3.ONE*.70),"head-sized 70% gold crown includes a red velvet cap")
   game.holder="1"; game.lock=0
   human.global_position=Vector3(module.CENTER.x+35,.1,module.CENTER.y+24)
   bot.global_position=human.global_position+Vector3(2.2,0,0)
   var screen:=StaticBody3D.new(); screen.position=human.global_position+Vector3(1.1,1,0)
   var screen_shape:=CollisionShape3D.new(); var screen_box:=BoxShape3D.new(); screen_box.size=Vector3(.2,3,6); screen_shape.shape=screen_box; screen.add_child(screen_shape); main.add_child(screen)
   party.state.roster[bot_id].dive_until=100
   await physics_frame
   module.tick(.1,party._riders())
   check(game.holder=="1","solid cover blocks a dive crown steal")
   screen.free(); await physics_frame
   check(module.crown.global_position.distance_to(module.head_transform(human).origin)<.01,"crown follows its current animated head anchor")
   bot.global_position=human.global_position; module.tick(.1,party._riders())
   check(game.holder==bot_id,"contact steals crown on host")
   check(human.knock_t>0,"crown steal gives old holder a gentle ragdoll bonk")
   module.tick(.1,party._riders()); check(game.holder==bot_id,"steal grace prevents instant ping-pong")
   human.knock_t=0; game.lock=0
   module.tick(.1,party._riders())
   check(game.holder==bot_id,"host snapshot recovery prevents steals even with remote knock_t zero")
   party.state.roster["1"].ready=0; module.action("1","use")
   check(float(party.state.roster["1"].dive_until)==0,"recovering actor cannot dive")
   check(module.ahead(bot_id,"1"),"buzzer ranking prefers current holder")
   game.holder="1"; game.lock=0
   bot.global_position=human.global_position+Vector3(0,0,5); bot.rotation.y=0
  else:
   check(float(game.wave_pause)>0 and human.party_stats.speed==0,"opening countdown stages all riders before first crossing")
   check(module.end_zones.size()==2 and module.hazards.is_empty(),"simple Sharks field has two colored destinations and no unrelated hazard rules")
   check(module.status(bot_id).contains("Ready") and module.guidance_target(bot_id).get("label","").contains("GOLD"),"countdown and guide name the same next safe end")
   check(module.role_labels.size()==6,"every rider has a readable role badge")
   game.side=1; game.hazards=[]; game.wave_pause=0
   party.state.roster[bot_id].searcher=false
   bot.global_position=party._ground(module.CENTER+Vector2(module.SAFE_LINE+1,23))
   module.tick(.1,party._riders()); check(party.state.roster[bot_id].crossings==1,"crossing reaches safe end")
   for id in module._survivors(): party.state.roster[id].crossed=true
   module.tick(.1,party._riders()); check(game.wave==2 and game.side==-1,"successful wave reverses direction")
   game.wave_pause=0; game.wave_left=9; party.state.roster[bot_id].ready=0
   module.action(bot_id,"rescue"); module.tick(.01,party._riders())
   check(bot.global_position.x>module.CENTER.x+module.SAFE_LINE and party.state.roster[bot_id].crossings==1 and not party.state.roster[bot_id].crossed,"return-wave rescue stays at start without free crossing")
   party.state.roster[bot_id].searcher=true
   check(absf(module.spawn(bot_id,1).x-module.CENTER.x)<.01,"rescued shark remains a center tagger")
   party.state.roster[bot_id].searcher=false
   game.wave_pause=0; game.wave_left=.01
   bot.global_position=party._ground(module.CENTER+Vector2(module.SAFE_LINE+1,23))
   module.tick(.1,party._riders()); check(party.state.roster[bot_id].searcher,"late runner joins sharks")
   party.state.roster[bot_id].searcher=false; party.state.roster[bot_id].crossed=false; party.state.roster[bot_id].crossings=0
   game.wave_left=22; game.wave_pause=0; game.side=1; game.heat_pause=0; game.heat_left=35
   bot.global_position=party._ground(module.CENTER+Vector2(-module.SAFE_LINE-1,-23.0 if posmod(bot_id.hash(),2)==0 else 23.0)); bot.rotation.y=-PI/2
  # Actual player physics + bot thinking, not a hand-moved position probe.
  if kind=="manhunt":
   game.headstart=0; game.done=false
   for id in party.state.roster:
    party.state.roster[id].searcher=id!="1"; party.state.roster[id].tagged_at=-1.0; party.state.roster[id].immunity=0
   human.global_position=party._ground(module.center()+Vector2(-15,0))
   bot.global_position=human.global_position+Vector3(0,0,8); bot.rotation.y=0
  party._prepare()
  var start: Vector3=bot.global_position
  var visual_id: int=bot.visual.get_instance_id()
  var animation_advanced:=false
  bot.set_physics_process(true)
  for i in (1020 if kind=="bulldog" else 180):
   await physics_frame
   party.state.elapsed+=1.0/60; party._clock+=1.0/60
   module.tick(1.0/60,party._riders()); party._prepare()
   if bot.rider_anim and bot.rider_anim.current_animation.begins_with("motion/") and bot.rider_anim.current_animation_position>.12: animation_advanced=true
  bot.set_physics_process(false)
  check(bot.global_position.distance_to(start)>3,kind+" CPU moves through actual character physics")
  check(bot.visual.get_instance_id()==visual_id,kind+" repeated preparation preserves the visual rig")
  check(animation_advanced,kind+" walking animation advances during real NPC movement")
  if kind=="crown_chase": check(game.holder!="1","CPU chases and steals from stationary holder")
  if kind=="manhunt": check(party.state.roster["1"].searcher,"CPU pursues and infects the stationary hider")
  if kind=="bulldog": check(party.state.roster[bot_id].crossings>0 or party.state.roster[bot_id].searcher,"CPU attempts a real wave and crosses or receives a foam tag")
  party.stop_round()
 # Three short heats continue after elimination, rotate roles and keep scored play.
 check(party.start_round("bulldog","unity",{"participants":filled,"duration":30}),"three-heat match starts")
 party.state.phase="playing"; party._prepare()
 var module=party._game_module(); var game: Dictionary=party.state.playground
 for bot in party._bots.actors.values(): bot.set_physics_process(false)
 var starting_shark: String=party.state.roster.keys().filter(func(id): return party.state.roster[id].searcher)[0]
 var surviving: String=party.state.roster.keys().filter(func(id): return not party.state.roster[id].searcher)[0]
 party.state.roster[surviving].points=8
 for id in party.state.roster:
  if id!=surviving and not party.state.roster[id].searcher: module._tag(id)
 module.tick(.01,party._riders())
 check(not module.finished() and game.heat==1 and game.heat_pause>0,"first last-runner result starts intermission instead of ending match")
 check(party.state.roster[surviving].points==11,"heat survivor gains three points without losing crossing score")
 check(module.status(surviving).contains("Heat 1/3") and module.status(surviving).contains("Rejoin in"),"intermission status explains scoring and next heat")
 module.tick(1.5,party._riders())
 var next_shark: String=party.state.roster.keys().filter(func(id): return party.state.roster[id].searcher)[0]
 check(game.heat==2 and next_shark!=starting_shark and module._survivors().size()==5,"second heat rejoins tagged players and rotates starting shark")
 check(party.state.roster[surviving].points==11 and party.state.roster[surviving].tagged_at<0,"heat reset preserves cumulative score and clears elimination")
 game.heat_left=.001; module.tick(.01,party._riders())
 check(not module.finished() and game.heat_pause>0,"second timed heat continues to third")
 module.tick(1.5,party._riders()); check(game.heat==3,"third heat starts")
 game.heat_left=.001; module.tick(.01,party._riders()); check(module.finished(),"third heat ends complete match")
 party.state.roster[starting_shark].points=40; party.state.roster[surviving].points=10
 check(module.ahead(starting_shark,surviving),"final ranking uses total points regardless of final role")
 party.stop_round()
 check(party.start_round("bulldog","unity",{"duration":30}),"solo practice budgets all three heats")
 party.state.phase="playing"; party._prepare(); module=party._game_module()
 while float(party.state.remaining)>0 and not module.finished():
  var dt:=minf(1.0/60,float(party.state.remaining))
  party.state.remaining=maxf(0,float(party.state.remaining)-dt); party.state.elapsed+=dt
  module.tick(dt,party._riders()); party._prepare()
 check(int(party.state.playground.heat)==3 and module.finished(),"three complete heats fit configured timer including intermissions")
 party.stop_round()
 for kind in ["manhunt","bulldog"]:
  check(party.start_round(kind,"unity",{"participants":[{"type":"human","id":"1"},{"type":"bot"}]}),kind+" two participants start")
  party.state.phase="playing"; party._prepare()
  for bot in party._bots.actors.values(): bot.set_physics_process(false)
  party._game_module().tick(.1,party._riders())
  check(not party._game_module().finished(),kind+" one initial runner receives a full round")
  party.stop_round()
 for kind in ["manhunt","crown_chase","bulldog"]:
  check(party.start_round(kind,"unity",{}),kind+" solo practice starts without CPUs")
  check(party.state.roster.size()==1 and party.state.playground.solo,"solo snapshot retains one player")
  party.state.phase="playing"; party._prepare()
  if kind=="manhunt":
   party.state.playground.headstart=0; human.global_position=party._ground(Vector2(party.state.playground.seeker[0],party.state.playground.seeker[1]))
   party._game_module().tick(.1,party._riders())
   check(party._game_module().finished(),"solo moving foam seeker can tag and finish")
  party.stop_round()
 main.free()
 print("B59_PLAYGROUND failures=",failures)
 quit(1 if failures else 0)
