extends "profile_b90_shootout.gd"
# Exact-pack Deck review. Ordinary local movement/look/action input drives the
# timed windows; staged item grants are separate, explicitly labelled captures.
var driving:=false
var manual_inputs:=false
var checks: Array=[]
var capture_items:=true
var stream_samples: Array=[]
var shot:=""
func check(ok: bool,label: String):
 checks.append({"ok":ok,"label":label});print("PARTY91_NATIVE ","PASS " if ok else "FAIL ",label)
 if not ok:report.failure=label
func release_inputs():
 for action in pilot_actions:
  if InputMap.has_action(action):Input.action_release(action)
func _process(dt: float) -> bool:
 if not driving or not is_instance_valid(party) or party.state.get("phase","")!="playing":
  if not manual_inputs:release_inputs()
  return false
 if sampling:
  rig_sample_time-=dt
  if rig_sample_time<=0:
   rig_samples.append(physical_rigs());stream_samples.append(stream_state());rig_sample_time=.5
 var game: RefCounted=party._game_module()
 for actor: Node3D in host.local_riders():
  var id: String=party._id(actor)
  if sampling and last_positions.has(id):
   var distance: float=actor.global_position.distance_to(last_positions[id])
   if distance<8:traveled[id]=float(traveled.get(id,0))+distance
  last_positions[id]=actor.global_position;input_frames[id]=int(input_frames.get(id,0))+1
  var controls: Dictionary={};var goal:=actor.global_position
  if party.state.kind=="baseball":
   var sport: RefCounted=game.baseball();goal=sport.spawn(id,0)
   var team: int=sport.team_of(id);var rival:=1-team;var aim_at: Vector3=sport.anchor(rival)
   for block_id in party.state.longball.blocks:
    var blockrow: Dictionary=party.state.longball.blocks[block_id]
    var block: RigidBody3D=sport.toys().body(str(block_id))
    if int(blockrow.team)==rival and not blockrow.scored and is_instance_valid(block):aim_at=block.global_position;break
   var aim: Vector3=sport._bot_aim(team,aim_at)
   var current: Vector3=sport.local_aim(actor) if camera_mode=="shared" else -actor.cam.global_basis.z
   var yaw_error:=wrapf(atan2(-aim.x,-aim.z)-atan2(-current.x,-current.z),-PI,PI)
   var pitch_error: float=-asin(clampf(aim.y,-1,1))-float(actor.cam_pitch)
   controls.look_left=maxf(clampf(yaw_error*3,-1,1),0);controls.look_right=maxf(clampf(-yaw_error*3,-1,1),0)
   controls.look_down=maxf(clampf(pitch_error*3,-1,1),0);controls.look_up=maxf(clampf(-pitch_error*3,-1,1),0)
   controls.gear=1.0 if fposmod(float(party._clock)+float(actor.coop_index)*.21,.9)<.16 else 0.0
   if sport.bot_swinging(id):goal=actor.global_position
  else:goal=game.bot_goal(id,actor)
  var delta:=goal-actor.global_position
  var error:=wrapf(atan2(-delta.x,-delta.z)-actor.rotation.y,-PI,PI)
  var steer:=clampf(error*1.6,-1,1)
  if Vector2(delta.x,delta.z).length()<=.45:steer=0.0
  controls.move_forward=.9*clampf(1.2-absf(error)*.5,.12,1.0) if Vector2(delta.x,delta.z).length()>.45 else 0.0
  controls.move_left=maxf(steer,0);controls.move_right=maxf(-steer,0)
  if party._arena_camera.enabled() and actor.mode=="walk":
   var direction: Vector3=delta.normalized()*.9 if delta.length()>.45 else Vector3.ZERO
   controls.move_right=maxf(direction.x,0);controls.move_left=maxf(-direction.x,0);controls.move_forward=maxf(-direction.z,0);controls.move_back=maxf(direction.z,0)
  if party.state.kind=="platform_climb":
   jump_timers[id]=maxf(0,float(jump_timers.get(id,0))-dt)
   if game.bot_jump_hint(actor) and float(jump_timers[id])<=0:controls.jump=1.0;jump_timers[id]=.55
   if game.bot_dive_hint(id,actor):controls.bell=1.0
  elif party.state.kind=="greenville_race":
   var row: Dictionary=party.state.roster[id]
   if absf(error)>.8 and absf(actor.speed)>4.5:controls.move_forward=0.0;controls.move_back=.65
   if str(row.item)!="" and float(party._clock)>float(row.ready)+.2:controls.gear=1.0 if fposmod(float(party._clock),.65)<.18 else 0.0
  for action in ["move_forward","move_back","move_left","move_right","jump","bell","gear","look_left","look_right","look_up","look_down"]:
   var name_value: String=actor._act(action)
   if name_value not in pilot_actions:pilot_actions.append(name_value)
   var value:=float(controls.get(action,0))
   if value>.001:Input.action_press(name_value,value)
   else:Input.action_release(name_value)
 return false

