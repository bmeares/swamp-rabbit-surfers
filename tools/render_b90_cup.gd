extends SceneTree
# External native review driver. Only starting positions are staged; thereafter
# owned Input actions, normal CPU decisions, contacts and live rigs keep running.
var host: Node
var party: Node
var output:="/tmp/srs-b90-cup"
var validation_only:=false
var pilot:=false
var checks:=0
var failures:=0
var report: Dictionary={"captures":[],"checks":[],"motion":[],"courses":[],"scope":"Scripted owned input and live CPU physics; geometry/presentation evidence, not human play, audio listening or FPS evidence."}
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);report.checks.append({"ok":ok,"label":label});print("CUP90_NATIVE ","PASS " if ok else "FAIL ",label)
func frames(count:=3):
 for i in count:await process_frame
func seconds(duration: float):await create_timer(duration).timeout
func release():
 if not is_instance_valid(host):return
 for actor in host.local_riders():
  for action in ["move_forward","move_back","move_left","move_right","jump","gear"]:Input.action_release(actor._act(action))
func _physics_process(dt: float) -> bool:
 if not pilot or not is_instance_valid(party) or party.state.get("kind","")!="greenville_race":return false
 var game: RefCounted=party._game_module()
 for actor: Node3D in host.local_riders():
  var controls: Dictionary={};game.bot_controls(party._id(actor),actor,controls,dt,{"pace":.84})
  for action in ["move_forward","move_back","move_left","move_right"]:
   Input.action_release(actor._act(action))
   if float(controls.get(action,0))>0:Input.action_press(actor._act(action),float(controls[action]))
 return false
func refresh():
 for actor in host.local_riders():actor.reset_physics_interpolation();actor._cam_fresh=true;actor._follow_cam(1.0/60)
 party._arena_camera.sync();party._arena_camera.frame()
 if party._arena_camera.enabled():party._arena_camera.camera.make_current()
func stage_riders(game: RefCounted,station: float):
 pilot=false;release()
 var index:=0
 for actor: Node3D in party._riders().values():
  var distance:=station-index*3.0;var forward: Vector3=game.forward_at(distance)
  actor.position=game.at_distance(distance)+Vector3.UP*.05;actor.rotation.y=atan2(-forward.x,-forward.z);actor.speed=0;actor.velocity=Vector3.ZERO
  var row: Dictionary=party.state.roster[party._id(actor)];game._sync_progress(row,distance);row.last=[actor.position.x,actor.position.y,actor.position.z];row.race.motion_credit=8;row.race.corner_credit=1
  actor.reset_physics_interpolation();index+=1
 refresh();pilot=true
func positions() -> Dictionary:
 var out: Dictionary={}
 for id: String in party._riders():out[id]=party._riders()[id].global_position
 return out
func capture(label: String,settle:=.15):
 var before:=positions();var frame:=Engine.get_physics_frames()
 check(party.is_physics_processing() and party._riders().values().all(func(actor):return actor.is_physics_processing()),label+" keeps every real actor running")
 await seconds(settle);party._hud_text();await frames(2)
 if not validation_only:await RenderingServer.frame_post_draw
 var moved:=0.0
 for id: String in before:moved=maxf(moved,before[id].distance_to(party._riders()[id].global_position))
 report.motion.append({"label":label,"physics_frames":Engine.get_physics_frames()-frame,"max_motion_m":moved})
 check(Engine.get_physics_frames()>frame and moved>.02,label+" contains continuous physics motion")
 if not validation_only:
  var path:=output.path_join(label+".png");check(root.get_texture().get_image().save_png(path)==OK,"save "+label);report.captures.append(path)
func overview(label: String,at: Vector3,focus: Vector3,settle:=.20):
 var coop_process: bool=host.coop.is_processing();host.coop.set_process(false)
 var arena_physics: bool=party._arena_camera.is_physics_processing();party._arena_camera.set_physics_process(false)
 var layers: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):layers.append({"ref":weakref(layer),"visible":layer.visible});layer.hide()
 var disabled:=root.disable_3d;root.disable_3d=false
 var camera:=Camera3D.new();camera.fov=60;camera.far=2500;host.add_child(camera);camera.position=at;camera.look_at(focus);camera.make_current()
 await capture(label,settle);camera.free()
 for entry: Dictionary in layers:
  var layer: Node=entry.ref.get_ref()
  if is_instance_valid(layer):layer.visible=entry.visible
 root.disable_3d=disabled;host.coop.set_process(coop_process);party._arena_camera.set_physics_process(arena_physics);refresh();await frames()
