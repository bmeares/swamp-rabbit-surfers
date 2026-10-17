extends SceneTree
# Run under a 1280x800 Xvfb display with X11, Compatibility and Dummy audio.
func _initialize(): call_deferred("run")
func run():
 if DisplayServer.get_name()=="headless" or OS.get_name()!="Linux": quit(77); return
 load("res://world/env.gd").save_quality("Basic")
 load("res://world/env.gd").save_render_resolution("1080p")
 var main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main
 for i in 8: await process_frame
 var settings: VBoxContainer=main.menus._settings(false)
 main.menus.add_child(settings)
 var choice: OptionButton=settings.find_child("RenderResolution",true,false)
 assert(choice.get_item_metadata(0)=="Native")
 var actual: String=choice.get_item_text(choice.selected)
 assert(actual=="1728 × 1080",actual)
 print("B64_DISPLAY_PASS window=",root.size," native=",choice.get_item_text(0)," selected=",actual," cap=",Engine.max_fps)
 quit(0)
