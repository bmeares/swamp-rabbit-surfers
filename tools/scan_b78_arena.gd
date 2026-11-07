extends SceneTree
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main
 await process_frame
 main._offline(); await process_frame
 main.set_physics_process(false)
 var r=main.me(); r.set_physics_process(false); r.position=main.ground(Vector2(-950,-455))+Vector3.UP*2
 for i in 90: await process_frame
 for x in range(-50,51,10):
  for z in range(-32,33,8):
   var foot=main.ground(Vector2(-950+x,-455+z))
   var q=PhysicsRayQueryParameters3D.create(foot+Vector3.UP*1.8,foot+Vector3.UP*30,1,[r.get_rid()])
   var hit=r.get_world_3d().direct_space_state.intersect_ray(q)
   print("SCAN ",x," ",z," y=",foot.y," hit=",hit.get("collider","clear"))
 quit()
