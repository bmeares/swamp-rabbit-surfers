extends SceneTree
var failures:=0
func _initialize(): call_deferred("run")
func button(device: int,index: int,pressed: bool) -> InputEventJoypadButton:
	var event:=InputEventJoypadButton.new()
	event.device=device
	event.button_index=index
	event.pressed=pressed
	return event
func tap(device: int,index: int):
	Input.parse_input_event(button(device,index,true))
	await process_frame
	Input.parse_input_event(button(device,index,false))
	await process_frame
func axis(device: int,amount: float,which:=JOY_AXIS_LEFT_X):
	var event:=InputEventJoypadMotion.new()
	event.device=device
	event.axis=which
	event.axis_value=amount
	Input.parse_input_event(event)
	await process_frame
func key(index: int,pressed: bool,echo:=false):
	var event:=InputEventKey.new()
	event.keycode=index
	event.pressed=pressed
	event.echo=echo
	Input.parse_input_event(event)
	await process_frame
func mouse(position: Vector2,pressed: bool):
	var event:=InputEventMouseButton.new()
	event.button_index=MOUSE_BUTTON_LEFT
	event.position=root.get_final_transform()*position
	event.pressed=pressed
	Input.parse_input_event(event)
	await process_frame
func check(ok: bool,message: String):
	print("SLIDERS ","PASS " if ok else "FAIL ",message)
	if not ok: failures+=1
