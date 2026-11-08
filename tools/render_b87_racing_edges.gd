extends SceneTree
# Actual city + native renderer review. Synthetic local seats, process-local
# InputMap actions, muted audio and isolated userdata; no OS controller devices.
var hide_ui:=false
func quiet_ui():
 if hide_ui:
  for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):layer.hide()
var host: Node
var party: Node
var shots:=""
var failures:=0
var report: Dictionary={"checks":[],"captures":[],"synthetic_seats":true}
func _initialize():
 var overlay:=OS.get_environment("SRS_JANK_OVERLAY")
 if overlay!="" and not ProjectSettings.load_resource_pack(overlay,true):quit(1);return
 call_deferred("run")
func check(ok: bool,label: String):
 print("RACING87_NATIVE ","PASS " if ok else "FAIL ",label)
 report.checks.append({"ok":ok,"label":label});failures+=int(not ok)
func frames(count:=4):
 for i in count:await process_frame
func capture(label: String):
 party._hud_text();await frames(8);await RenderingServer.frame_post_draw
 var path:=shots.path_join(label+".png")
 check(root.get_texture().get_image().save_png(path)==OK,"native capture "+label)
 report.captures.append(path)
func preview(kind: String):
 var coop_active: bool=host.coop.is_processing();host.coop.set_process(false)
 var disabled: bool=root.disable_3d;root.disable_3d=false
 var hidden: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):hidden.append({"ref":weakref(layer),"visible":layer.visible});layer.hide()
 var camera:=Camera3D.new();camera.fov=62;host.add_child(camera)
 var module: RefCounted=party._game_module()
 if kind=="greenville_race":
  var center: Vector3=module.at_distance(28);var forward: Vector3=module.forward_at(28)
  camera.global_position=center-forward*13+forward.cross(Vector3.UP)*7+Vector3.UP*6
  camera.look_at(center+forward*7+Vector3.UP)
 else:
  var center:=Vector3(module.center().x,module.floor_y,module.center().y)
  camera.global_position=center+Vector3(48,68,72);camera.look_at(center+Vector3.UP*7)
 camera.make_current();await frames(6);await RenderingServer.frame_post_draw
 var picture:=root.get_texture().get_image();picture.resize(640,400,Image.INTERPOLATE_LANCZOS)
 check(picture.save_png(shots.path_join("preview-"+kind+".png"))==OK,"current scene preview "+kind)
 camera.free()
 for entry: Dictionary in hidden:
  var layer: Node=entry.ref.get_ref()
  if is_instance_valid(layer):layer.visible=entry.visible
 root.disable_3d=disabled;host.coop.set_process(coop_active);party._arena_camera.sync();await frames(3)
func freeze():
 host.set_physics_process(false);party.set_physics_process(false)
 if host.coop:host.coop.set_physics_process(false)
 if party._arena_camera:party._arena_camera.set_physics_process(false)
 if party._bots:party._bots.set_physics_process(false)
 for rider in party._riders().values():rider.set_physics_process(false)
func active():
 party.set_physics_process(true)
 if party._arena_camera:party._arena_camera.set_physics_process(true)
 if party._bots:party._bots.set_physics_process(true)
 for rider in party._riders().values():rider.set_physics_process(true)
func humans(count: int):
 party.stop_round();host.coop.leave_all();await frames(3)
 while host.local_riders().size()<count:
  var joined: Dictionary=host.coop.join(70+host.local_riders().size(),0)
  check(not joined.is_empty(),"join local view "+str(host.local_riders().size()))
  if joined.is_empty():return false
  await frames(3)
 return true
func stage(course: String,count:=2):
 if not await humans(count):return false
 var cards: Array=[]
 for rider in host.local_riders():cards.append({"type":"human","id":party._id(rider)})
 while cards.size()<6:cards.append({"type":"bot","difficulty":"normal"})
 for i in cards.size():cards[i].vehicle=["bmx","ebike","cart","skates","scooter","bike"][i%6]
 check(party.start_round("greenville_race",course,{"format":"practice","participants":cards,"arena_camera":"split"}),"actual city start "+course)
 freeze()
 var world:=host.get_node("World");var at: Vector3=host.me().position;var start:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-start<20000:
  world.terrain.stream(Vector2(at.x,at.z));world.stream([Vector2(at.x,at.z)],2);await frames(3)
  if Time.get_ticks_msec()-start>2000 and world.ring_progress(Vector2(at.x,at.z),100,true)>.999:break
 party._prepare();await frames(5)
 var module: RefCounted=party._game_module()
 check(is_instance_valid(module._venue.track) and is_instance_valid(module._venue.lease),course+" physical track and scenery lease exist")
 for rider in party._riders().values():
  check(rider.collision_mask==16384,course+" rider isolated from original road obstacles "+str(rider.name))
  rider._cam_fresh=true;rider._follow_cam(1.0/60)
  if is_instance_valid(rider.cam):rider.cam.reset_physics_interpolation()
 party._arena_camera.sync();await frames(8)
 return true
