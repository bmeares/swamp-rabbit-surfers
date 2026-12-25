# b39 UI. Headless:
#   XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_b39_ui.gd
# With a GPU: `-- --render` saves stills to build/b39/ui/ (slot list, difficulty picker, wardrobe, tutorial tip, HUD with a
# tip + mission card + toast at once, pause settings). `-- --only=title` / `--only=game` runs half.
# Checks:
#   rumor     the NPC rumor ("Overheard") text is gone (secrets.gd no longer calls _gossip)
#   slots     rows with picture / placeholder, mode + difficulty, mission + step, day / season / time, bucks + ears, date
#   new game  New Game → Story → difficulty (Easy focused) → Wardrobe (body type, clothes) → Start: the slot file has the
#             look and the level; Back / B walks back one step at a time
#   looks     two slots with different looks: loading each applies its own look; an old save keeps the old global look
#   tutorial  sprint, jump, map, photo each finish on the real action, with the device's glyph text; then it is done
#   layout    a tip, the mission card, a toast, a Greenville note, a journal toast, an unlock toast and the tutorial at
#             once: no two visible transient panels intersect at 1920x1080, 1280x800 and a phone (portrait, touch)
#   pause     the Difficulty chips change the level; the slot's mission line is written for the slot list
extends SceneTree

const OUT := "res://../build/b39/ui/"
var LAYOUT: Script
var failures := 0
var host: Node
var render := false
var only := ""

func check(ok: bool, text: String):
	print("B39_UI ", "PASS " if ok else "FAIL ", text)
	if not ok: failures += 1

func _initialize(): call_deferred("run")

func frames(n := 3):
	for i in n: await process_frame

func settle(sec := 0.4):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame

func shot(name: String):
	if not render: return
	for i in 10: await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_jpg(OUT + name + ".jpg", 0.86)
	print("B39_UI STILL ", name)

func size(w: int, h: int):
	if render:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(w, h))
	root.size = Vector2i(w, h)
	if render:
		for i in 12: await process_frame

func write(path: String, d: Dictionary):
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()

func run():
	render = "--render" in OS.get_cmdline_user_args()
	LAYOUT = load("res://ui/ui_layout.gd")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	load("res://world/env.gd").save_quality("Basic" if not render else "Medium")
	_rumor()
	if only in ["", "title"]:
		await _title_flow()
		await _looks()
	if only in ["", "game"]:
		await _game()
	print("B39_UI DONE failures=%d" % failures)
	quit(1 if failures > 0 else 0)

# --- 1. no rumor text ---------------------------------------------------------------------------------------------
func _rumor():
	var src := FileAccess.get_file_as_string("res://explore/secrets.gd")
	var calls := 0
	for line in src.split("\n"):
		var l := line.strip_edges()
		if l.begins_with("#"): continue
		if l.begins_with("_gossip(") : calls += 1
	check(calls == 0, "rumor: secrets.gd never calls _gossip() (no NPC rumor line, no \"Overheard\" toast)")
	var col := FileAccess.get_file_as_string("res://ui/collection_screen.gd")
	check(not col.contains("Listen to gossip"), "rumor: the collection no longer tells you to listen to gossip")
	# Bennett: never state the ear / hop limit
	var re := RegEx.create_from_string("(?i)up to 15|15 hops|15 jumps|15 in a row")
	var hits := []
	for f in DirAccess.get_files_at("res://ui"):
		if f.ends_with(".gd") and re.search(FileAccess.get_file_as_string("res://ui/" + f)) != null: hits.append(f)
	check(hits.is_empty(), "ears: no UI string states the hop limit %s" % str(hits))

# --- 2. title: slot list and the new-game flow --------------------------------------------------------------------
func _new_host() -> Node:
	if host and is_instance_valid(host):
		# Selecting a slot now starts the city asynchronously. Finish that
		# transition before replacing the host for the next screen size.
		if host.begin_pending:
			if host.cutscenes: host.cutscenes.abort()
			while host.begin_pending: await process_frame
			await frames(2)
		host.free()
		await frames(2)
	if root.has_meta("start_slot"): root.remove_meta("start_slot")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(3)
	return host

