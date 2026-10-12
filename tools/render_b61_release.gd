extends "res://../tools/render_b57_party_camera.gd"
func settle_at(at: Vector3):
 var start_time:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-start_time<18000:
  await frames(2)
  if host.get_node("World").ring_progress(Vector2(at.x,at.z),100,true)>=.999 and Time.get_ticks_msec()-start_time>4000: break
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots="/tmp/srs-b61-release"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); await frames()
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.size=Vector2i(1280,800); DisplayServer.window_set_size(root.size)
 if host.menus.title_ui: host.menus.hide_title()
 root.disable_3d=false; host.get_node("World").visible=true
 host.env.set_hour(14.5); host.env.frozen=true; host.env.set_render_resolution("Auto")
 if host.cutscenes: host.cutscenes.set_process(false)
 party=host.competitive_party(); freeze()
 load("res://ui/input_prompts.gd").last_device="pad"
 for kind in ["cornhole","balloon_pop","platform_climb","manhunt","bulldog","soccer"]:
  start(kind)
  var rider: Node3D=host.me()
  follow(rider); await settle_at(rider.global_position)
  party.state.elapsed=5.0; party._hud_text()
  if kind in ["manhunt","bulldog"]: party._game_module().sync_visuals()
  await capture(kind+"-play")
  if kind in party.FAIRGROUND:
   var module=party._game_module()
   var center: Vector3=host.ground(module.CENTER)
   var camera:=Camera3D.new(); host.add_child(camera)
   camera.fov=60
   camera.global_position=center+(Vector3(24,22,32) if kind=="platform_climb" else Vector3(17,13,22))
   camera.look_at(center+Vector3.UP*(15 if kind=="platform_climb" else 1.5)); camera.make_current()
   party._hud.visible=false
   var guidance: Node=party.get_node_or_null("RaceGuidance")
   if guidance: guidance.visible=false
   var tags: Array=host.find_children("Participant_*","Label3D",true,false)
   for tag in tags: tag.visible=false
   await capture(kind+"-preview")
   for tag in tags: tag.visible=true
   camera.free(); party._hud.visible=true
  party.stop_round()
 var human: Node3D=host.me()
 human.position=host.ground(Vector2(85,-280)); human.rotation.y=0
 human.set_physics_process(false); human.mode="bike"; follow(human)
 await settle_at(human.global_position)
 host.env.set_hour(23.0); host.env.set_process(false)
 await capture("night-improved")
 var environment: Environment=host.env.world_env.environment
 environment.ambient_light_color=Color(.14,.2,.42)
 environment.ambient_light_energy=.17*(1.0 if environment.sdfgi_enabled else 1.35)
 var illum: float=.5-.5*cos(host.env.moon_phase()*TAU)
 host.env.moon.light_energy=.06+.14*illum
 await capture("night-previous-lighting")
 host.env._update()
 print("B61_NATIVE_DONE framebuffer=",root.get_texture().get_size()," failures=",failures)
 host.queue_free(); await frames(); quit(failures)
