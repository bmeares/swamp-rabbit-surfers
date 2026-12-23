extends RefCounted
# Title screen and the New Game flow, before any world exists (from check_b39_ui.gd "_title_flow"):
# slot list rows, New Game → Story → difficulty (Easy focused) → Wardrobe → Start writes the slot (look + level),
# Back / B walks back one step, and the panels fit 1280x800 and a phone in portrait.

var s
var host: Node

func _new_host():
	if host and is_instance_valid(host):
		host.free()
		await s.frames(2)
	if s.has_meta("start_slot"): s.remove_meta("start_slot")
	host = load("res://main.tscn").instantiate()
	# Exercise real menus/save selection without spawning a second world that this
	# title-only fixture would immediately destroy mid-await. Boot is tested next.
	host.set_script(load("res://../tools/smoke/title_host.gd"))
	s.root.add_child(host)
	await s.frames(3)
	var quick: Dictionary=load("res://party/quick_start.gd").selection(["1"],{"kind":"soccer","course":"unity","config":{"format":"cup"}}, {"1":{"name":"Rider"}})
	s.check(host.menus.title_ui.get_node_or_null("Menu/QuickParty")==null and quick.config.participants.size()==2 and quick.config.participants[1].type=="bot","title omits Quick Party and the full Party setup retains a solo opponent")
	host.menus.show_play_here()
	await s.frames(3)
	var pairing: Control=host.menus.title_ui.get_node("ModeChoice")
	var mini: Node=pairing.find_child("CoopMiniLobby",true,false)
	s.check(mini!=null and mini.find_child("HostWardrobe",true,false)!=null and pairing.find_child("ChooseGame",true,false)!=null and pairing.has_meta("coop_lobby"),"local co-op offers player pairing, wardrobe and controller hands before selecting a game")
	host.menus._close_slots(pairing,false)
	await s.frames(2)

func _inside(c: Control, what: String):
	if c == null:
		s.check(false, what + " (missing)")
		return
	var vr: Rect2 = s.root.get_visible_rect()
	s.check(vr.grow(1.0).encloses(c.get_global_rect()), "%s (%s in %s)" % [what, c.get_global_rect(), vr.size])

# Story and Free Play separate everyday outfits from face and hair. Confirm
# its primary actions/tabs stay outside the scroll, and every picker is reachable.
func _start_visible(wd: Control):
	var k0: float = s.root.content_scale_factor
	for c in [[1280, 800, 1.0], [1280, 800, 1.2], [1280, 800, 1.32], [1280, 720, 1.0], [2400, 1080, 1.15], [2400, 1080, 1.15 * 1.32]]:
		s.root.size = Vector2i(c[0], c[1])
		s.root.content_scale_factor = c[2]
		wd.select_tab(true)
		await s.frames(3)
		var vr: Rect2 = s.root.get_visible_rect().grow(1.0)
		var st: Control = wd.find_child("Start", true, false)
		var tabs: Control = wd.find_child("WardrobeTabs", true, false)
		var label: String = "wardrobe at %dx%d x%.2f" % [c[0], c[1], c[2]]
		s.check(st != null and st.is_visible_in_tree() and vr.encloses(st.get_global_rect()) and vr.encloses(wd.panel.get_global_rect()) and vr.encloses(wd.footer.get_global_rect()),
			label + ": panel and pinned Start stay on screen")
		s.check(tabs != null and tabs.is_visible_in_tree() and vr.encloses(tabs.get_global_rect()) and not wd.scroll.is_ancestor_of(tabs) and not wd.scroll.is_ancestor_of(wd.footer) and st != null and wd.footer.is_ancestor_of(st) and wd.scroll.is_ancestor_of(wd.rows_box),
			label + ": Story keeps the tabs and actions outside the picker scroll")
		var reachable := true
		for key in ["outfit","build","skin_tone","hair","hair_colour","face","glasses","glasses_colour"]:
			if key in ["outfit","build","glasses"]:
				wd.tab_buttons[["outfit","build","glasses"].find(key)].pressed.emit()
				if key=="glasses": wd.set_value("glasses","halfrim")
				await s.frames(3)
			var row: Dictionary = wd.rows[key]
			reachable = reachable and row.box.is_visible_in_tree() and not row.buttons.is_empty()
			for choice: Button in row.buttons:
				choice.grab_focus();wd.scroll.ensure_control_visible(choice)
				await s.frames(2)
				reachable = reachable and choice.is_visible_in_tree() and wd.scroll.get_global_rect().grow(1.5).encloses(choice.get_global_rect())
		s.check(reachable and st != null and vr.encloses(st.get_global_rect()),label + ": normal look choices remain reachable with Start pinned")
		wd.set_value("glasses","none")
		wd.select_tab(false)
		await s.frames(2)
		s.check(not wd.rows.has("costume") and not wd.rows.has("head") and wd.rows.build.box.is_visible_in_tree() and wd.rows.face.box.is_visible_in_tree(),label + ": Story has no costume closet or novelty hats")
		wd.scroll.scroll_vertical = 0
		await s.frames(2)
	s.root.size = Vector2i(1280, 800)
	s.root.content_scale_factor = k0
	await s.frames(2)

