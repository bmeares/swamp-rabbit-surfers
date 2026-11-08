extends "res://../tools/render_b87_racing.gd"
# Native actual-city presentation harness. Run only on the allocated review
# display, with isolated userdata. --only= accepts racing,soccer,shootout,bounce,launch,chase,previews.
var selected: PackedStringArray=[]
func _initialize():
 var overlay:=OS.get_environment("SRS_JANK_OVERLAY")
 if overlay!="" and not ProjectSettings.load_resource_pack(overlay,true):quit(1);return
 call_deferred("run")
func wanted(key: String) -> bool:return selected.is_empty() or key in selected
func venue(kind: String,course: String,view: String,count:=2) -> bool:
 if not await humans(count):return false
 var cards: Array=[]
 for rider in host.local_riders():cards.append({"type":"human","id":party._id(rider)})
 while cards.size()<6:cards.append({"type":"bot","difficulty":"normal"})
 var started: bool=party.start_round(kind,course,{"format":"practice","arena_camera":view,"participants":cards})
 check(started,"native b88 venue "+kind)
 if not started:return false
 freeze()
 var world: Node=host.get_node("World");var at: Vector3=host.me().position;var began:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-began<15000:
  world.terrain.stream(Vector2(at.x,at.z));world.stream([Vector2(at.x,at.z)],2);await frames(3)
  if Time.get_ticks_msec()-began>1500 and world.ring_progress(Vector2(at.x,at.z),100,true)>.999:break
 party.state.phase="playing";party._prepare();freeze();refresh_cameras();await frames(6)
 return true
func refresh_cameras():
 for actor in host.local_riders():
  actor.reset_physics_interpolation();actor._cam_fresh=true;actor._follow_cam(1.0/60)
  if is_instance_valid(actor.cam):actor.cam.reset_physics_interpolation()
 party._arena_camera.sync();party._arena_camera.frame()
func stop_motion():
 freeze()
 for body in party.toybox()._bodies.values():party.toybox()._set_frozen(body,true);body.reset_physics_interpolation()
func capture(label: String):
 # Controlled contacts run while physics is frozen. Refresh the same derived
 # totals that Competition normally updates immediately after each game tick.
 if party.state.kind in party.CORE:party.state.event_metrics=party._event_metrics()
 party._hud_text();await frames(8);await RenderingServer.frame_post_draw
 var path:=shots.path_join(label+".png")
 check(root.get_texture().get_image().save_png(path)==OK,"native capture "+label)
 report.captures.append(path)
func overview(label: String,at: Vector3,focus: Vector3):
 var coop_processing: bool=host.coop.is_processing();host.coop.set_process(false)
 var disabled: bool=root.disable_3d;root.disable_3d=false
 var hidden: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):hidden.append({"ref":weakref(layer),"visible":layer.visible});layer.hide()
 var camera:=Camera3D.new();camera.fov=60;camera.far=2500;host.add_child(camera);camera.position=at;camera.look_at(focus);camera.make_current()
 await frames(6);await RenderingServer.frame_post_draw
 var path:=shots.path_join(label+".png");check(root.get_texture().get_image().save_png(path)==OK,"native overview "+label);report.captures.append(path)
 camera.free()
 for entry: Dictionary in hidden:
  var node: Node=entry.ref.get_ref()
  if is_instance_valid(node):node.visible=entry.visible
 root.disable_3d=disabled;host.coop.set_process(coop_processing);refresh_cameras();await frames(3)
func preview(kind: String):
 var original_size:=root.size
 if kind=="shootout":root.size=Vector2i(1920,1080);DisplayServer.window_set_size(root.size);await frames(3)
 var coop_active: bool=host.coop.is_processing();host.coop.set_process(false)
 var disabled: bool=root.disable_3d;root.disable_3d=false
 var hidden: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):hidden.append({"ref":weakref(layer),"visible":layer.visible});layer.hide()
 var paused_labels: Array=[]
 for child in party.get_children():
  if child.get_script()==load("res://party/participant_labels.gd"):
   paused_labels.append({"node":child,"processing":child.is_processing()});child.set_process(false)
 for label: Label3D in root.find_children("*","Label3D",true,false):hidden.append({"ref":weakref(label),"visible":label.visible});label.hide()
 var module: RefCounted=party._game_module();var center:=Vector3(module.center().x,module.floor_y,module.center().y)
 var camera:=Camera3D.new();camera.fov=62;host.add_child(camera)
 if kind=="shootout":
  camera.position=host.me().position+Vector3(-6,4.2,9);camera.look_at(host.me().position+Vector3(2,1,-8))
 else:
  camera.position=center+Vector3(16,16,26);camera.look_at(center+Vector3.UP*4)
 camera.make_current()
 await frames(8);await RenderingServer.frame_post_draw
 var picture:=root.get_texture().get_image()
 if kind!="shootout":picture.resize(640,400,Image.INTERPOLATE_LANCZOS)
 check(picture.get_size()==(Vector2i(1920,1080) if kind=="shootout" else Vector2i(640,400)),"current "+kind+" preview preserves its native asset dimensions")
 check(picture.save_png(shots.path_join("preview-"+kind+".png"))==OK,"current scene preview "+kind)
 camera.free()
 for entry: Dictionary in hidden:
  var layer: Node=entry.ref.get_ref()
  if is_instance_valid(layer):layer.visible=entry.visible
 for entry: Dictionary in paused_labels:entry.node.set_process(entry.processing)
 root.size=original_size;DisplayServer.window_set_size(root.size);root.disable_3d=disabled;host.coop.set_process(coop_active);party._arena_camera.sync();await frames(3)
