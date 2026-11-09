extends "res://../tools/check_b81_launch_off.gd"
var output:="/tmp/srs-fort-visual"
var view_cam: Camera3D
func run():
 if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/"):quit(2);return
 if DisplayServer.get_name()=="headless":quit(77);return
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
 DirAccess.make_dir_recursive_absolute(output)
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fx=load("res://../tools/party_bots_fixture.gd")
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 for count in [2,6]:
  await setup(count)
  var game: RefCounted=party._game_module().baseball()
  var stage: Node3D=load("res://assets/v2/landmarks/fluor_field.glb").instantiate();stage.transform=game.field;main.add_child(stage)
  var lawn:=MeshInstance3D.new();var plane:=PlaneMesh.new();plane.size=Vector2(150,150);lawn.mesh=plane;lawn.position=game.field.origin-Vector3.UP*.01
  var material:=StandardMaterial3D.new();material.albedo_color=Color("579044");lawn.material_override=material;main.add_child(lawn)
  var environment:=WorldEnvironment.new();var sky:=Environment.new();sky.background_mode=Environment.BG_COLOR;sky.background_color=Color("93bdd2");sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;sky.ambient_light_color=Color("e4f1fc");sky.ambient_light_energy=.65;environment.environment=sky;main.add_child(environment)
  var light:=DirectionalLight3D.new();light.rotation_degrees=Vector3(-55,-35,0);light.light_energy=1.1;main.add_child(light)
  view_cam=Camera3D.new();view_cam.fov=50;main.add_child(view_cam);view_cam.global_position=game.field*Vector3(0,23,46);view_cam.look_at(game.field*Vector3(0,1,18),Vector3.UP);view_cam.current=true
  for rider in main.local_riders():
   rider.cam=view_cam
   var forward: Vector3=game.forward(game.team_of(party._id(rider)));var aim: Vector3=forward*cos(deg_to_rad(12))-Vector3.UP*sin(deg_to_rad(12))
   rider.cam_xf=Transform3D(Basis.looking_at(aim,Vector3.UP),rider.position+Vector3.UP*3)
  party.state.countdown=0;party.state.remaining=90
  party._hud.visible=true;party._label.visible=true;party._hud_text()
  for i in 6:await process_frame
  await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png(output.path_join("fort-%d-ready.png"%count))
  # Normal admitted swings, physical wrist contacts, flight, cover and reactions.
  for row in party.state.roster.values():row.bot=true
  for frame in 180:
   party.state.elapsed=frame/60.0;party._clock=party.state.elapsed
   party.toybox().tick(1.0/60,party._riders())
   for id in party.state.roster:game.bot_goal(id,party._riders()[id])
   game.tick(1.0/60,party._riders());party._hud_text()
   if frame==95 or frame==145:
    await RenderingServer.frame_post_draw;root.get_texture().get_image().save_png(output.path_join("fort-%d-%s.png"%[count,"flight" if frame==95 else "impact"]))
   await physics_frame
  FileAccess.open(output.path_join("fort-%d.json"%count),FileAccess.WRITE).store_string(JSON.stringify({"seats":count,"launches":party.state.longball.launch_seq,"fort_hits":party.state.longball.fort_seq,"tags":party.state.longball.tag_seq,"score":party.state.longball.totals,"balls":game.ball_ids.size(),"bodies":party.toybox()._bodies.size()},"  "))
  if count==6:
   party._hud.hide()
   await RenderingServer.frame_post_draw
   var preview:=root.get_texture().get_image().get_region(Rect2i(0,40,1280,720));preview.resize(640,360,Image.INTERPOLATE_LANCZOS)
   preview.save_png(output.path_join("baseball-preview.png"))
  await clear()
 quit()
