extends RefCounted
# Real cottage lifecycle, decorating card, shop routing and stored purchases; restores fixture save afterward.
func run(s):
	var main = s.host
	var p = main.me()
	var life = main.lifestyle
	var home = main.get_node_or_null("Home")
	if not s.check(home != null, "Home is available in the running world"): return
	var account: Dictionary = main.save.duplicate(true)
	var account_json := JSON.stringify(account)
	var old_econ: Dictionary = main.econ.duplicate(true)
	var old_transform: Transform3D = p.global_transform
	var old_allowed: Array = p.allowed.duplicate()
	var old_mode: String = p.mode
	var old_window: Vector2i = s.root.size
	var prompts = load("res://ui/input_prompts.gd")
	var old_device: String = prompts.last_device
	s.clear_ui()
	if home.inside: home.leave_home(true)
	main.save = account.duplicate(true)
	main.save.free_play = false
	main.save.bucks = 10000
	main.save.quests = {}
	main.save.erase("home")
	if "q_mike_pizza" not in main.save.get_or_add("done", []): main.save.done.append("q_mike_pizza")
	if "q_mike_pizza" not in main.save.get_or_add("story_completed", []): main.save.story_completed.append("q_mike_pizza")
	main.econ[1] = main.save
	var keyed: bool = await s.until(func(): return home.has_key(), 8.0)
	s.check(keyed and home.state().get("key_from") == "mike", "completed pizza mission grants the actual cottage key")
	if not keyed: home.grant_key("mike")
	var events = s.root.get_node("Events")
	var crowd = s.root.get_node("Crowd")
	var previous := {}
	for node in [main.get_node("World"), main.content, main.community, main.get_node_or_null("ExploreSecrets"), main.airport, main.zoo, main.wildlife, crowd, events.root3d]:
		if node: previous[node] = [node.visible, node.process_mode]
	var event_mode: int = events.process_mode
	var crowd_enabled: bool = crowd.enabled
	# Start these optional visuals visible to prove they are hidden rather than coincidentally absent.
	crowd.visible = true
	events.root3d.visible = true
	var exterior = home.exterior
	var exterior_before: bool = exterior.visible if is_instance_valid(exterior) else false
	await home.enter_home(true)
	await s.frames(8)
	s.check(home.inside and life.inside and p.indoors and life.current.id == home.HOME_ID, "enter_home activates the actual cottage and indoor rider state")
	s.check(not crowd.visible and not crowd.enabled and crowd.process_mode == Node.PROCESS_MODE_DISABLED, "all outdoor crowd visuals and processing stop indoors")
	s.check(not events.root3d.visible and events.process_mode == Node.PROCESS_MODE_DISABLED, "EventProps and Events stop indoors")
	var other_hidden := true
	for node in previous:
		if node == main.get_node("World"):
			other_hidden = other_hidden and node.visible and node.process_mode == Node.PROCESS_MODE_DISABLED
		elif node != events.root3d: other_hidden = other_hidden and not node.visible and node.process_mode == Node.PROCESS_MODE_DISABLED
	s.check(other_hidden and home.room.live_windows and home.outside_view.viewport.world_3d == main.get_viewport().find_world_3d(), "cottage windows show the actual static city while outdoor simulation stays stopped")
	s.check(not is_instance_valid(exterior) or not exterior.visible, "cottage exterior is hidden indoors")
	# She comes in under the open front wall and sees herself in the room; D-pad left changes to her own eyes.
	s.check(is_instance_valid(home.view) and not home.view.eyes and home.view.cam.current and p.house_view == home.view, "the room opens from above with its rider in it")
	home.view.toggle()
	p._follow_cam(1.0 / 60)  # the rider has no camera node here; cam_xf is where hers would be
	var eye: Vector3 = p.cam_xf.origin
	var head: Vector3 = p.rider_skel.global_transform * p.rider_skel.get_bone_global_pose(p.rider_skel.find_bone("head")).origin
	s.check(home.view.eyes and eye.distance_to(head) < 0.3 and eye.y > head.y and p.visual.visible,
		"her own eyes: the camera sits at the rider's eyes with the body visible (head delta %.3f)" % eye.distance_to(head))
	home.view.toggle()
	await s.frames(3)
	prompts.last_device = "pad"
	home.begin_placement()
	await s.frames(10)
	var placement = home.placing
	s.check(is_instance_valid(placement) and life.panel == placement and placement.is_capturing_shoulder_input(), "actual decorating mode owns its panel and shoulder actions")
	if is_instance_valid(placement):
		await s.until(func(): return home._glide >= 1.0, 3.0)  # the picture glides up to the overview first
		var initial: Transform3D = home.place_cam.transform
		home.zoom_view(-0.25)
		home.pan_view(Vector2(80, 20))
		home.orbit_view(Vector2(90, 15))
		s.check(not home.place_cam.transform.is_equal_approx(initial) and home.view_controls.distance < home.view_controls.base_distance, "decorating camera can zoom, pan and orbit")
		home.reset_view()
		# the glide sets the pose in the room, reset() in the world: far from the origin the two round a hair differently
		s.check(home.place_cam.position.distance_to(initial.origin) < 0.005 and home.place_cam.basis.z.angle_to(initial.basis.z) < 0.002, "Reset view restores the room framing (%.4f m)" % home.place_cam.position.distance_to(initial.origin))
		for resolution in [Vector2i(1280, 800), Vector2i(1152, 720)]:
			s.root.size = resolution
			placement._layout()
			await s.frames(10)
			var screen: Rect2 = s.root.get_visible_rect()
			var rect: Rect2 = placement.get_global_rect()
			s.check(screen.encloses(rect), "actual decorating card fits %dx%d" % [resolution.x, resolution.y])
			var buttons_inside: bool = screen.encloses(placement.side.get_global_rect()) and screen.encloses(placement.foot.get_global_rect())
			for button in placement.bar.get_children():
				if button is Button and not placement.foot.get_global_rect().encloses(button.get_global_rect()): buttons_inside = false
			s.check(buttons_inside, "actual pad decorating drawer and legend stay on screen at %dx%d" % [resolution.x, resolution.y])
			var legend: String = placement.legend_text()  # b48 editor: glyph + label per button
			s.check(legend.contains("A ") and legend.contains("LB RB") and legend.contains("Y ") and legend.contains("B ") and placement.hint.text.contains("D-pad"), "decorating controls clearly label pad actions")
	home.end_placement()
	home.open_catalog("Storage")
	await s.frames(6)
	var catalog = life.panel
	s.check(is_instance_valid(catalog) and catalog.tab == "Storage" and catalog.detail_scroll is ScrollContainer and catalog.detail_scroll.is_ancestor_of(catalog.detail), "actual storage catalog scrolls its detail panel")
	catalog.tab = "Mail"
	catalog.sel = ""
	catalog.refresh()
	await s.frames(6)
	if catalog.detail.visible:
		catalog.desc_l.text += ("\nA longer letter from a Greenville friend, with room to read every line.").repeat(40)
		await s.frames(8)
		var detail_scroll: ScrollContainer = catalog.detail_scroll
		print("CATALOG_INTEGRATION_BOUNDS view=",s.root.get_visible_rect()," panel=",catalog.get_global_rect()," minimum=",catalog.get_combined_minimum_size()," reader=",detail_scroll.size," max=",detail_scroll.get_v_scroll_bar().max_value," page=",detail_scroll.get_v_scroll_bar().page," ui_scale=",s.root.content_scale_factor," letter=",catalog.sel)
		s.check(s.root.get_visible_rect().encloses(catalog.get_global_rect()) and detail_scroll.get_v_scroll_bar().max_value > detail_scroll.get_v_scroll_bar().page, "long cottage mail stays within screen and can be scrolled")
		var page := InputEventKey.new()
		page.physical_keycode = KEY_X
		page.pressed = true
		catalog._input(page)
		await s.frames(3)
		var reader_position: int = detail_scroll.scroll_vertical
		s.check(reader_position > 0 and s.root.get_node("ControllerUI").scroller(catalog) == detail_scroll, "actual mail keyboard paging and controller scrolling target the reader")
	catalog.tab = "Room"
	catalog.refresh()
	await s.frames(4)
	var room_row: Button
	for row in catalog.list.get_children():
		if row is Button and row.has_meta("catalog_row"):
			room_row = row
			break
	if room_row:
		room_row.grab_focus()
		var row_id: String = room_row.get_meta("catalog_row")
		room_row.pressed.emit()
		await s.frames(4)
		var focus: Control = s.root.gui_get_focus_owner()
		s.check(focus != null and focus.get_meta("catalog_row", "") == row_id, "actual room color refresh preserves the selected controller row")
	catalog.sel = ""
	catalog.tab = "Shop"
	catalog.refresh()
	await s.frames(4)
	# Shop now checks out in the catalog. Exercise the same shelf buttons
	# as a player, including the complete set of items and a paid purchase.
	var stock: Array = home.store_items().map(func(row): return str(row.id))
	var listed: Array = []
	var plants := 0
	var next_shelf := catalog.shop_bar.get_child(-1) as Button
	var ready: bool = catalog.shop_bar.visible and next_shelf != null and not catalog.shop_cats.is_empty()
	s.check(ready,"catalog Shop has collection controls")
	if ready:
		for shelf in catalog.shop_cats.size():
			for row in catalog.list.get_children():
				if row is Button and row.has_meta("catalog_row"):
					listed.append(row.get_meta("catalog_row"))
					if catalog.shop_label.text == "Plants": plants += 1
			next_shelf.pressed.emit()
			await s.frames(2)
		stock.sort()
		listed.sort()
		s.check(listed == stock, "catalog shelves list every purchasable decoration once")
		s.check(plants >= 8 and "mushroom_garden" in listed, "shop includes the expanded plants and mushroom garden")
		for shelf in catalog.shop_cats.size():
			if catalog.shop_label.text == "Plants": break
			next_shelf.pressed.emit()
			await s.frames(2)
		for row in catalog.list.get_children():
			if row is Button and row.get_meta("catalog_row","") == "mushroom_garden":
				row.pressed.emit()
				await s.frames(3)
				break
	var selected: bool = catalog.sel == "mushroom_garden" and not catalog.place_b.disabled
	s.check(selected,"selecting the garden enables checkout")
	if selected:
		var price: int = home.items.mushroom_garden.price
		var before_n: int = home.stored_n("mushroom_garden")
		var before_bucks: int = main.save.bucks
		catalog.place_b.pressed.emit()
		await s.frames(5)
		s.check(home.stored_n("mushroom_garden") == before_n + 1 and int(main.save.bucks) == before_bucks - price, "actual shop purchase deducts bucks and delivers to cottage storage")
		life.close_panel()
		home.open_catalog("Storage")
		await s.frames(5)
		catalog = life.panel
		catalog.sel = "mushroom_garden"
		catalog._detail()
		s.check(catalog.price_l.text.contains("1 in storage") and catalog.place_b.visible and not catalog.place_b.disabled, "purchased mushroom appears in storage and can be placed")
		catalog.place_b.pressed.emit()
		await s.frames(5)
		s.check(home.placing != null and home.held.get("id") == "mushroom_garden", "storage Place button starts decorating with purchased item")
	life.close_panel()
	await home.leave_home(true)
	await s.frames(8)
	s.check(not home.inside and not life.inside and not p.indoors, "actual cottage exit clears indoor state")
	var restored := true
	for node in previous:
		var expected_visible: bool = true if node in [crowd, events.root3d] else bool(previous[node][0])
		restored = restored and node.visible == expected_visible and node.process_mode == previous[node][1]
	s.check(restored and events.process_mode == event_mode and crowd.enabled == crowd_enabled, "cottage exit restores all outdoor visibility and process states")
	s.check(not is_instance_valid(exterior) or exterior.visible, "cottage exterior returns on exit")
	for node in previous:
		node.visible = previous[node][0]
		node.process_mode = previous[node][1]
	crowd.enabled = crowd_enabled
	events.process_mode = event_mode
	if is_instance_valid(exterior): exterior.visible = exterior_before
	main.save = account
	main.econ = old_econ
	main.econ[1] = main.save
	home._toasts.clear()
	p.global_transform = old_transform
	p.allowed = old_allowed
	p.mode = old_mode
	p.velocity = Vector3.ZERO
	p.parked = false
	s.root.size = old_window
	prompts.last_device = old_device
	home.commit("")
	var memory_restored: bool = JSON.stringify(main.save) == account_json
	var econ_restored: bool = main.econ[1] == account
	var disk_restored: bool = FileAccess.get_file_as_string(main.SAVE) == account_json
	s.check(memory_restored and econ_restored and disk_restored, "cottage smoke restores original fixture (memory %s, economy %s, disk %s)" % [memory_restored, econ_restored, disk_restored])
