extends SceneTree
# External native UI fixture, never a replacement game source. Only positions
# and held inventory are staged; actors, Input and event physics stay live.
var host: Node
var party: Node
var output:="/tmp/srs-b90-shared-hud"
var validation_only:=false
var pilot:=false
var checks:=0
var failures:=0
var report: Dictionary={"captures":[],"checks":[],"cases":[],"scope":"Scripted live native UI review, not human play, listening or FPS evidence. Starting positions and inventory are fixture staging; actual input uses the items."}
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);report.checks.append({"ok":ok,"label":label});print("SHARED90_NATIVE ","PASS " if ok else "FAIL ",label)
func frames(count:=3):
 for i in count:await process_frame
func release():
 if not is_instance_valid(host):return
 for actor in host.local_riders():
  for action in ["move_forward","move_back","move_left","move_right","jump","gear"]:Input.action_release(actor._act(action))
func _physics_process(dt: float) -> bool:
 if not pilot or not is_instance_valid(party) or party.state.get("kind","")!="greenville_race":return false
 var game: RefCounted=party._game_module()
 for actor: Node3D in host.local_riders():
  # Use only the road target. bot_controls also spends inventory, which would
  # invalidate this fixture's claim that the owned gear input used the item.
  var goal: Vector3=game.bot_goal(party._id(actor),actor);var delta:=goal-actor.global_position
  var error:=wrapf(atan2(-delta.x,-delta.z)-actor.rotation.y,-PI,PI)
  var controls: Dictionary={"move_forward":.72,"move_left":maxf(clampf(error*1.65,-1,1),0),"move_right":maxf(-clampf(error*1.65,-1,1),0)}
  for action in ["move_forward","move_back","move_left","move_right"]:
   Input.action_release(actor._act(action))
   if float(controls.get(action,0))>0:Input.action_press(actor._act(action),float(controls[action]))
 return false
func refresh():
 for actor in host.local_riders():actor.reset_physics_interpolation();actor._cam_fresh=true;actor._follow_cam(1.0/60)
 party._arena_camera.sync();party._arena_camera.frame()
 if party._arena_camera.enabled():party._arena_camera.camera.make_current()
func capture(label: String):
 var before: Vector3=host.me().global_position;var frame:=Engine.get_physics_frames()
 check(party.is_physics_processing() and party._riders().values().all(func(actor):return actor.is_physics_processing()),label+" keeps every actor and event running")
 await create_timer(.08).timeout;party._hud_text();await frames(2)
 if not validation_only:await RenderingServer.frame_post_draw
 check(Engine.get_physics_frames()>frame and before.distance_to(host.me().global_position)>.02,label+" has continuous real movement")
 if not validation_only:
  var path:=output.path_join(label+".png");check(root.get_texture().get_image().save_png(path)==OK,"save "+label);report.captures.append(path)
