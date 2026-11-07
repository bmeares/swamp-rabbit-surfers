extends "res://../tools/render_greenville_cameras.gd"
# Focused native QA: real Fluor turf and physical bag flights, with settled render interpolation.
var launch_rows: Array=[]
func freeze():
 var poses: Array=[]
 if is_instance_valid(party):
  for body in party.toybox()._bodies.values():
   if is_instance_valid(body): poses.append({"body":body,"pose":body.transform,"velocity":body.linear_velocity,"angular":body.angular_velocity})
 super.freeze()
 for row in poses:
  row.body.transform=row.pose;row.body.linear_velocity=row.velocity;row.body.angular_velocity=row.angular;row.body.reset_physics_interpolation()
func motion():
 party.set_physics_process(true);party.toybox().set_physics_process(true);party._arena_camera.set_physics_process(true)
 for body in party.toybox()._bodies.values():
  if is_instance_valid(body): party.toybox()._set_frozen(body,false);body.sleeping=false
 for rider in party._riders().values(): rider.set_physics_process(true)
 if is_instance_valid(party._bots): party._bots.set_physics_process(false)
func advance(seconds: float):
 motion()
 var until: float=float(party.state.elapsed)+seconds
 while float(party.state.elapsed)<until and party.state.phase=="playing": await physics_frame
 freeze()
func settle(requested: String):
 freeze();party.set_camera_view(requested);party._prepare()
 var game: RefCounted=party._game_module().baseball();game.sync_visuals()
 for body in party.toybox()._bodies.values():
  if is_instance_valid(body): body.reset_physics_interpolation()
 host.coop._process(0)
 for rider in host.local_riders():
  rider.reset_physics_interpolation();rider._cam_fresh=true;rider.remove_meta("party_launch_camera");rider._follow_cam(.25)
 party._arena_camera.sync()
 if party._arena_camera.enabled(): party._arena_camera.frame()
 host.coop._process(0);await frames(4)
 for rider in host.local_riders(): rider._follow_cam(.25);rider.cam.reset_physics_interpolation()
 if host.coop.split_active(): host.coop._mirror_p1()
 party._hud_text();await frames(5)
func bag_sight(camera: Camera3D,body: RigidBody3D) -> Dictionary:
 var exclude: Array[RID]=[]
 for actor in party._riders().values(): exclude.append(actor.get_rid())
 for prop in party.toybox()._bodies.values():
  if is_instance_valid(prop): exclude.append(prop.get_rid())
 var ray:=PhysicsRayQueryParameters3D.create(camera.global_position,body.global_position,1,exclude)
 var hit:=camera.get_world_3d().direct_space_state.intersect_ray(ray)
 var size:=camera.get_viewport().get_visible_rect().size
 var projected:=camera.unproject_position(body.global_position)
 var top:=camera.unproject_position(body.global_position+Vector3.UP*.85)
 var bottom:=camera.unproject_position(body.global_position-Vector3.UP*.85)
 var model: Node3D=body.get_node("LaunchBagModel")
 var result: Dictionary={"visible":visible_in(camera,body.global_position) and visible_in(camera,body.global_position+Vector3.UP*.7),"physical_clear":hit.is_empty(),"pixel_height":top.distance_to(bottom),"body":str(body.global_position),"render_body":str(body.get_global_transform_interpolated().origin),"camera":str(camera.global_position),"projected":str(projected),"size":str(size),"model_visible":model.is_visible_in_tree(),"meshes":model.find_children("*","MeshInstance3D",true,false).size(),"hit":str(hit)}
 return result