func snapshot() -> Dictionary:
 var roster: Dictionary={}
 for id in party.state.roster:
  var row: Dictionary=party.state.roster[id]
  roster[id]={"points":row.get("points",0),"swing_seq":row.get("swing_seq",0),"bump_seq":row.get("bump_seq",0),"bounce_seq":row.get("bounce_seq",0),"items_used":row.get("race",{}).get("items_used",0)}
 return {"roster":roster,"arcade":party.state.get("arcade",{}).duplicate(true),"racing":party.state.get("racing",{}).duplicate(true),"longball":party.state.get("longball",{}).duplicate(true)}
func stream_state(spatial:=false) -> Dictionary:
 var world: Node=host.get_node("World")
 var environment: Node=host.env
 var state: Dictionary={"elapsed":party.state.get("elapsed",0),"eligible":environment.party_auto_profile(),"ready":world.get("_party_stream_ready"),"metrics":world.get("party_stream_metrics").duplicate(true),"hurry_left":world.get("_hurry_left"),"pump_budget_ms":world.get("pump_budget_ms"),"pending_tiles":world.stream_pending()}
 if spatial:
  # Read-only copies of the production readiness queries, outside the timed
  # window. They explain why the existing safe budget is (not) eligible.
  state.readiness=[]
  for rider: CharacterBody3D in host.local_riders():
   var here:=Vector2(rider.global_position.x,rider.global_position.z)
   var velocity:=Vector2(rider.velocity.x,rider.velocity.z)
   var points: Array=[here]
   if velocity.length_squared()>1:points.append(here+(velocity*.75).limit_length(36))
   for at: Vector2 in points:
    var walk:=0;var downtown:=0
    for job: Dictionary in world.get("_walk_q"):
     if world._tile_dist(job.k,[at])<160:walk+=1
    for job: Array in world.get("_dt_fill_q"):
     if world._tile_dist(job[0],[at])<160:downtown+=1
    state.readiness.append({"id":party._id(rider),"point":str(at),"ring_progress":world.ring_progress(at,160,true),"walk_pending":walk,"downtown_pending":downtown})
 return state
