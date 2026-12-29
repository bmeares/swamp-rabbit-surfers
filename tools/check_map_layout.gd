extends SceneTree
## The actual map at phone and desktop sizes. Use the same temporary save as the other map checks.
## tools/run_check.sh --fps --timeout=1100 check_map_layout -- --touch --no-opening --safe-updates
## Omit --touch for desktop.
const SCROLL = preload("res://ui/touch_scroll.gd")
var host: Node
var map: Control
var touch := false
var dp := 1.0
var tag := ""
var failures := 0
var checks := 0
var trips := []

class Guide extends Node:
	func active_mission_summary():
		return {"title": "A ride along the Swamp Rabbit Trail", "giver": "Mary", "objective": "Meet Mary by the river to help with the next delivery.", "step_text": "Chapter 1 · Step 2 of 4", "progress": 0.25}
	func home_marker():
		return {"pos": Vector2(-901, -403), "travel": Vector2(-901, -400), "label": "Home"}

func _initialize(): run.call_deferred()

func frames(n := 5):
	for i in n: await process_frame

func check(ok: bool, label: String):
	checks += 1
	if ok: return
	print("MAP LAYOUT FAIL ", tag, " ", label)
	failures += 1

func data(file: String):
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/"+file+".json"))

func target(c: Control):
	var bounds := c.get_global_rect()
	var pixels: Rect2 = root.get_final_transform() * bounds
	var unit := pixels.size * (416.0 / minf(root.size.x, root.size.y))
	check(c.is_visible_in_tree() and root.get_visible_rect().grow(1).encloses(bounds), str(c.name)+" is in view")
	if touch:
		check(minf(unit.x, unit.y) >= 43.9, "%s is %.1f x %.1f dp" % [c.name, unit.x, unit.y])

func finger(p: Vector2, down: bool, index := 0):
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = root.get_final_transform() * p
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func drag(p: Vector2, index := 0):
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = root.get_final_transform() * p
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(c: Control):
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		if touch: finger(at, down)
		else:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.position = root.get_final_transform() * at
			e.pressed = down
			Input.parse_input_event(e)
		await frames(2)
	await frames(3)

func key(code: Key, letter := 0):
	for down in [true, false]:
		var e := InputEventKey.new()
		e.pressed = down
		e.keycode = code
		e.physical_keycode = code
		e.unicode = letter
		Input.parse_input_event(e)
		await frames(2)

func pad(code: JoyButton):
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = code
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)

func devices():
	if touch: await tap(map.panel_toggle)
	await tap(map.search)
	await key(KEY_M, 109)
	check(map.visible and map.search.text == "m", "M types in a place name")
	if not map.visible: map.show(); await frames()
	if touch:
		await key(KEY_ESCAPE)
		check(map.visible and not map.panel.visible, "Esc leaves the finder first")
		if not map.visible: map.show(); await frames()
	map.search.clear()
	map.search.text_changed.emit("")
	await pad(JOY_BUTTON_Y)
	check(map.search_pad.is_visible_in_tree() and root.get_visible_rect().encloses(map.search_pad.get_global_rect()), "gamepad brings up the keyboard")
	await key(KEY_M, 109)
	check(map.visible and map.search.text == "m", "physical keyboard also works in gamepad search")
	await pad(JOY_BUTTON_B)
	check(map.visible and not map.search_pad.visible, "B closes gamepad search")
	map.zoom = map.ZOOM_MAX
	map.expand({"members": [{"text": "Unity Park", "xz": Vector2(-470, -120)}, {"text": "Falls Park", "xz": Vector2(-160, 45)}]})
	await frames()
	check(map.search_pad.is_visible_in_tree() and map.pad_results.has_focus() and map.pad_results.item_count == 2, "a group at maximum zoom gives controller focus to the places")
	if map.search_pad.visible: await pad(JOY_BUTTON_B)
	check(map.shown.size() == map.pins.size(), "gamepad leaves the group and restores the directory")
	await pad(JOY_BUTTON_B)
	check(not map.visible, "B from browse closes the map")
	root.get_node("ControllerUI").pad_active = false
	map.search.clear()
	map.search.text_changed.emit("")
	map.open_at(Vector2(-181, -86), 9.)
	await frames()

