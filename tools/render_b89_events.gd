extends SceneTree
# External native driver: load this beside the candidate pack. Staging positions
# are scripted; every capture runs ordinary rider, bot, event and rigid physics.
# --only=soccer,foam,bounce,launch,unity,downtown,falls --out=/tmp/srs-b89-events
# --validate runs the same transitions headlessly, without claiming render proof.
var host: Node
var party: Node
var output:="/tmp/srs-b89-events"
var selected: PackedStringArray=[]
var validation_only:=false
var failures:=0
var checks:=0
var launch_pilot:=false
var launch_presses: Dictionary={}
var launch_seen_swings: Dictionary={}
var launch_trace: Array=[]
var report: Dictionary={"captures":[],"motion":[],"checks":[],"scope":"Scripted native layout and cue review with continuously running actor physics; not human play or performance evidence."}
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);report.checks.append({"ok":ok,"label":label})
 print("EVENT89_NATIVE ","PASS " if ok else "FAIL ",label)
func frames(count:=3):
 for index in count:await process_frame
func seconds(duration: float):await create_timer(duration).timeout
func wanted(key: String) -> bool:return selected.is_empty() or key in selected
func controls(actor: Node3D,forward:=0.0,left:=0.0):
 for action in ["move_forward","move_back","move_left","move_right"]:Input.action_release(actor._act(action))
 Input.action_press(actor._act("move_forward"),forward)
 Input.action_press(actor._act("move_left"),maxf(left,0));Input.action_press(actor._act("move_right"),maxf(-left,0))
func release_controls():
 if not is_instance_valid(host):return
 for actor in host.local_riders():
  controls(actor)
  for action in ["jump","look_up","look_down","gear"]:Input.action_release(actor._act(action))
func _physics_process(_dt: float) -> bool:
 if not launch_pilot or not is_instance_valid(party) or party.state.get("kind","")!="baseball":return false
 var game: RefCounted=party._game_module().baseball();var now:=float(party.state.elapsed)
 var locals: Array=host.local_riders()
 for index in locals.size():
  var actor: Node3D=locals[index];var id: String=party._id(actor);var row: Dictionary=party.state.roster[id]
  var body: RigidBody3D=game.toys().body(game.bag_id(game.team_of(id)))
  if not is_instance_valid(body):continue
  var info: Dictionary=game.phase_info(id);var angle:=26.0 if index==0 else 43.0
  for key in ["look_up","look_down"]:Input.action_release(actor._act(key))
  if float(info.angle)<angle-1:Input.action_press(actor._act("look_up"),.65)
  elif float(info.angle)>angle+1:Input.action_press(actor._act("look_down"),.65)
  var swing_active: bool=now-float(row.swing_at)<game.SWING.LENGTH
  var desired: Vector3=body.global_position+body.linear_velocity*.12+game.field.basis*Vector3(0,0,1.50)
  var delta:=desired-actor.global_position;delta.y=0
  var near:=delta.length()<.30
  var toward: Vector3=body.global_position-actor.global_position if near else delta
  var error:=wrapf(atan2(-toward.x,-toward.z)-actor.rotation.y,-PI,PI)
  var shared: bool=party._arena_camera.enabled()
  if shared:
   controls(actor)
   if not near and not swing_active and str(info.target_phase) in ["rally","launch"]:
    var stick:=delta.normalized()*clampf(delta.length()*.70,0,.8)
    Input.action_press(actor._act("move_right"),maxf(stick.x,0));Input.action_press(actor._act("move_left"),maxf(-stick.x,0))
    Input.action_press(actor._act("move_forward"),maxf(-stick.z,0));Input.action_press(actor._act("move_back"),maxf(stick.z,0))
  else:controls(actor,clampf(delta.length()*.70,0,.8)*clampf(1.0-absf(error),0,1) if not near and not swing_active else 0,clampf(error*2,-1,1) if not swing_active else 0)
  var held:=now<float(launch_presses.get(id,-99))
  if held:Input.action_press(actor._act("gear"))
  else:Input.action_release(actor._act("gear"))
  var allowed_phase:=str(info.target_phase) in ["rally","launch"]
  var timely: bool=game.pulse(now+game.SWING.CONTACT_TIME)>=.8 if info.phase=="launch" else float(info.seconds)>.85
  if allowed_phase and timely and not held and not swing_active and now>=float(row.swing_ready)+.05 and delta.length()<.42 and (shared or absf(error)<.25):
   launch_presses[id]=now+.04;Input.action_press(actor._act("gear"))
  if int(row.swing_seq)!=int(launch_seen_swings.get(id,0)):
   launch_seen_swings[id]=int(row.swing_seq)
   print("EVENT89_NATIVE_OWNED_SWING id=",id," seq=",row.swing_seq," phase=",info.phase," aim=",row.get("swing_aim",[])," distance=",actor.global_position.distance_to(body.global_position))
 for id: String in party.state.roster:
  var actor: Node3D=party._riders().get(id);var row: Dictionary=party.state.roster[id]
  var phase:=now-float(row.swing_at);var pose: Node=actor.get_node_or_null("PartyBatSwing") if is_instance_valid(actor) else null
  if pose==null or phase<0 or phase>.66 or launch_trace.size()>5000:continue
  var body: RigidBody3D=game.toys().body(game.bag_id(game.team_of(id)));var shaft: Array=pose.shaft()
  if not is_instance_valid(body) or shaft.size()!=2:continue
  var old: Array=game.shafts.get(id,shaft)
  launch_trace.append({"id":id,"bot":row.get("bot",false),"seq":row.swing_seq,"phase":phase,"heat":party.state.longball.heat,"event_phase":party.state.longball.phase,"hits":row.bat_hits,"launches":row.get("launches",0),"root_distance":actor.global_position.distance_to(body.global_position),"shaft_distance":game._shaft_distance(body.global_position,shaft,old)})
 return false