func run():
 shots=OS.get_environment("SRS_RACING_SHOTS")
 DirAccess.make_dir_recursive_absolute(shots)
 RenderingServer.frame_pre_draw.connect(quiet_ui)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("Ultra")
 load("res://player/feel_prefs.gd").set_first_person(false)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames();host.begin_party()
 check(await host.launch_party("greenville_race","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"actual Unity road commits")
 party=host.competitive_party();freeze();party.state.phase="playing"
 if host.menus.title_ui:host.menus.hide_title()
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);root.disable_3d=false
 var module: RefCounted=party._game_module();var world:=host.get_node("World")
 host.set_process(false)
 for node in world.find_children("*","Node",true,false):node.set_process(false);node.set_physics_process(false)
 world.set_process(false);world.set_physics_process(false)
 while module._venue.lease.busy():module._venue.lease.flush(2500);await process_frame
 module._venue.lease.set_process(false)
 host.coop.set_process(false);hide_ui=true
 var camera:=Camera3D.new();camera.fov=62;host.add_child(camera)
 var center: Vector3=module.at_distance(28);var forward: Vector3=module.forward_at(28)
 camera.position=center-forward*13+forward.cross(Vector3.UP)*7+Vector3.UP*6;camera.look_at(center+forward*7+Vector3.UP);camera.make_current()
 await edge_capture("baseline")
 var geometries: Array=[]
 for node: GeometryInstance3D in world.find_children("*","GeometryInstance3D",true,false):
  if node.visible:geometries.append(node);node.hide()
 await edge_capture("no-world-geometry")
 for node in geometries:
  if is_instance_valid(node):node.show()
 world.terrain.t3d.hide()
 await edge_capture("no-terrain")
 world.terrain.t3d.show()
 var hits: Array=[]
 for pixel: Vector2 in [Vector2(835,590),Vector2(840,635),Vector2(850,680),Vector2(855,725),Vector2(870,770)]:
  hits.append({"pixel":pixel,"geometry":mesh_hit(camera,pixel,world)})
 report.visual_hits=hits
 var restored: Array=[]
 for node: MeshInstance3D in world.find_children("shoulder_*","MeshInstance3D",true,false):
  var saved: Dictionary=node.get_meta("party_race_visual_lease",{})
  if saved.get("original") is Mesh:
   node.mesh=saved.original;restored.append(str(node.get_path()))
 report.restored_shoulders=restored
 await edge_capture("original-shoulder")
 var candidate_path:=OS.get_environment("SRS_EDGE_CANDIDATE")
 if candidate_path!="":
  var new_track: Node3D=load(candidate_path).new();host.add_child(new_track);new_track.setup(module._venue.track.data)
  var finish: Node=new_track.get_node_or_null("FinishedRaceShoulders")
  if finish:
   new_track.remove_child(finish);module._venue.track.add_child(finish)
  new_track.free();await edge_capture("finished-shoulder")
 host.queue_free();await frames(4)
 FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("JANK87_EDGE_RESULT ",JSON.stringify(hits));quit()

func edge_capture(label: String):
 await frames(5);await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(shots.path_join(label+".png"))

func mesh_hit(camera: Camera3D,pixel: Vector2,world: Node3D)->Array:
 var origin:=camera.project_ray_origin(pixel);var direction:=camera.project_ray_normal(pixel)
 var found: Array=[]
 for node: MeshInstance3D in world.find_children("*","MeshInstance3D",true,false):
  if not node.is_visible_in_tree() or node.mesh==null:continue
  var inverse:=node.global_transform.affine_inverse();var from:=inverse*origin;var ray: Vector3=inverse.basis*direction
  if node.mesh.get_aabb().intersects_ray(from,ray)==null:continue
  var faces: PackedVector3Array=node.mesh.get_faces();var closest:=INF
  for i in range(0,faces.size(),3):
   var hit: Variant=Geometry3D.ray_intersects_triangle(from,ray,faces[i],faces[i+1],faces[i+2])
   if hit!=null:closest=minf(closest,origin.distance_to(node.global_transform*hit))
  if closest<150:found.append({"path":str(node.get_path()),"distance":closest,"leased":node.has_meta("party_race_visual_lease")})
 found.sort_custom(func(a,b):return float(a.distance)<float(b.distance))
 return found.slice(0,4)