func _title_flow():
	await size(1280, 800)
	# an old-style story save (no look, no mission line, no picture) and a free play save with a picture
	write("user://slot_1.json", {"bucks": 1234, "owned": ["bike"], "found": [], "free_play": false, "difficulty": 1, "schema": 2,
		"quests": {"q_mike_pizza": {"step": 1}}, "done": [], "rabbit_ears": ["a", "b"], "time": {"day": 2, "season": "spring", "hour": 9.0}})
	write("user://slot_2.json", {"bucks": 40, "owned": [], "found": [], "free_play": true, "schema": 2, "playtime_s": 4000.0,
		"time": {"day": 0, "season": "winter", "hour": 22.0}})
	if not render:  # a stand-in picture (headless has no GPU grab); stills show the real one from slot 3
		var img := Image.create(320, 180, false, Image.FORMAT_RGB8)
		img.fill(Color(0.2, 0.5, 0.3))
		img.save_jpg("user://slot_2_thumb.jpg")
	write("user://slots.json", {"active": 1, "legacy_migrated": true})
	await _new_host()
	var m = host.menus
	check(m.title_ui != null, "title: the title screen is up")
	check(m.title_ui.get_node_or_null("Menu/Wardrobe") == null, "title: no global Wardrobe button (each slot keeps its own look)")
	m.show_slots(false)
	await frames(4)
	var shade: Control = m.title_ui.get_node_or_null("ModeChoice")
	check(shade != null, "slots: the slot list opens")
	var r1: Node = shade.find_child("Slot1", true, false)
	var r2: Node = shade.find_child("Slot2", true, false)
	var r3: Node = shade.find_child("Slot3", true, false)
	var t1: TextureRect = r1.find_child("Thumb", true, false)
	var t2: TextureRect = r2.find_child("Thumb", true, false)
	check(t1 != null and t1.get_meta("placeholder", false), "slots: an old save without a picture shows the placeholder")
	check(render or (t2 != null and not t2.get_meta("placeholder", true)), "slots: a slot with a picture shows it")
	var txt := func(row: Node, n: String) -> String:
		var l: Label = row.find_child(n, true, false)
		return l.text if l else ""
	check(txt.call(r1, "Headline").contains("STORY") and txt.call(r1, "Headline").contains("MEDIUM"), "slots: mode and difficulty (%s)" % txt.call(r1, "Headline"))
	check(txt.call(r1, "Mission").contains("Hot Pizza, Cool Ride") and txt.call(r1, "Mission").contains("Step 2 of 2"), "slots: mission and step from an old save (%s)" % txt.call(r1, "Mission"))
	check(txt.call(r1, "World") == "Day 3  ·  Spring  ·  Morning", "slots: in-game day, season, time of day (%s)" % txt.call(r1, "World"))
	check(txt.call(r1, "Stats").contains("1,234 Rabbit Bucks") and txt.call(r1, "Stats").contains("2 ears"), "slots: bucks and ears (%s)" % txt.call(r1, "Stats"))
	check(txt.call(r1, "Saved").begins_with("Saved "), "slots: last saved date (%s)" % txt.call(r1, "Saved"))
	check(txt.call(r2, "Headline").contains("FREE PLAY") and txt.call(r2, "World").contains("1h 06m played"), "slots: free play row with play time (%s)" % txt.call(r2, "World"))
	check(txt.call(r3, "Mission").contains("Empty"), "slots: an empty slot offers a new game")
	_inside(shade.get_node("Center/Panel"), "slot list fits 1280x800")
	await shot("01_slots_1280x800")
	# phone portrait: the same list fits (headless only: a desktop window cannot be phone-shaped)
	if not render:
		await size(720, 1560)
		await frames(4)
		_inside(shade.get_node("Center/Panel"), "slot list fits a phone in portrait")
		await size(1280, 800)
	await frames(2)
	m.get_node("/root/ControllerUI").back()  # B closes the list
	await frames(2)
	check(m.title_ui.get_node_or_null("ModeChoice") == null, "slots: Back / B closes the list")
	# --- New Game: focus lands on the first empty slot
	m.show_slots(true)
	await frames(4)
	shade = m.title_ui.get_node("ModeChoice")
	var fo := root.gui_get_focus_owner()
	check(fo != null and shade.find_child("Slot3", true, false).is_ancestor_of(fo), "new game: focus on the first empty slot")
	(shade.find_child("Slot3", true, false).find_child("Choose", true, false) as Button).pressed.emit()
	await frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	check(shade != null and shade.find_child("Story", true, false) != null, "new game: Story / Free play choice")
	(shade.find_child("Story", true, false) as Button).pressed.emit()
	await frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	check(shade != null and shade.get_meta("difficulty_picker", false), "new game: the difficulty picker follows Story")
	var easy: Button = shade.find_child("Easy", true, false)
	check(easy != null and shade.find_child("Medium", true, false) != null and shade.find_child("Hard", true, false) != null, "difficulty: Easy, Medium and Hard")
	check(easy != null and not (easy.find_child("Blurb", true, false) as Label).visible, "difficulty: b40 no descriptions")
	await frames(2)
	check(root.gui_get_focus_owner() == easy, "difficulty: Easy is focused (the default)")
	_inside(shade.get_node("Center/Panel"), "difficulty picker fits 1280x800")
	await shot("02_difficulty_1280x800")
	# B goes back one step (mode choice), then forward again
	m.get_node("/root/ControllerUI").back()
	await frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	check(shade != null and shade.find_child("Story", true, false) != null and not shade.get_meta("difficulty_picker", false), "difficulty: B goes back to Story / Free play")
	(shade.find_child("Story", true, false) as Button).pressed.emit()
	await frames(3)
	shade = m.title_ui.get_node("ModeChoice")
	(shade.find_child("Medium", true, false) as Button).pressed.emit()
	await frames(4)
	var w: Control = m.get_node_or_null("Wardrobe")
	check(w != null and w.new_game, "new game: the Wardrobe opens after the difficulty")
	check(w != null and not m.title_ui.get_node("Menu").visible, "wardrobe: replaces the title menu (the Greenville still stays behind it)")
	check(w != null and w.find_child("Bodytype", true, false) != null and w.find_child("Outfit", true, false) != null, "wardrobe: body type and clothing rows")
	check(w != null and w.find_child("Start", true, false) != null and w.find_child("Back", true, false) != null, "wardrobe: Back and Start game")
	var fem: Button = w.rows.build.buttons[1]
	check(fem.text == "Feminine" and (w.rows.build.buttons[0] as Button).text == "Masculine", "wardrobe: Masculine / Feminine")
	_inside(w.get_node("Panel"), "wardrobe fits 1280x800")
	await shot("03_wardrobe_1280x800")
	# Back (B) returns to the difficulty picker; then forward again and start
	m.get_node("/root/ControllerUI").back()
	await frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	check(m.get_node_or_null("Wardrobe") == null or m.get_node("Wardrobe").is_queued_for_deletion(), "wardrobe: B leaves the new-game wardrobe")
	check(shade != null and shade.get_meta("difficulty_picker", false) and m.title_ui.get_node("Menu").visible, "wardrobe: B returns to the difficulty picker")
	(shade.find_child("Medium", true, false) as Button).pressed.emit()
	await frames(4)
	w = m.get_node("Wardrobe")
	fem = w.rows.build.buttons[1]
	fem.pressed.emit()
	w.step("outfit", 1)
	w.step("outfit", 1)
	var want: Dictionary = w.look.duplicate()
	check(want.build == "female", "wardrobe: choosing Feminine sets the body type")
	(w.find_child("Start", true, false) as Button).pressed.emit()
	await frames(3)
	var d = JSON.parse_string(FileAccess.get_file_as_string("user://slot_3.json")) if FileAccess.file_exists("user://slot_3.json") else null
	check(d is Dictionary, "start: the slot file exists")
	if d is Dictionary:
		check(d.get("appearance", {}).get("build", "") == "female" and d.get("appearance", {}).get("outfit", "") == want.outfit, "start: the slot carries the chosen look")
		check(d.get("outfit", "") == want.outfit, "start: the legacy outfit (crowd riders) matches")
		check(int(d.get("difficulty", 0)) == 1, "start: the slot carries the chosen difficulty (Medium)")
		check(d.get("new_slot", false) and not d.get("free_play", true), "start: a new story slot (the opening scene follows)")
	var idx = JSON.parse_string(FileAccess.get_file_as_string("user://slots.json"))
	check(idx is Dictionary and int(idx.get("active", 0)) == 3, "start: slot 3 is the active slot")
	# phone portrait: the wardrobe stacks the preview over the list and still fits (headless; a window stays 1280x800)
	if not render: await size(720, 1560)
	await _new_host()
	host.menus.show_mode_choice(4)
	await frames(3)
	var sh: Control = host.menus.title_ui.get_node("ModeChoice")
	(sh.find_child("Free play", true, false) if sh.find_child("Free play", true, false) else sh.find_child("Freeplay", true, false)).pressed.emit()
	await frames(4)
	w = host.menus.get_node_or_null("Wardrobe")
	check(w != null and w.new_game, "free play: goes straight to the Wardrobe (no difficulty)")
	if w: _inside(w.get_node("Panel"), "wardrobe fits a phone in portrait")
	if w: w.back()
	await size(1280, 800)
	await frames(2)

