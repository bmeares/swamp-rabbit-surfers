extends SceneTree
var main: Node
var failures := 0
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 main = load("res://main.tscn").instantiate()
 root.add_child(main)
 current_scene = main
 await process_frame
 main._offline()
 await process_frame
 if main.menus.title_ui: main.menus.hide_title()
 main.set_physics_process(false)
 var player: Node3D = main.me()
 player.set_physics_process(false)
 var center := Vector2(-950,-455)
 player.global_position = main.ground(center) + Vector3.UP * 0.2
 var world: Node = main.get_node("World")
 var started := Time.get_ticks_msec()
 var ready := false
 while Time.get_ticks_msec()-started < 60000:
  await process_frame
  ready = world.ring_progress(center,100.0,true) >= 0.999
  if ready and Time.get_ticks_msec()-started > 1500: break
 print("LAWN_STREAM_READY ",ready," elapsed ",Time.get_ticks_msec()-started)
 if not ready: failures += 1
 var points: Array = []
 for radius in [0.0,9.9,12.96,16.38,18.0,20.0]:
  for i in 12:
   var xz: Vector2 = center + Vector2(cos(i*TAU/12),sin(i*TAU/12))*radius
   var foot: Vector3 = main.ground(xz)
   var capsule := CapsuleShape3D.new()
   capsule.radius = 0.65
   capsule.height = 2.0
   var q := PhysicsShapeQueryParameters3D.new()
   q.shape = capsule
   q.transform = Transform3D(Basis(),foot+Vector3.UP*1.3)
   q.collision_mask = 1
   q.exclude = [player.get_rid()]
   var hits: Array = player.get_world_3d().direct_space_state.intersect_shape(q,8)
   var vertical := PhysicsRayQueryParameters3D.create(foot+Vector3.UP*1.4,foot+Vector3.UP*120,1,[player.get_rid()])
   var overhead := player.get_world_3d().direct_space_state.intersect_ray(vertical)
   var clear: bool = hits.is_empty() and overhead.is_empty() and foot.is_finite()
   print("%s LAWN radius%.2f angle%d at%s body%d overhead%s" % ["PASS" if clear else "FAIL",radius,i,foot,hits.size(),overhead.get("collider","none")])
   if not clear: failures += 1
   points.append(foot)
   points.append(foot+Vector3.UP*3)
 var eye: Transform3D = load("res://party/arena_camera.gd").fit_transform(points,1.6,deg_to_rad(45.0))
 for i in 6:
  var target: Vector3 = main.ground(center+Vector2(cos(i*TAU/6),sin(i*TAU/6))*9.9)+Vector3.UP*1.4
  var ray := PhysicsRayQueryParameters3D.create(eye.origin,target,1,[player.get_rid()])
  var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
  print("%s LAWN shared sightline seat%d hit%s" % ["PASS" if hit.is_empty() else "FAIL",i,hit.get("collider","none")])
  if not hit.is_empty(): failures += 1
 print("LAWN_RESULT center",center," radius18 failures",failures)
 quit(0 if failures==0 else 1)
