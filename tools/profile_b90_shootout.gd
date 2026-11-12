extends SceneTree
# Controlled Foam Tag workload: six physical riders, firing and cover navigation.
# Only direct Main children are sampled; no per-world-node tracing during load.
var host: Node
var party: Node
var output := "/tmp/srs-b83-profile"
var kind := "shootout"
var camera_mode := "split"
var measure_windows := 2
var course := "unity"
var next_kind := "platform_climb"
class Pilot extends Node3D:
 var velocity:=Vector3.ZERO
 var speed:=0.0
 var decisions: Dictionary={}
 var party_stats: Dictionary={}
var pilot: Pilot
var pilot_actions: Array=[]
var quality := "High"
var resolution := "Auto"
var count := 6
var samples: Array = []
var sampling := false
var report: Dictionary = {}
var perf_node: Node
var hud_ablation:=false
var stream_ablation:=false
var split_matrix:=true
var requested_views:=4
var diagnostic:="none"
var desktop:=false
var input_frames: Dictionary={}
var traveled: Dictionary={}
var last_positions: Dictionary={}
var rig_samples: Array=[]
var rig_sample_time:=0.0
var contact_case:=false
var jump_timers: Dictionary={}
var pilots: Dictionary={}
var _tracing_load:=false
var _load_started_us:=0
var _load_children: Array=[]
var _load_child_refs: Array=[]
func load_child_added(node: Node):
 if not _tracing_load or not is_instance_valid(host) or node.get_parent()!=host:return
 var at: float=(Time.get_ticks_usec()-_load_started_us)/1000.0
 var script: Script=node.get_script()
 var index:=_load_children.size()
 _load_children.append({"name_at_add":str(node.name),"class":node.get_class(),"script":script.resource_path if script else "","added_ms":at,"ready_ms":-1.0})
 _load_child_refs.append(weakref(node))
 if node.is_node_ready():_load_children[index].ready_ms=at
 else:node.ready.connect(load_child_ready.bind(index),CONNECT_ONE_SHOT)
func load_child_ready(index: int):
 if _load_started_us>0 and index<_load_children.size():_load_children[index].ready_ms=(Time.get_ticks_usec()-_load_started_us)/1000.0
func capture_load_trace():
 for index in _load_children.size():
  var node: Node=_load_child_refs[index].get_ref()
  _load_children[index].name_at_ready=str(node.name) if is_instance_valid(node) else "freed"
  _load_children[index].ready_duration_ms=maxf(0,float(_load_children[index].ready_ms)-float(_load_children[index].added_ms)) if float(_load_children[index].ready_ms)>=0 else -1.0
  _load_children[index].gap_from_previous_added_ms=float(_load_children[index].added_ms)-(float(_load_children[index-1].added_ms) if index>0 else 0.0)
 report.load_direct_main_children=_load_children.duplicate(true)
 var world: Node=host.get_node_or_null("World")
 if world:
  var stats: Dictionary=world.get("stats") if world.get("stats") is Dictionary else {}
  report.world_stage_ms=stats.get("ms",{}).duplicate(true)
  report.world_stage_memory_mb=stats.get("mem",{}).duplicate(true)
  report.world_build_cache=world.get("bc_stats").duplicate(true) if world.get("bc_stats") is Dictionary else {}
  report.world_tile_cache=world.get("cache_stats").duplicate(true) if world.get("cache_stats") is Dictionary else {}
 report.load_trace_note="Direct-child added/ready wall times are relative to launch_party; gaps also include intervening frames/load/new/setup work. world_stage_ms contains WorldBuilder's own stage durations."
func _initialize(): call_deferred("run")
func frame(ms: float, spans: Dictionary):
 if not sampling: return
 var world_gpu:=0.0;var world_cpu:=0.0
 for view: Viewport in actual_views():
  world_gpu+=RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
  world_cpu+=RenderingServer.viewport_get_measured_render_time_cpu(view.get_viewport_rid())
 samples.append({"world_gpu":world_gpu,"world_cpu":world_cpu,"playing":party.state.get("phase","")=="playing","ms":ms,"spans":spans.duplicate(),"process":float(perf_node.get("_process_ms")),"physics":float(perf_node.get("_physics_ms")),"gpu":RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()),"render_cpu":RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()),"draws":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),"primitives":Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)})
