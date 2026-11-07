extends "res://../tools/render_b81_party.gd"
func boot():
 shots=ProjectSettings.globalize_path("res://../build/b81-web-world")
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--shots="):shots=arg.trim_prefix("--shots=")
 DirAccess.make_dir_recursive_absolute(shots)
 load("res://ui/display_prefs.gd").write("fullscreen",false);load("res://world/env.gd").save_quality("Low");load("res://player/feel_prefs.gd").set_first_person(false)
 host=load("res://main.tscn").instantiate();root.add_child(host);current_scene=host;await frames();host._offline();host.party_session=true;await frames()
 if host.menus.title_ui:host.menus.hide_title()
 if host.cutscenes:host.cutscenes.set_process(false)
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);root.size=Vector2i(1280,800);DisplayServer.window_set_size(root.size)
 root.disable_3d=false;host.get_node("World").visible=true;party=host.competitive_party();freeze();return true
func run():
 await boot();await humans(1);await begin_event("baseball");freeze_views();await capture("rally-whole-world")
 host.get_node("World").visible=false;await capture("rally-no-world");host.get_node("World").visible=true
 var game: RefCounted=party._game_module().baseball();var actor: Node3D=host.me();var row: Dictionary=party.state.roster[party._id(actor)]
 row.swing_at=party.state.elapsed;var pose: Node=actor.get_node("PartyBatSwing")
 for offset in [.05,.28,.45]:
  party.state.elapsed=float(row.swing_at)+offset;pose.sync(party.state.elapsed);await capture("swing-"+str(offset))
 print("WEB_WORLD_NATIVE_RESULT complete renderer=",RenderingServer.get_current_rendering_method())
 party.stop_round();host.queue_free();await frames(10);quit(0)
