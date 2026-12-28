extends SceneTree
## GODOT=/path/to/godot tools/run_check.sh check_postcard_camera
## Exercises the camera and book in a fresh, isolated Free Play profile.
var checks := 0
var failures := 0
var host

func _initialize():
	run.call_deferred()

func check(ok: bool, description: String):
	checks += 1
	if not ok:
		failures += 1
		print("POSTCARDS FAIL ", description)

func frames(n := 5):
	for i in n: await process_frame

func open_book():
	host.menus.open_pause()
	await frames()
	var book = host.menus.open_scrapbook("Postcards")
	await frames()
	return book

func _loose_buttons() -> Array:
	var ids: Array = []
	for id in Node.get_orphan_node_ids():
		if instance_from_id(id) is Button: ids.append(id)
	return ids

func run():
	var before := _loose_buttons()
	var photo = load("res://ui/photo_mode.gd")
	for y in [-1.,0.,1.]:
		for trigger in [.1,.5,1.]:
			check(photo.framing_axis(y,0,trigger,-trigger,true).is_equal_approx(Vector2(y,0)), "RT only takes a photo")
			check(photo.framing_axis(y,trigger,0,trigger,true).is_equal_approx(Vector2(0,y) if trigger > .2 else Vector2(y,0)), "LT changes what the stick controls")
	check(photo.framing_axis(0,0,0,1,false) == Vector2.RIGHT, "keyboard tilt")
	check(photo.framing_axis(0,0,0,-1,true) == Vector2.UP, "keyboard dolly")
	var cards = load("res://ui/info_cards.gd")
	var notes := [
		{"id":"area:Unity Park","title":"Unity Park","body":"Explore the neighborhood and meet its people."},
		{"id":"place:Unity Park","title":"Unity Park","body":"An opening date","source":"City"},
		{"id":"lore:unity","title":"Unity Park","body":"Another story","source":"Museum"},
		{"id":"place:neighborhood","title":"Now entering Southernside","body":"Other place"}]
	var pages: Array = cards.group_notes(notes)
	check(pages.size()==2 and pages[1].title=="Southernside", "places stay in discovery order")
	check(pages[0].body=="An opening date\n\nAnother story" and pages[0].source=="City · Museum", "same place keeps each distinct story and attribution")
	check(notes.size()==4 and notes[3].title=="Now entering Southernside", "reading never edits stored ids or titles")

	var world = load("res://world/world_builder.gd").new()
	for path in world.MEADOW:
		var src: Array = world._mm_source(path,"",null)
		var expected: Mesh = load("res://world/town_flowers.gd").SHRUB if path.ends_with("/winterberry.res") else world.MEADOW[path]
		check(expected != null and src[0] == expected and src[2].get_shader_parameter("meadow"),"modeled ground cover for " + path)
		world._season_key(path,"winter")
		check((src[2].get_shader_parameter("dormant") == true) == (not path.ends_with("/river_stone.res")),"plants die back, rock stays put")
		world._season_key(path,"spring")
		check(not src[2].get_shader_parameter("dormant"),"spring flowers return")
	world.free()

	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://postcard-test.json"
	root.add_child(host)
	current_scene = host
	await frames()
	host.save.free_play = true
	host.save.new_slot = true
	host.save.done = []
	host.save.story_completed = []
	host.save.flags = []
	host.save.quests = {}
	host.save.time = {"hour":10.5,"season":"spring","day":0}
	await host.begin(false)
	await frames(12)
	var book = await open_book()
	var camera = book.ex.photo
	var button = book.find_child("OpenCamera", true, false)
	check(button != null and book.current.grid.get_child_count()==0, "sample picture is never a saved photo")
	book.show_tab("Photo requests")
	await frames()
	var track = book.current.find_child("Track", true, false)
	track.pressed.emit()
	await frames()
	track = book.current.find_child("Track", true, false)
	check(track.text=="Clear pin" and root.gui_get_focus_owner()==track, "mapped photo request keeps focus")
	track.pressed.emit()
	await frames()
	check(book.current.find_child("Track", true, false).text=="Show on map", "request pin can be cleared")
	book.show_tab("Postcards")
	await frames()
	book.find_child("OpenCamera", true, false).pressed.emit()
	await frames()
	check(camera.active and not paused and host.menus.pause_ui==null, "camera opens after pause leaves the screen")
	check(camera.chrome.get_node("Paper").get_global_rect().encloses(camera.chrome.get_node("Box").get_global_rect()), "caption stays on paper")
	if camera.chrome.has_node("Shutter"):
		for mode in ["pad","kb"]:
			var prompt = load("res://ui/input_prompts.gd")
			var original = prompt.last_device
			prompt.last_device = mode
			await frames()
			var chrome: Control = camera.chrome
			var shutter: Control = chrome.get_node("Shutter")
			check(not chrome.get_node("Paper").get_global_rect().intersects(shutter.get_global_rect()), "shutter clear of caption on " + mode)
			check(not chrome.get_node("HidePlayer").get_global_rect().intersects(chrome.get_node("WideAngle").get_global_rect()), "lens reset clear of rider toggle on " + mode)
			check(root.get_visible_rect().encloses(chrome.get_node("Keys").get_global_rect()), "keycaps on screen on " + mode)
			prompt.last_device = original
	for i in 3:
		camera.grade = i
		var saved: Dictionary = await camera.save_postcard()
		check(not saved.is_empty(), "capture %d" % i)
	camera.exit(true)
	await frames()
	book = await open_book()
	var page: Control = book.current
	check(page.grid.get_child_count()==3, "three prints")
	page.grid.get_child(2).pressed.emit()
	await frames()
	check(page.selection==2 and page.viewer.visible, "open a print")
	page._advance(1)
	await frames()
	check(page.selection==0, "album wraps")
	book.close_book()
	await frames()
	check(is_instance_valid(book) and root.gui_get_focus_owner()==page.grid.get_child(0), "back returns to selected print")
	page.find_child("Filter_Dusk",true,false).pressed.emit()
	await frames()
	check(page.grid.get_child_count()==1 and page.grid.get_child(0).get_meta("postcard").grade=="Dusk","filter and open by look")
	var trip: Node = book.ex
	check(page.find_child("Stamps",true,false).get_child_count()==1, "unvisited places stay secret")
	for site in trip.spots.list: trip.journal().frames.append(site.reward.id)
	trip.journal().frames.append("reedy_ride")
	trip.journal().frames.append("heritage_green")
	trip.journal().frames.append("christmas_outing")
	trip.journal().frames.append("pressed_flowers")
	book.show_tab("Journal")
	await frames()
	book.show_tab("Postcards")
	await frames()
	var all: Control = book.current.find_child("Stamps",true,false)
	check(all.get_child_count()==trip.spots.frame_count(), "each frame has its own stamp")
	for mark in all.get_children():
		check(mark.custom_minimum_size.x>=44. and mark.custom_minimum_size.y>=44., "stamp touch target")
		check(mark.accessibility_name.contains(mark.frame.name) and mark.focus_mode==Control.FOCUS_ALL, "spoken name and controller focus")
		mark.grab_focus()
		check(book.current.find_child("Selected",true,false).text.contains(mark.frame.name), "focus identifies the frame")
	var ginger: Button = all.get_node("gingersnap")
	ginger.grab_focus()
	check(book.current.find_child("Selected",true,false).text.contains("Linky Stone Park"), "remember the place it came from")
	ginger.pressed.emit()
	await frames()
	check(camera.active and camera.frame().id=="gingersnap" and not paused, "open camera with chosen stamp")
	var print_data: Dictionary = await camera.save_postcard()
	check(print_data.frame=="gingersnap", "chosen frame saved with image")
	camera.exit(true)
	await frames()
	await _memory_board(trip)
	host.queue_free()
	await frames()
	for id in _loose_buttons():
		if id not in before: check(false, "map and unplayed story cards own their buttons")
	print("POSTCARDS DONE checks=",checks," failures=",failures)
	quit(1 if failures else 0)

