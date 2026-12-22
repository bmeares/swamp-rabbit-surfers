extends SceneTree
# Read-only menu fixture; run through tools/run_check.sh for isolated user data.
var failures := 0
var out := ""
func _initialize(): call_deferred("run")
func settle():
	for i in 6: await process_frame
func check(good: bool, text: String):
	print("FRIENDS_UI ", "PASS " if good else "FAIL ", text)
	if not good: failures += 1
func resize_view(size: Vector2i):
	# Main's display preferences can enter fullscreen after the fixture begins.
	# Restore an unscaled window after Main is ready, then let native resize callbacks settle.
	root.mode = Window.MODE_WINDOWED
	root.content_scale_size = Vector2i.ZERO
	root.content_scale_factor = 1.0
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if DisplayServer.get_name() != "headless": DisplayServer.window_set_size(size)
	root.size = size
	await settle()
	root.size = size
	await settle()
	check(root.get_visible_rect().size.is_equal_approx(Vector2(size)), "requested logical viewport %s matches actual %s" % [size, root.get_visible_rect().size])
func capture(size: Vector2i, suffix: String):
	if out == "" or DisplayServer.get_name() == "headless": return
	if not root.get_visible_rect().size.is_equal_approx(Vector2(size)):
		check(false, "capture refused: viewport differs from requested %s" % size)
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	frame.get_region(Rect2i(Vector2i.ZERO, size.min(frame.get_size()))).save_png(out.path_join("friends_%dx%d_%s.png" % [size.x, size.y, suffix]))
func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	if out != "": DirAccess.make_dir_recursive_absolute(out)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(1280, 800)
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await settle()
	await resize_view(Vector2i(1280,800))
	var menus = host.menus
	menus.show_play_here()
	await settle()
	check(menus.title_ui.find_child("CoopPlayerCount",true,false).text.contains("/ 12"), "local setup explains twelve-player capacity")
	menus._close_slots(menus.title_ui.get_node("ModeChoice"), false)
	menus.show_join_friend()
	await settle()
	var join_page: Control = menus.title_ui.get_node("ModeChoice")
	for size in [Vector2i(1280,800), Vector2i(390,844), Vector2i(360,800), Vector2i(844,390)]:
		await resize_view(size)
		var join_panel: Control = join_page.find_child("Panel", true, false)
		check(root.get_visible_rect().grow(1).encloses(join_panel.get_global_rect()), "Join keypad fits after resize %s (%s)" % [size,join_panel.get_global_rect()])
		await capture(size, "join")
	var code: LineEdit = join_page.find_child("JoinCode", true, false)
	code.text = "ab-c de"
	code.text_changed.emit(code.text)
	check(code.text == "ABCDE", "pasted room code strips spaces/hyphen before length limit")
	code.text = "AB"
	var join_button: Button = join_page.find_child("Join", true, false)
	join_button.pressed.emit()
	await create_timer(0.15).timeout
	var net := root.get_node("Net")
	var status: Label = join_page.find_child("CoopStatus", true, false)
	check(status.text.contains("5 characters") and join_button.text == "Retry" and not join_button.disabled, "invalid room code displays an actionable error and allows retry")
	join_button.grab_focus()
	net.set("_busy", true)
	net.set("status", "Looking for room ABCDE...")
	await create_timer(0.15).timeout
	check(join_button.disabled and not code.editable and join_button.text == "Joining..." and root.gui_get_focus_owner().name == "Back", "pairing progress disables duplicate attempts and keeps Back focused")
	for size in [Vector2i(844,390), Vector2i(360,800)]:
		await resize_view(size)
		check(status.is_visible_in_tree() and root.get_visible_rect().encloses(status.get_global_rect()), "busy status stays visible beside Back %s (%s)" % [size,status.get_global_rect()])
		check(join_button.is_visible_in_tree() and root.get_visible_rect().encloses(join_button.get_global_rect()), "primary Joining action stays visible %s" % size)
		check(root.get_visible_rect().grow(1).encloses(join_page.find_child("Panel", true, false).get_global_rect()), "busy pairing panel fits %s" % size)
		await capture(size, "join_busy")
	net.set("_busy", false)
	net.set("status", "No room ABCDE. Check the code with your friend.")
	await create_timer(0.15).timeout
	check(not join_button.disabled and code.editable and join_button.text == "Retry" and root.gui_get_focus_owner() == join_button, "pairing failure restores editing and Retry focus")
	for size in [Vector2i(360,800), Vector2i(844,390)]:
		await resize_view(size)
		check(status.is_visible_in_tree() and root.get_visible_rect().encloses(status.get_global_rect()), "retry error stays visible beside Retry %s (%s)" % [size,status.get_global_rect()])
		check(join_button.is_visible_in_tree() and root.get_visible_rect().encloses(join_button.get_global_rect()), "primary Retry action stays visible %s" % size)
		check(root.get_visible_rect().grow(1).encloses(join_page.find_child("Panel", true, false).get_global_rect()), "retry pairing panel fits %s" % size)
		await capture(size, "join_retry")
	join_page.get_meta("on_back").call()
	await settle()
	check(menus.title_ui.get_node("ModeChoice").get_meta("screen") == "friends", "Back from Join returns to Play with Friends")
	menus.hide_title()
	menus.pause_ui = Control.new()
	menus.pause_ui.theme = menus.make_theme()
	menus.pause_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menus.add_child(menus.pause_ui)
	var friends_button := Button.new()
	friends_button.name = "Friends"
	friends_button.text = "Friends"
	menus.pause_ui.add_child(friends_button)
	menus.open_friends()
	await settle() # complete deferred focus before replacing the initial menu rows
	menus.set("_inviting", true)
	menus.refresh_friends()
	await settle()
	check(menus.friends_ui.find_child("Invite", true, false).disabled and menus.friends_ui.find_child("AddPlayer", true, false).disabled and menus.friends_ui.find_child("Competitive", true, false).disabled, "opening a room prevents simultaneous local join/Party start")
	menus.set("_inviting", false)
	menus.set("_invite_error", "Server unavailable. Try again.")
	menus.refresh_friends()
	await settle()
	check(menus.friends_ui.find_child("InviteStatus", true, false).text.contains("Try again") and not menus.friends_ui.find_child("Invite", true, false).disabled, "hosting failure explains retry and reenables invitations")
	for size in [Vector2i(1280,800), Vector2i(390,844), Vector2i(360,800), Vector2i(844,390)]:
		await resize_view(size)
		var panel: Control = menus.friends_ui.find_child("Panel", true, false)
		check(root.get_visible_rect().grow(1).encloses(panel.get_global_rect()), "Friends panel fits after resize to %s (%s)" % [size, panel.get_global_rect()])
		var seats: GridContainer = panel.find_child("Seats", true, false)
		check(seats.get_child_count() == 12 and seats.get_global_rect().position.x >= panel.get_global_rect().position.x and seats.get_global_rect().end.x <= panel.get_global_rect().end.x, "all twelve controller seats fit horizontally %s" % size)
		friends_button.grab_focus()
		var scroll: ScrollContainer = panel.find_child("Scroll", true, false)
		scroll.scroll_vertical = 0
		await settle()
		await capture(size, "top")
		var back: Button = panel.find_child("Back", true, false)
		back.grab_focus()
		await settle()
		check(root.get_visible_rect().encloses(back.get_global_rect()), "scroll follows keyboard/controller focus to Back %s" % size)
		await capture(size, "back")
	menus.friends_ui.get_meta("on_back").call()
	await settle()
	check(menus.friends_ui == null and root.gui_get_focus_owner() == friends_button, "Back closes Friends and restores pause button focus")
	host.free()
	await settle()
	print("FRIENDS_UI_CHECK ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
