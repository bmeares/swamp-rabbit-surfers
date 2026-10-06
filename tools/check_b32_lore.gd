extends SceneTree
# b32 lore + intuitiveness: first-steps walkthrough with keyboard and gamepad events, prompts that follow
# the last-used device, Greenville notes on finished steps (save, Lore Log, Journal), side-quest guidance,
# away-NPC and wrong-ride feedback, and story-mode lore cards that yield to other prompts.
# godot --headless --path game --script ../tools/check_b32_lore.gd [-- --render]
# --render (with a display, --rendering-method gl_compatibility) also saves 1280x800 stills to build/b32-qa/.
const OUT := "res://../build/b32-qa/"
var PROMPTS: GDScript  # loaded in run(): preloading UI scripts here would compile them before the autoloads exist
var BRIEFING: GDScript
var failures := 0
var assertions := 0
var host: Node
var render := false

func check(ok: bool, text: String):
	assertions += 1
	print("B32_LORE ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

func key(code: Key, pressed := true):
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)

func pad(button: JoyButton, pressed := true):
	var e := InputEventJoypadButton.new()
	e.device = 0
	e.button_index = button
	e.pressed = pressed
	Input.parse_input_event(e)

func still(name: String):
	if not render: return
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OUT + name + ".png")
	print("B32_LORE still ", OUT + name + ".png")

func fresh_story_save():
	host.save.free_play = false
	host.save.done = []
	host.save.story_completed = []
	host.save.owned = []
	host.save.quests = {}
	host.save.found = []
	host.save.erase("first_steps")
	host.save.erase("mission_lore")
	host.econ[1] = host.save

