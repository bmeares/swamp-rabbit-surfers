extends "res://../tools/check_b81_party_ui.gd"
# b93 round flow: results MVP callouts (pure + hub hook), shorter dead air
# between Party Games events, and the double-points finale in the Cup ledger.
const AWARDS=preload("res://party/round_awards.gd")
const CUP=preload("res://party/greenville_cup.gd")
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("FLOW93 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 var roster:={"a":{"goals":2,"saves":0,"tackles":1},"b":{"goals":2,"saves":3,"tackles":4},"c":{"goals":0,"saves":0,"tackles":5,"tackled":2},"d":{"goals":NAN,"saves":"x"}}
 var awards: Array=AWARDS.compute("soccer",roster)
 check(awards.size()==3 and awards[0].id=="a" and awards[0].title=="Golden Boot" and awards[1].id=="b" and awards[1].title=="Brick Wall" and awards[2].id=="c" and awards[2].title=="Crunch Time","callouts pick distinct riders in priority order with a stable tie-break",awards)
 check(AWARDS.compute("soccer",{"a":{"goals":0}}).is_empty() and AWARDS.compute("unknown",roster).is_empty(),"zero stats and unknown kinds give no callouts")
 check(AWARDS.compute("platform_climb",{"x":{"stomp_hits":2,"air_bumps":9},"y":{"air_bumps":3}})[0].title=="Stomp Star","Bounce Bump names the stomp star first")
 var lines: Array=AWARDS.lines(awards,func(id):return "Rider "+id)
 check(lines.size()==3 and str(lines[0]).begins_with("★ Golden Boot · Rider a · 2 goals"),"callout lines read as one short sentence each",lines)
 check(AWARDS.lines("junk",Callable()).is_empty(),"malformed snapshots render nothing")
 # Hub: _finish stores callouts; the results HUD shows them under the score.
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(2)
 var crew: Array=[{"type":"human","id":"1"},{"type":"human","id":"local2"}]
 check(party.start_round("soccer","unity",{"format":"cup","participants":crew}),"Party Games series starts")
 freeze();party.state.phase="playing";party._prepare();freeze()
 party.state.roster["1"].goals=3;party.state.roster["local2"].tackles=2
 party._finish()
 check(party.state.phase=="results" and party.state.fun_awards.size()==2 and party.state.fun_awards[0].id=="1","host stores the event's MVP callouts in the snapshot",party.state.fun_awards)
 check(is_equal_approx(float(party.state.next_in),party.RESULTS_SECONDS) and party.RESULTS_SECONDS<=6.0,"results hold is at most six seconds")
 # Ported from the archived check_b81_party_flow: bounded awards, and a repeated finish cannot double Cup points.
 var awarded: Array=party.state.fun_awards
 check(awarded.size()<=3 and awarded.all(func(award):return party.state.roster.has(str(award.id)) and int(award.value)>0),"results show at most three earned callouts for riders in this round")
 var once: Dictionary=party.state.cup.duplicate(true);party._finish()
 check(party.state.cup==once and CUP.normalized(party.state.cup).events.size()==1,"a duplicate finish cannot double Cup points",party.state.cup)
 party._hud_text()
 check(party._label.text.contains("★ Golden Boot") and party._label.text.split("\n")[1].begins_with("★"),"results card shows callouts right under the score",party._label.text)
 check(party.advance_stage(),"host advances to the next event")
 check(party.state.phase=="countdown" and is_equal_approx(float(party.state.countdown),party.CONTINUE_COUNTDOWN) and party.CONTINUE_COUNTDOWN<3.0,"later events use the shorter countdown")
 # Finale: the last event (the Duck Derby, fifth) counts double and is announced on the results card.
 var cup: Dictionary=CUP.fresh({})
 for id in ["7:z","8:a","9:b"]:cup=CUP.award(cup,id,[1,0])
 party.state.cup=cup;party.state.phase="playing";party._finish();party._hud_text()
 check(CUP.finale_next(party.state.cup) and party._label.text.contains("FINALE x2"),"after four events the results card announces the double-points finale",party._label.text)
 await clear()
 print("FLOW93_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
