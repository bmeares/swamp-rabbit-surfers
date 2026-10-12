extends SceneTree
var host: Node
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool,label: String):
 print("SHOOTOUT_WORLD ","PASS " if ok else "FAIL ",label)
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
 var points: Array=[]
 for station in party.stations: points.append({"at":station.at,"name":station.kind})
 var roster: Dictionary=party.state.roster.duplicate(true)
 for count in range(1,7):
  party.state.roster={}
  for i in count: party.state.roster[str(i)]={}
  for i in count: points.append({"at":party._spawn(str(i),i),"name":"spawn %d/%d"%[i+1,count]})
 party.state.roster=roster
 check(party.SHOOTOUT_RADIUS>=36,"arena has at least four times previous area")
 for item in points:
  var at: Vector3=item.at
  world.update_colliders([at]); await physics_frame
  var query:=PhysicsShapeQueryParameters3D.new()
  var capsule:=CapsuleShape3D.new(); capsule.radius=.65; capsule.height=1.7
  query.shape=capsule; query.transform=Transform3D(Basis(),at+Vector3.UP*.9); query.collision_mask=1; query.exclude=exclude
  var hits: Array=host.get_world_3d().direct_space_state.intersect_shape(query,8)
  var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,at-Vector3.UP*3,1,exclude)
  var floor: Dictionary=host.get_world_3d().direct_space_state.intersect_ray(ray)
  check(hits.is_empty() and not floor.is_empty(),"%s clear and supported at %s hits=%s"%[item.name,at,hits.map(func(hit):return str(hit.collider.get_path()))])
 party.stop_round(); host.queue_free(); await process_frame
 print("SHOOTOUT_WORLD DONE failures=",failures); quit(1 if failures else 0)
