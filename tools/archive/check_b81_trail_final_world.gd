extends SceneTree
# ARCHIVED b93: same; see check_b87_racing_city
# Final actual-physics city proof: supported six-seat route, then ordinary Normal CPU.
var failures:=0
var checks:=0
var host: Node
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("TRAIL81_FINAL_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func clear_at(at: Vector3,excluded: Array[RID]) -> Dictionary:
 var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*2.5,1,excluded)
 var floor_hit: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(ray)
 var foot:=at
 if not floor_hit.is_empty():foot.y=floor_hit.position.y+.03
 var query:=PhysicsShapeQueryParameters3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.38;capsule.height=1.75;query.shape=capsule;query.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*.9);query.exclude=excluded;query.collision_mask=1
 var hits: Array=host.get_world_3d().direct_space_state.intersect_shape(query,6)
 return {"clear":hits.is_empty(),"floor":not floor_hit.is_empty(),"hits":hits.map(func(hit):return str(hit.collider.get_path()))}
func stop_motion(party: Node):
 party.set_physics_process(false);party._bots.set_physics_process(false)
 for actor in party._riders().values():actor.set_physics_process(false)
func run():
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await process_frame;host._offline();await process_frame;host.party_session=true
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 host.set_physics_process(false);host.me().set_physics_process(false)
 var world: Node=host.get_node("World");var party: Node=host.competitive_party()
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5:crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("trail_sprint","unity",{"format":"practice","participants":crew}),"six-seat real-world trail starts")
 stop_motion(party)
 var game: RefCounted=party._game_module();var excluded: Array[RID]=[]
 for actor in party._riders().values():excluded.append(actor.get_rid())
 var focus: Array=[]
 for i in range(0,game.points.size(),5):focus.append(Vector2(game.points[i].x,game.points[i].z))
 var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<10000:
  world.stream(focus,10.0);await physics_frame
  if Time.get_ticks_msec()-began>2000 and world.ring_progress(focus[0],180,false)>.999:break
 var points: Array=game.points.duplicate()
 for id in party.state.roster:points.append(game.spawn(id,int(party.state.roster[id].event_seat)))
 var clear:=0;var support:=0;var bad: Array=[]
 for at: Vector3 in points:
  host.me().position=at+Vector3.UP*.2
  world.terrain.stream(Vector2(at.x,at.z));world.stream([Vector2(at.x,at.z)],8.0);world.update_colliders([at]);await physics_frame;await physics_frame
  var result:=clear_at(at,excluded)
  if result.clear:clear+=1
  if result.floor:support+=1
  if not result.clear or not result.floor:bad.append({"at":at,"floor":result.floor,"hits":result.hits})
 print("TRAIL81_FINAL_SURVEY samples=",points.size()," clear=",clear," supported=",support," length=",game.distances.back()," bad=",bad)
 check(clear==points.size(),"every centerline and six-seat start has real standing capsule clearance")
 check(support==points.size(),"every point has actual city floor support")
 check(game.points.back().z>60 and game.points.back().x>-35,"course finishes inside Falls Park beside Liberty Bridge")
 party.stop_round();await physics_frame;await physics_frame
 check(party.start_round("trail_sprint","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot","difficulty":"normal"}]}),"ordinary Normal CPU race starts")
 stop_motion(party);party.state.phase="playing";party._prepare();game=party._game_module()
 var bot: Node=party._bots.actors.values()[0];bot.set_physics_process(false)
 var row: Dictionary=party.state.roster[str(bot.name)]
 began=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<8000:
  world.stream([Vector2(bot.position.x,bot.position.z)],10.0);world.update_colliders([bot.position]);await physics_frame
  if Time.get_ticks_msec()-began>1800 and world.ring_progress(Vector2(bot.position.x,bot.position.z),100,false)>.999:break
 var travel:=0.0;var rescues:=0;var previous: Vector3=bot.position;var ticks:=Engine.physics_ticks_per_second;var dt:=1.0/ticks
 for frame in 180*ticks:
  party._clock+=dt;party.state.elapsed+=dt;party._sync_streaming()
  party._bots._physics_process(dt);bot._physics_process(dt);party.toybox().tick(dt,party._riders());game.tick(dt,party._riders())
  var moved: float=previous.distance_to(bot.position)
  if moved>10:rescues+=1
  else:travel+=moved
  previous=bot.position
  if frame%15==0:
   world.stream([Vector2(bot.position.x,bot.position.z)],5.0);world.update_colliders([bot.position]);await physics_frame
  if float(row.finish)>=0:break
 print("TRAIL81_FINAL_CPU elapsed=",party.state.elapsed," travel=",travel," rescues=",rescues," gates=",row.ring," penalty=",row.trail_penalty," off_returns=",row.trail_off_returns," at=",bot.position)
 check(float(row.finish)>=0 and travel>1950,"Normal CPU completes the actual two-kilometer route within three minutes")
 check(rescues==0 and int(row.trail_off_returns)==0 and float(row.trail_penalty)==0,"ordinary real-world riding needs no rescue or false grass penalty")
 check(bot.position.is_finite(),"full route movement remains finite")
 party.stop_round();host.queue_free();await process_frame;await process_frame
 print("TRAIL81_FINAL_WORLD_RESULT checks=",checks," failures=",failures);quit(failures)
