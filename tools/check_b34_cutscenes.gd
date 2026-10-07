extends SceneTree
# RETIRED 2026-10-06 (b39 release): stale after b39 CAST: invented givers removed; superseded by check_b39_cast.
# b34 cutscenes: new game -> the opening starts over the loading screen -> world beats -> hold-to-skip -> fades into
# q_mike_pizza already accepted; the post-mission scene follows the victory card once; a pre-mission scene plays before
# the giver's dialogue once; all persist in the save; loading that save plays no opening.
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s res://../tools/check_b34_cutscenes.gd
var failures := 0
var passes := 0
var host: Node

func check(ok: bool, label: String):
	print("B34 ", "PASS " if ok else "FAIL ", label)
	if ok: passes += 1
	else: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 1):
	for i in n: await process_frame

func until(f: Callable, max_s := 240.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t0 > max_s * 1000.0: return false
		await process_frame
	return true

func tap(action: String):
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	await frames(1)
	var r := InputEventAction.new()
	r.action = action
	Input.parse_input_event(r)
	await frames(1)

func boot() -> Node:
	set_meta("start_slot", true)
	var m: Node = load("res://main.tscn").instantiate()
	root.add_child(m)
	return m

func run():
	load("res://world/env.gd").save_quality("Basic")
	var f := FileAccess.open("user://slot_1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"bucks": 0, "owned": [], "found": [], "outfit": "casual", "free_play": false, "schema": 2, "new_slot": true}))
	f.close()
	FileAccess.open("user://slots.json", FileAccess.WRITE).store_string(JSON.stringify({"active": 1}))
	host = boot()
	var started: bool = await until(func(): return host.cutscenes != null and host.cutscenes.phase == "cards", 30)
	check(started, "new game: the opening starts")
	check(started and not host.world_ready, "it starts over the loading screen, before the world is ready")
	if not started: return finish()
	var cs: Node = host.cutscenes
	check(cs.view.card.visible or cs.view.letter.visible, "a card beat is on screen")
	await tap("ui_accept")  # finish the typewriter
	check(cs.view.typed(), "confirm completes the typewriter line")
	await tap("ui_accept")  # next card
	check(await until(func(): return cs.phase == "world", 300), "world beats begin once the world is up")
	check(not host.begin_pending and host.world_ready, "world beats start only after loading finished")
	check(cs.cam != null and get_root().get_camera_3d() == cs.cam, "the scene has its own current camera")
	check(host.lifestyle.director.borrowed and is_instance_valid(host.lifestyle.director.panel), "director holds the scene (other UI waits)")
	check(root.get_node("ControllerUI").blocks_gameplay(), "gameplay input blocked while it plays")
	check(cs.actors.has("june_bell") and cs.actors.has("main_st_mike"), "June greets you beside Mike: %s" % [cs.actors.keys()])
	check(host.me().parked, "the rider is parked during the scene")
	await until(func(): return cs.view.box.visible, 5)
	check(cs.view.plate_l.text == "June Bell", "June's name plate: " + cs.view.plate_l.text)
	var line0: String = cs.view.text_l.text
	await tap("ui_accept")
	await tap("ui_accept")
	check(cs.view.text_l.text != line0, "confirm advances the dialogue")
	# hold Esc (pause) to skip
	Input.action_press("pause")
	await create_timer(1.3).timeout
	Input.action_release("pause")
	check(not host.menus.pause_ui, "holding Esc never opened the pause menu")
	check(await until(func(): return not cs.active(), 30), "skip ends the opening")
	var p: Node = host.me()
	check(host.save.quests.has("q_mike_pizza"), "fades into the first mission, already accepted")
	check("opening" in host.save.get("cutscenes_seen", []), "the opening is recorded in the save")
	check(get_root().get_camera_3d() == p.cam, "the rider's camera is back")
	check(not p.parked, "the rider can move again")
	check(not host.lifestyle.director.borrowed and host.lifestyle.director.panel == null, "director released")
	check(not host.has_node("cutscene_june_bell"), "the stand-in June left")
	await frames(40)
	# ---- post-mission scene after the victory card
	var content: Node = host.content
	content.advance("q_mike_pizza")
	content.advance("q_mike_pizza")
	check(content.quest_completed("q_mike_pizza"), "Mike's mission completes")
	var overlay = content.victory()
	check(overlay.active(), "victory card first")
	check(not cs.active(), "no scene over the card")
	overlay.dismiss()
	check(await until(func(): return cs.playing == "post:q_mike_pizza", 10), "the post-mission scene follows the card")
	check(cs.view.text_l.text.contains("whole street") or cs.view.plate_l.text == "Main St Mike", "Mike speaks: " + cs.view.text_l.text)
	cs.view.skipped.emit()
	check(await until(func(): return not cs.active(), 10), "post scene ends")
	check(await until(func(): return is_instance_valid(host.lifestyle.panel), 5), "the chapter reward panel follows the scene")
	host.lifestyle.close_panel()
	# ---- pre-mission scene before the giver's dialogue
	await frames(5)
	check(cs.pre_for("steve_eager") == "pre:q_steve_concert", "Steve's scene is due")
	content.open_talk("steve_eager")
	check(cs.active() and cs.playing == "pre:q_steve_concert", "talking to Steve plays his scene first")
	check(not content.talk.visible, "no dialogue under the scene")
	for i in 12:
		if not cs.active(): break
		cs.view.finish_typing()
		cs.view.advanced.emit()
		await frames(2)
	check(await until(func(): return not cs.active(), 10), "Steve's scene ends after its lines")
	check(await until(func(): return content.talk.visible and content.talk_npc == "steve_eager", 5), "then Steve's dialogue opens")
	content.close_talk()
	content.open_talk("steve_eager")
	check(not cs.active() and content.talk.visible, "the scene plays once")
	content.close_talk()
	cs.play("post:q_mike_pizza")
	check(not cs.active(), "a seen scene never replays")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	var seen: Array = saved.get("cutscenes_seen", []) if saved is Dictionary else []
	check(seen.has("opening") and seen.has("post:q_mike_pizza") and seen.has("pre:q_steve_concert"), "persisted in the slot: %s" % [seen])
	check(not (saved is Dictionary and saved.get("new_slot", false)), "the slot is no longer new")
	# ---- loading the save: no opening
	host.queue_free()
	await frames(10)
	host = boot()
	check(await until(func(): return host.world_ready and not host.begin_pending and host.me() != null, 300), "the saved slot loads")
	check(host.cutscenes != null and not host.cutscenes.active() and "opening" not in host.cutscenes.played, "loading a save plays no opening")
	finish()

func finish():
	print("B34 RESULT %d passed, %d failed" % [passes, failures])
	quit(1 if failures else 0)
