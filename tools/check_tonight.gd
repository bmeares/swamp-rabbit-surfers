extends SceneTree
## GODOT=/path/to/4.8-stable tools/run_check.sh --timeout=300 check_tonight
## Real pause screen, route guide, event calendar and postcard journal. Private profile only.
const PICKS = preload("res://events/tonight.gd")
const CALENDAR = preload("res://events/christmas/calendar.gd")
const FILE = preload("res://save_file.gd")
var host: Node
var ex: Node
var ev: Node
var seasonal: Node
var wx: Node
var pad: Node
var errors := 0
var checks := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, what: String):
	checks += 1
	if not ok:
		errors += 1
		print("TONIGHT FAIL ", what)

func frames(n := 5):
	for i in n: await process_frame

func tap(button: int):
	for held in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 0
		event.button_index = button
		event.pressed = held
		Input.parse_input_event(event)
		await frames(2)

func picks() -> Array:
	var rows := PICKS.suggestions(ex, PICKS.progress(ev, ex.st()))
	var ids := []
	for row in rows:
		check(row.position.is_finite() and row.id not in ids, "unique destination " + row.id)
		ids.append(row.id)
	check(ids.size() == 3, "exactly three suggestions " + str(ids))
	return ids

func open_card() -> Control:
	if not host.menus.pause_ui:
		host.menus.open_pause()
		await frames()
	var entry: Button = host.menus.pause_ui.find_child("TonightButton", true, false)
	entry.grab_focus()
	await tap(JOY_BUTTON_A)
	await frames()
	var card: Control = ex.page
	check(is_instance_valid(card) and pad.screen() == card and paused, "controller owns the card")
	pad.focus_screen(card)
	var first := root.gui_get_focus_owner()
	check(first and card.is_ancestor_of(first) and first.name != "Close", "focus starts on a suggestion")
	var second: Button = first.get_node(first.focus_neighbor_bottom)
	check(second != first and card.is_ancestor_of(second), "D-pad down stays on card")
	return card

func shared_activities():
	seasonal.force_date(2026,12,26,20.)
	var member: Dictionary = host.local_coop().join(1, 0)
	check(is_instance_valid(member.get("rider")), "a guest can join the outing")
	if member.is_empty(): return
	var guest: Node3D = member.rider
	var act: Dictionary = seasonal.act_def("holidays_on_main","ornaments")
	var spots: Array = seasonal._spots_for("holidays_on_main", act)
	for i in range(1, spots.size()):
		guest.global_position = spots[i]
		seasonal._stream_picks()
		guest.global_position = spots[i] # the pickup can settle as pavement streams in
		seasonal._activities("holidays_on_main", host.me(), .05, true)
	check("ornaments" in PICKS.progress(ev, ex.st()), "guest finishes the host’s ornament hunt")
	var bridge: Vector2 = ev.xz_of("liberty_bridge")
	guest.global_position = ev.ground(bridge, "liberty_bridge")
	paused = true
	ev._rider(11.0)
	check("holiday_lights" not in PICKS.progress(ev, ex.st()), "pausing does not credit a visit")
	paused = false
	ev._rider(10.1)
	check("holiday_lights" in PICKS.progress(ev, ex.st()), "guest visits the lit bridge")
	var rink: Node3D = ev._rink("ice_on_main")
	var center: Vector2 = rink.get_meta("rink").get_center()
	guest.mode = "skates"
	for i in 34:
		var at := center + Vector2.from_angle(i * TAU / 32.) * 5.5
		guest.global_position = Vector3(at.x, rink.global_position.y, at.y)
		ev._rider(.1)
		if i == 16: check("ice_on_main" not in PICKS.progress(ev, ex.st()), "a half-lap is not enough")
	check("ice_on_main" in PICKS.progress(ev, ex.st()), "guest skates a full lap")
	host.coop.leave(2)

