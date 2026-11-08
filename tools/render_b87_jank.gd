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
 if shots=="":shots=ProjectSettings.globalize_path("res://../build/b87-qa/jank/native")
 DirAccess.make_dir_recursive_absolute(shots)
 RenderingServer.frame_pre_draw.connect(quiet_ui)
 if DisplayServer.get_name()=="headless":quit(1);return
 var quality:=OS.get_environment("SRS_JANK_QUALITY")
 if quality=="":quality="Ultra"
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality(quality)
 load("res://player/feel_prefs.gd").set_first_person(false)
 load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await frames();host.begin_party()
 var first_kind:="soccer" if OS.get_environment("SRS_JANK_HOUSING_ONLY")=="1" else "greenville_race"
 check(await host.launch_party(first_kind,"unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"actual Party launch commits under native renderer")
 await frames()
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
 root.disable_3d=false;host.get_node("World").visible=true;party=host.competitive_party()
 if OS.get_environment("SRS_JANK_HOUSING_ONLY")!="1":
  if await stage("downtown",2):
   party.state.phase="playing";party._prepare();active();Input.action_press("move_forward")
   for i in 150:await physics_frame
   Input.action_release("move_forward");freeze()
   var module: RefCounted=party._game_module()
   var ids: Array=party.state.roster.keys()
   for i in ids.size():
    var rider: Node3D=party._riders()[ids[i]]
    var at: Vector3=module.at_distance(55+i*4);rider.position=at+Vector3.UP*.05
    rider.rotation.y=atan2(-module.forward_at(55+i*4).x,-module.forward_at(55+i*4).z)
    rider.velocity=Vector3.ZERO;rider.reset_physics_interpolation();rider._cam_fresh=true
    for n in 10:rider._follow_cam(1.0/60)
    if is_instance_valid(rider.cam):rider.cam.reset_physics_interpolation()
    party.state.roster[ids[i]].shield=0;party.state.roster[ids[i]].item="confetti"
   module._venue.sync_visuals();party._arena_camera.sync();await frames(10)
   var markers: Array=party.find_children("Participant_*","Label3D",true,false)
   check(markers.size()==6 and markers.all(func(marker):return marker.text.is_valid_int() and not marker.fixed_size),"actual native pack uses compact distance-scaled race identities")
   await capture("downtown-pack-item")
   check(host.me().position.is_finite() and int(party.state.roster["1"].race.recoveries)==0,"actual acceleration and physical floor produce no rescue")
   var track: Node=module._venue.track
   check(track.get_node("RaceAsphalt").material_override.albedo_texture.get_image().has_mipmaps(),"actual native asphalt retains mipmaps")
  if await stage("unity",6):
   party.state.phase="playing";party._prepare();freeze()
   var module: RefCounted=party._game_module();var ids: Array=party.state.roster.keys()
   for i in ids.size():
    var rider: Node3D=party._riders()[ids[i]];rider.position=module.at_distance(35+i*6)+Vector3.UP*.05
    rider.rotation.y=atan2(-module.forward_at(35+i*6).x,-module.forward_at(35+i*6).z);rider.reset_physics_interpolation();rider._cam_fresh=true
    for n in 10:rider._follow_cam(1.0/60)
    if is_instance_valid(rider.cam):rider.cam.reset_physics_interpolation();party.state.roster[ids[i]].shield=0;party.state.roster[ids[i]].item="confetti"
   module._venue.sync_visuals();party._arena_camera.sync();await frames(8);await capture("six-race-identities")
   await preview("greenville_race")
  if await humans(2):
   var crew: Array=[]
   for rider in host.local_riders():crew.append({"type":"human","id":party._id(rider)})
   while crew.size()<6:crew.append({"type":"bot","difficulty":"normal"})
   check(party.start_round("platform_climb","unity",{"format":"practice","arena_camera":"shared","participants":crew}),"Bounce shared stage replaces the race")
   freeze();party.state.phase="playing";party._prepare();active()
   for i in 240:await physics_frame
   freeze();party._arena_camera.sync();await capture("bounce-after-physical-play")
   await preview("platform_climb")
   var actors: Array=host.local_riders();var module: RefCounted=party._game_module();var center:=Vector3(module.center().x,module.floor_y+2,module.center().y)
   actors[0].position=center;actors[1].position=center+Vector3(3,0,0)
   party._arena_camera._retry_at=0;party._arena_camera.sync();await frames(3)
   check(party._arena_camera.enabled(),"nearby humans return to a shared camera")
   actors[0].position=center+Vector3(-53,0,0);actors[1].position=center+Vector3(53,0,0)
   party._arena_camera.sync();party._arena_camera.frame();await frames(3)
   check(not party._arena_camera.enabled(),"wide separation switches to readable split cameras")
   actors[0].position=center;actors[1].position=center+Vector3(3,0,0)
   party._arena_camera._retry_at=0;party._arena_camera.sync();await frames(3)
   check(party._arena_camera.enabled(),"reuniting restores shared framing without stale cameras")
   await capture("bounce-reunited-shared")
 party.stop_round();host.coop.leave_all();freeze();await frames(4)
 var world:=host.get_node("World")
 check(is_instance_valid(world.terrain.t3d),"actual Terrain3D native extension is active")
 check(world.find_children("*","GeometryInstance3D",true,false).all(func(node):return not node.has_meta("party_race_visual_lease")),"leaving Party restores every leased city visual immediately")
 host.coop.set_process(false)
 var rider: Node3D=host.me();rider.position=Vector3(-318,20,906);rider.set_physics_process(false)
 var at:=Vector2(-318,908);var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<22000:
  world.terrain.stream(at);world.stream([at],2);await frames(4)
  if Time.get_ticks_msec()-began>4000 and world.ring_progress(at,180,true)>.999 and world._glb_req.is_empty():break
 rider.position.y=world.ground_y(Vector2(rider.position.x,rider.position.z))+.1
 for i in 12:
  rider.velocity=Vector3.DOWN*2;rider._move_with_curb_step(1.0/60,rider.is_on_floor());await physics_frame
 check(rider.is_on_floor(),"actual walking capsule settles on the streamed McHan sidewalk")
 var homes: Array=[]
 for id: String in world.kits:
  if not id.begins_with("house_"):continue
  for xf: Transform3D in world.kits[id]:
   if Vector2(xf.origin.x,xf.origin.z).distance_to(at)<100:homes.append({"id":id,"at":xf.origin})
 report.homes=homes;report.quality=quality;report.house_stats=world.house_counts
 var mchan4: Array=homes.filter(func(home):return Vector2(home.at.x,home.at.z).distance_to(Vector2(-318.5,920.5))<7)
 check(mchan4.size()>0 and mchan4.all(func(home):return home.id.begins_with("house_craftsman_bungalow_")),"4 McHan uses the authored two-story Craftsman kit")
 var visible_houses: Array=[]
 for node: MultiMeshInstance3D in world.find_children("*","MultiMeshInstance3D",true,false):
  if "house_craftsman_bungalow" in str(node.name) and node.is_visible_in_tree() and node.multimesh!=null and node.multimesh.instance_count>0:visible_houses.append({"name":str(node.name),"instances":node.multimesh.instance_count,"mesh_surfaces":node.multimesh.mesh.get_surface_count()})
 report.visible_houses=visible_houses
 check(not visible_houses.is_empty(),"native streaming creates visible detailed Craftsman meshes")
 var litter_prompt:=false
 for label: Label in root.find_children("*","Label",true,false):
  if label.is_visible_in_tree() and "pick up litter" in label.text.to_lower():litter_prompt=true
 report.litter_prompt=litter_prompt
 if ProjectSettings.get_setting("application/config/version","")!="2.53.0":check(not litter_prompt,"McHan has no retired litter pickup prompt")
 hide_ui=true
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):layer.hide()
 host.set_process(false);party.set_process(false)
 var camera:=Camera3D.new();camera.fov=62;host.add_child(camera)
 var floor_y: float=world.ground_y(at)
 camera.position=Vector3(-312,floor_y+4,897);camera.look_at(Vector3(-318,floor_y+4,922));camera.make_current();await frames(16)
 await RenderingServer.frame_post_draw;var path:=shots.path_join("mchan-four-"+quality.to_lower()+".png");root.get_texture().get_image().save_png(path);report.captures.append(path)
 camera.position=Vector3(-270,floor_y+13,876);camera.look_at(Vector3(-310,floor_y+4,914));await frames(12)
 await RenderingServer.frame_post_draw;path=shots.path_join("mchan-street-"+quality.to_lower()+".png");root.get_texture().get_image().save_png(path);report.captures.append(path)
 host.queue_free();await frames(4);report.failures=failures
 FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("JANK87_NATIVE_RESULT failures=",failures);quit(failures)
