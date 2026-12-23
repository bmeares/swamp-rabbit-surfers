extends SceneTree
## Run with tools/run_check.sh check_sunday. Rendered: -- --out=/absolute/dir
## Test a Linux PCK with the matching Godot editor, --main-pack, and a fresh XDG_DATA_HOME.
var host
var trip
var out := ""
var failures := 0
var bench := false

func _initialize():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.substr(6)
		if arg=="--sunday-bench": bench = true
	run.call_deferred()

func check(condition, label):
	print("SUNDAY ", "PASS " if condition else "FAIL ",label)
	if not condition: failures += 1

func frames(n := 2):
	for i in n: await process_frame

func shot(label: String):
	if out.is_empty() or DisplayServer.get_name()=="headless": return
	await frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(label+".png"))

func press(button):
	for state in [true,false]:
		var event := InputEventJoypadButton.new()
		event.pressed = state
		event.button_index = button
		event.device = 0
		Input.parse_input_event(event)
		await process_frame

## The end of the road: tea, the second visit, all ten at the table, the photo, and one gamepad.
func the_table():
	var friends = load("res://sunday/neighbors.gd")
	var spoken := ""
	for file in ["friends","npcs","dialogue"]: spoken += JSON.stringify(JSON.parse_string(FileAccess.get_file_as_string("res://data/content/"+file+".json")),"",false)
	for id in friends.AGAIN:
		for line in friends.AGAIN[id]+friends.TABLE[id]:
			check(spoken.contains(line.trim_suffix(".")),id+" already says: "+line)
	check(spoken.contains(friends.CHEESE),"Mike and the cheese")
	for stop in trip.valley.stops:
		check(stop.root.distance_to(trip.valley.river.get_closest_point(stop.root))>3.2,stop.id+" stands on dry ground")
	trip.travel(trip.valley.stops[0].d)
	trip.action("bell")
	check(trip.words()!=trip.current.hello or trip.talks[trip.current.id]%2==0,"something new to say")
	trip.action("ok")
	trip.action("ok")
	trip.travel(trip.valley.length)
	trip.advance(.016,0,0,0)
	var lanes := {}
	for petal in trip.particles: lanes[roundi(petal.position.distance_to(trip.valley.at(trip.valley.length)))] = true
	check(lanes.size()>5,"petals spread at the end of the road")
	check(trip.terrace.feast and trip.terrace.company.size()==11,"all ten wait for her")
	await press(JOY_BUTTON_A)
	check(trip.page=="feast" and trip.terrace.her.visible and not trip.bike.visible,"sits down among them")
	await press(JOY_BUTTON_X)
	await frames(20)
	check(trip.terrace.her.cheers>0.,"raises her cup")
	await press(JOY_BUTTON_A)
	for i in 600:
		if trip.page=="photo": break
		await process_frame
	check(trip.page=="photo","photo")
	if DisplayServer.get_name()!="headless": check(FileAccess.file_exists(trip.PRINT) and trip.picture!=null,"print kept")
	await press(JOY_BUTTON_A)
	check(trip.page=="" and trip.bike.visible and trip.heading==-1,"on her way home")
	var before: float = trip.d
	for state in [true,false]:
		var other := InputEventJoypadMotion.new()
		other.device = 1
		other.axis = JOY_AXIS_LEFT_Y
		other.axis_value = -1. if state else 0.
		Input.parse_input_event(other)
		await frames(20)
	check(trip.hand==0 and is_equal_approx(trip.d,before),"a second gamepad leaves her bike alone")

