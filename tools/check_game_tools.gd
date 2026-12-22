extends SceneTree
var failures := 0
var main: Node
func check(ok: bool, label: String):
 print("GAME_TOOLS ", "PASS " if ok else "FAIL ", label)
 if not ok: failures += 1
func _initialize(): call_deferred("run")
func settled():
 var started := Time.get_ticks_msec()
 while main.travel_pending and Time.get_ticks_msec()-started < 60000: await process_frame
 check(not main.travel_pending, "recording travel finishes in %.1f seconds" % ((Time.get_ticks_msec()-started)/1000.0))
 for i in 40: await process_frame
 while main.cutscenes.active():  # Mike greets her at his oven (content/first_ride.gd); the tools wait for a scene to end
  main.cutscenes._skip = true
  await process_frame
func run():
 load("res://world/env.gd").save_quality("Basic")
 main = load("res://main.tscn").instantiate()
 root.add_child(main)
 current_scene = main
 main.save = {"bucks":100,"owned":[],"found":[],"flags":[],"done":[],"quests":{},"free_play":false,"difficulty":2}
 await main.begin(false)
 main.content.st().bucks = 100
 main.content.commit("")
 var console: Node = main.get_node("GameTools")
 check(not console.is_open(), "console is hidden at launch")
 console.open()
 check(console.is_open() and paused and root.get_node("ControllerUI").screen()==console.panel, "graphical tools pause gameplay and own input")
 check(console.panel.find_child("Meet_q_mary_parade",true,false)!=null, "mission cards offer NPC travel")
 console.close()
 check(not paused and not console.is_open(), "closing restores gameplay")
 check(console.change_bucks(500)=="Rabbit Bucks: 600" and int(main.content.st().bucks)==600, "Rabbit Bucks delta updates authoritative save")
 check(console.change_bucks(25,true)=="Rabbit Bucks: 25", "Rabbit Bucks absolute amount")
 check(FileAccess.file_exists(main.SAVE+".tools-backup"), "first edit keeps a save backup")
 var original = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE+".tools-backup"))
 check(int(original.bucks)==100, "backup retains the original balance")
 var saved = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
 check(int(saved.bucks)==25, "edited balance persists on disk")
 var prior: Dictionary = main.content.st().duplicate(true)
 console.jump_mission("missing")
 console.jump_mission("q_shannon_tour",999)
 check(main.content.st()==prior, "invalid commands leave all save state intact")
 var result: String = console.jump_mission("q_shannon_tour",1)
 check(result.contains("step 2/") and int(main.content.st().quests.get("q_shannon_tour",{}).get("step",-1))==1, "jump to Shannon mission's second step")
 check(main.content.quest_completed("q_mike_pizza") and main.content.quest_completed("q_steve_concert"), "story jump establishes previous chapter prerequisites")
 check("bike" in main.content.st().owned and "skates" in main.content.st().owned, "story jump supplies earlier chapter vehicles")
 await settled()
 console.jump_mission("q_mike_pizza")
 check(not main.content.st().quests.has("q_mike_pizza") and not main.content.quest_completed("q_mike_pizza") and not main.content.st().quests.has("q_shannon_tour"), "replay clears later active chapters and completed flags")
 check(main.content.place("story:pizza_5").distance_to(main.content.main.ground(Vector2(-321,905))) < 2.0, "Hard replay uses nearby pizza doorstep")
 await settled()
 console.jump_mission("q_mike_pizza",0)
 await settled()
 main.content.st().quests.q_mike_pizza.elapsed=45
 console.jump_mission("q_mike_pizza",0)
 check(float(main.content.st().quests.q_mike_pizza.elapsed)==0.0, "restarting a mission resets its countdown")
 await settled()
 console.jump_mission("q_mary_parade")
 await settled()
 check(not main.content.st().quests.has("q_mary_parade") and main.lifestyle.concert_return.is_empty() and main.lifestyle.panel==null,"Mary jump waits for NPC acceptance without opening the minigame")
 var mary: Node3D=main.content.npcs.mary_mcgowan
 check(main.me().global_position.distance_to(mary.global_position)>1.5 and main.me().global_position.distance_to(mary.global_position)<4.0,"mission jump places the player before Mary rather than inside her")
 check(mary.has_node("BridgeWorkLights") and mary.get_node("BridgeWorkLights").get_child_count()==2,"Mary has invisible fill lights without floating fixtures")
 check(main.content.npc("tima_belge").home == "story:tina_one_city_plaza", "Tina meets riders at One City Plaza")
 var env = load("res://world/env.gd")
 check(is_equal_approx(env.render_resolution_scale("Native","High","mobile",1440.0,true),1.0), "Native renders at the window resolution")
 check(env.resolution_options(Vector2i(3440,1440))[0][1].contains("3440 × 1440"), "ultrawide monitor resolution is shown exactly")
 check(Engine.max_fps==120, "frame limit is 120 FPS")
 var district: Node=main.get_node("World").find_child("FallsDistrict",true,false)
 if district == null:
  for candidate in main.get_node("World").find_children("*","Node3D",true,false):
   if candidate.get_script()==load("res://world/falls_district.gd"): district=candidate; break
 check(district!=null and district.tier_report.has("falls_east_left_fork"), "Liberty Bridge has a concrete left fork")
 if district:
  var report: Dictionary=district.tier_report.get("falls_east_left_fork",{})
  check(report.get("grade",1.0)<0.12 and report.get("len",0)>10, "fork blends landing and walkway heights over a walkable slope")
  print("B64_FORK_REPORT ",report)
 print("B64_BRIDGES ",main.get_node("World").stats.get("trail_bridges",[]))
 var audio: Node=root.get_node("Audio")
 var bridge:=Node3D.new(); bridge.name="bridge_deck"; main.add_child(bridge)
 var point:=Vector2(-25.12,-82.3)
 var top: float=main.get_node("World").terrain.s_main_bridge_grade(point).x + .025
 check(is_finite(top) and audio.walking_surface(bridge,Vector3(point.x,top,point.y))=="asphalt", "Main Street Bridge uses asphalt footsteps")
 check(audio.walking_surface(bridge,Vector3(-57.2,3.2,-96.35))=="boards", "Eugenia Duke footbridge keeps its own footstep material")
 bridge.queue_free()
 var rider: Node3D=main.me()
 var prior_position:=rider.global_position
 main.content.st().quests.q_knox_district={"step":0,"n":0.0}
 rider.global_position=mary.global_position+Vector3(1,0,0)
 main.content.open_talk("mary_mcgowan")
 check(not main.content.talk.visible and main.content.npc_prompt(rider)=="", "crew visits show no Talk prompt and cannot open a conversation")
 main.content.st().quests.q_knox_district.step=1
 check(main.content.npc_prompt(rider)!="", "normal Talk prompt returns after gathering")
 main.content.st().quests.erase("q_knox_district"); rider.global_position=prior_position
 var complete: Node=main.content.mission_complete
 if is_instance_valid(complete):
  check(complete.card.offset_transform_enabled, "Godot 4.7 victory animation uses independent container transform")
 await main._boot_wait()
 print("GAME_TOOLS DONE failures=",failures)
 quit(1 if failures else 0)
