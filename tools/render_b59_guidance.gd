extends "res://../tools/render_b57_party_camera.gd"
func capture(label: String):
 await frames(20)
 await super.capture(label)
func size_window():
 DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
 root.mode=Window.MODE_WINDOWED; root.size=Vector2i(1280,800)
 DisplayServer.window_set_size(Vector2i(1280,800))
func run():
 if DisplayServer.get_name()=="headless": quit(1); return
 shots="/tmp/srs-b59-guidance"
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="): shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false)
 load("res://world/env.gd").save_quality("High")
 host=load("res://main.tscn").instantiate(); root.add_child(host); current_scene=host
 await frames(); host._offline(); await frames(); size_window()
 if host.menus.title_ui: host.menus.hide_title()
 root.disable_3d=false; host.get_node("World").visible=true
 host.env.set_hour(14.5); host.env.frozen=true; host.env.set_render_resolution("Auto")
 if host.cutscenes: host.cutscenes.set_process(false)
 party=host.competitive_party(); freeze()
 start("jetpack_race")
 var human: Node=host.me()
 party.state.phase="countdown"; party._prepare()
 var launch_y: float=human.global_position.y
 for tick in 60: human._physics_process_body(1.0/60)
 check(is_equal_approx(human.global_position.y,launch_y),"real flight drive holds launch altitude during countdown")
 party.state.phase="playing"; party._prepare(); follow(human)
 var begin:=Time.get_ticks_msec()
 while Time.get_ticks_msec()-begin<20000:
  await frames(2)
  if host.get_node("World").ring_progress(Vector2(human.position.x,human.position.z),100,true)>=.999 and Time.get_ticks_msec()-begin>4000: break
 size_window(); await capture("flight-first-ring")
 check((party.rings[0]-human.position).dot(-human.global_basis.z)>10,"first ring faces rider ahead")
 party.state.roster["1"].ring=4; party._hud_text()
 await capture("flight-offscreen-next")
 party.stop_round()
 host.local_coop().join(77,0); await frames()
 start("jetpack_race"); party.set_camera_view("split")
 for rider in host.local_riders(): follow(rider)
 host.coop._mirror_p1(); host.coop._layout()
 var humans: Array=host.local_riders()
 party.state.roster[party._id(humans[1])].ring=3
 party._hud_text(); size_window(); await capture("flight-split-different-rings")
 check(host.coop.split_active() and root.get_texture().get_size()==Vector2(1280,800),"two distinct ring guides in actual Deck-size split views")
 party.stop_round(); host.coop.leave_all(); await frames()
 start("crown_chase")
 human=host.me(); human.global_position=host.ground(Vector2(-950,-455))
 party.state.playground.holder=party._id(human); party._game_module().sync_visuals()
 for label in party.find_children("Participant_*","Label3D",true,false): label.visible=false
 var close:=Camera3D.new(); host.add_child(close)
 close.global_position=human.global_position+Vector3(2.3,2.0,3.3)
 close.look_at(human.global_position+Vector3.UP*1.25); close.make_current()
 size_window(); await capture("crown-head-fit")
 print("B59_GUIDANCE_CAPTURE framebuffer=",root.get_texture().get_size()," failures=",failures)
 party.stop_round(); host.queue_free(); await frames(); quit(failures)
