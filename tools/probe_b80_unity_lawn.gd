extends SceneTree
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main; await process_frame; main._offline(); await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 main.set_physics_process(false); main.me().set_physics_process(false)
 var world: Node=main.get_node("World"); var focus:=Vector2(-1040,-790)
 main.me().position=main.ground(focus)+Vector3.UP
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<4000:
  world.terrain.stream(focus); world.stream([focus],2); await physics_frame
  if world.ring_progress(focus,120,true)>=.999 and Time.get_ticks_msec()-started>1500: break
 var shape:=CapsuleShape3D.new(); shape.radius=.65; shape.height=1.8
 for center: Vector2 in [Vector2(-980,-780),Vector2(-1000,-800),Vector2(-1100,-800),Vector2(-1080,-800),Vector2(-1060,-800),Vector2(-1040,-800),Vector2(-1020,-800),Vector2(-980,-800),Vector2(-1000,-780),Vector2(-1080,-960),Vector2(-1220,-940),Vector2(-1158,-671)]:
  var points: Array=[]
  for x in range(-40,41,8):
   for z in range(-24,25,8): points.append(main.ground(center+Vector2(x,z)))
  world.terrain.stream(center); world.stream([center],1); world.update_colliders(points)
  for frame in 5: await physics_frame
  var hits:=0; var roof:=0; var unsupported:=0; var low:=INF; var high:=-INF; var obstacles: Dictionary={}
  for foot: Vector3 in points:
   low=minf(low,foot.y); high=maxf(high,foot.y)
   var query:=PhysicsShapeQueryParameters3D.new(); query.shape=shape; query.transform=Transform3D(Basis.IDENTITY,foot+Vector3.UP*1.15); query.exclude=[main.me().get_rid()]
   var found: Array=main.get_world_3d().direct_space_state.intersect_shape(query,4)
   if not found.is_empty():
    hits+=1
    for hit in found: obstacles[str(hit.collider.get_path())]=true
   var ray:=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.8,foot-Vector3.UP*2,1,[main.me().get_rid()])
   if main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): unsupported+=1
   ray=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*2,foot+Vector3.UP*16,1,[main.me().get_rid()])
   if not main.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(): roof+=1
  print("UNITY_CANDIDATE center=",center," hits=",hits," roof=",roof," unsupported=",unsupported," height_range=",high-low," obstacles=",obstacles.keys())
 main.queue_free(); await process_frame; quit()