func run():
 if DisplayServer.get_name()=="headless":quit(64);return
 for arg: String in OS.get_cmdline_user_args():
  if arg.begins_with("--only="):selected=arg.trim_prefix("--only=").split(",")
 shots=OS.get_environment("SRS_RACING_SHOTS")
 if shots=="":shots=ProjectSettings.globalize_path("res://../build/b88/competition/native")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("High")
 load("res://player/feel_prefs.gd").set_first_person(false);load("res://ui/input_prompts.gd").last_device="pad"
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames();host.begin_party()
 check(await host.launch_party("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"bot"}]}),"native fast Party boot")
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);root.disable_3d=false
 party=host.competitive_party()
 if "previews" in selected:
  if await venue("shootout","unity","split"):
   var game: RefCounted=party._game_module();var actors: Array=host.local_riders()
   actors[0].position=game.floor_at(game.center()+Vector2(-18,3));actors[1].position=game.floor_at(game.center()+Vector2(-18,-9))
   for i in actors.size():
    actors[i].velocity=Vector3.ZERO;actors[i].rotation.y=0 if i==0 else PI;party.state.roster[party._id(actors[i])].shield=0
   refresh_cameras();await preview("shootout")
  if await venue("platform_climb","unity","shared"):
   var game: RefCounted=party._game_module();var center: Vector3=game.pads[0].at;var actors: Array=host.local_riders()
   for i in actors.size():
    actors[i].position=center+Vector3(-2.2 if i==0 else 2.2,3.5 if i==0 else 5,0);actors[i].velocity=Vector3.ZERO;actors[i].rotation.y=-PI/2 if i==0 else PI/2
   var bot_index:=1
   for id: String in party.state.roster:
    party.state.roster[id].shield=0
    if party.state.roster[id].get("bot",false):
     var rider: Node3D=party._riders()[id];rider.position=game.pads[bot_index].at+Vector3.UP*3;rider.velocity=Vector3.ZERO;bot_index+=1
   refresh_cameras();await preview("platform_climb")
 if wanted("racing") and await stage("unity",2):
  party.state.phase="playing";party._prepare();active();Input.action_press("move_forward")
  for i in 120:await physics_frame
  Input.action_release("move_forward");stop_motion();await capture("swamp-rabbit-ordinary-views")
  var game: RefCounted=party._game_module();var lane: Dictionary=game._venue.track.data.riding_lanes[0]
  check(game._venue._effects.all(func(effect):return not effect.get_node("Shield").visible),"automatic race protection has no crowded world cages")
  var row: Dictionary=party.state.roster[party._id(host.me())];row.item="bubble";row.ready=0;game.action(party._id(host.me()),"use");game._venue.sync_visuals()
  check(game._venue._effects[0].get_node("Shield").visible,"earned Bubble retains its own visible item effect")
  await capture("swamp-rabbit-earned-bubble")
  var center: Vector3=game.at_distance(float(lane.start)+float(lane.span)*.5);var forward: Vector3=game.forward_at(float(lane.start)+float(lane.span)*.5)
  await overview("swamp-rabbit-riding-line",center-forward*18+Vector3.UP*13+forward.cross(Vector3.UP)*13,center+forward*6)
 if wanted("shootout") and await venue("shootout","unity","split"):
  party.state.config.format="cup";party.state.config.circuit_rounds=4;party.state.stage_number=2
  party.state.phase="countdown";party.state.countdown=3;await capture("foam-tag-four-event-countdown");party.state.phase="playing"
  active()
  for i in 120:await physics_frame
  stop_motion();await capture("foam-tag-ordinary-crosshairs")
  var game: RefCounted=party._game_module();var actors: Array=host.local_riders()
  actors[0].position=game.floor_at(game.center()+Vector2(-18,3));actors[1].position=game.floor_at(game.center()+Vector2(-18,-9))
  for i in 2:
   actors[i].velocity=Vector3.ZERO;actors[i].rotation.y=0 if i==0 else PI
   party.state.roster[party._id(actors[i])].shield=0
  for id: String in party.state.roster:
   if party.state.roster[id].get("bot",false):party.state.roster[id].shield=10
  refresh_cameras()
  for i in 2:
   actors[i].cam.global_position=actors[i].global_position+Vector3(1.3 if i==0 else -1.3,2.7,4.5 if i==0 else -4.5)
   actors[i].cam.look_at(actors[1-i].global_position+Vector3.UP);actors[i].cam.reset_physics_interpolation()
  await frames(6)
  var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false)
  check(feedback.entries().size()==2 and feedback.entries().all(func(entry):return entry.reticle.is_finite() and entry.bracket.is_finite()),"two actual individual cameras show crosshairs and distinct selected-opponent brackets")
  party._clock+=1;party.state.roster[party._id(actors[0])].ready=0;party.rider_action(actors[0],"use");party._projectile_tick(.6,party._riders())
  check(feedback.entries()[0].confirmed,"native controlled shot confirms a real opponent tag")
  await capture("foam-tag-confirmed-hit")
  check(feedback.entries()[1].tagged and float(party.state.roster[party._id(actors[1])].shield)>0,"the tagged rival has a visible protected state and victim cue")
  await capture("foam-tag-protected-rival")
  for actor in actors:
   actor.cam.global_basis=Basis.looking_at(Vector3(0,.3,1).normalized());actor.cam.reset_physics_interpolation()
  await frames(6)
  check(feedback.entries().all(func(entry):return entry.reticle.is_finite() and not entry.bracket.is_finite()),"empty aiming views keep visible crosshairs")
  await capture("foam-tag-empty-aim-crosshairs")
  party.set_camera_view("shared");refresh_cameras();await frames(6);await capture("foam-tag-shared-facing-crosshairs")
  var base: Vector3=game.floor_at(game.center()+Vector2(-12,-10))
  await overview("foam-tag-ground-cover-foundations",base+Vector3(-6,3.5,8),base+Vector3.UP)
  await preview("shootout")
 if wanted("shootout") and await venue("shootout","unity","split",6):
  var feedback: Control=party._world.find_child("ShootoutAimFeedback",true,false)
  check(feedback.entries().size()==6 and feedback.entries().all(func(entry):return entry.reticle.is_finite() and entry.area.grow(-10).has_point(entry.reticle)),"all six actual split viewports retain readable independent crosshairs")
  await capture("foam-tag-six-crosshairs")
 if wanted("soccer") and await venue("soccer","unity","split"):
  var game: RefCounted=party._game_module();party.state.elapsed=10;party._clock=10
  for actor in host.local_riders():game.action(party._id(actor),"use")
  party.state.elapsed=10.5;refresh_cameras();await capture("soccer-two-charge-views")
  var cue: Control=party._world.find_child("SoccerCharge",true,false)
  check(cue!=null and cue.entries().size()==2,"both actual split views contain their own held-kick cue")
  await overview("soccer-court",game.ball_start()+Vector3(-35,26,38),game.ball_start())
  var striker: Node3D=host.me();striker.position=game.floor_at(game.center()+Vector2(-2,0))+Vector3.UP*.001;striker.rotation.y=-PI/2
  striker.set_meta("party_shot_aim",Vector3.RIGHT);game.action(party._id(striker),"use_release");striker.remove_meta("party_shot_aim")
  party.state.elapsed+=game.KICK.CONTACT+.002;game._kick_tick(party._id(striker),striker);game.prepare_rider(striker,party.state.roster[party._id(striker)])
  stop_motion();await overview("soccer-real-kick-pose",striker.position+Vector3(-3,2.4,5.5),striker.position+Vector3(1.3,.7,0))
 if wanted("bounce") and await venue("platform_climb","unity","shared"):
  active()
  for i in 180:await physics_frame
  stop_motion();await capture("unity-bounce-ordinary-views")
  var game: RefCounted=party._game_module();var center: Vector3=game.pads[0].at
  var actors: Array=host.local_riders()
  for id: String in party.state.roster:
   party.state.roster[id].shield=2 if party.state.roster[id].get("bot",false) else 0
  game._bounce_ready.clear();party.state.arcade.goal_pad=0;party.state.arcade.goal_ready=0
  actors[0].position=center+Vector3.UP*.2;actors[0].velocity=Vector3.DOWN;actors[0]._bounce_press_age=.08
  actors[1].position=center+Vector3(5,8,0);actors[1].velocity=Vector3.ZERO
  party._clock+=1;party.state.elapsed+=1;game.tick(.016,party._riders());refresh_cameras()
  var contested: bool=party.state.arcade.has("goal_closes")
  var claimed: bool=int(party.state.arcade.goal_pad)==0 and float(party.state.arcade.goal_closes)>float(party.state.elapsed) and party.state.arcade.goal_claims.has(party._id(actors[0])) if contested else int(party.state.arcade.goal_pad)==1
  check(actors[0].velocity.y>20 and claimed,"native timed pump launches and registers the gold claim")
  check(not actors[0].has_node("PartyToy") and party.projectiles.is_empty() and game.targets.is_empty(),"native contact game has no blasters, floating targets or shots")
  await capture("unity-bounce-gold-landing-and-pump")
  if contested:
   actors[0].position=center+Vector3.UP*8;actors[0].velocity=Vector3.ZERO
   party.state.elapsed=float(party.state.arcade.goal_closes)+.02;party._clock+=4.02;game.tick(.016,party._riders());refresh_cameras()
   check(int(party.state.arcade.goal_pad)==1 and party.state.arcade.goal_claims.is_empty(),"gold advances only after the full contested window")
   await capture("unity-bounce-gold-window-advance")
  game._pad_pulses[0].at=float(party.state.elapsed)-.11;game.sync_visuals()
  await overview("unity-bounce-gold-route",center+Vector3(23,34,49),center+Vector3(8,0,-4))
  actors[0].position=center+Vector3(-.55,5,0);actors[1].position=center+Vector3(.55,5,0)
  actors[0].rotation.y=-PI/2;actors[1].rotation.y=PI/2
  actors[0].reset_party_bounce();actors[1].reset_party_bounce();actors[0].dive(Vector2(12,0));actors[1].velocity=Vector3.ZERO
  var dive: Node=actors[0].get_node("PartyDivePose");dive.set_process(false);dive._process(.18)
  game._bumps.reset();party.state.elapsed+=.1;game.tick(.1,party._riders())
  check(party.state.arcade.bump_seq>0 and actors[1]._contact_push.x>0,"native actual air contact produces body recoil")
  refresh_cameras();await overview("unity-bounce-dive-bump-models",actors[0].position+Vector3(2.7,2.5,5.0),actors[0].position+Vector3(.5,.8,0))
  party.state.roster[party._id(actors[1])].shield=1.4
  await overview("unity-bounce-protected-return",actors[1].position+Vector3(2.3,1.8,3.4),actors[1].position+Vector3.UP*.9)
  actors[0].reset_party_bounce();party.set_camera_view("split");refresh_cameras()
  await capture("unity-bounce-split-body-competition")
 if wanted("bounce") and await venue("platform_climb","unity","split",6):
  var game: RefCounted=party._game_module();var center: Vector3=game.pads[0].at
  var actors: Array=host.local_riders()
  for i in actors.size():
   actors[i].position=center+Vector3(cos(float(i)*TAU/6)*5,2+float(i%3)*2,sin(float(i)*TAU/6)*5)
   actors[i].velocity=Vector3.ZERO;actors[i].rotation.y=atan2(-center.x+actors[i].position.x,-center.z+actors[i].position.z)
  refresh_cameras();await frames(4)
  check(actors.all(func(actor):return actor.has_node("PartyBounceBumper") and not actor.has_node("PartyToy")) and party._world.find_child("BounceAimFeedback",true,false)==null,"all six native seats wear team bumpers with no shooter crosshairs")
  await capture("unity-bounce-six-controllers")
  await preview("platform_climb")
 if wanted("launch") and await venue("baseball","unity","shared"):
  active()
  for i in 420:await physics_frame
  stop_motion();await capture("fluor-moving-rally")
  var game: RefCounted=party._game_module().baseball();var focus: Vector3=game.camera_target("1")
  await overview("fluor-bag-contact",focus+game.field.basis*Vector3(6,4,7),focus)
 if wanted("chase") and await venue("manhunt","downtown","split"):
  var game: RefCounted=party._game_module();var focus: Vector3=game.pursuit().refuge(0)
  check(game.pursuit_mode(),"actual local seats use rotating refuge chase")
  await capture("downtown-chase-ordinary-views")
  await overview("downtown-chase-refuge",focus+Vector3(9,6,13),focus+Vector3.UP)
 stop_motion();party.stop_round();host.coop.leave_all();host.queue_free();await frames(4);host=null;party=null
 call_deferred("finish_native")
func finish_native():
 # Let the gameplay coroutine release its temporary module references before
 # flushing the final renderer deletions and shutting down the actual process.
 await frames(12);await RenderingServer.frame_post_draw
 report.failures=failures;FileAccess.open(shots.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
 print("COMPETITION88_NATIVE_RESULT failures=",failures);quit(failures)
