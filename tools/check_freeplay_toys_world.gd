extends SceneTree
# Actual Main, Player rigs and streamed world collision; isolated user data via run_check.
var fails:=0
var host: Node
var world: Node
var service: Node
func check(ok: bool,message: String):
 print("FREEPLAY_TOYS_WORLD ","PASS " if ok else "FAIL ",message)
 if not ok: fails+=1
func frames(n: int):
 for _i in n: await process_frame
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 host=load("res://main.tscn").instantiate()
 root.add_child(host)
 await frames(2)
 host.save.free_play=true
 host._offline()
 await frames(3)
 if host.menus.title_ui: host.menus.hide_title()
 host.set_process(false)
 host.set_physics_process(false)
 world=host.get_node("World")
 service=host.get_node("FreePlayToys")
 service.set_physics_process(false)
 host.local_coop().join(97,0)
 await frames(2)
 host.local_coop().set_process(false)
 host.local_coop().set_physics_process(false) # Guest manager otherwise restores physics/repositions the staged target.
 var locals: Array=host.local_riders()
 check(locals.size()==2 and locals[0].get_script().resource_path=="res://player/player.gd","two actual Player controllers joined Free Play")
 if locals.size()<2: quit(1); return
 var a: Node3D=locals[0]
 var b: Node3D=locals[1]
 for r in locals: r.set_physics_process(false); r.parked=false; r.indoors=false; r.knock_t=0; r.mode="walk"; r.velocity=Vector3.ZERO
 if not is_instance_valid(service.scenery): service._build()
 check(service.available() and service.stations.size()==15,"actual main enables all fifteen public loan stations")
 var at: Vector3=service.stations[0].at
 a.global_position=at+Vector3.UP*.1
 b.global_position=at+Vector3(0,.1,-4)
 world.terrain.stream(Vector2(at.x,at.z))
 for _i in 5:
  world.stream([Vector2(at.x,at.z)],2.0)
  world.update_colliders([at])
  await frames(2)
 await physics_frame
 var support:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.5,at-Vector3.UP*1.5,1)
 support.exclude=[a.get_rid(),b.get_rid()]
 check(not root.world_3d.direct_space_state.intersect_ray(support).is_empty(),"loan station stands on actual streamed collision")
 var id_a: String=service._id(a)
 var id_b: String=service._id(b)
 service._action(id_a,"borrow")
 service._refresh_visual(a,service.inventory.get(id_a,{}))
 check(service.inventory.get(id_a,{}).get("weapon","")=="foam" and a.get_node_or_null("FreePlayToy")!=null,"X/F equips modeled toy on actual rider")
 service.clock=1.0
 a.rotation.y=0
 # Stage after asynchronous guest/world setup, directly in the actual firing line.
 b.global_position=a.global_position- a.global_basis.z*4.0
 b.velocity=Vector3.ZERO
 service._action(id_a,"use")
 check(service.shots.size()==1,"actual equipped player fires authoritative toy")
 var debug_from: Vector3=service.shots[0].at
 var debug_target: Vector3=b.global_position+Vector3.UP
 var debug_query:=PhysicsRayQueryParameters3D.create(debug_from,debug_target,1)
 debug_query.exclude=[a.get_rid(),b.get_rid()]
 var debug_hit: Dictionary=root.world_3d.direct_space_state.intersect_ray(debug_query)
 print("FREEPLAY_TOYS_WORLD shot_trace from=",debug_from," target=",debug_target," wall=",debug_hit.get("collider")," hit_at=",debug_hit.get("position")," shield=",service.shields.get(id_b,0)," clock=",service.clock)
 service._tick_shots(.17,service._riders())
 check(b.knock_t>0 and b.get_node_or_null("PartyBonkPose")!=null,"real projectile knocks player and animates actual floppy rig")
 var impulse: Vector2=b._knock_vel
 service._hit(id_b,Vector2.LEFT*20)
 check(b._knock_vel==impulse,"post-bonk shield protects actual player from repeated impacts")
 var pose: Node=b.get_node_or_null("PartyBonkPose")
 if pose: pose.finish()
 b.knock_t=0
 service.clock=5.0
 service.shields.clear()
 service.shots.clear()
 # Put a real collider less than one metre ahead of the target: hit radius alone
 # previously let the projectile bonk this player through the barrier.
 var wall:=StaticBody3D.new()
 wall.collision_layer=1
 var shape:=CollisionShape3D.new()
 shape.shape=BoxShape3D.new()
 shape.shape.size=Vector3(3,3,.12)
 wall.add_child(shape)
 root.add_child(wall)
 wall.global_position=b.global_position+Vector3(0,1,.65)
 await physics_frame
 service._action(id_a,"use")
 service._tick_shots(.25,service._riders())
 check(b.knock_t==0,"near-wall hit radius cannot bonk through actual collision")
 wall.queue_free()
 await physics_frame
 service.clock=6.0
 service.inventory[id_a].item="spring"
 service._action(id_a,"use")
 check(a.velocity.y>=9,"spring item applies actual Player upward velocity")
 service.clock=7.0
 service.inventory[id_a].item="tailwind"
 service._action(id_a,"use")
 var base: Dictionary=a.MODES.walk
 check(service.drive_config(a,base).speed>base.speed,"tailwind changes real walking drive settings")
 service.clock=8.0
 a.global_position=service.stations[4].at
 service._action(id_a,"borrow")
 service._refresh_visual(a,{})
 check(not service.inventory.has(id_a) and a.get_node_or_null("FreePlayToy")==null,"return rack removes borrowed mesh and inventory")
 # Local B/G must stay owned by an open vehicle chooser and modal menus.
 service.clock=10.0
 service.cooldowns.erase(id_a)
 service.shots.clear()
 service.inventory[id_a]={"weapon":"foam","item":""}
 var selector=load("res://ui/vehicle_selector.gd").new(a)
 a.add_child(selector)
 selector.is_open=true
 var prior_selector: Variant=a.selector
 a.selector=selector
 Input.action_press("gear")
 service._physics_process(.01)
 check(service.shots.is_empty() and service.inventory.has(id_a),"open vehicle chooser blocks toy input without clearing borrowed inventory")
 Input.action_release("gear")
 a.selector=prior_selector
 selector.queue_free()
 var modal:=Control.new()
 root.add_child(modal)
 host.menus.pause_ui=modal
 Input.action_press("gear")
 service._physics_process(.01)
 check(service.shots.is_empty() and service.inventory.has(id_a),"ControllerUI modal blocks local toy input without affecting inventory")
 Input.action_release("gear")
 host.menus.pause_ui=null
 modal.queue_free()
 # Shield-only contact state must also disappear when leaving Free Play.
 service.inventory.clear()
 service.shields[id_b]=service.clock+20
 service.cooldowns[id_b]=service.clock+20
 host.save.free_play=false
 service._physics_process(.01)
 check(service.inventory.is_empty() and service.boosts.is_empty() and service.shields.is_empty() and service.cooldowns.is_empty() and service.stations.is_empty(),"mode exit clears every temporary dictionary even without inventory")
 host.queue_free()
 await frames(2)
 print("FREEPLAY_TOYS_WORLD DONE failures=",fails)
 quit(1 if fails else 0)
