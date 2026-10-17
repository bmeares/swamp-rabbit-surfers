extends SceneTree
var failures := 0
var main: Node
func check(ok: bool, label: String):
 print("CONSOLE ", "PASS " if ok else "FAIL ", label)
 if not ok: failures += 1
func _initialize(): call_deferred("run")
func settled():
 var started := Time.get_ticks_msec()
 while main.travel_pending and Time.get_ticks_msec()-started < 60000: await process_frame
 check(not main.travel_pending, "recording travel finishes in %.1f seconds" % ((Time.get_ticks_msec()-started)/1000.0))
func run():
 load("res://world/env.gd").save_quality("Basic")
 main = load("res://main.tscn").instantiate()
 root.add_child(main)
 current_scene = main
 main.save = {"bucks":100,"owned":[],"found":[],"flags":[],"done":[],"quests":{},"free_play":false,"difficulty":2}
 await main.begin(false)
 main.content.st().bucks = 100
 main.content.commit("")
 var console: Node = main.get_node("DeveloperConsole")
 check(not console.is_open(), "console is hidden at launch")
 var slash:=InputEventKey.new(); slash.physical_keycode=KEY_SLASH; slash.keycode=KEY_SLASH; slash.pressed=true; console._input(slash)
 check(console.is_open() and paused and root.get_node("ControllerUI").screen()==console.panel, "shortcut overlay pauses gameplay and owns input")
 console.close()
 check(not paused and not console.is_open(), "closing restores gameplay")
 check(console.execute("bucks 500")=="Rabbit Bucks: 600" and int(main.content.st().bucks)==600, "Rabbit Bucks delta updates authoritative save")
 check(console.execute("bucks set 25")=="Rabbit Bucks: 25", "Rabbit Bucks absolute amount")
 check(FileAccess.file_exists(main.SAVE+".console-backup"), "first edit keeps a save backup")
 var original = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE+".console-backup"))
 check(int(original.bucks)==100, "backup retains the original balance")
 var saved = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE))
 check(int(saved.bucks)==25, "edited balance persists on disk")
 var prior: Dictionary = main.content.st().duplicate(true)
 console.execute("mission 99")
 console.execute("mission q_shannon_tour 999")
 console.execute("bucks nope")
 check(main.content.st()==prior, "invalid commands leave all save state intact")
 var result: String = console.execute("mission 3 2")
 check(result.contains("step 2/") and int(main.content.st().quests.get("q_shannon_tour",{}).get("step",-1))==1, "jump to Shannon mission's second step")
 check(main.content.quest_completed("q_mike_pizza") and main.content.quest_completed("q_steve_concert"), "story jump establishes previous chapter prerequisites")
 check("bike" in main.content.st().owned and "skates" in main.content.st().owned, "story jump supplies earlier chapter vehicles")
 await settled()
 console.execute("mission 1")
 check(not main.content.st().quests.has("q_mike_pizza") and not main.content.quest_completed("q_mike_pizza") and not main.content.st().quests.has("q_shannon_tour"), "replay clears later active chapters and completed flags")
 check(main.content.place("story:pizza_5").distance_to(main.content.main.ground(Vector2(-321,905))) < 2.0, "Hard replay uses nearby pizza doorstep")
 await settled()
 console.execute("mission 1 1")
 await settled()
 main.content.st().quests.q_mike_pizza.elapsed=45
 console.execute("mission 1 1")
 check(float(main.content.st().quests.q_mike_pizza.elapsed)==0.0, "restarting a mission resets its countdown")
 await settled()
 console.execute("mission 4")
 await settled()
 check(not main.content.st().quests.has("q_mary_parade") and main.lifestyle.concert_return.is_empty() and main.lifestyle.panel==null,"Mary jump waits for NPC acceptance without opening the minigame")
 var mary: Node3D=main.content.npcs.mary_mcgowan
 check(main.me().global_position.distance_to(mary.global_position)>1.5 and main.me().global_position.distance_to(mary.global_position)<4.0,"mission jump places the player before Mary rather than inside her")
 check(mary.has_node("BridgeWorkLights") and mary.get_node("BridgeWorkLights").get_child_count()==4,"Mary and both bridge approaches have permanent work lights")
 var complete: Node=main.content.mission_complete
 if is_instance_valid(complete):
  check(complete.card.offset_transform_enabled, "Godot 4.7 victory animation uses independent container transform")
 await main._boot_wait()
 print("CONSOLE DONE failures=",failures)
 quit(1 if failures else 0)