func physics_enabled(enabled: bool):
 host.set_physics_process(enabled);party.set_physics_process(enabled)
 if host.coop:host.coop.set_physics_process(enabled)
 if party._arena_camera:party._arena_camera.set_physics_process(enabled)
 if party._bots:party._bots.set_physics_process(enabled)
 for actor in party._riders().values():actor.set_physics_process(enabled)
func refresh_cameras():
 for actor in host.local_riders():
  actor.reset_physics_interpolation();actor._cam_fresh=true;actor._follow_cam(1.0/60)
  if is_instance_valid(actor.cam):actor.cam.reset_physics_interpolation()
 party._arena_camera.sync();party._arena_camera.frame()
 if party._arena_camera.enabled():party._arena_camera.camera.make_current()
func stage(kind: String,course: String,view: String) -> bool:
 release_controls();party.stop_round();host.coop.leave_all();await frames()
 check(not host.coop.join(71,0).is_empty(),"join second independent local seat")
 await frames()
 var cards: Array=[]
 for actor in host.local_riders():cards.append({"type":"human","id":party._id(actor),"name":"River" if cards.is_empty() else "Clover","vehicle":"bmx"})
 while cards.size()<6:cards.append({"type":"bot","difficulty":"normal","vehicle":"bmx"})
 var started: bool=party.start_round(kind,course,{"format":"practice","arena_camera":view,"participants":cards})
 check(started,"start "+kind+" "+course)
 if not started:return false
 physics_enabled(false)
 var world: Node=host.get_node("World");var at: Vector3=host.me().position;var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<15000:
  world.terrain.stream(Vector2(at.x,at.z));world.stream([Vector2(at.x,at.z)],2);await frames()
  if Time.get_ticks_msec()-began>1200 and world.ring_progress(Vector2(at.x,at.z),100,true)>.999:break
 party.state.phase="playing";party._prepare();physics_enabled(true);refresh_cameras()
 await seconds(.3)
 return true
func positions() -> Dictionary:
 var result: Dictionary={}
 for id: String in party._riders():result[id]=party._riders()[id].global_position
 for id: String in party.toybox()._bodies:
  var body: Node3D=party.toybox()._bodies[id]
  if is_instance_valid(body):result["prop:"+id]=body.global_position
 return result
func capture(label: String,settle:=.12):
 var before:=positions();var tick:=Engine.get_physics_frames()
 check(party.is_physics_processing() and party._riders().values().all(func(actor):return actor.is_physics_processing()),label+" keeps every actor and event running")
 await seconds(settle);party._hud_text();await frames(2)
 if not validation_only:await RenderingServer.frame_post_draw
 var travel: Dictionary={};var largest:=0.0;var after:=positions()
 for id: String in before:
  if not after.has(id):continue
  var distance: float=before[id].distance_to(after[id]);travel[id]=distance;largest=maxf(largest,distance)
 report.motion.append({"label":label,"physics_frames":Engine.get_physics_frames()-tick,"travel_m":travel})
 check(Engine.get_physics_frames()>tick and largest>.001,label+" records actual continuing rider or prop motion")
 if validation_only:return
 var path:=output.path_join(label+".png")
 check(root.get_texture().get_image().save_png(path)==OK,"capture "+label);report.captures.append(path)
