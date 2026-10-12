extends SceneTree
# Actual-world Peace Center road comparison. Run with isolated user data and exclusive native renderer.
# --out=/tmp/peace-road --tag=before|after --no-build-cache
var host: Node
var world: Node
func _initialize(): call_deferred("run")
func frames(n: int):
 for i in n: await process_frame
func run():
 var out: String=ProjectSettings.globalize_path("res://../build/peace-road")
 var tag: String="shot"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
  if arg.begins_with("--tag="): tag=arg.trim_prefix("--tag=")
 if DisplayServer.get_name()=="headless": quit(1); return
 DirAccess.make_dir_recursive_absolute(out)
 load("res://world/env.gd").save_quality("Basic")
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 root.mode=Window.MODE_WINDOWED
 root.size=Vector2i(1280,800)
 host=load("res://main.tscn").instantiate()
 root.add_child(host)
 current_scene=host
 await frames(3)
 await host.begin_party()
 await frames(4)
 if is_instance_valid(host.party.panel): host.party._close_menu()
 host.env.load_state({"season":"summer","hour":14.0,"frozen":true})
 world=host.get_node("World")
 host.me().set_physics_process(false)
 host.me().visible=false
 host.set_process(false)
 for layer in root.find_children("*","CanvasLayer",true,false): layer.visible=false
 var camera:=Camera3D.new()
 camera.fov=62
 host.add_child(camera)
 var ground:=func(p: Vector2,up: float): return Vector3(p.x,world.surface_y(p,true)+up,p.y)
 var shots: Array=[
  ["broad_grazing",Vector2(-102,-299),Vector2(-12,-264),1.45],
  ["broad_reverse",Vector2(31,-248),Vector2(-67,-285),1.45],
  ["broad_oblique",Vector2(-7,-327),Vector2(-25,-271),16.0],
  ["main_broad",Vector2(86,-301),Vector2(64,-235),1.65],
 ]
 for shot in shots:
  var eye: Vector3=ground.call(shot[1],float(shot[3]))
  var aim: Vector3=ground.call(shot[2],0.05)
  camera.global_transform=Transform3D(Basis.IDENTITY,eye).looking_at(aim,Vector3.UP)
  camera.make_current()
  world.stream_focus=shot[2]
  host.me().global_position=eye
  world.stream([shot[2]])
  var deadline:=Time.get_ticks_msec()+45000
  await frames(40)
  while world.stream_pending()>0 and Time.get_ticks_msec()<deadline: await process_frame
  await frames(30)
  root.mode=Window.MODE_WINDOWED
  root.size=Vector2i(1280,800)
  await frames(15)
  await RenderingServer.frame_post_draw
  var image: Image=root.get_texture().get_image()
  if image.get_size()!=Vector2i(1280,800):
   print("PEACE_ROAD_RENDER FAIL framebuffer ",image.get_size())
   quit(1); return
  image.save_png(out.path_join("%s_%s.png" % [tag,shot[0]]))
  print("PEACE_ROAD_RENDER ",tag," ",shot[0]," eye=",eye," aim=",aim," pending=",world.stream_pending())
 print("PEACE_ROAD_RENDER COMPLETE")
 quit(0)
