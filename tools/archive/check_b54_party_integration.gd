extends "res://../tools/check_party.gd"
# ARCHIVED b93: starts the unreachable bumper kind and asserts ring-race pickups; see check_b93_round_flow, check_party (seven-kind self-test)
# Fast synthetic state fixture, isolated user dir; no world boot or persistent writes.
class CoopStub extends Node:
 var members: Array=[]
 func active() -> bool: return false
class VoteWorld extends World:
 var coop: Node
 func me() -> Node: return players.get_node("1")
func _initialize(): call_deferred("integration_run")
func integration_run():
 for child in root.get_children(): child.process_mode=Node.PROCESS_MODE_DISABLED
 var w:=VoteWorld.new()
 root.add_child(w)
 for i in range(1,7):
  var rider:=Rider.new()
  rider.name=str(i)
  rider.coop_index=i if i>1 else 0
  w.players.add_child(rider)
 w.coop=CoopStub.new()
 w.add_child(w.coop)
 for rider in w.local_riders():
  if rider.coop_index>0: w.coop.members.append({"device":75+rider.coop_index,"rider":rider})
 var party: Node=PARTY.new()
 party.main=w
 w.add_child(party)
 party.set_physics_process(false)
 var playlist: Array=[{"kind":"shootout","course":"falls"},{"kind":"race","course":"downtown"},{"kind":"bumper","course":"unity"}]
 var config: Dictionary=PARTY.normalized_config({"playlist":playlist,"course_vote":true})
 ok(config.circuit_rounds==3 and config.playlist==playlist,"three-stage custom cup preserves exact order and courses")
 ok(PARTY.normalized_config({"playlist":[{"kind":"invalid","course":"falls"},{"kind":"race","course":"bogus"}]}).playlist.is_empty(),"invalid playlist safely falls back")
 var long_list: Array=[]
 for i in 20: long_list.append({"kind":"race","course":"unity"})
 ok(PARTY.normalized_config({"playlist":long_list}).playlist.size()==16,"network playlist is bounded at sixteen stages")
 ok(party.start_round("bumper","unity",config) and party.state.kind=="shootout" and party.state.course=="falls","custom cup starts its first configured stage")
 party.state.phase="playing"
 party._finish()
 ok(party.state.vote_open and party.state.next_kind=="race" and party.state.scheduled_course=="downtown","upcoming race opens vote with playlist fallback")
 var round_id: int=party.state.round
 for rider in w.local_riders(): ok(party.vote_course(rider,"unity"),"each locally-owned rider can cast a ballot "+party._id(rider))
 var p2: Node=w.local_riders()[1]
 ok(party.vote_course(p2,"falls") and party.state.votes["local2"]=="falls" and party.state.votes.size()==6,"ballot changes replace one owned vote")
 ok(not party._cast_vote("local2","downtown",round_id,99),"remote sender cannot impersonate local pad rider")
 ok(not party._cast_vote("1","downtown",round_id-1,1),"stale stage ballot is rejected")
 ok(not party._cast_vote("missing","unity",round_id,1),"spectator cannot vote")
 ok(not party.vote_course(p2,"invalid"),"unknown course cannot vote")
 var pad:=InputEventJoypadButton.new()
 pad.device=77
 pad.pressed=true
 pad.button_index=JOY_BUTTON_DPAD_RIGHT
 party._input(pad)
 pad.button_index=JOY_BUTTON_A
 party._input(pad)
 ok(party.state.votes["local2"]=="unity" and party.state.votes["1"]=="unity","guest controller changes its own ballot without changing P1")
 var keyboard:=InputEventKey.new()
 keyboard.pressed=true
 keyboard.keycode=KEY_1
 party._input(keyboard)
 ok(party.state.votes["1"]=="falls" and party.state.votes["local2"]=="unity","keyboard ballot belongs only to P1")
 pad.device=999
 party._input(pad)
 ok(party.state.votes.size()==6,"unassigned controller cannot add a ballot")
 party.vote_course(w.me(),"unity")
 p2.set_multiplayer_authority(2)
 ok(not party.vote_course(p2,"falls") and party._cast_vote("local2","falls",round_id,2),"owned remote ballot accepted while local impersonation is rejected")
 p2.set_multiplayer_authority(1)
 party.vote_course(p2,"unity")
 party.open_menu()
 var deadline: float=party.state.next_in
 party._physics_process(10)
 ok(party.state.next_in==deadline and party.vote_course(p2,"downtown"),"explicit results pause holds deadline and allows ballot changes")
 party._close_menu()
 party.state.next_in=0
 ok(not party.vote_course(p2,"falls"),"deadline closes vote before stage advances")
 party.state.next_in=deadline
 ok(party.advance_stage() and party.state.kind=="race" and party.state.course=="unity" and party.state.stage_number==2,"host resolves six ballots and advances custom race")
 ok(not party.vote_course(p2,"falls"),"playing/countdown rejects previous ballots")
 party.state.phase="playing"
 party._finish()
 ok(not party.state.vote_open and party.state.next_kind=="bumper","non-race upcoming stage omits vote")
 party.advance_stage()
 party.state.phase="playing"
 party._finish()
 ok(party.state.cup_complete and party.state.stage_number==3 and not party.state.vote_open,"custom final podium remains and closes votes")
 ok(party.rematch() and party.state.kind=="shootout" and party.state.course=="falls" and party.state.stage_number==1 and party.scores.is_empty(),"restart preserves custom playlist and resets scores")
 party.stop_round()
 ok(PARTY.PLAYLIST.winner({"1":"falls","local2":"unity"},{"1":{},"local2":{}},"downtown")=="falls","unscheduled tie uses canonical course order")
 ok(PARTY.PLAYLIST.winner({"1":"falls","local2":"downtown","spectator":"falls"},{"1":{},"local2":{}},"downtown")=="downtown","scheduled tied course wins and spectators do not count")
 print("B54_PARTY_INTEGRATION ","PASS" if fails==0 else "FAIL")
 quit(0 if fails==0 else 1)