func _memory_board(ex: Node):
	var cottage: Node = host.get_node("Home")
	check(cottage.has_key(),"Free Play has its cottage")
	var photos: Array = ex.journal().postcards
	for i in 9:
		var path := "user://board_%d.png" % i
		var paper := Image.create(64,40,false,Image.FORMAT_RGB8)
		paper.fill(Color.from_hsv(.1*i,.5,.9))
		check(paper.save_png(path)==OK,"on-device print")
		photos.append({"file":path,"thumb":"","place":"Visit %d" % i,"grade":"Natural"})
	var book = await open_book()
	var page: Control = book.current
	var chosen: Dictionary = photos[-1]
	page.grid.get_child(0).pressed.emit()
	await frames()
	check(page.pin.visible and page.pin.text=="Pin at home","offered a pin")
	page.pin.pressed.emit()
	await frames()
	check(chosen.get("pinned",false) and page.pin.text=="Unpin","save slot keeps the selection")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(host.SAVE))
	check(saved.journal.postcards[-1].pinned,"pin persisted on disk")
	check(cottage.memory_cards()[0].id==chosen.file,"personal selection ahead of automatic pictures")
	check(page.grid.get_child(0).get_node("Pin").visible,"pin shown on print")
	for i in range(1,8):
		page._show_print(i)
		page.pin.pressed.emit()
	var display: Array = cottage.memory_cards()
	check(cottage.pin_count()==8 and display.size()==8 and display.all(func(card):return card.get("pinned",false)),"eight pins fill the board")
	page._show_print(8)
	check(page.pin.disabled and not cottage.pin_postcard(photos[-9],true),"extra choice never silently unpins a picture")
	page._show_print(0)
	page.pin.pressed.emit()
	await frames()
	check(not page.grid.get_child(0).get_node("Pin").visible and cottage.pin_count()==7,"unpin")
	check(not cottage.memory_cards().any(func(card):return card.id==chosen.file),"removed photo stays off the board")
	check(FileAccess.file_exists(chosen.file) and photos.has(chosen),"unpin keeps the album and file")
	page._show_print(8)
	check(not page.pin.disabled,"another photo now fits")
	book.close_book(false)
	host.menus.close_pause()
	await frames()
