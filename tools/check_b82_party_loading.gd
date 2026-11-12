extends SceneTree
var failures:=0
var checks:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
 checks+=1;print("PARTY_LOADING82 ","PASS " if ok else "FAIL ",label)
 if not ok:failures+=1
# b93: a Cup launch opens on Party Games event 1 (soccer); it used to expect the unreachable trail_sprint.
func run():
 for node in root.find_children("*","Node",true,false):
  node.process_mode=Node.PROCESS_MODE_DISABLED;node.set_process(false);node.set_physics_process(false)
 var fixture=load("res://../tools/b82_party_loading_fixture.gd")
 for item in [["baseball","cup","winter",14.0,"soccer"],["soccer","practice","spring",14.0,"soccer"],["manhunt","practice","summer",21.0,"manhunt"]]:
  var main=fixture.new();main.name="Main";root.add_child(main);current_scene=main
  var story: Dictionary={"bucks":317,"owned":["bike"],"found":["treasure"],"time":{"season":"fall","hour":7.25,"frozen":false,"day":8}}
  main.save=story.duplicate(true);main.econ={1:{"bucks":317}};var economy: Dictionary=main.econ.duplicate(true)
  main._enter_party_session()
  var config: Dictionary={"format":item[1],"season":item[2],"participants":[{"type":"human","id":"1"}]}
  check(await main.launch_party(item[0],"unity",config),str(item[4])+" launches through real loading flow")
  main.party.set_physics_process(false)
  # The first round's look comes from party/round_atmosphere.gd (round 1 = summer; Downtown After Dark at 21:00); the
  # lobby season choice was removed (normalized_config always stores "summer"), so config.season is ignored.
  var look: Dictionary=load("res://party/round_atmosphere.gd").look_for(1,str(item[4]))
  check(main.build_time.season==look.season and main.build_time.hour==item[3] and main.build_time.frozen,str(item[4])+" initial world build receives selected first-round atmosphere")
  check(main.cover_samples.size()>=2 and main.cover_samples.all(func(sample):return sample.state.is_empty() and sample.cover and sample.pending),str(item[4])+" event remains absent throughout covered ground/scenery preparation")
  check(main.cover_samples.all(func(sample):return sample.time.season==look.season and sample.time.hour==item[3] and sample.time.frozen),str(item[4])+" covered loading retains selected season and exact first-round hour")
  check(main.party.state.kind==item[4] and main.party.state.phase=="countdown" and main.party.state.elapsed==0 and main.party.state.countdown==3.0,str(item[4])+" round clock starts only after begin returns")
  check(main.map.warms==0 and main.map.shown==0,str(item[4])+" skips unavailable Party map preparation and layout")
  check(main.get_node("World").pump_budget_ms==main.get_node("World").STREAM_BUDGET_MS and main._loading_started_ms==-1,str(item[4])+" restores play streaming budget and completes stage timer")
  check(main._party_save_context.save==story and main._party_save_context.econ==economy,str(item[4])+" bootstrap never modifies captured Story context")
  main.party.stop_round();main._restore_party_context()
  check(main.save==story and main.econ==economy,str(item[4])+" leaving Party restores exact prior Story/economy state")
  main.free();await process_frame
 # Story Continue: the flat fixture has no landmarks, so stub only the Story exploration actors (community, lifestyle,
 # KGMU planes) that _start_exploration adds since 2.56.0; the map warm and clock restore under test stay real.
 var story_fixture:=GDScript.new()
 story_fixture.source_code='extends "res://../tools/b82_party_loading_fixture.gd"\nfunc _start_exploration(_responsive:=false):_exploration_ready=true\n'
 story_fixture.reload()
 var main=story_fixture.new();main.name="Main";root.add_child(main);current_scene=main
 main.save={"free_play":false,"time":{"season":"winter","hour":7.25,"frozen":false,"day":4}}
 await main.begin(false)
 check(main.build_time.season=="winter" and main.build_time.hour==7.25 and not main.build_time.frozen,"Story Continue retains saved season/hour/frozen state")
 check(main.map.warms==1 and main.map.shown==1,"Story Continue still warms and lays out its map once")
 check(not main.party_session and main._party_launch.is_empty() and main.party.state.is_empty(),"Story Continue does not create a Party round or bootstrap configuration")
 main.free();await process_frame
 print("PARTY_LOADING82_RESULT checks=",checks," failures=",failures);quit(failures)
