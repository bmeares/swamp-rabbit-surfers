extends SceneTree
var failures:=0
func check(ok:bool,label:String):
 print("B24_CORE ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func _initialize():call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Basic")
 var host=load("res://main.tscn").instantiate();root.add_child(host);await process_frame
 FileAccess.open("user://save.json",FileAccess.WRITE).store_string('{"bucks":99}')
 host.create_slot(1,"story");host.create_slot(2,"free");host.SAVE="user://slot_1.json"
 var second:=FileAccess.get_file_as_string("user://slot_2.json")
 check(not host.delete_slot(0) and not host.delete_slot(7),"invalid slots rejected")
 host.menus.show_slots();await process_frame
 var dialog=host.menus.title_ui.get_node("ModeChoice");host.menus._close_slots(dialog);host.menus._confirm_delete_slot(1,{"free_play":false});await process_frame
 check(root.gui_get_focus_owner().text=="Keep this slot","deletion defaults to cancellation")
 check(FileAccess.file_exists("user://slot_1.json"),"opening confirmation never deletes")
 host.menus._close_slots(host.menus.title_ui.get_node("ModeChoice"))
 check(host.delete_slot(1) and not FileAccess.file_exists("user://slot_1.json"),"selected slot deleted")
 check(host.SAVE=="user://slot_2.json" and FileAccess.get_file_as_string(host.SAVE)==second,"other slot and Continue preserved")
 check(host.delete_slot(2),"last slot can be deleted")
 check(host.slots().all(func(slot):return not slot.exists),"legacy save cannot resurrect deleted slot")
 var prompts=load("res://ui/input_prompts.gd")
 for line in ["F to ride down.","Now F at the second tree.","Press F / X / Use", "Menu (F: open)"]:
  var adapted:String=prompts.adapt(line)
  check(not RegEx.create_from_string("\\bF\\b").search(adapted) and "Use" in adapted,"touch prompt: "+adapted)
 host._offline();await process_frame;host.menus.hide_title();host.SAVE="user://b24-photo.json"
 var p=host.me();p.set_physics_process(false)
 check(not host.delete_slot(1),"active gameplay cannot delete slots")
 var photo=root.get_node("Interact").explore.photo
 for i in 3:
  check(photo.enter(),"photo entry "+str(i));photo._set_hide_player(true)
  check(p.visible and not photo._photo_layers.is_empty(),"hide subject leaves player node alive/visible")
  for mesh in photo._photo_layers:
   check((mesh.layers & photo.cam.cull_mask)==0,"postcard camera excludes subject mesh")
  photo.exit(i%2==0);await process_frame
  check(p.visible and photo._photo_layers.is_empty() and p.cam.is_current(),"exit restores meshes and gameplay camera")
  Engine.time_scale=1
 check(photo.enter(),"photo can reopen after repeated exits")
 photo._set_hide_player(true);photo.queue_free();await process_frame
 check(p.visible and Engine.time_scale==1,"removing photo scene restores player and time")
 host.queue_free();await process_frame
 quit(1 if failures else 0)
