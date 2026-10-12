extends "res://../tools/render_party_ui.gd"
# Native compact Party HUD / winner presentation evidence on Deck and split panes.
func _initialize(): call_deferred("b60_run")
func b60_run():
 for arg in OS.get_cmdline_user_args():
  if arg.begins_with("--out="): out=arg.trim_prefix("--out=")
 if out=="": out="/tmp/srs-b60-hud"
 DirAccess.make_dir_recursive_absolute(out)
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var host:=Fixture.new()
 root.add_child(host)
 host.menus=load("res://ui/menus.gd").new()
 var rider:=Rider.new(); rider.name="1"; host.players.add_child(rider)
 var party:=PARTY.new(); party.main=host; host.add_child(party); party.set_physics_process(false)
 load("res://ui/input_prompts.gd").last_device="pad"
 for size_name in ["Standard","Large","Larger"]:
  root.size=Vector2i(1280,800)
  DisplayServer.window_set_size(root.size)
  capture_size=root.size
  load("res://ui/ui_size.gd").apply(root,size_name)
  await settle()
  party.start_round("shootout","falls",{"circuit_rounds":6})
  party._hud_text()
  await capture("deck_countdown_"+size_name)
  party.state.phase="playing"
  party.state.elapsed=0.0
  party._hud_text()
  await capture("deck_go_"+size_name)
  party.state.elapsed=1.0
  party._hud_text()
  await capture("deck_intro_"+size_name)
  party.state.elapsed=5.0
  party._hud_text()
  await capture("deck_play_"+size_name)
  party.state.remaining=7.0
  party._hud_text()
  await capture("deck_urgent_"+size_name)
  party.state.roster["1"].points=9
  party._finish()
  party._show_result_controls()
  await create_timer(0.4).timeout
  party._hud_text()
  await capture("deck_winner_"+size_name)
  party.stop_round()
  party.start_round("ctf","falls",{})
  party.state.phase="playing"; party.state.elapsed=5.0
  var team:=int(party.state.roster["1"].team)
  party.state.team_game.flags[1-team].carrier="1"
  party._hud_text()
  await capture("deck_flag_carrier_"+size_name)
  party.state.team_game.flags[team].home=false
  party._hud_text()
  await capture("deck_flag_return_"+size_name)
  party.stop_round()
 for index in range(2,7):
  var human:=Rider.new(); human.name=str(index); human.coop_index=index; host.players.add_child(human)
 party.start_round("shootout")
 party.state.phase="playing"; party.state.elapsed=5.0
 party._hud_text()
 await capture("deck_split_six_Larger")
 party.stop_round()
 host.menus.free(); host.free()
 print("B60_HUD_CAPTURE_DONE ",captures.size())
 quit()
