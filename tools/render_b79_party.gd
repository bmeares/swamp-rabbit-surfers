extends "res://../tools/render_b57_party_camera.gd"
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots=ProjectSettings.globalize_path("res://../build/b79-review")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); await frames()
 if host.menus.title_ui: host.menus.hide_title()
 if host.cutscenes: host.cutscenes.set_process(false)
 root.disable_3d=false; host.get_node("World").visible=true
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 party=host.competitive_party(); host.set_physics_process(false)
 var original: Dictionary=host.env.state()
 var config:={"arena_camera":"shared","participants":[{"type":"human","id":"1"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"},{"type":"bot"}]}
 for scenario in [["crown_chase",1],["hot_potato",2],["delivery_disaster",3],["cart_race",4],["platform_climb",5],["bumper",6],["baseball",1],["soccer",1],["jetpack_race",1],["manhunt",1]]:
  var kind: String=scenario[0]
  party._stage_number=int(scenario[1])-1
  check(party.start_round(kind,"unity",config,true),kind+" native start")
  party.state.phase="playing"; party._prepare(); freeze()
  var player: Node3D=host.me()
  var module=party._game_module()
  var center:=Vector3(party.venue_center().x,party.venue_floor(),party.venue_center().y)
  if kind=="bumper": center=party.bumper_origin()
  elif kind=="platform_climb": center.y=module.floor_y
  elif kind in ["baseball","manhunt","jetpack_race","cart_race"]: center=player.global_position
  var camera:=Camera3D.new(); host.add_child(camera); camera.fov=64; camera.far=3000
  var offset:=Vector3(51,48,66)
  if kind in ["baseball","manhunt","jetpack_race","cart_race"]: offset=Vector3(9,8,14)
  elif kind=="hot_potato": offset=Vector3(63,39,69)
  elif kind=="platform_climb": offset=Vector3(65,48,76)
  camera.position=center+offset; camera.look_at(center+Vector3.UP*3); camera.make_current()
  party._hud_text()
  if kind=="baseball":
   party._action("1","use"); module.tick(.12,party._riders())
  await frames(12)
  check(camera.get_world_3d()!=null,kind+" native renderer has shared world")
  await capture(kind)
  party._hud.hide(); await frames(3)
  await RenderingServer.frame_post_draw
  var preview: Image=root.get_texture().get_image(); preview.resize(640,400,Image.INTERPOLATE_LANCZOS); preview.save_png(shots.path_join(kind+"-preview.png"))
  party._hud.show()
  # Real play, with no artificial repositioning, proves props and characters stay finite.
  for rider in party._riders().values(): rider.set_physics_process(true)
  party.set_physics_process(true)
  for i in 90: await physics_frame
  freeze()
  for id in party._riders(): check(party._riders()[id].global_position.is_finite(),kind+" moving rider "+id)
  await capture(kind+"-live")
  camera.position=player.global_position+Vector3(6,4,9); camera.look_at(player.global_position+Vector3.UP)
  await capture(kind+"-close")
  print("B79_NATIVE_POSE ",kind," at=",player.global_position," visual=",player.visual.global_position," visible=",player.visual.is_visible_in_tree())
  camera.free(); party.stop_round(); await frames(3)
  check(host.env.season==original.season and absf(host.env.hour-float(original.hour))<.04,"restored clock "+kind)
 party.open_menu(); await capture("lobby"); party._close_menu()
 print("B79_NATIVE_RESULT failures=",failures)
 host.queue_free(); await frames(4); quit(failures)
