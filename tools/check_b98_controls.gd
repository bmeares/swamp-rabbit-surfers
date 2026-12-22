extends SceneTree
var checks:=0
var failures:=0
func _initialize():call_deferred("run")
func check(ok: bool,label: String):
	checks+=1;failures+=int(not ok)
	print("CONTROLS98 ","PASS " if ok else "FAIL ",label)
func frames(count:=3):
	for n in count:await process_frame
func pad(index: int,down:=true) -> InputEventJoypadButton:
	var event:=InputEventJoypadButton.new();event.device=7;event.button_index=index;event.pressed=down;return event
func key(code: Key,down:=true) -> InputEventKey:
	var event:=InputEventKey.new();event.keycode=code;event.physical_keycode=code;event.pressed=down;return event
func tap(index: int):
	Input.parse_input_event(pad(index));await frames(1)
	Input.parse_input_event(pad(index,false));await frames(1)
func run():
	for node in root.get_children():
		if node.name!="ControllerUI":
			var nodes: Array=[node];nodes.append_array(node.find_children("*","Node",true,false))
			for child in nodes:
				child.process_mode=Node.PROCESS_MODE_DISABLED
				child.set_process(false);child.set_physics_process(false)
	var ui:=root.get_node("ControllerUI");ui.set_process(false)
	var main: Node=load("res://../tools/b84_couch_main.gd").new();main.name="Main";root.add_child(main);current_scene=main
	main.party_session=true
	await main._start()
	var feel: Script=load("res://player/feel_prefs.gd")
	main.menus._open_pause_touch();await frames()
	var page: Node=main.menus.pause_ui.find_child("ControlsPage",true,false)
	var steering: HSlider=page.find_child("LeftStickSensitivity",true,false)
	var camera: HSlider=page.find_child("CameraSensitivity",true,false)
	check(steering!=null and camera!=null,"actual pause Controls page contains both controller sensitivity sliders")
	if steering==null or camera==null:quit(1);return
	var display: Node=main.menus.pause_ui.find_child("DisplayPage",true,false)
	check(display.find_child("LeftStickSensitivity",true,false)==null and display.find_child("CameraSensitivity",true,false)==null,"controller sensitivities cannot be misplaced in Display")
	check(main.menus.pause_ui.find_child("TouchLookSensitivity",true,false)==null,"desktop pause settings omit touch-only sensitivity")
	main.menus.pause_ui.find_child("ControlsTab",true,false).pressed.emit();await frames()
	check(steering.is_visible_in_tree() and camera.is_visible_in_tree(),"selecting Controls reveals both sliders")
	steering.value=.25;steering.grab_focus();await tap(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(steering.value,.2) and is_equal_approx(feel.turn_sensitivity(),.2),"controller D-pad lowers steering to 20 percent and applies it immediately")
	camera.value=.25;camera.grab_focus();await tap(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(camera.value,.2) and is_equal_approx(feel.camera_sensitivity(),.2),"controller D-pad lowers camera look to 20 percent and applies it immediately")
	check(page.find_child("CameraSensitivityValue",true,false).text.begins_with("20%") and page.find_child("LeftStickSensitivityValue",true,false).text.begins_with("20%"),"both sliders show their current percentage")
	feel.reload()
	check(is_equal_approx(feel.turn_sensitivity(),.2) and is_equal_approx(feel.camera_sensitivity(),.2),"both controller sensitivity choices survive a settings reload")
	main.menus.close_pause();await frames();main.menus._open_pause_touch();await frames()
	page=main.menus.pause_ui.find_child("ControlsPage",true,false)
	check(is_equal_approx(page.find_child("CameraSensitivity",true,false).value,.2) and is_equal_approx(page.find_child("LeftStickSensitivity",true,false).value,.2),"reopened Controls page retains the chosen values")
	page.find_child("LeftStickSensitivityReset",true,false).pressed.emit()
	check(is_equal_approx(feel.turn_sensitivity(),feel.TURN_SENS_DEFAULT) and is_equal_approx(feel.camera_sensitivity(),.2),"steering reset does not reset camera sensitivity")
	page.find_child("CameraSensitivityReset",true,false).pressed.emit()
	check(is_equal_approx(feel.camera_sensitivity(),feel.CAM_SENS_DEFAULT),"camera has its own reset to default")
	main.menus.close_pause();await frames()
	var title_settings: Control=main.menus._settings(false)
	check(title_settings.find_child("LeftStickSensitivity",true,false)!=null and title_settings.find_child("CameraSensitivity",true,false)!=null and title_settings.find_child("TouchLookSensitivity",true,false)==null,"title settings expose controller controls without a desktop touch slider")
	title_settings.free()
	# A task in the world names the button of whatever is in her hands, also after Use was moved to another one.
	var prompts: Script=load("res://ui/input_prompts.gd")
	var line:="F to cut the ribbon"
	for step in [[key(KEY_W),"F to cut the ribbon","the keyboard"],[pad(JOY_BUTTON_Y),"Press X to cut the ribbon","the controller"],[key(KEY_W),"F to cut the ribbon","the keyboard again"]]:
		prompts.note_event(step[0])
		check(prompts.adapt(line)==step[1],"a prompt names the Use button of %s (%s)" % [step[2],prompts.adapt(line)])
	var bindings: Script=load("res://ui/a11y_prefs.gd")
	prompts.note_event(pad(JOY_BUTTON_Y))
	bindings.bind("use",pad(JOY_BUTTON_LEFT_STICK))
	check(prompts.adapt(line)!="Press X to cut the ribbon" and prompts.adapt(line).ends_with(" to cut the ribbon"),"and the new one after Use was moved (%s)" % prompts.adapt(line))
	bindings.reset_bindings()
	prompts.note_event(key(KEY_W))
	main.party_session=false;main._party_lobby_frame()
	for path in main.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
	main.free();await frames()
	print("CONTROLS98 RESULT checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
