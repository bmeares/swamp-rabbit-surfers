extends SceneTree
# Run only through isolated user data; measures title -> staging -> first countdown.
func _initialize(): call_deferred("run")
func run():
 load("res://world/env.gd").save_quality("High")
 var main: Node=load("res://main.tscn").instantiate()
 root.add_child(main)
 current_scene=main
 for i in 4: await process_frame
 var start:=Time.get_ticks_msec()
 main.begin_party()
 while main.begin_pending: await process_frame
 var setup_ms:=Time.get_ticks_msec()-start
 print("PARTY_STARTUP staging_ms=",setup_ms," world_loaded=",main.has_node("World"))
 var config={"participants":[{"type":"human","id":"1"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"},{"type":"open"}]}
 start=Time.get_ticks_msec()
 if main.has_method("launch_party"):
  await main.launch_party("race","unity",config)
 else:
  main.party._close_menu()
  paused=false
  main.party.start_round("race","unity",config)
 print("PARTY_STARTUP ready_ms=",Time.get_ticks_msec()-start," total_ms=",setup_ms+Time.get_ticks_msec()-start," roster=",main.party.state.get("roster",{}).size())
 for i in 3: await process_frame
 main.party.stop_round()
 quit(0)
