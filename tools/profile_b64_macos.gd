extends SceneTree
# Run on the GPU box through mac_isolated_run.sh, holding /tmp/srs-mac.lock.
var host: Node
var shots := "/tmp/srs-b64-native"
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
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames()
 await host.begin(false)
 var deadline:=Time.get_ticks_msec()+180000
 while not host.world_ready and Time.get_ticks_msec()<deadline: await process_frame
 if not host.world_ready: quit(1); return
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 host.env.set_hour(14.5); host.env.frozen=true
 var console: Node=host.get_node("GameTools")
 console.open()
 await frames(45)
 await capture("game-tools")
 console.jump_mission("q_mary_parade")
 while host.travel_pending: await process_frame
 assert(not host.save.quests.has("q_mary_parade") and host.lifestyle.panel==null)
 await frames(30); await capture("mary-approach")
 var mary: Vector3=host.content.story_meeting("mary_mcgowan")
 var camera:=Camera3D.new(); host.add_child(camera)
 host.me().hide()
 camera.global_position=mary+Vector3(2.4,1.7,0)
 camera.look_at(mary+Vector3.UP); camera.make_current()
 await capture("mary-day")
 host.env.set_hour(0.0); await frames(30); await capture("mary-night")
 host.env.set_hour(14.5); host.me().show()
 # Look down at the east landing and both concrete branches.
 camera.global_position=Vector3(72,55,99)
 camera.look_at(Vector3(59,0.7,73)); camera.projection=Camera3D.PROJECTION_ORTHOGONAL; camera.size=42
 await frames(25); await capture("liberty-east-fork")
 camera.projection=Camera3D.PROJECTION_PERSPECTIVE
 host.content.start_quest("q_mary_parade")
 await frames(20)
 var valet: Control=host.lifestyle.panel
 assert(valet!=null and valet.name=="BikeValet" and host.lifestyle.backing.playing)
 await capture("valet-ready")
 print("B64_VALET_PIXELS ",valet.board.viewport.size," layout=",valet.board.size," scale=",valet.board.viewport.scaling_3d_scale)
 valet.begin_shift()
 # First real bike: walk each legal route, park, retrieve, and return.
 for i in 4:
  valet.go_to_task()
  while not valet.route.is_empty(): await process_frame
  await frames(4)
  await capture("valet-task-%d" % i)
 assert(valet.served==1 and not valet.tutorial)
 var frame_times: Array[float]=[]
 for i in 120:
  var start:=Time.get_ticks_usec(); await process_frame
  frame_times.append(float(Time.get_ticks_usec()-start)/1000.0)
 var total:=0.0
 for dt in frame_times: total+=dt
 print("B64_NATIVE_PASS served=",valet.served," music=",host.lifestyle.backing.playing," board=",valet.board.size," pixels=",valet.board.viewport.size," fps=",120000.0/total)
 for output in [Vector2i(1920,1080),Vector2i(2560,1440)]:
  root.size=output; DisplayServer.window_set_size(output)
  await frames(12)
  print("B64_RESIZE requested=",output," actual=",root.size," board=",valet.board.size," target=",valet.board.viewport.size," stretch=",valet.board.get_viewport().get_stretch_transform().get_scale()," canvas=",valet.board.get_global_transform_with_canvas().get_scale())
  assert(valet.board.viewport.size.x>=output.x and valet.board.viewport.size.x<=4096)
  await capture("valet-%dx%d" % [output.x,output.y])
 valet.cancel()
 assert(host.lifestyle.concert_return.is_empty() and not host.lifestyle.backing.playing and host.me().is_physics_processing())
 quit(0)
