extends "res://../tools/check_b82_party_hud_perf.gd"
# Read-only residual CPU audit. Isolated floor; excludes actual city streaming/GPU.
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(1280,800)
 fixture=load("res://../tools/party_bots_fixture.gd");await setup(6)
 var crew: Array=[]
 for rider in main.local_riders():crew.append({"type":"human","id":party._id(rider)})
 for kind in ["soccer","baseball"]: # b93: trail_sprint is unreachable (dropped from this loop)
  var start:=Time.get_ticks_usec();party.start_round(kind,"unity",{"format":"practice","participants":crew});print("PARTY_HOTPATH stage_setup_us ",kind," ",Time.get_ticks_usec()-start)
  freeze();party.state.phase="playing";party._prepare();await frames(3)
  var module: RefCounted=party._game_module();var actors: Dictionary=party._riders()
  var audio=load("res://party/audio.gd").new();audio.party=party
  measure(kind+"/riders",func():party._riders(),1200)
  measure(kind+"/prepare",func():party._prepare())
  measure(kind+"/prepare_six_module",func():
   for id in actors:module.prepare_rider(actors[id],party.state.roster[id]))
  measure(kind+"/arena_sync",func():party._arena_camera.sync())
  measure(kind+"/arena_frame",func():party._arena_camera.frame())
  measure(kind+"/label_sync",func():tags.sync(party.state.roster,actors,main.local_riders()))
  measure(kind+"/audio_observe",func():audio.observe(party.state,party.state.roster.keys()))
  measure(kind+"/state_deep_copy",func():party.state.duplicate(true))
  if kind=="trail_sprint":
   print("PARTY_HOTPATH route_points ",module.points.size()," state_json_bytes ",JSON.stringify(party.state).length())
   measure(kind+"/nearest_six",func():
    for actor in actors.values():module._nearest(actor.global_position))
  if kind=="baseball":
   var game: RefCounted=module.baseball();var pose: Node=actors["1"].get_node("PartyBatSwing")
   print("PARTY_HOTPATH rigs ",pose.skeletons.size()," bones ",pose.skeletons[0].get_bone_count())
   measure(kind+"/pose_ready_once",func():pose.sync(float(party.state.elapsed)))
   measure(kind+"/visual_sync_six",func():game.sync_visuals())
   measure(kind+"/inactive_contacts_six",func():
    for id in actors:game._bat_contacts(id,actors[id],float(party.state.elapsed)))
  audio.free();party.stop_round();await frames(3)
 await clear()
 FileAccess.open(ProjectSettings.globalize_path("res://../build/checks/b82-party-hotpaths.json"),FileAccess.WRITE).store_string(JSON.stringify(timings,"  "))
 print("PARTY_HOTPATH_RESULT failures=",failures);quit(failures)