func _inside(c: Control, what: String):
	if c == null:
		check(false, what + " (missing)")
		return
	var vr := root.get_visible_rect()
	var r := c.get_global_rect()
	check(vr.grow(1.0).encloses(r), "%s (%s in %s)" % [what, r, vr.size])

# --- 3. per-slot looks --------------------------------------------------------------------------------------------
func _looks():
	var P = load("res://player/player.gd")
	var a := {"build": "male", "outfit": P.ids("outfits")[0], "hair": P.ids("hair")[0], "skin_tone": 1, "hair_colour": 0}
	var b := {"build": "female", "outfit": P.ids("outfits")[2], "hair": P.ids("hair")[3], "skin_tone": 5, "hair_colour": 4}
	write("user://slot_5.json", {"bucks": 10, "owned": [], "found": [], "schema": 2, "appearance": P.normalize(a), "outfit": P.normalize(a).outfit})
	write("user://slot_6.json", {"bucks": 10, "owned": [], "found": [], "schema": 2, "appearance": P.normalize(b), "outfit": P.normalize(b).outfit})
	write(P.SETTINGS, {"appearance": P.normalize({"build": "female", "outfit": P.ids("outfits")[1], "skin_tone": 2})})
	for k in [[5, a], [6, b], [5, a]]:
		write("user://slots.json", {"active": k[0]})
		await _new_host()
		var look: Dictionary = P.saved_look(host.save)
		check(host.SAVE == "user://slot_%d.json" % k[0] and look.build == P.normalize(k[1]).build and look.outfit == P.normalize(k[1]).outfit and look.skin_tone == P.normalize(k[1]).skin_tone,
			"looks: slot %d loads its own look (%s, %s)" % [k[0], look.build, look.outfit])
	# an old save (no appearance) keeps the old global look
	write("user://slots.json", {"active": 1})
	await _new_host()
	var old: Dictionary = P.saved_look(host.save)
	check(old.build == "female" and old.outfit == P.ids("outfits")[1], "looks: an old save falls back to the old global look")
	# the Wardrobe in one slot never changes another slot or the global settings
	write("user://slots.json", {"active": 5})
	await _new_host()
	host.menus.commit_look(P.normalize(b))
	var s6 = JSON.parse_string(FileAccess.get_file_as_string("user://slot_6.json"))
	var st = JSON.parse_string(FileAccess.get_file_as_string(P.SETTINGS))
	var s5 = JSON.parse_string(FileAccess.get_file_as_string("user://slot_5.json"))
	check(s5.appearance.build == "female" and s6.appearance.skin_tone == P.normalize(b).skin_tone and st.appearance.outfit == P.ids("outfits")[1],
		"looks: a wardrobe change stays in its own slot (the global settings look is untouched)")

