extends SceneTree
# b51 title fit (Bennett: the 2.24.0 title ran off the bottom of the Steam Deck). For each screen size / UI size:
# Steam Deck 1280x800 at Standard / Large / Larger, 1920x1080, a phone in portrait and landscape: build the title and
# assert every focusable control is fully on screen, then walk the column with the D-pad and reach every item.
# Also the Play with Friends screens (Join a friend online with the letter keys, Play on this screen) and Settings:
# every control the D-pad lands on is on screen (scrolling lists bring it into view). The Join flow types a code with
# the on-screen keys (real pressed signals) and presses Join.
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../tools/check_b51_title.gd [-- --render=DIR]
const CONFIGS := [
	["deck_standard", Vector2i(1280, 800), 1.0],
	["deck_large", Vector2i(1280, 800), 1.2],
	["deck_larger", Vector2i(1280, 800), 1.32],
	["desktop_1080p", Vector2i(1920, 1080), 1.0],
	["phone_portrait", Vector2i(1080, 2400), 1.15],
	["phone_landscape", Vector2i(2400, 1080), 1.15],
]
var fails := 0
var host: Node
var cui: Node
var render_dir := ""

func ok(c: bool, what: String):
	print(("TITLE PASS " if c else "TITLE FAIL ") + what)
	if not c: fails += 1

func _initialize(): call_deferred("run")

func frames(n := 3):
	for i in n: await process_frame

func settle(sec := 0.35):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0): await process_frame

func pad(button: int):
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0
		e.button_index = button
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame
	await frames(2)

func on_screen(c: Control) -> bool:
	var vis := Rect2(Vector2.ZERO, root.get_visible_rect().size).grow(1.0)
	return vis.encloses(c.get_global_rect())

func focused() -> Control:
	return root.gui_get_focus_owner()

func shot(name: String):
	if render_dir == "": return
	await frames(8)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(render_dir.path_join(name + ".png"))
	print("TITLE STILL ", name)

# D-pad down through a screen: every control landed on is fully on screen; returns the names reached.
func walk(tag: String, top: Node, steps := 60) -> Dictionary:
	var seen := {}
	var off := []
	for i in steps:
		var f := focused()
		if f == null or not (f == top or top.is_ancestor_of(f)): break
		await frames(3)  # follow_focus scrolls it into view
		if not on_screen(f): off.append("%s %s" % [f.name, f.get_global_rect()])
		seen[String(f.name)] = true
		await pad(JOY_BUTTON_DPAD_DOWN)
		var g := focused()
		if g == f:  # bottom of a column: try right (a row of keys / footer buttons)
			await pad(JOY_BUTTON_DPAD_RIGHT)
			if focused() == f: break
	ok(off.is_empty(), "%s: every control the D-pad reaches is on screen %s" % [tag, " ".join(off.slice(0, 4))])
	return seen