func desktop_mission():
	var rider := host.players.get_node("1") as Node3D
	var original := rider.position
	rider.position = Vector3(-430, 0, -480)
	map._set_pending(map.center(), "Greenville County Museum of Art · Heritage Green")
	map._view()
	await frames()
	var point: Vector2 = map.to_map(map._rider_xz())
	var card: Rect2 = map.overlay.card.get_rect()
	check(not card.intersects(Rect2(point - Vector2(45, 18), Vector2(90, 58))), "mission leaves room for a nearby rider")
	check(not card.intersects(map.pin_card.get_rect()) and not card.intersects(map.panel.get_rect()), "mission clears the pin and finder")
	rider.position = original
	map._set_pending(Vector2.INF, "")
	map._view()
	await frames()

func landmarks():
	# These two real event markers converge downtown at county scale.
	var events := root.get_node("Events")
	var previous: Array = events.active
	events.active = ["holiday_lights", "ice_on_main"]
	var before: Vector2 = map.focus
	var z: float = map.zoom
	map.zoom = 1.0
	map.focus = Vector2.INF
	map._view()
	await frames()
	var tops: Array = map.placed.filter(func(e): return e.item.kind == "top" and e.members.size() == 1)
	check(tops.size() >= 5, "wide map keeps the major landmarks near the rider")
	var home: Dictionary = map.overlay.home_marker()
	var home_px: Vector2 = map.overlay._marker_px(home)
	var rider: Vector2 = map.to_map(map._rider_xz())
	check(home_px.distance_to(rider) > 30, "Home leaves the rider visible at county scale")
	var picked: Dictionary = map.overlay.marker_at(home_px)
	check(picked.get("xz", Vector2.INF) == home.travel, "the Home icon still points to the travel location")
	var notes = map.get("_event_labels")
	var fit: bool = notes != null and notes.size() == 2
	if fit:
		fit = notes[0].r.has_area() and notes[1].r.has_area() and not notes[0].r.intersects(notes[1].r)
		for note in notes:
			if map.placed.any(func(e): return note.r.intersects(e.r)): fit = false
	check(fit, "event names separate from each other and place names")
	await check_labels()
	events.active = previous
	if touch and not tops.is_empty():
		var place: Dictionary = tops.front()
		var at: Vector2 = map.labels.get_global_transform() * place.r.get_center()
		finger(at, true)
		finger(at, false)
		await frames()
		check(map.pending.is_equal_approx(place.item.xz), "a label chooses the real landmark coordinates")
		map._set_pending(Vector2.INF, "")
	map.focus = before
	map.zoom = z
	map._view()
	await frames()

func gestures():
	var z: float = map.zoom
	await tap(map.zoom_box.get_node("ZoomIn"))
	check(map.zoom >= 1.5 * z, "zoom in")
	await tap(map.zoom_box.get_node("ZoomOut"))
	check(absf(map.zoom - z) < .01, "zoom out")
	if not touch: return
	var mid := root.get_visible_rect().get_center()
	var anchor: Vector2 = map.center()
	var offset := Vector2.RIGHT * dp * 60
	finger(mid, true)
	drag(mid + offset)
	finger(mid + offset, false)
	await frames()
	var moved: Vector2 = map.get_global_transform() * map.to_map(anchor) - mid
	check(moved.distance_to(offset) < 2 * dp and not map.pending.is_finite(), "a one finger drag pans without picking a place")
	var before: Vector2 = map.center()
	finger(mid - offset, true)
	finger(mid + offset, true, 1)
	for step in range(6):
		drag(mid - offset * (1 + step * .1))
		drag(mid + offset * (1 + step * .1), 1)
	finger(mid + offset * 1.5, false, 1)
	finger(mid - offset * 1.5, false)
	await frames()
	check(absf(map.zoom / z - 1.5) < .03 and not map.pending.is_finite(), "pinch zoom does not tap")
	var drift: Vector2 = map.get_global_transform() * map.to_map(before) - mid
	check(drift.length() <= 3 * dp, "pinch is anchored")

