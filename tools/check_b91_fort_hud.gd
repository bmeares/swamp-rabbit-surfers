extends "res://../tools/check_b81_party_ui.gd"
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 check(party.start_round("baseball","unity",{"format":"practice","participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}),"Fort Fight starts actual two-local game")
 freeze();party.state.phase="playing";party.state.remaining=90;party._prepare();freeze()
 var previous_key: Array=[]
 for ball_phase in ["ready","flight","return"]:
  for target: Dictionary in party.state.longball.teams.values():target.phase=ball_phase;target.return_at=1
  party._hud_text();await frames(2)
  check(party._hud_gauge_key!=previous_key,"ball state schedules an actual gauge redraw for "+ball_phase)
  previous_key=party._hud_gauge_key.duplicate()
  check(party._play_clock.text=="90s","match clock remains90s while the ball is "+ball_phase,party._play_clock.text)
  check(party._label.text.contains("points") and not party._label.text.contains(" ft"),"score uses team points while the ball is "+ball_phase,party._label.text)
  check(party._play_controls.entries.any(func(entry):return entry[1]=="Swing"),"swing hint stays available while the ball is "+ball_phase)
 # b93 roles: the strip shows fort health always and the heat gauge when mounted.
 var game: RefCounted=party._game_module().baseball();var me: Node3D=main.me();var own: int=game.team_of("1")
 for target: Dictionary in party.state.longball.teams.values():target.phase="ready"
 party._hud_text();await frames(2)
 check(int(party._launch_gauge.info.fort_left)==10 and int(party._launch_gauge.info.fort_total)==10,"gauge shows your fort's 10 standing blocks")
 check(party._play_controls.entries.any(func(entry):return entry[1]=="Turret") and party._play_controls.entries.any(func(entry):return entry[1]=="Dodge"),"controls name the turret and the dodge roll")
 me.global_position=game.turret.mount_point(own);me.knock_t=0;me.party_locked=false
 check(game.turret.mount("1"),"P1 mounts the team turret")
 party.state.longball.turrets[str(own)].heat=.6;party._hud_text();await frames(2)
 check(party._launch_gauge.info.mounted and is_equal_approx(float(party._launch_gauge.info.heat),.6),"mounted seat sees the turret heat gauge")
 check(party.rider_status(me).contains("Hold Swing to fire"),"mounted seat gets the one-line gunner hint",party.rider_status(me))
 await clear();print("FORT_HUD91_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
