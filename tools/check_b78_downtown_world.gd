extends SceneTree
var failures:=0
var main: Node
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("B78_DOWNTOWN_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 load("res://world/env.gd").save_quality("Basic")
 main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main
 await process_frame
 main._offline(); await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 main.set_physics_process(false)
 var party: Node=main.competitive_party(); party.set_physics_process(false)
 var crew: Array=[{"type":"human","id":"1"}]
 for i in 5: crew.append({"type":"bot","difficulty":"normal"})
 check(party.start_round("manhunt","downtown",{"participants":crew,"duration":240}),"full downtown round starts")
 for actor in party._riders().values(): actor.set_physics_process(false)
 var module=party._game_module(); var city=module.downtown(); var world: Node=main.get_node("World")
 var start:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-start<45000:
  world.terrain.stream(module.center()); world.stream([module.center()],2.0)
  await physics_frame
  if world.ring_progress(module.center(),220,true)>=.999 and Time.get_ticks_msec()-start>1500: break
 var excluded: Array[RID]=[]
 for rider in party._riders().values(): excluded.append(rider.get_rid())
 var checked:=0
 for i in party.state.roster.size():
  var id: String=str(party.state.roster.keys()[i]); var at: Vector3=module.spawn(id,i)
  world.update_colliders([at]); await physics_frame; await physics_frame
  var query:=PhysicsShapeQueryParameters3D.new(); var capsule:=CapsuleShape3D.new(); capsule.radius=.45; capsule.height=1.7
  query.shape=capsule; query.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.9); query.collision_mask=1; query.exclude=excluded
  var hits: Array=main.get_world_3d().direct_space_state.intersect_shape(query,8)
  var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*4,1,excluded)
  var support: Dictionary=main.get_world_3d().direct_space_state.intersect_ray(ray)
  check(hits.is_empty() and not support.is_empty(),"spawn %d clear/support at %s hits=%s" % [i,at,hits.map(func(hit): return str(hit.collider.get_path()))])
  checked+=1
 # The baked navigation network only follows streets, sidewalks and pedestrian
 # plazas. Sample its widest streets as well as all starts against live physics.
 for point: Vector2 in city.HIDES:
  var at: Vector3=city.safe_recovery(point)
  world.update_colliders([at]); await physics_frame
  var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*4,1,excluded)
  check(not main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(),"hideout route has collision support at %s" % at)
 var blocked:=0
 for pair in [[Vector2(112,-380),Vector2(230,-380)],[Vector2(78,-300),Vector2(30,-350)],[Vector2(135,-438),Vector2(220,-490)]]:
  var a: Vector3=party._ground(pair[0]); var b: Vector3=party._ground(pair[1])
  world.update_colliders([a,b,(a+b)*.5]); await physics_frame; await physics_frame
  if not city.clear_between(a,b): blocked+=1
 check(blocked>0,"real downtown building blocks break sight between streets (%d/3)" % blocked)
 party.stop_round(); main.queue_free(); await process_frame
 print("B78_DOWNTOWN_WORLD failures=",failures," starts=",checked)
 quit(1 if failures else 0)