func sheet():
	if touch: await tap(map.panel_toggle)
	check(map.panel.is_visible_in_tree() and root.get_visible_rect().encloses(map.panel.get_global_rect()), "Find a place opens a sheet inside the screen")
	if not map.panel.visible: return
	target(map.search)
	var results: Control = map.list
	check(results.is_visible_in_tree() and results.get_global_rect().size.y / dp >= 96, "room for two whole results")
	var back := map.panel.find_child("Close", true, false) as Button
	target(back)
	if touch:
		check(back.text == "Back", "Back from search is distinct from closing the whole map")
		var box := results.get_global_rect()
		var p := Vector2(box.get_center().x, box.position.y + 82 * dp)
		finger(p, true)
		drag(p - Vector2(0, 60) * dp)
		check(results.scroll_vertical >= 56 and results.scroll_vertical <= 64, "results follow a 60 dp drag")
		finger(p - Vector2(0, 60) * dp, false)
		await frames(12)
		check(map.panel.visible and map.pending == Vector2.INF, "a swipe on results does not pick a place")
		var parks := map.panel.find_child("Parks", true, false) as Button
		if parks:
			target(parks)
			await tap(parks)
			target(map.park_filter)
			var total: String = map.park_count.text
			await tap(map.park_filter)
			check(map.park_items.is_visible_in_tree() and map.park_count.text != total, "park filter changes the checklist")
		else: check(false, "park filter in reach")
		if map.panel.visible: await tap(back)
		check(map.visible and not map.panel.visible, "Back returns to the map")
	else:
		var all_places := map.panel.find_child("AllPlaces", true, false) as Button
		check(all_places != null and not all_places.visible, "AllPlaces starts hidden in the full directory")
		var z0: float = map.zoom
		map.zoom = map.ZOOM_MAX
		map.expand({"members": [{"text": "Unity Park", "xz": Vector2(-470, -120)}, {"text": "Falls Park", "xz": Vector2(-160, 45)}]})
		await frames()
		check(all_places != null and all_places.is_visible_in_tree() and map.shown.size() == 2, "expanding a group at maximum zoom reveals AllPlaces on desktop")
		if all_places and all_places.is_visible_in_tree():
			target(all_places)
			await tap(all_places)
			check(not all_places.visible and map.shown.size() == map.pins.size(), "AllPlaces restores the full directory and hides itself")
		map.zoom = z0
		map._view()
		await frames()

func travel():
	if touch: await tap(map.panel_toggle)
	for query in ["One City Plaza", "Piazza Bergamo"]:
		map.search.text = query
		map.search.text_changed.emit(query)
		check(not map.shown.is_empty() and map.shown[0][1] == Vector2(164, -716), query + " finds Tina's plaza")
	var courts := {"Camperdown Plaza":Vector2(76.8,-115.),"Poinsett Plaza":Vector2(118.68,-420.68),
		"Il Porcellino":Vector2(120.81,-424.31),"Il Porcino":Vector2(120.81,-424.31),
		"Poinsett Spring":Vector2(118.1,-414.6)}
	for query in courts:
		map.search.text = query
		map.search.text_changed.emit(query)
		check(not map.shown.is_empty() and map.shown[0][1] == courts[query], query + " finds the pedestrian approach")
	map.search.text = "Swamp Rabbit Cafe"
	map.search.text_changed.emit(map.search.text)
	await frames()
	check(not map.shown.is_empty() and map.shown[0][0] == "Swamp Rabbit Cafe", "search matches a landmark")
	if map.shown.is_empty(): return
	var xz: Vector2 = map.shown[0][1]
	var result_box: Rect2 = map.list.get_global_rect()
	if touch:
		var row := map.list.find_child("Place", true, false) as Label
		if not row: check(false, "first result is readable"); return
		target(row.get_parent())
		check(" mi" in row.get_parent().accessibility_name, "result shows distance from the rider")
		await tap(row.get_parent())
	else:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = root.get_final_transform() * (result_box.position + Vector2(60, 16))
		for down in [true, false]:
			e.pressed = down
			Input.parse_input_event(e.duplicate())
			await frames(2)
	await frames(30)
	check(map.pending.is_equal_approx(xz) and map.pin_card.is_visible_in_tree(), "selecting a result pins the right place")
	check(root.get_visible_rect().encloses(map.pin_card.get_global_rect()), "pin fits")
	check(not map.pin_card.get_global_rect().intersects(map.zoom_box.get_global_rect()), "pin clear of zoom")
	if not touch:
		map._set_pending(xz, "Greenville County Museum of Art · Heritage Green")
		await frames()
		for c in [map.overlay.card, map.legend]:
			check(not c.get_rect().intersects(map.pin_card.get_rect()), "long pin clear of " + c.name)
	await check_labels()
	var action := map.pin_card.find_child("Travel", true, false) as Button
	target(action)
	var details := map.pin_card.find_child("Distance", true, false) as Label
	check(details != null and details.text.contains("mi away"), "pin names its distance")
	var count := trips.size()
	await tap(action)
	check(trips.size() == count + 1 and trips.back() == xz, "Travel once to the selected coordinates")
	host.save.quests = {"q_mary_parade": {"step": 0}}
	await frames()
	check(not action.visible, "existing story restrictions hide Travel")
	host.save.quests = {}
	await frames()
	target(action)
	await tap(map.pin_card.find_child("ClearPin", true, false))
	check(map.visible and map.pending == Vector2.INF and not map.pin_card.visible, "clear pin returns to browse")
	map.search.clear()
	map.search.text_changed.emit("")

