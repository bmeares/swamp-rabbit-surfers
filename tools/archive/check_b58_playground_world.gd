extends SceneTree
# ARCHIVED b93: same: crown_chase / bulldog arenas no longer exist; see check_b93_downtown, check_b88_pursuit_cpu
var host: Node
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("PLAYGROUND_WORLD ","PASS " if ok else "FAIL ",label)
 if not ok: failures+=1
func run():
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host)
 host._offline()
 if host.menus.title_ui: host.menus.hide_title()
 var party: Node=host.competitive_party()
 check(party.start_round("shootout","unity"),"larger arena starts")
 party.set_physics_process(false)
 host.set_physics_process(false)
 for r in party._riders().values(): r.set_physics_process(false)
 var world: Node=host.get_node("World")
 var center: Vector2=party.SHOOTOUT_CENTER
 host.me().global_position=host.ground(center)
 var until:=Time.get_ticks_msec()+45000
 while Time.get_ticks_msec()<until:
  world.terrain.stream(center); world.stream([center],2.0); world.update_colliders([host.ground(center)])
  await physics_frame
  if world.ring_progress(center,100,true)>=.999: break
 var exclude: Array[RID]=[]
 for rider in party._riders().values(): exclude.append(rider.get_rid())
 for kind in ["manhunt","crown_chase","bulldog"]:
  party.stop_round()
  check(party.start_round(kind,"unity",{"participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}),kind+" six-player arena starts")
  for rider in party._riders().values(): rider.set_physics_process(false)
  var points: Array=[]
  for i in party.state.roster.size(): points.append({"at":party._spawn(str(party.state.roster.keys()[i]),i),"name":kind+" spawn "+str(i)})
  if kind=="crown_chase": points.append({"at":host.ground(center),"name":"loose crown"})
  if kind=="bulldog":
   for x in [-21,21]:
    for z in [-11,11]: points.append({"at":party._ground(center+Vector2(x,z)),"name":"safe crossing lane"})
  exclude=[]
  for rider in party._riders().values(): exclude.append(rider.get_rid())
  for item in points:
   var at: Vector3=item.at
   world.update_colliders([at]); await physics_frame
   var query:=PhysicsShapeQueryParameters3D.new()
   var capsule:=CapsuleShape3D.new(); capsule.radius=.65; capsule.height=1.7
   query.shape=capsule; query.transform=Transform3D(Basis(),at+Vector3.UP*.9); query.collision_mask=1; query.exclude=exclude
   var hits: Array=host.get_world_3d().direct_space_state.intersect_shape(query,8)
   var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*3,1,exclude)
   var support: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(ray)
   check(hits.is_empty() and not support.is_empty(),"%s clear and supported at %s hits=%s"%[item.name,at,hits.map(func(hit):return str(hit.collider.get_path()))])
 party.stop_round(); host.queue_free(); await process_frame
 print("PLAYGROUND_WORLD DONE failures=",failures); quit(1 if failures else 0)
