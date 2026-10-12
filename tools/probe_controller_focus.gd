extends SceneTree
func _initialize(): call_deferred("run")
func measure(callable: Callable, count := 30) -> Dictionary:
	var samples := []
	for i in count:
		var start := Time.get_ticks_usec()
		callable.call()
		samples.append((Time.get_ticks_usec()-start)/1000.0)
	samples.sort()
	var total := 0.0
	for sample in samples: total += float(sample)
	return {"calls":count,"total_ms":total,"mean_ms":total/count,"median_ms":samples[count/2],"p95_ms":samples[mini(count-1,int(count*0.95))]}
func run():
	load("res://world/env.gd").save_quality("High")
	root.size=Vector2i(1280,800)
	var main: Node=load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene=main
	for i in 5: await process_frame
	main.menus._new_game_wardrobe(1,"free",0)
	for i in 8: await process_frame
	var ui: Node=root.get_node("ControllerUI")
	ui.set_process(false)
	var wardrobe: Control=main.menus.wardrobe_ui
	var controls: Array[Control]=[]
	ui._focusables(wardrobe,controls)
	var event:=InputEventJoypadMotion.new()
	event.device=3
	event.axis=JOY_AXIS_LEFT_X
	event.axis_value=0.7
	var focus := measure(func(): ui.focus_screen(wardrobe))
	var event_time := measure(func(): ui._input(event))
	var owner:=root.gui_get_focus_owner()
	var neighbor:=owner.focus_neighbor_bottom if owner else NodePath()
	print("FOCUS_PROFILE ",JSON.stringify({"controls":controls.size(),"focus_screen":focus,"axis_event":event_time,"focus_owner":str(owner.name) if owner else "none","neighbor":str(neighbor)}))
	main.free()
	quit(0)