func check_labels():
	# Names move as one layer while the map glides, and are placed again when it stops.
	for i in 120:
		await process_frame
		if not map._gesture and map.labels.scale == Vector2.ONE and map.labels.position == Vector2.ZERO: break
	var free := true
	var neighborhoods := {}
	var home_px: Vector2 = map.overlay._marker_px(map.overlay.home_marker())
	var controls := [map.panel, map.panel_toggle, map.guide_btn, map.close_x, map.zoom_box, map.pin_card, map.get_node("Mission"), map.legend, map.overlay.card]
	for e in map.placed:
		var box: Rect2 = map.labels.get_global_transform() * e.r
		if not root.get_visible_rect().encloses(box): free = false
		if e.r.intersects(Rect2(home_px - Vector2(29, 12), Vector2(58, 52))): free = false
		for c in controls:
			if c.is_visible_in_tree() and box.intersects(c.get_global_rect()): free = false
		if e.item.kind == "hood":
			if neighborhoods.has(e.item.text): free = false
			neighborhoods[e.item.text] = true
	check(free, "complete labels, clear of controls, with one name per neighborhood")

func browse():
	var view := root.get_visible_rect()
	check(map.get_global_rect().grow(1).encloses(view), "paper fills the window")
	if touch:
		target(map.close_x)
		target(map.panel_toggle)
		check(map.panel_toggle.text.contains("Find a place"), "search has a readable name")
	else: check(map.panel.visible and map.search.is_visible_in_tree(), "desktop keeps search in view")
	await check_labels()
	for b in map.zoom_box.get_children():
		if b.visible: target(b)
	check(map.placed.size() > 0 and map.label_stats().worst_overlap == 0.0, "separate place labels")
	var smallest := INF
	var pixels_per_dp := minf(root.size.x, root.size.y) / 416.0
	var screen: Transform2D = root.get_final_transform() * map.labels.get_global_transform()
	for e in map.placed:
		var font_size: float = e.item.size * screen.get_scale().y / pixels_per_dp if touch else e.item.size
		smallest = minf(smallest, font_size)
	var zoom_pixels: Rect2 = root.get_final_transform() * map.zoom_box.get_child(0).get_global_rect()
	print("MAP LAYOUT ", tag, " smallest type=", snappedf(smallest, 0.1), " zoom px=", zoom_pixels.size, " dp=", zoom_pixels.size / pixels_per_dp if touch else "desktop")
	check(smallest >= 12.9, "place names at reading size")

func guide():
	var mission: Button = map.get_node("Mission")
	target(mission)
	var controls: Array = [map.panel_toggle, map.close_x, map.guide_btn, map.zoom_box, mission]
	target(map.guide_btn)
	target(map.home_btn)
	if map.aerial_available():
		await tap(map.aerial_btn)
		var credit: Label = map.get_node("AerialCredit")
		check(map.aerial_on and credit.is_visible_in_tree() and root.get_visible_rect().encloses(credit.get_global_rect()), "aerial attribution in view")
		controls.append(credit)
	if map.overlay.card.is_visible_in_tree(): controls.append(map.overlay.card)
	for i in controls.size():
		for j in i:
			check(not controls[i].get_global_rect().intersects(controls[j].get_global_rect()), "%s clear of %s" % [controls[i].name, controls[j].name])
	if map.aerial_on: await tap(map.aerial_btn)
	await tap(mission)
	await frames()
	check(map.overlay.card.is_visible_in_tree() and map.overlay.objective.text.contains("Mary"), "Guide shows the mission objective")
	check(map.panel.get_global_rect().encloses(map.overlay.card.get_global_rect()), "mission fits on the Guide page")
	await tap(map.panel.find_child("Close", true, false))
	check(map.visible and not map.panel.visible, "return from guide")