# --- 4. in game: tutorial, overlap, pause -------------------------------------------------------------------------
func _game():
	write("user://slots.json", {"active": 3})
	if not FileAccess.file_exists("user://slot_3.json"):
		write("user://slot_3.json", {"bucks": 50, "owned": [], "found": [], "free_play": false, "schema": 2, "new_slot": true, "difficulty": 1,
			"appearance": load("res://player/player.gd").normalize({"build": "female"})})
	await _new_host()
	await size(1280, 800)
	host._offline()
	await frames(2)
	host.menus.hide_title()
	host.lifestyle.director.set_process(false)
	root.get_node("Events").active = []
	root.disable_3d = false
	host.save["mission_guidance_hidden"] = false
	var c = host.content
	await settle(1.0 if not render else 25.0)
	if host.cutscenes and host.cutscenes.has_method("active") and host.cutscenes.active() and host.cutscenes.has_method("skip"): host.cutscenes.skip()
	var guide = host.lifestyle.guide
	var ob = guide.onboarding
	var p = host.me()
	check(p != null and p.appearance.get("build", "") == "female", "game: the new slot's rider wears its own look")
	# --- the slot picture is taken with every 2D layer hidden (the HUD and its minimap re-show themselves each frame)
	var SI = load("res://ui/slot_info.gd")
	var hud0 = host.get_node("HUD")
	var hidden: Array = SI.hide_2d(self)
	hud0._process(0.016)
	check(not hud0.visible and not hud0.minimap.is_visible_in_tree(), "capture: the HUD and minimap stay hidden for the grab")
	check(hidden.size() > 3 and hidden.all(func(l): return not l.visible), "capture: every 2D layer is hidden for the grab (%d)" % hidden.size())
	SI.show_2d(self, hidden)
	hud0._process(0.016)
	check(hud0.visible, "capture: the HUD returns after the grab")
	var flat := Image.create(320, 180, false, Image.FORMAT_RGB8)
	flat.fill(Color(0.3, 0.5, 0.25))
	check(not SI.varied(flat), "capture: a flat frame (grass close up) is never saved")
	# --- map open cost (PERF): warm under the loading still (main.begin does this), then the open frame
	check(host.map.has_method("warm"), "map: warm() exists (main.begin calls it after the shader warm-up)")
	var tw0 := Time.get_ticks_usec()
	host.map.warm()
	var warm_ms := (Time.get_ticks_usec() - tw0) / 1000.0
	var opens := []
	var bases := []
	for i in 3:
		await frames(5)
		var b0 := Time.get_ticks_usec()  # the same two frames with the map shut: the game's own cost here
		await process_frame
		await process_frame
		bases.append((Time.get_ticks_usec() - b0) / 1000.0)
		var t0 := Time.get_ticks_usec()
		host.map.visible = true
		await process_frame
		await process_frame
		opens.append((Time.get_ticks_usec() - t0) / 1000.0 - bases[-1])
		host.map.visible = false
		await frames(3)
	print("B39_UI MAP warm %.0f ms, open cost over the shut-map frames %s ms (headless)" % [warm_ms, str(opens.map(func(x): return snappedf(x, 0.1)))])
	check(opens[0] < 60.0, "map: the first open after warm-up no longer freezes (+%.1f ms; was 230-310 ms)" % opens[0])
	check(opens[1] < 30.0 and opens[2] < 30.0, "map: later opens are cheap (+%.1f / +%.1f ms; were 50-70 ms)" % [opens[1], opens[2]])
	# --- tutorial
	ob.auto_check = false
	ob.stage = ""
	ob.fresh = true
	host.save.erase("first_steps")
	c.st().quests = {}
	c.start_quest("q_mike_pizza")  # DIFFICULTY: quest state only through start_quest (step / n / v / tier)
	host.save["quests"] = c.st().quests
	host.msg = ""
	if FileAccess.file_exists(ob.DEVICE_FILE): DirAccess.remove_absolute(ob.DEVICE_FILE)
	for i in 4: ob.tick(0.5)
	check(ob.stage == "tips", "tutorial: starts on a new story slot during Mike's first job")
	for i in 4: ob.tick(0.5)
	check(ob.panel.visible and ob.title.text == "Hold to sprint", "tutorial: first tip is Sprint (%s)" % ob.title.text)
	var PR = load("res://ui/input_prompts.gd")
	PR.last_device = "pad"
	ob._render()
	var pad_text: String = ob.body.text
	PR.last_device = "kb"
	ob._render()
	check(pad_text.contains("RT") and ob.body.text.contains("Shift"), "tutorial: the glyph text follows the device (pad: %s)" % pad_text)
	await shot("04_tutorial_tip_1280x800")
	check(p.parked == false, "tutorial: never parks the rider (non-blocking)")
	ob.tick(0.2)
	check(ob.title.text == "Hold to sprint" and ob._done_t <= 0.0, "tutorial: Sprint waits for the action")
	Input.action_press("sprint")
	for i in 8: ob.tick(0.2)  # b40 CAMTUNE: a tip stays up >= READ_S (1.5 s) before its tick
	Input.action_release("sprint")
	check(ob._done_t > 0.0 or ob.index == 1, "tutorial: holding Sprint finishes the tip")
	for i in 8: ob.tick(0.5)
	check(ob.index == 1 and ob.title.text == "Jump over curbs", "tutorial: next is Jump (%s)" % ob.title.text)
	var ev := InputEventAction.new()
	ev.action = "jump"
	ev.pressed = true
	ob._input(ev)
	for i in 8: ob.tick(0.5)
	check(ob.index == 2 and ob.title.text == "Open the map", "tutorial: Jump done, next is the map (%s)" % ob.title.text)
	host.map.visible = true
	ob.tick(0.1)
	host.map.visible = false
	for i in 8: ob.tick(0.5)
	check(ob.index == 3 and ob.title.text == "Take a picture", "tutorial: map done, next is the picture (%s)" % ob.title.text)
	for i in 3: ob.tick(0.5)  # b40 CAMTUNE: the picture counts once its tip is on screen
	ob.photo_taken()
	for i in 8: ob.tick(0.5)
	check(ob.stage == "done" and host.save.get("first_steps", "") == "done", "tutorial: a saved postcard finishes it; remembered in the save")
	# skip path
	ob.start_tips()
	for i in 4: ob.tick(0.5)
	ob.skip()
	check(ob.stage == "done" and not ob.panel.visible, "tutorial: Skip ends it at once")
	# --- overlap: everything at once
	c.st().quests = {}
	host.save["quests"] = {}
	await _flood()
	await shot("05_hud_tip_card_toast_1280x800")
	_no_overlap("1280x800")
	if render:  # the queued info card takes its turn once the tutorial tip and the toasts are done
		host.lifestyle.guide.onboarding.skip()
		await settle(7.5)
		_no_overlap("1280x800 later", 1)
		await shot("05b_hud_info_card_turn_1280x800")
	await size(1920, 1080)
	await settle(0.3)
	await _flood()
	_no_overlap("1920x1080")
	# phone portrait with the touch controls
	await size(720, 1560)
	var hud = host.get_node("HUD")
	if hud.touch == null:
		hud.touch = load("res://ui/touch_controls.gd").new()
		hud.root.add_child(hud.touch)
	await settle(0.3)
	await _flood()
	_no_overlap("phone portrait 720x1560 + touch")
	await size(1560, 720)
	await settle(0.3)
	await _flood()
	_no_overlap("phone landscape 1560x720 + touch")
	hud.touch.queue_free()
	hud.touch = null
	await size(1280, 800)
	await settle(0.3)
	# --- pause: difficulty and the slot line
	host.menus.open_pause()
	await frames(4)
	var row: Node = host.menus.pause_ui.find_child("Difficulty", true, false)
	check(row != null, "pause: a Difficulty row in the Game tab")
	if row:
		var D = load("res://content/difficulty.gd") if ResourceLoader.exists("res://content/difficulty.gd") else null
		check((row.find_child("Medium", true, false) as Button).button_pressed, "pause: the current level (Medium) is selected")
		(row.find_child("Hard", true, false) as Button).pressed.emit()
		await frames(1)
		check(int(host.save.get("difficulty", 0)) == 2 and (D == null or D.level(host) == 2), "pause: choosing Hard changes the level at once")
		check(not (row.find_child("Blurb", true, false) as Label).visible, "pause: b40 no level description")
		var note: Label = row.find_child("Note", true, false)
		check(note != null and note.text.begins_with("Changes apply to your next objective"), "pause: the note under the selector")
	check(host.save.get("slot_meta") is Dictionary, "pause: the slot's mission line is written for the slot list (%s)" % str(host.save.get("slot_meta")))
	await shot("06_pause_game_1280x800")
	host.menus.close_pause()
	# DIFFICULTY's reward line on the victory card, and the arrows rule in the guide
	var mc = c.victory()
	mc.celebrate({"title": "Check Medium", "bucks": 125, "base_bucks": 100, "difficulty": "Medium"})
	await frames(3)
	var chip_text := func() -> String:
		var out := ""
		for l in mc.chips.find_children("*", "Label", true, false): out += (l as Label).text + "|"
		return out
	check(chip_text.call().contains("+125 Rabbit Bucks · Medium"), "victory: Medium names the level on the reward line (%s)" % chip_text.call())
	await settle(0.4)
	_no_overlap("1280x800 with the victory card", 2)  # the card and the small map: everybody else waits
	if mc.has_method("dismiss"): mc.dismiss()
	await settle(1.0)
	mc.celebrate({"title": "Check Easy", "bucks": 100, "base_bucks": 100, "difficulty": "Easy"})
	await settle(1.0)
	check(chip_text.call().contains("+100 Rabbit Bucks|") and not chip_text.call().contains("· Easy"), "victory: Easy keeps the plain reward line (%s)" % chip_text.call())
	if mc.has_method("dismiss"): mc.dismiss()
	await settle(1.0)
	check(FileAccess.get_file_as_string("res://ui/mission_guide.gd").contains("road.show_arrows(_diff_level())"), "guide: ground arrows follow road.show_arrows(level)")
	var pt := float(host.save.get("playtime_s", 0.0))
	await settle(0.5)
	check(float(host.save.get("playtime_s", 0.0)) > pt, "play time counts while the game runs")
	if render:  # the pause grabbed this slot's picture: back to the title and look at the list
		await settle(1.0)
		check(FileAccess.file_exists("user://slot_3_thumb.jpg"), "pause: the slot picture was saved")
		host.to_title()
		await frames(4)
		host.menus.show_slots(false)
		await frames(4)
		await shot("07_slots_with_picture_1280x800")

