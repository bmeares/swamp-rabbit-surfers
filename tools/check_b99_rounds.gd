extends SceneTree
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("ROUNDS99 ","PASS " if ok else "FAIL ",label)
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 var fixture: Script=load("res://../tools/party_bots_fixture.gd")
 var main: Node=fixture.World.new();main.name="Main";root.add_child(main)
 var people: Array=[]
 for index in range(1,13):
  var rider: Node=fixture.Human.new();rider.name="1" if index==1 else "local%d" % index;rider.coop_index=0 if index==1 else index;main.players.add_child(rider)
  people.append({"type":"human","id":rider.name})
 var party: Node=load("res://party/competition.gd").new();party.main=main;main.party=party;main.add_child(party);party.set_physics_process(false)
 for kind in party.CIRCUIT:
  var started: bool=party.start_round(kind,"falls" if kind=="duck_derby" else "unity",{"format":"practice","arena_camera":"shared","participants":people})
  check(started and party.state.roster.size()==12 and party.state.spectators.is_empty(),"%s starts with 12 active humans, no unintended spectators" % kind)
  if started:
   party.state.phase="playing";party._prepare()
   check(party.state.roster.size()==12 and party._riders().size()==12,"%s preparation keeps every local rider" % kind)
  party.stop_round()
 check(party.start_round("soccer","unity",{"format":"cup","participants":people}) and party.state.get("cup",{}).get("assignments",{}).size()==12,"Party Games Cup assigns every one of 12 active riders")
 party.stop_round();main.free();await process_frame;await process_frame
 print("ROUNDS99 RESULT checks=",checks," failures=",failures)
 quit(0 if failures==0 else 1)