func overview(label: String,at: Vector3,focus: Vector3):
 var coop_process: bool=host.coop.is_processing();host.coop.set_process(false)
 var arena_physics: bool=party._arena_camera.is_physics_processing();party._arena_camera.set_physics_process(false)
 var disabled: bool=root.disable_3d;root.disable_3d=false
 var layers: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):layers.append({"node":weakref(layer),"visible":layer.visible});layer.hide()
 var camera:=Camera3D.new();camera.fov=60;camera.far=2500;host.add_child(camera);camera.position=at;camera.look_at(focus);camera.make_current()
 await capture(label,.25)
 camera.free()
 for entry: Dictionary in layers:
  var layer: Node=entry.node.get_ref()
  if is_instance_valid(layer):layer.visible=entry.visible
 root.disable_3d=disabled;host.coop.set_process(coop_process);party._arena_camera.set_physics_process(arena_physics);refresh_cameras();await frames()
func soccer():
 if not await stage("soccer","unity","split"):return
 var game: RefCounted=party._game_module();var actor: Node3D=host.me();var id: String=party._id(actor)
 check(party._world.find_children("SoccerBankLane*","Node3D",false,false).size()==4,"four rebound lanes exist in the rendered court")
 controls(actor,.35)
 await overview("soccer-open-rebound-lanes",game.ball_start()+Vector3(-33,29,37),game.ball_start())
 controls(actor)
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0);actor.rotation.y=-PI/2;actor.velocity=Vector3.ZERO;refresh_cameras()
 party.toybox().reset_prop(game.BALL_ID,game.ball_start());party.state.roster[id].ready=0
 game.action(id,"use");await capture("soccer-low-pass-threshold",.06)
 check(game.charge_info(id).charge<game.SHOT_THRESHOLD,"quick release remains below the visible shot threshold")
 game.action(id,"use_release");await seconds(.35)
 report.soccer_first_contact=party.state.roster[id].get("pass_hits",0)
 actor.position=game.floor_at(game.center())+Vector3(-2,0,0);actor.rotation.y=-PI/2;actor.velocity=Vector3.ZERO;refresh_cameras()
 party.toybox().reset_prop(game.BALL_ID,game.ball_start());party.state.roster[id].ready=0
 game.action(id,"use");await seconds(.44);await capture("soccer-power-shot-threshold",.03)
 check(game.charge_info(id).charge>=game.SHOT_THRESHOLD,"held kick crosses the same visible shot threshold")
 game.action(id,"use_release");await seconds(.35)
 report.soccer_contacts={"passes":party.state.roster[id].get("pass_hits",0),"shots":party.state.roster[id].get("shot_hits",0)}
func foam():
 if not await stage("shootout","unity","split"):return
 var game: RefCounted=party._game_module();var actor: Node3D=host.me();var id: String=party._id(actor)
 controls(actor,.3)
 var center: Vector3=game.floor_at(game.center())
 await overview("foam-flankable-cover-and-six-returns",center+Vector3(-43,43,42),center)
 controls(actor);party.state.roster[id].ready=0;game.action(id,"rescue");refresh_cameras()
 check(party.state.roster[id].shield>2 and party.state.roster[id].get("shootout_returns",0)==1,"covered Return grants its real short protection")
 controls(actor,.45,-.4);await capture("foam-return-choose-an-exit");controls(actor)
 var at: Vector3=game.floor_at(game.center()+Vector2(-27,-12))
 await overview("foam-return-two-open-exits",at+Vector3(-8,8,11),at+Vector3(4,1,0))
func bounce():
 if not await stage("platform_climb","unity","shared"):return
 var game: RefCounted=party._game_module();var center: Vector3=game.pads[0].at
 await seconds(1.2)
 await overview("bounce-connected-landing-routes",center+Vector3(31,46,52),center+Vector3(0,0,-3))
 var actors: Array=host.local_riders()
 for i in actors.size():
  actors[i].position=center+Vector3(-1.5 if i==0 else 1.5,.35,0);actors[i].velocity=Vector3.DOWN*2;actors[i].reset_physics_interpolation()
  party.state.roster[party._id(actors[i])].shield=0
 game._bounce_ready.clear();party.state.arcade.goal_pad=0;party.state.arcade.goal_ready=0;party.state.arcade.erase("goal_closes");party.state.arcade.goal_claims={}
 actors[0]._bounce_press_age=.08;refresh_cameras();await seconds(.10)
 check(game._next_goal_marker.visible,"actual central landing opens the contested goal and previews NEXT")
 await capture("bounce-gold-contest-and-next-route",.10)
 await seconds(.5);await capture("bounce-continuing-shared-airspace",.12)
 report.bounce_metrics=party._event_metrics()
