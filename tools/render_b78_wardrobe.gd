extends SceneTree
func _initialize(): call_deferred("run")
func frames(n:=5):
 for i in n: await process_frame
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 var phone_only: bool="--phone-only" in OS.get_cmdline_user_args()
 var output_size:=Vector2i(390,844) if phone_only else Vector2i(1280,800)
 DisplayServer.window_set_size(output_size); root.size=output_size
 var destination:=ProjectSettings.globalize_path("res://../build/b78-review/wardrobe")
 DirAccess.make_dir_recursive_absolute(destination)
 var screen: Control=load("res://ui/wardrobe.gd").new(null,{},{"new_game":true})
 root.add_child(screen); await frames(20)
 for costume in (["duck"] if phone_only else ["duck","robot","wizard","hero","pirate","space"]):
  screen.set_value("costume","party_costume_"+costume)
  screen._t=0; screen.set_process(false)
  await frames(12); screen._fit_preview_camera(); await frames(5)
  await RenderingServer.frame_post_draw
  root.get_texture().get_image().save_png(destination.path_join("phone.png" if phone_only else costume+".png"))
 if not phone_only:
  print("B78_WARDROBE_RENDER ",destination); quit(0); return
 root.size=Vector2i(390,844); DisplayServer.window_set_size(root.size)
 screen._layout(); await frames(12); screen._fit_preview_camera(); await frames(5)
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(destination.path_join("phone.png"))
 screen.select_tab(false); await frames(8)
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(destination.path_join("face-phone.png"))
 print("B78_WARDROBE_RENDER ",destination)
 quit(0)