func mean(values: Array) -> float:
 return values.reduce(func(a,b):return a+b,0.0)/maxi(1,values.size())
func percentile(values: Array, fraction: float) -> float:
 if values.is_empty(): return 0.0
 var ordered:=values.duplicate();ordered.sort()
 return float(ordered[mini(ordered.size()-1,int(ordered.size()*fraction))])
func actual_views() -> Array:
 if not is_instance_valid(host) or not host.coop or not host.coop.split_active():return [root]
 var result: Array=[]
 if not host.coop._p1.is_empty():result.append(host.coop._p1.vp)
 for member: Dictionary in host.coop.members:
  if member.get("view") and is_instance_valid(member.view.vp):result.append(member.view.vp)
 return result
func actors() -> Dictionary:
 var result: Dictionary={}
 for actor: Node3D in host.local_riders():
  var identity: String=party._id(actor)
  result[identity]={"position":[actor.global_position.x,actor.global_position.y,actor.global_position.z],"input_frames":int(input_frames.get(identity,0)),"forward_action":str(actor._act("move_forward")),"path_m":float(traveled.get(identity,0.0)),"race":party.state.roster.get(identity,{}).get("race",{}).duplicate(true)}
 return result
func physical_rigs() -> Dictionary:
 var result: Dictionary={"rigs":0,"bodies":0,"awake":0,"unfrozen":0,"joints":0,"contacts":0,"floor_contacts":0,"wall_contacts":0,"peak_impulse":0.0,"states":{},"riders":{},"counters_available":true,"safety_resets":0,"teleport_resets":0,"drift_resets":0,"joint_resets":0,"momentum_transfers":0,"brace_queries":0,"brace_events":0,"sample_ticks_us":Time.get_ticks_usec(),"physics_frame":Engine.get_physics_frames()}
 for identity in party._riders():
  var actor: Node3D=party._riders()[identity]
  var rig: Node=preload("res://party/physical_ragdoll.gd").find_pose(actor)
  if not is_instance_valid(rig):continue
  result.rigs+=1;result.bodies+=rig.bodies.size();result.joints+=rig.joints.size()
  result.states[rig.state]=int(result.states.get(rig.state,0))+1
  var row: Dictionary={"bodies":rig.bodies.size(),"contacts":0,"state":rig.state,"instance_id":rig.get_instance_id(),"position":[actor.global_position.x,actor.global_position.y,actor.global_position.z],"velocity":[actor.velocity.x,actor.velocity.y,actor.velocity.z]}
  for counter in ["safety_resets","teleport_resets","drift_resets","joint_resets","momentum_transfers","brace_queries","brace_events"]:
   var value: Variant=rig.get(counter)
   if value==null:result.counters_available=false
   else:result[counter]+=int(value);row[counter]=int(value)
  for body: RigidBody3D in rig.bodies:
   result.awake+=int(not body.sleeping);result.unfrozen+=int(not body.freeze)
   result.contacts+=body.contacts_seen;result.floor_contacts+=body.floor_contacts;result.wall_contacts+=body.wall_contacts
   result.peak_impulse=maxf(result.peak_impulse,body.peak_impulse);row.contacts+=body.contacts_seen
  result.riders[identity]=row
 return result