func measure(label: String,seconds: float):
 for view: Viewport in actual_views():RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
 var before:=actors();var game_before:=snapshot();var start_sim:=float(party.state.elapsed)
 var pipelines_before: int=perf_node.call("_pipe_total")
 var stream_before:=stream_state(true)
 samples.clear();rig_samples.clear();stream_samples.clear();rig_sample_time=0;sampling=true
 var start:=Time.get_ticks_usec()
 while Time.get_ticks_usec()-start<int(seconds*1000000):await process_frame
 sampling=false
 var elapsed: float=(Time.get_ticks_usec()-start)/1000000.0
 var times:=samples.map(func(row):return row.ms);var after:=actors();var views: Array=[]
 for view: Viewport in actual_views():
  views.append({"path":str(view.get_path()),"size":str(view.get_visible_rect().size),"scale":view.scaling_3d_scale,"camera":str(view.get_camera_3d().get_path()) if view.get_camera_3d() else "","disable_3d":view.disable_3d,"draws":RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)})
 var all_inputs:=after.size()==4;var all_moved:=true
 for id in after:
  after[id].input_frame_delta=int(after[id].input_frames)-int(before[id].input_frames)
  after[id].traveled_m=float(after[id].path_m)-float(before[id].path_m)
  all_inputs=all_inputs and after[id].input_frame_delta>=samples.size()-2
  all_moved=all_moved and after[id].traveled_m>5
 var spans: Dictionary={}
 for sample in samples:
  for key in sample.spans:spans[key]=float(spans.get(key,0))+float(sample.spans[key])/maxi(1,samples.size())
 var result: Dictionary={"label":label,"frames":samples.size(),"seconds":elapsed,"fps":samples.size()/elapsed,"p50_ms":percentile(times,.5),"p95_ms":percentile(times,.95),"p99_ms":percentile(times,.99),"over_50ms":times.filter(func(ms):return ms>50).size(),"simulation_seconds":float(party.state.elapsed)-start_sim,"all_frames_playing":samples.all(func(row):return row.playing),"views":views,"actors_before":before,"actors_after":after,"all_local_inputs":all_inputs,"all_local_moved":all_moved,"rig_samples":rig_samples.duplicate(true),"game_before":game_before,"game_after":snapshot(),"spans_mean_ms":spans,"draws_mean":mean(samples.map(func(row):return row.draws)),"physics_mean_ms":mean(samples.map(func(row):return row.physics)),"process_mean_ms":mean(samples.map(func(row):return row.process))}
 report.cases.append(result)
 result.stream_before=stream_before
 result.stream_after=stream_state(true)
 result.stream_samples=stream_samples.duplicate(true)
 result.pipelines_compiled=int(perf_node.call("_pipe_total"))-pipelines_before
 result.world_gpu_sum_mean_ms=mean(samples.map(func(row):return row.world_gpu))
 result.world_render_cpu_sum_mean_ms=mean(samples.map(func(row):return row.world_cpu))
 var expected_views:=1 if camera_mode=="shared" else 4
 check(views.size()==expected_views and views.all(func(row):return not row.disable_3d and row.camera!="" and row.draws>0),label+" renders the selected "+str(expected_views)+" actual world views")
 check(all_inputs and result.all_frames_playing,label+" keeps ordinary local inputs and active play throughout")
 check(not rig_samples.is_empty() and rig_samples.all(func(row):return row.rigs==6 and row.bodies==66 and row.unfrozen==66 and row.joints==60),label+" keeps six physical rigs and all66 bodies active")
 if party.state.kind!="baseball":check(all_moved,label+" moves all four local players through ordinary input")
 if party.state.kind=="greenville_race":
  var all_progressed:=true
  for id in after:
   all_progressed=all_progressed and float(after[id].race.get("progress",0))-float(before[id].race.get("progress",0))>40
  result.all_local_course_progress=all_progressed
  check(all_progressed,label+" advances all four local racers at least40m on the actual course")
 if party.state.kind=="baseball":
  check(int(result.game_after.longball.launch_seq)>int(game_before.longball.launch_seq),label+" produces actual physical ball launches")
  check(int(result.game_after.longball.fort_seq)+int(result.game_after.longball.tag_seq)>int(game_before.longball.fort_seq)+int(game_before.longball.tag_seq),label+" produces real cover collisions or player tags")
 if party.state.kind=="platform_climb":check(int(result.game_after.arcade.bump_seq)>int(game_before.arcade.bump_seq),label+" produces actual body contacts")
 print("PARTY91_CASE ",JSON.stringify(result));save_report();await capture(label)

func capture(label: String):
 await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image();check(image.get_size()==Vector2i(1280,800),"framebuffer1280x800 "+label)
 check(image.save_png(output.path_join(label+".png"))==OK,"capture "+label)

func ticks(number: int):
 for i in number:await physics_frame
func clean_field_capture(label: String):
 var hidden: Array=[]
 for layer: CanvasLayer in root.find_children("*","CanvasLayer",true,false):
  if layer.visible:hidden.append(layer);layer.hide()
 await process_frame;await capture(label)
 for layer: CanvasLayer in hidden:layer.show()