func run():
	if FileAccess.file_exists("user://sunday.cfg") or FileAccess.file_exists("user://slots.json"):
		push_error("Use an empty test data directory")
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,800)
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	await frames(4)
	var menu: Control = host.menus.title_ui
	var before: Dictionary = host.save.duplicate(true)
	for item in ["NewGame","FreePlay","PartyMode","Sunday","Friends","Settings"]:
		check(menu.has_node("Menu/"+item),item+" on title")
	await shot("menu")
	var cont = menu.get_node("Menu/Continue")
	cont.visible = true
	var sizes = load("res://ui/ui_size.gd")
	var scale_before = root.content_scale_factor
	for setting in ["Large","Larger"]:
		sizes.apply(root,setting)
		host.menus._fit_title()
		await frames(3)
		var last = menu.get_node("Menu/Quit").get_global_rect()
		check(last.end.y<=root.get_visible_rect().size.y and last.position.y>0,"saved game fits at "+setting)
		if setting=="Larger": await shot("saved")
	cont.visible = false
	root.content_scale_factor = scale_before
	host.menus._fit_title()
	await frames(3)
	var cast: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs
	var kit = load("res://content/char_kit.gd")
	var content = load("res://content/content.gd")
	for row in cast:
		if not kit.likeness().has(row.id): continue
		var person = content.npc_body(row)
		var mesh = person.find_child("kit_body",true,false)
		check(mesh!=null and mesh.mesh.resource_path.ends_with("/"+row.id+".res"),row.id+" full city sculpt")
		if person.has_meta("lod1"): person.get_meta("lod1").free()
		person.free()
	var player = load("res://player/player.gd")
	for build in ["female","male"]:
		for face in player.ids("faces",build):
			var rider = player.wardrobe_rider(player.normalize({"build":build,"face":face}))
			# a kit without that face node wears the sculpt on its plain face
			var mesh = rider.find_children("face_*","MeshInstance3D",true,false).filter(func(m): return m.visible).front()
			check(mesh!=null and mesh.mesh.resource_path.ends_with(build+"_face_"+face+".res"),build+" "+face+" wardrobe")
			for part in rider.find_children("*","MeshInstance3D",true,false):
				if part.visible and (part.name=="body" or str(part.name).begins_with("outfit_") or str(part.name).begins_with("hair_")):
					check(part.mesh.resource_path.ends_with(build+"_"+str(part.name)+".res"),build+" sculpted "+str(part.name))
			rider.free()
	check(menu.get_node("Menu/Play").visible and not menu.get_node("Menu/FreePlay").visible,"compact home")
	menu.get_node("Menu/Play").grab_focus()
	await press(JOY_BUTTON_A)
	await frames(3)
	check(menu.get_node("Menu/FreePlay").is_visible_in_tree(),"play opens mode list")
	await shot("modes")
	for setting in ["Standard","Large","Larger"]:
		sizes.apply(root,setting)
		host.menus._fit_title()
		await frames(4)
		var previous := menu.get_node("Menu/Back").get_global_rect() as Rect2
		for choice in ["NewGame","FreePlay","PartyMode","Sunday","GameSlots","Friends","Back"]:
			var button = menu.get_node("Menu/"+choice)
			button.grab_focus()
			await frames(3)
			var caption: Label = menu.get_node("Menu/RideCaption")
			var art: TextureRect = menu.get_node("TitleBackground")
			var bottom: Rect2 = menu.get_node("Menu/Back").get_global_rect()
			check(caption.get_line_count() <= 2 and caption.get_visible_line_count() == caption.get_line_count()
				and caption.text == art.CAPTIONS[choice], setting+" "+choice+" full caption")
			check(art.texture.resource_path == art.PHOTOS[choice], setting+" "+choice+" ride photo")
			check(previous.is_equal_approx(bottom) and bottom.end.y<=root.get_visible_rect().size.y
				and bottom.position.y>0, setting+" "+choice+" fits without a shifting menu")
	root.content_scale_factor = scale_before
	host.menus._fit_title()
	await frames(3)
	await press(JOY_BUTTON_B)
	await frames(3)
	check(menu.get_node("Menu/Play").has_focus(),"back returns to Play")
	await press(JOY_BUTTON_A)
	await frames(3)
	menu.get_node("Menu/Sunday").grab_focus()
	await press(JOY_BUTTON_A)
	await frames()
	var overlay = menu.get_node_or_null("Sunday")
	check(overlay!=null,"controller entered Sunday Rides")
	if overlay==null: quit(1);return
	trip = overlay.trip
	check(trip.active and trip.valley.length>500 and trip.valley.stops.size()==10,"complete route")
	await shot("start")
	Input.action_press("move_forward")
	for i in 90: trip.advance(.016,1,0,0)
	Input.action_release("move_forward")
	check(trip.d>trip.valley.span+4,"pedal")
	await press(JOY_BUTTON_Y)
	check(trip.heading==-1,"reverse")
	await press(JOY_BUTTON_A)
	check(trip.jump>0,"hop")
	trip.travel(trip.valley.stops[3].d-4)
	await shot("downtown")
	trip.flowers=3
	trip.advance(.016,0,0,0)
	check(trip.flowers==3,"stationary rider does not gather flowers")
	await press(JOY_BUTTON_X)
	check(trip.page=="hello","meet")
	await shot("chat")
	await press(JOY_BUTTON_A)
	check(trip.friends.size()==1,"record conversation")
	await press(JOY_BUTTON_X)
	check(trip.flowers==0 and trip.gifts.size()==1 and trip.paint==0,"gift unlocks a paint and leaves her bike as it is")
	check(trip.page=="thanks" and trip.current.actor.flowers!=null and trip.current.actor.THANKS.has(trip.current.id),"recipient responds")
	await shot("bouquet")
	await press(JOY_BUTTON_START)
	check(trip.page=="book","ride book")
	await shot("book")
	await press(JOY_BUTTON_DPAD_RIGHT)
	await press(JOY_BUTTON_Y)
	await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(trip.paint==1 and trip.sun_time==1 and trip.rider_style==1,"live bike preview")
	check(trip.valley.lamplight.visible,"lamps are on at sunset")
	for i in 2: await press(JOY_BUTTON_RIGHT_SHOULDER)
	check(not trip.valley.lamplight.visible,"lamps are off by day")
	await press(JOY_BUTTON_X)
	check(trip.page=="history","read history")
	await shot("history")
	await press(JOY_BUTTON_B)
	await press(JOY_BUTTON_B)
	if bench:
		for place in ["Main","Unity","Falls"]:
			trip.travel({"Main":90,"Unity":313,"Falls":trip.valley.span-9}[place])
			await frames(40)
			var times := []
			var now := Time.get_ticks_usec()
			for i in 240:
				trip.d += .083
				await process_frame
				var end := Time.get_ticks_usec()
				times.append((end-now)*.001)
				now = end
			times.sort()
			print("SUNDAY BENCH ",place," median_ms=",times[120]," p95_ms=",times[228]," p99_ms=",times[237]," FPS=",Engine.get_frames_per_second())
	for stop in trip.valley.stops:
		trip.travel(stop.d)
		check(trip.current.id==stop.id,stop.id+" reachable")
		check(stop.actor.THANKS.has(stop.id),stop.id+" bouquet reply")
		trip.action("bell")
		if stop.id in ["mary_mcgowan","steve_eager","knox_white","shannon_lavrine"]: await shot(stop.id)
		trip.action("ok")
		trip.action("ok")
	check(trip.friends.size()==10,"all ten, no repeats")
	trip.travel(trip.valley.length-6)
	await shot("cafe")
	trip.travel(1)
	trip.action("reverse")
	await shot("library")
	await press(JOY_BUTTON_START)
	await press(JOY_BUTTON_BACK)
	await frames()
	check(not menu.has_node("Sunday") and menu.get_node("Menu").visible,"title restored")
	check(host.save==before,"Story/Free Play unchanged")
	host.menus._sunday()
	trip = menu.get_node("Sunday").trip
	check(trip.friends.size()==10 and trip.gifts.size()==1 and trip.paint==1 and trip.d==1,"save/reload")
	check(trip.valley.stops[3].actor.flowers!=null,"gift is visible after reload")
	for stop in trip.valley.stops:
		trip.travel(stop.d)
		trip.flowers = 3
		var received: bool = stop.id in trip.gifts
		trip.action("bell")
		trip.action("ok")
		trip.action("bell")
		if received:
			check(trip.page=="reply" and trip.flowers==3,"keeps flowers on repeat")
		else:
			check(trip.page=="thanks" and trip.flowers==0 and stop.actor.flowers!=null,stop.id+" got bouquet")
			if stop.id=="mary_mcgowan": await shot("valet")
		trip.action("ok")
		check(trip.page=="","return to ride from "+stop.id)
	check(trip.paint==1 and trip.gifts.size()==10,"all colors unlocked, her own kept")
	await the_table()
	menu.get_node("Sunday").leave()
	await frames()
	for item in ["NewGame","FreePlay"]:
		menu.get_node("Menu/"+item).pressed.emit()
		await frames()
		check(menu.has_node("ModeChoice"),item+" slot screen")
		await shot(item)
		host.menus._close_slots(menu.get_node("ModeChoice"))
		await frames()
	print("SUNDAY TOTAL failures=",failures)
	quit(1 if failures else 0)
