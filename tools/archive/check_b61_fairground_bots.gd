extends SceneTree
# ARCHIVED b93: same: fairground_games.gd deleted; no live equivalent (the game is gone)
var failures:=0
func _initialize(): call_deferred("run")
func check(value: bool,label: String):
 print("FAIRGROUND_BOTS ","PASS " if value else "FAIL ",label)
 if not value: failures+=1
func run():
 for child in root.get_children(): child.set_process(false); child.set_physics_process(false)
 var fx=load("res://../tools/party_bots_fixture.gd")
 var main=fx.World.new(); main.name="Main"; root.add_child(main)
 var human=fx.Human.new(); human.name="1"; main.players.add_child(human)
 var party=load("res://party/competition.gd").new(); party.main=main; main.party=party; main.add_child(party)
 var floor:=StaticBody3D.new(); var c:=CollisionShape3D.new(); var shape:=BoxShape3D.new(); shape.size=Vector3(10000,1,10000); c.shape=shape; c.position.y=-.5; floor.add_child(c); main.add_child(floor)
 var participants: Array=[{"type":"human","id":"1"}]
 for i in 5: participants.append({"type":"bot","difficulty":"hard"})
 for kind in ["cornhole","balloon_pop","platform_climb"]:
  check(party.start_round(kind,"unity",{"participants":participants}),kind+" starts six real participants")
  party.set_physics_process(false); party.state.phase="playing"; party._prepare()
  var module=party._game_module()
  var frames:=3600 if kind=="cornhole" else 6000 if kind=="balloon_pop" else 1800
  for frame in frames:
   await physics_frame
   party._clock+=1.0/60; party.state.elapsed+=1.0/60
   module.tick(1.0/60,party._riders())
   if kind=="cornhole" and party._bots.actors.keys().all(func(id): return int(party.state.roster[id].bags)==0) and party.state.fairground.shots.all(func(shot): return shot.landed): break
   if kind!="cornhole" and module.finished(): break
  var rows: Array=[]
  for id in party._bots.actors:
   var row: Dictionary=party.state.roster[id]
   rows.append({"id":id,"pts":row.points,"bags":row.bags,"step":row.step,"at":party._bots.actors[id].position,"ground":party._bots.actors[id].is_on_floor()})
  print("FAIRGROUND_BOTS RESULT ",kind," elapsed=",party.state.elapsed," rows=",rows)
  check(rows.size()==5,kind+" keeps five physical CPUs plus human")
  if kind=="cornhole":
   check(rows.all(func(row): return int(row.bags)==0),"all CPUs charge and throw their six bags")
   check(rows.any(func(row): return int(row.pts)>0),"real CPU ballistic throws hit board or hole")
   check(float(party.state.elapsed)>=30 and rows.any(func(row): return int(row.pts)<18),"CPU toss cadence and dispersion leave human time and a fair scoring chance")
  elif kind=="balloon_pop":
   check(module.finished(),"real CPU movement and aimed darts clear all three balloon waves")
   check(float(party.state.elapsed)>=45 and float(party.state.elapsed)<=90,"six-player CPU balloon round lasts a meaningful 45–90 seconds")
  else: check(rows.any(func(row): return int(row.step)>=6),"real CPU jump controls advance at least six ordered platforms")
  party.stop_round()
  for i in 3: await physics_frame
 main.queue_free(); await process_frame
 print("FAIRGROUND_BOTS DONE failures=",failures); quit(1 if failures else 0)