func measure(label: String, seconds: float):
 while party.state.get("phase","")=="countdown":await process_frame
 var actor_before:=actors()
 for view: Viewport in actual_views():RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
 samples.clear();rig_samples.clear();rig_sample_time=0.0;sampling=true
 var rig_before:=physical_rigs()
 var game_before: Dictionary=party.state.get("arcade",{}).duplicate(true)
 var simulation_began:=float(party.state.elapsed)
 var shots_before:=0
 for row: Dictionary in party.state.roster.values():shots_before+=int(row.get("shot_seq",0))
 var began:=Time.get_ticks_usec()
 var telemetry_start: float=perf_node.call("_now")
 var pipelines_start: int=perf_node.call("_pipe_total")
 while Time.get_ticks_usec()-began<int(seconds*1000000.0):await process_frame
 sampling=false
 var elapsed: float=(Time.get_ticks_usec()-began)/1000000.0
 var times:=samples.map(func(row):return row.ms)
 var sums: Dictionary={}
 for row in samples:
  for key in row.spans: sums[key]=float(sums.get(key,0))+float(row.spans[key])
 for key in sums: sums[key]/=maxi(1,samples.size())
 var result: Dictionary={"label":label,"frames":samples.size(),"seconds":elapsed,"fps":samples.size()/maxf(.001,elapsed),"p50_ms":percentile(times,.5),"p95_ms":percentile(times,.95),"p99_ms":percentile(times,.99),"max_ms":percentile(times,1),"over_50ms":times.filter(func(ms):return ms>50).size(),"over_100ms":times.filter(func(ms):return ms>100).size(),"gpu_mean_ms":mean(samples.map(func(row):return row.gpu)),"render_cpu_mean_ms":mean(samples.map(func(row):return row.render_cpu)),"draws_mean":mean(samples.map(func(row):return row.draws)),"primitives_mean":mean(samples.map(func(row):return row.primitives)),"spans_mean_ms":sums,"nodes":root.get_tree().get_node_count(),"phase":party.state.get("phase",""),"scale":root.scaling_3d_scale,"camera_view":party.camera_view()}
 var world: Node=host.get_node_or_null("World")
 if world and world.get("party_stream_metrics") is Dictionary:result.party_stream_metrics=world.party_stream_metrics.duplicate(true)
 result.local_views=host.local_riders().size()
 var crowd: Node=root.get_node_or_null("Crowd")
 if crowd:
  result.ambient={"policy":crowd.get("_party_ambient"),"detailed_people":crowd._nodes,"people":crowd.agents.size(),"traffic":crowd.traffic.cars.size() if crowd.traffic else 0,"contest_bounds":str(crowd.get("_party_area"))}
 result.max_fps=Engine.max_fps
 result.engine_physics_ms=Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0
 result.atmosphere=party.state.get("atmosphere",{}).duplicate(true)
 result.actors_before=actor_before;result.actors_after=actors()
 result.all_players_moved=actor_before.size()==result.local_views and result.actors_after.size()==result.local_views
 for identity in actor_before:
  var old: Array=actor_before[identity].position;var current: Array=result.actors_after[identity].position
  var movement:=Vector3(current[0]-old[0],current[1]-old[1],current[2]-old[2]).length()
  result.actors_after[identity].displacement_m=movement
  result.actors_after[identity].traveled_m=float(result.actors_after[identity].path_m)-float(actor_before[identity].path_m)
  if float(result.actors_after[identity].traveled_m)<5.0 or int(result.actors_after[identity].input_frames)-int(actor_before[identity].input_frames)<maxi(10,samples.size()-2):result.all_players_moved=false
 result.actual_rendered_views=[]
 for view: Viewport in actual_views():
  result.actual_rendered_views.append({"path":str(view.get_path()),"scale":view.scaling_3d_scale,"size":[view.get_visible_rect().size.x,view.get_visible_rect().size.y],"disable_3d":view.disable_3d,"camera":str(view.get_camera_3d().get_path()) if view.get_camera_3d() else "","draws":RenderingServer.viewport_get_render_info(view.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)})
 result.expected_rendered_views=1 if party._arena_camera.enabled() else result.local_views
 result.all_views_rendered=result.actual_rendered_views.size()==result.expected_rendered_views and result.actual_rendered_views.all(func(row):return not row.disable_3d and row.camera!="" and row.draws>0)
 result.world_gpu_sum_mean_ms=mean(samples.map(func(row):return row.world_gpu))
 result.world_render_cpu_sum_mean_ms=mean(samples.map(func(row):return row.world_cpu))
 result.all_frames_playing=samples.all(func(row):return row.playing)
 result.rigs_before=rig_before;result.rigs_after=physical_rigs()
 result.rig_samples=rig_samples.duplicate(true)
 result.rig_counter_deltas={}
 if rig_before.counters_available and result.rigs_after.counters_available:
  for counter in ["safety_resets","teleport_resets","drift_resets","joint_resets","momentum_transfers","brace_queries","brace_events"]:
   result.rig_counter_deltas[counter]=int(result.rigs_after[counter])-int(rig_before[counter])
 result.physical_rigs_valid=not rig_samples.is_empty() and rig_samples.all(func(row):return row.rigs==count and row.bodies==count*11 and row.unfrozen==count*11 and row.joints==count*10)
 result.arcade_before=game_before;result.arcade_after=party.state.get("arcade",{}).duplicate(true)
 result.visual_identity_changes={}
 for identity in result.rigs_after.riders:
  var ids: Dictionary={}
  for sample: Dictionary in rig_samples:
   var row: Dictionary=sample.riders.get(identity,{})
   if row.has("instance_id"):ids[row.instance_id]=true
  result.visual_identity_changes[identity]=maxi(0,ids.size()-1)
 result.shots=0;result.tags=0;result.projectiles_live=party.projectiles.size()
 for row: Dictionary in party.state.roster.values():result.shots+=int(row.get("shot_seq",0));result.tags+=int(row.get("points",0))
 result.shots-=shots_before
 result.simulation_seconds=float(party.state.elapsed)-simulation_began
 result.known_released_rig_churn=diagnostic=="baseline" and not result.physical_rigs_valid
 result.contact_case=contact_case
 result.ringouts=int(result.arcade_after.get("ringout_seq",0))-int(game_before.get("ringout_seq",0))
 if contact_case:
  result.contact_workload_valid=int(result.rigs_after.contacts)>int(rig_before.contacts) and int(result.arcade_after.get("bump_seq",0))>int(game_before.get("bump_seq",0))
  result.human_contacts={}
  for identity in result.actors_after:
   result.human_contacts[identity]=int(result.rigs_after.riders.get(identity,{}).get("contacts",0))-int(rig_before.riders.get(identity,{}).get("contacts",0))
  result.contact_workload_valid=result.contact_workload_valid and result.human_contacts.values().all(func(value):return value>0)
 result.process_mean_ms=mean(samples.map(func(row):return row.process))
 result.physics_mean_ms=mean(samples.map(func(row):return row.physics))
 result.telemetry_start=telemetry_start
 result.telemetry_end=perf_node.call("_now")
 result.pipelines_start=pipelines_start
 result.pipelines_end=perf_node.call("_pipe_total")
 report.cases.append(result)
 print("B82_CASE ",JSON.stringify(result))
 await RenderingServer.frame_post_draw
 var screenshot:=root.get_texture().get_image()
 screenshot.save_png(output.path_join(label+".png"))
 result.screenshot_size=[screenshot.get_width(),screenshot.get_height()]
 save_report()
 if not result.all_players_moved or not result.all_views_rendered or not result.all_frames_playing or result.shots<12 or (not result.physical_rigs_valid and diagnostic!="baseline") or not result.get("contact_workload_valid",true) or screenshot.get_size()!=(Vector2i(1920,1080) if desktop else Vector2i(1280,800)):
  report.failure="Real input/view/phase/framebuffer validation failed for "+label;save_report();party.stop_round();quit(2)