func course_case(course: String):
 pilot=false;release();party.stop_round();host.coop.leave_all();await frames()
 check(not host.coop.join(71,0).is_empty(),course+" joins two independent local input seats")
 await frames()
 var cards: Array=[]
 for actor in host.local_riders():cards.append({"type":"human","id":party._id(actor),"vehicle":"bike" if cards.is_empty() else "bmx","name":"River" if cards.is_empty() else "Clover"})
 while cards.size()<6:cards.append({"type":"bot","difficulty":"normal","vehicle":"skates" if cards.size()%2==0 else "cart"})
 check(party.start_round("greenville_race",course,{"format":"practice","arena_camera":"shared","participants":cards}),course+" starts the actual selected Shared Cup")
 var game: RefCounted=party._game_module();var world: Node=host.get_node("World")
 var start: Vector3=game.at_distance(0);var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<12000:
  world.terrain.stream(Vector2(start.x,start.z));world.stream([Vector2(start.x,start.z)],2);await frames()
  if Time.get_ticks_msec()-began>1000 and world.ring_progress(Vector2(start.x,start.z),100,true)>.999:break
 party.state.phase="playing";party._prepare()
 var signs: Array=game._venue.find_children("*","Label3D",true,false).filter(func(label):return game.sequences.any(func(sector):return label.text==str(sector.name).to_upper()))
 check(game.sequences.size()==3 and signs.size()==3,course+" renders all three physical linked-bend entries")
 var course_report: Dictionary={"course":course,"sequences":[],"shared_samples":[],"sound":{}}
 for index in game.sequences.size():
  var sector: Dictionary=game.sequences[index];stage_riders(game,float(sector.start)+4)
  await seconds(.7)
  var station:=float(sector.start)+float(sector.span)*.5;var focus: Vector3=game.at_distance(station);var forward: Vector3=game.forward_at(station)
  await overview(course+"-linked-bends-"+str(index+1),focus-forward*18+forward.cross(Vector3.UP)*31+Vector3.UP*54,focus)
  course_report.sequences.append({"name":sector.name,"start":sector.start,"span":sector.span})
 var sector: Dictionary=game.sequences[0];stage_riders(game,float(sector.start)-4)
 await seconds(.65);refresh();course_report.shared_samples.append(party._arena_camera.enabled())
 check(party.state.config.arena_camera=="shared" and party._arena_camera.enabled(),course+" honors Shared view for two nearby local riders")
 await capture(course+"-shared-corner-approach")
 var actor: Node3D=host.me();var row: Dictionary=party.state.roster[party._id(actor)];var begin_cursor:=float(row.race.cursor)
 var max_lean:=0.0;var bend_seen:=false;var deadline:=Time.get_ticks_msec()+12000
 while Time.get_ticks_msec()<deadline and float(row.race.cursor)<float(sector.start)+float(sector.span):
  await physics_frame
  var pose: Node=actor.get_node_or_null("PartyRacingHop")
  if is_instance_valid(pose):max_lean=maxf(max_lean,absf(pose.corner_lean))
  if not bend_seen and max_lean>.34:
   bend_seen=true
   var at: Vector3=actor.global_position;var heading: Vector3=-actor.global_basis.z
   await overview(course+"-live-rider-corner-lean",at-heading*5+heading.cross(Vector3.UP)*5+Vector3.UP*2.6,at+Vector3.UP*.85)
 await capture(course+"-shared-corner-exit")
 check(float(row.race.cursor)>begin_cursor+float(sector.span)*.8 and row.race.recoveries==0,course+" ordinary owned input drives the linked sector without recovery")
 check(bend_seen,course+" genuine steering produces visible live corner animation")
 var sound: Node=actor.get_node("PartyRacingHop").sound
 course_report.sound=sound.played.duplicate();course_report.advance=float(row.race.cursor)-begin_cursor;course_report.max_lean=max_lean;course_report.recoveries=row.race.recoveries;course_report.shared_samples.append(party._arena_camera.enabled())
 report.courses.append(course_report);pilot=false;release()
 if course=="unity":
  var tap:=await hop_case(game,false);var held:=await hop_case(game,true)
  check(held>tap+.65,"actual held Cup jump visibly clears a higher arc than a tap")
  report.jump={"tap_height":tap,"held_height":held};pilot=false;release()
func hop_case(game: RefCounted,held: bool) -> float:
 stage_riders(game,8);await seconds(.7)
 var actor: Node3D=host.me();var high:=0.0;var captured:=false
 Input.action_press(actor._act("jump"))
 for i in 90:
  await physics_frame
  if i==(24 if held else 1):Input.action_release(actor._act("jump"))
  var floor_y: float=game.surface_y(Vector2(actor.global_position.x,actor.global_position.z))
  var height:=actor.global_position.y-floor_y;high=maxf(high,height)
  if not captured and height>.20 and actor.velocity.y<1.0:
   captured=true;var at: Vector3=actor.global_position;var forward: Vector3=-actor.global_basis.z
   await overview("unity-owned-"+("held" if held else "tap")+"-jump",at-forward*4+forward.cross(Vector3.UP)*5+Vector3.UP*1.7,at+Vector3.UP*.7,.01)
 Input.action_release(actor._act("jump"));check(captured,"owned "+("held" if held else "tap")+" jump reaches its real airborne pose")
 return high
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg=="--validate":validation_only=true
  elif arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if (DisplayServer.get_name()=="headless" and not validation_only) or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
 DirAccess.make_dir_recursive_absolute(output);report.rendered=not validation_only;report.script_sha256=FileAccess.get_sha256(get_script().resource_path)
 load("res://world/env.gd").save_quality("High");load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4);host.begin_party()
 check(await host.launch_party("greenville_race","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"native direct Cup boot")
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);root.disable_3d=false
 if not validation_only:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(root.size)
 party=host.competitive_party()
 for course in ["unity","downtown","falls"]:await course_case(course)
 pilot=false;release();party.stop_round();host.coop.leave_all();host.queue_free();host=null;party=null;await frames(12)
 report.failures=failures;report.check_count=checks;FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"\t"))
 print("CUP90_NATIVE_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