# Supply the local safe area and keyboard height a phone would report.
func layout_device(usable: Rect2, keyboard := 0.0):
	map._layout_controls(usable, keyboard)
	await frames()

func cutouts(landscape: bool):
	var usable := Rect2(52, 20, 800, 332) if landscape else Rect2(44, 54, 328, 780)
	await layout_device(usable)
	check(map.placed.all(func(e): return usable.encloses(e.r)), "names stay inside the notch and home bar")
	var controls := [map.panel_toggle, map.close_x, map.guide_btn, map.zoom_box, map.get_node("Mission")]
	for i in controls.size():
		var c: Control = controls[i]
		check(usable.encloses(c.get_rect()), c.name + " stays in the safe area")
		for j in i:
			check(not c.get_rect().intersects(controls[j].get_rect()), "%s misses %s in the safe area" % [c.name, controls[j].name])
	map._set_pending(map.center(), "Greenville County Museum of Art · Heritage Green")
	await layout_device(usable)
	check(usable.encloses(map.pin_card.get_rect()) and not map.pin_card.get_rect().intersects(map.zoom_box.get_rect()), "pin stays clear of the controls inside the safe area")
	check(map.pin_label.get_line_count() <= map.pin_label.max_lines_visible, "a long name wraps in full on a narrow phone")
	await tap(map.pin_card.find_child("ClearPin", true, false))
	await tap(map.panel_toggle)
	await layout_device(usable)
	check(usable.encloses(map.panel.get_rect()), "sheet fits the safe area")
	await tap(map.search)
	var keyboard := 238.0 if landscape else 390.0
	await key(KEY_A, 97)
	await layout_device(usable, keyboard)
	var top: float = map.size.y - keyboard
	check(map.search.is_visible_in_tree() and map.search.get_global_rect().end.y / dp < top, "keyboard leaves room for the query")
	check(map.list.is_visible_in_tree() and map.list.get_global_rect().size.y / dp >= 58 and map.list.get_global_rect().end.y / dp <= top, "results stay above the keyboard")
	var clear := map.panel.find_child("ClearSearch", true, false) as Button
	if clear:
		target(clear)
		await tap(clear)
		check(map.search.text.is_empty() and map.shown.size() > 40, "clear shows all places")
	else: check(false, "a full-size clear target")
	await layout_device(usable)
	await key(KEY_ESCAPE)
	check(map.visible and not map.panel.visible, "keyboard dismissal keeps the map open")
	if landscape:
		await tap(map.panel_toggle)
		var paper := Vector2(105, 195)*dp
		finger(paper, true)
		finger(paper, false)
		await frames()
		check(not map.panel.visible and map.pending == Vector2.INF, "tap outside dismisses the finder without dropping a pin")
	map.search.clear()
	map.search.text_changed.emit("")
	map.hide()
	map.open_at(Vector2(-181, -86), 9.)
	await frames()

