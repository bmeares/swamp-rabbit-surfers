extends SceneTree
func _initialize():call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("Low")
 var main: Node=load("res://main.tscn").instantiate();root.add_child(main)
 var deadline:=Time.get_ticks_msec()+120000
 while main.menus==null or main.menus.title_ui==null:await process_frame
 assert(root.disable_3d)
 assert(main.menus.title_ui.get_node("TitleBackground").texture!=null)
 # Begin before loading finishes: the scene must become playable only after its local collision is ready.
 main.begin(true)
 while main.begin_pending and Time.get_ticks_msec()<deadline:await process_frame
 assert(main.world_ready and not main.begin_pending and main.me()!=null and not root.disable_3d)
 var map: Control=main.map
 map._set_pending(Vector2(999999,999999),"")
 assert(map.pending==Vector2.INF and not map.pin_card.visible)
 map._set_pending(Vector2(0,95),"Falls Park")
 assert(map.pending!=Vector2.INF and map.pin_card.visible)
 var photo:Node=root.get_node("Interact").explore.photo
 assert(photo.enter());photo._set_hide_player(true);assert(not main.me().visible);photo.exit();assert(main.me().visible)
 print("B7_UI PASS: prerender present, early-start collision gate, outside map pin rejected, valid pin accepted, photo visibility restored")
 quit()
