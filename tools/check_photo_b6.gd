extends SceneTree
func _initialize(): call_deferred("run")
func run():
 var main: Node = load("res://main.tscn").instantiate()
 root.add_child(main)
 var deadline := Time.get_ticks_msec()+180000
 while not main.world_ready and Time.get_ticks_msec()<deadline: await process_frame
 assert(main.world_ready)
 main.menus.hide_title()
 main._offline()
 await process_frame
 var p: Node3D = main.me()
 var ph: Node = root.get_node("Interact").explore.photo
 assert(ph.enter())
 ph._set_hide_player(true)
 assert(not p.visible)
 ph._set_hide_player(false)
 assert(p.visible)
 ph._set_hide_player(true)
 ph.exit()
 assert(p.visible)
 Engine.time_scale=1
 print("PHOTO_B6 PASS: toggle hides and restores player; leaving restores prior visibility")
 quit()
