extends "res://../tools/check_b81_party_ui.gd"
var prompts: Script
var a11y: Script
func refresh():
 party._hud_text();await frames(2);party._hud_text()
func begin(kind: String):
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round(kind,"unity",{"format":"practice","participants":crew}),"cache fixture starts "+kind)
 freeze();party.state.phase="playing";party._prepare();await refresh()
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 prompts=load("res://ui/input_prompts.gd");a11y=load("res://ui/a11y_prefs.gd")
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6);await begin("soccer")
 var theme: Theme=party._label.theme
 for frame in 30:party._hud_text()
 check(party._label.theme==theme,"unchanged frames reuse the same Theme")
 check(not party._play_title.visible and not party._play_goal.visible,"cached playing HUD does not re-show countdown title or instructions")
 var other: Theme=party._party_theme(1.2)
 check(other!=theme and party._party_theme(1.2)==other,"density changes invalidate once and then reuse the new Theme")
 var saved_menus: Node=main.menus;var replacement=load("res://ui/menus.gd").new();replacement.main=main;main.add_child(replacement);replacement.set_process(false);main.menus=replacement
 check(party._party_theme(1.2)!=other,"replacing the menu/theme owner invalidates cached Theme")
 main.menus=saved_menus;replacement.free();await refresh()
 party.state.remaining=40.2;await refresh();check(party._play_clock.text=="41s","clock advances to the current visible second")
 party.state.remaining=39.9;await refresh();check(party._play_clock.text=="40s","clock keeps advancing through cached frames")
 party.state.team_game.scores=[2,1];await refresh();check("Blue 2" in party._label.text and "Gold 1" in party._label.text,"goal scores immediately invalidate HUD content")
 party.state.team_game.reset=1.0;party.state.team_game.notice="Blue goal";await refresh();check("GOAL · Blue goal" in party._label.text,"goal notice appears immediately")
 party.state.team_game.reset=0.0;await refresh();check("GOAL" not in party._label.text,"expired goal notice clears immediately")
 party.state.circuit_paused=true;await refresh();check("Host paused" in party._label.text,"host pause notice remains live")
 party.state.circuit_paused=false;await refresh();check("Host paused" not in party._label.text,"resume restores current score")
 party.state.phase="countdown";party.state.countdown=3.1;await refresh();check(party._play_clock.text=="START 4" and party._play_title.visible,"countdown reopens its title and clock")
 party.state.countdown=2.9;await refresh();check(party._play_clock.text=="START 3","countdown remains live")
 party.state.phase="playing";await refresh();check(not party._play_title.visible and not party._play_goal.visible,"playing hides countdown content after a cached transition")
 if not load("res://ui/touch_controls.gd").wanted():
  prompts.last_device="kb";await refresh();check(str(party._play_controls._rows[0].key).begins_with("Left click"),"keyboard device displays its kick binding")
  var rebound:=InputEventKey.new();rebound.physical_keycode=KEY_Z;a11y.bind("jump",rebound);await refresh()
  check("Z" in str(party._play_controls._rows[1].key),"rebinding updates an otherwise unchanged HUD immediately")
  a11y.reset_bindings();await refresh();check("Z" not in str(party._play_controls._rows[1].key),"resetting bindings clears the cached rebound hint")
  prompts.last_device="pad";await refresh();check(not str(party._play_controls._rows[0].key).begins_with("Left click"),"switching to a pad updates hints immediately")
 party.set_camera_view("split");await refresh();var split_area: Rect2=party.local_hud_area()
 check(split_area.size.x<root.size.x and split_area.grow(1).encloses(party._play_card.get_global_rect()),"switching to six split views recomputes HUD geometry")
 root.size=Vector2i(390,844);await refresh();check(party.local_hud_area().grow(1).encloses(party._play_card.get_global_rect()),"portrait resize recomputes the cached split geometry")
 root.size=Vector2i(1280,800);party.set_camera_view("shared");await refresh()
 party.stop_round();await begin("baseball")
 var game: RefCounted=party._game_module().baseball();var target: Dictionary=game._team_row(party.team_of("1"))
 target.power=37;target.combo=2;await refresh();check(party._launch_gauge.visible and party._launch_gauge.info.power==37 and party._launch_gauge.info.combo==2,"power and combo remain live while the HUD layout is cached")
 party.state.elapsed=20.1;party.state.longball.phase="launch";party.state.longball.phase_at=20.0;party.state.longball.next_at=25.0;target.phase="launch";await refresh()
 var timing: float=party._launch_gauge.info.timing;var clock: String=party._play_clock.text
 party.state.elapsed=20.2;await refresh();check(party._play_clock.text==clock and not is_equal_approx(timing,float(party._launch_gauge.info.timing)),"timing meter animates even when the visible countdown second is unchanged")
 target.phase="flight";await refresh();check(party._play_clock.text=="FLIGHT" and not party._launch_gauge.visible and party._play_controls.entries.is_empty(),"own launch hides inactive controls and shows FLIGHT immediately")
 target.phase="landed";target.distance=40;await refresh();check(party._play_clock.text=="LANDED" and not party._launch_gauge.visible,"landing remains current during the other team's launch window")
 party.state.longball.phase="rally";party.state.longball.next_at=32;target.phase="rally";target.power=0;await refresh()
 check(party._launch_gauge.visible and party._play_controls.entries.any(func(entry):return entry[1]=="Swing"),"next heat restores its gauge and Swing hint")
 party._finish();await refresh();check(party._result_card.visible and not party._play_card.visible,"results replace the playing HUD after cached frames")
 if load("res://ui/touch_controls.gd").wanted():
  root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1280,800);root.size=Vector2i(640,400);await frames(3)
  var physical:=root.get_final_transform().y.length();var scaled: Theme=party._party_theme(1.0)
  check(scaled.get_font_size("font_size","Label")*physical>=14,"physical scale changes retain the readable touch font floor")
  root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 await clear();print("PARTY_HUD_CACHE_RESULT checks=",checks," failures=",failures);quit(failures)
