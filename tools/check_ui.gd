# Title -> Continue -> pause menu -> quit to title, headless: the title has its six items (Co-op folds Host / Join) in the bundled
# Fraunces / Source Sans 3 with a visible gold focus frame (focus starts on Continue: a save exists), over the built world
# (no title camera without a GPU), the loading screen shows a tips.json tip, Continue spawns the
# rider, Esc pauses, the Midnight preset + freeze hold the clock, the season picker re-tints foliage and
# survives save/load, lamps light near the rider at 23:00 but not at 12:00, windows only at night,
# Quit to title removes the rider. Backs up and restores user://save.json.
# Run: godot --headless --path game --fixed-fps 60 -s ../tools/check_ui.gd
extends SceneTree

var bad := 0

var TOUCH_WANTED := func(): return OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()

func ok(name: String, pass_: bool, info: String):
	print("%-9s %s  %s" % [name, "ok  " if pass_ else "FAIL", info])
	bad += int(not pass_)

func frames(n: int):
	for i in n:
		await process_frame

func tap(action: String):
	Input.action_press(action)
	await process_frame
	await process_frame
	Input.action_release(action)
	await process_frame

func _initialize():
	var prefs_script = load("res://ui/display_prefs.gd")
	var original_prefs: Dictionary = prefs_script.read()
	FileAccess.open("user://settings.json", FileAccess.WRITE).store_string("{}")
	ok("fps_fresh", not prefs_script.show_fps(), "fresh preferences hide frame rate")
	FileAccess.open("user://settings.json", FileAccess.WRITE).store_string('{"show_fps":true,"quality":"Low"}')
	prefs_script.migrate()
	ok("fps_migrate", not prefs_script.show_fps() and prefs_script.read().get("quality") == "Low", "legacy true resets once and preserves quality")
	prefs_script.write("show_fps", true)
	prefs_script.migrate()
	ok("fps_choice", prefs_script.show_fps(), "explicit v3 toggle survives subsequent migration")
	FileAccess.open("user://settings.json", FileAccess.WRITE).store_string(JSON.stringify(original_prefs))
	var backup := FileAccess.get_file_as_string("user://save.json") if FileAccess.file_exists("user://save.json") else ""
	FileAccess.open("user://save.json", FileAccess.WRITE).store_string(JSON.stringify({"bucks": 5, "owned": [], "found": []}))
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tips: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/tips.json")).tips.map(func(t): return t.text)
	# one status line ("Loading Greenville" + three animated dots) and ONE unwrapped fact line that fits 1280 wide;
	# several distinct facts stacked for the cross-fade (only their alpha animates during the blocking build)
	var ld: Control = main.menus.get_node_or_null("Loading")
	var facts: Array = ld.get_children().filter(func(n): return n is Label and (n.name == "Tip" or String(n.name).begins_with("Fact"))) if ld else []
	var load_tip: String = main.menus.get_node("Loading/Tip").text if main.menus.has_node("Loading/Tip") else ""
	var fits := true
	for l in facts:
		fits = fits and l.autowrap_mode == TextServer.AUTOWRAP_OFF and not "\n" in l.text and tips.has(l.text) \
			and l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x <= main.menus.FACT_W
	var status: String = main.menus.get_node("Loading/Status/Text").text if main.menus.has_node("Loading/Status/Text") else ""
	var uniq := {}
	for l in facts: uniq[l.text] = true
	ok("loading", tips.has(load_tip) and fits and facts.size() >= 2 and uniq.size() == facts.size() and status == "LOADING GREENVILLE"
		and main.menus.get_node("Loading/Status").get_child_count() == 4 and main.menus.get_node("Loading/Tip").modulate.a == 1.0,
		"\"%s\" + dots; %d one-line facts (all fit %d px: %s), first: %s" % [status, facts.size(), main.menus.FACT_W, fits, load_tip.left(60)])
	var t := 0
	while main.menus.title_ui == null and t < 600:
		await process_frame
		t += 1
	var buttons: Array = main.menus.title_ui.find_children("*", "Button", true, false).filter(func(b): return b.get_class() == "Button") if main.menus.title_ui else []
	var items: Array = buttons.filter(func(b): return b.is_visible_in_tree()).map(func(b): return b.text)  # net/ adds Co-op (Host / Join folded under it)
	var coop: Array = buttons.filter(func(b): return not b.is_visible_in_tree()).map(func(b): return b.text)
	ok("title", items == ["Continue", "New Game", "Co-op", "Wardrobe", "Settings", "Quit"] and coop.size() == 2 and coop[0].begins_with("Host co-op") and coop[1] == "Join" \
		and main.me() == null and main.env.hour == 18.5,
		"items %s over the built world, golden hour %.1f, title camera=%s (headless: none)" % [items, main.env.hour, main.menus.title_cam])
	ok("airport", main.airport != null and main.airport.moving != null and main.airport.runway_lights.size() == 12,
		"KGMU traffic scene attached with scheduled aircraft and 01/19 threshold lights")
	var lena: Node3D = main.content.npcs.get("lena_sorensen") if main.content else null
	var lena_at_fbo: bool = lena != null and (main.content.slot(main.content.npc("lena_sorensen")) != "kgmu_downtown_airport" or lena.position.distance_to(main.airport.fbo) < 0.1)
	ok("flight_lessons", lena_at_fbo and main.airport.find_child("AirportRoadFlightLessonsSign", true, false) != null,
		"Lena uses the FBO during duty hours; Airport Road lesson sign is present")
	# the bundled fonts and the visible focus / hover states: the focused title item draws a gold frame, hover a warm fill
	var tl: Label = main.menus.title_ui.find_children("*", "Label", true, false).filter(func(l): return l.theme_type_variation == "TitleLabel")[0]
	var fo: Control = main.menus.title_ui.get_viewport().gui_get_focus_owner()
	var fsb: StyleBoxFlat = fo.get_theme_stylebox("focus") if fo else null
	var hsb: StyleBoxFlat = fo.get_theme_stylebox("hover") if fo else null
	var tfont: String = tl.get_theme_font("font").base_font.resource_path
	var bfont: String = fo.get_theme_font("font").base_font.resource_path if fo else ""
	ok("theme", tfont == main.menus.FRAUNCES and bfont == main.menus.SOURCE_SANS and tl.get_theme_font_size("font_size") == 64 and fo.get_theme_font_size("font_size") == 22
		and fo.text == "Continue" and fsb.border_width_top == 1 and fsb.border_width_left == 3 and fsb.border_color == main.menus.ACCENT and fsb.bg_color.a == 0.0
		and hsb.bg_color.a > fo.get_theme_stylebox("normal").bg_color.a and fo.get_theme_color("font_focus_color") == main.menus.GOLD and main.menus.title_ui.has_node("Scrim") and main.menus.title_ui.get_node("Version").text == "VERSION 2.0.0",
		"title %s %d px, buttons %s %d px; focus on %s: %d px gold frame + %d px spine; hover fill a=%.2f over normal a=%.2f; scrim, \"%s\"" % [
		tfont.get_file(), tl.get_theme_font_size("font_size"), bfont.get_file(), fo.get_theme_font_size("font_size") if fo else 0, fo.text if fo else "-", fsb.border_width_top if fsb else 0,
		fsb.border_width_left if fsb else 0, hsb.bg_color.a if hsb else 0.0, fo.get_theme_stylebox("normal").bg_color.a if fo else 0.0, main.menus.title_ui.get_node("Version").text])
	var vfr: Transform3D = main.get_node("World").landmarks.liberty_bridge.global_transform
	var tc: Dictionary = main.TITLE_CAM if "TITLE_CAM" in main else {"position_m": [-7, 1.75, 1], "vertical_fov_degrees": 38}  # main.gd's pose over menu_vista.json (perf/polish round)
	var want_at: Vector3 = vfr * Vector3(tc.position_m[0], tc.position_m[1], tc.position_m[2])
	var exp_up: float = main.env.world_env.environment.tonemap_exposure
	ok("vista", main.menus.cam_base.origin.distance_to(want_at) < 0.01 and main.menus.vista.get("camera", {}).get("vertical_fov_degrees") == tc.vertical_fov_degrees and main.menus._base_exposure > 0.0 and exp_up > main.menus._base_exposure and main.env.season == "fall",
		"title pose (menu_vista.json + main.TITLE_CAM) at %s (want %s), FOV %s, exposure %.2f -> %.2f, %s %.1f h" % [main.menus.cam_base.origin.snappedf(0.01), want_at.snappedf(0.01), tc.vertical_fov_degrees, main.menus._base_exposure, exp_up, main.env.season, main.env.hour])
	# every title item, headless: Co-op (Host / Join, a bad code's exact message), Wardrobe, Settings, Quit wired
	var tu: Control = main.menus.title_ui
	tu.find_child("Co-op", true, false).pressed.emit()
	var jc: LineEdit = tu.find_child("JoinCode", true, false)
	jc.text = "nope"
	tu.find_child("Join", true, false).pressed.emit()
	var coop_st: String = tu.find_child("CoopStatus", true, false).text
	var coop_lbl: Array = tu.find_child("CoopStatus", true, false).get_parent().get_children().filter(func(n): return n is Label and n.name != "CoopStatus").map(func(n): return n.text)
	var host_vis: bool = buttons.filter(func(b): return b.text.begins_with("Host co-op"))[0].is_visible_in_tree()
	tu.find_child("Co-op", true, false).pressed.emit()
	tu.find_child("Settings", true, false).pressed.emit()
	var opts: Array = tu.find_children("*", "OptionButton", true, false).filter(func(o): return o.is_visible_in_tree())
	var seasons: Array = range(opts[0].item_count).map(func(i): return opts[0].get_item_text(i)) if opts else []
	var quals: Array = range(opts[1].item_count).map(func(i): return opts[1].get_item_text(i)) if opts.size() > 1 else []
	var vols: int = tu.find_children("vol_*", "HSlider", true, false).filter(func(x): return x.is_visible_in_tree()).size()
	var qb: Button = buttons.filter(func(b): return b.text == "Quit")[0]
	var quit_wired: bool = qb.pressed.get_connections().size() == (2 if root.has_node("Audio") else 1)  # its action + Audio's click
	ok("items", coop_st == "That code does not look right (6 letters/digits, or an IP)." and not root.get_node("Net").online() and host_vis
		and coop_lbl == ["HOST: FRIENDS JOIN WITH YOUR CODE", "JOIN A FRIEND"]
		and seasons == ["Spring", "Summer", "Fall", "Winter"] and opts[0].selected == 2 and quals == ["Low", "High", "Ultra"] and opts[1].selected == quals.find(main.ENV.load_quality())
		and vols == 6 and quit_wired,
		"Co-op: Host shown=%s, labels %s, bad code -> \"%s\"; Settings season %s = %s, quality %s = %s, %d volume sliders; Quit wired=%s" % [
		host_vis, coop_lbl, coop_st, seasons, seasons[opts[0].selected] if opts else "-", quals, quals[opts[1].selected] if quals else "-", vols, "%s (%d connection)" % [quit_wired, qb.pressed.get_connections().size()]])
	# world-content round: Settings > Play > Free play: every vehicle unlocked, mirrored in settings.json and the save
	var fpb: CheckButton = tu.find_child("FreePlay", true, false)
	var fp_before: bool = main.free_play()
	if fpb:
		fpb.button_pressed = true
	var st_fp = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json")) if FileAccess.file_exists("user://settings.json") else {}
	var sv_fp = JSON.parse_string(FileAccess.get_file_as_string(main.SAVE)) if FileAccess.file_exists(main.SAVE) else {}
	var fp_on: bool = main.free_play() and st_fp is Dictionary and st_fp.get("free_play", false) and sv_fp is Dictionary and sv_fp.get("free_play", false)
	if fpb:
		fpb.button_pressed = false
	ok("free_play", fpb != null and not fp_before and fp_on and not main.free_play(), "Settings FreePlay toggle %s: on -> settings.json + save.json free_play=%s, off again=%s" % [
		fpb != null, fp_on, not main.free_play()])
	# Wardrobe (ui/wardrobe.gd): the title's Wardrobe opens the screen: Fraunces heading, Build chips, 7 skin and 6 hair
	# colour swatches, steppers over 9 hair styles, 4 faces per build and 12 outfits (display names), Randomise, Done.
	# A chosen look -> Done -> save["appearance"] (+ "outfit") on disk and the settings mirror.
	tu.find_child("Settings", true, false).pressed.emit()  # close the settings panel again
	tu.find_child("NewGame", true, false).pressed.emit()
	var modes := tu.get_node_or_null("ModeChoice")
	ok("mode_choice", modes != null and modes.find_child("Story", true, false) != null and modes.find_child("Freeplay", true, false) != null,
		"New Game offers Story and Free play before starting")
	if modes: modes.find_child("Back", true, false).pressed.emit()
	await process_frame
	tu.find_child("Wardrobe", true, false).pressed.emit()
	await process_frame
	var wd: Control = main.menus.wardrobe_ui
	var W: Dictionary = main.PLAYER.wardrobe()
	var walk_names := func(key: String, n: int) -> Array:
		var out := []
		for i in n:
			out.append(wd.rows[key].name.text)
			wd.step(key, 1)
		return out
	var hair_names: Array = walk_names.call("hair", 9) if wd else []
	var outfit_names: Array = walk_names.call("outfit", 12) if wd else []
	var face_names: Array = walk_names.call("face", 4) if wd else []
	var wheading: Array = wd.find_children("*", "Label", true, false).filter(func(l): return l.theme_type_variation == "Heading" and l.text == "Wardrobe") if wd else []
	var wparts := {"screen": wd != null, "heading": wheading.size() == 1 and wheading[0].get_theme_font("font").base_font.resource_path == main.menus.FRAUNCES,
		"builds": wd != null and wd.rows.build.buttons.map(func(b): return b.text) == ["Masculine", "Feminine"],
		"swatches": wd != null and wd.rows.skin_tone.buttons.size() == 7 and wd.rows.hair_colour.buttons.size() == 6,
		"hair": hair_names == W.hair.map(func(e): return e.display), "outfits": outfit_names == W.outfits.map(func(e): return e.display),
		"faces": face_names == ["Classic", "Round", "Glasses", "Beard"],
		"buttons": wd != null and wd.find_child("Randomise", true, false) is Button and wd.find_child("Done", true, false) is Button,
		"caps": wd != null and wd.rows.build.label.theme_type_variation == "SmallCaps", "no_viewport": wd != null and wd.find_child("Preview", true, false) == null}  # headless: no viewport
	var wok: bool = wparts.values().all(func(x): return x)
	if wd:
		wd.rows.build.buttons[1].pressed.emit()        # Feminine
		wd.rows.skin_tone.buttons[6].pressed.emit()    # Dark brown
		wd.rows.hair_colour.buttons[4].pressed.emit()  # Blond
		wd.set_value("hair", "afro")
		wd.set_value("outfit", "cycling")
		wd.set_value("face", "oval")
		var fem_faces: Array = walk_names.call("face", 4)
		wd.set_value("face", "freckles")
		wparts.fem_faces = fem_faces == ["Classic", "Round", "Glasses", "Freckles"]
		wparts.tucked = wd.rows.hair.value.text == "\u00B7  TUCKED UNDER THE HELMET" and not main.menus.title_ui.visible
		wok = wok and wparts.fem_faces and wparts.tucked
		wd.find_child("Done", true, false).pressed.emit()
	await process_frame
	var want_look := {"build": "female", "skin_tone": 6, "hair_colour": 4, "hair": "afro", "face": "freckles", "outfit": "cycling"}
	var disk = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	var mirror = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
	var saved_ok: bool = main.save.get("appearance") == want_look and main.save.get("outfit") == "cycling" and disk is Dictionary \
		and main.PLAYER.normalize(disk.get("appearance")) == want_look and disk.get("outfit") == "cycling" and mirror is Dictionary and main.PLAYER.normalize(mirror.get("appearance")) == want_look
	ok("wardrobe", wok and saved_ok and not is_instance_valid(wd) and main.menus.title_ui.visible,
		"failed %s; heading Fraunces, builds %s, %d skin / %d hair colour swatches, hair %s, faces %s, outfits %s; Done -> save %s (disk + settings mirror %s)" % [
		wparts.keys().filter(func(k): return not wparts[k]), ["Masculine", "Feminine"], 7, 6, hair_names, face_names, outfit_names, main.save.get("appearance"), saved_ok])
	# one clear binding each: T = co-op chat, C / D-pad down = Bike Taxi (no other action on T or C)
	var keys := {}
	for a in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			for e in InputMap.action_get_events(a):
				if e is InputEventKey: keys.get_or_add(e.physical_keycode, []).append(String(a))
	ok("bindings", keys.get(KEY_T, []) == ["chat"] and keys.get(KEY_C, []) == ["call_taxi"] and InputMap.action_get_events("call_taxi").any(func(e): return e is InputEventJoypadButton and e.button_index == JOY_BUTTON_DPAD_DOWN),
		"T -> %s, C -> %s, call_taxi pad D-pad down" % [keys.get(KEY_T, []), keys.get(KEY_C, [])])
	main.menus.title_ui.find_child("Continue", true, false).pressed.emit()
	t = 0
	while main.me() == null and t < 600:
		await process_frame
		t += 1
	await frames(70)
	var p: Node3D = main.me()
	ok("continue", p != null and main.menus.title_ui == null and not main.menus.has_node("Loading"), "rider spawned=%s title gone=%s" % [p != null, main.menus.title_ui == null])
	# the look on the rider: the female wardrobe glb + LOD1, exactly one outfit / hair / face each, the helmet outfit's
	# hair_tucked instead of the afro, tints on npc_tint, 16 clips (jump once)
	var look_of := func(n: Node) -> Array:
		return n.find_children("*", "MeshInstance3D", true, false).filter(func(m): return m.visible).map(func(m): return String(m.name))
	var l0: Node = p.visual.find_child("wardrobe_female", false, false) if p else null
	var l1: Node = p.visual.find_child("wardrobe_female_lod1", false, false) if p else null
	var body: MeshInstance3D = l0.find_child("body", true, false) if l0 else null
	var tint = body.material_override if body else null
	var shown: Array = look_of.call(l0) if l0 else []
	shown.sort()
	var shown1: Array = look_of.call(l1) if l1 else []
	shown1.sort()
	ok("look", l0 != null and shown == ["body", "face_freckles", "hair_tucked", "outfit_cycling"] and shown1 == shown and p.appearance == want_look and p.outfit == "cycling"
		and tint is ShaderMaterial and tint.shader.resource_path == "res://content/npc_tint.gdshader" and tint.get_shader_parameter("skin_tint").is_equal_approx(Color("#4C2B1A"))
		and tint.get_shader_parameter("hair_tint").is_equal_approx(Color("#D9B66E")) and p.rider_anim.get_animation_list().size() == 16 and p.rider_anim.get_animation("jump").loop_mode == Animation.LOOP_NONE
		and body.visibility_range_end == 40.0 and l1.find_child("body", true, false).visibility_range_begin == 40.0,
		"rider %s shows %s, LOD1 %s; skin %s hair %s; %d clips" % [l0.name if l0 else "-", shown, shown1, tint.get_shader_parameter("skin_tint") if tint is ShaderMaterial else "-",
		tint.get_shader_parameter("hair_tint") if tint is ShaderMaterial else "-", p.rider_anim.get_animation_list().size() if p and p.rider_anim else 0])
	# HUD (ui/hud.gd): themed card with the bucks, place, a toast for msg, rounded 1 px bordered pills; the menus
	# theme merged into the default theme (an unthemed Button draws the house style); the legacy label hidden
	var hud: CanvasLayer = main.get_node_or_null("HUD")
	main.msg = "HUD toast check"
	await frames(3)
	var csb: StyleBoxFlat = hud.card.get_theme_stylebox("panel") if hud else null
	var tsb: StyleBoxFlat = hud.toast.get_theme_stylebox("panel") if hud else null
	var plain := Button.new()
	main.add_child(plain)
	var psb = plain.get_theme_stylebox("normal")
	plain.free()
	ok("hud", hud != null and hud.visible and hud.bucks_l.text == str(main.save.bucks) and hud.toast.visible and hud.toast_l.text == "HUD toast check"
		and csb.corner_radius_top_left >= 8 and csb.border_width_top == 1 and csb.shadow_size > 0 and tsb.corner_radius_top_left >= 12
		and psb is StyleBoxFlat and psb.corner_radius_top_left == 4 and not main.hud.visible and hud.place_l.text != ""
		and hud.prompt_words("Photo op! Press F / X / Use") == "Photo op!" and hud.prompt_words("F: fast travel") == "Fast travel",
		"bucks '%s', place '%s', toast '%s', card radius %d border %d shadow %d; unthemed Button radius %s; legacy label hidden=%s" % [
		hud.bucks_l.text if hud else "-", hud.place_l.text if hud else "-", hud.toast_l.text if hud else "-", csb.corner_radius_top_left if csb else -1,
		csb.border_width_top if csb else -1, csb.shadow_size if csb else -1, psb.corner_radius_top_left if psb is StyleBoxFlat else "-", not main.hud.visible])
	await tap("pause")
	var pu: Control = main.menus.pause_ui
	var pitems: Array = pu.find_children("*", "Button", true, false).filter(func(b): return b.get_class() == "Button").map(func(b): return b.text) if pu else []
	var resume_btn: Button = pu.find_child("Resume", true, false) as Button
	var pause_scroll: ScrollContainer = pu.find_child("ScrollContainer", true, false) as ScrollContainer
	pu.find_child("Controls", true, false).pressed.emit()
	var ctl: Array = pu.find_children("*", "Label", true, false).filter(func(l): return l.text == main.menus.CONTROLS and l.is_visible_in_tree())
	var pnames: Array = pitems.map(func(t): return t.get_slice("   ", 0)).filter(func(t): return t not in ["Get unstuck", "Reset touch sensitivity"])
	ok("pause", paused and pu != null and pnames == ["Resume", "Journal", "Postcards", "Sunrise", "Noon", "Sunset", "Midnight", "Wardrobe", "Controls", "Quit to title"] and ctl.size() == 1
		and main.menus.CONTROLS.contains("Photo P / R3, Enter saves a postcard") and main.menus.CONTROLS.contains("Sit F on any seat")
		and main.menus.CONTROLS.contains("Bike Taxi C / D-pad down") and main.menus.CONTROLS.contains("Co-op chat T") and main.menus.freeze.text == "Freeze the clock"
		and main.menus.slider.value == snappedf(main.env.hour, 0.25) and pu.get_viewport().gui_get_focus_owner() != null and pu.get_viewport().gui_get_focus_owner().text == "Resume"
		and resume_btn != null and resume_btn.get_parent() != pause_scroll and resume_btn.custom_minimum_size.y >= 50,
		"paused=%s items %s, Controls label shown %d, slider at %.2f h (clock %.3f h, 0.25 h steps), focus %s" % [paused, pitems, ctl.size(), main.menus.slider.value, main.env.hour, pu.get_viewport().gui_get_focus_owner().text if pu.get_viewport().gui_get_focus_owner() else "-"])
	# explore (docs/CHECKPOINT-explore.md): Journal / Postcards are themed Buttons in the pause column under Resume (menus.gd;
	# explore's old link row is dropped) and open their pages beside the column; each photo mode key is bound once
	await process_frame
	var erow: Node = pu.find_child("ExploreLinks", true, false)
	var elinks: Array = [pu.find_child("JournalButton", true, false), pu.find_child("PostcardsButton", true, false)].filter(func(b): return b is Button)
	var ex: Node = root.get_node("Interact").explore
	var sliders := pu.find_children("*", "Slider", true, false)
	ok("wheel_scroll", not sliders.is_empty() and sliders.all(func(s): return not s.scrollable), "wheel over every pause slider leaves its value unchanged")
	var weather_choice: OptionButton = pu.find_child("WeatherChoice", true, false)
	ok("weather_menu", weather_choice != null and weather_choice.item_count == root.get_node("Weather").STATES.size() + 1,
		"pause exposes Auto and every supported weather state")
	main.set_free_play(true)
	var pause_freeze: CheckButton = main.menus.freeze
	var pause_slider: HSlider = main.menus.slider
	var pause_season: OptionButton = main.menus.season_pick
	var festival_panel: VBoxContainer = main.menus._settings(true)
	var festival_choice: OptionButton = festival_panel.find_child("FestivalChoice", true, false)
	var festivals: Node = root.get_node("Events")
	var festival_ok: bool = festival_choice != null and festival_choice.item_count == festivals.defs.size() + 1
	if festival_choice:
		festival_choice.item_selected.emit(1)
		festival_ok = festival_ok and festivals.festival_override == festivals.event_options()[0].id
		festival_choice.item_selected.emit(0)
		festival_ok = festival_ok and festivals.festival_override == ""
	ok("festival_menu", festival_ok, "Free play pause chooser includes every event plus Auto and applies host override")
	festival_panel.free()
	main.menus.freeze = pause_freeze
	main.menus.slider = pause_slider
	main.menus.season_pick = pause_season
	main.set_free_play(false)
	var minimap: Control = main.get_node("HUD").minimap
	ok("minimap", minimap != null and not minimap.grid.is_empty() and minimap.enabled, "local roads indexed into circular minimap")
	ok("minimap_default", minimap.enabled == (not TOUCH_WANTED.call()), "desktop default on, phones / --touch off (enabled=%s)" % minimap.enabled)
	# typing gate: with a text field focused, hotkey letters (M map, C taxi, H hammock...) never become gameplay actions
	var hk = load("res://ui/hotkeys.gd")
	var field := LineEdit.new()
	main.add_child(field)
	field.grab_focus()
	await process_frame
	var typed_ok: bool = hk.typing(main.get_viewport())
	var swallowed := true
	for pair in [["call_taxi", KEY_C], ["map", KEY_M], ["hammock", KEY_H], ["use", KEY_F], ["cycle_mode", KEY_TAB]]:
		Input.action_press(pair[0])
		var ev := InputEventKey.new()
		ev.physical_keycode = pair[1]
		ev.keycode = pair[1]
		ev.pressed = true
		swallowed = swallowed and hk.swallow_key(main.get_viewport(), ev) and not Input.is_action_pressed(pair[0])
	field.release_focus()
	await process_frame
	var free_ok: bool = not hk.typing(main.get_viewport())
	field.queue_free()
	ok("typing_gate", typed_ok and swallowed and free_ok and InputMap.has_action("hammock") and InputMap.has_action("jet_down"), "typing=%s swallowed=%s free after blur=%s" % [typed_ok, swallowed, free_ok])
	if elinks.size() == 2: elinks[0].pressed.emit()
	var jpage: Control = ex.page if elinks.size() == 2 else null
	await process_frame
	var jhead: Array = jpage.find_children("*", "Label", true, false).filter(func(l): return l.theme_type_variation == "Heading" and l.text == "Journal") if jpage else []
	var jok: bool = jpage != null and jpage.get_parent() == pu and jhead.size() == 1 and jhead[0].get_theme_font("font").base_font.resource_path == main.menus.FRAUNCES \
		and jpage.find_child("Progress", true, false).text.ends_with(" / %d" % load("res://world/wildlife.gd").SPECIES.size()) and jpage.find_child("SpotsProgress", true, false).text.ends_with(" / 8")
	ex.open_page("Journal")  # the button again closes it
	if elinks.size() == 2: elinks[1].pressed.emit()
	var ppage: Control = ex.page if elinks.size() == 2 else null
	await process_frame
	var pok: bool = ppage != null and ppage.find_child("Grid", true, false) is GridContainer and ppage.find_child("Frames", true, false).text.begins_with("FRAMES ")
	ex.open_page("Postcards")
	ok("explore", elinks.size() == 2 and elinks[0].text.begins_with("Journal") and elinks[1].text.begins_with("Postcards") and erow == null
		and elinks[0].get_parent() != pu.find_child("Resume", true, false).get_parent() and elinks[0].get_theme_stylebox("focus").border_width_left == 3
		and elinks[0].get_theme_font("font").base_font.resource_path == main.menus.SOURCE_SANS and jok and pok
		and keys.get(KEY_P, []) == ["photo"] and keys.get(KEY_ENTER, []) == ["photo_save"] and keys.get(KEY_V, []) == ["photo_grade"] and keys.get(KEY_N, []) == ["photo_frame"]
		and keys.get(KEY_H, []) == ["hammock", "photo_grid"] and keys.get(KEY_X, []) == ["photo_zoom_in"] and keys.get(KEY_Z, []) == ["photo_zoom_out"],
		"buttons %s under Resume (link row gone=%s); Journal page in Fraunces=%s; Postcards page=%s; P %s, Enter %s, V %s, N %s, H %s, X %s, Z %s" % [elinks.map(func(b): return b.text), erow == null, jok, pok,
		keys.get(KEY_P, []), keys.get(KEY_ENTER, []), keys.get(KEY_V, []), keys.get(KEY_N, []), keys.get(KEY_H, []), keys.get(KEY_X, []), keys.get(KEY_Z, [])])
	# the pause menu's Wardrobe: a new outfit shows on the rider at once (the afro back from under the helmet), saved
	pu.find_child("Wardrobe", true, false).pressed.emit()
	await process_frame
	var wd2: Control = main.menus.wardrobe_ui
	var start2: Dictionary = wd2.look.duplicate() if wd2 else {}
	if wd2:
		wd2.set_value("outfit", "sundress")
		wd2.find_child("Done", true, false).pressed.emit()
	await process_frame
	var l2: Node = p.visual.find_child("wardrobe_female", false, false)
	var shown2: Array = look_of.call(l2) if l2 else []
	shown2.sort()
	var disk2 = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	var reloaded: Dictionary = main.PLAYER.saved_look(disk2 if disk2 is Dictionary else {})
	ok("wardrobe2", start2 == want_look and shown2 == ["body", "face_freckles", "hair_afro", "outfit_sundress"] and reloaded.outfit == "sundress" and reloaded.build == "female"
		and main.econ[1].get("appearance", {}).get("outfit") == "sundress" and paused,
		"pause Wardrobe opened on %s; sundress -> rider shows %s; save.json reloads %s; host copy outfit %s" % [start2, shown2, reloaded, main.econ[1].get("appearance", {}).get("outfit")])
	main.menus.pause_ui.find_child("Midnight", true, false).pressed.emit()
	main.menus.freeze.button_pressed = true
	var h0: float = main.env.hour
	paused = false  # the clock would run if unpaused: frozen must hold it
	await frames(120)
	ok("time", h0 == 0.0 and main.env.hour == 0.0 and main.env.frozen, "Midnight preset -> %.2f, frozen after 120 frames -> %.2f" % [h0, main.env.hour])
	paused = true
	main.menus.season_pick.select(3)
	main.menus.season_pick.item_selected.emit(3)
	var rm: ShaderMaterial = main.get_node("World").foliage_mats.get("res://assets/v2/foliage/red_maple_mature.glb")
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://save.json"))
	var env2: Node3D = load("res://world/env.gd").new()
	env2.load_state(saved.get("time"))
	ok("season", main.env.season == "winter" and rm.get_shader_parameter("thin") > 0.0 and env2.season == "winter" and env2.frozen,
		"winter: red maple thin=%.2f; save.json time=%s -> reloaded season=%s" % [rm.get_shader_parameter("thin"), saved.get("time"), env2.season])
	env2.free()
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main.menus._input(esc)
	await process_frame
	ok("pause_esc", main.menus.pause_ui == null and not main.get_tree().paused, "Esc resumes directly from the pause menu")
	# night lighting around the rider on the Liberty Bridge
	p.global_position = main.lm.liberty_bridge + Vector3.UP
	var w: Node3D = main.get_node("World")
	main.env.set_hour(23.0)
	await frames(20)  # the lamp pool re-targets every 0.25 s
	var lit_night: int = w.lit_lamps
	var win_night := w.find_children("buildings_*", "MeshInstance3D", true, false).filter(func(g): return g.material_overlay != null).size()
	main.env.set_hour(12.0)
	await frames(3)
	ok("night", lit_night > 0 and w.lit_lamps == 0 and win_night > 0 and not w.night_on and main.env.night == 0.0,
		"lamps lit near the bridge 23:00=%d 12:00=%d; window overlays at night=%d, by day night uniform=%.1f" % [lit_night, w.lit_lamps, win_night, main.env.night])
	main.to_title()
	await frames(2)
	ok("to_title", main.me() == null and main.menus.title_ui != null, "rider removed, title back")
	if backup: FileAccess.open("user://save.json", FileAccess.WRITE).store_string(backup)
	else: DirAccess.remove_absolute("user://save.json")
	print("PASS" if bad == 0 else "FAIL")
	quit(bad)