func seats_case(count: int):
 pilot=false;release();party.stop_round();host.coop.leave_all();await frames()
 for index in range(1,count):check(not host.coop.join(70+index,0).is_empty(),"join independent local seat "+str(index+1))
 await frames()
 var names: Array=["River","Clover","Moss","Fern","Reedy","Sunny"];var crew: Array=[]
 for actor in host.local_riders():crew.append({"type":"human","id":party._id(actor),"vehicle":["bike","bmx","scooter"][crew.size()%3],"name":names[crew.size()]})
 while crew.size()<6:crew.append({"type":"bot","difficulty":"normal","vehicle":"skates"})
 check(party.start_round("greenville_race","unity",{"format":"practice","arena_camera":"shared","participants":crew}),str(count)+" local seats start an actual Shared race")
 var game: RefCounted=party._game_module();var world: Node=host.get_node("World");var start: Vector3=game.at_distance(280)
 var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<12000:
  world.terrain.stream(Vector2(start.x,start.z));world.stream([Vector2(start.x,start.z)],2);await frames()
  if Time.get_ticks_msec()-began>1000 and world.ring_progress(Vector2(start.x,start.z),100,true)>.999:break
 party.state.phase="playing";party.state.elapsed=12;party._prepare()
 var local: Array=host.local_riders();var dashboard: Control=party._hud.get_node("RaceDashboard")
 for height in [800,720]:
  pilot=false;release();root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,height)
  if not validation_only:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(root.size)
  var index:=0
  for actor: Node3D in party._riders().values():
   var station:=280.0-index*4.5;var forward: Vector3=game.forward_at(station)
   actor.position=game.at_distance(station)+Vector3.UP*.05;actor.rotation.y=atan2(-forward.x,-forward.z);actor.speed=6;actor.velocity=forward*6
   var row: Dictionary=party.state.roster[party._id(actor)];game._sync_progress(row,station);row.last=[actor.position.x,actor.position.y,actor.position.z];row.race.motion_credit=8;row.race.corner_credit=1;row.ready=0;row.shield=0
   row.item=["tailwind","bubble","confetti",""][index%4];actor.reset_physics_interpolation();index+=1
  party.state.racing.shots=[];refresh();pilot=true
  await create_timer(.35).timeout;refresh()
  check(party.state.config.arena_camera=="shared" and party._arena_camera.enabled(),"Shared camera stays active for %d seats at 1280×%d"%[count,height])
  check(not is_instance_valid(host.coop._pill_layer) or not host.coop._pill_layer.visible,"legacy Shared co-op status pills stay hidden during Cup")
  var model: Dictionary=dashboard.shared_model()
  check(model.get("cards",[]).size()==count and model.get("map",{}).get("racers",[]).size()==6,"one map includes all six racers and only the %d local cards"%count)
  check(local.all(func(actor):return str(party.state.roster[party._id(actor)].item)==["tailwind","bubble","confetti",""][local.find(actor)%4]),"local steering preserves held inventory before gear input")
  await capture("shared-%d-seats-1280x%d"%[count,height])
  # Trailing local rider really fires at the next local rider; the target's
  # actual Bubble input creates the independently owned guard warning.
  var sender: Node3D=local[count-1];var target: Node3D=local[count-2]
  party.state.roster[party._id(sender)].item="confetti";party.state.roster[party._id(sender)].ready=0
  party.state.roster[party._id(target)].item="bubble";party.state.roster[party._id(target)].ready=0
  var used_before:=int(party.state.roster[party._id(sender)].race.items_used)+int(party.state.roster[party._id(target)].race.items_used)
  Input.action_press(sender._act("gear"));Input.action_press(target._act("gear"))
  await physics_frame;await physics_frame
  Input.action_release(sender._act("gear"));Input.action_release(target._act("gear"))
  var used_after:=int(party.state.roster[party._id(sender)].race.items_used)+int(party.state.roster[party._id(target)].race.items_used)
  check(used_after==used_before+2 and not game.incoming(party._id(target)).is_empty() and float(party.state.roster[party._id(target)].shield)>0,"real input consumes exactly two held items and creates its own guarded Popper warning")
  await capture("shared-%d-seats-1280x%d-guard-warning"%[count,height])
  model=dashboard.shared_model();var states: Array=[]
  for card: Dictionary in model.get("cards",[]):states.append({"id":card.id,"number":card.number,"place":card.place,"lap":card.lap,"item":card.item,"hops":card.hops,"notice":card.notice.text,"rect":str(card.rect)})
  report.cases.append({"seats":count,"size":str(root.size),"shared":party._arena_camera.enabled(),"cards":states})
 pilot=false;release()
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg=="--validate":validation_only=true
  elif arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if (DisplayServer.get_name()=="headless" and not validation_only) or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
 DirAccess.make_dir_recursive_absolute(output);report.rendered=not validation_only;report.script_sha256=FileAccess.get_sha256(get_script().resource_path)
 report.sources={}
 for path in ["res://party/racing_dashboard.gd","res://coop/coop.gd"]:report.sources[path]=FileAccess.get_sha256(path)
 load("res://world/env.gd").save_quality("High");load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4);host.begin_party()
 check(await host.launch_party("greenville_race","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"native direct Cup boot")
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.disable_3d=false;party=host.competitive_party()
 for count in [2,6]:await seats_case(count)
 pilot=false;release();party.stop_round();host.coop.leave_all();host.queue_free();host=null;party=null;await frames(12)
 report.failures=failures;report.check_count=checks;FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
 print("SHARED90_NATIVE_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