func run():
	load("res://world/env.gd").save_quality("High")
	var main: Node=load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene=main
	for i in 5: await process_frame
	var audio: Node=root.get_node("Audio")
	var layer:=CanvasLayer.new()
	layer.layer=50
	root.add_child(layer)
	var panel: Control=audio.sliders()
	panel.position=Vector2(20,20)
	panel.custom_minimum_size.x=520.0 # as wide as its place in the menus; alone, each slider shrinks to its grabber
	panel.add_to_group("coop_join_panel")
	layer.add_child(panel)
	for slider in panel.find_children("*","HSlider",true,false): slider.scrollable=false
	for i in 5: await process_frame
	var ui: Node=root.get_node("ControllerUI")
	ui.set_process(false) # Deterministic repeat timing; input still follows real Viewport GUI dispatch.
	ui.focus_screen(panel)
	var master: HSlider=panel.find_child("vol_master",true,false)
	for device in [0,3,7]:
		master.value=0.5
		master.grab_focus()
		await tap(device,JOY_BUTTON_DPAD_LEFT)
		check(is_equal_approx(master.value,0.45),"controller%d native D-pad adjusts exactly one five-percent step" % device)
	master.value=0.5
	Input.parse_input_event(button(7,JOY_BUTTON_DPAD_RIGHT,true))
	await process_frame
	check(is_equal_approx(master.value,0.55),"held D-pad initial step is not doubled")
	ui._slider_repeat(0.34)
	check(is_equal_approx(master.value,0.55),"held controller waits before repeating")
	ui._slider_repeat(0.02)
	ui._slider_repeat(0.10)
	check(is_equal_approx(master.value,0.65),"held D-pad repeats at five percent per interval")
	Input.parse_input_event(button(7,JOY_BUTTON_DPAD_RIGHT,false))
	await process_frame
	ui._slider_repeat(1.0)
	check(is_equal_approx(master.value,0.65),"D-pad release stops adjustment")
	master.value=0.5
	await axis(3,0.8)
	check(is_equal_approx(master.value,0.55),"left stick initial native step is not doubled")
	await axis(3,0.81)
	check(is_equal_approx(master.value,0.55),"held stick packets do not add extra steps")
	ui._slider_repeat(0.36)
	check(is_equal_approx(master.value,0.60),"held stick repeats without requiring another axis packet")
	await axis(3,0.0)
	ui._slider_repeat(1.0)
	check(is_equal_approx(master.value,0.60),"neutral stick prevents volume creep")
	master.value=0.5
	await axis(3,0.8)
	Input.parse_input_event(button(7,JOY_BUTTON_DPAD_RIGHT,true))
	await process_frame
	var second_pad_start:=master.value
	ui._slider_repeat(0.36)
	await axis(3,0.0)
	ui._slider_repeat(0.10)
	check(is_equal_approx(master.value,second_pad_start+0.10),"latest controller owns one repeat and another pad's neutral does not cancel it")
	Input.parse_input_event(button(7,JOY_BUTTON_DPAD_RIGHT,false))
	await process_frame
	var volumes: Dictionary=audio.vol.duplicate()
	await tap(4,JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner() is HSlider and root.gui_get_focus_owner()!=master and audio.vol==volumes,"D-pad down changes focused row without changing volume")
	await tap(4,JOY_BUTTON_DPAD_UP)
	check(root.gui_get_focus_owner()==master and audio.vol==volumes,"D-pad up returns to previous slider without adjustment")
	await axis(4,0.8,JOY_AXIS_LEFT_Y)
	check(root.gui_get_focus_owner()!=master and audio.vol==volumes,"vertical left stick navigates instead of adjusting volume")
	await axis(4,0.0,JOY_AXIS_LEFT_Y)
	master.grab_focus()
	master.value=0.5
	await key(KEY_RIGHT,true)
	await key(KEY_RIGHT,true,true)
	await key(KEY_RIGHT,false)
	check(is_equal_approx(master.value,0.60),"native keyboard arrows and key repeat retain one step per event")
	await axis(3,0.8)
	var held:=master.value
	ui._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ui._slider_repeat(1.0)
	check(is_equal_approx(master.value,held),"OS focus loss cancels held-controller adjustment")
	await axis(3,0.81)
	ui._slider_repeat(1.0)
	check(is_equal_approx(master.value,held),"background axis packets cannot restart held adjustment")
	ui._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await axis(3,0.0)
	var rect:=master.get_global_rect()
	await mouse(rect.position+Vector2(rect.size.x*0.75,rect.size.y*0.5),true)
	await mouse(rect.position+Vector2(rect.size.x*0.75,rect.size.y*0.5),false)
	check(master.value>0.65 and root.gui_get_focus_owner()==master,"native mouse positioning still adjusts the slider")
	var touch:=InputEventScreenTouch.new()
	touch.index=0
	touch.position=root.get_final_transform()*(rect.position+Vector2(rect.size.x*0.25,rect.size.y*0.5))
	touch.pressed=true
	Input.parse_input_event(touch)
	await process_frame
	var drag:=InputEventScreenDrag.new()
	drag.index=0
	drag.position=root.get_final_transform()*(rect.position+Vector2(rect.size.x*0.35,rect.size.y*0.5))
	drag.relative=Vector2(rect.size.x*0.10,0)
	Input.parse_input_event(drag)
	await process_frame
	touch.position=drag.position
	touch.pressed=false
	Input.parse_input_event(touch)
	await process_frame
	check(master.value<0.5,"native touch press and drag still adjust the slider")
	var saved: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("user://settings.json"))
	check(is_equal_approx(float(saved.vol_master),master.value) and is_equal_approx(float(audio.vol.master),master.value),"controller and mouse changes reach audio and persisted settings")
	var retained:=master.value
	panel.free()
	panel=audio.sliders()
	panel.add_to_group("coop_join_panel")
	layer.add_child(panel)
	await process_frame
	master=panel.find_child("vol_master",true,false)
	check(is_equal_approx(master.value,retained),"reopened audio controls retain the chosen volume")
	var until:=Time.get_ticks_msec()+60000 # the title loads scripts on a worker; ending in the middle of it prints errors
	while not main._title_preloads_complete and Time.get_ticks_msec()<until: await process_frame
	main.free()
	panel.free()
	layer.free()
	print("SLIDERS DONE failures=",failures)
	quit(1 if failures else 0)
