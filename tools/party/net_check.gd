extends SceneTree
## Two copies of the party, one relay: open a room, join it, play a game together, places, back to the lobby. Started by net_check.sh.
var show: Node
var host := false
var dir := ""
func arg(n: String) -> String:
	for a in OS.get_cmdline_user_args(): if a.begins_with("--%s=" % n): return a.substr(n.length() + 3)
	return ""
func say(t: String): print("NETCHECK %s %5.1f %s" % ["host " if host else "guest", Time.get_ticks_msec() / 1000.0, t])
func nap(s: float): await create_timer(s, true, false, true).timeout
func press(b: int):
	for on in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = 0; e.button_index = b; e.pressed = on
		Input.parse_input_event(e)
		await nap(.15)
func stick(x: float, y: float):
	for a in [[0, x], [1, y]]:
		var e := InputEventJoypadMotion.new()
		e.device = 0; e.axis = a[0]; e.axis_value = a[1]
		Input.parse_input_event(e)
func until(what: Callable, secs: float, name: String) -> bool:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < secs * 1000:
		if what.call(): say("ok   " + name); return true
		await process_frame
	say("FAIL " + name)
	return false
func _initialize(): run.call_deferred()
func run():
	host = arg("role") == "host"
	dir = arg("dir")
	var title := not host and OS.get_cmdline_user_args().has("--from-title")      # the guest types the code into "Join a friend"
	if title:
		change_scene_to_file("res://main.tscn")
		if not await until(func(): return FileAccess.file_exists(dir + "/code") and current_scene and current_scene.get("menus") and is_instance_valid(current_scene.menus.title_ui), 90, "code is there, the title too"): quit(1); return
		await nap(1)
		current_scene._pressed_with = 0
		var net: Node = root.get_node("Net")
		net.join(FileAccess.get_file_as_string(dir + "/code"))
		if not await until(func(): return current_scene and current_scene.scene_file_path == "res://games/show.tscn", 30, "the code leads into the party"): say(str(net.status) if is_instance_valid(net) else ""); quit(1); return
	else: change_scene_to_file("res://games/show.tscn")
	await process_frame; await process_frame
	show = current_scene
	if not await until(func(): return show.place != null and not show.curtain.closed, 20, "lobby opens"): quit(1); return
	await nap(.5)
	if not title: await press(JOY_BUTTON_A)
	if not await until(func(): return show.seats.size() == 1, 5, "joined the lobby"): quit(1); return
	show.seats[0].name = "Hostess" if host else "Visitor"
	await nap(.3)
	if not title: await press(JOY_BUTTON_RIGHT_SHOULDER)
	var l: Node = show.place
	if host:
		await press(JOY_BUTTON_A)
		if not await until(func(): return show.link != null, 10, "room opens"): quit(1); return
		var f := FileAccess.open(dir + "/code", FileAccess.WRITE); f.store_string(show.link.code); f.close()
		if not await until(func(): return show.seats.size() == 2, 120, "the visitor arrives"): quit(1); return
	else:
		if not await until(func(): return FileAccess.file_exists(dir + "/code"), 40, "code is there"): quit(1); return
		await nap(.3)
		if title: say("%s the code is filled in" % ("ok  " if l._net_step == "code" and l._net_code == FileAccess.get_file_as_string(dir + "/code") else "FAIL"))
		else: l._net_step = "code"; l._net_code = FileAccess.get_file_as_string(dir + "/code"); l._net_draw()
		await press(JOY_BUTTON_A)
		if not await until(func(): return show.remote and show.seats.size() == 2 and show.place and show.place.step == "who" and show.place.av.size() == 2, 20, "sees both guests"): quit(1); return
		say("names " + str(show.seats.map(func(s): return [s.id, s.name, s.kind])))
		stick(0, 1); await nap(.15); stick(0, 0); await nap(.3)
		stick(1, 0); await nap(.12); stick(0, 0)
	await nap(1.5)
	say("looks " + str(show.seats.map(func(s): return [s.name, s.look.outfit])))
	await press(JOY_BUTTON_A)
	if not await until(func(): return show.place.step == "what", 15, "both are ready"): quit(1); return
	if host:
		show.place._mode = show.place._modes().map(func(m): return m[0]).find("one")
		show.place._opt.game = show.place._one_games().find(arg("game") if arg("game") != "" else "soccer")
		show.place._draw_what()
		await nap(1.0)
		await press(JOY_BUTTON_A)
	if not await until(func(): return show.stage != null, 20, "the game is built"): quit(1); return
	await nap(3)
	await press(JOY_BUTTON_A)
	if not await until(func(): return show.stage and show.stage.playing, 60, "the game runs"): quit(1); return
	var me = show.seats.filter(func(s): return s.name == ("Hostess" if host else "Visitor"))[0]
	var a = show.stage.av[me.id]
	var at: Vector3 = a.position
	if not host: stick(0, -1)
	await nap(1.5)
	stick(0, 0)
	if not host:
		say("moved %.2f m by my own stick" % a.position.distance_to(at))
		if a.position.distance_to(at) < 1.0: say("FAIL moving")
	await nap(1.0)
	say("where " + str(show.stage.av.values().map(func(q): return q.position.snapped(Vector3.ONE * .5))))
	if host: show.stage.clock = .5; show.stage.team_score = [2, 1]
	if not await until(func(): return show.phase == "places", 20, "places"): quit(1); return
	say("score %s" % str(show.stage.team_score))
	await nap(2.5)
	if host: await press(JOY_BUTTON_B)
	if not await until(func(): return show.phase == "lobby" and show.place != null and not show.curtain.closed, 25, "back in the lobby"): quit(1); return
	await nap(1)
	if host: show.leave_room()
	elif not await until(func(): return not show.remote and show.phase == "lobby" and show.seats.size() == 1, 15, "the room closes, own lobby again"): quit(1); return
	say("DONE")
	quit(0)
