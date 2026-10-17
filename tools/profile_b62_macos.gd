extends SceneTree
# Run with tools/mac_isolated_run.sh and a real renderer, never a player's slot.
var host: Node
var shots := "/tmp/srs-b62-native"
func _initialize(): call_deferred("run")
func frames(count := 4):
 for i in count: await process_frame
func capture(label: String):
 await frames(6)
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(shots.path_join(label+".png"))
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("Low")
 host=load("res://main.tscn").instantiate()
 root.add_child(host); current_scene=host
 var deadline:=Time.get_ticks_msec()+180000
 while (host.menus==null or host.menus.title_ui==null) and Time.get_ticks_msec()<deadline: await process_frame
 print("B62_MAC_TITLE_MS ",Time.get_ticks_msec())
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 await capture("title")
 await host.begin(false)
 while not host.world_ready and Time.get_ticks_msec()<deadline: await process_frame
 print("B62_MAC_WORLD_MS ",Time.get_ticks_msec()," ready=",host.world_ready," adapter=",RenderingServer.get_video_adapter_name())
 if not host.world_ready: quit(1); return
 host.env.set_hour(14.5); host.env.frozen=true
 await capture("gameplay")
 var console: Node=host.get_node("DeveloperConsole")
 console.toggle()
 console.output.add_text(console.execute("missions")+"\n")
 await capture("console")
 console.close()
 host.me().set_physics_process(false)
 var center: Vector3=host.ground(Vector2(64.9,-236.3))
 host.teleport(center)
 while host.travel_pending: await process_frame
 var camera:=Camera3D.new(); host.add_child(camera)
 camera.global_position=center+Vector3(30,38,-40)
 camera.look_at(center); camera.make_current()
 await frames(120)
 await capture("main-broad")
 console.execute("mission 4")
 while host.travel_pending: await process_frame
 host.lifestyle.close_panel()
 var mary: Vector3=host.content.story_meeting("mary_mcgowan")
 host.me().hide()
 camera.global_position=mary+Vector3(2.4,1.7,0)
 camera.look_at(mary+Vector3.UP)
 await frames(30)
 await capture("mary-under-main")
 host.me().show()
 host.lifestyle.start_bike_valet("Artisphere")
 await capture("valet-mission")
 host.lifestyle.panel.cancel()
 print("B62_MAC_DONE framebuffer=",root.get_texture().get_size()," streaming_bytes=",TextureStreaming.get_memory_budget_bytes_used())
 quit(0)