func _txt(row: Node, n: String) -> String:
	var l: Label = row.find_child(n, true, false) if row else null
	return l.text if l else ""

# b40 ABI3: the bootstrap's launch banner on the real title: inside the title Control (so the pad / keyboard focus cycle
# reaches it), on screen, clear of the menu column, and Dismiss removes it. The channel is set directly (no network).
func _launch_banner(m):
	var gu: Node = s.root.get_node_or_null("GameUpdate")
	if gu == null or not gu.has_method("_place_banner"):
		s.check(false, "GameUpdate has the ABI-3 launch banner")
		return
	var keep: Dictionary = gu.channel
	gu.channel = {"message": {"id": "smoke-banner", "text": "Smoke banner: a new version needs a fresh install.", "severity": "warning", "url": "https://swamprabbitsurfers.com/"}}
	gu._place_banner()
	await s.frames(3)
	var b: Control = m.title_ui.find_child("LaunchBanner", true, false)
	var vr: Rect2 = s.root.get_visible_rect().grow(1.0)
	s.check(b != null and vr.encloses(b.get_global_rect()), "launch banner on the title, on screen (%s)" % [b.get_global_rect() if b else null])
	var menu: Control = m.title_ui.get_node_or_null("Menu")
	s.check(b != null and menu != null and not b.get_global_rect().intersects(menu.get_global_rect()), "launch banner clear of the menu column")
	var cui: Node = s.root.get_node_or_null("ControllerUI")
	var ctl: Array[Control] = []
	if cui: cui._focusables(m.title_ui, ctl)
	s.check(b != null and ctl.any(func(c): return b.is_ancestor_of(c) and c.name == "Dismiss") and ctl.any(func(c): return b.is_ancestor_of(c) and c.name == "Link"),
		"banner Link / Dismiss are in the title's pad focus cycle")
	if b: (b.find_child("Dismiss", true, false) as Button).pressed.emit()
	await s.frames(2)
	s.check(m.title_ui.find_child("LaunchBanner", true, false) == null, "Dismiss removes the banner")
	gu.channel = keep
	gu._session_dismissed.erase("msg:smoke-banner")
	gu._dismissed.erase("msg:smoke-banner")

