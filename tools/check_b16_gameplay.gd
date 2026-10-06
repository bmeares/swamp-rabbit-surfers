extends SceneTree
var bad := 0
func check(ok: bool, label: String):
	print("B16 ", "PASS " if ok else "FAIL ", label)
	if not ok: bad += 1
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	var original := '{"bucks":777,"free_play":false,"owned":["bike"]}'
	FileAccess.open("user://save.json", FileAccess.WRITE).store_string(original)
	var slots: Array = host.slots()
	check(slots.size() == 6 and slots[0].data.bucks == 777, "legacy save migrates into six slots")
	check(FileAccess.get_file_as_string("user://save.json") == original, "legacy original preserved byte for byte")
	check(host.create_slot(2, "free"), "create independent Free Play slot")
	check(not host.create_slot(1, "free"), "creation cannot overwrite existing Story slot")
	check(host.slots()[0].data.bucks == 777 and host.slots()[1].data.free_play, "slot funds and modes remain isolated")
	host.menus.show_mode_choice(3)
	var modal: Node = host.menus.title_ui.get_node("ModeChoice")
	var story: Control = modal.find_child("Story", true, false)
	var next: Node = story.get_node(story.focus_neighbor_bottom)
	check(modal.is_ancestor_of(next), "Down stays inside New Game modal")
	modal.free()
	host.save.new_slot = true
	host._offline()
	await process_frame
	host.menus.hide_title()
	var p: Node = host.me()
	check(p.position.distance_to(host.content.place("story:mikes_pizza")) < 30, "new Story starts beside the first mission giver")
	p.set_physics_process(false)
	host.content.set_physics_process(false)
	host.content.set_process(false)
	p.stamina = 0
	check(not p.sprint_ready(), "exhaustion disables sprint")
	p.stamina = 0.2
	check(not p.sprint_ready(), "held sprint remains disabled during recovery")
	p.stamina = 0.5
	check(p.sprint_ready(), "half stamina restores sprint")
	host.set_free_play(true)
	check(not host.free_play(), "active Story slot cannot switch mode")
	root.size = Vector2i(1280, 800)
	host.menus.open_pause()
	await process_frame
	await process_frame
	check(host.menus.pause_ui.find_child("GameTab", true, false) != null, "Deck pause uses tabs")
	check(host.menus.pause_ui.find_child("FreePlay", true, false) == null, "pause has no mode switch")
	check(host.menus.pause_ui.find_child("CurrentMission", true, false).text.contains("Mike"), "pause directs player to first story giver")
	var game_page: Control = host.menus.pause_ui.find_child("GamePage", true, false)
	var scroll: Control = host.menus.pause_ui.find_child("TouchScroll", true, false)
	check(game_page.size.y <= scroll.size.y + 1, "Deck Game page fits without scrolling")
	host.menus.confirm_title()
	var dialog: ConfirmationDialog = host.menus.pause_ui.find_children("*", "ConfirmationDialog", true, false)[0]
	check(dialog.visible and host.menus.pause_ui != null, "quit waits for confirmation")
	dialog.hide()
	dialog.canceled.emit()
	host.menus.close_pause()
	var actions: Node = host.lifestyle.actions
	actions.open("Relax")
	check(host.lifestyle.column.get_child_count() >= 5, "Actions category offers activities")
	actions.start(actions.ITEMS[0])
	check(actions.active == "Read a book" and host.lifestyle.panel == null and p.parked, "book is an animation without text panel")
	check(p.rider_anim.has_animation("activity/pose"), "activity has a skeletal animation")
	actions.stop()
	check(not p.parked and p.hold_clip == "", "action cancellation restores movement")
	for item in actions.ITEMS:
		if item[3] in ["ice", "cook", "fish"]: check(actions.reason(item) != "", item[0] + " unavailable away from its setting")
	var hour: float = host.hour
	host.content.hammock_key(p)
	check(is_equal_approx(hour, host.hour), "hammock does not skip time")
	if not host.content.hammock.is_empty(): host.content.stand_up(p)
	host.content.rent(p)
	check(host.content.rental_until == 0 and p.mode == "ebike" and host.save.get("bcycle_rented", false), "BCycle e-bike has no expiry")
	host._apply_play(p)
	check("ebike" in p.allowed, "rental survives vehicle permission refresh")
	host.content.rent(p)
	check(not host.save.bcycle_rented and p.mode == "walk", "return rental restores earned vehicles")
	print("B16 COMPLETE failures=", bad)
	quit(1 if bad else 0)