func item_captures():
 driving=false;release_inputs();manual_inputs=true
 var game: RefCounted=party._game_module();var actor: Node3D=host.me();var id: String=party._id(actor)
 party.set_camera_view("shared");party._arena_camera.set_physics_process(false)
 var camera:=Camera3D.new();camera.fov=50;camera.far=3000;host.add_child(camera);camera.make_current()
 report.item_scope="Explicit host item grants and course staging outside every timed window; owned gear inputs activate production item logic. No item/drop-rate performance claim."
 for item in ["tailwind","bubble","confetti","snack","jetpack"]:
  var station:=100.0;var index:=0
  for rider: Node3D in party._riders().values():
   var row: Dictionary=party.state.roster[party._id(rider)]
   var distance: float=station if rider==actor else station+120+index*5
   game._sync_progress(row,distance);row.last=[];row.race.motion_credit=7.56;row.race.corner_credit=1;row.race.tracked=true
   row.race.furthest=distance;row.race.pending=false;row.race.offtrack=0;row.finish=-1.0
   var forward: Vector3=game.forward_at(distance)
   rider.position=game.at_distance(distance)+Vector3.UP*.2;rider.rotation.y=atan2(-forward.x,-forward.z);rider.velocity=forward*10;rider.speed=10;rider.reset_physics_interpolation();index+=1
  var row: Dictionary=party.state.roster[id];row.item=item;row.ready=0;row.boost=0;row.race.jetpack_until=0;row.race.jetpack_ready=0;row.race.jetpacks_used=0
  actor.stamina=.2
  var before:=int(row.race.items_used)
  Input.action_press(actor._act("move_forward"));Input.action_press(actor._act("gear"));await ticks(2);Input.action_release(actor._act("gear"))
  await ticks(10)
  check(int(row.race.items_used)==before+1,"owned gear input uses "+item)
  if item=="jetpack":check(float(row.race.get("jetpack_until",0))>float(party.state.elapsed),"eligible Jetpack starts its bounded guided interval")
  camera.position=actor.position+actor.global_basis.z*5.5+actor.global_basis.x*4.3+Vector3.UP*2.4;camera.look_at(actor.position+Vector3.UP)
  await capture("cup-item-"+item)
  Input.action_release(actor._act("move_forward"));await ticks(24)
 camera.free();party._arena_camera.set_physics_process(true);manual_inputs=false;release_inputs()

func bounce_captures():
 driving=false;release_inputs();manual_inputs=true;party.set_camera_view("shared");party._arena_camera.set_physics_process(false)
 report.bounce_capture_scope="Outside timed windows: real riders staged near contact and the edge; production collisions, fall/return and bounded presentation run normally. Detail camera only."
 var game: RefCounted=party._game_module();var actor: Node3D=host.me();var rival: Node3D=host.local_riders()[1]
 var camera:=Camera3D.new();camera.fov=52;camera.far=3000;host.add_child(camera);camera.make_current()
 var at: Vector3=game.pads[0].at+Vector3.UP*4
 for rider in [actor,rival]:rider.reset_party_bounce();party.state.roster[party._id(rider)].shield=0
 actor.position=at-Vector3.RIGHT*1.5;actor.rotation.y=-PI/2;actor.velocity=Vector3.RIGHT*10;actor.speed=10
 rival.position=at+Vector3.RIGHT*1.5;rival.velocity=Vector3.ZERO;rival.speed=0
 actor.reset_physics_interpolation();rival.reset_physics_interpolation();game._bumps.reset()
 camera.position=at+Vector3(7,3,11);camera.look_at(at+Vector3.UP*.7)
 var bumps:=int(party.state.arcade.bump_seq);Input.action_press(actor._act("move_forward"));await ticks(2);Input.action_release(actor._act("move_forward"))
 check(int(party.state.arcade.bump_seq)>bumps,"staged actual capsule contact triggers one bump cue")
 await capture("bounce-real-contact-detail")
 actor.reset_party_bounce();actor.position=game.pads[0].at+Vector3(game.radius()+2,-1.3,0);actor.velocity=Vector3(2,-11,0);actor.speed=2
 actor.reset_physics_interpolation();camera.position=actor.position+Vector3(7,1,12);camera.look_at(actor.position+Vector3.UP)
 await ticks(3);await capture("bounce-physical-edge-fall")
 var rings:=int(party.state.arcade.ringout_seq);var began:=Time.get_ticks_msec()
 while int(party.state.arcade.ringout_seq)==rings and Time.get_ticks_msec()-began<2000:await physics_frame
 check(int(party.state.arcade.ringout_seq)>rings,"actual falling capsule reaches protected return")
 await capture("bounce-ringout-plume")
 camera.free();party._arena_camera.set_physics_process(true);manual_inputs=false;release_inputs()