func run():
	render = "--render" in OS.get_cmdline_user_args()
	PROMPTS = load("res://ui/input_prompts.gd")
	BRIEFING = load("res://content/mission_briefing.gd")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://first_steps.json"))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	host.menus.hide_title()
	root.disable_3d = false
	if render: root.size = Vector2i(1280, 800)
	host.lifestyle.director.set_process(false)
	host.lifestyle.director.queue.clear()
	if host.lifestyle.director.panel: host.lifestyle.director.finish(false)
	host.SAVE = "user://b32_lore_fixture.json"
	fresh_story_save()
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	var content = host.content
	content.zones_enabled = false
	var guide = host.lifestyle.guide
	var ob = guide.onboarding
	var notes = guide.lore_notes
	var player = host.me()
	check(ob != null and notes != null, "mission guide owns the first-steps and Greenville-note layers")

	# 1. Old or check saves never get an unexpected walkthrough.
	ob.auto_check = false
	ob.tick(1.0)
	check(ob.stage == "", "no walkthrough unless this session created the slot")

	# 2. Prompts follow the last-used device.
	PROMPTS.last_device = ""
	pad(JOY_BUTTON_A); pad(JOY_BUTTON_A, false)
	await frames(2)
	check(PROMPTS.device() == "pad" and PROMPTS.action("use") == "Press X" and PROMPTS.action("cycle_mode") == "Press Y", "a pad press switches prompts to buttons: " + PROMPTS.action("use"))
	check(PROMPTS.adapt("Press F to talk") == "Press X to talk", "adapted text uses the pad button")
	key(KEY_W); key(KEY_W, false)
	await frames(2)
	check(PROMPTS.device() == "kb" and PROMPTS.action("use") == "Press F" and PROMPTS.key("map") == "M", "a key press switches back to keyboard even with a pad connected")
	check(PROMPTS.adapt("Press F to talk") == "Press F to talk", "keyboard text unchanged")
	check(BRIEFING.panel_controls().begins_with("Click"), "panel controls follow the keyboard")

	# 3. Fresh slot: welcome, accept with the gamepad A button (ui_accept on the focused button).
	ob.fresh = true
	ob.tick(1.0)
	check(ob.stage == "welcome" and ob.panel.visible and player.parked, "fresh slot offers the walkthrough and holds the rider still")
	await frames(2)
	check(root.gui_get_focus_owner() == ob.primary, "the 'Show me the basics' button has focus for pad and keyboard")
	await still("b32_onboarding_welcome")
	pad(JOY_BUTTON_A); await frames(1); pad(JOY_BUTTON_A, false)
	await frames(3)
	check(ob.stage == "tips" and not player.parked, "pad A accepts and frees the rider")
	ob.tick(0.1)
	check(ob.tips[ob.index].id == "move" and ob.body.text.contains("left stick"), "move tip names the left stick on a pad: " + ob.body.text.get_slice("\n", 0))
	check(ob.body.text.contains("Hold View to skip"), "pad skip hint shown")
	await still("b32_onboarding_move_pad")
	key(KEY_D); key(KEY_D, false)
	await frames(2)
	ob.tick(0.1)
	check(ob.body.text.contains("WASD"), "move tip switches to WASD after a key press")
	check(ob.body.text.contains("Backspace skips"), "keyboard skip hint shown")
	await still("b32_onboarding_move_kb")
	for i in 10:
		player.global_position += Vector3(1.0, 0, 0)
		ob.tick(0.2)
	check(ob.tips[ob.index].id == "look", "walking six metres finishes the move tip")
	for i in 6:
		var mm := InputEventMouseMotion.new()
		mm.relative = Vector2(60, 0)
		Input.parse_input_event(mm)
		await frames(1)
		ob.tick(0.1)
	check(ob.tips[ob.index].id == "beacon", "turning the camera finishes the look tip (now %s)" % ob.tips[ob.index].id)
	check(ob.progress.text.begins_with("3 /"), "progress counter %s" % ob.progress.text)
	content.open_talk("main_st_mike")
	ob.tick(0.1)
	check(not ob.panel.visible, "tips step aside during a conversation")
	content.close_talk()
	ob.tick(0.1)
	check(ob.tips[ob.index].id == "ride", "talking to Mike passes the beacon and talk tips (now %s)" % ob.tips[ob.index].id)
	check(ob.body.text.contains("Mike's pizza job"), "ride tip waits until the rider has wheels")
	content.start_quest("q_mike_pizza")
	ob.tick(0.1)
	ob.tick(0.1)
	check(ob.body.text.contains("Tab"), "ride tip names Tab once Mike lends the bike: " + ob.body.text.get_slice("\n", 0))
	player.mode = "walk"
	ob.tick(0.1)
	check(ob.tips[ob.index].id == "map", "switching ride finishes the ride tip (now %s)" % ob.tips[ob.index].id)
	host.map.visible = true
	ob.tick(0.1)
	host.map.visible = false
	check(ob.tips[ob.index].id == "help", "opening the map finishes the map tip")
	ob.tick(0.1)
	check(ob.panel.visible, "the last tip shows again once the map closes")
	await still("b32_onboarding_help")
	for i in 8: ob.tick(1.0)
	check(ob.stage == "done" and host.save.get("first_steps", "") == "done" and ob.device_done(), "walkthrough completes and is remembered per save and per device")
	ob.fresh = true
	host.save.erase("first_steps")
	ob.stage = ""
	ob.tick(1.0)
	check(ob.stage == "", "a device that finished it is not asked again")

	# 4. Skips: Backspace and holding View on the pad. Replay from Help.
	ob.start_tips()
	check(ob.stage == "tips", "Help can replay the walkthrough")
	key(KEY_BACKSPACE); key(KEY_BACKSPACE, false)
	await frames(2)
	check(ob.stage == "done" and host.save.first_steps == "skipped", "Backspace skips the tips")
	ob.start_tips()
	pad(JOY_BUTTON_BACK)
	await frames(1)
	for i in 6: ob.tick(0.2)
	pad(JOY_BUTTON_BACK, false)
	check(ob.stage == "done", "holding View skips the tips on a pad")
	key(KEY_W); key(KEY_W, false)

	# 5. Greenville notes on finished steps.
	host.save.quests = {}
	# b35: side quests are Rabbit Bucks gigs that open after the final chapter
	host.save.done = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]
	host.save.story_completed = host.save.done.duplicate()
	var lore = root.get_node("Events/Lore")
	var with_lore := 0
	var total := 0
	for q in content.data.quests.values():
		total += 1
		if q.steps.any(func(sp): return sp.has("lore")): with_lore += 1
	check(with_lore == total, "every quest teaches Greenville lore (%d / %d)" % [with_lore, total])
	var mill: Dictionary = content.data.quests.q_reedy_birds
	check(mill.steps[0].has("lore") and mill.steps[0].lore.url.begins_with("https://"), "Hollis's first photo stop carries a sourced note")
	content.start_quest("q_reedy_birds")
	var found_before: int = lore.read_ids().size()
	content.advance("q_reedy_birds")
	await frames(2)
	check("q_reedy_birds:0" in host.save.get("mission_lore", []), "the note is filed in the save")
	check(not notes.current.is_empty() or not notes.queue.is_empty(), "the note is queued for display")
	check(lore.read_ids().size() > found_before or mill.steps[0].lore.get("cards", []).is_empty(), "the step's lore cards join the Lore Log")
	for i in 20: await process_frame
	check(notes.panel.visible and notes.body.text == mill.steps[0].lore.text, "the Greenville note appears beside the action")
	check(notes.footer.text.contains("Journal"), "the note says where it is kept")
	var bucks_before: int = int(host.save.bucks)
	content.advance("q_reedy_birds")
	check(int(host.save.bucks) == bucks_before, "notes never change the Rabbit Bucks ledger")
	await still("b32_greenville_note")

	# 6. Side quests get the card and beacon; Help explains where, how and why.
	var text: String = content.mission_text()
	check(text.begins_with(mill.title), "an accepted side quest drives the mission card: " + text.get_slice("\n", 0))
	var marks: Array = content.story_marks()
	check(not marks.is_empty(), "the side quest gets a beacon")
	var help: String = BRIEFING.help(host, "q_reedy_birds")
	check(help.contains("About this place") and help.contains("Source:"), "Help explains the place and cites its source")
	host.save.quests.erase("q_reedy_birds")

	# 7. Feedback when something can't be done yet.
	content.start_quest("q_skate_school")
	host.save.quests.q_skate_school.step = 1
	player.mode = "walk"
	var skate: String = BRIEFING.instruction(host, "q_skate_school")
	check(skate.contains("don't have") or skate.contains("Switch"), "a distance step on the wrong ride says how to fix it: " + skate)
	host.save.quests.erase("q_skate_school")
	content.start_quest("q_bus_loop")
	host.save.quests.q_bus_loop.step = 1
	check(BRIEFING.instruction(host, "q_bus_loop").contains("Greenlink bus"), "bus step explains boarding")
	host.save.quests.erase("q_bus_loop")

	# 8. Journal lists the notes with sources.
	host.menus.open_pause()
	await process_frame
	var ex = root.get_node("Interact").explore
	var page: Control = ex.open_page("Journal")
	await frames(3)
	var lore_box: Node = page.find_child("LoreNotes", true, false) if page else null
	check(lore_box != null and lore_box.get_child_count() >= 1, "Journal → Greenville Lore lists the collected notes")
	var all_text := ""
	if lore_box:
		for l in lore_box.find_children("*", "Label", true, false): all_text += l.text + "\n"
	check(all_text.contains(mill.steps[0].lore.text) and all_text.contains("Source:"), "Journal shows the note text and its source")
	if render and page:
		var sc: ScrollContainer = page.get_child(0)
		await frames(5)
		sc.scroll_vertical = int(page.find_child("GreenvilleLore", true, false).position.y) - 10
		await still("b32_journal_lore")
	if page: ex.open_page("Journal")
	host.menus.close_pause() if host.menus.has_method("close_pause") else null
	await frames(2)

	# 9. Story lore cards: readable when quiet, silent when another prompt or the objective is near.
	var c: Dictionary = lore.cards[0]
	check(lore.cards.all(func(card): return str(card.get("url", "")).begins_with("https://")), "every lore card has a source URL")
	check(lore.source_line(c).contains("https://"), "lore cards show their source link")
	host.save.quests = {}
	guide.target = Vector3.INF
	check(lore.story_quiet(host, player), "nothing else wants Use: story lore cards may prompt")
	guide.target = player.global_position
	check(not lore.story_quiet(host, player), "near the current objective, lore cards stay quiet")
	guide.target = Vector3.INF
	content.open_talk("main_st_mike")
	check(not lore.story_quiet(host, player), "during a conversation, lore cards stay quiet")
	content.close_talk()

	# 10. Mission card render with a lore-rich world mission page.
	if render:
		host.save.done = ["q_mike_pizza", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare", "q_knox_district"]
		content.start_quest("q_world_furman_echoes")
		host.save.mission_lore = ["q_world_furman_echoes:0"]
		host.world_missions._show_mission("q_world_furman_echoes")
		await still("b32_mission_card_lore")
		host.lifestyle.close_panel()
		host.world_missions.open_help("q_world_furman_echoes")
		await still("b32_mission_help_lore")
		host.lifestyle.close_panel()

	print("B32_LORE %s %d assertions, %d failures" % ["PASS" if failures == 0 else "FAIL", assertions, failures])
	quit(1 if failures else 0)
