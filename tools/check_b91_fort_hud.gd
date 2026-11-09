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
 await clear();print("FORT_HUD91_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
