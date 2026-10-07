extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B24_PRESENTATION ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func shot(name:String):
 for i in 4:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://../build/b24-qa/"+name+".png")
func _initialize():call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
 for i in range(1,7):host.create_slot(i,"story" if i%2 else "free")
 for size in [Vector2i(720,1280),Vector2i(1280,720)]:
  DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(size);root.size=size;await process_frame
  host.menus.show_slots();await shot("slots-%dx%d"%[size.x,size.y])
  var dialog=host.menus.title_ui.get_node("ModeChoice");var panel=dialog.find_children("*","PanelContainer",true,false)[0]
  check(root.get_visible_rect().encloses(panel.get_global_rect()),"slots fit "+str(size))
  host.menus._close_slots(dialog);host.menus._confirm_delete_slot(1,{"free_play":false});await shot("delete-%dx%d"%[size.x,size.y])
  panel=host.menus.title_ui.get_node("ModeChoice").find_children("*","PanelContainer",true,false)[0]
  check(root.get_visible_rect().encloses(panel.get_global_rect()),"confirmation fits "+str(size))
  host.menus._close_slots(host.menus.title_ui.get_node("ModeChoice"));await process_frame
 host._offline();await process_frame;host.menus.hide_title();host.save.free_play=false;root.disable_3d=false
 var p=host.me();p.set_physics_process(false);host.content.set_physics_process(false)
 var photo=root.get_node("Interact").explore.photo
 for size in [Vector2i(720,1280),Vector2i(1280,720)]:
  DisplayServer.window_set_size(size);root.size=size;await process_frame
  check(photo.enter(),"camera opens "+str(size));photo._layout_chrome();await shot("photo-%dx%d"%[size.x,size.y])
  var actions=photo.chrome.get_node("TouchActions")
  check(root.get_visible_rect().encloses(actions.get_global_rect()),"touch camera toolbar fits "+str(size))
  check(not photo.chrome.get_node("HidePlayer").visible,"duplicate subject toggle hidden on phone")
  photo._set_hide_player(true);photo.save_postcard();photo.exit(true)
  for i in 4:await process_frame
  check(p.visible and photo._photo_layers.is_empty() and not photo._saving and not photo.layer.visible,"Done during capture restores subject/UI/time")
  check(p.cam.is_current() and Engine.time_scale==1,"gameplay camera restored after cancelled capture")
 check(photo.enter(),"camera reopens after capture cancellation");photo._set_hide_player(true)
 var saved=await photo.save_postcard();check(saved.get("file","")!="","real rendered postcard saved")
 photo.exit(true);await process_frame
 check(p.visible and p.cam.is_current() and photo._photo_layers.is_empty(),"saved hidden-subject postcard never hides gameplay player")
 host.lifestyle.guide.minimized=true;host.lifestyle.guide.collapse_after=0;host.lifestyle.guide.objective_key=host.lifestyle.guide._objective_key(host.content.mission_text())
 await shot("player-after-postcard")
 root.disable_3d=true;host.lifestyle.guide.objective_key="";host.lifestyle.guide.timer=0;host.lifestyle.guide._process(.3)
 await shot("mission-help-guide")
 host.queue_free();await process_frame;quit(1 if failures else 0)
