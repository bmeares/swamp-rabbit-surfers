extends "res://../tools/check_b81_party_ui.gd"
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd")
 await setup(2)
 var save: Dictionary=main.save.duplicate(true)
 var config: Dictionary={"format":"cup","warmup":true,"participants":[{"type":"human","id":"1"},{"type":"human","id":"local2"}]}
 check(party.start_round("soccer","unity",config),"warmup constructs the selected real venue")
 party._prepare();await frames()
 check(party.state.config.warmup and party.state.countdown<1,"optional warmup starts immediately")
 party._physics_process(.2);party._prepare()
 check(party.state.phase=="playing" and not main.me().party_locked,"warmup uses ordinary unlocked player controls")
 party.state.team_game.scores=[4,1]
 var round_id: int=party.state.round
 party._finish();await frames()
 check(party.state.phase=="countdown" and party.state.round>round_id and party.state.config.warmup,"finished training restarts without result ceremony")
 check(party.state.cup.events.is_empty() and party.scores.is_empty(),"practice goals cannot award series points")
 party._physics_process(.2);party._prepare()
 var coach: Control=party._hud.get_node("WarmupCoach")
 coach._process(0)
 check(coach.showing(),"training coach is visible in ordinary active play")
 await frames(8)
 coach._process(0)
 check(coach.card.size.y<250 and root.get_visible_rect().grow(1).encloses(coach.card.get_global_rect()),"wrapped hands-on coach settles into a compact on-screen panel")
 coach.begin_match();await frames()
 check(not party.state.config.warmup and party.state.phase=="countdown" and party.state.countdown==3,"start match creates a fresh fair countdown")
 check(party.state.team_game.scores==[0,0] and party.state.cup.events.is_empty(),"both teams and series begin at zero")
 check(party.state.config.format=="cup" and party.state.config.participants.size()==2,"start retains chosen format and crew")
 check(not coach.showing(),"training overlay leaves competitive play")
 check(not load("res://party/session_config.gd").read_saved().config.get("warmup",false),"warmup is never remembered as the next match default")
 party.stop_round();check(main.save==save,"Story state remains unchanged after training and match")
 main.queue_free();await frames()
 print("B88_WARMUP RESULT ",checks," checks ",failures," failures")
 quit(1 if failures else 0)
