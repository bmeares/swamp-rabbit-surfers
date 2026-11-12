extends "res://../tools/check_b81_party_ui.gd"
func check(value: bool,label: String,detail: Variant=""):
 checks+=1;print("SOCCER_UI88 ","PASS " if value else "FAIL ",label," "+str(detail) if not value else "")
 if not value:failures+=1
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 check(party.start_round("soccer","unity",{"format":"practice","participants":crew}),"six local kick controls start real round")
 freeze();party.state.phase="playing";party._prepare();freeze();party.state.elapsed=10;party._clock=10
 var game: RefCounted=party._game_module();var cue: Control=party._world.find_child("SoccerCharge",true,false)
 check(is_instance_valid(cue) and cue.get_parent().layer==5,"quiet charge cue belongs to the round and stays below ordinary HUD")
 for id: String in party.state.roster:game.action(id,"use")
 party.state.elapsed+=.4
 for size: Vector2i in [Vector2i(1280,800),Vector2i(390,844),Vector2i(844,390),Vector2i(640,360)]:
  root.size=size;await frames(2);cue._process(.016)
  var entries: Array=cue.entries();var fits:=entries.size()==6;var overlaps:=false
  for i in entries.size():
   fits=fits and root.get_visible_rect().encloses(entries[i].rect)
   for j in range(i+1,entries.size()):overlaps=overlaps or entries[i].rect.intersects(entries[j].rect)
  check(cue.visible and fits and not overlaps,str(size)+" six charge cues fit without overlapping each other")
  check(entries.all(func(entry):return entry.label=="LOW PASS" and entry.charge>.45 and entry.charge<.55),str(size)+" local cues reflect each player's real host charge")
 game.cancel_charges("local2")
 check(not game.charge_info("local2").active and game.charge_info("1").active and cue.entries().size()==5,"one player's modal cancel preserves every other held kick")
 party.state.circuit_paused=true;cue._process(.016)
 check(not cue.visible,"paused round hides charge cues")
 party.state.circuit_paused=false;game.cancel_charges();cue._process(.016)
 check(cue.entries().is_empty(),"round-wide cancellation clears all unfinished kicks")
 var weak: WeakRef=weakref(cue);party.stop_round();await frames(2)
 check(weak.get_ref()==null,"leaving the round frees its charge visual")
 await clear();print("SOCCER_UI88_RESULT checks=",checks," failures=",failures);quit(1 if failures else 0)