# Trigger every transient panel at once.
func _flood():
	var info = host.get_node("InfoCards")
	info.dismiss()
	info.state().hidden = false
	info.remember("place:check_%d" % randi(), "Falls Park on the Reedy", "Liberty Bridge curves over the falls: a 355-foot suspension bridge.")
	var guide = host.lifestyle.guide
	guide.peek()
	host.msg = "A toast from main.msg %d" % randi()
	guide.lore_notes.show_note({"title": "Textile Crescent", "text": "Greenville was once called the Textile Center of the World.", "source": "check"})
	var ix := root.get_node_or_null("Interact")
	if ix and ix.explore and ix.explore.has_method("show_toast"): ix.explore.show_toast("Journal", "A heron by the falls", "Saved to your journal", 6.0)
	var prog = host.lifestyle.get("progression")
	if prog and prog.has_method("toast"): prog.toast("New gear", "Check-run helmet")
	var ob = guide.onboarding
	ob.start_tips()
	for i in 4: ob.tick(0.5)
	host.hud_prompt = "F to talk to Main St Mike"
	await settle(1.2)

func _no_overlap(where: String, at_least := 3):
	var lay = host.get_node("HUD").get_node("UILayout")
	var rects: Array = lay.visible_rects()
	# independently: every registered panel that is drawn and on screen, by its real rect
	var real := []
	var vr := root.get_visible_rect()
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and LAYOUT.showing(e.c) and vr.intersects(e.c.get_global_rect()) and not LAYOUT.held(e.c):
			real.append([e.c, e.c.get_global_rect()])
	var bad := []
	for i in real.size():
		for j in range(i + 1, real.size()):
			if real[i][1].grow(-1.0).intersects(real[j][1]):
				bad.append("%s × %s" % [real[i][0].name, real[j][0].name])
	var names := real.map(func(r): return str(r[0].name))
	check(bad.is_empty(), "layout %s: no two visible transient panels overlap (%d visible: %s) %s" % [where, real.size(), ", ".join(names), str(bad)])
	check(real.size() >= at_least, "layout %s: several panels really were up at once (%d)" % [where, real.size()])
	var notices := 0
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and e.group == "notice" and LAYOUT.showing(e.c) and not LAYOUT.held(e.c) and vr.intersects(e.c.get_global_rect()): notices += 1
	check(notices <= 1, "layout %s: one notice at a time (%d)" % [where, notices])
	# One voice at a time: beside what D-pad up shows together (guide.peek() asks for it), at most one panel speaks.
	var voices := []
	for e in LAYOUT.entries:
		if is_instance_valid(e.c) and e.voice >= 0 and e.voice not in LAYOUT.TOGETHER and LAYOUT.showing(e.c) and not LAYOUT.held(e.c) and vr.intersects(e.c.get_global_rect()): voices.append(str(e.c.name))
	check(voices.size() <= 1, "layout %s: one voice at a time (%s)" % [where, ", ".join(voices)])
