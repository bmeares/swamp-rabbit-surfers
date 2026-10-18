extends SceneTree
# Native settings check; always use an isolated XDG_DATA_HOME. No world boot.
var checks:=0
var failures:=0
func _initialize(): call_deferred("run")
func check(ok: bool, message: String):
	if not ok: failures+=1; push_error(message)
	checks+=1
func run():
	if DisplayServer.get_name()=="headless": quit(77); return
	var display=load("res://ui/display_prefs.gd")
	display.write("fullscreen",false)
	load("res://world/env.gd").save_quality("Basic")
	var main=load("res://main.tscn").instantiate(); root.add_child(main); current_scene=main
	for i in 8: await process_frame
	var settings: VBoxContainer=main.menus._settings(false); main.menus.add_child(settings)
	var limit: OptionButton=settings.find_child("FrameLimit",true,false)
	check(limit!=null and limit.item_count==3,"Native frame limit menu is missing")
	if limit==null: return
	for i in 3:
		limit.select(i); limit.item_selected.emit(i)
		var rate: int=[60,90,120][i]
		check(Engine.max_fps==rate and display.frame_limit()==rate,"Frame limit did not apply/persist")
	display.set_vsync(true)
	var refresh:=DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	check(absf(display.target_fps()-minf(120.0,refresh))<.05,"VSync target does not match monitor")
	display.set_vsync(false)
	check(is_equal_approx(display.target_fps(),120.0),"Uncapped presentation should target selected 120 FPS")
	display.set_frame_limit(60); display.set_vsync(true)
	check(absf(display.target_fps()-minf(60.0,refresh))<.05,"60 FPS target was ignored")
	display.set_frame_limit(120)
	main._apply_physics_tier("High")
	check(Engine.physics_ticks_per_second==60 and physics_interpolation,"High should interpolate 60 Hz simulation")
	main._apply_physics_tier("Low")
	check(Engine.physics_ticks_per_second==30 and physics_interpolation,"Low should interpolate 30 Hz simulation")
	check(not root.get_node("PerfTelemetry")._measure,"Ordinary play should not enable GPU timing capture")
	var environment=load("res://world/env.gd").new(); main.add_child(environment)
	environment.apply("High"); environment.set_render_resolution("Auto")
	check(root.get_node("PerfTelemetry")._adaptive_measure,"Auto resolution needs GPU timing")
	environment.set_render_resolution("Native")
	check(not root.get_node("PerfTelemetry")._adaptive_measure,"Native resolution should release adaptive GPU timing")
	print("FRAME_PACING PASS checks=",checks," monitor_hz=",refresh," vsync_target=",display.target_fps())
	quit(0 if failures==0 else 1)
