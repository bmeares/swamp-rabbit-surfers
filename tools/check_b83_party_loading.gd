extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("PARTY_LOADING83 ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
func run():
 for node in root.find_children("*","Node",true,false):node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 var fixture=load("res://../tools/b83_party_loading_fixture.gd")
 for kind in ["soccer","baseball"]: # b93: trail_sprint is unreachable (dropped from this loop)
  var main=fixture.new();main.name="Main";root.add_child(main);current_scene=main
  var previous: Dictionary={"bucks":241,"free_play":false,"time":{"season":"fall","hour":6.75,"day":9,"frozen":false}};main.save=previous.duplicate(true);main._enter_party_session()
  var pending: Array=[];var cards: Array=[{"type":"human","id":"1"}]
  for index in range(2,7):pending.append({"index":index});cards.append({"type":"human","id":"local%d" % index})
  set_meta("coop_pending",pending)
  check(await main.launch_party(kind,"unity",{"format":"practice","season":"winter","participants":cards}),kind+" real Main launch prepares and commits successfully")
  main.party.set_physics_process(false)
  check(main.graphics_samples.size()==1,kind+" runs exactly one graphics preparation")
  var sample: Dictionary=main.graphics_samples[0]
  check(sample.prepared and sample.event_world and sample.roster==6 and sample.count==6,kind+" actual event and all six selected local seats exist before graphics")
  check(sample.cover and sample.frozen and sample.audio_silent,kind+" warmup starts covered with3D disabled, riders frozen and countdown audio silent")
  check(sample.same_state and sample.elapsed==0 and sample.countdown==3,kind+" forced120 seconds of private ticks/actions cannot advance the prepared event")
  check(not main.party.preparing_round() and main.party.state.round==sample.round and main.party.state.phase=="countdown" and main.party.state.elapsed==0 and main.party.state.countdown==3,kind+" commit retains the same prepared event with a fresh untouched countdown")
  check(main.local_riders().all(func(actor):return actor.is_physics_processing()),kind+" commit restores P1 and selected local rider physics")
  check(main.coop.restore_calls==1 and not has_meta("coop_pending"),kind+" selected pending crew restores once before warmup")
  check(not root.disable_3d and not main.begin_pending and main._party_launch.is_empty(),kind+" headless warmup fallback uncovers a ready scene and clears launch bookkeeping")
  main.party.stop_round();main._restore_party_context();check(main.save==previous,kind+" private preparation preserves exact Story save context")
  main.free();await process_frame
 var main=fixture.new();main.name="Main";root.add_child(main);current_scene=main;main._enter_party_session();main.graphics_late_pending=true
 check(await main.launch_party("soccer","unity",{"format":"practice","participants":[{"type":"human","id":"1"}]}),"late-arrival handoff still commits the originally prepared event")
 main.party.set_physics_process(false)
 check(main.coop.restore_calls==0 and main.local_riders().size()==1 and has_meta("coop_pending"),"handoff does not append a new unprepared local rig after warmup")
 remove_meta("coop_pending");main.party.stop_round();main.free();await process_frame
 print("PARTY_LOADING83_RESULT checks=",checks," failures=",failures);quit(failures)