func phase_case(label: String,count: int,requested: String):
 await settle(requested)
 var game: RefCounted=party._game_module().baseball();var cameras:=local_views()
 var record: Dictionary={"case":label,"humans":count,"requested":requested,"split":host.coop.split_active(),"arena":party._arena_camera.enabled(),"fallback":party._arena_camera.fallback_reason,"global_phase":party.state.longball.phase,"clock":party._play_clock.text,"gauge":party._launch_gauge.visible,"hints":party._play_controls.entries,"views":[]}
 for index in count:
  var rider: Node3D=host.local_riders()[index];var id: String=party._id(rider)
  var camera: Camera3D=party._arena_camera.camera if party._arena_camera.enabled() else cameras[index].cam if host.coop.split_active() else rider.cam
  var body: RigidBody3D=party.toybox().body(game.bag_id(party.team_of(id)))
  var info: Dictionary=game.phase_info(id);var sight:=bag_sight(camera,body);sight.id=id;sight.target_phase=info.target_phase;sight.locked=rider.party_locked
  record.views.append(sight)
  check(sight.visible and sight.model_visible and sight.meshes>=8,label+" "+str(count)+" "+requested+" own bag rendered in view "+id)
  check(sight.physical_clear,label+" "+str(count)+" "+requested+" bag sightline clear "+id)
  check(float(sight.pixel_height)>=12 and camera.global_position.distance_to(body.global_position)<100,label+" "+str(count)+" "+requested+" readable projected bag size "+id)
  check(rider.party_locked==(info.target_phase in ["flight","landed"]),label+" lock matches own team's phase "+id)
  if info.target_phase in ["rally","launch"]:
   check(visible_in(camera,rider.global_position+Vector3.UP*1.2),label+" waiting batter remains visible "+id)
 var own_info: Dictionary=game.phase_info(party._id(host.me()))
 check(party._launch_gauge.visible==(own_info.target_phase in ["rally","launch"]),label+" power gauge follows own target phase")
 check(game.guidance_target(party._id(host.me())).is_empty(),label+" no dot covers the target")
 launch_rows.append(record)
 FileAccess.open(shots.path_join("launch-camera-evidence.json"),FileAccess.WRITE).store_string(JSON.stringify(launch_rows,"  "))
 await capture("launch-"+label+"-"+str(count)+"humans-"+requested)
func release(team: int):
 var game: RefCounted=party._game_module().baseball();var id: String=""
 for candidate in party.state.roster:
  if party.team_of(str(candidate))==team: id=str(candidate);break
 var target: Dictionary=game._team_row(team);target.power=100.0
 game._launch(id,party.toybox().body(game.bag_id(team)),1.0,float(party.state.elapsed))
func run():
 if not await boot(): quit(1);return
 for count in [1,6]:
  if not await humans(count): quit(1);return
  await begin_event("baseball")
  for requested in ["shared","split"]: await phase_case("rally",count,requested)
  party.state.longball.phase="launch";party.state.longball.phase_at=party.state.elapsed;party.state.longball.next_at=float(party.state.elapsed)+5.0
  var game: RefCounted=party._game_module().baseball()
  for team in 2: game._team_row(team).phase="launch"
  release(0);await advance(1.0)
  for requested in ["shared","split"]: await phase_case("mixed",count,requested)
  release(1);await advance(.75)
  for requested in ["shared","split"]: await phase_case("flight",count,requested)
  motion()
  var deadline:=Time.get_ticks_msec()+14000
  while Time.get_ticks_msec()<deadline and party.state.longball.phase!="result": await physics_frame
  freeze();check(party.state.longball.phase=="result","native bags physically land before result "+str(count))
  for requested in ["shared","split"]: await phase_case("landed",count,requested)
  if count==1:
   var body: RigidBody3D=party.toybox().body(game.bag_id(0));var label:=Label3D.new();label.text="Zoë 🐸";label.font_size=56;label.pixel_size=.018;label.billboard=BaseMaterial3D.BILLBOARD_ENABLED;label.no_depth_test=true;label.position=body.position+Vector3.UP*2.0;host.add_child(label)
   await capture("unicode-emoji-native");label.free()
  party.stop_round();await frames(3)
 print("LAUNCH_NATIVE81_RESULT checks=",launch_rows.size()," failures=",failures)
 party.stop_round();host.coop.leave_all();host.queue_free();await frames(5);quit(failures)
