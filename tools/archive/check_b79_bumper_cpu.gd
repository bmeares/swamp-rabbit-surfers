extends SceneTree
# ARCHIVED b93: same; see check_b88_bounce_bump
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("B79_BUMPER_CPU ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main); current_scene=main
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal","vehicle":"bike"},{"type":"bot","difficulty":"normal","vehicle":"bike"},{"type":"bot","difficulty":"hard","vehicle":"cargo_bike"},{"type":"bot","difficulty":"easy","vehicle":"bike"},{"type":"bot","difficulty":"normal","vehicle":"scooter"}]
 check(party.start_round("bumper","falls",{"participants":crew}),"six-player arena starts")
 party.state.phase="playing"; party._prepare(); party._bots.set_physics_process(false)
 var helper: RefCounted=party._bumper_game()
 var human_start: Vector3=human.position
 var human_moved:=0.0
 var travelled: Dictionary={}; var survived: Dictionary={}; var previous: Dictionary={}; var crossings: Dictionary={}
 for id in party._bots.actors:
  var actor: Node3D=party._bots.actors[id]; actor.set_physics_process(false)
  travelled[id]=0.0; survived[id]=0.0; previous[id]=actor.position; crossings[id]={}
 for i in 4: await physics_frame
 for step in 60*40:
  var dt:=1.0/60; party._clock+=dt; party.state.elapsed+=dt
  if not party.state.roster["1"].eliminated:
   human._physics_process_body(dt)
   human_moved=maxf(human_moved,human.position.distance_to(human_start))
  for actor in party._bots.actors.values(): actor._physics_process(dt)
  helper.tick(dt,party._riders()); party._bumper_tick(party._riders())
  for id in party._bots.actors:
   var actor: Node3D=party._bots.actors[id]; var row: Dictionary=party.state.roster[id]
   if not row.eliminated:
    travelled[id]+=actor.position.distance_to(previous[id]); previous[id]=actor.position
    survived[id]+=dt
    crossings[id][Vector2i(floori((actor.position.x-party.TOWER.x)/8),floori((actor.position.z-party.TOWER.z)/8))]=true
    if actor.position.y<party.TOWER.y-1.6 or Vector2(actor.position.x-party.TOWER.x,actor.position.z-party.TOWER.z).length()>party.BUMPER_RADIUS+1.5:
     row.eliminated=true; row.finish=party.state.elapsed; actor.party_locked=true
     party._effect(id,"respawn",party.TOWER+Vector3.UP*5,Vector2.ZERO)
  for timer_row in party.state.roster.values():
   for key in ["shield","boost","slow","rocket"]: timer_row[key]=maxf(0,float(timer_row.get(key,0))-dt)
  if not party.state.roster["1"].eliminated and (human.position.y<party.TOWER.y-1.6 or Vector2(human.position.x-party.TOWER.x,human.position.z-party.TOWER.z).length()>party.BUMPER_RADIUS+1.5):
   party.state.roster["1"].eliminated=true; human.party_locked=true; party._effect("1","respawn",party.TOWER+Vector3.UP*5,Vector2.ZERO)
  if step%30==0: await physics_frame
 var picked:=0; var walked:=0
 for id in party._bots.actors:
  var row: Dictionary=party.state.roster[id]
  print("B79_CPU_RESULT ",id," travelled=",travelled[id]," survived=",survived[id]," cells=",crossings[id].size()," picked=",row.bumper_picks," held=",row.item," eliminated=",row.eliminated)
  if float(travelled[id])>10: walked+=1
  picked+=int(row.bumper_picks)
 print("B79_CPU_IDLE_HUMAN moved=",human_moved," eliminated=",party.state.roster["1"].eliminated)
 check(human_moved>1.0,"idle human is physically moved by hazards and opponents")
 check(walked>=4,"CPUs navigate physical lanes and obstacles instead of remaining at spawn")
 check(picked>=2,"CPUs collect actual available powerups")
 check(survived.values().filter(func(t): return float(t)>5).size()>=4,"hole-aware navigation avoids immediate mass self-elimination")
 check(party._bots.actors.values().all(func(actor): return actor.position.is_finite()),"all actor movement remains finite")
 party.stop_round(); main.free(); await process_frame
 print("B79_BUMPER_CPU_RESULT failures=",failures)
 quit(failures)
