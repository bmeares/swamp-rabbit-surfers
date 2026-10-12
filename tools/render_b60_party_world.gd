extends "res://../tools/render_b57_party_camera.gd"
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots="/tmp/srs-b60-world"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); await frames()
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
 DisplayServer.window_set_size(root.size)
 if host.menus.title_ui: host.menus.hide_title()
 root.disable_3d=false; host.get_node("World").visible=true
 host.env.set_hour(14.5); host.env.frozen=true; host.env.set_render_resolution("Auto")
 if host.cutscenes: host.cutscenes.set_process(false)
 party=host.competitive_party(); freeze()
 load("res://ui/input_prompts.gd").last_device="pad"
 start("shootout")
 var human: Node=host.me()
 follow(human)
 var begin:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-begin<20000:
  await frames(2)
  if host.get_node("World").ring_progress(Vector2(human.position.x,human.position.z),100,true)>=.999 and Time.get_ticks_msec()-begin>4000: break
 party.state.elapsed=0.0; party._hud_text()
 await capture("shootout-intro")
 party.state.elapsed=5.0; party._hud_text()
 await capture("shootout-play")
 party.state.remaining=7.0; party._hud_text()
 await capture("shootout-last-seven")
 party.state.roster[party._id(human)].points=9
 party._finish(); party._show_result_controls()
 await create_timer(0.5).timeout
 await capture("round-winner")
 party.stop_round()
 start("ctf")
 human=host.me()
 human.mode="walk"
 human.speed=4.8
 human.global_position=host.ground(Vector2(-950,-455))
 var id: String=party._id(human)
 var team:=int(party.state.roster[id].team)
 party.state.team_game.flags[1-team].carrier=id
 party.state.team_game.flags[1-team].home=false
 party._game_module().sync_visuals()
 party.state.elapsed=5.0; party._hud_text()
 var close:=Camera3D.new(); host.add_child(close)
 close.global_position=human.global_position+Vector3(3.7,2.3,4.8)
 close.look_at(human.global_position+Vector3.UP*1.2); close.make_current()
 await frames(60)
 if human.rider_anim and human.rider_anim.has_animation("walk"):
  human.rider_anim.play("walk")
  human.rider_anim.seek(0.2,true)
  human.rider_anim.speed_scale=0.0
 party._game_module().sync_visuals()
 await capture("flag-carrier-side")
 party.state.team_game.flags[team].home=false
 party._hud_text()
 await capture("flag-carrier-return-needed")
 print("B60_WORLD_CAPTURE_DONE")
 party.stop_round(); host.queue_free(); await frames(); quit()
