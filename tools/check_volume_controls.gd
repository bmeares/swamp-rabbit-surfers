extends SceneTree
# Isolated settings UI and real volume application. Native screenshots: --render=/tmp/volume-controls
var fails := 0
var render_dir := ""
const CONFIGS := [["deck_standard",1.0],["deck_large",1.2],["deck_larger",1.32]]
func _initialize(): call_deferred("run")
func frames(count := 5):
	for i in count: await process_frame
func ok(condition: bool, label: String):
	print("VOLUME_CONTROLS ", "PASS " if condition else "FAIL ", label)
	if not condition: fails += 1
func tap(device: int, button: int):
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await frames()
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render="): render_dir = arg.trim_prefix("--render=")
	if render_dir != "": DirAccess.make_dir_recursive_absolute(render_dir)
	load("res://world/env.gd").save_quality("Basic")
	load("res://ui/display_prefs.gd").write("fullscreen",false)
	root.size = Vector2i(1280,800)
	if render_dir != "":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(Vector2i(1280,800))
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await frames()
	var audio := root.get_node("Audio")
	var ui := root.get_node("ControllerUI")
	Engine.set_meta("coop_host_device",0)
	var settings: Control = host.menus.title_ui.get_node("SettingsPanel")
	host.menus.title_ui.get_node("Menu/Settings").grab_focus()
	await tap(0,JOY_BUTTON_A)
	ok(settings.visible and ui.screen() == settings,"real controller acceptance opens the Settings screen")
	await tap(0,JOY_BUTTON_RIGHT_SHOULDER)
	await tap(0,JOY_BUTTON_RIGHT_SHOULDER)
	var scroller: ScrollContainer = settings.find_child("SettingsScroll",true,false)
	ok(settings.find_child("SoundPage",true,false).is_visible_in_tree(), "shoulder buttons open Sound")
	var sliders: Array[Node] = settings.find_children("vol_*","HSlider",true,false)
	ok(sliders.size() == 6, "Settings contains all six volume controls")
	for config in CONFIGS:
		if render_dir != "":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(Vector2i(1280,800))
		root.size = Vector2i(1280,800)
		root.content_scale_factor = config[1]
		host.menus._fit_title()
		await frames(12)
		ui.focus_screen(settings)
		var original_settings := FileAccess.get_file_as_bytes("user://settings.json")
		var original_volumes: Dictionary = audio.vol.duplicate()
		for index in sliders.size():
			var slider: HSlider = sliders[index]
			if index == 0: slider.grab_focus()
			else: await tap(0,JOY_BUTTON_DPAD_DOWN)
			await frames()
			ok(root.gui_get_focus_owner() == slider,"%s: D-pad navigation selects %s" % [config[0],slider.name])
			var row: PanelContainer = slider.get_meta("focus_row")
			var readout: Label = row.find_child("Percent",true,false)
			var label: Label = row.find_child("VolumeLabel",true,false)
			var bounds := Rect2(Vector2.ZERO,root.get_visible_rect().size)
			ok(row.get_meta("selected",false) and (row.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left == 4, "%s %s: selected row has a strong gold frame" % [config[0],slider.name])
			ok(bounds.encloses(row.get_global_rect()) and scroller.get_global_rect().grow(1).encloses(row.get_global_rect()), "%s %s: full selected row scrolls on screen" % [config[0],slider.name])
			if not bounds.encloses(row.get_global_rect()) or not scroller.get_global_rect().grow(1).encloses(row.get_global_rect()): print("VOLUME_CONTROLS bounds=",bounds," scroller=",scroller.get_global_rect()," row=",row.get_global_rect()," focus=",slider.has_focus()," scroll=",scroller.scroll_vertical," frame=",Engine.get_process_frames())
			ok(readout.text.ends_with("%") and row.get_global_rect().encloses(readout.get_global_rect()) and row.get_global_rect().encloses(label.get_global_rect()), "%s %s: percentage and label remain visible" % [config[0],slider.name])
		ok(audio.vol == original_volumes and FileAccess.get_file_as_bytes("user://settings.json") == original_settings, "%s: selecting controls never changes audio or settings" % config[0])
		var soundtrack: Button = settings.find_child("Soundtrack",true,false)
		await tap(0,JOY_BUTTON_DPAD_DOWN)
		await frames()
		ok(root.gui_get_focus_owner() == soundtrack and scroller.get_global_rect().grow(1).encloses(soundtrack.get_global_rect()), "%s: soundtrack reachable below the last slider" % config[0])
		for mode in [audio.ARTISTS, audio.NATURE, audio.FULL]:
			await tap(0,JOY_BUTTON_A)
			await frames()
			ok(audio.soundtrack == mode and soundtrack.text.contains(audio.SOUNDTRACKS[mode]) and audio.vol == original_volumes, "%s: %s keeps the mix" % [config[0], audio.SOUNDTRACKS[mode]])
		var target: HSlider = settings.find_child("vol_music",true,false)
		target.grab_focus()
		await frames()
		if render_dir != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(render_dir.path_join(config[0] + ".png"))
	var music: HSlider = settings.find_child("vol_music",true,false)
	music.value = 0.5
	music.grab_focus()
	await frames()
	await tap(0,JOY_BUTTON_DPAD_RIGHT)
	var music_bus := AudioServer.get_bus_index(audio.VOLS.music)
	var saved = JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
	ok(is_equal_approx(music.value,0.55) and is_equal_approx(float(audio.vol.music),0.55), "D-pad right adjusts slider and audio volume by exactly five percent")
	ok(music_bus >= 0 and absf(AudioServer.get_bus_volume_db(music_bus)-linear_to_db(0.55)) < 0.001 and not AudioServer.is_bus_mute(music_bus), "controller adjustment reaches the real Music audio bus")
	ok(saved is Dictionary and is_equal_approx(float(saved.get("vol_music",-1)),0.55), "controller adjustment persists the isolated music setting")
	var before: Dictionary = audio.vol.duplicate()
	await tap(4,JOY_BUTTON_DPAD_DOWN)
	ok(root.gui_get_focus_owner() is HSlider and root.gui_get_focus_owner() != music and audio.vol == before, "another controller navigates away without changing volume")
	var master: HSlider = settings.find_child("vol_master",true,false)
	master.value = 0.05
	master.grab_focus()
	await frames()
	await tap(4,JOY_BUTTON_DPAD_LEFT)
	var master_bus := AudioServer.get_bus_index(audio.VOLS.master)
	ok(is_zero_approx(master.value) and is_zero_approx(float(audio.vol.master)) and master_bus >= 0 and AudioServer.is_bus_mute(master_bus), "controller can mute Master at zero percent")
	ok((master.get_meta("focus_row") as Control).find_child("Percent",true,false).text == "0%", "zero volume has a clear numeric readout")
	await tap(4,JOY_BUTTON_DPAD_RIGHT)
	ok(is_equal_approx(float(audio.vol.master),0.05) and not AudioServer.is_bus_mute(master_bus), "controller can unmute Master with one right press")
	print("VOLUME_CONTROLS COMPLETE failures=",fails)
	quit(int(fails>0))
