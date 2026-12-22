extends SceneTree
## Run with an empty user directory. These cases intentionally create slots.
var errors := 0
var checked := 0
var ui: Node
var panel: Control
var host: Node

func _initialize():
	run.call_deferred()

func check(ok: bool, subject: String):
	checked += 1
	if not ok:
		errors += 1
		printerr("SETTINGS FAIL ",subject)

func wait_layout():
	for i in 6: await process_frame

func press(button: int):
	for down in [true,false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.device = 0
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame
	await wait_layout()

func check_size(sz: Vector2i, scale_factor: float):
	root.size = sz
	root.content_scale_factor = scale_factor
	await wait_layout()
	var bounds := root.get_visible_rect().grow(1)
	for section in ["World","Display","Sound","Comfort","Controls"]:
		var picked: Control = panel.find_child(section+"Tab",true,false)
		picked.pressed.emit()
		await wait_layout()
		var page: Control = panel.find_child(section+"Page",true,false)
		var sheet: Control = panel.get_node("Sheet")
		var scroll: ScrollContainer = panel.find_child("SettingsScroll",true,false)
		var tag := "%s %s %s " % [sz,scale_factor,section]
		check(page.is_visible_in_tree() and picked.has_focus(),tag+"selected and visible")
		check(bounds.encloses(sheet.get_global_rect()),tag+"frame on screen")
		check(not sheet.find_child("Sections",true,false).get_global_rect().intersects(page.get_global_rect()),tag+"no overlap with tabs")
		check(page.size.x <= scroll.size.x+1,tag+"no clipped content")
		check(scroll.scroll_vertical==0,tag+"starts at the top")
		if section=="World" or section=="Sound":
			check(page.size.y <= scroll.size.y+1,tag+"all choices fit together")
		for l in page.find_children("*","Label",true,false):
			check("-922337" not in l.text,tag+"valid refresh rate")

func run():
	var Seasons = load("res://ui/season_picker.gd")
	var DisplayPrefs = load("res://ui/display_prefs.gd")
	for f in ["slots.json","slot_1.json","slot_2.json","slot_3.json","slot_4.json","slot_5.json","slot_6.json","settings.json"]:
		if FileAccess.file_exists("user://"+f):
			printerr("Requires an empty XDG_DATA_HOME")
			quit(2)
			return
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene=host
	await wait_layout()
	ui = root.get_node("ControllerUI")
	var title: Control = host.menus.title_ui
	panel = title.get_node("SettingsPanel")
	var entry: Button = title.get_node("Menu/Settings")
	var original: Dictionary = host.save.duplicate(true)
	entry.grab_focus()
	await press(JOY_BUTTON_A)
	check(ui.screen()==panel and not entry.is_visible_in_tree() and not title.get_node("Version").visible,"title gives settings its own page")
	check(Seasons.starting_season()==Seasons._season_today(),"default is the season outside")
	var strip: HBoxContainer = panel.find_child("SeasonPicker",true,false)
	var i := 1
	for season in Seasons.MONTH:
		var b: Button = strip.get_node(season.capitalize())
		b.grab_focus()
		await press(JOY_BUTTON_A)
		check(b.button_pressed and b.button_group.get_pressed_button()==b,"activation "+season)
		check(Seasons.starting_season()==season and host.save==original,"only new rides affected by "+season)
		check(host.create_slot(i,"free"),"create new ride "+season)
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://slot_%d.json"%i))
		var first: Dictionary = Seasons.first_day(season)
		check(data.time.season==season and [int(data.calendar_year),int(data.calendar_month),int(data.time.day)]==[first.year,first.month,first.day],"slot stores the matching season and date "+season)
		check(season!=Seasons._season_today() or int(data.time.day)==Time.get_date_dict_from_system().day-1,"the season outside begins today, not on the first "+season)
		check(root.get_node("Events").season_for(data.calendar_month)==season,"calendar agrees on day one "+season)
		i+=1
	check(host.create_slot(5,"story"),"create story")
	var story: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("user://slot_5.json"))
	check(not story.has("time") or int(story.get("calendar_month",10))==10,"story keeps its own starting date, October 1 (%s)" % [[story.get("calendar_month"),story.get("time")]])
	check(not host.create_slot(1,"free"),"cannot overwrite another save")
	DisplayPrefs.write(Seasons.PREF,"unknown")
	check(Seasons.starting_season()==Seasons._season_today(),"invalid settings do not break new games")
	for sz in [Vector2i(1280,800),Vector2i(960,540),Vector2i(844,390),Vector2i(480,800)]:
		await check_size(sz,1.32)
	await press(JOY_BUTTON_B)
	check(not panel.visible and entry.has_focus() and title.get_node("Version").visible,"B restores the home screen and focus")
	entry.pressed.emit()
	await wait_layout()
	panel.find_child("Close",true,false).pressed.emit()
	await wait_layout()
	check(not panel.visible and entry.has_focus(),"Back also returns to Settings")
	# Let the title finish compiling its scripts before tearing down the loader.
	await host._boot_wait()
	print("SETTINGS ",checked," assertions, ",errors," failures")
	quit(int(errors>0))
