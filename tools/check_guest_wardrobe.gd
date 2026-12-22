extends SceneTree
# Isolated guest appearance and preview framing check. Optional native stills: --render=/tmp/guest-wardrobe
var fails := 0
var render_dir := ""
class Rider extends Node3D:
	var appearance := {}
	var cam = null
	var coop_index := 0
	var _mode_armed := true
	var mode := "walk"
	func select_vehicle(value: String): mode = value
class Host extends Node3D:
	var world_ready := true
	var begin_pending := false
	var party_session := true
	var SAVE := "user://slot_1.json"
	var save := {"bucks": 731, "owned": [], "found": [], "appearance": {"outfit": "furman"}}
	var econ := {}
	var menus: Node
	var coop: Node
	var rider: Rider
	var map = null
	var lifestyle = null
	var content = null
	var travel = null
	var menu = null
	var shop = null
	var msg := ""
	var _pause_escape_frame := -1
	func me(): return rider
	func ground(at: Vector2): return Vector3(at.x, 0, at.y)
	func free_play(): return party_session
func _initialize(): call_deferred("run")
func frames(count := 5):
	for i in count: await process_frame
func ok(condition: bool, label: String):
	print("GUEST_WARDROBE ", "PASS " if condition else "FAIL ", label)
	if not condition: fails += 1