func launch():
 if not await stage("baseball","unity","shared"):return
 var game: RefCounted=party._game_module().baseball();var actors: Array=host.local_riders()
 launch_presses.clear();launch_seen_swings.clear();launch_trace.clear();launch_pilot=true
 await seconds(4.0);await capture("launch-moving-team-rally")
 var focus: Vector3=game.camera_target(party._id(actors[0]))
 await overview("launch-physical-team-bag",focus+game.field.basis*Vector3(7,5,8),focus)
 var deadline:=Time.get_ticks_msec()+18000
 while party.state.longball.phase=="rally" and Time.get_ticks_msec()<deadline:await physics_frame
 check(party.state.longball.phase=="launch","ordinary rally timer reaches the launch choice")
 check(game.phase_info(party._id(actors[0])).launch_style=="FLAT" and game.phase_info(party._id(actors[1])).launch_style=="LOFT","two owned seats show distinct physical launch choices")
 await capture("launch-flat-and-loft-cues",.15)
 deadline=Time.get_ticks_msec()+7000
 while Time.get_ticks_msec()<deadline and not actors.any(func(actor):return int(party.state.roster[party._id(actor)].get("launches",0))>0):
  await physics_frame
 var owned_launch: bool=actors.any(func(actor):return int(party.state.roster[party._id(actor)].get("launches",0))>0)
 check(owned_launch and party.state.longball.teams.values().any(func(row):return row.get("phase","")=="flight"),"ordinary owned input makes real wrist contact and launches the moving bag")
 if owned_launch:await capture("launch-live-finish-flight",.06)
 launch_pilot=false;release_controls()
 report.launch_trace=launch_trace
 report.launch_roster=party.state.roster.duplicate(true)
 report.launch_metrics=party._event_metrics()
func place_on_track(game: RefCounted,actor: Node3D,distance: float):
 var row: Dictionary=party.state.roster[party._id(actor)];var forward: Vector3=game.forward_at(distance)
 actor.position=game.at_distance(distance)+Vector3.UP*.1;actor.rotation.y=atan2(-forward.x,-forward.z);actor.velocity=Vector3.ZERO
 game._sync_progress(row,distance);row.last=[actor.position.x,actor.position.y,actor.position.z];row.race.corner_credit=1.0;row.race.motion_credit=8.0
 actor.reset_physics_interpolation()
func racing(course: String):
 if not await stage("greenville_race",course,"split"):return
 var game: RefCounted=party._game_module();var actors: Array=host.local_riders()
 check(game.skill_cuts.size()==2,course+" has two authored physical turn choices")
 for index in game.skill_cuts.size():
  var cut: Dictionary=game.skill_cuts[index];var station: float=float(cut.start)-14
  for i in actors.size():place_on_track(game,actors[i],station+i*5)
  refresh_cameras();controls(actors[0],.55);controls(actors[1],.5)
  await capture(course+"-landmark-"+str(index+1)+"-rider-view",.25)
  var at: Vector3=game.at_distance(float(cut.start)+float(cut.span)*.5);var forward: Vector3=game.forward_at(float(cut.start)+float(cut.span)*.5)
  await overview(course+"-optional-inside-cut-"+str(index+1),at-forward*28+Vector3.UP*24+forward.cross(Vector3.UP)*19,at)
  controls(actors[0]);controls(actors[1])
 if course=="unity":
  for i in actors.size():place_on_track(game,actors[i],80+i*24)
  refresh_cameras()
  var sender: Dictionary=party.state.roster[party._id(actors[0])];sender.item="confetti";sender.ready=0
  var target: Dictionary=party.state.roster[party._id(actors[1])];target.item="bubble";target.shield=0;target.ready=0
  game.action(party._id(actors[0]),"use")
  check(not game.incoming(party._id(actors[1])).is_empty(),"real Popper warns the second owned view")
  controls(actors[1],.3);await capture("cup-incoming-popper-warning",.09)
  game.action(party._id(actors[1]),"use");await capture("cup-warning-bubble-counter",.12)
 release_controls()
func run():
 for arg: String in OS.get_cmdline_user_args():
  if arg=="--validate":validation_only=true
  elif arg.begins_with("--only="):selected=arg.trim_prefix("--only=").split(",")
  elif arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 if (DisplayServer.get_name()=="headless" and not validation_only) or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(64);return
 DirAccess.make_dir_recursive_absolute(output)
 report.rendered=not validation_only;report.script_sha256=FileAccess.get_sha256(get_script().resource_path)
 load("res://world/env.gd").save_quality("High");load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames(4);host.begin_party()
 check(await host.launch_party("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"native direct Party boot")
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 if not validation_only:DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(root.size)
 root.disable_3d=false;party=host.competitive_party()
 if wanted("soccer"):await soccer()
 if wanted("foam"):await foam()
 if wanted("bounce"):await bounce()
 if wanted("launch"):await launch()
 for course: String in ["unity","downtown","falls"]:
  if wanted(course):await racing(course)
 release_controls();party.stop_round();host.coop.leave_all();host.queue_free();host=null;party=null;await frames(12)
 report.failures=failures;report.check_count=checks
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("EVENT89_NATIVE_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