func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
  elif arg.begins_with("--quality="):quality=arg.trim_prefix("--quality=")
  elif arg.begins_with("--resolution-choice="):resolution=arg.trim_prefix("--resolution-choice=")
  elif arg.begins_with("--kind="):kind=arg.trim_prefix("--kind=")
  elif arg.begins_with("--camera="):camera_mode=arg.trim_prefix("--camera=")
  elif arg=="--no-items":capture_items=false
 DirAccess.make_dir_recursive_absolute(output)
 if DisplayServer.get_name()=="headless":quit(77);return
 root.show();root.grab_focus();var wait_start:=Time.get_ticks_msec()
 while not FileAccess.file_exists(output.path_join("focus-ready")):
  if Time.get_ticks_msec()-wait_start>30000:quit(3);return
  await create_timer(.05).timeout
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 load("res://ui/display_prefs.gd").set_vsync(false);load("res://ui/display_prefs.gd").set_frame_limit(60)
 load("res://world/env.gd").save_quality(quality);load("res://ui/display_prefs.gd").write("render_resolution",resolution)
 load("res://player/feel_prefs.gd").set_first_person(false);load("res://player/feel_prefs.gd").set_reduce_motion(false)
 perf_node=root.get_node("PerfTelemetry");perf_node.on_frame=frame
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await process_frame;await process_frame
 host.begin_party();party=host.competitive_party()
 var crew: Array=[{"type":"human","id":"1"}]
 while crew.size()<6:crew.append({"type":"bot","difficulty":"normal"})
 var config: Dictionary={"format":"practice","duration":120,"season":"summer","arena_camera":camera_mode,"participants":crew}
 report={"version":ProjectSettings.get_setting("application/config/version"),"quality":quality,"resolution":resolution,"renderer":RenderingServer.get_current_rendering_method(),"physics_hz":Engine.physics_ticks_per_second,"reduce_motion":false,"cases":[],"checks":checks,"scope":"Four ordinary local Player input maps and two CPUs; real world, physical rigs and production module. Wall-time windows; separate staged item captures."}
 report.camera_requested=camera_mode
 check(await host.launch_party("greenville_race","unity",config),"real world reaches Cup")
 check(host.world_ready and is_instance_valid(host.get_node("World").terrain.t3d),"actual Terrain3D world is ready")
 party.stop_round();await process_frame
 while host.local_riders().size()<4:
  check(not host.coop.join(70+host.local_riders().size(),0).is_empty(),"join local seat");await process_frame
 crew.clear()
 for rider in host.local_riders():crew.append({"type":"human","id":party._id(rider),"vehicle":"bike"})
 while crew.size()<6:crew.append({"type":"bot","difficulty":"normal","vehicle":"bike"})
 config.participants=crew
 for event in ["greenville_race","platform_climb","baseball"]:
  if kind in ["greenville_race","platform_climb","baseball"] and event!=kind:continue
  if kind=="performance_pair" and event=="platform_climb":continue
  seed(9101);check(party.start_round(event,"unity",config),"start "+event);party.set_camera_view(camera_mode)
  while party.state.get("phase","")=="countdown":await process_frame
  if event=="baseball":
   party.set_camera_view("shared");await ticks(8);await clean_field_capture("fort-fight-fluor-field-preview-ready");party.set_camera_view(camera_mode)
  driving=true;await ticks(30)
  await measure(event+("-shared-20s" if camera_mode=="shared" else "-four-views-20s"),20.0)
  driving=false;release_inputs()
  if event=="greenville_race" and capture_items:await item_captures()
  if event=="platform_climb":await bounce_captures()
  if event=="baseball":
   party.set_camera_view("shared");await ticks(30);await capture("fort-fight-fluor-field-shared")
   await clean_field_capture("fort-fight-fluor-field-preview")
  party.stop_round();await process_frame;await process_frame
 report.completed=true;report.checks=checks;save_report();print("B91_PROFILE_COMPLETE ",output)
 perf_node.on_frame=Callable();host.queue_free();await process_frame;await process_frame;quit(1 if report.has("failure") else 0)