func directory():
	await tap(map.home_btn)
	await frames(25)
	check(map.pending == Vector2(-901, -400) and map.pending_name == "Home", "Home pins the travel point")
	await tap(map.pin_card.find_child("ClearPin", true, false))
	await tap(map.panel_toggle)
	var parks := map.panel.find_child("Parks", true, false) as Button
	await tap(parks)
	var prev := map.panel.find_child("Previous", true, false) as Button
	var next := map.panel.find_child("Next", true, false) as Button
	target(prev)
	target(next)
	var first: String = map.park_filter.text
	for i in map.PARK_CLASSES.size():
		check(map.panel.get_global_rect().encloses(map.park_filter.get_global_rect()), "park class fits")
		check(map.park_items.is_visible_in_tree() and not map._park_shown.is_empty(), "matching parks visible")
		await tap(next)
	check(first == map.park_filter.text, "cycling through park types returns to the first")
	await tap(prev)
	var park: Array = map._park_shown[0]
	await tap(map.park_items.find_child("Place", true, false).get_parent())
	await frames(26)
	check(map.pending == park[1] and map.pending_name == park[0], "park row pins the filtered park")
	await tap(map.pin_card.find_child("ClearPin", true, false))
	await tap(map.panel_toggle)
	map.search.text = "99999 N Main St"
	map.search.text_changed.emit(map.search.text)
	await frames()
	check(map.panel.find_child("NoMatches", true, false).is_visible_in_tree() and not map.list.is_visible_in_tree(), "a missing address gives feedback")
	await tap(map.panel.find_child("ClearSearch", true, false))
	map.list.scroll_vertical = 620
	await frames()
	var recycled: Array = map.shown[10]
	var row: Label = map.list.find_child("Place", true, false)
	check(row.get_parent().accessibility_name.begins_with(recycled[0].trim_suffix(" (park)").trim_suffix(" (neighborhood)")), "scroll repaints the first visible result")
	await tap(row.get_parent())
	await frames(26)
	check(map.pending == recycled[1], "scrolling and tapping chooses the new place")
	map.hide()
	map.open_at(Vector2(-181, -86), 9.)
	await frames()
	var groups: Array = map.placed.filter(func(e): return e.members.size() > 1)
	check(not groups.is_empty(), "downtown has a group of places")
	if groups.is_empty(): return
	var group: Dictionary = groups.front()
	var at: Vector2 = map.labels.get_global_transform() * group.r.get_center()
	finger(at, true)
	finger(at, false)
	await frames(26)
	check(map.zoom > 9 and not map.pending.is_finite(), "touching a number zooms in")
	map.zoom = map.ZOOM_MAX
	map._view()
	map.expand(group)
	await frames()
	check(map.panel.visible and map.shown.size() == group.members.size(), "the closest zoom lists the group")
	await tap(map.panel.find_child("Close", true, false))
	await tap(map.panel_toggle)
	check(map.shown.size() == map.pins.size(), "opening Find a place again shows the whole directory")
	map.hide()
	map.open_at(Vector2(-181, -86), 9.)
	await frames()

func run():
	touch = "--touch" in OS.get_cmdline_user_args()
	if touch: Input.emulate_mouse_from_touch = true
	root.mode = Window.MODE_WINDOWED
	host = load("res://../tools/travel_control_fixture.gd").Main.new()
	host.name = "Main"
	root.add_child(host)
	host.add_child(host.players)
	host.menus = load("res://../tools/travel_control_fixture.gd").Menu.new()
	host.add_child(host.menus)
	var provider := Guide.new()
	provider.add_to_group("story_state")
	provider.add_to_group("home")
	host.add_child(provider)
	var rider = load("res://../tools/passenger_camera_fixture.gd").Rider.new()
	rider.name = "1"
	rider.position = Vector3(-181, 0, -86)
	host.players.add_child(rider)
	map = load("res://ui/map_screen.gd").new()
	host.map = map
	map.visible = false
	var h = data("heightmap_4m")
	var landmarks := {}
	for l in data("landmarks"): landmarks[l.id] = l
	map.setup(data("world"), Rect2(h.top_left_x_m, h.top_left_z_m, h.cols*h.px_m, h.rows*h.px_m), landmarks, [], data("places"))
	map.travel.connect(func(point): trips.append(point))
	host.add_child(map)
	await frames()
	root.get_node("ControllerUI").pad_active = false
	map.open_at(Vector2(-181, -86), 9.)
	var sizes := [Vector2i(390, 844), Vector2i(844, 390), Vector2i(320, 640), Vector2i(1366, 1024)] if touch else [Vector2i(1280, 800), Vector2i(1024, 600)]
	for dims: Vector2i in sizes:
		root.size = dims
		load("res://ui/ui_size.gd").apply(root, "Standard" if touch else "Large")
		await frames(8)
		dp = SCROLL.dp(root) if touch else 1.
		tag = str(dims)
		await browse()
		if not touch: await desktop_mission()
		await landmarks()
		if touch and dims.x in [390, 844]:
			await guide()
			await cutouts(dims.x > dims.y)
		await gestures()
		await sheet()
		await travel()
		if touch and dims.x == 390: await directory()
		if dims.x in [844, 1280]: await devices()
		map.hide()
		map.open_at(Vector2(-181, -86), 9.)
	map.hide()
	map.layer.free()
	host.free()
	await frames()
	print("MAP LAYOUT ", checks, " checks ", failures, " failures")
	quit(1 if failures else 0)