func run(smoke) -> void:
	s = smoke
	load("res://world/env.gd").save_quality("Basic")
	s.root.size = Vector2i(1280, 800)
	s.write_json("user://slot_1.json", {"bucks": 1234, "owned": ["bike"], "found": [], "free_play": false, "difficulty": 1, "schema": 2,
		"quests": {"q_mike_pizza": {"step": 1}}, "done": [], "rabbit_ears": ["a", "b"], "time": {"day": 2, "season": "spring", "hour": 9.0}})
	s.write_json("user://slot_2.json", {"bucks": 40, "owned": [], "found": [], "free_play": true, "schema": 2, "playtime_s": 4000.0,
		"time": {"day": 0, "season": "winter", "hour": 22.0}})
	var img := Image.create(320, 180, false, Image.FORMAT_RGB8)
	img.fill(Color(0.2, 0.5, 0.3))
	img.save_jpg("user://slot_2_thumb.jpg")
	s.write_json("user://slots.json", {"active": 1, "legacy_migrated": true})
	await _new_host()
	# A/B must match even when Bluetooth gives the Deck a nonzero device ID.
	var shared_menu_bindings := true
	for device in [0, 3, 7]:
		for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B], ["ui_down", JOY_BUTTON_DPAD_DOWN]]:
			var event := InputEventJoypadButton.new()
			event.device = device
			event.button_index = pair[1]
			event.pressed = true
			shared_menu_bindings = shared_menu_bindings and event.is_action_pressed(pair[0])
	s.check(shared_menu_bindings, "all controller IDs can confirm, back and navigate menus")

	var m = host.menus
	s.check(m.title_ui != null and m.title_ui.get_node_or_null("Menu/Wardrobe") == null, "title screen up, no global Wardrobe button")
	await _launch_banner(m)
	m.show_slots(false)
	await s.frames(4)
	var shade: Control = m.title_ui.get_node_or_null("ModeChoice")
	if not s.check(shade != null, "the slot list opens"): return
	var r1: Node = shade.find_child("Slot1", true, false)
	var r2: Node = shade.find_child("Slot2", true, false)
	var r3: Node = shade.find_child("Slot3", true, false)
	var t1: TextureRect = r1.find_child("Thumb", true, false) if r1 else null
	var t2: TextureRect = r2.find_child("Thumb", true, false) if r2 else null
	s.check(t1 != null and t1.get_meta("placeholder", false) and t2 != null and not t2.get_meta("placeholder", true), "slot pictures: placeholder for an old save, the picture when there is one")
	s.check(_txt(r1, "Headline").contains("STORY") and _txt(r1, "Headline").contains("MEDIUM"), "slot row: mode and difficulty (%s)" % _txt(r1, "Headline"))
	s.check(_txt(r1, "Mission").contains("Hot Pizza, Cool Ride") and _txt(r1, "Mission").contains("Step 2 of 2"), "slot row: mission and step (%s)" % _txt(r1, "Mission"))
	s.check(_txt(r1, "World") == "Day 3  ·  Spring  ·  Morning" and _txt(r1, "Stats").contains("1,234 Rabbit Bucks") and _txt(r1, "Stats").contains("2 ears"), "slot row: day / season / time, bucks, ears (%s | %s)" % [_txt(r1, "World"), _txt(r1, "Stats")])
	s.check(_txt(r2, "Headline").contains("FREE PLAY") and _txt(r2, "World").contains("1h 06m played") and _txt(r3, "Mission").contains("Empty"), "free play row with play time; an empty slot offers a new game")
	_inside(shade.get_node_or_null("Center/Panel"), "slot list fits 1280x800")
	s.root.size = Vector2i(720, 1560)
	await s.frames(4)
	_inside(shade.get_node_or_null("Center/Panel"), "slot list fits a phone in portrait")
	s.root.size = Vector2i(1280, 800)
	await s.frames(2)
	m.get_node("/root/ControllerUI").back()
	await s.frames(2)
	s.check(m.title_ui.get_node_or_null("ModeChoice") == null, "Back / B closes the slot list")
	# New Game: first empty slot → Story → difficulty → Wardrobe → Start
	m.show_slots(true)
	await s.frames(4)
	shade = m.title_ui.get_node("ModeChoice")
	var fo: Control = s.root.gui_get_focus_owner()
	var slot3: Node = shade.find_child("Slot3", true, false)
	s.check(fo != null and slot3 != null and slot3.is_ancestor_of(fo), "New Game: focus on the first empty slot")
	(slot3.find_child("Choose", true, false) as Button).pressed.emit()
	await s.frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	if not s.check(shade != null and shade.find_child("Story", true, false) != null, "New Game: Story / Free play choice"): return
	(shade.find_child("Story", true, false) as Button).pressed.emit()
	await s.frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	var easy: Button = shade.find_child("Easy", true, false) if shade else null
	s.check(shade != null and shade.get_meta("difficulty_picker", false) and easy != null and shade.find_child("Medium", true, false) != null and shade.find_child("Hard", true, false) != null,
		"the difficulty picker follows Story: Easy, Medium, Hard")
	await s.frames(2)
	s.check(easy != null and s.root.gui_get_focus_owner() == easy and not (easy.find_child("Blurb", true, false) as Label).visible, "Easy is focused (the default); b40: no level descriptions")
	_inside(shade.get_node_or_null("Center/Panel"), "difficulty picker fits 1280x800")
	m.get_node("/root/ControllerUI").back()
	await s.frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	s.check(shade != null and shade.find_child("Story", true, false) != null and not shade.get_meta("difficulty_picker", false), "B goes back from the difficulty picker to Story / Free play")
	(shade.find_child("Story", true, false) as Button).pressed.emit()
	await s.frames(3)
	shade = m.title_ui.get_node("ModeChoice")
	(shade.find_child("Medium", true, false) as Button).pressed.emit()
	await s.frames(4)
	var wd: Control = m.get_node_or_null("Wardrobe")
	if not s.check(wd != null and wd.new_game and wd.find_child("Bodytype", true, false) != null and wd.find_child("Outfit", true, false) != null and wd.find_child("Start", true, false) != null,
		"the Wardrobe (body type, clothing, Start) opens after the difficulty"): return
	_inside(wd.get_node_or_null("Panel"), "wardrobe fits 1280x800")
	await _start_visible(wd)
	m.get_node("/root/ControllerUI").back()
	await s.frames(3)
	shade = m.title_ui.get_node_or_null("ModeChoice")
	s.check(shade != null and shade.get_meta("difficulty_picker", false), "B leaves the wardrobe back to the difficulty picker")
	(shade.find_child("Medium", true, false) as Button).pressed.emit()
	await s.frames(4)
	wd = m.get_node("Wardrobe")
	(wd.rows.build.buttons[1] as Button).pressed.emit()
	wd.step("outfit", 1)
	var want: Dictionary = wd.look.duplicate()
	(wd.find_child("Start", true, false) as Button).pressed.emit()
	await s.frames(3)
	var d = s.raw("user://slot_3.json") if FileAccess.file_exists("user://slot_3.json") else null
	s.check(d is Dictionary and d.get("appearance", {}).get("build", "") == "female" and d.get("appearance", {}).get("outfit", "") == want.outfit and int(d.get("difficulty", 0)) == 1
		and d.get("new_slot", false) and not d.get("free_play", true), "Start writes slot 3: the chosen look, Medium, a new story slot (%s)" % [d])
	var idx = s.raw("user://slots.json")
	s.check(idx is Dictionary and int(idx.get("active", 0)) == 3, "slot 3 is the active slot")
	s.check(host.begin_requests.size() == 1 and host.SAVE == "user://slot_3.json" and not host.has_node("World"),
		"Start dispatches one world-load request for the selected slot")
	# Free play skips the difficulty; the wardrobe fits a phone in portrait
	s.root.size = Vector2i(720, 1560)
	await _new_host()
	host.menus.show_mode_choice(4)
	await s.frames(3)
	var sh: Control = host.menus.title_ui.get_node("ModeChoice")
	var fp: Button = sh.find_child("Free play", true, false) if sh.find_child("Free play", true, false) else sh.find_child("Freeplay", true, false)
	fp.pressed.emit()
	await s.frames(4)
	wd = host.menus.get_node_or_null("Wardrobe")
	s.check(wd != null and wd.new_game, "Free play goes straight to the Wardrobe (no difficulty)")
	if wd: _inside(wd.get_node_or_null("Panel"), "wardrobe fits a phone in portrait")
	# Start on another pad must pair before shared Back / Wardrobe Start,
	# even if the UI autoload sees the event before the co-op node.
	var crew: Node=host.local_coop()
	var prior_host: int=crew.host_device()
	crew._claim_host(3)
	var join_press:=InputEventJoypadButton.new()
	join_press.device=0;join_press.button_index=JOY_BUTTON_START;join_press.pressed=true
	s.root.get_node("ControllerUI")._input(join_press)
	s.check(crew._choosers.has(0) and is_instance_valid(crew.join_panel) and is_instance_valid(wd) and host.begin_requests.is_empty(),"Free Play foreign Start opens player pairing without Back or starting P1's game")
	crew.close_join()
	crew._widen_p1()
	if prior_host<0: Engine.remove_meta("coop_host_device")
	else: Engine.set_meta("coop_host_device",prior_host)
	crew._narrow_p1()
	# Resize during queued deletion: deferred minimum-size notifications must not
	# keep a dismissed wardrobe alive and exhaust Godot's message queue.
	if wd: wd.back()
	s.root.size = Vector2i(1280, 800)
	await s.frames(2)
	s.check(not is_instance_valid(wd), "closing the portrait wardrobe during resize drains deferred layout work")
	host.free()
	await s.frames(2)
	# leave slot 3 out of the way of the later modules: the world boots on the fixture save
	s.write_json("user://slots.json", {"active": 6, "legacy_migrated": true})
