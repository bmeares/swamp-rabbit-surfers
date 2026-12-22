extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B26 ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func settle(host):
 var deadline:=Time.get_ticks_msec()+120000
 while host.travel_pending and Time.get_ticks_msec()<deadline:await process_frame
 check(not host.travel_pending,"travel completes and removes loading cover")
 await process_frame
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
 host._offline();await process_frame;host.menus.hide_title()
 var p=host.me();p.set_physics_process(false);host.content.set_physics_process(false)
 host.save.free_play=false;host.save.quests={"q_steve_concert":{"step":1,"n":0}};host.save.bucks=500
 var quests:=JSON.stringify(host.save.quests);var owned:=JSON.stringify(host.save.owned)
 p.mode="bike";p.speed=10;p.velocity=Vector3(2,0,3)
 host.menus.open_pause();await process_frame
 var buttons=host.menus.pause_ui.find_children("ReedyRidesButton","Button",true,false)
 check(buttons.size()==1,"pause has one Reedy Rides shop shortcut")
 if buttons.is_empty():quit(1);return
 if "--render" in OS.get_cmdline_user_args():
  DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(Vector2i(720,1280));root.size=Vector2i(720,1280)
  for i in 5:await process_frame
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://../build/b26-qa/pause-visit-store.png")
 var origin:Vector3=p.position
 buttons[0].pressed.emit();await process_frame
 check(not host.travel_pending and p.position.is_equal_approx(origin),"shopping from Pause keeps the rider in place")
 check(is_instance_valid(host.lifestyle.panel) and host.lifestyle.panel.name=="ReedyRides","shortcut opens the live shop")
 host.lifestyle.close_panel();await process_frame
 # A chapter blocks travel, but never blocks shopping where you are.
 host.visit_reedy_rides.rpc_id(1);await process_frame
 check(not host.travel_pending and p.position.is_equal_approx(origin) and host.lifestyle.panel==null,"an active chapter blocks travel")
 check(JSON.stringify(host.save.quests)==quests,"in-place purchases and blocked travel preserve the chapter")
 host.save.quests={}
 host.econ[1]=host.save
 quests=JSON.stringify(host.save.quests)
 host.visit_reedy_rides.rpc_id(1);await settle(host)
 var store:Dictionary=host.lifestyle.store_entry();var target:=Vector2(store.x,store.z)
 check(host.menus.pause_ui==null and not paused,"shortcut closes pause and resumes streaming")
 check(Vector2(p.position.x,p.position.z).distance_to(target)<.1,"arrives at real Reedy Rides entrance")
 check(p.mode=="walk" and p.speed==0 and p.velocity==Vector3.ZERO,"arrival dismounts and stops movement")
 check(is_instance_valid(host.lifestyle.panel) and host.lifestyle.panel.name=="ReedyRides" and p.parked,"fullscreen store opens automatically")
 check(JSON.stringify(host.save.quests)==quests and host.save.bucks==500 and JSON.stringify(host.save.owned)==owned,"travel preserves missions, money and ownership")
 var support=p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p.position+Vector3.UP,p.position-Vector3.UP*4,1,[p.get_rid()]))
 check(not support.is_empty(),"physical ground loaded at store before arrival")
 if "--render" in OS.get_cmdline_user_args():
  for i in 5:await process_frame
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png("res://../build/b26-qa/arrival-store.png")
 host.lifestyle.close_panel();await process_frame
 check(not p.parked and Vector2(p.position.x,p.position.z).distance_to(target)<.1,"closing store leaves player free at entrance")
 host.trial[1]={"next":1};host.visit_reedy_rides.rpc_id(1);await settle(host)
 check(not host.trial.has(1) and is_instance_valid(host.lifestyle.panel),"travel outside a chapter cancels the trial")
 host.lifestyle.close_panel();await process_frame
 host.save.free_play=true
 host.trial[1]={"next":1}
 host.visit_reedy_rides.rpc_id(1);await settle(host)
 check(not host.trial.has(1) and host.lifestyle.panel.name=="ReedyRides","Free Play ends mini-game then opens store")
 host.lifestyle.close_panel();await process_frame
 host.lifestyle.enter({"id":"test_cafe","name":"Cafe","kind":"cafe"});await process_frame
 check(host.lifestyle.inside,"interior fixture entered")
 host.visit_reedy_rides.rpc_id(1);await settle(host)
 check(not host.lifestyle.inside and host.get_node("World").visible and host.lifestyle.panel.name=="ReedyRides","interior visit restores outside world and opens store")
 host.lifestyle.close_panel();await process_frame
 print("B26 COMPLETE failures=",failures)
 host.queue_free();await process_frame;quit(1 if failures else 0)
