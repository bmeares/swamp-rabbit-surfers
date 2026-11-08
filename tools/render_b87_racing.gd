extends SceneTree
# Actual city + native renderer review. Synthetic local seats, process-local
# InputMap actions, muted audio and isolated userdata; no OS controller devices.
var host: Node
var party: Node
var shots:=""
var failures:=0
var report: Dictionary={"checks":[],"captures":[],"synthetic_seats":true}
func _initialize():call_deferred("run")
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
 if shots=="":shots=ProjectSettings.globalize_path("res://../build/b87-qa/native")
 DirAccess.make_dir_recursive_absolute(shots)
 if DisplayServer.get_name()=="headless":quit(1);return
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 load("res://player/feel_prefs.gd").set_first_person(false)
 load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames()
 host.begin_party()
 check(await host.launch_party("greenville_race","unity",{"format":"racing","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"actual fast Party launch commits prepared road")
 await frames()
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
 root.disable_3d=false;host.get_node("World").visible=true
 party=host.competitive_party()
 for course: String in ["unity","downtown","falls"]:
  if not await stage(course):continue
  party.state.countdown=3;await capture(course+"-countdown")
  party.state.phase="playing";party._prepare();active()
  Input.action_press("move_forward")
  for i in 120:await physics_frame
  Input.action_release("move_forward")
  Input.action_press("jump");await physics_frame;Input.action_release("jump")
  for i in 12:await physics_frame
  freeze()
  check(host.me().speed>3,course+" actual P1 controller accelerates on new surface")
  check(float(party.state.roster["1"].race.recoveries)==0,course+" initial motion and hop never auto teleport")
  var row: Dictionary=party.state.roster["1"]
  row.item="confetti";party.state.roster[party._id(host.local_riders()[1])].item="tailwind"
  party._hud_text();await capture(course+"-racing-two-views")
  var module: RefCounted=party._game_module()
  module.action("1","use");active()
  for i in 12:await physics_frame
  freeze();await capture(course+"-trail-popper")
 if await stage("unity",6):
  party.state.phase="playing";party.state.elapsed=20;party._prepare()
  var module: RefCounted=party._game_module()
  var ids: Array=party.state.roster.keys()
  for i in ids.size():
   var row: Dictionary=party.state.roster[ids[i]];var rider: Node3D=party._riders()[ids[i]]
   row.item=["tailwind","bubble","confetti"][i%3]
   rider.global_position=module.at_distance((ids.size()-1-i)*8)+Vector3.UP*.4
   module._sync_progress(row,float((ids.size()-1-i)*8))
   rider._cam_fresh=true;rider._follow_cam(1.0/60)
   if is_instance_valid(rider.cam):rider.cam.reset_physics_interpolation()
  module._update_places();module._venue.sync_visuals()
  party._arena_camera.sync();await frames(10);await capture("six-local-dashboards")
  await preview("greenville_race")
  var dashboard: Control=party._hud.get_node("RaceDashboard")
  check(dashboard.views().size()==6,"six independent maps/item slots")
  for i in ids.size():
   var row: Dictionary=party.state.roster[ids[i]]
   row.finish=105.5+i*3.2;row.race.progress=module.length*2;row.race.best_lap=50.5+i;row.race.items_used=3+i;row.race.boosts=4+i
  party.state.config.format="racing";party.state.config.circuit_rounds=3;party.state.stage_number=3
  var first: Dictionary={};var second: Dictionary={}
  for i in ids.size():first[ids[i]]=[7,9,12,5,3,1][i];second[ids[i]]=[7,9,12,5,3,1][i];party.scores[ids[i]]=int(first[ids[i]])+int(second[ids[i]])
  party.state.race_series={"events":[{"points":first},{"points":second}],"totals":party.scores.duplicate(),"names":{}}
  party._finish();await frames(60);await capture("cup-final-standings")
  check(is_instance_valid(party._results_scroll) and party._results_scroll.visible,"race recap retains controller focusable actions")
 if await humans(2):
  var crew: Array=[]
  for rider in host.local_riders():crew.append({"type":"human","id":party._id(rider)})
  while crew.size()<6:crew.append({"type":"bot","difficulty":"normal"})
  check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"enlarged Unity Bounce starts")
  freeze();party.state.phase="playing";party._prepare();active()
  for i in 180:await physics_frame
  party.rider_action(host.me(),"use")
  freeze();await capture("unity-bounce-blasters");await preview("platform_climb")
  check(party._game_module().pads.size()==13 and party.toybox()._bodies.is_empty(),"thirteen real trampolines and no loose bouncing props")
 party.stop_round();host.coop.leave_all();host.queue_free();await frames(4)
 report.failures=failures;FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("RACING87_NATIVE_RESULT failures=",failures);quit(failures)
