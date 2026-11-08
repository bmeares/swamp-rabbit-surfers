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
 shots=OS.get_environment("SRS_RACING_SHOTS");DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("Ultra")
 load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames();host.begin_party()
 check(await host.launch_party("platform_climb","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"actual Bounce launch")
 party=host.competitive_party()
 if host.menus.title_ui:host.menus.hide_title()
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);root.disable_3d=false
 await humans(2)
 var crew: Array=[]
 for rider in host.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"two local players start shared Bounce")
 freeze();party.state.phase="playing";party._prepare();party._clock=20;party.state.elapsed=10
 var game: RefCounted=party._game_module();var actors: Array=host.local_riders()
 actors[0].position=game.pads[0].at+Vector3(0,5,0);actors[1].position=actors[0].position+Vector3(0,0,-5)
 for actor in actors:actor.reset_physics_interpolation();party.state.roster[party._id(actor)].shield=0
 var first: String=party._id(actors[0]);var second: String=party._id(actors[1])
 party.projectiles=[{"owner":first,"at":actors[0].position+Vector3.UP,"vel":Vector3.FORWARD*27,"life":2.0,"weapon":"foam","airborne":true}]
 party._projectile_tick(.25,party._riders())
 var target: Vector3=game._target_at(0)
 party.projectiles=[{"owner":second,"at":target-Vector3.RIGHT*3,"vel":Vector3.RIGHT*27,"life":2.0,"weapon":"foam","airborne":false}]
 game._targets_tick(.2);party.state.event_metrics=party._event_metrics();party._arena_camera.sync();party._arena_camera.frame()
 check(party.state.roster[first].points==2 and party.state.roster[second].points==1,"actual tag and balloon collisions award2 and1")
 await capture("air-tag-and-ground-balloon")
 var markers: Array=party.find_children("Participant_*","Label3D",true,false)
 check(markers.any(func(marker):return "+2 AIR TAG" in marker.text) and markers.any(func(marker):return "+1 BALLOON" in marker.text),"native compact player tags show both distinct bonus notices")
 check("+2 AIR TAG" in game.status(first) and "+1 BALLOON" in game.status(second),"native own status uses the same authoritative notices")
 party.state.elapsed+=1.31;await capture("feedback-expired")
 check(markers.all(func(marker):return "\n" not in marker.text),"expiry restores ordinary native names")
 party.stop_round();host.queue_free();await frames(4);report.failures=failures
 FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("BOUNCE87_NATIVE_RESULT checks=",report.checks.size()," failures=",failures);quit(failures)
