extends SceneTree
# ARCHIVED b93: same; see check_b87_racing_cpu
# Ordinary normal CPU movement on the actual Greenville trail and Main Street.
# High-tier rider clearance is checked separately by check_greenville_routes_world.
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("TRAIL81_CPU_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host: Node=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await process_frame;host._offline();await process_frame
 if host.menus.title_ui: host.menus.hide_title()
 if host.cutscenes: host.cutscenes.set_process(false)
 host.set_physics_process(false);host.me().set_physics_process(false)
 var world: Node=host.get_node("World");var party: Node=host.competitive_party();party.set_physics_process(false)
 for kind in ["trail_sprint"]:
  check(party.start_round(kind,"unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal"}]}),kind+" actual-city event starts")
  party.set_physics_process(false);party._bots.set_physics_process(false)
  var bot: Node=party._bots.actors.values()[0];bot.set_physics_process(false)
  party.state.phase="playing";party._prepare()
  var game: RefCounted=party._game_module();var row: Dictionary=party.state.roster[str(bot.name)]
  var focus: Array=[]
  for i in range(0,game.points.size(),8): focus.append(Vector2(game.points[i].x,game.points[i].z))
  var began:=Time.get_ticks_msec()
  while Time.get_ticks_msec()-began<10000:
   world.stream(focus,10.0);world.update_colliders(game.points);await physics_frame
   if Time.get_ticks_msec()-began>2000 and world.ring_progress(focus[0],180,false)>.999: break
  var travel:=0.0;var rescues:=0;var previous: Vector3=bot.position;var ticks:=Engine.physics_ticks_per_second;var dt:=1.0/ticks
  print("TRAIL81_CPU_WORLD_RULES ticks=",ticks," new_terrain_rules=",str(party._bots.get_script().source_code).contains("trail_sprint"))
  for frame in 180*ticks:
   party._clock+=dt;party.state.elapsed+=dt
   party._bots._physics_process(dt)
   bot._physics_process(dt);party.toybox().tick(dt,party._riders());game.tick(dt,party._riders())
   var moved: float=previous.distance_to(bot.position)
   if moved>10: rescues+=1
   else: travel+=moved
   previous=bot.position
   if frame%15==0:
    world.stream([Vector2(bot.position.x,bot.position.z)],5.0);world.update_colliders([bot.position]);await physics_frame
   if (kind=="trail_sprint" and float(row.finish)>=0) or (kind=="market_relay" and int(row.relay_deliveries)>=1): break
  print("TRAIL81_CPU_WORLD_STATS kind=",kind," elapsed=",party.state.elapsed," travel=",travel," rescues=",rescues," gates=",row.ring," deliveries=",row.relay_deliveries," drops=",row.relay_drops," at=",bot.position," penalty=",row.get("trail_penalty",0)," off_returns=",row.get("trail_off_returns",0))
  check(float(row.get("trail_penalty",0))==0 and int(row.get("trail_off_returns",0))==0,"normal CPU never triggers a false off-trail penalty")
  check(bot.position.is_finite() and travel>1700,kind+" CPU travels through real city collision with ordinary movement")
  check(float(row.finish)>=0 if kind=="trail_sprint" else int(row.relay_deliveries)>=1,kind+" normal CPU completes its actual-world objective inside180seconds")
  party.stop_round();await process_frame
 host.queue_free();await process_frame;await process_frame
 print("TRAIL81_CPU_WORLD_RESULT failures=",failures)
 quit(failures)
