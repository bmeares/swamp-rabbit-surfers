extends SceneTree
var failures := 0
func check(ok: bool, label: String):
	print("B27 ","PASS " if ok else "FAIL ",label)
	if not ok: failures += 1
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	var host = load("res://main.tscn").instantiate();root.add_child(host);await process_frame
	host._offline();await process_frame;host.menus.hide_title();root.disable_3d=false
	await host.teleport(Vector3(15,0,-652))
	var p = host.me();p.set_physics_process(false)
	host.content.set_physics_process(false)
	host.save.free_play=false;host.save.owned=[];host.save.bucks=10000
	var life = host.lifestyle
	var perks: Array = life.catalog.store.filter(func(it): return it.kind == "perk")
	for id in ["helmet_falls_mist","helmet_west_end","helmet_blue_ridge"]:
		var matches: Array = life.catalog.store.filter(func(it):return it.id==id)
		check(matches.size()==1 and host.PLAYER.normalize({"helmet_colour":matches[0].value}).helmet_colour==matches[0].value,"new helmet tint supported "+id)
	check(perks.size()==6,"six useful Greenville equipment upgrades")
	for item in perks:
		if item.id in ["perk_swamp_tank","perk_bwg_bearings"]:
			var original: int=host.save.bucks
			life.buy_item(item);await process_frame
			check(original==host.save.bucks and item.id not in host.save.owned,"cannot upgrade missing vehicle "+item.id)
			host.save.owned.append("jetpack" if item.id=="perk_swamp_tank" else "bike")
		var bucks: int = host.save.bucks
		life.buy_item(item);await process_frame
		check(host.save.bucks==bucks-int(item.price) and item.id in host.save.owned,"buy "+item.id)
		life.buy_item(item);await process_frame
		check(host.save.bucks==bucks-int(item.price),"owned upgrade cannot charge twice "+item.id)
	life.close_panel();await process_frame
	check(is_equal_approx(p.gear_fuel,.65) and is_equal_approx(p.gear_endurance,.65) and is_equal_approx(p.gear_regen,1.5),"gear benefits applied")
	check(is_equal_approx(p.JET_BURN,.16) and is_equal_approx(p.JET_HOVER_BURN,.032),"base jetpack lasts 25% longer")
	var ix = root.get_node("Interact")
	ix.explore.bind()
	var photo = ix.explore.photo
	check(photo.enter(),"photo opens")
	photo.adjust_zoom(1000)
	check(photo.focal==120,"wildlife lens allows120mm")
	photo.adjust_zoom(-1000)
	check(is_equal_approx(photo.fov_for(photo.focal),65.),"wide angle matches the gameplay field of view")
	check(photo.max_distance()==22,"tripod expands orbit to22m")
	if photo.chrome.has_node("Dolly/Slider"):
		photo._refresh_chrome()
		photo.chrome.get_node("Dolly/Slider").value=21
		check(photo.dist==21,"phone distance slider controls tripod range")
	photo.focal=50
	Input.action_press("photo");Input.action_press("photo_zoom_in")
	for i in 4:await process_frame
	Input.action_release("photo");Input.action_release("photo_zoom_in")
	check(photo.active and photo.focal>50,"RB overlapping action zooms without leaving")
	var touch := InputEventScreenTouch.new();touch.index=0;touch.pressed=true;touch.position=Vector2(250,400);photo._unhandled_input(touch)
	touch=InputEventScreenTouch.new();touch.index=1;touch.pressed=true;touch.position=Vector2(450,400);photo._unhandled_input(touch)
	var before: float = photo.focal
	var drag := InputEventScreenDrag.new();drag.index=1;drag.position=Vector2(550,400);photo._unhandled_input(drag)
	check(photo.focal>before,"two-finger spread zooms")
	touch=InputEventScreenTouch.new();touch.index=1;touch.pressed=false;photo._input(touch)
	before=photo.focal;drag.index=0;drag.position=Vector2(260,405);photo._unhandled_input(drag)
	check(photo.focal==before,"return to one finger orbits without zoom snap")
	var key := InputEventKey.new();key.physical_keycode=KEY_P;key.pressed=true;Input.parse_input_event(key)
	await process_frame
	await process_frame
	key=InputEventKey.new();key.physical_keycode=KEY_P;key.pressed=false;Input.parse_input_event(key)
	check(not photo.active,"real P key exits without immediate reentry")
	photo.exit(true)
	check(photo._touches.is_empty() and p.visible,"photo exit clears fingers and keeps player visible")
	host.save.owned=[];life.apply_gear()
	check(p.gear_fuel==1 and p.gear_endurance==1 and p.gear_regen==1,"new slot resets gear benefits")
	check(photo.max_focal()==70 and photo.max_distance()==14,"new slot has baseline camera")
	p.mode="bike";host.save.story_completed=[];host.save.done=[];host.save.flags=[]
	check(not life.quick_trick(),"trick locked before parade")
	host.save.done=["q_mary_parade"]
	check(life.quick_trick() and p.trick_kind=="wheelie","legacy parade completion unlocks one-button wheelie")
	p.stop_trick();p.mode="skates"
	check(life.quick_trick() and p.trick_kind=="twirl","one-button skating twirl")
	p.stop_trick();p.parked=true
	check(not life.quick_trick(),"parked/modal trick guard")
	p.parked=false
	if "--render" in OS.get_cmdline_user_args():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED);DisplayServer.window_set_size(Vector2i(720,1280));root.size=Vector2i(720,1280)
		life.shop();await process_frame
		life.panel.category="Gear";life.panel.refresh()
		for i in 5: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b27-qa/gear-store.png")
		life.close_panel();await process_frame;photo.enter()
		for i in 8:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://../build/b27-qa/photo-controls.png")
		var view := root.get_visible_rect()
		check(view.encloses(photo.chrome.get_node("Dolly").get_global_rect()),"phone distance slider fits")
		for button in photo.chrome.get_node("TouchActions").get_children():check(view.encloses(button.get_global_rect()),"phone photo control fits "+button.name)
		photo.exit(true)
	print("B27 COMPLETE failures=",failures)
	host.queue_free();await process_frame;quit(1 if failures else 0)