func save_report():
 FileAccess.open(output.path_join("report.json"),FileAccess.WRITE).store_string(JSON.stringify(report,"  "))
func _process(dt: float) -> bool:
 if not is_instance_valid(host) or not is_instance_valid(party) or party.state.get("phase","")!="playing" or party.state.get("kind","")!="shootout":
  for action_name in pilot_actions:
   if InputMap.has_action(action_name):Input.action_release(action_name)
  return false
 if sampling:
  rig_sample_time-=dt
  if rig_sample_time<=0:rig_samples.append(physical_rigs());rig_sample_time=.5
 for actor: Node3D in host.local_riders():
  var identity: String=party._id(actor)
  if sampling and last_positions.has(identity):
   var distance: float=actor.global_position.distance_to(last_positions[identity])
   if distance<8.0:traveled[identity]=float(traveled.get(identity,0))+distance
  last_positions[identity]=actor.global_position
  if not pilots.has(identity):pilots[identity]=Pilot.new();root.add_child(pilots[identity])
  var driver: Pilot=pilots[identity]
  driver.global_transform=actor.global_transform;driver.velocity=actor.velocity;driver.speed=actor.speed;driver.party_stats=actor.party_stats
  input_frames[identity]=int(input_frames.get(identity,0))+1
  var controls: Dictionary={}
  var game: RefCounted=party._game_module()
  var goal: Vector3=game.bot_goal(identity,actor)
  var delta: Vector3=goal-actor.global_position
  var desired: float=atan2(-delta.x,-delta.z)
  var error: float=wrapf(desired-actor.rotation.y,-PI,PI)
  var steer:=clampf(error*1.6,-1,1)
  controls.move_forward=.9*clampf(1.2-absf(error)*.5,.12,1.0) if delta.length()>1 else .25
  controls.move_left=maxf(steer,0);controls.move_right=maxf(-steer,0)
  if party._arena_camera.enabled():
   var direction: Vector3=delta.normalized()*.9
   controls.move_right=maxf(direction.x,0);controls.move_left=maxf(-direction.x,0);controls.move_forward=maxf(-direction.z,0);controls.move_back=maxf(direction.z,0)
  # Ordinary mapped trigger presses, rather than direct scoring or projectile injection.
  # Hold across physics ticks, then release well before the next 0.7-second shot.
  controls.gear=1.0 if fposmod(float(party._clock)+float(actor.coop_index)*.13,.7)<.18 else 0.0
  for action in ["move_forward","move_back","move_left","move_right","jump","bell","gear"]:
   var action_name: String=actor._act(action)
   if action_name not in pilot_actions:pilot_actions.append(action_name)
   var value:=float(controls.get(action,0))
   if value>.001:Input.action_press(action_name,value)
   else:Input.action_release(action_name)
 return false