func run():
	if FileAccess.file_exists("user://slots.json"):
		quit(2)
		return
	load("res://world/env.gd").save_quality("Basic")
	root.size = Vector2i(1280, 800)
	CALENDAR.pretend = "2026-07-04"
	host = load("res://main.tscn").instantiate()
	host.SAVE = "user://tonight-check.json"
	root.add_child(host)
	current_scene = host
	await frames()
	host.save.free_play = true
	host.save.new_slot = true
	host.save.calendar_year = 2026
	host.save.calendar_month = 12
	host.save.calendar_day = 26
	host.save.time = {"hour":12., "season":"winter", "day":0}
	await host.begin(false)
	await frames(12)
	ex = root.get_node("Interact").explore
	ev = root.get_node("Events")
	wx = root.get_node("Weather")
	pad = root.get_node("ControllerUI")
	seasonal = get_first_node_in_group("seasonal_events")
	var guide: Node = host.lifestyle.guide
	host.env.frozen = true
	wx.force("clear")
	seasonal.force_date(2026,12,26,12.)
	var noon := picks()
	check("tonight/ornaments" in noon and "tonight/ice_on_main" in noon, "midday ornament hunt and rink")
	check("tonight/santa" not in noon and "tonight/holiday_lights" not in noon, "no daytime sleigh or lights")
	var card := await open_card()
	check(card.find_child("ChristmasOuting", true, false) != null, "Christmas checklist is visible")
	for dims in [Vector2i(1280,800), Vector2i(844,434), Vector2i(460,884)]:
		root.size = dims
		await frames()
		var vp := root.get_visible_rect().grow(2.)
		var panel: Control = card.get_child(0)
		check(vp.encloses(panel.get_global_rect()), "card fits " + str(dims))
		for b in card.find_children("*", "Button", true, false):
			var label: Label = b.find_child("Blurb", true, false)
			if label: check(b.get_global_rect().grow(1.).encloses(label.get_global_rect()), "clue fits " + b.name)
	root.size = Vector2i(1280,800)
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner().name == "ornaments", "real D-pad input moves to second activity")
	await tap(JOY_BUTTON_B)
	await frames()
	check(paused and root.gui_get_focus_owner().name == "TonightButton" and guide.outing.is_empty(), "Back restores focus with no route")
	card = await open_card()
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	await frames()
	check(not paused and guide.outing.get("id") == "tonight/ornaments" and guide.visiting(), "one press gives live guidance")
	var first: Vector3 = guide.outing.position
	var a: Dictionary = seasonal.act_def("holidays_on_main", "ornaments")
	seasonal._pick("holidays_on_main", a, 0)
	PICKS.follow(seasonal, host.me())
	check(guide.outing.step == 1 and guide.outing.position != first, "advances to another ornament")
	var reload: Dictionary = FILE.read(host.SAVE)
	check(reload.seasonal.found[PICKS.ORNAMENTS].size() == 1, "partial hunt on disk")
	card = await open_card()
	card.find_child("Stop", true, false).pressed.emit()
	await frames()
	check(guide.outing.is_empty() and paused, "stop directions leaves progress alone")
	host.menus.close_pause()
	await frames()
	seasonal.force_date(2026,12,26,20.)
	var night := picks()
	check("tonight/santa" in night and "tonight/holiday_lights" in night, "December night includes float and lights")
	seasonal.force_date(2026,12,26,22.5)
	var late := picks()
	check("tonight/santa" not in late and "tonight/ice_on_main" not in late, "float and rink close")
	seasonal.force_date(2027,12,4,19.)
	var parade := picks()
	check("tonight/christmas_parade" in parade and "tonight/santa" not in parade, "parade day reserves Main Street")
	seasonal.force_date(2027,1,1,15.)
	check("tonight/ornaments" in picks(), "January 1 is still part of the ornament hunt")
	seasonal.force_date(2027,1,2,15.)
	check("tonight/ornaments" not in picks(), "January 2 is outside the hunt")
	seasonal.force_date(2027,6,5,19.)
	var jazz := PICKS.suggestions(ex, []).filter(func(row): return row.id == "tonight/jazz_fest")
	var stage: Vector2 = ev.xz_of("peace_center", ev.defs.jazz_fest.attend.offset)
	check(jazz.size() == 1 and Vector2(jazz[0].position.x, jazz[0].position.z).distance_to(stage) < 1., "Jazz Fest directions reach the stage")
	seasonal.force_date(2027,6,9,8.)
	var morning := picks()
	check("tonight/cafe_patio" in morning and "tonight/ice_on_main" not in morning, "summer breakfast ride")
	wx.force("rain")
	check("tonight/coffee" in picks(), "rain suggests a warm drink")
	wx.force("clear")
	seasonal.force_date(2027,6,9,20.)
	check("tonight/santa" not in picks(), "June in both calendars")
	CALENDAR.pretend = "2027-12-22"
	check("tonight/santa" in picks(), "Free Play honors real December")
	CALENDAR.pretend = "2027-06-09"
	host.save.free_play = false
	card = await open_card()
	check(card.find_child("ChristmasOuting", true, false) == null, "the holiday checklist stays off the summer card")
	await tap(JOY_BUTTON_A)
	await frames()
	check(host.map.visible and host.map.pending.is_finite() and guide.outing.is_empty(), "story maps a stop without replacing the mission")
	host.map.hide()
	host.save.free_play = true
	await frames()

	shared_activities()
	reload = FILE.read(host.SAVE)
	var ice: String = ev._key("ice_on_main", ev.defs.ice_on_main.attend.name)
	reload.found.erase(ice)
	reload.found.append(ice.rsplit(":", true, 1)[0] + ":2025")
	check(PICKS.progress(ev, reload).size() == 3, "different years count in one slot")
	PICKS.award(seasonal)
	check(PICKS.FRAME.id not in ex.journal().frames, "missing stop keeps the frame locked")
	ev.christmas.keep_garland()
	seasonal._tick = 0.0
	await frames()
	check(PICKS.FRAME.id in ex.journal().frames, "the normal seasonal tick delivers the reward")
	PICKS.award(seasonal)
	reload = FILE.read(host.SAVE)
	check(reload.journal.frames.count(PICKS.FRAME.id) == 1, "frame saved exactly once")
	check(PICKS.progress(ev, {}).is_empty(), "an empty slot inherits nothing")
	check(ex.photo.frames().has(PICKS.FRAME) and ex.spots.frame(PICKS.FRAME.id) == PICKS.FRAME, "frame available off-season")
	check(ex.photo.enter() and ex.photo.frame().id == PICKS.FRAME.id, "camera offers the reward")
	var printed: Dictionary = await ex.photo.save_postcard()
	check(printed.get("frame") == PICKS.FRAME.id, "postcard uses the new frame")
	ex.photo.exit(true)
	await frames()
	host.to_title()
	await frames()
	host.queue_free()
	await frames()
	print("TONIGHT checks=", checks, " failures=", errors)
	quit(1 if errors else 0)
