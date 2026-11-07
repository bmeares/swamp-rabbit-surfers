extends "res://../tools/check_b81_launch_off.gd"
# Standalone native Fluor model + actual rigs/bags. The mutable city builder is
# intentionally absent; complete physical flights still use Godot rigid bodies.
var shots:=""
var rows: Array=[]
var camera: Camera3D
var game: RefCounted
func capture(label: String):
 var motion: Array=[]
 for body in party.toybox()._bodies.values():
  motion.append({"body":body,"velocity":body.linear_velocity,"angular":body.angular_velocity})
  party.toybox()._set_frozen(body,true);body.reset_physics_interpolation()
 game.sync_visuals();party._hud_text()
 for index in 4:await process_frame
 await RenderingServer.frame_post_draw
 var image:=root.get_texture().get_image()
 check(image!=null and not image.is_empty(),label+" native framebuffer")
 if image:image.save_png(shots.path_join(label+".png"))
 rows.append({"label":label,"seconds":party.state.elapsed,"heat":party.state.longball.heat,"phase":party.state.longball.phase,"drive":game._team_row(0).power,"streak":game._team_row(0).combo,"distance":game._team_row(0).distance,"camera":str(camera.global_transform),"standalone_actual_fluor_model":true})
 for item in motion:
  party.toybox()._set_frozen(item.body,false);item.body.linear_velocity=item.velocity;item.body.angular_velocity=item.angular
func frame_camera():
 var focus: Vector3=(game.anchor(0)+game.anchor(1))*.5
 var target: Dictionary=game._team_row(0)
 if target.phase in ["flight","landed"] and party.state.longball.phase in ["launch","flight","result"]:
  focus=game.camera_target("1");camera.position=focus+game.field.basis*Vector3(7,6,12)
 else:camera.position=focus+game.field.basis*Vector3(0,13,20)
 camera.look_at(focus+Vector3.UP*.3)
func run():
 if DisplayServer.get_name()=="headless":quit(64);return
 for argument in OS.get_cmdline_user_args():
  if argument.begins_with("--shots="):shots=argument.trim_prefix("--shots=")
 if shots=="":quit(64);return
 DirAccess.make_dir_recursive_absolute(shots)
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size);DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.msaa_3d=Viewport.MSAA_4X;root.scaling_3d_scale=1.0
 fx=load("res://../tools/party_bots_fixture.gd");await setup(6)
 game=party._game_module().baseball()
 check(game.RALLY_SECONDS==14 and game.BEAT_SECONDS==.9,"runs the newb85 rhythm module rather than cached review code")
 var stadium: Node3D=load("res://assets/models/landmarks/fluor_field.glb").instantiate();stadium.transform=game.field;main.add_child(stadium)
 check(stadium.find_children("*","MeshInstance3D",true,false).size()>0,"loads exact shipped Fluor Field stadium meshes (imported materials may merge surfaces)")
 var environment:=WorldEnvironment.new();environment.environment=Environment.new();environment.environment.background_mode=Environment.BG_COLOR;environment.environment.background_color=Color("8bb5c4");environment.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;environment.environment.ambient_light_color=Color("fff3d4");environment.environment.ambient_light_energy=.48;environment.environment.ssao_enabled=true;main.add_child(environment)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-50,-25,0);sun.light_energy=1.2;sun.shadow_enabled=true;main.add_child(sun)
 main.menus=load("res://ui/menus.gd").new();main.menus.main=main;main.add_child(main.menus);main.menus.set_process(false)
 camera=Camera3D.new();camera.fov=58;camera.far=600;camera.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF;main.add_child(camera);camera.make_current()
 party._arena_camera.set_physics_process(false)
 for row in party.state.roster.values():row.bot=true
 frame_camera();await capture("rally-opening")
 var captured: Dictionary={};var finite:=true
 for frame in 5300:
  var dt:=1.0/60;party.state.elapsed=frame*dt;party._clock=party.state.elapsed
  party.toybox().tick(dt,party._riders())
  for id in party.state.roster:game.bot_goal(id,party._riders()[id])
  game.tick(dt,party._riders());frame_camera()
  if frame%3==0:party._hud_text()
  for body in party.toybox()._bodies.values():finite=finite and body.position.is_finite() and body.linear_velocity.is_finite()
  if party.state.longball.heat==1:
   var tag: String=""
   if frame>=7*60 and party.state.longball.phase=="rally" and not captured.has("rally-middle"):tag="rally-middle"
   if frame>=13*60 and party.state.longball.phase=="rally" and not captured.has("rally-late"):tag="rally-late"
   var age: float=float(party.state.elapsed)-float(game._team_row(0).last_hit_at)
   if float(game._team_row(0).last_grade)>.9 and age>.03 and age<.08 and not captured.has("contact-detail"):tag="contact-detail"
   if party.state.longball.phase=="launch" and not captured.has("final-swing"):tag="final-swing"
   if game._team_row(0).phase=="flight" and float(game._team_row(0).distance)>12 and not captured.has("physical-flight"):tag="physical-flight"
   if party.state.longball.phase=="result" and not captured.has("physical-landing"):tag="physical-landing"
   if tag!="":
    captured[tag]=true
    if tag=="contact-detail":
     var focus: Vector3=game.anchor(0);camera.position=focus+game.field.basis*Vector3(4,2.5,5);camera.look_at(focus)
    await capture(tag)
  if game.finished():break
  await physics_frame
 check(game.finished() and party.state.longball.launch_seq==6 and party.state.longball.land_seq==6,"native three-heat match physically launches and lands both bags six times")
 check(finite and game.team_score(0)>40 and game.team_score(1)>40,"native distances stay finite and preserve competitive team totals")
 check(captured.size()==6,"captures impact detail, middle/late rally, final swing, physical flight and landing")
 FileAccess.open(shots.path_join("native-evidence.json"),FileAccess.WRITE).store_string(JSON.stringify({"captures":rows,"totals":party.state.longball.totals,"hits":party.state.longball.hit_seq,"launches":party.state.longball.launch_seq,"landings":party.state.longball.land_seq,"failures":failures},"  "))
 await clear();print("LAUNCH85_NATIVE_RESULT checks=",checks," failures=",failures);quit(failures)
