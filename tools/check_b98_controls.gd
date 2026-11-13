extends SceneTree
var checks:=0
var failures:=0
class ValetHost extends Node:
	var save:={"difficulty":0}
	var _pause_escape_frame:=0
class ValetLife extends Node:
	var main: Node
	var closed:=false
	func end_story_concert():pass
	func close_panel():closed=true
	func finish_bike_valet(_passed: bool,_returned: int,_mistakes: int):pass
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
	var host:=ValetHost.new();root.add_child(host)
	var life:=ValetLife.new();life.main=host;root.add_child(life)
	var prompts: Script=load("res://ui/input_prompts.gd");prompts.last_device="kb"
	var valet: Control=load("res://ui/bike_valet.gd").new();valet.life=life;root.add_child(valet);valet.set_process(false)
	check(valet.start_button.text.begins_with("Space / F") and valet.leave_button.text.begins_with("Esc"),"Mary's keyboard labels show actual interact and leave keys")
	valet.pad_input(key(KEY_SPACE))
	check(valet.running and valet.use_button.text.begins_with("Space / F"),"the displayed keyboard interact key starts Mary's shift")
	valet.pad_input(key(KEY_TAB))
	check(valet.action_button.text.begins_with("Tab") and not valet.route.is_empty(),"the displayed Tab guide key routes to the next task")
	valet.pad_input(pad(JOY_BUTTON_A))
	check(valet.use_button.text.begins_with("A  ") and valet.action_button.text.begins_with("Y  ") and valet.leave_button.text.begins_with("B  "),"Mary's labels switch to the actual A/Y/B controller controls")
	valet.pad_input(pad(JOY_BUTTON_Y))
	check(not valet.route.is_empty(),"the displayed Y guide button remains functional")
	valet.pad_input(key(KEY_F))
	check(valet.use_button.text.begins_with("Space / F") and valet.movement_hint.text.contains("W / A / S / D"),"Mary's prompts return to keyboard after real keyboard input")
	var bindings: Script=load("res://ui/a11y_prefs.gd")
	bindings.bind("use",key(KEY_H))
	valet.refresh_prompts()
	check(valet.use_button.text.begins_with("Space / H"),"Mary's keyboard interact label follows a rebound Use key")
	bindings.bind("use",key(KEY_TAB));valet.refresh_prompts()
	check(valet.use_button.text.begins_with("Space  ") and valet.action_button.text.begins_with("Tab"),"Mary's reserved Guide key is never mislabeled as Interact")
	bindings.reset_bindings()
	var touch:=InputEventScreenTouch.new();touch.pressed=true;valet.pad_input(touch)
	check(valet.use_button.text==valet.interaction_label() and valet.action_button.text=="Guide me" and valet.leave_button.text=="Leave","Mary's touch buttons omit keyboard and controller prefixes")
	var mouse:=InputEventMouseButton.new();mouse.pressed=true;mouse.device=InputEvent.DEVICE_ID_EMULATION;valet.pad_input(mouse)
	check(valet.prompt_device=="touch","emulated mouse input cannot overwrite Mary's touch prompts")
	valet.pad_input(key(KEY_ESCAPE))
	check(life.closed and valet.cancelled,"the displayed Esc key leaves Mary's mission")
	valet.free();life.free();host.free()
	main.party_session=false;main._party_lobby_frame()
	for path in main.BOOT_SCRIPTS:
		while ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:await process_frame
	main.free();await frames()
	print("CONTROLS98 RESULT checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
