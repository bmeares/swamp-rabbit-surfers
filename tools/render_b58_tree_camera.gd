extends SceneTree
const GUARD=preload("res://camera/canopy.gd")
func _initialize(): call_deferred("run")
func frames(count: int):
 for i in count: await process_frame
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 var host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(2)
 host._offline()
 await frames(3)
 if host.menus.title_ui: host.menus.hide_title()
 var rider=host.me(); var world=host.get_node("World")
 rider.set_physics_process(false); host.set_physics_process(false)
 host.env.set_hour(14.5); host.env.frozen=true; host.env.set_render_resolution("Auto")
 var spot:=Vector2(-924.0999755859375,-451.6000061035156)
 rider.mode="walk"; rider.global_position=host.ground(spot-Vector2(.5,3))
 rider.rotation.y=0; rider.cam_pitch=deg_to_rad(12); rider.cam_yaw=0; rider._cam_fresh=true
 root.disable_3d=false; world.visible=true
 var started:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-started<45000:
  rider._follow_cam(1.0/60)
  await frames(2)
  if world.ring_progress(spot,100,true)>=.999 and Time.get_ticks_msec()-started>5000: break
 var index:=-1; var distance:=INF
 for i in world.trees_near(spot,3):
  if world.tree_species[i]!="willow_oak_mature": continue
  var d: float=world.tree_spots[i].distance_squared_to(spot)
  if d<distance: distance=d; index=i
 if index<0: push_error("Recorded mature oak not loaded"); quit(1); return
 var planted: Array=GUARD.planted(world,index)
 spot=world.tree_spots[index]
 rider.global_position=Vector3(spot.x-.5,float(planted[0]),spot.y-3)
 rider._cam_fresh=true
 for i in 60: rider._follow_cam(1.0/60)
 rider.cam.make_current()
 for layer in root.find_children("*","CanvasLayer",true,false): layer.visible=false
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
 DisplayServer.window_set_size(Vector2i(1280,800))
 await frames(5)
 await RenderingServer.frame_post_draw
 var path:="/tmp/srs-b58-tree-camera.png"
 root.get_texture().get_image().save_png(path)
 var length: float=rider.cam_xf.origin.distance_to(rider.cam_pivot)
 print("TREE_CAMERA_NATIVE ",JSON.stringify({"path":path,"tree":str(spot),"species":world.tree_species[index],"foot":planted[0],"scale":planted[1],"arm":length,"window":str(root.size),"framebuffer":str(root.get_texture().get_size()),"near_ready":world.ring_progress(spot,100,true)>=.999}))
 var valid: bool=length<3.0 and root.get_texture().get_size()==Vector2(1280,800)
 host.queue_free(); await frames(2); quit(0 if valid else 1)