func scene_inventory() -> Dictionary:
 var world: Node=host.get_node("World")
 var result: Dictionary={"geometry":{},"trees":[],"features":{},"root_3d":not root.disable_3d}
 for node: Node in world.find_children("*","GeometryInstance3D",true,false):
  var category: String=str(node.name).get_slice("_",0)
  result.geometry[category]=int(result.geometry.get(category,0))+1
  if str(node.name).begins_with("nature_") and result.trees.size()<18:
   result.trees.append({"name":str(node.name),"begin":node.visibility_range_begin,"end":node.visibility_range_end,"margin":node.visibility_range_end_margin,"shadow":node.cast_shadow,"layers":node.layers})
 var environment: Environment=host.env.world_env.environment
 for feature in ["sdfgi_enabled","ssr_enabled","ssao_enabled","volumetric_fog_enabled"]:result.features[feature]=environment.get(feature)
 result.shadow={"distance":host.env.sun.directional_shadow_max_distance,"mode":host.env.sun.directional_shadow_mode}
 return result
func apply_diagnostic():
 var world: Node=host.get_node("World")
 if diagnostic in ["shadow60","shadows_off","terrain_shadow_off"]:
  if diagnostic=="shadows_off":host.env.sun.shadow_enabled=false;host.env.moon.shadow_enabled=false
  elif diagnostic=="terrain_shadow_off":world.terrain.t3d.cast_shadows=RenderingServer.SHADOW_CASTING_SETTING_OFF
  else:
   for light in [host.env.sun,host.env.moon]:
    light.directional_shadow_max_distance=60.0;light.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
 if diagnostic=="tree_policy":
  var policy: Node=load(output.get_base_dir().path_join("party_render_policy.gd")).new()
  host.env.add_child(policy);policy.refresh()
 if diagnostic=="terrain32":
  report.terrain_original={"mesh_size":world.terrain.t3d.get("mesh_size"),"mesh_lods":world.terrain.t3d.get("mesh_lods")}
  world.terrain.t3d.set("mesh_size",32)
  world.terrain.t3d.cast_shadows=RenderingServer.SHADOW_CASTING_SETTING_OFF
 if diagnostic=="stream600":
  world.tier=world.tier.duplicate();world.tier.stream=600.0;world.tier.hyst=150.0
 if diagnostic=="world_hidden":world.visible=false
 if diagnostic=="scenery400":
  for visual: GeometryInstance3D in world.find_children("*","GeometryInstance3D",true,false):
   var node_name:=str(visual.name)
   if node_name.begins_with("nature_far_"):continue
   if visual.visibility_range_end>400:
    visual.visibility_range_end=400
    visual.visibility_range_end_margin=40
    if visual.visibility_range_begin>=400:visual.visible=false
 if diagnostic=="ground_queries_off":host.coop.set_physics_process(false)
 if diagnostic=="ambient_off":root.get_node("Crowd")._party_ambient_disabled=true
 if diagnostic=="sparse_field":
  var ix:=root.get_node("Interact")
  var previous: Node=ix.field
  var field: Node=load(output.get_base_dir().path_join("sparse_field.gd")).new()
  field.ix=ix;ix.add_child(field);ix.field=field
  field.bind();field.register_globals()
  previous.queue_free()
 if diagnostic in ["small_props","small_props_hidden_lod"]:
  report.small_prop_culled=0
  for visual: Node in world.find_children("*","MeshInstance3D",true,false):small_prop_cut(visual)
  node_added.connect(func(node):
   if node is MeshInstance3D and world.is_ancestor_of(node):small_prop_cut.call_deferred(node))
 if diagnostic in ["hidden_lod","small_props_hidden_lod"]:
  report.hidden_source_lod_animators=0
  for rider in party._riders().values():
   var rig:=preload("res://party/physical_ragdoll.gd").find_pose(rider)
   var animator: AnimationPlayer=rider.get("rider_anim_lod1")
   if is_instance_valid(rig) and is_instance_valid(animator):
    animator.process_mode=Node.PROCESS_MODE_DISABLED
    report.hidden_source_lod_animators+=1