func tap(device: int, button: int):
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await process_frame
	await frames()
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--render="): render_dir = arg.trim_prefix("--render=")
	if render_dir != "": DirAccess.make_dir_recursive_absolute(render_dir)
	for child in root.get_children():
		if child.name != "ControllerUI": child.process_mode = Node.PROCESS_MODE_DISABLED
	root.get_node("ControllerUI").set_process(false)
	Engine.set_meta("coop_host_device", 0)
	var host := Host.new()
	host.name = "Main"
	root.add_child(host)
	host.rider = Rider.new()
	host.add_child(host.rider)
	host.menus = load("res://ui/menus.gd").new()
	host.menus.main = host
	var probe: Script = load("res://../tools/guest_wardrobe_fixture.gd")
	var coop: Node = probe.CoopProbe.new()
	host.coop = coop
	coop.main = host
	host.add_child(coop)
	FileAccess.open(host.SAVE, FileAccess.WRITE).store_string(JSON.stringify(host.save))
	var host_file := FileAccess.get_file_as_bytes(host.SAVE)
	var host_look: Dictionary = host.save.appearance.duplicate(true)
	await tap(1, JOY_BUTTON_START)
	ok(coop.members.size() == 1 and not is_instance_valid(coop.guest_wardrobe), "Start pairs the second controller without interrupting the lobby")
	coop.edit_member_look(2)
	await frames()
	ok(is_instance_valid(coop.guest_wardrobe),"Player 2 opens the wardrobe from their crew card")
	if not is_instance_valid(coop.guest_wardrobe): quit(1); return
	var wardrobe: Control = coop.guest_wardrobe
	ok(wardrobe.pad_device == 1 and root.get_node("ControllerUI").screen() == wardrobe, "joining controller owns the wardrobe above the lobby")
	var focused: Control = root.gui_get_focus_owner()
	var original: Dictionary = wardrobe.look.duplicate(true)
	await tap(0, JOY_BUTTON_DPAD_RIGHT)
	await tap(2, JOY_BUTTON_A)
	ok(root.gui_get_focus_owner() == focused and wardrobe.look == original, "host and unjoined controllers cannot edit another rider")
	await tap(2, JOY_BUTTON_START)
	ok(coop.members.size() == 2 and coop.guest_wardrobe == wardrobe and coop._wardrobe_queue.size() == 1, "another Start joins and queues that rider's wardrobe")
	wardrobe.set_value("outfit", "cycling")
	await tap(1, JOY_BUTTON_START)
	var member: Dictionary = coop.members[0]
	ok(member.appearance.outfit == "cycling" and member.rider.appearance.outfit == "cycling", "owning controller applies its look only to its rider")
	ok(host.save.appearance == host_look and FileAccess.get_file_as_bytes(host.SAVE) == host_file, "guest customization preserves host appearance and save bytes")
	wardrobe = coop.guest_wardrobe
	ok(is_instance_valid(wardrobe) and wardrobe.guest_player == 3 and wardrobe.pad_device == 2, "queued wardrobe transfers ownership to Player 3")
	var guest_default: Dictionary = coop.members[1].appearance.duplicate(true)
	wardrobe.set_value("outfit", "casual")
	await tap(2, JOY_BUTTON_B)
	ok(not is_instance_valid(coop.guest_wardrobe) and coop.members[1].appearance == guest_default and not paused, "B keeps the guest's original look and resumes play")

	# A selected co-op profile saves only that rider's appearance.
	host.party_session = false
	var slot := {"bucks": 61, "owned": [], "found": [], "appearance": {"outfit": "casual"}}
	FileAccess.open("user://slot_2.json", FileAccess.WRITE).store_string(JSON.stringify(slot))
	var saved_member: Dictionary = coop._join_with_wardrobe(3, 2)
	await frames()
	coop.guest_wardrobe.set_value("outfit", "cycling")
	await tap(3, JOY_BUTTON_START)
	var stored = JSON.parse_string(FileAccess.get_file_as_string("user://slot_2.json"))
	ok(stored is Dictionary and stored.appearance.outfit == "cycling" and int(stored.bucks) == 61 and saved_member.rider.appearance.outfit == "cycling", "slot-backed guest persists its own wardrobe without changing progress")
	ok(FileAccess.get_file_as_bytes(host.SAVE) == host_file, "saved guest cannot overwrite host profile")
	coop.leave_all()
	await frames()

	# Title joins survive a direct Party start without a scene reload.
	host.party_session = true
	host.world_ready = false
	var pending_member: Dictionary = coop._join_with_wardrobe(4, 0)
	await frames()
	coop.guest_wardrobe.set_value("outfit", "cycling")
	await tap(4, JOY_BUTTON_START)
	host.world_ready = true
	coop.restore_pending()
	ok(coop.members.size() == 1 and is_instance_valid(pending_member.rider) and pending_member.rider.appearance.outfit == "cycling" and not has_meta("coop_pending"), "title guest spawns once with its chosen wardrobe after direct Party start")
	coop.leave_all()
	host.world_ready = false
	var leaving: Dictionary = coop.join(5, 0)
	coop.leave(int(leaving.index))
	ok(not has_meta("coop_pending"), "leaving a title guest removes its pending join")
	host.world_ready = true
	await frames()
	coop.join(1, 0)
	var selector: CanvasLayer = load("res://ui/vehicle_selector.gd").new(host.rider)
	root.add_child(selector)
	await frames()
	selector.open_selector([{"id":"walk","available":true,"current":true},{"id":"bike","available":true,"current":false}])
	await frames()
	await tap(1, JOY_BUTTON_DPAD_DOWN)
	ok(root.get_node("ControllerUI").screen() == selector and selector.selected == 1, "joined controller can navigate the shared vehicle chooser")
	await tap(1, JOY_BUTTON_Y)
	ok(selector.is_open and host.rider.mode == "walk", "another controller's Y release does not choose the host's ride")
	await tap(1, JOY_BUTTON_A)
	ok(not selector.is_open and host.rider.mode == "bike" and not Input.is_action_pressed("p2_jump"), "shared chooser accepts without leaking guest gameplay input")
	selector.queue_free()
	coop.leave_all()
	await frames()

	# The same preview camera fits both bodies and tall hair/helmets through turntable rotation.
	var screen: Control = load("res://ui/wardrobe.gd").new(host.menus, {}, {"new_game": true})
	root.add_child(screen)
	await frames()
	if screen.preview == null:
		screen._build_preview()
		screen._update_preview()
	for config in [["deck_standard",Vector2i(1280,800),1.0],["deck_large",Vector2i(1280,800),1.2],["deck_larger",Vector2i(1280,800),1.32],["phone_portrait",Vector2i(390,844),1.15],["phone_landscape",Vector2i(844,390),1.15]]:
		root.size = config[1]
		root.content_scale_factor = config[2]
		if render_dir != "":
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(config[1])
		for build in ["male", "female"]:
			screen.set_value("build", build)
			screen.set_value("hair", "curly")
			screen.set_value("outfit", "cycling")
			screen._layout()
			await frames(10)
			screen._fit_preview_camera()
			var bounds: AABB = screen._preview_bounds()
			var all_inside := true
			var viewport_bounds := Rect2(Vector2.ZERO, Vector2(screen.preview.size)).grow(-2)
			for rotation in [screen.FACE - screen.SWAY, screen.FACE, screen.FACE + screen.SWAY]:
				screen.stage.rotation.y = rotation
				for corner in 8:
					var projected: Vector2 = screen.preview_camera.unproject_position(screen.stage.to_global(bounds.get_endpoint(corner)))
					if not viewport_bounds.has_point(projected): all_inside = false
			ok(all_inside, "%s %s: complete head and body fit throughout turntable rotation" % [config[0], build])
		if render_dir != "" and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(render_dir.path_join(config[0] + ".png"))
	ok(FileAccess.get_file_as_bytes(host.SAVE) == host_file, "framing and wardrobe checks preserve host save")
	print("GUEST_WARDROBE COMPLETE failures=", fails)
	host.menus.free()
	quit(int(fails > 0))