func run():
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--render="): render_dir = a.trim_prefix("--render=")
	if render_dir != "": DirAccess.make_dir_recursive_absolute(render_dir)
	OS.set_environment("SRS_RELAY_URL", "ws://127.0.0.1:9/")  # Join fails fast: nothing listens there
	load("res://world/env.gd").save_quality("Basic")
	FileAccess.open("user://slot_1.json", FileAccess.WRITE).store_string(JSON.stringify({"bucks": 10, "owned": [], "found": [], "schema": 2}))
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	cui = root.get_node("ControllerUI")
	if not FileAccess.file_exists(host.SAVE):  # Continue is live
		FileAccess.open(host.SAVE, FileAccess.WRITE).store_string(JSON.stringify({"bucks": 10, "owned": [], "found": [], "schema": 2}))
	cui.pad_active = true
	var base := root.content_scale_factor
	for cfg in CONFIGS:
		var tag: String = cfg[0]
		if render_dir != "" and tag.begins_with("deck"):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(cfg[1])
		root.size = cfg[1]
		root.content_scale_factor = base * float(cfg[2])
		host.menus.show_title()
		await frames(4)
		await settle()
		var t: Control = host.menus.title_ui
		var vis := root.get_visible_rect().size
		print("TITLE %s visible %s" % [tag, vis])
		var ctl: Array[Control] = []
		cui._focusables(t, ctl)
		var off := ctl.filter(func(c): return not on_screen(c)).map(func(c): return "%s %s" % [c.name, c.get_global_rect()])
		ok(ctl.size() == 4 and off.is_empty(), "%s: all %d title controls on screen %s" % [tag, ctl.size(), " ".join(off)])
		var menu: Control = t.get_node("Menu")
		ok(on_screen(menu), "%s: the menu column %s fits %s" % [tag, menu.get_global_rect(), vis])
		await shot(tag + "_title")
		# D-pad: from the first item down to Quit, every item reached
		t.get_node("Menu/Continue").grab_focus()
		var seen := {}
		for i in 12:
			var f := focused()
			if f == null: break
			seen[String(f.name)] = true
			await pad(JOY_BUTTON_DPAD_DOWN)
		var want := ["Continue", "Play", "Settings", "Quit"]
		var missing := want.filter(func(n): return not seen.has(n))
		ok(missing.is_empty(), "%s: D-pad reaches every title item (missing %s)" % [tag, missing])
		# Settings beside the column: what the D-pad lands on is on screen
		t.get_node("Menu/Settings").grab_focus()
		await pad(JOY_BUTTON_A)
		await settle()
		var sets: Control = t.get_node("SettingsPanel")
		ok(sets.visible and cui.screen() == sets, "%s: Settings opens as its own screen" % tag)
		if tag == "deck_large": await shot(tag + "_settings")
		await walk(tag + " settings", sets, 40)
		await pad(JOY_BUTTON_B)
		await settle()
		ok(not sets.visible and focused() == t.get_node("Menu/Settings"), "%s: B closes Settings, focus back on Settings" % tag)
		t.get_node("Menu/Play").grab_focus()
		await pad(JOY_BUTTON_A)
		await settle()
		ctl.clear()
		cui._focusables(t,ctl)
		ok(ctl.size()>=6 and ctl.all(func(c):return on_screen(c)), "%s: mode list fits" % tag)
		var modes := await walk(tag+" modes",menu)
		for id in ["NewGame","FreePlay","PartyMode","GameSlots","Friends","Back"]:
			ok(modes.has(id),"%s: %s reachable" % [tag,id])
		# Play with Friends
		t.get_node("Menu/Friends").grab_focus()
		await pad(JOY_BUTTON_A)
		await settle()
		var shade: Control = t.get_node_or_null("ModeChoice")
		ok(shade != null and shade.get_meta("screen", "") == "friends" and cui.screen() == shade, "%s: Play with Friends opens" % tag)
		if shade == null: continue
		if tag == "deck_large": await shot(tag + "_friends")
		var fs := await walk(tag + " friends", shade)
		ok(fs.has("JoinFriend") and fs.has("PlayHere") and fs.has("Competitive") and fs.has("Back"), "%s: online / local / competitive / Back reachable %s" % [tag, fs.keys()])
		shade.find_child("PlayHere", true, false).grab_focus()
		await pad(JOY_BUTTON_A)
		await settle()
		shade = t.get_node_or_null("ModeChoice")
		ok(shade != null and shade.get_meta("screen", "") == "play_here", "%s: Play on this screen opens" % tag)
		if shade:
			# This lobby has a per-controller pointer independent of GUI focus.
			var hands = shade.get_meta("coop_lobby").hands
			var ph := {}
			hands.point_to(0,shade.find_child("HostWardrobe",true,false))
			for step in 12:
				var target = hands.target_at(hands.hands[0].position)
				if target:
					ph[str(target.name)] = true
					if target.name=="Back": break
				await pad(JOY_BUTTON_DPAD_DOWN)
			ok(ph.has("Continue") and ph.has("ChooseGame") and ph.has("Back"), "%s: Continue / Choose a game / Back reachable %s" % [tag, ph.keys()])
		await pad(JOY_BUTTON_B)
		await settle()
		shade = t.get_node_or_null("ModeChoice")
		ok(shade != null and shade.get_meta("screen", "") == "friends", "%s: B goes back to Play with Friends" % tag)
		if shade == null: continue
		shade.find_child("JoinFriend", true, false).grab_focus()
		await pad(JOY_BUTTON_A)
		await settle()
		shade = t.get_node_or_null("ModeChoice")
		ok(shade != null and shade.get_meta("screen", "") == "join_friend", "%s: Join a friend opens" % tag)
		if shade == null: continue
		if tag == "deck_large" or tag == "deck_larger": await shot(tag + "_join")
		ok(focused() != null and String(focused().name) == "KeyA", "%s: the letter keys have focus (%s)" % [tag, focused().name if focused() else "none"])
		var keys := shade.find_child("Keys", true, false)
		var offk := keys.get_children().filter(func(k): return not on_screen(k)).map(func(k): return k.name)
		var join: Button = shade.find_child("Join", true, false)
		var lan_t: Button = shade.find_child("LanToggle", true, false)
		ok(offk.is_empty() and on_screen(join) or (offk.is_empty() and shade.find_child("Body", true, false).get_parent() is ScrollContainer), "%s: keys on screen %s" % [tag, offk])
		var js := await walk(tag + " join", shade, 80)
		ok(js.has("Join") and js.has("LanToggle") and js.has("Back"), "%s: Join, Join on local network and Back reachable by D-pad" % tag)
		# type a code with the pad: A on K, then D-pad to the others, by their real pressed signals
		var code: LineEdit = shade.find_child("JoinCode", true, false)
		code.text = ""
		for ch in "K7Q2X":
			(keys.get_node("Key" + ch) as Button).grab_focus()
			await pad(JOY_BUTTON_A)
		ok(code.text == "K7Q2X", "%s: on-screen keys type the code (%s)" % [tag, code.text])
		(shade.find_child("Delete", true, false) as Button).pressed.emit()
		ok(code.text == "K7Q2", "%s: Delete removes a character" % tag)
		join.pressed.emit()
		await frames(2)
		var st: Label = shade.find_child("CoopStatus", true, false)
		ok(st != null and st.text.contains("5 characters"), "%s: a short code says so (%s)" % [tag, st.text if st else ""])
		if tag == "deck_large":
			code.text = "K7Q2X"
			join.pressed.emit()
			var net := root.get_node("Net")
			var t0 := Time.get_ticks_msec()
			while net._busy and Time.get_ticks_msec() - t0 < 15000: await process_frame
			await frames(3)
			ok(st.text != "" and not net.online(), "join with a code: a clear answer from the online server (%s)" % st.text)
		lan_t.pressed.emit()
		await settle()
		var lan: Control = shade.find_child("LanCode", true, false)
		ok(lan != null and lan.is_visible_in_tree(), "%s: Join on local network shows the network code field" % tag)
		await pad(JOY_BUTTON_B)
		await settle()
		await pad(JOY_BUTTON_B)
		await settle()
		ok(t.get_node_or_null("ModeChoice") == null and focused() == t.get_node("Menu/Friends"), "%s: B, B back to the title on Play with Friends (%s)" % [tag, focused().name if focused() else "none"])
	# Party enters its own lobby directly and frees the title.
	host.menus.show_friends()
	await settle()
	host.menus.title_ui.find_child("Competitive",true,false).grab_focus()
	await pad(JOY_BUTTON_A)
	await settle()
	ok(host.party_session and is_instance_valid(host.competitive_party().panel),"Friends opens the Party lobby without a slot")
	print("TITLE_FIT %s (%d failed)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails else 0)