func small_prop_cut(visual: Node):
 if not is_instance_valid(visual) or not visual is MeshInstance3D or visual.mesh==null:return
 if visual.visibility_range_begin>0 or visual.visibility_range_end>0:return
 var bounds: AABB=visual.global_transform*visual.get_aabb()
 var diameter: float=maxf(bounds.size.x,maxf(bounds.size.y,bounds.size.z))
 if diameter<=0 or diameter>15:return
 visual.visibility_range_end=clampf(diameter*45.0,80.0,600.0)
 visual.visibility_range_end_margin=minf(20.0,visual.visibility_range_end*.1)
 report.small_prop_culled+=1
func run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): output=arg.trim_prefix("--out=")
  elif arg.begins_with("--kind="): kind=arg.trim_prefix("--kind=")
  elif arg.begins_with("--course="): course=arg.trim_prefix("--course=")
  elif arg.begins_with("--second="): next_kind=arg.trim_prefix("--second=")
  elif arg.begins_with("--quality="): quality=arg.trim_prefix("--quality=")
  elif arg.begins_with("--resolution-choice="): resolution=arg.trim_prefix("--resolution-choice=")
  elif arg.begins_with("--players="): count=clampi(int(arg.trim_prefix("--players=")),2,6)
  elif arg=="--hud-ablation":hud_ablation=true
  elif arg=="--stream-ablation":stream_ablation=true
  elif arg=="--split-matrix":split_matrix=true
  elif arg.begins_with("--views="):requested_views=clampi(int(arg.trim_prefix("--views=")),1,6)
  elif arg.begins_with("--camera="):camera_mode=arg.trim_prefix("--camera=")
  elif arg.begins_with("--windows="):measure_windows=clampi(int(arg.trim_prefix("--windows=")),1,2)
  elif arg.begins_with("--diagnostic="):diagnostic=arg.trim_prefix("--diagnostic=")
  elif arg=="--desktop":desktop=true
 DirAccess.make_dir_recursive_absolute(output)
 if DisplayServer.get_name()=="headless": quit(77);return
 root.show()
 root.grab_focus()
 var focus_wait:=Time.get_ticks_msec()
 while not desktop and not FileAccess.file_exists(output.path_join("focus-ready")):
  if Time.get_ticks_msec()-focus_wait>30000: push_error("Benchmark never gained Gamescope focus");quit(3);return
  await create_timer(.05).timeout
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
 root.size=Vector2i(1920,1080) if desktop else Vector2i(1280,800)
 if desktop:
  root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
  root.content_scale_size=Vector2i(1920,1080)
  root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
 load("res://ui/display_prefs.gd").set_vsync(false)
 load("res://ui/display_prefs.gd").set_frame_limit(60)
 load("res://world/env.gd").save_quality(quality)
 load("res://ui/display_prefs.gd").write("render_resolution",resolution)
 load("res://player/feel_prefs.gd").set_first_person(false)
 load("res://player/feel_prefs.gd").set_reduce_motion(false)
 var perf: Node=root.get_node("PerfTelemetry");perf_node=perf;perf.on_frame=frame
 RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host
 await process_frame;await process_frame
 seed(8201)
 host.begin_party();party=host.competitive_party()
 if diagnostic=="fixed_ground":party._modules["res://party/ground_shootout.gd"]=load(output.get_base_dir().path_join("ground_shootout.gd")).new(party)
 var cards: Array=[{"type":"human","id":"1"}]
 while cards.size()<count:cards.append({"type":"bot","difficulty":"normal"})
 var config: Dictionary={"format":"practice","season":"summer","duration":120,"participants":cards,"arena_camera":camera_mode}
 report={"quality":quality,"resolution":resolution,"participants":count,"renderer":RenderingServer.get_current_rendering_method(),"version":ProjectSettings.get_setting("application/config/version"),"engine":Engine.get_version_info().string,"cases":[],"reduce_motion":load("res://player/feel_prefs.gd").reduce_motion(),"autopilot":"ordinary local Player movement and trigger actions; shipped cover navigation goals; four humans and two CPUs"}
 report.first_person=false
 report.measure_windows=measure_windows;report.camera_requested=camera_mode;report.diagnostic=diagnostic;report.requested_views=requested_views;report.desktop=desktop
 report.physics_hz=Engine.physics_ticks_per_second;report.physics_interpolation=physics_interpolation
 report.physical_note="Eleven persistent dynamic bodies and ten joints per rider, sampled every0.5s; no body/world processing is disabled. Foam Tag uses ordinary movement/fire inputs and shipped cover navigation."
 report.corrected_input_note="Every ordinary local Player uses its real _act() action namespace; motion, unique maps, drawn views, active phase and1280x800 screenshots are checked. Every measurement uses autumn17:00, four ordinary local Players and two CPUs unless --views says otherwise."
 var began:=Time.get_ticks_msec()
 _load_started_us=Time.get_ticks_usec();_tracing_load=true
 node_added.connect(load_child_added)
 print("B82_LOADING_BEGIN kind=",kind," at=",began)
 var started: bool=await host.launch_party(kind,course,config)
 _tracing_load=false
 node_added.disconnect(load_child_added)
 capture_load_trace()
 report.load_ms=Time.get_ticks_msec()-began
 report.ready=started and host.world_ready and host.me()!=null and party.state.get("phase","")=="countdown"
 print("B82_LOADING_END ",JSON.stringify({"load_ms":report.load_ms,"ready":report.ready,"nodes":get_node_count()}))
 print("B83_LOAD_TRACE ",JSON.stringify({"world_stage_ms":report.get("world_stage_ms",{}),"direct_main_children":report.load_direct_main_children}))
 save_report()
 if not report.ready: quit(2);return
 report.full_terrain=is_instance_valid(host.get_node("World").terrain) and is_instance_valid(host.get_node("World").terrain.t3d)
 if not report.full_terrain:report.failure="Native Terrain3D missing";save_report();quit(2);return
 party.stop_round()
 for _frame in 3:await process_frame
 while host.local_riders().size()<requested_views:
  assert(not host.local_coop().join(70+host.local_riders().size(),0).is_empty())
  await process_frame
 var crew: Array=[]
 for rider in host.local_riders():crew.append({"type":"human","id":party._id(rider)})
 while crew.size()<count:crew.append({"type":"bot","difficulty":"normal"})
 config.participants=crew;seed(8901)
 assert(party.start_round(kind,course,config))
 while party.state.get("phase","")=="countdown":await process_frame
 apply_diagnostic()
 report.scene_inventory=scene_inventory()
 await measure("controlled-%d-views-first-20s"%requested_views,20.0)
 if report.has("failure"):return
 if measure_windows>1:
  await measure("controlled-%d-views-steady-20s"%requested_views,20.0)
  if report.has("failure"):return
 report.completed=true
 save_report()
 print("B90_PROFILE_COMPLETE ",output)
 for action_name in pilot_actions:
  if InputMap.has_action(action_name):Input.action_release(action_name)
 party.stop_round();perf.on_frame=Callable()
 host.queue_free()
 for _n in 8:await process_frame
 quit(0)
