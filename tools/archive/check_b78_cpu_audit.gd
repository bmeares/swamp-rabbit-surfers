extends SceneTree
# ARCHIVED b93: drives rabbit_rally.gd and jetpack_games.gd, deleted in b93; see per-game CPU checks (check_b81_soccer_cpu, check_b88_pursuit_cpu, check_b88_shootout_cpu, check_fort_fight_cpu)
var failures:=0
var party: Node
var main: Node
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("CPU_AUDIT ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 main=fx.World.new(); main.name="Main"; root.add_child(main)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party); party.set_physics_process(false)
 var floor:=StaticBody3D.new(); var col:=CollisionShape3D.new(); var box:=BoxShape3D.new(); box.size=Vector3(10000,1,10000); col.shape=box; floor.position.y=-.5; floor.add_child(col); main.add_child(floor)
 var participants: Array=[{"type":"human","id":"1"},{"type":"bot","vehicle":"bike","difficulty":"normal"}]
 for kind in ["rabbit_rally","platform_climb","jetpack_race"]:
  party.stop_round(); check(party.start_round(kind,"unity",{"participants":participants}),kind+" start")
  party.state.phase="playing"; party._prepare(); party._bots.set_physics_process(false)
  var module: RefCounted=party._game_module()
  var bot: Node=party._bots.actors.values()[0]; var id: String=party._id(bot); var row: Dictionary=party.state.roster[id]
  bot.set_physics_process(false)
  if kind=="platform_climb": human.position=Vector3(-950,module.floor_y+4,-455)
  else: human.position=Vector3(100,100,100)
  for i in 3: await physics_frame
  var bounces:=0; var last_vy:=0.0; var max_y: float=bot.position.y; var min_y: float=bot.position.y; var restarts:=0
  var steps:=60*150 if kind=="rabbit_rally" else 60*90 if kind=="jetpack_race" else 60*30
  for step in steps:
   var dt:=1.0/60
   party._clock+=dt; party.state.elapsed+=dt; party.state.remaining=maxf(0,float(party.state.remaining)-dt)
   bot._physics_process(dt)
   module.tick(dt,party._riders())
   for d in party.state.roster.values():
    for key in ["shield","boost","slow","rocket"]: d[key]=maxf(0,float(d.get(key,0))-dt)
   if bot.velocity.y>10 and last_vy<=1: bounces+=1
   last_vy=bot.velocity.y; max_y=maxf(max_y,bot.position.y); min_y=minf(min_y,bot.position.y)
   if step%60==0: await physics_frame
   if step%600==0: print("CPU_AUDIT_STEP ",kind," s=",step/60," pos=",bot.position," speed=",bot.speed," ring=",row.ring," points=",row.points," ready=",row.ready," controls=",bot.controls)
   if float(row.finish)>=0: break
  print("CPU_AUDIT_RESULT ",kind," pos=",bot.position," ring=",row.ring," points=",row.points," finish=",row.finish," bounces=",bounces," min_y=",min_y," max_y=",max_y," seconds=",party.state.elapsed)
  if kind=="rabbit_rally": check(int(row.ring)>=72 and float(row.finish)>=0,"rally CPU completes three laps on actual colliders")
  elif kind=="platform_climb":
   check(bounces>=4,"Bounce CPU repeatedly rebounds using rider physics")
   check(max_y>module.floor_y+10,"Bounce CPU reaches actual airborne play height")
   check(int(row.points)>0,"Bounce CPU can tag a real opponent")
  else: check(int(row.ring)>=7,"Sky Treasure CPU collects a full set within the ninety-second expanded round")
 party.stop_round(); main.free(); await process_frame
 print("CPU_AUDIT_FINISHED failures=",failures)
 quit(failures)
